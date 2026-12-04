import math

import pytest

from s7aba.engine import load_rules, recommend_day
from s7aba.engine.thermal import (apparent_temperature_shade, effective_temperature,
                                  vapour_pressure_hpa)
from tests.helpers import day

R = load_rules()


def rec(**kw):
    return recommend_day("2026-12-03", day(**kw), R)


def acc_ids(r):
    return [a["id"] for a in r["accessories"]]


# ------------------------------------------------------------------ formulas
def test_vapour_pressure_matches_magnus():
    # 20 °C saturation ~ 23.4 hPa; 50 % RH -> ~11.7 hPa
    assert vapour_pressure_hpa(20, 50) == pytest.approx(11.69, abs=0.05)


def test_steadman_shade_reference_value():
    # BoM worked example style: 20 °C, 50 %, calm -> 20 + 0.33*11.69 - 4 = 19.86
    assert apparent_temperature_shade(20, 50, 0) == pytest.approx(19.86, abs=0.05)
    # 36 km/h wind = 10 m/s takes 7 °C off
    assert apparent_temperature_shade(20, 50, 36) == pytest.approx(12.86, abs=0.05)


def test_sun_bonus_is_capped_and_weighted():
    h = day()[12]
    h.radiation = 5000  # absurd irradiance
    eff = effective_temperature(h, R)
    shade = apparent_temperature_shade(h.temperature, h.humidity, h.wind)
    assert eff - shade <= R.thermal["max_sun_bonus"] * R.thermal["sun_exposure_weight"] + 1e-9


def test_missing_humidity_uses_neutral_assumption_and_low_confidence():
    h = day(humidity=None)[3]
    assert effective_temperature(h, R) == pytest.approx(apparent_temperature_shade(17, 50, 8))
    r = rec(humidity=None)
    assert "thermal_partial" in r["confidence"]["notes"]
    assert r["confidence"]["overall"] == "low"


# ------------------------------------------- the three 17 °C cases in the brief
def test_17c_calm_sunny_vs_cold_wind_vs_humid_rain_differ():
    sunny = rec()
    windy = rec(wind=40.0, gust=60.0, cloud=60.0, uv=2.0)
    wet = rec(humidity=95.0, cloud=100.0, uv=1.0, weather_code=63,
              precipitation=lambda i: 3.0 if 6 <= i <= 22 else 0.0,
              precipitation_probability=85.0)
    lv = {r["outfit"]["level"] for r in (sunny, windy, wet)}
    assert len(lv) == 3, lv  # three different clothing levels
    order = [lvl.id for lvl in R.levels]
    assert order.index(windy["outfit"]["level"]) > order.index(sunny["outfit"]["level"])
    assert "windproof" in windy["outfit"]["modifiers"]
    assert wet["rain"]["decision"] in ("umbrella", "raincoat")
    assert "waterproof" in wet["outfit"]["modifiers"]
    assert wet["outfit"]["footwear"] == "waterproof_shoes"
    assert len(lv) >= 2
    assert sunny["mascot"] in ("sunny", "happy")
    assert windy["mascot"] == "windy"
    assert wet["mascot"] == "rainy"


# ---------------------------------------------------------------------- rain
def test_tiny_rain_chance_needs_no_umbrella():
    r = rec(precipitation_probability=15.0, precipitation=lambda i: 0.1 if i == 14 else 0.0)
    assert r["rain"]["decision"] == "none"
    assert not {"umbrella", "umbrella_small", "raincoat"} & set(acc_ids(r))


def test_high_probability_but_trace_amount_needs_no_umbrella():
    r = rec(precipitation_probability=70.0, precipitation=lambda i: 0.1 if i == 9 else 0.0)
    assert r["rain"]["decision"] == "none"


def test_possible_light_rain_gives_foldable():
    r = rec(precipitation_probability=lambda i: 35.0 if 13 <= i <= 15 else 5.0,
            precipitation=lambda i: 0.4 if 13 <= i <= 15 else 0.0)
    assert r["rain"]["decision"] == "foldable"
    assert "umbrella_small" in acc_ids(r)


def test_likely_rain_gives_umbrella():
    r = rec(precipitation_probability=lambda i: 75.0 if 13 <= i <= 15 else 10.0,
            precipitation=lambda i: 1.0 if 13 <= i <= 15 else 0.0)
    assert r["rain"]["decision"] == "umbrella"
    assert "umbrella" in acc_ids(r)


