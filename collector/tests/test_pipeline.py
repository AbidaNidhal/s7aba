import json
from datetime import date, datetime, timedelta
from zoneinfo import ZoneInfo

import pytest

from s7aba import collect
from s7aba.blend import blend, nearest_place
from s7aba.engine import load_rules, recommend_day
from s7aba.merge import merge_hours
from s7aba.output import validate
from s7aba.sources import inm, met_norway
from tests.fixtures import inm_payload, met_payload

TZ = "Africa/Tunis"
R = load_rules()
NOW = datetime(2026, 12, 3, 7, 20, tzinfo=ZoneInfo(TZ))
D0 = date(2026, 12, 3)


# ------------------------------------------------------------------ MET
def test_met_parse_converts_units_time_and_expands_6h_tail():
    hours, updated = met_norway.parse(met_payload(36.8, 10.18), TZ)
    assert len(hours) == 66 + 24 * 6
    assert updated == "2026-12-03T00:30:00Z"
    assert hours[0].time.isoformat() == "2026-12-03T01:00:00+01:00"
    assert hours[0].wind == pytest.approx(12.6)
    assert hours[0].precipitation_probability is None and hours[0].gust is None
    assert hours[10].uv_clear_sky is True and not hours[10].coarse
    assert hours[70].coarse and hours[70].time - hours[69].time == timedelta(hours=1)
    assert met_norway.symbol_to_wmo("lightrainshowersandthunder_day") == 95


# ------------------------------------------------------------------ INM
def test_inm_parse_cleans_strings_and_takes_time_from_slot():
    upd, slots, places = inm.parse(inm_payload("03-12-2026", 57), D0, 57, TZ)
    assert upd == "2026-12-03 08:46"
    assert len(slots) == 3 and len(places) == 3
    s = next(x for x in slots if x.place_code == "PG_0101")
    assert s.time.isoformat() == "2026-12-03T21:00:00+01:00" and s.slot == 57
    assert isinstance(s.temperature, float) and s.wind == 17.0 and s.gust == 30.0
    assert places["PG_0102"].names["fr"] == "La Marsa"  # underscore removed
    assert places["PG_0101"].governorate["fr"] == "Tunis"


@pytest.mark.parametrize("label,parent,expected", [
    ("Passagèrement nuageux", "A - Nuages", ("clouds", 0, "partly_cloudy")),
    ("Ciel peu nuageux", "A - Nuages", ("clouds", 0, "partly_cloudy")),
    ("Ensoleillé", "A - Nuages", ("clouds", 0, "clear")),
    ("Couvert", "A - Nuages", ("clouds", 0, "cloudy")),
    ("Pluies faibles", "B - Pluies", ("rain", 1, "showers")),
    ("Orages avec pluies modérées", "C - Orages", ("storm", 3, "thunder")),
    ("Pluies modérées", "B - Pluies", ("rain", 2, "rain")),
    ("Fortes pluies", "B - Pluies", ("rain", 3, "rain")),
    ("Vent Fort", "Vent", ("wind", 0, "partly_cloudy")),
])
def test_inm_pictogram_classification(label, parent, expected):
    assert inm.classify({"intituleFr": label, "parent": {"intituleFr": parent}}) == expected


def test_inm_rejects_empty_payload():
    with pytest.raises(ValueError):
        inm.parse({"data": [{"updatedDate": "x", "0": {}}]}, D0, 4, TZ)


def test_inm_schedule_skips_finished_slots_today():
    sched = inm.schedule(datetime(2026, 12, 3, 14, 0, tzinfo=ZoneInfo(TZ)))
    assert (D0, 17) not in sched and (D0, 4) in sched and (D0, 57) in sched
    assert len([x for x in sched if x[0] == D0 + timedelta(days=1)]) == 3
    assert [x for x in sched if x[0] == D0 + timedelta(days=3)] == [(D0 + timedelta(days=3), 17)]


def test_nearest_place_matching_and_limit():
    _, _, places = inm.parse(inm_payload("03-12-2026", 4), D0, 4, TZ)
    p, d = nearest_place(36.8065, 10.1815, places)
    assert p.code == "PG_0101" and d < 2
    p, d = nearest_place(33.0, 9.0, places)  # far from every INM place
    assert p is None


# ------------------------------------------------------------------ blend
def _inm_slots(picto="dry", temp_offset=0.0):
    out = []
    for offset, codes in inm.SCHEDULE:
        d = D0 + timedelta(days=offset)
        for slot in codes:
            _, slots, _ = inm.parse(inm_payload(d.strftime("%d-%m-%Y"), slot, picto, temp_offset), d, slot, TZ)
            out += [s for s in slots if s.place_code == "PG_0101"]
    return sorted(out, key=lambda s: s.time)


def test_blend_moves_temperature_to_inm_level_and_adds_gusts():
    met, _ = met_norway.parse(met_payload(36.8, 10.18), TZ)
    hours = merge_hours({"met_norway": met}, R.merge)
    slots = _inm_slots(temp_offset=3.0)  # INM 3 °C warmer than MET
    out = blend(hours, slots)
    at = {h.time: h for h in out}
    for s in slots:
        if s.time in at:
            assert at[s.time].temperature == pytest.approx(s.temperature, abs=0.6)
            assert "inm" in at[s.time].sources
    noon = next(h for h in out if h.time.hour == 12 and h.time.date() == D0)
    assert noon.gust is not None and noon.official_condition == "partly_cloudy"
    # days beyond INM coverage are untouched
    late = [h for h in out if h.time.date() == D0 + timedelta(days=6)]
    assert late and all("inm" not in h.sources for h in late)


