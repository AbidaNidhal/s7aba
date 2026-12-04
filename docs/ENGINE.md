# Recommendation engine

Code: `collector/s7aba/engine/`. Thresholds: `collector/s7aba/engine/rules.toml`.
The engine runs in the collector, not in the app. Its output is
language-neutral (ids and message keys); the app translates it.

The engine is deterministic: the same forecast and the same `rules.toml` give
the same result. Every published file carries `rules_version`.

```
 hourly forecast (blended)
        │
        ▼
 effective temperature per hour ──▶ level per period (morning 06–12, afternoon 12–18, evening 18–23)
        │                                   │
        │                     base level = warmest period's level
        │                     carry layer = colder period(s)
        ▼
 rain decision     sun decision     wind decision          (independent models)
        │                │                │
        └────────────────┴────────────────┴──▶ outfit slots + modifiers + accessories
                                               + messages + mascot + confidence
```

## 1. Effective temperature

Australian Bureau of Meteorology apparent temperature (Steadman 1994), in shade:

```
AT = Ta + 0.33·e − 0.70·v − 4.00
e  = RH/100 · 6.105 · exp(17.27·Ta / (237.7 + Ta))     (hPa)
v  = wind at 10 m (m/s)
```

| Adjustment | Rule | Why |
|---|---|---|
| Humidity below 20 °C | RH is capped at 50 % in the formula | Steadman's humidity term makes cool damp air feel *warmer*, the opposite of the clothing need |
| Sun | `AT_sun` with Q = 0.175 × global radiation; half of the bonus is used, at most 8 °C | People spend part of the day in shade. Not active today: no source gives radiation for Tunisia. |
| Wet | −2 °C when an hour has ≥ 0.5 mm rain (probability ≥ 50 % if known) and Ta ≤ 22 °C | Wet clothing loses heat |
| Missing humidity / wind | RH 50 %, calm, only inside the formula; confidence becomes "low" | Never published as data |

Examples (Ta, RH, wind km/h → AT): 30, 60, 10 → 32.4 · 25, 60, 10 → 25.3 ·
20, 60, 15 → 17.7 · 15, 50, 15 → 10.9 · 10, 50, 20 → 4.1.

## 2. Clothing levels

Lower bound of AT for each level. Tuned for people used to a Mediterranean /
semi-arid climate. clo values are indicative (ISO 9920, ASHRAE 55).

| Level | AT from | clo | Top | Bottom | Outer |
|---|---|---|---|---|---|
| very_light | 28 °C | 0.3 | light top | shorts | – |
| light | 24 °C | 0.4 | T-shirt | light trousers | – |
| everyday | 20 °C | 0.55 | T-shirt | trousers | – |
| long_sleeves | 17 °C | 0.7 | long-sleeve top | trousers | – |
| light_jacket | 14 °C | 0.9 | long-sleeve top | trousers | light jacket |
| sweater | 10 °C | 1.1 | sweater | trousers | light jacket |
| warm_jacket | 5 °C | 1.4 | sweater | warm trousers | warm jacket |
| heavy_winter | below 5 °C | 1.8 | sweater | warm trousers | coat |

- A period's AT is the **lower quartile** of its hours (dress for the cooler part of the period).
- Base outfit: the level of the warmest period.
- Carry layer: if a period needs a warmer level, the outfit says to take that
  period's outer layer (or top) "for later", with the periods named.

Footwear: waterproof shoes if the rain decision is umbrella or raincoat;
boots if the coldest period is warm_jacket or colder; sandals if every period
is light or warmer and no rain; otherwise sneakers.

## 3. Rain

Daytime hours (06–23). Rain-rate classes from the AMS Glossary: moderate
≥ 2.5 mm/h, heavy ≥ 7.6 mm/h.

| Decision | Condition |
|---|---|
| none | max probability < 25 % or total < 0.3 mm |
| foldable (small umbrella) | rain possible, not likely |
| umbrella | probability ≥ 60 % and total ≥ 2 mm, or a moderate-rate hour with probability ≥ 40 % |
| raincoat | umbrella, plus gusts ≥ 45 km/h, or a heavy-rate hour, or ≥ 4 wet hours |
| unknown | no rain data |

