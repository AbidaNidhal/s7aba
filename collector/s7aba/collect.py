"""S7ABA collector entry point.

    python -m s7aba.collect --out ../publish/v1

Steps: fetch INM (official, all places in 7 requests) and MET Norway
(hourly, one request per forecast point) -> blend -> engine -> validate ->
write. A location whose sources all fail keeps its previous valid file.
Exit code 0 if at least one location was refreshed, 1 otherwise.
"""
from __future__ import annotations

import argparse
import json
import logging
import sys
from datetime import datetime
from pathlib import Path
from zoneinfo import ZoneInfo

from .blend import blend, haversine_km, nearest_place
from .engine import load_rules
from .merge import merge_hours
from .output import (ATTRIBUTION, SCHEMA_VERSION, age_hours, atomic_write_json,
                     build_location_doc, is_newer, read_json, validate)
from .sources import inm, met_norway

TZ = "Africa/Tunis"
LOCATIONS_FILE = Path(__file__).with_name("locations.json")
log = logging.getLogger("s7aba")


def load_locations(path: Path = LOCATIONS_FILE) -> list[dict]:
    with open(path, encoding="utf-8") as f:
        return json.load(f)["locations"]


def run(out_dir: Path, now: datetime | None = None, only: list[str] | None = None) -> int:
    rules = load_rules()
    now = now or datetime.now(ZoneInfo(TZ))
    locations = load_locations()
    if only:
        locations = [l for l in locations if l["id"] in only]

    provider_status: dict[str, dict] = {}

    inm_slots, inm_places, inm_updated, inm_errors = inm.fetch(TZ, now)
    provider_status["inm"] = {"ok": bool(inm_slots), "places": len(inm_places),
                              "updated_at": inm_updated, "errors": len(inm_errors)}
    for e in inm_errors:
        log.warning("inm: %s", e)

    met, met_updated, met_err = met_norway.fetch(locations, TZ)
    provider_status["met_norway"] = {"ok": bool(met), "locations": len(met), "errors": len(met_err)}
    for lid, err in met_err.items():
        log.warning("met.no %s: %s", lid, err)

    index_entries = []
    refreshed = 0
    for loc in locations:
        path = out_dir / "locations" / f"{loc['id']}.json"
        previous = read_json(path)
        place, dist = nearest_place(loc["lat"], loc["lon"], inm_places)
        nearest_any = min(inm_places.values(), key=lambda p: haversine_km(loc["lat"], loc["lon"], p.lat, p.lon)) \
            if inm_places else None
        nearest_km = haversine_km(loc["lat"], loc["lon"], nearest_any.lat, nearest_any.lon) if nearest_any else None
        slots = inm_slots.get(place.code, []) if place else []

        status = "fresh"
        doc = None
        if loc["id"] in met:
            hours = merge_hours({"met_norway": met[loc["id"]]}, rules.merge)
            hours = blend(hours, slots)
            sources = []
            if slots:
                sources.append(dict(ATTRIBUTION["inm"], id="inm", model_updated_at=inm_updated))
            sources.append(dict(ATTRIBUTION["met_norway"], id="met_norway",
                                model_updated_at=met_updated.get(loc["id"])))
            official = {"place": place, "distance_km": dist, "updated_at": inm_updated,
                        "slots": slots} if slots else None
            doc = build_location_doc(loc, hours, rules, now, sources, official=official,
                                     previous=previous)
            try:
                validate(doc, "location.schema.json")
            except Exception as e:  # noqa: BLE001
                log.error("%s: invalid output, keeping previous: %s", loc["id"], e)
                doc = None
        else:
            # MET gives the hourly backbone; without it the engine cannot run.
            log.error("%s: no hourly data, keeping previous", loc["id"])

        if doc and is_newer(doc, previous):
            atomic_write_json(path, doc)
            refreshed += 1
        else:
            status = "stale"
            doc = previous
        if doc is None:
            status = "unavailable"
        index_entries.append({
            **{k: loc[k] for k in ("id", "names", "lat", "lon", "governorate")},
            "generated_at": doc["generated_at"] if doc else None,
            "status": status,
            "age_hours": round(age_hours(doc, now), 1) if doc else None,
            "official": bool(doc and doc.get("official_place")),
            # Nearest INM place even beyond the match radius, for checking.
            "inm_nearest": None if not inm_places else {
                "code": nearest_any.code, "km": round(nearest_km, 1)},
        })

    index = {
        "schema_version": SCHEMA_VERSION,
        "rules_version": rules.version,
        "generated_at": now.isoformat(timespec="seconds"),
        "timezone": TZ,
        "providers": provider_status,
        "attribution": [dict(v, id=k) for k, v in ATTRIBUTION.items()],
        "official_warnings_url": inm.VIGILANCE_URL,
        "locations": index_entries,
    }
    validate(index, "index.schema.json")
    if refreshed:
        atomic_write_json(out_dir / "index.json", index)
    if inm_places:
        # INM's place list (code, names, coordinates), for checking the
        # point matching. Coordinates and names only, no forecast values.
        atomic_write_json(out_dir / "inm_places.json", {
            "generated_at": now.isoformat(timespec="seconds"),
            "places": [{"code": p.code, "names": p.names, "lat": p.lat, "lon": p.lon,
                        "governorate": p.governorate} for p in sorted(inm_places.values(), key=lambda p: p.code)]})
    log.info("refreshed %d/%d locations (INM places: %d)", refreshed, len(locations), len(inm_places))
    return 0 if refreshed else 1


def main(argv: list[str] | None = None) -> int:
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    p.add_argument("--out", type=Path, required=True, help="output directory (data/v1)")
    p.add_argument("--only", nargs="*", help="limit to these location ids")
    args = p.parse_args(argv)
    logging.basicConfig(level=logging.INFO, format="%(levelname)s %(message)s")
    return run(args.out, only=args.only)


if __name__ == "__main__":
    sys.exit(main())
