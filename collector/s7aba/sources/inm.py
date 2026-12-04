"""Institut National de la Météorologie (INM, Tunisia) - official local forecast.

Permission: INM granted written permission (reported by the project owner,
2026-12-03) to reuse its local forecast in S7ABA. Terms we committed to:
one server calls INM, results are cached, at most one call per hour per
URL, "Source : INM" with a link to meteo.tn wherever INM data is shown, and
no change to INM's forecast values.

Endpoint (used by www.meteo.tn's own JavaScript):

    POST https://www.meteo.tn/prevision_locale_tunisie/{DDMMYYYY}/{slot}
    body: ajaxCall=true   header: X-Requested-With: XMLHttpRequest

Slots (from drupalSettings.prevision_locale_v2...echeances, live capture
2026-12-03): 17 = "Matin" 00:00-11:59, 4 = "Après-midi" 12:00-18:59,
57 = "Nuit" 19:00-23:59. The site offers today's remaining slots, tomorrow's
three, and only slot 17 for day+2 and day+3. `datePrevision` is always
00:00, so the slot comes from the URL. GET also works; we send what the
browser sends. Never call POST /top_ville/{id}: it increments INM's visit
counter.

Each slot's values are placed at an anchor hour inside its period
(SLOT_ANCHOR) and apply to the whole period (SLOT_PERIOD). When a day has
only slot 17, that slot stands for the whole day.

Response (about 1.5 MB because of base64 icons):
    data[0].updatedDate          "2026-12-03 08:46"
    data[0]["0"]                 {governorate_id: [record, ...]}  (108 places)
    record.temperature/tmpMin/tmpMax/forceVent/rafalVent  strings like " 17 "
    record.delegation            {code, intituleFr/Ar/An, latitude, longitude, parent{...}}
    record.pictogramme           {id, intituleFr/Ar/An, parent{intituleFr: "A - Nuages" | "B - Pluies" | "C - Orages" | "Vent"}}
    record.directionvent         {abreviation: "N", "NE", ..., "CLM"}
No humidity, rain amount, rain probability or UV: MET Norway supplies those.

The INM website's mobile-app backend (http://41.231.36.230:81/api/drupal/...)
is documented in docs/DATA_SOURCES.md as an alternative; it is not used yet.
"""
from __future__ import annotations

import logging
import time
import unicodedata
import urllib.error
import urllib.parse
import urllib.request
import json
from dataclasses import dataclass, field
from datetime import date, datetime, timedelta
from typing import Optional
from zoneinfo import ZoneInfo

from ..http import user_agent

SOURCE_ID = "inm"
BASE = "https://www.meteo.tn/prevision_locale_tunisie/{d}/{slot}"
HOME_URL = "https://www.meteo.tn/"
VIGILANCE_URL = "https://www.meteo.tn/fr/vigilance-meterologique"
SLOT_ANCHOR = {17: 9, 4: 15, 57: 21}          # representative local hour
SLOT_PERIOD = {17: (0, 12), 4: (12, 19), 57: (19, 24)}
# (day offset from today, slot codes) available according to INM's page.
SCHEDULE = [(0, (17, 4, 57)), (1, (17, 4, 57)), (2, (17,)), (3, (17,))]
log = logging.getLogger("s7aba.inm")


@dataclass
class InmSlot:
    place_code: str
    time: datetime                     # anchor time, local Africa/Tunis
    slot: int                          # INM slot code (17, 4, 57)
    temperature: Optional[float]
    tmin: Optional[float]
    tmax: Optional[float]
    wind: Optional[float]              # km/h
    gust: Optional[float]              # km/h
    wind_dir: Optional[str]
    picto_id: Optional[int]
    label: dict = field(default_factory=dict)   # {"fr","ar","en"}
    category: Optional[str] = None     # clouds | rain | storm | wind
    rain_level: int = 0                # 0 dry, 1 light, 2 moderate, 3 heavy/storm
    condition: str = "unknown"         # S7ABA condition id