When probability is missing (MET over Tunisia), an hour with ≥ 0.2 mm counts as a 50 % signal: enough for "foldable", never enough for "umbrella" alone. Without probability, "umbrella" needs a moderate-rate hour or INM's rain level.
INM's official rain level for a period raises the decision (1 → foldable,
2–3 → umbrella; level 3 with ≥ 4 wet hours or strong gusts → raincoat). If INM
covers the whole day and calls it dry, a model-only umbrella becomes foldable.

## 4. Sun (UV)

WHO UV-index categories: moderate 3, high 6, very high 8, extreme 11. Peak
between 09:00 and 17:00.

| UV peak | Items |
|---|---|
| < 3 | Sunglasses only if the sky is bright (cloud ≤ 40 %) |
| 3–5 | Sunglasses, sunscreen SPF 30 |
| 6–7 | + cap, SPF 50 |
| ≥ 8 | + "avoid long sun around midday" |

MET's UV is the clear-sky value, so it is an upper limit. The app says so
(note `uv_clear_sky_bound`).

## 5. Wind

Beaufort-based (km/h at 10 m). Gusts are used when known, mean wind otherwise.

| Decision | Condition | Effect |
|---|---|---|
| calm | wind < 20 | – |
| breezy | wind ≥ 20 | – |
| windy | wind ≥ 29 or gusts ≥ 45 | windproof layer if AT ≤ 24 °C |
| very_windy | gusts ≥ 60 | message with gust speed |
| dangerous | gusts ≥ 75 | "limit time outside" |

Gusts ≥ 40: no skirts, dresses or flowy pieces (`avoid_flowy`).
Gusts ≥ 45: umbrella impractical → raincoat when rain is likely.

## 6. Heat and cold

| Rule | Threshold |
|---|---|
| Water bottle, breathable fabrics | max AT ≥ 27 °C |
| Heat caution message | max AT ≥ 34 °C |
| Scarf | min AT ≤ 10 °C |
| Gloves | min AT ≤ 5 °C |

## 7. Confidence

| Result | When |
|---|---|
| high | Only permanent source gaps: no rain probability, clear-sky UV, no gusts |
| medium | Sources disagree, no official INM forecast for the day, or 6-hourly data |
| low | Rain data or humidity/wind missing |

The notes are published and shown in the app.

## 8. Presentation and style (in the app)

The engine gives abstract slots (top, bottom, outer, footwear, modifiers). The
app (`app/lib/outfit/wardrobe.dart`) only chooses the look:

- Presentation: unisex (default), menswear, womenswear. Style: casual, smart
  casual, sporty, elegant, modest, minimalist.
- The warmth level, the outer layer, waterproof and windproof items never
  change with the style. Tests check this.
- A dress appears only for womenswear smart/elegant on warm, dry, calm days.
- The second outfit ("Or try") uses casual ↔ smart casual.

## 9. Changing a rule

1. Change the number in `rules.toml` and increase `rules_version`.
2. Update the table in this file.
3. `cd collector && python -m pytest -q`. Change a test only when the new
   expected result is intended.
4. Regenerate the sample (`python tools/make_sample.py`) and look at it in the app.

## 10. "Is today a good day to…" (activities)

Code: `collector/s7aba/engine/activities.py`. Thresholds: `[activities]` in
`rules.toml`, plus the shared rain, wind and heat values.

Each activity checks one or more time windows. Each window gets a verdict and
a reason; the activity keeps its best window and publishes it as `when`. The
rules are checked worst first, so the reason is always the main problem.

| Verdict | Meaning |
|---|---|
| favorable | Good |
| uncertain | Possible, with a limit (showers possible, a bit windy, humid…) |
| unfavorable | Not today |
| postpone | Car wash only: today is fine, but rain tomorrow will undo it |
| unknown | A needed value is missing. Never guessed. |

