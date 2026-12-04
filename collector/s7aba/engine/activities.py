""""Is today a good day to ..." activity verdicts.

Each activity looks at one or more time windows of the day. Each window gets
a verdict and a reason; the activity keeps its best window and names it
(`when`). Rules are checked worst first, so the reason is always the main
problem. Thresholds: rules.toml [activities] plus the shared [rain], [wind]
and [heat] values. A missing input gives "unknown", never a guess.

Verdicts: favorable > uncertain > unfavorable. "postpone" (car wash only)
means today is fine but tomorrow's rain would undo it.
"""
from __future__ import annotations

from dataclasses import dataclass
from statistics import mean
from typing import Callable, Optional

from ..models import Hour
from .decisions import rain_decision
from .rules import Rules
from .thermal import effective_temperature

RANK = {"favorable": 3, "uncertain": 2, "postpone": 2, "unfavorable": 1, "unknown": 0}
ORDER = ["dry_laundry", "wash_car", "walk", "beach", "bicycle", "ventilate",
         "eat_outdoors", "picnic", "outdoor_work"]


@dataclass
class Window:
    name: str
    rain: str                 # none | foldable | umbrella | raincoat | unknown
    feels: Optional[float]    # mean effective temperature
    feels_max: Optional[float]
    temp: Optional[float]     # mean air temperature
    wind: Optional[float]     # max mean wind
    gust: Optional[float]     # max gust (mean wind if no gust data)
    humidity: Optional[float]  # mean RH


def _mean(xs):
    xs = [x for x in xs if x is not None]
    return round(mean(xs), 1) if xs else None


def _max(xs):
    xs = [x for x in xs if x is not None]
    return max(xs) if xs else None


def window(name: str, hours: list[Hour], rules: Rules) -> Optional[Window]:
    if not hours:
        return None
    effs = [effective_temperature(h, rules) for h in hours]
    wind = _max(h.wind for h in hours)
    gust = _max(h.gust for h in hours)
    if gust is None:
        gust = wind
    rain = rain_decision(hours, rules, gust)["decision"]
    return Window(name, rain, _mean(effs), _max(effs), _mean(h.temperature for h in hours),
                  wind, gust, _mean(h.humidity for h in hours))


def _hours_in(hours: list[Hour], lo: int, hi: int) -> list[Hour]:
    return [h for h in hours if lo <= h.hour < hi]


def _v(verdict: str, reason: str, w: Optional[Window] = None, **params) -> dict:
    out = {"verdict": verdict, "reason": reason}
    if w is not None:
        out["when"] = w.name
    out.update({k: v for k, v in params.items() if v is not None})
    return out


# ------------------------------------------------------------------ judges
# Each judge takes one window and returns a verdict dict.

def _walk(w: Window, r: Rules) -> dict:
    a = r.activities
    if w.rain == "unknown" or w.feels is None:
        return _v("unknown", "missing_data", w)
    if w.rain in ("umbrella", "raincoat"):
        return _v("unfavorable", "rain_expected", w)
    if w.gust is not None and w.gust >= r.wind["uncomfortable_gust_kmh"]:
        return _v("unfavorable", "strong_gusts", w, gust=round(w.gust))
    if w.feels >= r.heat["heat_caution_feels"]:
        return _v("unfavorable", "too_hot", w, feels=w.feels)
    if w.feels < a["walk_min_feels"]:
        return _v("unfavorable", "too_cold", w, feels=w.feels)
    if w.rain == "foldable":
        return _v("uncertain", "showers_possible", w)
    if w.feels > a["comfort_max_feels"]:
        return _v("uncertain", "hot", w, feels=w.feels)
    if w.feels < a["comfort_min_feels"]:
        return _v("uncertain", "cool", w, feels=w.feels)
    return _v("favorable", "comfortable", w, feels=w.feels)


def _bicycle(w: Window, r: Rules) -> dict:
    a = r.activities
    if w.rain == "unknown" or w.feels is None or w.wind is None:
        return _v("unknown", "missing_data", w)
    if w.rain in ("umbrella", "raincoat"):
        return _v("unfavorable", "rain_expected", w)
    if w.gust >= a["bike_max_gust_kmh"]:
        return _v("unfavorable", "strong_gusts", w, gust=round(w.gust))
    if w.wind >= r.wind["windbreaker_kmh"]:
        return _v("unfavorable", "strong_wind", w, wind=round(w.wind))
    if w.feels >= r.heat["heat_caution_feels"]:
        return _v("unfavorable", "too_hot", w, feels=w.feels)
    if w.rain == "foldable":
        return _v("uncertain", "showers_possible", w)
    if w.wind >= r.wind["breezy_kmh"]:
        return _v("uncertain", "breezy", w, wind=round(w.wind))
    if w.feels < r.cold["gloves_feels"]:
        return _v("uncertain", "cold", w, feels=w.feels)
    return _v("favorable", "dry_light_wind", w)


