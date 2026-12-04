# Data sources

| Source | Role | Provides | Missing |
|---|---|---|---|
| INM (meteo.tn) | **Primary, official** | Per place and per period: temperature, min, max, wind, gusts, wind direction, weather pictogram (sky, rain, storm), label in ar/fr/en. 108 places, 4 days. | Humidity, rain amount, rain probability, UV, hourly steps |
| MET Norway Locationforecast 2.0 | Supplement | Hourly for 2.5 days, then 6-hourly to day 9: temperature, humidity, wind, cloud, rain amount, clear-sky UV, symbol | Rain probability and gusts over Tunisia; UV is the clear-sky value (upper limit) |

Open-Meteo is **not** used: its free tier is for non-commercial use only, and
advertising is planned for the app.

## 1. INM

### Endpoint

```
POST https://www.meteo.tn/prevision_locale_tunisie/{DDMMYYYY}/{slot}
Content-Type: application/x-www-form-urlencoded; charset=UTF-8
X-Requested-With: XMLHttpRequest
body: ajaxCall=true
```

This is the call the meteo.tn homepage makes. A plain GET also works. Code:
`collector/s7aba/sources/inm.py`.

| `slot` | Period (local) | Anchor hour used by S7ABA |
|---|---|---|
| `17` | Morning 00:00–11:59 | 09:00 |
| `4` | Afternoon 12:00–18:59 | 15:00 |
| `57` | Night 19:00–23:59 | 21:00 |

- Today and tomorrow have 3 slots. Days +2 and +3 have only slot `17`, and it
  describes the whole day.
- `schedule()` skips today's slots that have already finished. One run = 7 calls at most.
- Timeout 60 s, 3 attempts, 2 s pause between calls. The server is slow
  (a call can take 35 s) and returns 1.5–1.7 MB per call, mostly base64 icons
  that the collector drops.

### Response

```
{ "data": [ { "updatedDate": "2026-12-03 08:46",
              "0": { "<governorate_id>": [ record, ... ] } } ] }
```

Fields used from each record: `delegation.code`, `delegation.intituleFr/Ar/An`,
`latitude`, `longitude`, `temperature`, `tmpMin`, `tmpMax`, `forceVent`,
`rafalVent`, `directionvent.abreviation`, `pictogramme.id`,
`pictogramme.intituleFr/Ar/An`, `pictogramme.parent.intituleFr`.

- Numbers are strings with spaces (`" 11 "`); they are trimmed.
- `datePrevision` is always `00:00`; the period comes only from the URL.
- Wind is taken as km/h (the website shows km/h; the payload has no unit).
- `updatedDate` is published as `official_updated_at`.

### Pictogram → rain level

| INM pictogram | `rain_level` | Condition |
|---|---|---|
| Parent or label contains "orage" | 3 | thunder |
| Rain, label with "forte" / "intense" / "abondante" | 3 | rain |
| Rain, label with "modérée" | 2 | rain |
| Rain, label with "averse" | 2 | showers |
| Other rain / drizzle | 1 | showers |
| Snow | 2 | snow |
| Clouds, fog, clear | 0 | cloudy / fog / partly_cloudy / clear |

### Calls the collector must never make

- `POST /top_ville/{id}`: it increases INM's visit counter for a place.
- The INM mobile app API (`http://41.231.36.230:81/api/...`) was found by
  static analysis of the INM app 4.3 and is **not used**. It is plain HTTP on
  a raw IP and was never tested. Use it only if INM documents it for S7ABA.
- No login, token or credential from the INM app is used or stored.

## 2. MET Norway

```
GET https://api.met.no/weatherapi/locationforecast/2.0/complete?lat={lat}&lon={lon}
User-Agent: $S7ABA_USER_AGENT
```

- One call per forecast point (28 points), coordinates rounded to 4 decimals.
- The terms require an identifying `User-Agent` with contact information, at
  most 20 requests per second, and no requests exactly on the hour (the
  workflow waits a random 0–4 minutes).
- The 6-hourly tail is expanded to hourly by linear interpolation; rain is
  divided evenly over the 6 hours, and the day is marked
  `coarse_time_resolution`.

## 3. Blending (`collector/s7aba/blend.py`)

Each S7ABA point is matched to the nearest INM place within **15 km**. If none
is that close, the point uses MET Norway only and the app says so.

| Value | Rule |
|---|---|
| Temperature | MET hourly curve, shifted so that it equals INM at each anchor hour (09, 15, 21). The shift is interpolated between anchors and fades to zero within 6 h after the last anchor. The result is kept inside INM's min/max ± 0.5 °C. |
| Wind | Same shift method as temperature. |
| Gusts | From INM (MET gives none for Tunisia). |
| Humidity, cloud, UV, rain amount | From MET. |
| Rain decision | INM's rain level for a period can only **raise** the decision (level 1 → small umbrella, 2–3 → umbrella). If INM covers every hour of the day and calls it dry, a MET-only "umbrella" is lowered to "small umbrella". |
| Condition (icon, label) | INM's pictogram when INM covers the period. |
| Disagreement | If, in one INM period, MET has 0.5 mm of rain or more and INM is dry, or INM shows rain and MET is dry, the day gets the note `sources_disagree` (confidence "medium"). The `[merge]` tolerances in `rules.toml` apply if a second model provider is added. |
| Days 5–7 | MET only, note `official_unavailable`. |

INM's own values are also published unchanged under `days[].official`, so the
app can show the official forecast exactly as INM published it.

## 4. Published files

Schemas: `schema/index.schema.json`, `schema/location.schema.json` (version 1).
Every file is validated before it is written.

| File | Contents |
|---|---|
| `v1/index.json` | Generation time, providers status, attribution, warnings URL, list of points with names, coordinates, status (`fresh`/`stale`/`unavailable`) and `official` flag |
| `v1/locations/<id>.json` | Point, matched INM place and distance, sources, `current`, `hourly` (local time with offset), `days` (outfit, rain, sun, wind, accessories, messages, mascot, confidence, official slots) |

Times are written in Tunisian local time with the offset (`2026-12-03T09:00+01:00`).
Tunisia has used UTC+1 all year since 2009.