| Activity | Windows | Main rules |
|---|---|---|
| Dry clothes outside | 08–17 | Rain → unfavorable; RH > 85 % unfavorable, > 70 % uncertain; gusts ≥ 60 uncertain |
| Wash the car | 08–17 + tomorrow | Rain today → unfavorable; rain tomorrow (umbrella) → postpone; gusts ≥ 45 → dust; tomorrow missing → uncertain |
| Go for a walk | morning, afternoon, evening | Rain, gusts ≥ 60, AT ≥ 34 or < 5 → unfavorable; AT outside 14–28 → uncertain |
| Go to the beach | 10–17 | Max AT < 26 → too cool; gusts ≥ 40 → strong wind; rain |
| Ride a bicycle | morning, afternoon, evening | Gusts ≥ 40, wind ≥ 29, rain, AT ≥ 34 → unfavorable; wind ≥ 20 → uncertain |
| Air the house | morning, afternoon, evening | Air temperature 15–28 °C → favorable; colder or hotter → uncertain; gusts ≥ 60 → unfavorable |
| Eat outdoors | lunch 12–15, dinner 18–22 | Rain, wind ≥ 29 or gusts ≥ 40, AT < 16 or ≥ 34 → unfavorable; wind ≥ 20 → uncertain |
| Have a picnic | 11–17 | Rain, gusts ≥ 40, AT < 14 or ≥ 34 → unfavorable; showers possible → uncertain |
| Outdoor work | morning, afternoon | Rain, gusts ≥ 60, AT ≥ 34 → unfavorable; AT < 5 → uncertain |

The sea state (waves, flags) is not in the data. The beach reason tells the
user to check the flags.

## 11. Fabrics

Code: `collector/s7aba/engine/fabrics.py`. Thresholds: `[fabrics]`. Weather
decides; presentation and style never change it. At most 4 items.

| Condition | Prefer | Avoid |
|---|---|---|
| Rain (umbrella or raincoat) | waterproof shell; quick-dry | cotton, if the day is also cool (AT min < 14) |
| Windproof layer needed | windproof shell | – |
| Max AT ≥ 27, mean RH 09–18 ≥ 60 % | linen, cotton | synthetics (trap sweat) |
| Max AT ≥ 27, drier | linen, cotton | – |
| Min AT 20–27 | cotton | – |
| Min AT < 14 | wool, fleece | cotton, if RH ≥ 80 % |
| Min AT < 5 | insulated outer, wool, fleece | – |
| UV ≥ 8 | tightly woven fabric | – |

Missing humidity removes the humidity-based items; it never guesses.

## 12. Tomorrow vs today

Code: `collector/s7aba/engine/compare.py`. Thresholds: `[compare]`.

Each day has a `summary` (covered periods, min/max temperature and feels-like,
outfit level, rain, wind, gust, UV, condition, INM min/max) and, from the
second day, `vs_previous_day`.

| Aspect | Rule | Message key |
|---|---|---|
| Temperature | Difference of max feels-like when both days cover the afternoon; else INM max air temperature; else nothing. < 1.5 °C similar, ≥ 5 °C "much". | similar_temp, warmer, colder, much_warmer, much_colder |
| Outfit | Change of clothing level (feels-like basis only) | same_outfit, warmer_outfit, lighter_outfit |
| Rain | "wet" = umbrella or raincoat | rain_starts, rain_stops, rain_continues |
| Wind | Wind class goes up/down, or gusts differ by ≥ 15 km/h | windier, calmer |
| Sky | Sky rank (clear 0, partly 1, cloudy/fog 2, rain 3) differs by ≥ 2, on dry days | sunnier, cloudier |

Today after the morning: the forecast no longer holds the past hours. Today's
summary is merged with the summary of the same date in the previously
published file (widest view: lowest min, highest max, wettest rain, warmest
level from the run that covered most of the day). Without it, and without
INM's max, no temperature comparison is made.

The app shows the comparison first in the mascot bubble after 20:00, as a
"Compared with today" row in tomorrow's outfit card, and as a +N° badge on
each day of the 7-day list. After 20:00 every mascot message uses its
"tomorrow" wording (`msgT_*` strings).
