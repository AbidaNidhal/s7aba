import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// User preferences. All optional; defaults work with no setup.
class Settings extends ChangeNotifier {
  String? language;            // null = follow the phone (ar, fr or en)
  String presentation = 'neutral'; // neutral | menswear | womenswear
  String style = 'casual';     // casual | smart | sporty | elegant | modest | minimal
  bool fahrenheit = false;
  String? placeId;             // chosen forecast point
  bool useGps = false;

  static const styles = ['casual', 'smart', 'sporty', 'elegant', 'modest', 'minimal'];
  static const presentations = ['neutral', 'menswear', 'womenswear'];

  Future<void> load() async {
    final p = await SharedPreferences.getInstance();
    language = p.getString('language');
    presentation = p.getString('presentation') ?? presentation;
    style = p.getString('style') ?? style;
    fahrenheit = p.getBool('fahrenheit') ?? false;
    placeId = p.getString('placeId');
    useGps = p.getBool('useGps') ?? false;
    notifyListeners();
  }

  Future<void> update(void Function(Settings s) change) async {
    change(this);
    final p = await SharedPreferences.getInstance();
    language == null ? await p.remove('language') : await p.setString('language', language!);
    await p.setString('presentation', presentation);
    await p.setString('style', style);
    await p.setBool('fahrenheit', fahrenheit);
    placeId == null ? await p.remove('placeId') : await p.setString('placeId', placeId!);
    await p.setBool('useGps', useGps);
    notifyListeners();
  }

  String temp(double? c, {bool unit = true}) {
    if (c == null) return '–';
    final v = fahrenheit ? c * 9 / 5 + 32 : c;
    // Left-to-right isolate keeps "11°C" intact inside Arabic text.
    return '\u2066${v.round()}${unit ? (fahrenheit ? '°F' : '°C') : '°'}\u2069';
  }
}
