"""Synthetic provider payloads in the documented response shapes.

MET Norway: GeoJSON Feature with properties.meta and properties.timeseries
(hourly entries with next_1_hours, then 6-hourly entries with only
next_6_hours); structure verified against a live response for Tunis on
2026-12-03.
INM: shape of POST /prevision_locale_tunisie/{DDMMYYYY}/{slot} as described
in docs/DATA_SOURCES.md (field names from a live response inspected by the
project owner on 2026-12-03). Numbers are strings with spaces, as INM sends.
Values are generated, not recorded weather.
"""
import math
from datetime import datetime, timedelta, timezone


def _temp(local_h: float, offset: float = 0.0) -> float:
    return 14 + 6 * math.sin((local_h - 9) / 24 * 2 * math.pi) + offset


def met_payload(lat, lon, start_utc="2026-12-03T00:00:00", hourly=66, six_hourly=24,
                temp_offset=0.0, rain_hours=()):
    t0 = datetime.fromisoformat(start_utc).replace(tzinfo=timezone.utc)
    series = []
    for i in range(hourly):
        t = t0 + timedelta(hours=i)
        local_h = (t.hour + 1) % 24
        wet = i in rain_hours
        series.append({
            "time": t.strftime("%Y-%m-%dT%H:%M:%SZ"),
            "data": {
                "instant": {"details": {
                    "air_temperature": round(_temp(local_h, temp_offset), 1), "relative_humidity": 60.0,
                    "wind_speed": 3.5, "cloud_area_fraction": 90.0 if wet else 25.0,
                    "ultraviolet_index_clear_sky": 3.5 if 8 <= local_h <= 15 else 0.0,
                }},
                "next_1_hours": {"summary": {"symbol_code": ("rain" if wet else "fair") + ("_day" if 7 <= local_h < 17 else "_night")},
                                 "details": {"precipitation_amount": 2.0 if wet else 0.0}},
                "next_6_hours": {"summary": {"symbol_code": "fair_day"}, "details": {"precipitation_amount": 0.0}},
            },
        })
    for j in range(six_hourly):
        t = t0 + timedelta(hours=hourly + 6 * j)
        local_h = (t.hour + 1) % 24
        series.append({"time": t.strftime("%Y-%m-%dT%H:%M:%SZ"),
                       "data": {"instant": {"details": {"air_temperature": round(_temp(local_h, temp_offset), 1),
                                                        "relative_humidity": 62.0, "wind_speed": 4.0,
                                                        "cloud_area_fraction": 30.0}},
                                "next_6_hours": {"summary": {"symbol_code": "partlycloudy_day"},
                                                 "details": {"precipitation_amount": 0.0}}}})
    return {"type": "Feature",
            "geometry": {"type": "Point", "coordinates": [lon, lat, 3]},
            "properties": {"meta": {"updated_at": "2026-12-03T00:30:00Z", "units": {}},
                           "timeseries": series}}


INM_PLACES = [
    # code, fr, ar, gov_code, gov_fr, gov_ar, lat, lon
    ("PG_0101 ", "Tunis", "تونس", "PG_01", "Tunis", "تونس", 36.8179, 10.1793),
    ("PG_0102 ", "La_Marsa", "المرسى", "PG_01", "Tunis", "تونس", 36.8782, 10.3247),
    ("PG_1501 ", "Sfax", "صفاقس", "PG_15", "Sfax", "صفاقس", 34.7406, 10.7603),
]

PICTOS = {
    "dry": {"id": 98, "intituleFr": "Passagèrement nuageux", "intituleAr": "سحب عابرة", "intituleAn": "Partly cloudy",
            "parent": {"id": 1, "intituleFr": "A - Nuages"}},
    "light": {"id": 120, "intituleFr": "Pluies faibles", "intituleAr": "أمطار ضعيفة", "intituleAn": "Light rain",
              "parent": {"id": 2, "intituleFr": "B - Pluies"}},
    "storm": {"id": 140, "intituleFr": "Orage local avec fortes averses", "intituleAr": "رعد محلي", "intituleAn": "Local storm",
              "parent": {"id": 3, "intituleFr": "C - Orages"}},
}


def inm_payload(day: str, slot: int, picto="dry", temp_offset=0.0):
    hour = {17: 9, 4: 15, 57: 21}[slot]
    groups = {}
    for code, fr, ar, gcode, gfr, gar, lat, lon in INM_PLACES:
        t = _temp(hour, temp_offset)
        groups.setdefault(gcode, []).append({
            "id": 1, "codeDelegation": code, "latitude": lat, "longitude": lon,
            "date": f"{day} 00:00", "datePrevision": f"{day} 00:00",
            "temperature": f" {round(t)} ", "tmpMin": f" {round(_temp(3, temp_offset))} ",
            "tmpMax": f" {round(_temp(15, temp_offset))}", "forceVent": " 17 ", "rafalVent": " 30 ",
            "active": True, "etat": "PATCH", "marge": 1,
            "delegation": {"id": 44, "code": code.strip(), "intituleFr": fr, "intituleAr": ar, "intituleAn": fr,
                           "latitude": lat, "longitude": lon,
                           "parent": {"id": 1, "code": gcode, "intituleFr": gfr, "intituleAr": gar, "intituleAn": gfr}},
            "pictogramme": PICTOS[picto],
            "directionvent": {"id": 2, "abreviation": "NE", "intituleFr": "Nord-Est"},
        })
    return {"method": "GET", "data": [{"updatedDate": "2026-12-03 08:46", "0": groups}]}
