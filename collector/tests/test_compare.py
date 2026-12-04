from datetime import datetime
from zoneinfo import ZoneInfo

from s7aba.engine import load_rules, recommend_day
from s7aba.engine.compare import compare, merge_summary, summary
from s7aba.output import ATTRIBUTION, build_location_doc, validate
from tests.helpers import day

R = load_rules()
TZ = ZoneInfo("Africa/Tunis")
LOC = {"id": "tunis", "names": {"fr": "Tunis", "ar": "تونس", "en": "Tunis"}, "lat": 36.8, "lon": 10.18,
       "governorate": "Tunis"}
SRC = [{"id": "met_norway", **ATTRIBUTION["met_norway"]}]
RAIN = dict(precipitation=lambda h: 3.0 if 10 <= h < 18 else 0.0,
            precipitation_probability=lambda h: 90.0 if 10 <= h < 18 else 5.0)


def sm(date="2026-12-03", **kw):
    return summary(recommend_day(date, day(date, **kw), R), R)


def keys(v):
    return [m["key"] for m in v["messages"]]


def test_warmer_and_lighter_outfit():
    v = compare(sm(temperature=14.0), sm("2026-12-04", temperature=21.0), R)
    assert v["temp"]["trend"] == "warmer" and v["temp"]["much"] is True
    assert v["temp"]["basis"] == "feels"
    assert v["level_change"] < 0
    assert keys(v)[:2] == ["much_warmer", "lighter_outfit"]


def test_similar_day_same_outfit():
    v = compare(sm(temperature=17.0), sm("2026-12-04", temperature=17.5), R)
    assert v["temp"]["trend"] == "similar"
    assert "same_outfit" in keys(v)


def test_rain_starts_and_stops():
    assert compare(sm(), sm("2026-12-04", **RAIN), R)["rain"] == "starts"
    assert compare(sm(**RAIN), sm("2026-12-04"), R)["rain"] == "stops"
    assert "rain_starts" in keys(compare(sm(), sm("2026-12-04", **RAIN), R))


def test_windier():
    v = compare(sm(), sm("2026-12-04", wind=35.0, gust=55.0), R)
    assert v["wind"] == "windier"
    assert "windier" in keys(v)


def test_missing_previous_gives_none():
    assert compare(None, sm(), R) is None


def test_evening_only_today_skips_feels_comparison():
    evening = recommend_day("2026-12-03", [h for h in day() if h.hour >= 19], R)
    s_today = summary(evening, R)
    assert s_today["covered"] == ["evening"]
    v = compare(s_today, sm("2026-12-04", temperature=25.0), R)
    assert "temp" not in v          # no INM max for today, no guess
    assert "level_change" not in v


def test_evening_uses_inm_official_max_when_available():
    evening = recommend_day("2026-12-03", [h for h in day() if h.hour >= 19], R)
    s_today = summary(evening, R, [{"tmin": 9.0, "tmax": 18.0}])
    s_tom = summary(recommend_day("2026-12-04", day("2026-12-04"), R), R, [{"tmin": 12.0, "tmax": 24.0}])
    v = compare(s_today, s_tom, R)
    assert v["temp"] == {"basis": "air", "delta": 6.0, "trend": "warmer", "much": True}


def test_merge_keeps_earlier_part_of_today():
    full = sm(temperature=lambda h: 10 + 10 * max(0, 1 - abs(h - 14) / 7))
    evening = summary(recommend_day("2026-12-03", [h for h in day() if h.hour >= 19], R), R)
    m = merge_summary(full, evening, R)
    assert m["covered"] == ["afternoon", "evening", "morning"]
    assert m["feels_max"] == full["feels_max"]
    assert m["level"] == full["level"]


def test_doc_carries_today_summary_across_runs():
    hours_full = day("2026-12-03") + day("2026-12-04", temperature=23.0)
    morning = build_location_doc(LOC, hours_full, R, datetime(2026, 12, 3, 7, tzinfo=TZ), SRC)
    validate(morning, "location.schema.json")
    late = [h for h in hours_full if h.time >= datetime(2026, 12, 3, 20, tzinfo=TZ)]
    night = build_location_doc(LOC, late, R, datetime(2026, 12, 3, 20, tzinfo=TZ), SRC, previous=morning)
    validate(night, "location.schema.json")
    assert "afternoon" in night["days"][0]["summary"]["covered"]
    vs = night["days"][1]["vs_previous_day"]
    assert vs["temp"]["basis"] == "feels" and vs["temp"]["trend"] == "warmer"
    assert night["days"][0]["vs_previous_day"] is None