def _ventilate(w: Window, r: Rules) -> dict:
    a = r.activities
    if w.temp is None:
        return _v("unknown", "missing_data", w)
    if w.gust is not None and w.gust >= r.wind["uncomfortable_gust_kmh"]:
        return _v("unfavorable", "strong_gusts", w, gust=round(w.gust))
    if w.rain in ("umbrella", "raincoat"):
        return _v("uncertain", "rain_expected", w)
    if w.temp < a["ventilate_min_temp"]:
        return _v("uncertain", "cold_outside", w, temp=w.temp)
    if w.temp > a["ventilate_max_temp"]:
        return _v("uncertain", "hot_outside", w, temp=w.temp)
    return _v("favorable", "mild_outside", w, temp=w.temp)


def _eat_out(w: Window, r: Rules) -> dict:
    a = r.activities
    if w.rain == "unknown" or w.feels is None or w.wind is None:
        return _v("unknown", "missing_data", w)
    if w.rain in ("umbrella", "raincoat"):
        return _v("unfavorable", "rain_expected", w)
    if w.wind >= r.wind["windbreaker_kmh"] or w.gust >= r.wind["flowy_gust_kmh"]:
        return _v("unfavorable", "strong_wind", w, wind=round(w.wind))
    if w.feels < a["eat_out_min_feels"]:
        return _v("unfavorable", "cool", w, feels=w.feels)
    if w.feels >= r.heat["heat_caution_feels"]:
        return _v("unfavorable", "too_hot", w, feels=w.feels)
    if w.rain == "foldable":
        return _v("uncertain", "showers_possible", w)
    if w.wind >= r.wind["breezy_kmh"]:
        return _v("uncertain", "breezy", w, wind=round(w.wind))
    return _v("favorable", "dry_light_wind", w)


def _picnic(w: Window, r: Rules) -> dict:
    a = r.activities
    if w.rain == "unknown" or w.feels is None or w.wind is None:
        return _v("unknown", "missing_data", w)
    if w.rain in ("umbrella", "raincoat"):
        return _v("unfavorable", "rain_expected", w)
    if w.gust >= r.wind["flowy_gust_kmh"]:
        return _v("unfavorable", "strong_gusts", w, gust=round(w.gust))
    if w.feels >= r.heat["heat_caution_feels"]:
        return _v("unfavorable", "too_hot", w, feels=w.feels)
    if w.feels < a["comfort_min_feels"]:
        return _v("unfavorable", "cool", w, feels=w.feels)
    if w.rain == "foldable":
        return _v("uncertain", "afternoon_showers", w)
    if w.feels > a["comfort_max_feels"]:
        return _v("uncertain", "hot", w, feels=w.feels)
    if w.wind >= r.wind["breezy_kmh"]:
        return _v("uncertain", "breezy", w, wind=round(w.wind))
    return _v("favorable", "comfortable", w, feels=w.feels)


def _beach(w: Window, r: Rules) -> dict:
    a = r.activities
    if w.rain == "unknown" or w.feels_max is None or w.wind is None:
        return _v("unknown", "missing_data", w)
    if w.rain in ("umbrella", "raincoat"):
        return _v("unfavorable", "rain_expected", w)
    if w.gust >= a["beach_max_gust_kmh"]:
        return _v("unfavorable", "strong_wind", w, gust=round(w.gust))
    if w.feels_max < a["beach_min_feels"]:
        return _v("unfavorable", "too_cool", w, feels=w.feels_max)
    if w.rain == "foldable":
        return _v("uncertain", "showers_possible", w)
    if w.feels_max >= r.heat["heat_caution_feels"]:
        return _v("uncertain", "very_hot", w, feels=w.feels_max)
    return _v("favorable", "warm_calm", w, feels=w.feels_max)


