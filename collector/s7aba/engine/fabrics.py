"""Fabric advice for one day. See docs/ENGINE.md section 9.

Input: the day's effective-temperature range, mean daytime humidity, and the
rain, wind and sun decisions already made. Output: a short ordered list of
{"id", "use": "prefer"|"avoid", "reason"}. Weather decides; presentation and
style never change it. Missing humidity only removes the humidity-based
items; it never guesses.
"""
from __future__ import annotations

from typing import Optional

from .rules import Rules


def fabric_advice(feels_min: Optional[float], feels_max: Optional[float], humidity: Optional[float],
                  rain: str, wind: dict, sun: dict, rules: Rules) -> list[dict]:
    f = rules.fabrics
    out: list[dict] = []

    def add(fid: str, reason: str, use: str = "prefer"):
        if not any(x["id"] == fid for x in out):
            out.append({"id": fid, "use": use, "reason": reason})

    wet = rain in ("umbrella", "raincoat")
    # Protection first: these are the items that matter most when they apply.
    if wet:
        add("waterproof_shell", "rain")
    if wind.get("windbreaker"):
        add("windproof_shell", "wind")

    if feels_min is not None and feels_max is not None:
        if feels_max >= f["hot_feels"]:
            if humidity is not None and humidity >= f["humid_rh"]:
                add("linen", "hot_humid")
                add("cotton", "hot_humid")
                add("synthetic", "traps_sweat", use="avoid")
            else:
                add("linen", "hot")
                add("cotton", "hot")
        if feels_min < f["cold_feels"]:
            add("insulated", "cold")
            add("wool", "cold")
            add("fleece", "cold")
        elif feels_min < f["cool_feels"]:
            add("wool", "cool")
            add("fleece", "cool")
        elif feels_min >= f["warm_feels"] and feels_max < f["hot_feels"]:
            add("cotton", "mild")
        if feels_min < f["cool_feels"] and (wet or (humidity is not None and humidity >= f["damp_rh"])):
            add("cotton", "stays_damp", use="avoid")
        elif wet:
            add("quick_dry", "rain")

    uv = sun.get("uv_max")
    if uv is not None and uv >= f["uv_tight_weave"]:
        add("tight_weave", "strong_sun")

    # Keep the limit, but never drop an "avoid" item before a "prefer" item
    # of lower priority: avoid items are short and specific.
    prefer = [x for x in out if x["use"] == "prefer"]
    avoid = [x for x in out if x["use"] == "avoid"]
    keep = max(1, f["max_items"] - len(avoid))
    return prefer[:keep] + avoid
