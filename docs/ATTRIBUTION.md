# Attribution and licences

## 1. INM (Institut National de la Météorologie)

S7ABA uses INM's local forecast with INM's **written permission** (e-mail
received by the project owner in December 2026). Keep a copy of that e-mail
with the project records. This file lists the conditions as reported by the
project owner; the e-mail is the reference if they differ.

| Condition | Where S7ABA meets it |
|---|---|
| Credit "Source : INM" with a link to meteo.tn on every screen that shows INM data | Home screen footer ("Source : INM" button → https://www.meteo.tn/), 7-day screen (INM tag on each covered day), settings → Data sources. Arabic: "المصدر: المعهد الوطني للرصد الجوي". |
| Do not change INM's values | INM values are published unchanged in `days[].official` and shown as "Official INM forecast". The hourly curve that S7ABA derives from them is used for the outfit only, and the app says the advice is calculated by S7ABA. |
| One server, with a cache | Only the GitHub Actions workflow calls INM. Phones never call INM; they read the published JSON. |
| At most 1 call per hour (per URL) | One run every 3 hours, 7 different URLs per run. See GITHUB.md to reduce it further. |
| Official warnings stay INM's | The app does not copy INM vigilance. It links to "INM bulletins & warnings" on meteo.tn. Heat, rain and wind notes in the app are labelled as S7ABA advice, "not an official INM warning". |

To confirm with INM before release:

- whether the agreement covers INM's pictogram images (S7ABA uses its own
  drawings, so this matters only if you want INM's icons);
- whether vigilance (warnings) data may be shown inside the app;
- the exact credit wording they want in Arabic and French.

## 2. MET Norway

Data from MET Norway is licensed under the
[Norwegian Licence for Open Government Data (NLOD) 2.0](https://data.norge.no/nlod/en/2.0)
and [Creative Commons 4.0 BY International](https://creativecommons.org/licenses/by/4.0/).
Commercial use is allowed with credit.

| Condition | Where S7ABA meets it |
|---|---|
| Credit "Data from MET Norway" | Home screen footer ("MET Norway" button → https://api.met.no/), settings → Data sources |
| Identifying User-Agent with contact | `S7ABA_USER_AGENT` in the workflow (repository URL) |
| Terms of service (rate, caching) | One call per point every 3 hours, random start delay |

## 3. Credit text in the data

The collector writes the credit into `index.json` and every location file
(`attribution` / `sources`), so a future screen or widget can show it without
new code. The texts are in `collector/s7aba/output.py` (`ATTRIBUTION`).

## 4. Fonts and pictures

| Asset | Licence |
|---|---|
| Nunito | SIL Open Font License 1.1 (`app/assets/fonts/OFL-Nunito.txt`) |
| Baloo Bhaijaan 2 | SIL Open Font License 1.1 (`app/assets/fonts/OFL-BalooBhaijaan2.txt`) |
| Mascot, garments, weather icons | Original drawings made for S7ABA by `tools/gen_art.py` |

No INM logo, pictogram or map is included in the app.

## 5. Store listing

Add to the store description:

> Prévisions officielles : Source : INM (www.meteo.tn), utilisées avec autorisation.
> Données complémentaires : MET Norway (CC BY 4.0).
> Les conseils de tenue sont calculés par S7ABA et ne sont pas des alertes officielles.
