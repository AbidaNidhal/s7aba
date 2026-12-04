"""Separate decision models: rain, sun (UV), wind.

Each takes the hours of one daytime window and returns a plain dict. Each
returns decision "unknown" rather than guessing when its inputs are missing.
"""
from __future__ import annotations

from typing import Optional

from ..models import Hour
from .rules import Rules

RAIN_ORDER = ["none", "foldable", "umbrella", "raincoat"]


def _max(values) -> Optional[float]:
    vals = [v for v in values if v is not None]
    return max(vals) if vals else None


# --------------------------------------------------------------------- rain
def rain_decision(hours: list[Hour], rules: Rules, max_gust: Optional[float]) -> dict:
    r = rules.rain
    if not hours:
        return {"decision": "unknown", "reason": "no_hours"}
    amounts = [h.precipitation for h in hours]
    probs = [h.precipitation_probability for h in hours]
    have_amount = sum(a is not None for a in amounts)
    have_prob = sum(p is not None for p in probs)

    levels = [h.official_rain_level for h in hours if h.official_rain_level is not None]
    if have_amount < len(hours) * 0.75:
        if levels and len(levels) == len(hours):
            # Only the official INM rain level is known: use it directly.
            lvl = max(levels)
            return {"decision": ["none", "foldable", "umbrella", "umbrella"][lvl],
                    "official_level": lvl, "reason": "official_only",
                    "max_probability": None, "total_mm": None, "wet_hours": None,
                    "peak_rate_mm_h": None, "raincoat_cause": None}
        # Too little data: never claim "no umbrella".
        return {"decision": "unknown", "reason": "precipitation_missing", "official_level": None,
                "max_probability": _max(probs), "total_mm": None,
                "wet_hours": None, "peak_rate_mm_h": None}

    total = round(sum(a for a in amounts if a is not None), 1)
    peak = _max(amounts) or 0.0
    max_p = _max(probs)
    prob_known = have_prob >= len(hours) * 0.75

    def p_or_assume(p: Optional[float], a: Optional[float]) -> float:
        # Without a probability, a modelled amount counts as a 50 % signal:
        # enough to say "possible", never enough to say "likely" alone.
        if p is not None:
            return p
        return 50.0 if (a or 0) >= r["wet_hour_amount_mm"] else 0.0

    eff_probs = [p_or_assume(p, a) for p, a in zip(probs, amounts)]
    eff_max_p = max(eff_probs)
    wet_hours = sum(1 for p, a in zip(eff_probs, amounts)
                    if a is not None and a >= r["wet_hour_amount_mm"]
                    and p >= r["wet_hour_probability"])
    moderate_hour = any(a is not None and a >= r["moderate_rate_mm_h"]
                        and p >= r["wet_hour_probability"]
                        for p, a in zip(eff_probs, amounts))
    heavy_hour = any(a is not None and a >= r["heavy_rate_mm_h"]
                     and p >= r["wet_hour_probability"]
                     for p, a in zip(eff_probs, amounts))

    cause = None
    if eff_max_p < r["possible_probability"] or total < r["possible_total_mm"]:
        decision = "none"
    else:
        likely = ((prob_known and eff_max_p >= r["likely_probability"]
                   and total >= r["likely_total_mm"]) or moderate_hour)
        if not likely:
            decision = "foldable"
        else:
            gusty = max_gust is not None and max_gust >= rules.wind["umbrella_gust_kmh"]
            long_rain = wet_hours >= r["long_rain_hours"]
            decision = "raincoat" if (gusty or heavy_hour or long_rain) else "umbrella"
            if decision == "raincoat":
                cause = "rain_heavy" if heavy_hour else ("rain_wind" if gusty else "rain_long")

    # Official INM rain level (0-3) for these hours, if any. It can raise the
    # decision (INM is the reference forecast). If INM covers every hour and
    # calls them all dry, a model-only "umbrella" is lowered to "foldable".
    official_max = max(levels) if levels else None
    if official_max is not None:
        floor = {0: "none", 1: "foldable", 2: "umbrella", 3: "umbrella"}[official_max]
        if RAIN_ORDER.index(floor) > RAIN_ORDER.index(decision):
            decision = floor
            gusty = max_gust is not None and max_gust >= rules.wind["umbrella_gust_kmh"]
            if decision == "umbrella" and (gusty or official_max == 3 and wet_hours >= r["long_rain_hours"]):
                decision = "raincoat"
                cause = "rain_wind" if gusty else "rain_long"
        elif official_max == 0 and len(levels) == len(hours) and decision in ("umbrella", "raincoat"):
            decision = "foldable"
            cause = None

    return {
        "decision": decision,
        "official_level": official_max,
        "reason": None if prob_known else "probability_missing",
        "max_probability": max_p,
        "total_mm": total,
        "wet_hours": wet_hours,
        "peak_rate_mm_h": round(peak, 1),
        "raincoat_cause": cause,
    }


