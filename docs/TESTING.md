# Testing

## 1. Collector and engine (Python)

```bash
cd collector
python -m pytest -q          # 46 tests
```

| File | Covers |
|---|---|
| `tests/test_engine.py` | Apparent temperature, clothing levels, rain / sun / wind decisions, carry layer, accessories, messages, confidence, rules file |
| `tests/test_pipeline.py` | MET Norway parsing (hourly + 6-hourly tail), INM parsing (string numbers, slots, pictograms), slot schedule, INM + MET blending, merge, JSON output against the schemas, "never replace with older data", full collector run on fixtures |
| `tests/fixtures.py` | Synthetic payloads in the real INM and MET Norway response shapes. Values are generated, not recorded weather. |

The workflow runs these tests before every collection. A failure stops the
publication.

## 2. App (Flutter)

```bash
cd app
flutter analyze              # no issues
flutter test
```

| File | Covers |
|---|---|
| `test/model_and_wardrobe_test.dart` | All 28 sample files parse; local time is kept; wrong schema version is refused; every message, reason, level, condition and garment has text in ar, fr and en; every garment has a picture; wardrobe rules (unisex never shows skirts or dresses, gusts remove skirts, style never removes warmth or rain protection); nearest point; search in French and Arabic |
| `test/personal_test.dart` | The app's copy of the clothing table equals `rules.toml`; the app gives the collector's advice on every sample day; the personal correction changes clothes, never weather values or rain protection |
| `test/habits_test.dart` | Bag ticks and answers are saved; limits of the correction; reminder times, texts and INM credit; no weather in a reminder when the forecast is older than 24 h; tips; sounds; permission refused; every off switch |
| `test/widget_plan_test.dart` | Widget: one slot an hour, tomorrow from 20:00, credits, age, no weather after 24 h, an image for every item |
| `android/app/src/test` | Widget drawing in every size, right-to-left, damaged data. Run `./gradlew :app:testDebugUnitTest` in `app/android` |
| `test/home_screen_test.dart` | Home screen in French (outfit, "Don't forget!", INM credit); Arabic is right-to-left; data older than 24 h shows a warning; after 20:00 the outfit is for tomorrow; with no data URL the app explains and shows no outfit |

The tests set the clock (`config.clock`) so they do not depend on today's date.

## 3. Manual checks before a release

| Check | How |
|---|---|
| Sample screens | `flutter run --dart-define=S7ABA_SAMPLE=true`; switch language ar/fr/en, presentation, style, °C/°F |
| Real data | Build with `S7ABA_DATA_URL`; compare the INM line ("Official INM forecast", label, update time) with meteo.tn for the same town |
| Offline | Open the app once, then turn on airplane mode and reopen it: the last forecast shows with "Offline" |
| Old data | Stop the workflow for 7 hours: the app shows the "few hours old" warning |
| GPS | Tap "Use my location": allow → nearest town + distance; deny → message, manual choice still works |
| Widget | On a real phone: add it, resize it, wait for 20:00, then turn the network off for a day |
| Reminder | On a real phone: turn it on, set a time 5 minutes ahead, close the app. Then restart the phone and check the next one. Some phone makers stop background work: check battery settings if nothing comes |
| Sounds | Tick an item: with sound, on silent, and while music plays (the music must not stop) |
| Links | "Source : INM", "MET Norway" and "INM bulletins & warnings" open the browser |

## 4. Look at the app without a phone

```bash
cd app
flutter build web --dart-define=S7ABA_SAMPLE=true --no-web-resources-cdn
cd build/web && python -m http.server 8765      # open http://localhost:8765
```

Web is for previews only; GPS and some links behave differently there.

## 5. First live run

Run the collector once from a normal network (your PC or the workflow) and
check:

1. The log ends with `refreshed 28/28 locations (INM places: 108)` and has no `inm:` or `met.no` warnings. `index.json` → `providers` shows both with `"ok": true`.
2. `publish/v1/locations/tunis.json` has `official_place.code` = `PG_0101` and a
   distance below 15 km.
3. `days[0].official[*].temp` equals the meteo.tn values for Tunis.

INM's live response has not been parsed by the collector yet: the fixtures
follow the shape captured on 2026-12-03, so a small field difference is possible.