def _outdoor_work(w: Window, r: Rules) -> dict:
    if w.rain == "unknown" or w.feels is None:
        return _v("unknown", "missing_data", w)
    if w.rain in ("umbrella", "raincoat"):
        return _v("unfavorable", "rain_expected", w)
    if w.gust is not None and w.gust >= r.wind["uncomfortable_gust_kmh"]:
        return _v("unfavorable", "strong_gusts", w, gust=round(w.gust))
    if w.feels >= r.heat["heat_caution_feels"]:
        return _v("unfavorable", "too_hot", w, feels=w.feels)
    if w.rain == "foldable":
        return _v("uncertain", "showers_possible", w)
    if w.feels < r.cold["gloves_feels"]:
        return _v("uncertain", "cold", w, feels=w.feels)
    return _v("favorable", "good_conditions", w)


def _laundry(w: Window, r: Rules) -> dict:
    a = r.activities
    if w.rain == "unknown" or w.humidity is None:
        return _v("unknown", "missing_data", w)
    if w.rain in ("umbrella", "raincoat"):
        return _v("unfavorable", "rain_expected", w)
    if w.humidity > a["laundry_humid_limit"]:
        return _v("unfavorable", "very_humid", w, humidity=round(w.humidity))
    if w.rain == "foldable":
        return _v("uncertain", "showers_possible", w)
    if w.gust is not None and w.gust >= r.wind["uncomfortable_gust_kmh"]:
        return _v("uncertain", "strong_gusts", w, gust=round(w.gust))
    if w.humidity > a["laundry_max_humidity"]:
        return _v("uncertain", "humid", w, humidity=round(w.humidity))
    return _v("favorable", "low_humidity_no_rain", w, humidity=round(w.humidity))


def _wash_car(today: Optional[Window], tomorrow_rain: Optional[str], r: Rules) -> dict:
    if today is None or today.rain == "unknown":
        return _v("unknown", "missing_data")
    if today.rain in ("umbrella", "raincoat"):
        return _v("unfavorable", "rain_today")
    if tomorrow_rain in ("umbrella", "raincoat"):
        return _v("postpone", "rain_tomorrow")
    if today.rain == "foldable":
        return _v("uncertain", "showers_possible")
    if today.gust is not None and today.gust >= r.activities["dust_gust_kmh"]:
        return _v("uncertain", "dusty_wind", gust=round(today.gust))
    if tomorrow_rain is None or tomorrow_rain == "unknown":
        return _v("uncertain", "tomorrow_unknown")
    if tomorrow_rain == "foldable":
        return _v("uncertain", "showers_tomorrow")
    return _v("favorable", "dry_two_days")


# ----------------------------------------------------------------- driver

def _best(windows: list[Optional[Window]], judge: Callable[[Window, Rules], dict], r: Rules) -> dict:
    results = [judge(w, r) for w in windows if w is not None]
    if not results:
        return _v("unknown", "missing_data")
    # Stable: on a tie the earlier window wins (morning before afternoon).
    return max(results, key=lambda x: RANK[x["verdict"]])


def evaluate(hours: list[Hour], rules: Rules, tomorrow_rain: Optional[str] = None) -> list[dict]:
    """Activity verdicts for one day's local hours.

    `tomorrow_rain` is the next day's rain decision (or None when the next
    day is not in the forecast); only the car wash uses it.
    """
    a = rules.activities
    periods = [window(name, _hours_in(hours, lo, hi), rules) for name, (lo, hi) in rules.periods.items()]
    daytime = [p for p in periods if p and p.name in ("morning", "afternoon")]

    def win(name: str, key: str) -> Optional[Window]:
        lo, hi = a[key]
        return window(name, _hours_in(hours, lo, hi), rules)

    day = win("day", "laundry_window")
    result = {
        "dry_laundry": _best([day], _laundry, rules),
        "wash_car": _wash_car(day, tomorrow_rain, rules),
        "walk": _best(periods, _walk, rules),
        "beach": _best([win("day", "beach_window")], _beach, rules),
        "bicycle": _best(periods, _bicycle, rules),
        "ventilate": _best(periods, _ventilate, rules),
        "eat_outdoors": _best([win("lunch", "lunch_window"), win("dinner", "dinner_window")], _eat_out, rules),
        "picnic": _best([win("afternoon", "picnic_window")], _picnic, rules),
        "outdoor_work": _best(daytime, _outdoor_work, rules),
    }
    out = []
    for k in ORDER:
        v = result[k]
        if v.get("when") == "day":
            v.pop("when")
        out.append({"id": k, **v})
    return out