# ---------------------------------------------------------------------- sun
def uv_category(uv: float, rules: Rules) -> str:
    u = rules.uv
    if uv >= u["extreme"]:
        return "extreme"
    if uv >= u["very_high"]:
        return "very_high"
    if uv >= u["high"]:
        return "high"
    if uv >= u["moderate"]:
        return "moderate"
    return "low"


def sun_decision(hours: list[Hour], rules: Rules) -> dict:
    u = rules.uv
    lo, hi = u["window"]
    window = [h for h in hours if lo <= h.hour < hi]
    uvs = [h.uv for h in window if h.uv is not None]
    if not window or len(uvs) < len(window) * 0.5:
        return {"decision": "unknown", "uv_max": None, "category": None,
                "sunglasses": None, "sunscreen": None, "hat": None,
                "avoid_midday_sun": None, "clear_sky_bound": False}
    uv_max = round(max(uvs), 1)
    clear_sky = any(h.uv_clear_sky for h in window if h.uv is not None)
    cat = uv_category(uv_max, rules)
    clouds = [h.cloud for h in window if h.cloud is not None]
    bright = bool(clouds) and min(clouds) <= u["sunglasses_max_cloud"]

    protect = uv_max >= u["moderate"]
    return {
        "decision": "protect" if protect else "low",
        "uv_max": uv_max,
        "category": cat,
        # WHO: sun protection from UV 3; sunglasses also useful on bright days.
        "sunglasses": protect or bright,
        "sunscreen": None if not protect else ("spf50" if uv_max >= u["high"] else "spf30"),
        "hat": uv_max >= u["high"],
        "avoid_midday_sun": uv_max >= u["very_high"],
        "clear_sky_bound": clear_sky,
    }


# --------------------------------------------------------------------- wind
def wind_decision(hours: list[Hour], rules: Rules, feels_min: Optional[float]) -> dict:
    w = rules.wind
    winds = [h.wind for h in hours if h.wind is not None]
    gusts = [h.gust for h in hours if h.gust is not None]
    if not winds:
        return {"decision": "unknown", "max_wind_kmh": None, "max_gust_kmh": None,
                "windbreaker": None, "umbrella_impractical": None, "avoid_flowy": None}
    mw = round(max(winds))
    mg = round(max(gusts)) if gusts else None
    g = mg if mg is not None else mw  # no gust data: mean wind is a lower bound
    if g >= w["dangerous_gust_kmh"]:
        level = "dangerous"
    elif g >= w["uncomfortable_gust_kmh"]:
        level = "very_windy"
    elif mw >= w["windbreaker_kmh"] or g >= w["windbreaker_gust_kmh"]:
        level = "windy"
    elif mw >= w["breezy_kmh"]:
        level = "breezy"
    else:
        level = "calm"
    cool = feels_min is None or feels_min <= w["windbreaker_max_feels"]
    return {
        "decision": level,
        "max_wind_kmh": mw,
        "max_gust_kmh": mg,
        "windbreaker": level in ("windy", "very_windy", "dangerous") and cool,
        "umbrella_impractical": g >= w["umbrella_gust_kmh"],
        "avoid_flowy": g >= w["flowy_gust_kmh"],
        "gust_data": mg is not None,
    }
