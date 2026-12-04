import pytest

from s7aba.engine import load_rules, recommend_day
from s7aba.engine.activities import ORDER, evaluate
from tests.helpers import day

R = load_rules()


def acts(tomorrow_rain="none", **kw):
    return {a["id"]: a for a in evaluate(day(**kw), R, tomorrow_rain)}


def fabrics(**kw):
    r = recommend_day("2026-12-03", day(**kw), R)
    return {(f["id"], f["use"]) for f in r["outfit"]["fabrics"]}, r


SUMMER = dict(temperature=lambda h: 24 + 7 * max(0, 1 - abs(h - 14) / 7), humidity=45.0,
              wind=10.0, gust=18.0, uv=9.0)
RAIN = dict(precipitation=lambda h: 3.0 if 10 <= h < 18 else 0.0,
            precipitation_probability=lambda h: 90.0 if 10 <= h < 18 else 5.0)


# ------------------------------------------------------------- activities
def test_every_activity_present_in_fixed_order():
    assert [a["id"] for a in evaluate(day(), R, "none")] == ORDER


def test_calm_mild_dry_day_is_good_for_most_things():
    a = acts(temperature=22.0, humidity=50.0)
    for k in ("dry_laundry", "wash_car", "walk", "bicycle", "ventilate", "picnic", "outdoor_work"):
        assert a[k]["verdict"] == "favorable", k
    assert a["dry_laundry"]["reason"] == "low_humidity_no_rain"
    assert a["wash_car"]["reason"] == "dry_two_days"


def test_wash_car_postponed_when_rain_tomorrow():
    a = acts(tomorrow_rain="umbrella")
    assert a["wash_car"]["verdict"] == "postpone"
    assert a["wash_car"]["reason"] == "rain_tomorrow"


def test_wash_car_without_tomorrow_is_uncertain_not_guessed():
    assert acts(tomorrow_rain=None)["wash_car"]["reason"] == "tomorrow_unknown"


def test_rainy_day():
    a = acts(**RAIN)
    assert a["dry_laundry"]["verdict"] == "unfavorable"
    assert a["wash_car"]["reason"] == "rain_today"
    assert a["picnic"]["reason"] == "rain_expected"
    # walk can still be fine in the dry morning or evening
    assert a["walk"]["when"] in ("morning", "evening")


def test_gusts_rule_out_beach_and_bicycle():
    a = acts(**{**SUMMER, "gust": 50.0})
    assert a["bicycle"]["verdict"] == "unfavorable" and a["bicycle"]["reason"] == "strong_gusts"
    assert a["beach"]["verdict"] == "unfavorable" and a["beach"]["reason"] == "strong_wind"


def test_summer_beach_favorable_winter_too_cool():
    assert acts(**SUMMER)["beach"]["verdict"] == "favorable"
    a = acts()
    assert a["beach"]["verdict"] == "unfavorable" and a["beach"]["reason"] == "too_cool"


def test_humid_day_slows_laundry():
    assert acts(humidity=78.0)["dry_laundry"]["reason"] == "humid"
    assert acts(humidity=92.0)["dry_laundry"]["verdict"] == "unfavorable"


def test_missing_humidity_gives_unknown_laundry():
    a = acts(humidity=None)
    assert a["dry_laundry"]["verdict"] == "unknown"


def test_missing_rain_data_gives_unknown():
    a = acts(precipitation=None, precipitation_probability=None)
    assert a["picnic"]["verdict"] == "unknown"
    assert a["wash_car"]["verdict"] == "unknown"


def test_heat_wave_picks_cooler_window_or_says_too_hot():
    a = acts(temperature=lambda h: 33 + 10 * max(0, 1 - abs(h - 14) / 6), humidity=30.0)
    assert a["walk"]["when"] in ("morning", "evening")
    assert a["picnic"]["verdict"] == "unfavorable" and a["picnic"]["reason"] == "too_hot"


def test_ventilate_uses_mild_window():
    a = acts(temperature=lambda h: 8 + 10 * max(0, 1 - abs(h - 14) / 6))
    assert a["ventilate"]["verdict"] == "favorable"
    assert a["ventilate"]["when"] == "afternoon"


def test_activities_published_in_day_docs(tmp_path):
    from datetime import datetime
    from zoneinfo import ZoneInfo
    from s7aba.output import ATTRIBUTION, build_location_doc, validate
    hours = day("2026-12-03") + day("2026-12-04", **RAIN)
    loc = {"id": "tunis", "names": {"fr": "Tunis", "ar": "تونس", "en": "Tunis"}, "lat": 36.8, "lon": 10.18,
           "governorate": "Tunis"}
    doc = build_location_doc(loc, hours, R, datetime(2026, 12, 3, 0, tzinfo=ZoneInfo("Africa/Tunis")),
                             sources=[{"id": "met_norway", **ATTRIBUTION["met_norway"]}])
    today = {a["id"]: a for a in doc["days"][0]["activities"]}
    assert today["wash_car"]["verdict"] == "postpone"
    validate(doc, "location.schema.json")


# ----------------------------------------------------------------- fabrics
def test_hot_humid_prefers_linen_cotton_avoids_synthetic():
    f, _ = fabrics(**{**SUMMER, "humidity": 70.0})
    assert {("linen", "prefer"), ("cotton", "prefer"), ("synthetic", "avoid")} <= f


def test_hot_dry_prefers_linen_no_avoid():
    f, _ = fabrics(**SUMMER)
    assert ("linen", "prefer") in f
    assert not any(u == "avoid" for _, u in f)


def test_cold_prefers_insulation_and_wool():
    f, _ = fabrics(temperature=2.0)
    assert {("insulated", "prefer"), ("wool", "prefer")} <= f


def test_cool_rain_shell_and_no_cotton():
    f, _ = fabrics(temperature=11.0, **RAIN)
    assert ("waterproof_shell", "prefer") in f
    assert ("cotton", "avoid") in f


def test_mild_day_cotton_only():
    f, _ = fabrics(temperature=24.0, humidity=50.0, uv=4.0)
    assert f == {("cotton", "prefer")}


def test_strong_uv_tight_weave():
    f, _ = fabrics(**SUMMER)
    assert ("tight_weave", "prefer") in f


def test_fabrics_never_depend_on_missing_humidity_guess():
    f, _ = fabrics(**{**SUMMER, "humidity": None})
    assert ("synthetic", "avoid") not in f
    assert ("linen", "prefer") in f


def test_fabric_list_respects_limit():
    _, r = fabrics(temperature=11.0, gust=60.0, wind=35.0, humidity=90.0, **RAIN)
    assert len(r["outfit"]["fabrics"]) <= R.fabrics["max_items"]


# ------------------------------------------------- regression: carry item
def test_summer_day_with_cooler_morning_has_valid_or_no_carry():
    # ~24 °C morning, 33 °C afternoon: very_light base, light morning.
    r = recommend_day("2026-12-03", day(temperature=lambda h: 24 + 9 * max(0, 1 - abs(h - 15) / 6),
                                        humidity=50.0, uv=8.0), R)
    carry = r["outfit"]["carry"]
    assert carry is None or carry["item"] in {"light_jacket", "sweater", "long_sleeve", "warm_jacket",
                                              "coat", "windbreaker"}