@dataclass
class InmPlace:
    code: str
    names: dict
    lat: float
    lon: float
    governorate: dict


def _num(x) -> Optional[float]:
    if x is None:
        return None
    try:
        s = str(x).strip().replace(",", ".")
        return float(s) if s else None
    except ValueError:
        return None


def _clean_name(s: Optional[str]) -> str:
    return (s or "").replace("_", " ").strip()


def _fold(s: str) -> str:
    return "".join(c for c in unicodedata.normalize("NFD", s.lower())
                   if unicodedata.category(c) != "Mn")


def classify(picto: dict) -> tuple[Optional[str], int, str]:
    """Map an INM pictogram to (category, rain_level, condition).

    Category comes from the pictogram's parent ("A - Nuages", "B - Pluies",
    "C - Orages", "Vent"); intensity from the French label.
    """
    parent = _fold(((picto or {}).get("parent") or {}).get("intituleFr") or "")
    label = _fold((picto or {}).get("intituleFr") or "")
    if "orage" in parent or "orage" in label:
        return "storm", 3, "thunder"
    if "pluie" in parent or "pluie" in label or "averse" in label or "bruine" in label:
        if "forte" in label or "intense" in label or "abondante" in label:
            return "rain", 3, "rain"
        if "moder" in label:
            return "rain", 2, "rain"
        if "averse" in label:
            return "rain", 2, "showers"
        return "rain", 1, "showers"
    if "neige" in label:
        return "rain", 2, "snow"
    if "vent" in parent:
        return "wind", 0, "partly_cloudy"
    if "brouillard" in label or "brume" in label:
        return "clouds", 0, "fog"
    if "couvert" in label or "tres nuageux" in label or label == "nuageux":
        return "clouds", 0, "cloudy"
    if "nuage" in label or "voile" in label:
        return "clouds", 0, "partly_cloudy"
    if "ensoleille" in label or "clair" in label or "degage" in label:
        return "clouds", 0, "clear"
    return (parent.split("-")[-1].strip() or None), 0, "unknown"


def _iter_records(payload) -> tuple[Optional[str], list[dict]]:
    """Return (updatedDate, records) from the endpoint payload, tolerating
    the dict/list variations of the PHP JSON encoder."""
    data = payload.get("data") if isinstance(payload, dict) else None
    if isinstance(data, list) and data:
        head = data[0]
    elif isinstance(data, dict):
        head = data
    else:
        raise ValueError("inm: no data")
    updated = head.get("updatedDate") if isinstance(head, dict) else None
    groups = head.get("0") if isinstance(head, dict) else None
    if groups is None and isinstance(head, dict):
        groups = {k: v for k, v in head.items() if k != "updatedDate"}
    records: list[dict] = []
    if isinstance(groups, dict):
        for v in groups.values():
            if isinstance(v, list):
                records.extend(r for r in v if isinstance(r, dict))
    elif isinstance(groups, list):
        for v in groups:
            if isinstance(v, list):
                records.extend(r for r in v if isinstance(r, dict))
            elif isinstance(v, dict):
                records.append(v)
    if not records:
        raise ValueError("inm: no forecast records")
    return updated, records


