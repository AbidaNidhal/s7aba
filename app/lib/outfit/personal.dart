import '../models/forecast.dart';

/// Moves the clothing advice for one person who is often colder or warmer
/// than the average. The weather values never change: only the clothing level
/// is chosen again, with the same rules as the collector.
///
/// The tables below mirror collector/s7aba/engine/rules.toml.
/// test/personal_test.dart reads that file and fails if they differ.
class ClothingLevel {
  final String id;
  final double minFeels;
  final String top, bottom, outer;
  const ClothingLevel(this.id, this.minFeels, this.top, this.bottom, this.outer);
}

const clothingLevels = [
  ClothingLevel('very_light', 28, 'tshirt_light', 'shorts', 'none'),
  ClothingLevel('light', 24, 'tshirt', 'light_trousers', 'none'),
  ClothingLevel('everyday', 20, 'tshirt', 'trousers', 'none'),
  ClothingLevel('long_sleeves', 17, 'long_sleeve', 'trousers', 'none'),
  ClothingLevel('light_jacket', 14, 'long_sleeve', 'trousers', 'light_jacket'),
  ClothingLevel('sweater', 10, 'sweater', 'trousers', 'light_jacket'),
  ClothingLevel('warm_jacket', 5, 'sweater', 'warm_trousers', 'warm_jacket'),
  ClothingLevel('heavy_winter', -99, 'sweater', 'warm_trousers', 'coat'),
];
const scarfFeels = 10.0;
const glovesFeels = 5.0;
const sandalsMinLevel = 'light';
const bootsMaxLevel = 'warm_jacket';

const _carryLayers = {'light_jacket', 'sweater', 'long_sleeve', 'warm_jacket', 'coat', 'windbreaker'};

int levelIndexFor(double feels) => clothingLevels.indexWhere((l) => feels >= l.minFeels);
int _indexOf(String id) => clothingLevels.indexWhere((l) => l.id == id);

/// The published "feels" is rounded to 0.1, so a value on a limit can belong
/// to either side.
bool _agrees(Period p) =>
    clothingLevels[levelIndexFor(p.feels)].id == p.level ||
    clothingLevels[levelIndexFor(p.feels - 0.05)].id == p.level;

/// [offset] in °C: negative for a person who feels the cold more.
/// Returns [day] itself when nothing changes, or when the published advice
/// does not follow the table in this app version (rules changed since).
Day personalise(Day day, double offset) {
  final o = day.outfit;
  if (offset == 0 || o == null || day.periods.isEmpty || !day.periods.every(_agrees)) return day;

  final index = {for (final p in day.periods) p.name: levelIndexFor(p.feels + offset)};
  final baseIndex = index.values.reduce((a, b) => a < b ? a : b);
  final coldIndex = index.values.reduce((a, b) => a > b ? a : b);
  final base = clothingLevels[baseIndex], cold = clothingLevels[coldIndex];

  var outer = base.outer;
  if (o.has('windproof') && outer == 'none') outer = 'windbreaker';
  if (o.outer == 'raincoat') outer = 'raincoat';

  Carry? carry;
  if (coldIndex > baseIndex) {
    var item = cold.outer != 'none' ? cold.outer : cold.top;
    if (item == outer || item == base.top) item = outer != 'light_jacket' ? 'light_jacket' : 'sweater';
    if (_carryLayers.contains(item)) {
      carry = Carry(item, [for (final p in day.periods) if (index[p.name]! > baseIndex) p.name]);
    }
  }

  var shoes = 'sneakers';
  if (o.footwear == 'waterproof_shoes') {
    shoes = o.footwear;
  } else if (coldIndex >= _indexOf(bootsMaxLevel)) {
    shoes = 'boots';
  } else if (coldIndex <= _indexOf(sandalsMinLevel) && day.rainDecision == 'none') {
    shoes = 'sandals';
  }

  // Rain, sun and heat items stay. Warm items are decided again.
  final feelsMin = day.periods.map((p) => p.feels).reduce((a, b) => a < b ? a : b);
  const warm = {'scarf', 'gloves', 'jacket'};
  final accessories = [
    for (final a in day.accessories) if (!warm.contains(a.id)) a,
    if (feelsMin + offset <= scarfFeels) Accessory('scarf', 'cold', {'feels': feelsMin}),
    if (feelsMin + offset <= glovesFeels) Accessory('gloves', 'very_cold', {'feels': feelsMin}),
    if (carry != null) Accessory('jacket', 'carry_${carry.when.first}', {'item': carry.item}),
  ];

  return day.withAdvice(
    outfit: Outfit(base.id, base.top, base.bottom, outer, shoes, o.modifiers, carry, o.fabrics),
    accessories: accessories,
    messages: _messages(day.messages, carry, stillPerfect: carry == null && (base.id == 'everyday' || base.id == 'long_sleeves')),
  );
}

List<Message> _messages(List<Message> old, Carry? carry, {required bool stillPerfect}) {
  final out = <Message>[];
  var at = 0; // the carry line follows rain and strong wind, as in the collector
  var wasPerfect = false;
  for (final m in old) {
    if (m.key.startsWith('carry_')) continue;
    if (m.key == 'perfect_day' && !stillPerfect) {
      wasPerfect = true;
      continue;
    }
    out.add(m);
    final urgent = m.key.startsWith('rain_') && m.key != 'rain_none' || m.key == 'wind_very_windy' || m.key == 'wind_dangerous';
    if (urgent) at = out.length;
  }
  if (carry != null) out.insert(at, Message('carry_${carry.when.first}', {'item': carry.item}));
  if (wasPerfect) out.add(Message('rain_none', const {}));
  return out;
}
