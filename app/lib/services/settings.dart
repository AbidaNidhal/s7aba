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

  // Habit features. Each one has its own off switch.
  bool bagCheck = true;        // tick items in "Don't forget"
  bool comfortQuestion = true; // evening question: cold, right or warm
  bool tips = true;            // one tip when the bag is complete
  bool sounds = true;
  bool vibration = true;
  bool reminder = false;       // opt-in
  String reminderAnchor = 'leave';
  int reminderMinutes = reminderAnchors['leave']!; // minutes after midnight, Tunis time
  String backgroundLang = 'fr'; // language of the reminder and widget texts, for the background update
  bool reminderOffered = false; // the offer is shown once, then never again

  /// Moments the reminder can be tied to, with a default time for each.
  static const reminderAnchors = {'wake': 6 * 60 + 30, 'leave': 7 * 60, 'evening': 21 * 60};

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
    bagCheck = p.getBool('bagCheck') ?? bagCheck;
    comfortQuestion = p.getBool('comfortQuestion') ?? comfortQuestion;
    tips = p.getBool('tips') ?? tips;
    sounds = p.getBool('sounds') ?? sounds;
    vibration = p.getBool('vibration') ?? vibration;
    reminder = p.getBool('reminder') ?? reminder;
    final anchor = p.getString('reminderAnchor');
    if (reminderAnchors.containsKey(anchor)) reminderAnchor = anchor!;
    reminderMinutes = p.getInt('reminderMinutes') ?? reminderAnchors[reminderAnchor]!;
    backgroundLang = p.getString('reminderLang') ?? backgroundLang;
    reminderOffered = p.getBool('reminderOffered') ?? reminderOffered;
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
    await p.setBool('bagCheck', bagCheck);
    await p.setBool('comfortQuestion', comfortQuestion);
    await p.setBool('tips', tips);
    await p.setBool('sounds', sounds);
    await p.setBool('vibration', vibration);
    await p.setBool('reminder', reminder);
    await p.setString('reminderAnchor', reminderAnchor);
    await p.setInt('reminderMinutes', reminderMinutes);
    await p.setString('reminderLang', backgroundLang);
    await p.setBool('reminderOffered', reminderOffered);
    notifyListeners();
  }

  String temp(double? c, {bool unit = true}) {
    if (c == null) return '–';
    final v = fahrenheit ? c * 9 / 5 + 32 : c;
    // Left-to-right isolate keeps "11°C" intact inside Arabic text.
    return '\u2066${v.round()}${unit ? (fahrenheit ? '°F' : '°C') : '°'}\u2069';
  }
}