def parse(payload, day: date, slot: int, tz: str) -> tuple[Optional[str], list[InmSlot], dict[str, InmPlace]]:
    if slot not in SLOT_ANCHOR:
        raise ValueError(f"inm: unknown slot {slot}")
    hz = ZoneInfo(tz)
    t = datetime(day.year, day.month, day.day, SLOT_ANCHOR[slot], tzinfo=hz)
    updated, records = _iter_records(payload)
    slots, places = [], {}
    for r in records:
        if r.get("active") is False:
            continue
        dlg = r.get("delegation") or {}
        code = (dlg.get("code") or r.get("codeDelegation") or "").strip()
        if not code:
            continue
        lat = _num(dlg.get("latitude") if dlg.get("latitude") is not None else r.get("latitude"))
        lon = _num(dlg.get("longitude") if dlg.get("longitude") is not None else r.get("longitude"))
        if lat is not None and lon is not None and code not in places:
            par = dlg.get("parent") or {}
            places[code] = InmPlace(
                code=code,
                names={"fr": _clean_name(dlg.get("intituleFr")), "ar": _clean_name(dlg.get("intituleAr")),
                       "en": _clean_name(dlg.get("intituleAn") or dlg.get("intituleFr"))},
                lat=lat, lon=lon,
                governorate={"code": (par.get("code") or "").strip(), "fr": _clean_name(par.get("intituleFr")),
                             "ar": _clean_name(par.get("intituleAr"))})
        picto = r.get("pictogramme") or {}
        cat, lvl, cond = classify(picto)
        slots.append(InmSlot(
            place_code=code, time=t, slot=slot,
            temperature=_num(r.get("temperature")), tmin=_num(r.get("tmpMin")), tmax=_num(r.get("tmpMax")),
            wind=_num(r.get("forceVent")), gust=_num(r.get("rafalVent")),
            wind_dir=((r.get("directionvent") or {}).get("abreviation") or None),
            picto_id=int(picto["id"]) if str(picto.get("id", "")).isdigit() else None,
            label={"fr": _clean_name(picto.get("intituleFr")), "ar": _clean_name(picto.get("intituleAr")),
                   "en": _clean_name(picto.get("intituleAn"))},
            category=cat, rain_level=lvl, condition=cond))
    return updated, slots, places


def _post(url: str, timeout: float = 60.0, retries: int = 3) -> dict:
    body = urllib.parse.urlencode({"ajaxCall": "true"}).encode()
    last: Exception | None = None
    for attempt in range(retries):
        req = urllib.request.Request(url, data=body, method="POST", headers={
            "User-Agent": user_agent(),
            "X-Requested-With": "XMLHttpRequest",
            "Accept": "application/json",
            "Content-Type": "application/x-www-form-urlencoded; charset=UTF-8",
        })
        try:
            with urllib.request.urlopen(req, timeout=timeout) as resp:
                return json.loads(resp.read())
        except (urllib.error.URLError, TimeoutError, json.JSONDecodeError, ConnectionError) as e:
            last = e
            # INM's server is slow and sometimes truncates: back off and retry.
            time.sleep(5 * (attempt + 1))
    assert last is not None
    raise last


def schedule(now: datetime) -> list[tuple[date, int]]:
    """(day, slot) pairs the site publishes at `now`: today's slots that have
    not ended, tomorrow's three, then slot 17 for day+2 and day+3."""
    out = []
    for offset, codes in SCHEDULE:
        d = now.date() + timedelta(days=offset)
        for slot in codes:
            if offset == 0 and SLOT_PERIOD[slot][1] <= now.hour:
                continue
            out.append((d, slot))
    return out


def fetch(tz: str, now: datetime, pause: float = 2.0):
    """Fetch every published slot. Returns (slots_by_place, places, updated_at, errors)."""
    by_place: dict[str, list[InmSlot]] = {}
    places: dict[str, InmPlace] = {}
    updated: Optional[str] = None
    errors: list[str] = []
    for d, slot in schedule(now):
        url = BASE.format(d=d.strftime("%d%m%Y"), slot=slot)
        try:
            payload = _post(url)
            upd, slots, pl = parse(payload, d, slot, tz)
            updated = updated or upd
            places.update(pl)
            for s in slots:
                by_place.setdefault(s.place_code, []).append(s)
        except Exception as e:  # noqa: BLE001 - one slot failing must not stop the run
            errors.append(f"{url}: {type(e).__name__}: {e}"[:300])
            log.warning("inm %s failed: %s", url, e)
        time.sleep(pause)
    for v in by_place.values():
        v.sort(key=lambda s: s.time)
    return by_place, places, updated, errors
