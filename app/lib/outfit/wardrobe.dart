import '../models/forecast.dart';

/// Turns the engine's abstract outfit (same for everyone) into concrete
/// garments for a presentation and a style. Only the look changes here,
/// never the weather decision: warmth level, rain and wind protection come
/// from the collector.
///
/// Presentations: "neutral" uses unisex garments only; "menswear" and
/// "womenswear" may add pieces such as polos, blouses, skirts or dresses.
/// No presentation is assumed by default.
class OutfitPlan {
  final List<String> garments; // asset ids in app/assets/items
  OutfitPlan(this.garments);
  @override
  bool operator ==(Object other) => other is OutfitPlan && other.garments.join() == garments.join();
  @override
  int get hashCode => garments.join().hashCode;
}

const _warmLevels = {'very_light', 'light', 'everyday'};

String _top(String top, String style, bool women) {
  switch (top) {
    case 'tshirt_light':
      return {'smart': 'polo', 'elegant': women ? 'blouse' : 'shirt', 'modest': 'shirt'}[style] ?? 'tshirt_light';
    case 'tshirt':
      return {'smart': women ? 'blouse' : 'polo', 'elegant': women ? 'blouse' : 'shirt', 'modest': 'shirt'}[style] ??
          'tshirt';
    case 'long_sleeve':
      return {'smart': 'shirt', 'elegant': women ? 'blouse' : 'shirt', 'modest': 'shirt', 'sporty': 'sweatshirt'}[
              style] ??
          'long_sleeve';
    case 'sweater':
      return {'sporty': 'hoodie', 'modest': 'cardigan', 'smart': women ? 'cardigan' : 'sweater'}[style] ?? 'sweater';
  }
  return top;
}

String _bottom(String bottom, String style, bool women, bool avoidFlowy) {
  String pick;
  switch (bottom) {
    case 'shorts':
      pick = {
            'smart': women ? 'skirt' : 'light_trousers',
            'elegant': women ? 'skirt' : 'light_trousers',
            'modest': women ? 'maxi_skirt' : 'light_trousers',
          }[style] ??
          'shorts';
    case 'light_trousers':
      pick = {'elegant': women ? 'skirt' : 'light_trousers', 'modest': women ? 'maxi_skirt' : 'light_trousers'}[style] ??
          'light_trousers';
    case 'trousers':
      pick = {
            'casual': 'jeans',
            'minimal': 'jeans',
            'elegant': women ? 'skirt' : 'trousers',
            'modest': women ? 'maxi_skirt' : 'trousers',
          }[style] ??
          'trousers';
    default:
      pick = bottom; // warm_trousers
  }
  if (avoidFlowy && (pick == 'skirt' || pick == 'maxi_skirt')) {
    pick = bottom == 'shorts' ? 'light_trousers' : (bottom == 'warm_trousers' ? 'warm_trousers' : 'trousers');
  }
  return pick;
}

String? _outer(String outer, String style) {
  switch (outer) {
    case 'none':
      return null;
    case 'light_jacket':
      return style == 'sporty' ? 'windbreaker' : 'light_jacket';
    case 'warm_jacket':
      return style == 'elegant' ? 'coat' : 'warm_jacket';
  }
  return outer; // windbreaker, raincoat, coat
}

String _shoes(String footwear, String style) {
  if (footwear == 'sneakers') {
    return {'smart': 'loafers', 'elegant': 'loafers', 'sporty': 'running_shoes'}[style] ?? 'sneakers';
  }
  return footwear;
}

OutfitPlan planFor(Outfit o, String presentation, String style) {
  final women = presentation == 'womenswear';
  final avoidFlowy = o.has('avoid_flowy');
  final g = <String>[];
  final dress = women &&
      (style == 'elegant' || style == 'smart') &&
      _warmLevels.contains(o.level) &&
      !avoidFlowy &&
      !o.has('waterproof');
  if (dress) {
    g.add('dress');
  } else {
    g.add(_top(o.top, style, women));
    g.add(_bottom(o.bottom, style, women, avoidFlowy));
  }
  final outer = _outer(o.outer, style);
  if (outer != null) g.add(outer);
  g.add(_shoes(o.footwear, style));
  return OutfitPlan(g);
}

/// One alternative look for the same weather, or null if it would be the same.
OutfitPlan? alternativeFor(Outfit o, String presentation, String style) {
  final altStyle = style == 'casual' ? 'smart' : 'casual';
  final a = planFor(o, presentation, altStyle);
  return a == planFor(o, presentation, style) ? null : a;
}
