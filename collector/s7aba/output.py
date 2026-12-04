"""Build, validate and atomically write the published JSON."""
from __future__ import annotations

import json
import os
import tempfile
from collections import OrderedDict
from datetime import datetime, timedelta
from pathlib import Path

import jsonschema

from .engine import Rules, hour_summary, recommend_day
from .engine.activities import evaluate as evaluate_activities
from .engine.compare import compare, merge_summary, summary
from .models import Hour

SCHEMA_VERSION = 1
ROOT = Path(__file__).resolve().parents[2]
SCHEMA_DIR = ROOT / "schema"

ATTRIBUTION = {
    "inm": {"name": "INM", "text": "Source : Institut National de la Météorologie (INM)",
            "text_ar": "المصدر: المعهد الوطني للرصد الجوي",
            "url": "https://www.meteo.tn/", "license": "Used with written permission of INM",
            "license_url": "https://www.meteo.tn/fr/droits-de-reproduction"},
    "met_norway": {"name": "MET Norway", "text": "Data from MET Norway",
                   "url": "https://api.met.no/", "license": "CC BY 4.0 / NLOD 2.0",
                   "license_url": "https://creativecommons.org/licenses/by/4.0/"},
}


def _schema(name: str) -> dict:
    with open(SCHEMA_DIR / name, encoding="utf-8") as f:
        return json.load(f)


def validate(doc: dict, schema_name: str) -> None:
    jsonschema.validate(doc, _schema(schema_name))


def group_by_day(hours: list[Hour]) -> "OrderedDict[str, list[Hour]]":
    days: "OrderedDict[str, list[Hour]]" = OrderedDict()
    for h in sorted(hours, key=lambda x: x.time):
        days.setdefault(h.time.date().isoformat(), []).append(h)
    return days


def official_slot(s) -> dict:
    """INM values exactly as published (no change), for display with credit."""
    return {
        "time": s.time.isoformat(timespec="minutes"),
        "temp": s.temperature, "tmin": s.tmin, "tmax": s.tmax,
        "wind": s.wind, "gust": s.gust, "wind_dir": s.wind_dir,
        "label": s.label, "condition": s.condition, "rain_level": s.rain_level,
    }


def build_location_doc(loc: dict, hours: list[Hour], rules: Rules, now: datetime,
                       sources: list[dict], days: int = 7, strip_hours: int = 36,
                       official: dict | None = None, previous: dict | None = None) -> dict:
    now_hour = now.replace(minute=0, second=0, microsecond=0)
    by_day = group_by_day(hours)
    today = now.date().isoformat()
    day_keys = [d for d in by_day if d >= today][:days]
    day_docs = [recommend_day(d, by_day[d], rules) for d in day_keys]
    for i, (d, dd) in enumerate(zip(day_keys, day_docs)):
        if not dd.get("available"):
            dd["activities"] = []
            continue
        nxt = day_docs[i + 1] if i + 1 < len(day_docs) else None
        tomorrow_rain = nxt["rain"]["decision"] if nxt and nxt.get("available") else None
        dd["activities"] = evaluate_activities(by_day[d], rules, tomorrow_rain)
    if official:
        slots_by_day: dict = {}
        for sl in official["slots"]:
            slots_by_day.setdefault(sl.time.date().isoformat(), []).append(official_slot(sl))
        for dd in day_docs:
            dd["official"] = slots_by_day.get(dd["date"], [])

    # Whole-day summaries and day-to-day comparison. Today's summary keeps
    # what earlier runs of the same date saw (morning/afternoon already gone).
    prev_summaries = {d.get("date"): d.get("summary") for d in (previous or {}).get("days", [])
                      if isinstance(d, dict)}
    summaries = []
    for dd in day_docs:
        sm = summary(dd, rules, dd.get("official"))
        if dd["date"] == today:
            sm = merge_summary(prev_summaries.get(today), sm, rules)
        summaries.append(sm)
        dd["summary"] = sm
    for i, dd in enumerate(day_docs):
        dd["vs_previous_day"] = compare(summaries[i - 1], summaries[i], rules) if i > 0 else None

    future = [h for h in hours if h.time >= now_hour]
    strip = [hour_summary(h, rules) for h in future[:strip_hours]]
    current = strip[0] if strip else None
    return {
        "schema_version": SCHEMA_VERSION,
        "rules_version": rules.version,
        "generated_at": now.isoformat(timespec="seconds"),
        "forecast_start": hours[0].time.isoformat(timespec="minutes") if hours else None,
        "timezone": "Africa/Tunis",
        "location": {k: loc[k] for k in ("id", "names", "lat", "lon", "governorate")},
        "official_place": None if not official else {
            "code": official["place"].code, "names": official["place"].names,
            "distance_km": round(official["distance_km"], 1)},
        "official_updated_at": None if not official else official["updated_at"],
        "sources": sources,
        "current": current,
        "hourly": strip,
        "days": day_docs,
    }


def atomic_write_json(path: Path, doc: dict) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    fd, tmp = tempfile.mkstemp(dir=path.parent, suffix=".tmp")
    with os.fdopen(fd, "w", encoding="utf-8") as f:
        json.dump(doc, f, ensure_ascii=False, separators=(",", ":"))
        f.write("\n")
    os.chmod(tmp, 0o644)
    os.replace(tmp, path)


def read_json(path: Path) -> dict | None:
    try:
        with open(path, encoding="utf-8") as f:
            return json.load(f)
    except (FileNotFoundError, json.JSONDecodeError):
        return None


def is_newer(new: dict, old: dict | None) -> bool:
    """Never let an older forecast overwrite a newer one."""
    if not old:
        return True
    try:
        return datetime.fromisoformat(new["generated_at"]) >= datetime.fromisoformat(old["generated_at"])
    except (KeyError, ValueError):
        return True


def age_hours(doc: dict, now: datetime) -> float:
    return (now - datetime.fromisoformat(doc["generated_at"])) / timedelta(hours=1)
