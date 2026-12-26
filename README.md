# S7ABA (سحابة)

A Tunisian weather app that answers one question:
**"What should I wear today, and what should I take?"**

The official INM (Institut National de la Météorologie) forecast is the primary
source. MET Norway fills the values that INM does not publish (hourly steps,
humidity, rain amount, UV). A deterministic rules engine turns the forecast
into one outfit, a list of items to take, and short mascot messages.
The app is in Arabic, French and English, with right-to-left layout for Arabic.

```
 ┌───────────────┐   7 calls / run   ┌────────────────────────────┐
 │ INM meteo.tn  │ ────────────────▶ │                            │
 └───────────────┘                   │  collector (Python)        │
 ┌───────────────┐  1 call / point   │  fetch → blend → engine →  │
 │ MET Norway    │ ────────────────▶ │  validate → write JSON     │
 └───────────────┘                   └─────────────┬──────────────┘
                                                   │ GitHub Actions, every 3 h
                                                   ▼
                                  `data` branch: v1/index.json, v1/locations/*.json
                                                   │ raw.githubusercontent.com
                                                   ▼
                                  ┌────────────────────────────────┐
                                  │ Flutter app (Android / iOS)    │
                                  │ cache first → outfit on screen │
                                  └────────────────────────────────┘
```

There is no server, no database, no login and no AI model. The engine is plain
rules and the same input always gives the same output.

## Repository layout

| Path | Contents |
|---|---|
| `collector/` | Python collector, recommendation engine, tests |
| `collector/s7aba/engine/rules.toml` | Every threshold the engine uses |
| `collector/s7aba/locations.json` | 28 forecast points (24 governorate seats + 4 towns), names in ar/fr/en |
| `schema/` | JSON Schema of the published files |
| `data/sample/v1/` | **Synthetic** sample output, for development only |
| `app/` | Flutter app |
| `tools/` | Sample-data generator, illustration generator |
| `.github/workflows/collect.yml` | Scheduled collection and publication |
| `docs/` | Documentation (list below) |

## Documentation

| Document | Read it to |
|---|---|
| [docs/SETUP.md](docs/SETUP.md) | Install the tools and run the collector and the app on your machine |
| [docs/GITHUB.md](docs/GITHUB.md) | Create the repository, turn on the schedule, connect the app to the data |
| [docs/DATA_SOURCES.md](docs/DATA_SOURCES.md) | See what each source provides, how it is called, and how the two are blended |
| [docs/ATTRIBUTION.md](docs/ATTRIBUTION.md) | Meet the INM agreement and the MET Norway licence |
| [docs/ENGINE.md](docs/ENGINE.md) | Understand and change the clothing rules |
| [docs/HABITS.md](docs/HABITS.md) | Understand the reminder, bag check, comfort answer, tips and sounds |
| [docs/WIDGET.md](docs/WIDGET.md) | Understand the Android home screen widget |
| [docs/TESTING.md](docs/TESTING.md) | Run the tests and check a change |
| [docs/ANDROID_BUILD.md](docs/ANDROID_BUILD.md) | Build and sign the Android app (and notes for iOS) |

## Quick start

```bash
# collector tests
cd collector && pip install -r requirements.txt -r requirements-dev.txt && python -m pytest -q

# app with the bundled synthetic sample (shows a red "SAMPLE DATA" banner)
cd app && flutter pub get && flutter run --dart-define=S7ABA_SAMPLE=true
```

## Status

| Part | Status |
|---|---|
| Engine and collector | Done, 46 tests pass, tested on synthetic data in the real response shapes |
| Live INM call | Not yet run from a normal network (see DATA_SOURCES.md) |
| Live MET Norway call | Response shape checked against a live response on 2026-12-03 |
| App | Done; checked on web build |
| Android release build | Built and signed in the cloud (1.0.0); 1.1.0 needs a check on a real phone (reminder, sounds) |
