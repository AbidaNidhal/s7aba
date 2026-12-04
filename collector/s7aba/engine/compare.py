"""Day-to-day comparison ("is tomorrow like today?").

People judge tomorrow against today. Each published day gets a `summary`
(whole-day values) and, from the second day on, `vs_previous_day`.

Today's summary is the hard case: later in the day the forecast no longer
holds the morning and afternoon. So today's summary is merged with the
summary of the same date in the previously published file, and INM's
official min/max for today when available. The summary records which
periods it covers; a temperature comparison on the feels-like scale needs
the afternoon on both sides, otherwise air temperature max/min from INM is
used, otherwise no temperature comparison is made. Nothing is guessed.
"""
from __future__ import annotations

from typing import Optional

from .decisions import RAIN_ORDER
from .rules import Rules

WIND_ORDER = ["calm", "breezy", "windy", "very_windy", "dangerous"]
SKY_RANK = {"clear": 0, "partly_cloudy": 1, "cloudy": 2, "fog": 2,
            "showers": 3, "rain": 3, "snow": 3, "thunder": 3}
UV_ORDER = ["low", "moderate", "high", "very_high", "extreme"]


def _mx(*xs):
    xs = [x for x in xs if x is not None]
    return max(xs) if xs else None


def _mn(*xs):
    xs = [x for x in xs if x is not None]
    return min(xs) if xs else None


def summary(day: dict, rules: Rules, official: Optional[list[dict]] = None) -> Optional[dict]:
    """Whole-day values of one day document (or None if unavailable)."""
    if not day.get("available"):
        return None
    s = {
        "covered": sorted(day.get("periods", {}).keys()),
        "temp_min": day.get("temp_min"), "temp_max": day.get("temp_max"),
        "feels_min": day.get("feels_min"), "feels_max": day.get("feels_max"),
        "level": day["outfit"]["level"],
        "rain": day["rain"]["decision"],
        "wind": day["wind"]["decision"],
        "gust": day["wind"].get("max_gust_kmh") or day["wind"].get("max_wind_kmh"),
        "uv": day["sun"].get("category"),
        "condition": day.get("condition"),
        "official_tmin": None, "official_tmax": None,
    }
    for o in official or []:
        s["official_tmin"] = _mn(s["official_tmin"], o.get("tmin"))
        s["official_tmax"] = _mx(s["official_tmax"], o.get("tmax"))
    return s


def merge_summary(old: Optional[dict], new: Optional[dict], rules: Rules) -> Optional[dict]:
    """Same date, earlier run + this run: keep the widest view of the day."""
    if not old:
        return new
    if not new:
        return old
    levels = [lv.id for lv in rules.levels]
    # The outfit level is the warmest-period level: take it from the run that
    # covered more of the day (ties: the newer run).
    base = old if len(old.get("covered", [])) > len(new.get("covered", [])) else new

    def worse(order, a, b):
        known = [x for x in (a, b) if x in order]
        return max(known, key=order.index) if known else (a or b)

    return {
        "covered": sorted(set(old.get("covered", [])) | set(new.get("covered", []))),
        "temp_min": _mn(old.get("temp_min"), new.get("temp_min")),
        "temp_max": _mx(old.get("temp_max"), new.get("temp_max")),
        "feels_min": _mn(old.get("feels_min"), new.get("feels_min")),
        "feels_max": _mx(old.get("feels_max"), new.get("feels_max")),
        "level": base.get("level") if base.get("level") in levels else new.get("level"),
        "rain": worse(RAIN_ORDER, old.get("rain"), new.get("rain")),
        "wind": worse(WIND_ORDER, old.get("wind"), new.get("wind")),
        "gust": _mx(old.get("gust"), new.get("gust")),
        "uv": worse(UV_ORDER, old.get("uv"), new.get("uv")),
        "condition": base.get("condition"),
        "official_tmin": _mn(old.get("official_tmin"), new.get("official_tmin")),
        "official_tmax": _mx(old.get("official_tmax"), new.get("official_tmax")),
    }


def compare(prev: Optional[dict], cur: Optional[dict], rules: Rules) -> Optional[dict]:
    """Compare `cur` with the day before (`prev`). None if either is missing."""
    if not prev or not cur:
        return None
    c = rules.compare
    out: dict = {"messages": []}
    msgs = out["messages"]

    # ---- temperature
    temp = None
    if "afternoon" in prev.get("covered", []) and "afternoon" in cur.get("covered", []) \
            and prev.get("feels_max") is not None and cur.get("feels_max") is not None:
        temp = {"basis": "feels", "delta": round(cur["feels_max"] - prev["feels_max"], 1)}
    else:
        a = prev.get("official_tmax") if prev.get("official_tmax") is not None else None
        b = cur.get("official_tmax") if cur.get("official_tmax") is not None else cur.get("temp_max")
        if a is not None and b is not None:
            temp = {"basis": "air", "delta": round(b - a, 1)}
    if temp:
        d = temp["delta"]
        temp["trend"] = "similar" if abs(d) < c["similar_c"] else ("warmer" if d > 0 else "colder")
        temp["much"] = abs(d) >= c["much_c"]
        out["temp"] = temp
        key = {"similar": "similar_temp"}.get(temp["trend"],
                                               ("much_" if temp["much"] else "") + temp["trend"])
        msgs.append({"key": key, "delta": abs(round(d))})

    # ---- outfit level (only when both outfits are full-day)
    levels = [lv.id for lv in rules.levels]
    if temp and temp["basis"] == "feels" and prev.get("level") in levels and cur.get("level") in levels:
        diff = levels.index(cur["level"]) - levels.index(prev["level"])
        out["level_change"] = diff
        msgs.append({"key": "same_outfit" if diff == 0 else ("warmer_outfit" if diff > 0 else "lighter_outfit")})

    # ---- rain
    pr, cr = prev.get("rain"), cur.get("rain")
    if pr in RAIN_ORDER and cr in RAIN_ORDER:
        wet_p, wet_c = RAIN_ORDER.index(pr) >= 2, RAIN_ORDER.index(cr) >= 2
        rain = "starts" if wet_c and not wet_p else "stops" if wet_p and not wet_c else \
            "continues" if wet_c else "dry"
        out["rain"] = rain
        if rain != "dry":
            msgs.append({"key": {"starts": "rain_starts", "stops": "rain_stops", "continues": "rain_continues"}[rain]})

    # ---- wind
    pw, cw = prev.get("wind"), cur.get("wind")
    if pw in WIND_ORDER and cw in WIND_ORDER:
        dc = WIND_ORDER.index(cw) - WIND_ORDER.index(pw)
        dg = (cur["gust"] - prev["gust"]) if cur.get("gust") is not None and prev.get("gust") is not None else 0
        wind = "windier" if (dc > 0 or dg >= c["gust_kmh"]) and dc >= 0 else \
            "calmer" if (dc < 0 or dg <= -c["gust_kmh"]) and dc <= 0 else "similar"
        out["wind"] = wind
        if wind != "similar":
            msgs.append({"key": wind})

    # ---- sky
    ps, cs = SKY_RANK.get(prev.get("condition")), SKY_RANK.get(cur.get("condition"))
    if ps is not None and cs is not None and out.get("rain") in (None, "dry"):
        if cs - ps >= 2:
            out["sky"] = "cloudier"
            msgs.append({"key": "cloudier"})
        elif ps - cs >= 2:
            out["sky"] = "sunnier"
            msgs.append({"key": "sunnier"})
    return out
