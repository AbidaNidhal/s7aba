"""Combine thermal, rain, sun and wind models into one daily recommendation.

Output is language-neutral: ids and message keys only. The app turns them
into words in Arabic, French or English and into garments for the chosen
presentation and style. The weather decision never depends on gender.
"""
from __future__ import annotations

from statistics import mean
from typing import Optional

from ..models import Hour
from .decisions import RAIN_ORDER, rain_decision, sun_decision, wind_decision
from .rules import Level, Rules
from .fabrics import fabric_advice
from .thermal import effective_temperature, thermal_inputs_complete

PERIOD_ORDER = ["morning", "afternoon", "evening"]
CARRY_LAYERS = {"light_jacket", "sweater", "long_sleeve", "warm_jacket", "coat", "windbreaker"}


def _r(x: Optional[float], nd: int = 1) -> Optional[float]:
    return None if x is None else round(x, nd)


CONDITION_SEVERITY = ["clear", "partly_cloudy", "cloudy", "fog", "showers", "rain", "snow", "thunder"]


def condition_of(hours: list[Hour], rain: dict) -> str:
    """Single icon-level condition for a set of hours.

    INM's official pictogram wins when present (most severe slot of the
    period); otherwise WMO codes and cloud cover from the model are used.
    """
    official = [h.official_condition for h in hours if h.official_condition and h.official_condition != "unknown"]
    if official:
        return max(official, key=lambda c: CONDITION_SEVERITY.index(c) if c in CONDITION_SEVERITY else -1)
    codes = [h.weather_code for h in hours if h.weather_code is not None]
    if any(c >= 95 for c in codes):
        return "thunder"
    if any(71 <= c <= 77 or c in (85, 86) for c in codes):
        return "snow"
    if rain.get("decision") in ("umbrella", "raincoat"):
        return "rain"
    if rain.get("decision") == "foldable":
        return "showers"
    if codes and sum(c in (45, 48) for c in codes) >= max(2, len(codes) // 3):
        return "fog"
    clouds = [h.cloud for h in hours if h.cloud is not None]
    if clouds:
        c = mean(clouds)
    elif codes:
        c = mean({0: 5, 1: 20, 2: 50, 3: 90}.get(x, 60) for x in codes)
    else:
        return "unknown"
    if c < 25:
        return "clear"
    if c < 70:
        return "partly_cloudy"
    return "cloudy"


def hour_summary(h: Hour, rules: Rules) -> dict:
    eff = effective_temperature(h, rules)
    single_rain = {"decision": "none"}
    if h.precipitation is not None and h.precipitation >= rules.rain["wet_hour_amount_mm"]:
        p = h.precipitation_probability
        if p is None or p >= rules.rain["wet_hour_probability"]:
            single_rain = {"decision": "umbrella" if h.precipitation >= rules.rain["moderate_rate_mm_h"] else "foldable"}
    return {
        "time": h.time.isoformat(timespec="minutes"),
        "temp": _r(h.temperature),
        "feels": _r(eff),
        "level": rules.level_for(eff).id if eff is not None else None,
        "precip_prob": _r(h.precipitation_probability, 0),
        "precip_mm": _r(h.precipitation),
        "wind": _r(h.wind, 0),
        "gust": _r(h.gust, 0),
        "uv": _r(h.uv),
        "condition": condition_of([h], single_rain),
        "is_day": h.is_day,
    }


def _period_hours(hours: list[Hour], rules: Rules) -> dict[str, list[Hour]]:
    out: dict[str, list[Hour]] = {}
    for name in PERIOD_ORDER:
        lo, hi = rules.periods[name]
        sel = [h for h in hours if lo <= h.hour < hi]
        if sel:
            out[name] = sel
    return out


def _footwear(base: Level, coldest: Level, rain: str, rules: Rules) -> str:
    if rain in ("umbrella", "raincoat"):
        return "waterproof_shoes"
    sandals_max = rules.level_by_id(rules.footwear["sandals_min_level"]).index
    boots_min = rules.level_by_id(rules.footwear["boots_max_level"]).index
    if coldest.index >= boots_min:
        return "boots"
    if coldest.index <= sandals_max and rain == "none":
        return "sandals"
    return "sneakers"


def recommend_day(date_iso: str, hours: list[Hour], rules: Rules) -> dict:
    """Recommendation for one calendar day from its local hours."""
    periods = _period_hours(hours, rules)
    daytime = [h for hs in periods.values() for h in hs]
    notes: list[str] = []

    # ---- thermal per period
    period_out: dict[str, dict] = {}
    period_levels: dict[str, Level] = {}
    for name, hs in periods.items():
        effs = [e for e in (effective_temperature(h, rules) for h in hs) if e is not None]
        if not effs:
            continue
        # Dress for the cooler part of the period: lower quartile, not mean.
        effs_sorted = sorted(effs)
        feels = effs_sorted[len(effs_sorted) // 4]
        lv = rules.level_for(feels)
        period_levels[name] = lv
        period_out[name] = {"feels": _r(feels), "level": lv.id,
                            "temp": _r(mean(h.temperature for h in hs if h.temperature is not None))}

    temps = [h.temperature for h in hours if h.temperature is not None]
    if not period_levels or len(temps) < len(hours) * 0.5:
        return {
            "date": date_iso,
            "available": False,
            "confidence": {"overall": "none", "notes": ["temperature_missing"]},
            "mascot": "unknown",
            "messages": [{"key": "data_unavailable"}],
        }
    if any(not thermal_inputs_complete(h) for h in daytime):
        notes.append("thermal_partial")

    # Base outfit = warmest period (what you wear most of the day);
    # colder periods produce a "carry" layer, not a heavier base.
    base_name = min(period_levels, key=lambda n: period_levels[n].index)
    base = period_levels[base_name]
    coldest_name = max(period_levels, key=lambda n: period_levels[n].index)
    coldest = period_levels[coldest_name]
    feels_values = [p["feels"] for p in period_out.values()]
    feels_min, feels_max = min(feels_values), max(feels_values)

    # ---- separate models
    wind = wind_decision(daytime, rules, feels_min)
    rain = rain_decision(daytime, rules, wind.get("max_gust_kmh"))
    sun = sun_decision(daytime, rules)

    if rain["decision"] == "unknown":
        notes.append("precipitation_missing")
    elif rain.get("reason") == "probability_missing":
        notes.append("precipitation_probability_missing")
    if sun["decision"] == "unknown":
        notes.append("uv_missing")
    elif sun.get("clear_sky_bound"):
        notes.append("uv_clear_sky_bound")
    if wind["decision"] != "unknown" and not wind.get("gust_data"):
        notes.append("gust_missing")
    if any(h.disagreements for h in daytime):
        notes.append("sources_disagree")
    if not any("inm" in h.sources for h in daytime):
        notes.append("official_unavailable")
    if any(h.coarse for h in daytime):
        notes.append("coarse_time_resolution")

    # ---- outfit slots
    outer = base.outer
    modifiers: list[str] = []
    if wind.get("windbreaker"):
        modifiers.append("windproof")
        if outer == "none":
            outer = "windbreaker"
    if rain["decision"] in ("umbrella", "raincoat"):
        modifiers.append("waterproof")
        if rain["decision"] == "raincoat":
            outer = "raincoat"
    if wind.get("avoid_flowy"):
        modifiers.append("avoid_flowy")
    if feels_max is not None and feels_max >= rules.heat["water_feels"]:
        modifiers.append("breathable")

    carry = None
    gap = coldest.index - base.index
    if coldest_name != base_name and gap >= rules.thermal["carry_layer_level_gap"]:
        when = [n for n in PERIOD_ORDER
                if n in period_levels and period_levels[n].index > base.index]
        carry_item = coldest.outer if coldest.outer != "none" else coldest.top
        if carry_item in (outer, base.top):
            carry_item = "light_jacket" if outer != "light_jacket" else "sweater"
        # Between the T-shirt levels (very_light / light / everyday) the
        # difference is the bottoms, not a layer to carry: no carry item.
        if carry_item not in CARRY_LAYERS:
            carry_item = None
        if carry_item:
            carry = {"item": carry_item, "when": when, "level": coldest.id}

    footwear = _footwear(base, coldest, rain["decision"], rules)
    hum = [h.humidity for h in daytime if 9 <= h.hour < 18 and h.humidity is not None]
    fabrics = fabric_advice(feels_min, feels_max, round(mean(hum), 1) if hum else None,
                            rain["decision"], wind, sun, rules)

    # ---- accessories, each with a reason
    acc: list[dict] = []
    if sun.get("sunglasses"):
        acc.append({"id": "sunglasses", "reason": "uv_" + sun["category"] if sun["uv_max"] >= rules.uv["moderate"] else "bright", "uv": sun["uv_max"]})
    if sun.get("sunscreen"):
        acc.append({"id": "sunscreen", "reason": "uv_" + sun["category"], "uv": sun["uv_max"], "spf": sun["sunscreen"]})
    if sun.get("hat") and not wind.get("avoid_flowy"):
        acc.append({"id": "cap", "reason": "uv_" + sun["category"], "uv": sun["uv_max"]})
    if rain["decision"] == "foldable":
        acc.append({"id": "umbrella_small", "reason": "rain_possible", "prob": rain["max_probability"], "mm": rain["total_mm"]})
    elif rain["decision"] == "umbrella":
        if wind.get("umbrella_impractical"):
            acc.append({"id": "raincoat", "reason": "rain_wind", "prob": rain["max_probability"], "mm": rain["total_mm"]})
        else:
            acc.append({"id": "umbrella", "reason": "rain_likely", "prob": rain["max_probability"], "mm": rain["total_mm"]})
    elif rain["decision"] == "raincoat":
        acc.append({"id": "raincoat", "reason": rain["raincoat_cause"], "prob": rain["max_probability"], "mm": rain["total_mm"]})
        if not wind.get("umbrella_impractical"):
            acc.append({"id": "umbrella", "reason": "rain_likely", "prob": rain["max_probability"], "mm": rain["total_mm"]})
    if feels_min is not None and feels_min <= rules.cold["scarf_feels"]:
        acc.append({"id": "scarf", "reason": "cold", "feels": feels_min})
    if feels_min is not None and feels_min <= rules.cold["gloves_feels"]:
        acc.append({"id": "gloves", "reason": "very_cold", "feels": feels_min})
    if feels_max is not None and feels_max >= rules.heat["water_feels"]:
        acc.append({"id": "water", "reason": "heat", "feels": feels_max})
    if carry:
        acc.append({"id": "jacket", "reason": "carry_" + carry["when"][0], "item": carry["item"]})

    # ---- messages, most important first
    msgs: list[dict] = []
    rd = rain["decision"]
    if rd == "raincoat":
        msgs.append({"key": "rain_raincoat"})
    elif rd == "umbrella":
        msgs.append({"key": "rain_umbrella_wind" if wind.get("umbrella_impractical") else "rain_umbrella"})
    elif rd == "foldable":
        msgs.append({"key": "rain_foldable"})
    elif rd == "unknown":
        msgs.append({"key": "rain_unknown"})
    if wind["decision"] in ("very_windy", "dangerous"):
        msgs.append({"key": "wind_" + wind["decision"], "gust": wind["max_gust_kmh"]})
    if carry:
        msgs.append({"key": "carry_" + carry["when"][0], "item": carry["item"]})
    if feels_max is not None and feels_max >= rules.heat["heat_caution_feels"]:
        msgs.append({"key": "heat_caution"})
    if sun.get("avoid_midday_sun"):
        msgs.append({"key": "uv_very_high"})
    elif sun.get("category") == "high":
        msgs.append({"key": "uv_high"})
    elif sun.get("category") == "moderate":
        msgs.append({"key": "uv_moderate"})
    if wind["decision"] == "windy":
        msgs.append({"key": "wind_windy"})
    perfect = (base.id in ("everyday", "long_sleeves") and rd == "none"
               and wind["decision"] in ("calm", "breezy") and carry is None)
    if perfect:
        msgs.insert(0, {"key": "perfect_day"})
    if rd == "none" and not perfect:
        msgs.append({"key": "rain_none"})

    # ---- mascot
    cond = condition_of(daytime, rain)
    if rd in ("umbrella", "raincoat") or cond == "thunder":
        mascot = "rainy"
    elif wind["decision"] in ("windy", "very_windy", "dangerous"):
        mascot = "windy"
    elif feels_max is not None and feels_max >= rules.heat["heat_caution_feels"]:
        mascot = "hot"
    elif base.index >= rules.level_by_id("warm_jacket").index or (feels_min is not None and feels_min <= rules.cold["scarf_feels"]):
        mascot = "cold"
    elif perfect:
        mascot = "happy"
    elif cond == "clear" or (sun.get("category") in ("high", "very_high", "extreme")):
        mascot = "sunny"
    elif cond in ("cloudy", "fog", "showers"):
        mascot = "cloudy"
    else:
        mascot = "happy"

    # ---- confidence
    # Permanent gaps of the source mix (no rain probability, clear-sky UV)
    # are listed but do not by themselves lower confidence below "high".
    structural = {"precipitation_probability_missing", "uv_clear_sky_bound", "gust_missing"}
    serious = {"precipitation_missing", "thermal_partial"}
    if serious & set(notes):
        overall = "low"
    elif set(notes) - structural:
        overall = "medium"
    else:
        overall = "high"

    return {
        "date": date_iso,
        "available": True,
        "condition": cond,
        "temp_min": _r(min(temps)),
        "temp_max": _r(max(temps)),
        "feels_min": _r(feels_min),
        "feels_max": _r(feels_max),
        "outfit": {
            "level": base.id,
            "clo": base.clo,
            "top": base.top,
            "bottom": base.bottom,
            "outer": outer,
            "footwear": footwear,
            "modifiers": modifiers,
            "carry": carry,
            "fabrics": fabrics,
        },
        "periods": period_out,
        "rain": rain,
        "sun": sun,
        "wind": wind,
        "accessories": acc,
        "messages": msgs,
        "mascot": mascot,
        "confidence": {"overall": overall, "notes": notes},
    }
