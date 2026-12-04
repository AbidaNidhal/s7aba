"""Thermal comfort: apparent temperature and effective temperature.

Formulas (documented in docs/ENGINE.md):

* Water vapour pressure e (hPa), Magnus form used by the Australian Bureau of
  Meteorology:  e = RH/100 * 6.105 * exp(17.27 * Ta / (237.7 + Ta))
* Steadman (1994) apparent temperature, shade:
      AT = Ta + 0.33 e - 0.70 v - 4.00
* Steadman (1994) apparent temperature, with absorbed radiation Q (W/m2):
      AT = Ta + 0.348 e - 0.70 v + 0.70 Q / (v + 10) - 4.25
  v is wind speed in m/s at 10 m.

Effective temperature = shade AT + sun_exposure_weight * min(sun bonus, cap)
                        - wet penalty (only when rain is likely and cool).
"""
from __future__ import annotations

import math
from typing import Optional

from ..models import Hour
from .rules import Rules


def vapour_pressure_hpa(temp_c: float, rh_pct: float) -> float:
    return rh_pct / 100.0 * 6.105 * math.exp(17.27 * temp_c / (237.7 + temp_c))


def apparent_temperature_shade(temp_c: float, rh_pct: float, wind_kmh: float) -> float:
    v = wind_kmh / 3.6
    e = vapour_pressure_hpa(temp_c, rh_pct)
    return temp_c + 0.33 * e - 0.70 * v - 4.00


def apparent_temperature_sun(temp_c: float, rh_pct: float, wind_kmh: float,
                             absorbed_w_m2: float) -> float:
    v = wind_kmh / 3.6
    e = vapour_pressure_hpa(temp_c, rh_pct)
    return temp_c + 0.348 * e - 0.70 * v + 0.70 * absorbed_w_m2 / (v + 10.0) - 4.25


def _humidity_for_thermal(temp_c: float, rh: float, rules: Rules) -> float:
    if temp_c < rules.thermal["humidity_neutral_below"]:
        return min(rh, 50.0)
    return rh


def effective_temperature(h: Hour, rules: Rules) -> Optional[float]:
    """Temperature that drives the clothing level, or None if unknown.

    Air temperature is required. A missing humidity or wind value is replaced
    by a neutral assumption (RH 50 %, calm) only inside this calculation; it
    is never published, and the day's confidence drops to "low"
    (see `thermal_inputs_complete`).
    """
    if h.temperature is None:
        return None
    t = rules.thermal
    rh = 50.0 if h.humidity is None else _humidity_for_thermal(h.temperature, h.humidity, rules)
    wind = 0.0 if h.wind is None else h.wind
    base = apparent_temperature_shade(h.temperature, rh, wind)

    eff = base
    if (h.radiation is not None and h.radiation > 0 and h.is_day is not False):
        q = t["absorbed_fraction"] * h.radiation
        sun = apparent_temperature_sun(h.temperature, rh, wind, q)
        bonus = max(0.0, min(sun - base, t["max_sun_bonus"]))
        eff = base + t["sun_exposure_weight"] * bonus

    if (h.precipitation is not None and h.precipitation >= t["wet_min_rain_mm"]
            and (h.precipitation_probability is None
                 or h.precipitation_probability >= t["wet_min_probability"])
            and h.temperature <= t["wet_max_temperature"]):
        eff -= t["wet_penalty"]
    return eff


def thermal_inputs_complete(h: Hour) -> bool:
    return h.temperature is not None and h.humidity is not None and h.wind is not None
