"""Merge provider hours into one series per location.

Policy (docs/DATA_SOURCES.md):
* Fields only one provider has (precipitation probability, gusts,
  radiation) come from that provider. Nothing is invented.
* Fields both providers have (temperature, humidity, wind, rain amount) are
  averaged. If they differ by more than the tolerance in rules.toml [merge],
  the hour records a disagreement and the day's confidence drops.
* A gap in the primary provider is filled from the next provider.
* MET Norway UV is clear-sky (an upper bound); used only when no all-sky UV
  exists, and flagged so the app can say so.
"""
from __future__ import annotations

from copy import copy
from typing import Optional

from .models import Hour

SOURCE_PRIORITY = ["open_meteo", "met_norway"]  # add "inm" first once licensed

AVERAGED = {
    "temperature": "temperature_c",
    "humidity": "humidity_pct",
    "wind": "wind_kmh",
    "precipitation": "precipitation_mm",
}
FIRST_AVAILABLE = ["precipitation_probability", "gust", "cloud", "radiation",
                   "is_day", "weather_code"]


def _key(h: Hour) -> str:
    return h.time.strftime("%Y-%m-%dT%H")


def merge_hours(per_source: dict[str, list[Hour]], tolerances: dict) -> list[Hour]:
    order = [s for s in SOURCE_PRIORITY if s in per_source] + \
            [s for s in per_source if s not in SOURCE_PRIORITY]
    index: dict[str, dict[str, Hour]] = {}
    for src in order:
        for h in per_source[src]:
            index.setdefault(_key(h), {})[src] = h

    merged: list[Hour] = []
    for key in sorted(index):
        by_src = index[key]
        srcs = [s for s in order if s in by_src]
        base = copy(by_src[srcs[0]])
        base.sources = list(srcs)
        base.disagreements = []

        for field, tol_name in AVERAGED.items():
            vals = [(s, getattr(by_src[s], field)) for s in srcs
                    if getattr(by_src[s], field) is not None]
            if not vals:
                setattr(base, field, None)
                continue
            nums = [v for _, v in vals]
            setattr(base, field, sum(nums) / len(nums))
            if len(nums) > 1 and max(nums) - min(nums) > tolerances[tol_name]:
                base.disagreements.append(field)

        for field in FIRST_AVAILABLE:
            val: Optional[object] = None
            for s in srcs:
                v = getattr(by_src[s], field)
                if v is not None:
                    val = v
                    break
            setattr(base, field, val)

        # UV: all-sky first, clear-sky bound only as fallback.
        uv, clear = None, False
        for s in srcs:
            h = by_src[s]
            if h.uv is not None and not h.uv_clear_sky:
                uv, clear = h.uv, False
                break
        if uv is None:
            for s in srcs:
                h = by_src[s]
                if h.uv is not None:
                    uv, clear = h.uv, True
                    break
        base.uv, base.uv_clear_sky = uv, clear
        merged.append(base)
    return merged