def test_rain_with_strong_gusts_gives_raincoat():
    r = rec(gust=55.0, wind=30.0, precipitation_probability=80.0,
            precipitation=lambda i: 1.5 if 10 <= i <= 12 else 0.0)
    assert r["rain"]["decision"] == "raincoat"
    assert r["wind"]["umbrella_impractical"]
    assert "raincoat" in acc_ids(r) and "umbrella" not in acc_ids(r)
    assert r["outfit"]["outer"] == "raincoat"


def test_heavy_rate_gives_raincoat():
    r = rec(precipitation_probability=80.0, precipitation=lambda i: 9.0 if i == 16 else 0.0)
    assert r["rain"]["decision"] == "raincoat"


def test_missing_precipitation_is_unknown_never_no_umbrella():
    r = rec(precipitation=None, precipitation_probability=None)
    assert r["rain"]["decision"] == "unknown"
    assert r["messages"][0]["key"] == "rain_unknown"
    assert "rain_none" not in [m["key"] for m in r["messages"]]
    assert r["confidence"]["overall"] == "low"


def test_missing_probability_uses_amount_but_lowers_confidence():
    r = rec(precipitation_probability=None, precipitation=lambda i: 4.0 if i == 14 else 0.0)
    assert r["rain"]["decision"] in ("foldable", "umbrella")
    assert "precipitation_probability_missing" in r["confidence"]["notes"]


# ----------------------------------------------------------------------- sun
def test_missing_uv_is_not_fabricated():
    r = rec(uv=None)
    assert r["sun"]["decision"] == "unknown"
    assert "sunscreen" not in acc_ids(r)
    assert "uv_missing" in r["confidence"]["notes"]


def test_low_uv_no_sunscreen_but_bright_sunglasses():
    r = rec(uv=2.0, cloud=5.0)
    assert r["sun"]["sunscreen"] is None
    assert "sunglasses" in acc_ids(r)


def test_very_high_uv_full_protection():
    r = rec(temperature=31.0, uv=9.5)
    assert r["sun"]["category"] == "very_high"
    assert r["sun"]["sunscreen"] == "spf50"
    assert r["sun"]["avoid_midday_sun"]
    assert {"sunglasses", "sunscreen", "cap"} <= set(acc_ids(r))


# --------------------------------------------------------------- temperature
def test_hot_day():
    r = rec(temperature=lambda i: 36.0 if 10 <= i <= 18 else 30.0, humidity=40.0, uv=9.0)
    assert r["outfit"]["level"] == "very_light"
    assert "water" in acc_ids(r)
    assert r["mascot"] == "hot"
    assert "breathable" in r["outfit"]["modifiers"]


def test_cold_day():
    r = rec(temperature=4.0, humidity=70.0, wind=15.0, uv=1.0, cloud=80.0)
    assert r["outfit"]["level"] == "heavy_winter"
    assert {"scarf", "gloves"} <= set(acc_ids(r))
    assert r["outfit"]["footwear"] == "boots"
    assert r["mascot"] == "cold"


def test_cool_evening_adds_carry_layer():
    temp = lambda i: 25.0 if 11 <= i <= 17 else (14.0 if i >= 18 else 18.0)
    r = rec(temperature=temp)
    carry = r["outfit"]["carry"]
    assert carry is not None
    assert "evening" in carry["when"]
    assert any(m["key"].startswith("carry_") for m in r["messages"])
    assert "jacket" in acc_ids(r)


def test_perfect_day():
    r = rec(temperature=23.0, uv=2.0, cloud=30.0)
    assert r["messages"][0]["key"] == "perfect_day"
    assert r["mascot"] == "happy"


def test_no_temperature_is_unavailable():
    r = rec(temperature=None)
    assert r["available"] is False
    assert r["mascot"] == "unknown"


def test_every_accessory_has_a_reason():
    for kw in ({}, {"temperature": 3.0}, {"temperature": 35.0, "uv": 10.0},
               {"precipitation": 3.0, "precipitation_probability": 90.0}):
        for a in rec(**kw)["accessories"]:
            assert a["reason"]


def test_rules_are_ordered_and_cover_range():
    mins = [lv.min_feels for lv in R.levels]
    assert mins == sorted(mins, reverse=True)
    assert R.level_for(-50).id == "heavy_winter"
    assert R.level_for(45).id == "very_light"
    assert not math.isnan(R.thermal["wet_penalty"])
