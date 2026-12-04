"""MET Norway Locationforecast 2.0 (https://api.met.no/weatherapi/locationforecast/2.0/).

Licence: CC BY 4.0 and NLOD 2.0, credit "Data from MET Norway".
Terms: identifying User-Agent, < 20 req/s, coordinates <= 4 decimals,
respect Expires. Verified 2026-12-03 for Tunis: provides temperature,
humidity, wind (m/s), hourly precipitation amount, cloud cover and
clear-sky UV for roughly the first 66 hours, then 6-hourly steps to day
10; no precipitation probability and no gusts for this area.
"""
from __future__ import annotations

import time
from datetime import datetime, timedelta
from zoneinfo import ZoneInfo

from ..http import get_json
from ..models import Hour

SOURCE_ID = "met_norway"
URL = "https://api.met.no/weatherapi/locationforecast/2.0/complete?lat={lat:.4f}&lon={lon:.4f}"

SYMBOL_TO_WMO = {
    "clearsky": 0, "fair": 1, "partlycloudy": 2, "cloudy": 3, "fog": 45,
    "lightrain": 61, "rain": 63, "heavyrain": 65,
    "lightrainshowers": 80, "rainshowers": 81, "heavyrainshowers": 82,
    "lightsleet": 66, "sleet": 67, "heavysleet": 67,
    "lightsnow": 71, "snow": 73, "heavysnow": 75,
    "lightrainandthunder": 95, "rainandthunder": 95, "heavyrainandthunder": 95,
    "lightrainshowersandthunder": 95, "rainshowersandthunder": 95,
    "heavyrainshowersandthunder": 95,
}


def symbol_to_wmo(symbol: str | None) -> int | None:
    if not symbol:
        return None
    base = symbol.split("_")[0]
    if base in SYMBOL_TO_WMO:
        return SYMBOL_TO_WMO[base]
    if "thunder" in base:
        return 95
    if "snow" in base:
        return 73
    if "sleet" in base:
        return 67
    if "rain" in base:
        return 61
    return None


def _hour_from(entry: dict, t: datetime, period: dict, hours: int) -> Hour:
    d = entry.get("data", {}).get("instant", {}).get("details", {})
    ws = d.get("wind_speed")
    sym = (period.get("summary") or {}).get("symbol_code")
    amount = (period.get("details") or {}).get("precipitation_amount")
    return Hour(
        time=t,
        temperature=d.get("air_temperature"),
        humidity=d.get("relative_humidity"),
        wind=None if ws is None else ws * 3.6,
        gust=None if d.get("wind_speed_of_gust") is None else d["wind_speed_of_gust"] * 3.6,
        precipitation=None if amount is None else amount / hours,
        precipitation_probability=(period.get("details") or {}).get("probability_of_precipitation"),
        uv=d.get("ultraviolet_index_clear_sky"),
        uv_clear_sky=d.get("ultraviolet_index_clear_sky") is not None,
        cloud=d.get("cloud_area_fraction"),
        is_day=None if sym is None else (False if sym.endswith("_night") else (True if sym.endswith("_day") else None)),
        weather_code=symbol_to_wmo(sym),
        sources=[SOURCE_ID],
        coarse=hours > 1,
    )


def _lerp(a, b, f):
    if a is None or b is None:
        return a if b is None else (b if a is None else None)
    return a + (b - a) * f


def parse(payload: dict, tz: str) -> tuple[list[Hour], str | None]:
    """Hourly series. The hourly part is used as is; the 6-hourly tail
    (beyond about 66 h) is expanded to hours: instant values are linearly
    interpolated, the 6-hour rain total is spread evenly, and those hours are
    flagged `coarse` so confidence reflects the lower resolution."""
    props = payload.get("properties") or {}
    series = props.get("timeseries")
    if not isinstance(series, list) or not series:
        raise ValueError("met.no: no timeseries")
    hz = ZoneInfo(tz)
    out: list[Hour] = []
    for i, entry in enumerate(series):
        data = entry.get("data", {})
        t = datetime.fromisoformat(entry["time"].replace("Z", "+00:00")).astimezone(hz)
        n1 = data.get("next_1_hours")
        if n1 is not None:
            out.append(_hour_from(entry, t, n1, 1))
            continue
        n6 = data.get("next_6_hours")
        if n6 is None:
            break
        base = _hour_from(entry, t, n6, 6)
        nxt = series[i + 1] if i + 1 < len(series) else None
        nd = (nxt or {}).get("data", {}).get("instant", {}).get("details", {})
        for k in range(6):
            f = k / 6
            h = Hour(**{**base.__dict__, "sources": [SOURCE_ID], "disagreements": []})
            h.time = t + timedelta(hours=k)
            h.temperature = _lerp(base.temperature, nd.get("air_temperature"), f)
            h.humidity = _lerp(base.humidity, nd.get("relative_humidity"), f)
            nws = nd.get("wind_speed")
            h.wind = _lerp(base.wind, None if nws is None else nws * 3.6, f)
            h.uv = None if base.uv is None else base.uv  # clear-sky, rarely present in the tail
            h.is_day = None if base.is_day is None else (6 <= h.time.hour < 18)
            out.append(h)
    return out, (props.get("meta") or {}).get("updated_at")


def fetch(locations: list[dict], tz: str, pause: float = 0.2) -> tuple[dict[str, list[Hour]], dict[str, str | None], dict[str, str]]:
    """Return ({id: hours}, {id: updated_at}, {id: error}) - per-location failures are isolated."""
    hours, updated, errors = {}, {}, {}
    for loc in locations:
        try:
            payload, _ = get_json(URL.format(lat=loc["lat"], lon=loc["lon"]))
            hours[loc["id"]], updated[loc["id"]] = parse(payload, tz)
        except Exception as e:  # noqa: BLE001 - logged and isolated per location
            errors[loc["id"]] = f"{type(e).__name__}: {e}"
        time.sleep(pause)  # far below the 20 req/s limit
    return hours, updated, errors