def test_blend_keeps_temperatures_inside_official_min_max():
    met, _ = met_norway.parse(met_payload(36.8, 10.18, temp_offset=8.0), TZ)
    out = blend(merge_hours({"met_norway": met}, R.merge), _inm_slots())
    s = _inm_slots()[0]
    day = [h for h in out if h.time.date() == D0]
    assert max(h.temperature for h in day) <= s.tmax + 0.5 + 1e-9


def test_official_rain_raises_umbrella_and_flags_disagreement():
    met, _ = met_norway.parse(met_payload(36.8, 10.18), TZ)  # MET dry
    out = blend(merge_hours({"met_norway": met}, R.merge), _inm_slots(picto="storm"))
    day = [h for h in out if h.time.date() == D0]
    r = recommend_day(D0.isoformat(), day, R)
    assert r["rain"]["decision"] in ("umbrella", "raincoat")
    assert r["rain"]["official_level"] == 3
    assert r["condition"] == "thunder" and r["mascot"] == "rainy"
    assert "sources_disagree" in r["confidence"]["notes"]


def test_official_dry_lowers_model_only_umbrella():
    met, _ = met_norway.parse(met_payload(36.8, 10.18, rain_hours=range(10, 14)), TZ)  # MET rain midday
    out = blend(merge_hours({"met_norway": met}, R.merge), _inm_slots(picto="dry"))
    day = [h for h in out if h.time.date() == D0]
    r = recommend_day(D0.isoformat(), day, R)
    assert r["rain"]["decision"] in ("none", "foldable")


# ------------------------------------------------------------------ collector
def _patch(monkeypatch, inm_ok=True, met_ok=True, picto="light"):
    def inm_fetch(tz, now, pause=0):
        if not inm_ok:
            return {}, {}, None, ["down"]
        by, places = {}, {}
        for d, slot in inm.schedule(now):
            upd, slots, pl = inm.parse(inm_payload(d.strftime("%d-%m-%Y"), slot, picto), d, slot, tz)
            places.update(pl)
            for s in slots:
                by.setdefault(s.place_code, []).append(s)
        return by, places, "2026-12-03 08:46", []

    def met_fetch(locs, tz, pause=0):
        if not met_ok:
            return {}, {}, {l["id"]: "down" for l in locs}
        h, u = {}, {}
        for l in locs:
            h[l["id"]], u[l["id"]] = met_norway.parse(met_payload(l["lat"], l["lon"]), tz)
        return h, u, {}
    monkeypatch.setattr(inm, "fetch", inm_fetch)
    monkeypatch.setattr(met_norway, "fetch", met_fetch)


def test_collect_end_to_end_writes_valid_json(tmp_path, monkeypatch):
    _patch(monkeypatch)
    assert collect.run(tmp_path, now=NOW, only=["tunis", "sfax", "tozeur"]) == 0
    index = json.loads((tmp_path / "index.json").read_text())
    validate(index, "index.schema.json")
    status = {l["id"]: l for l in index["locations"]}
    assert status["tunis"]["official"] and not status["tozeur"]["official"]
    doc = json.loads((tmp_path / "locations" / "tunis.json").read_text())
    validate(doc, "location.schema.json")
    assert doc["official_place"]["code"] == "PG_0101"
    assert [s["id"] for s in doc["sources"]] == ["inm", "met_norway"]
    assert len(doc["days"]) == 7
    d0 = doc["days"][0]
    assert d0["official"] and d0["official"][0]["label"]["fr"] == "Pluies faibles"
    assert d0["rain"]["decision"] in ("foldable", "umbrella")
    assert "official_unavailable" in doc["days"][5]["confidence"]["notes"]
    assert doc["current"]["time"].startswith("2026-12-03T07:00")
    assert "radiation" not in json.dumps(doc) and "disagreements" not in json.dumps(doc)
    tozeur = json.loads((tmp_path / "locations" / "tozeur.json").read_text())
    assert tozeur["official_place"] is None and [s["id"] for s in tozeur["sources"]] == ["met_norway"]


def test_collect_works_without_inm(tmp_path, monkeypatch):
    _patch(monkeypatch, inm_ok=False)
    assert collect.run(tmp_path, now=NOW, only=["tunis"]) == 0
    doc = json.loads((tmp_path / "locations" / "tunis.json").read_text())
    assert doc["official_place"] is None
    assert "official_unavailable" in doc["days"][0]["confidence"]["notes"]


def test_total_failure_preserves_previous_output(tmp_path, monkeypatch):
    _patch(monkeypatch)
    collect.run(tmp_path, now=NOW, only=["tunis"])
    before = (tmp_path / "locations" / "tunis.json").read_text()
    index_before = (tmp_path / "index.json").read_text()
    _patch(monkeypatch, inm_ok=False, met_ok=False)
    assert collect.run(tmp_path, now=NOW.replace(hour=10), only=["tunis"]) == 1
    assert (tmp_path / "locations" / "tunis.json").read_text() == before
    assert (tmp_path / "index.json").read_text() == index_before


def test_older_run_never_overwrites_newer(tmp_path, monkeypatch):
    _patch(monkeypatch)
    collect.run(tmp_path, now=NOW.replace(hour=10), only=["tunis"])
    newer = (tmp_path / "locations" / "tunis.json").read_text()
    collect.run(tmp_path, now=NOW, only=["tunis"])
    assert (tmp_path / "locations" / "tunis.json").read_text() == newer


def test_locations_file_is_sane():
    locs = collect.load_locations()
    ids = [l["id"] for l in locs]
    assert len(ids) == len(set(ids)) >= 24
    for l in locs:
        assert 30 < l["lat"] < 38 and 7 < l["lon"] < 12
        assert l["names"]["ar"] and l["names"]["fr"] and l["names"]["en"]
