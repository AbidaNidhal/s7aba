# Habit features

These features help the user to dress correctly and to forget nothing. Each
one must still help when the user knows how it works. Each one has an off
switch in the settings. All data stays on the phone.

```
 reminder ──▶ bag check ──▶ ring, sound, tip ──▶ comfort answer
    ▲                                                  │
    └──────── better clothing advice ◀─────────────────┘
```

| Feature | Rule | Code (`app/lib/`) |
|---|---|---|
| Bag check | Tick the items of "Don't forget!". Ticks belong to one date and are kept for 7 dates. | `habits/habit_store.dart`, `ui/widgets.dart` |
| Tip | One tip a day, only when the bag is complete. It fits the weather. The same day always gives the same tip. | `habits/tips.dart` |
| Comfort answer | Asked from 18:00. "Cold" moves the advice by −1 °C, "too warm" by +1 °C, "just right" by 0, limit ±4 °C. It works from the next day. | `habits/habit_store.dart`, `outfit/personal.dart` |
| Reminder | Off by default. One a day. Offered once, after the first complete bag. | `habits/reminders.dart`, `habits/reminder_text.dart` |
| Sounds, vibration | Short, quiet, original. They follow the silent switch and do not stop music. | `habits/feedback.dart`, `tools/gen_sounds.py` |

## Personal correction

The app adds the correction to the "feels like" value of each period and
chooses the clothing level again. Weather values, INM values, rain and sun
advice do not change. `outfit/personal.dart` holds a copy of the level table in
`rules.toml`; a test fails if they differ. If the published advice does not
match the table (new rules, old app), the app shows the published advice.

## Reminder

- The phone plans its own notifications for 7 days. There is no push server.
- Android downloads the forecast about every 3 hours in the background and
  writes the texts again. iOS writes them only when the app opens.
- If the forecast is older than 24 hours at the reminder time, the text gives
  no weather. It only invites the user to open the app.
- The text credits INM and MET Norway.
- The time is not exact: Android can deliver it some minutes late. Exact
  alarms need a special permission that this app does not need.

## Left out on purpose

Streaks, levels, points, leaderboards, unread badges, guilt messages, false
countdowns, repeated prompts. They count app openings or put pressure on the
user, and give no better outfit.
