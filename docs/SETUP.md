# Setup

## 1. Tools

| Tool | Version used | Needed for |
|---|---|---|
| Python | 3.12 (3.11 minimum: `tomllib`, `zoneinfo`) | collector |
| Flutter | 3.50.1 (Dart 3.14) | app |
| Android Studio or Android SDK command-line tools | current | Android build |
| Xcode (macOS only) | current | iOS build |
| Git | any | everything |

Check Flutter with `flutter doctor`. Fix every item that the platform you build for needs.

## 2. Collector

```bash
cd collector
python -m venv .venv && . .venv/bin/activate        # Windows: .venv\Scripts\activate
pip install -r requirements.txt -r requirements-dev.txt
python -m pytest -q                                  # 46 passed
```

Run one real collection (calls INM and MET Norway):

```bash
export S7ABA_USER_AGENT="S7ABA/1.0 (+https://github.com/<owner>/<repo>)"
python -m s7aba.collect --out ../publish/v1
python -m s7aba.collect --out ../publish/v1 --only tunis sfax   # some points only
```

- `S7ABA_USER_AGENT` is required by MET Norway's terms: it must identify the
  app and give a contact (a URL or an e-mail address).
- Output: `publish/v1/index.json` and `publish/v1/locations/<id>.json`.
- Exit code 0: at least one point was refreshed. Exit code 1: nothing was refreshed.
- A point whose sources all fail keeps its previous file. A file is replaced
  only by a newer, schema-valid file.
- Run it at most once per hour by hand. The INM agreement limits the load
  (see ATTRIBUTION.md).

## 3. App

```bash
cd app
flutter pub get
```

The app reads two build-time values:

| `--dart-define` | Meaning |
|---|---|
| `S7ABA_DATA_URL=https://raw.githubusercontent.com/<owner>/<repo>/data/v1` | Where the published JSON is. Required for real data. |
| `S7ABA_SAMPLE=true` | Use the synthetic sample in `assets/sample/v1`. Development only. A red banner says "SAMPLE DATA". |

```bash
# synthetic sample, no network
flutter run --dart-define=S7ABA_SAMPLE=true

# real data
flutter run --dart-define=S7ABA_DATA_URL=https://raw.githubusercontent.com/<owner>/<repo>/data/v1
```

If neither value is given, the app says "The forecast address is not set in
this build" and shows no outfit. It never shows invented weather.

### Regenerate the sample and the illustrations

```bash
python tools/make_sample.py                        # writes data/sample/v1
rm -rf app/assets/sample/v1 && cp -r data/sample/v1 app/assets/sample/v1
python tools/gen_art.py                            # writes app/assets/{mascot,items,weather}
```

The sample dates are fixed (2026-12-03 to 2026-12-09). After those dates the
app shows the sample with the "more than a day old" warning; regenerate it
with a new date in `tools/make_sample.py` if you need current dates.

## 4. Fonts and illustrations

- Nunito and Baloo Bhaijaan 2 are bundled in `app/assets/fonts` under the SIL
  Open Font License (licence files next to them).
- The mascot, garment and weather pictures are original SVG drawings made by
  `tools/gen_art.py` for this project. No INM artwork is used.
