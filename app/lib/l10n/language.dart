import 'dart:ui';

import 'strings.dart';

/// Phone language if supported, else French (most common UI language in
/// Tunisia after Arabic; Arabic users get Arabic automatically).
String resolveLanguage(String? chosen, List<Locale> device) {
  if (chosen != null) return chosen;
  for (final l in device) {
    if (supportedLanguages.contains(l.languageCode)) return l.languageCode;
  }
  return 'fr';
}
