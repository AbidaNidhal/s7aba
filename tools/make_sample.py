"""Write SYNTHETIC development data to data/sample/v1 using the test fixtures.

The values are generated, not real weather. They let the app be developed
offline before the scheduled workflow publishes real data. INM data is
attached to Tunis, La Marsa-area and Sfax points (the fixture's 3 INM places);
the other points show the "official forecast unavailable" path.

    python tools/make_sample.py
"""
import sys
from datetime import datetime, timedelta
from pathlib import Path
from zoneinfo import ZoneInfo

ROOT = Path(__file__).resolve().parents[1]
sys.path[:0] = [str(ROOT / "collector")]

from s7aba import collect  # noqa: E402
from s7aba.sources import inm, met_norway  # noqa: E402
from tests.fixtures import inm_payload, met_payload  # noqa: E402


def _inm(tz, now, pause=0):
    by, places = {}, {}
    for d, slot in inm.schedule(now):
        picto = "light" if (d > now.date() and d - now.date() == timedelta(days=1) and slot == 4) else "dry"
        _, slots, pl = inm.parse(inm_payload(d.strftime("%d-%m-%Y"), slot, picto), d, slot, tz)
        places.update(pl)
        for s in slots:
            by.setdefault(s.place_code, []).append(s)
    return by, places, "2026-12-03 08:46", []


def _met(locs, tz, pause=0):
    h, u = {}, {}
    for l in locs:
        rain = range(35, 40) if l["lat"] > 36 else ()
        h[l["id"]], u[l["id"]] = met_norway.parse(met_payload(l["lat"], l["lon"], rain_hours=rain), tz)
    return h, u, {}


inm.fetch, met_norway.fetch = _inm, _met
out = ROOT / "data" / "sample" / "v1"
code = collect.run(out, now=datetime(2026, 12, 3, 8, 5, tzinfo=ZoneInfo("Africa/Tunis")))
print("wrote", out, "exit", code)
