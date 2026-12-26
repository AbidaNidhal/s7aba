# Home screen widget (Android)

The widget answers "what do I wear and what do I take?" without opening the
app. It has two layouts: 4x2 cells and 2x2 cells. The user can resize it. A tap opens
the app. iOS has no widget yet.

```
 forecast JSON ──▶ widget_plan.dart ──▶ "plan" (one slot an hour) ──▶ OutfitWidget.kt ──▶ screen
   app opens, setting changes,             kept on the phone            Android calls it
   background task (about 3 h)                                          every 30 minutes
```

- All rules are in `app/lib/home_widget/widget_plan.dart`. Kotlin finds the
  slot of the current time and draws it. It contains no weather rule.
- From 20:00 (Tunisian time) the widget shows tomorrow, as the home screen does. The change
  can come up to 30 minutes late, because Android limits widget updates.
- The outfit uses the clothing presentation, the style and the personal
  correction of the user.
- When the forecast is older than 6 hours, the widget shows its age. When it is
  older than 24 hours, the widget shows no weather. It invites the user to open the app.
- The widget credits INM and MET Norway.
- The background task runs only for the widget or the daily reminder. If the
  user has neither, it stops before it downloads anything.

## Images

A widget cannot draw SVG files. After a change in `app/assets/items`, `weather` or
`mascot`, run `node tools/gen_widget_images.js`. A test fails if an image is missing.

## Tests

```bash
cd app && flutter test test/widget_plan_test.dart
cd app/android && ./gradlew :app:testDebugUnitTest     # draws the layouts without a phone
```
