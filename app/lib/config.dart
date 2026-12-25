// Build-time configuration. Pass values with --dart-define:
//
//   flutter run --dart-define=S7ABA_DATA_URL=https://raw.githubusercontent.com/<owner>/<repo>/data/v1
//   flutter run --dart-define=S7ABA_SAMPLE=true      (offline synthetic sample, development only)

const String dataBaseUrl = String.fromEnvironment('S7ABA_DATA_URL');

/// Synthetic sample data bundled in assets/sample/v1. Never used unless
/// explicitly requested, so a release build cannot show invented weather.
const bool useSample = bool.fromEnvironment('S7ABA_SAMPLE');

/// Tunisia uses UTC+1 all year (no daylight saving since 2009).
/// Replaceable in tests.
DateTime Function() clock = DateTime.now;

const Duration tunisOffset = Duration(hours: 1);

DateTime tunisNow() => clock().toUtc().add(tunisOffset);

/// From this hour the app answers "what do I wear tomorrow?".
const int eveningHour = 20;

/// Forecast point before the user chooses one.
const String defaultPlace = 'tunis';

String tunisDate(DateTime t) =>
    '${t.year.toString().padLeft(4, '0')}-${t.month.toString().padLeft(2, '0')}-${t.day.toString().padLeft(2, '0')}';

/// Data older than this is shown with a warning; older than [veryOldAfter]
/// the outfit is still shown but clearly marked as outdated.
const Duration staleAfter = Duration(hours: 6);
const Duration veryOldAfter = Duration(hours: 24);
