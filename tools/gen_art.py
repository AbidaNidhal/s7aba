"""Generate S7ABA's original illustrations as SVG.

    python tools/gen_art.py

Writes app/assets/mascot/*.svg, app/assets/items/*.svg, app/assets/weather/*.svg.
Everything is drawn from primitives here, so the whole set shares one
outline weight, palette and corner style. Edit the palette or a shape and
re-run. Licence: same as the repository (original work).
"""
from __future__ import annotations

from pathlib import Path

ROOT = Path(__file__).resolve().parents[1] / "app" / "assets"

INK = "#2E3150"
P = {
    "sun": "#FFC94D", "sun2": "#FFB020", "sky": "#6EC6FF", "sky2": "#3BA4F0",
    "coral": "#FF8A80", "coral2": "#F0675C", "mint": "#7ED9B5", "mint2": "#4FC195",
    "lav": "#B9A6FF", "lav2": "#9A82F5", "denim": "#6C8FC7", "denim2": "#4F6FA6",
    "khaki": "#D6C29A", "khaki2": "#BFA878", "char": "#6B7088", "char2": "#545970",
    "beige": "#F1E4CB", "cream": "#FFF7EA", "pink": "#FFB3C1", "rose": "#F48FB1",
    "olive": "#A3B86C", "white": "#FFFFFF", "cloud": "#EAF2FF", "grey": "#C9D2E3",
    "brown": "#B07A55", "brown2": "#8E5D3D", "red": "#F26D6D", "teal": "#5CC8C2",
}
SW = 3.5  # outline width for 96-unit icons


def svg(view: str, body: str, defs: str = "") -> str:
    d = f"<defs>{defs}</defs>" if defs else ""
    return (f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="{view}">{d}{body}</svg>\n')


def path(d: str, fill: str = "none", sw: float = SW, stroke: str = INK, extra: str = "") -> str:
    s = f' stroke="{stroke}" stroke-width="{sw}" stroke-linejoin="round" stroke-linecap="round"' if sw else ""
    return f'<path d="{d}" fill="{fill}"{s}{extra}/>'


def circle(cx, cy, r, fill="none", sw: float = SW, stroke=INK, extra="") -> str:
    s = f' stroke="{stroke}" stroke-width="{sw}"' if sw else ""
    return f'<circle cx="{cx}" cy="{cy}" r="{r}" fill="{fill}"{s}{extra}/>'


def ellipse(cx, cy, rx, ry, fill, sw: float = 0, stroke=INK, extra="") -> str:
    s = f' stroke="{stroke}" stroke-width="{sw}"' if sw else ""
    return f'<ellipse cx="{cx}" cy="{cy}" rx="{rx}" ry="{ry}" fill="{fill}"{s}{extra}/>'


def rect(x, y, w, h, rx, fill, sw: float = SW, stroke=INK) -> str:
    s = f' stroke="{stroke}" stroke-width="{sw}" stroke-linejoin="round"' if sw else ""
    return f'<rect x="{x}" y="{y}" width="{w}" height="{h}" rx="{rx}" fill="{fill}"{s}/>'


def shadow(cx=48, cy=88, rx=26) -> str:
    return ellipse(cx, cy, rx, 4, INK, extra=' opacity="0.10"')


# ======================================================================
# Mascot: S7ABA the cloud. 240 x 220 canvas.
# ======================================================================
BODY = [("c", 74, 122, 42), ("c", 120, 96, 56), ("c", 168, 120, 44),
        ("r", 52, 112, 138, 52, 26)]


def body(fill_id="body", tilt=0.0) -> str:
    def shapes(fill, sw):
        out = []
        for s in BODY:
            if s[0] == "c":
                out.append(circle(s[1], s[2], s[3], fill, sw))
            else:
                out.append(rect(s[1], s[2], s[3], s[4], s[5], fill, sw))
        return "".join(out)
    # outline pass then fill pass gives a single clean silhouette
    g = shapes(INK, 9) + shapes(f"url(#{fill_id})", 0)
    # soft highlight
    g += ellipse(98, 70, 20, 10, "#FFFFFF", extra=' opacity="0.7" transform="rotate(-20 98 70)"')
    if tilt:
        return f'<g transform="rotate({tilt} 120 130)">{g}</g>'
    return g


def body_defs(top="#FFFFFF", bottom="#D8E6FF", fid="body") -> str:
    return (f'<linearGradient id="{fid}" gradientUnits="userSpaceOnUse" x1="0" y1="40" x2="0" y2="170">'
            f'<stop offset="0" stop-color="{top}"/><stop offset="1" stop-color="{bottom}"/></linearGradient>')


def eyes_open(dx=0, look=0) -> str:
    out = ""
    for x in (100 + dx, 140 + dx):
        out += ellipse(x + look, 124, 7.5, 9.5, INK)
        out += circle(x + look - 2.5, 120.5, 2.8, "#FFFFFF", 0)
    return out


def eyes_happy() -> str:
    return (path("M92 126 Q100 116 108 126", sw=5) + path("M132 126 Q140 116 148 126", sw=5))


def eyes_closed() -> str:
    return (path("M92 124 Q100 130 108 124", sw=4.5) + path("M132 124 Q140 130 148 124", sw=4.5))


def eyes_squeeze() -> str:
    return (path("M93 118 L106 124 L93 130", sw=4.5) + path("M147 118 L134 124 L147 130", sw=4.5))


def cheeks(op="0.75", big=False) -> str:
    rx = 11 if big else 9
    return (ellipse(84, 141, rx, 5.5, P["pink"], extra=f' opacity="{op}"') +
            ellipse(156, 141, rx, 5.5, P["pink"], extra=f' opacity="{op}"'))


def smile() -> str:
    return path("M110 140 Q120 150 130 140", sw=4.5)


def smile_open() -> str:
    return path("M107 138 Q120 158 133 138 Z", fill="#7A3B4E", sw=4) + \
        path("M113 147 Q120 152 127 147", fill=P["coral"], sw=0)


def mouth_o() -> str:
    return ellipse(120, 145, 5, 6, "#7A3B4E", sw=3.5)


def mouth_wavy() -> str:
    return path("M108 145 Q113 140 118 145 Q123 150 128 145 Q131 142 133 144", sw=4)


def sun_disc(cx, cy, r) -> str:
    rays = ""
    import math
    for i in range(8):
        a = i * math.pi / 4
        x1, y1 = cx + math.cos(a) * (r + 7), cy + math.sin(a) * (r + 7)
        x2, y2 = cx + math.cos(a) * (r + 15), cy + math.sin(a) * (r + 15)
        rays += path(f"M{x1:.1f} {y1:.1f} L{x2:.1f} {y2:.1f}", sw=5, stroke=P["sun2"])
    return rays + circle(cx, cy, r, P["sun"], 4, P["sun2"])


def drop(x, y, s=1.0, fill=None) -> str:
    fill = fill or P["sky"]
    return path(f"M{x} {y} q{-6*s:.1f} {9*s:.1f} 0 {13*s:.1f} q{6*s:.1f} {-4*s:.1f} 0 {-13*s:.1f} Z",
                fill=fill, sw=2.5, stroke=P["sky2"])


def sunglasses_mascot() -> str:
    g = ('<linearGradient id="lens" x1="0" y1="0" x2="1" y2="1">'
         f'<stop offset="0" stop-color="#3A3F66"/><stop offset="1" stop-color="{INK}"/></linearGradient>')
    body_ = (rect(84, 113, 30, 20, 9, "url(#lens)", 3.5) + rect(126, 113, 30, 20, 9, "url(#lens)", 3.5)
             + path("M114 120 Q120 116 126 120", sw=3.5)
             + path("M89 118 L97 118", sw=3, stroke="#FFFFFF", extra=' opacity="0.8"')
             + path("M131 118 L139 118", sw=3, stroke="#FFFFFF", extra=' opacity="0.8"'))
    return g, body_


def umbrella_mascot() -> str:
    canopy = "M128 52 Q180 -6 232 52 Q219 44 206 52 Q193 44 180 52 Q167 44 154 52 Q141 44 128 52 Z"
    return (path("M180 50 L180 128 Q180 140 170 140 Q162 140 162 132", sw=5)
            + path(canopy, fill=P["coral"], sw=4)
            + path("M154 52 Q160 20 180 12 M206 52 Q200 20 180 12", sw=3, stroke=P["coral2"])
            + circle(180, 10, 4, INK, 0)
            + circle(172, 136, 7, "#FFFFFF", 4))  # little hand


def scarf_mascot() -> str:
    return (path("M58 150 Q120 172 182 150 L184 166 Q120 188 56 166 Z", fill=P["red"], sw=4)
            + path("M150 166 L148 204 L170 204 L166 162 Z", fill=P["red"], sw=4)
            + path("M152 192 L168 192 M151 182 L167 182", sw=3, stroke="#FFFFFF")
            + path("M80 160 L84 172 M100 164 L102 176 M120 166 L120 178 M140 164 L138 176", sw=3, stroke="#FFFFFF", extra=' opacity="0.8"'))


def beanie_mascot() -> str:
    return (path("M84 58 Q120 18 156 58 Z", fill=P["sky"], sw=4)
            + rect(80, 54, 80, 14, 7, P["sky2"], 4) + circle(120, 26, 9, "#FFFFFF", 4))


def wind_lines() -> str:
    return (path("M6 70 Q30 62 48 70 Q62 78 52 88 Q44 94 38 86", sw=5, stroke=P["sky2"])
            + path("M2 112 L40 112 Q54 112 54 100", sw=5, stroke=P["sky2"])
            + path("M10 150 Q30 144 44 150", sw=5, stroke=P["sky2"])
            + path("M200 64 L232 58", sw=4, stroke=P["sky"])
            + path("M206 96 L236 92", sw=4, stroke=P["sky"])
            + ellipse(214, 150, 7, 4, P["mint"], 3, extra=' transform="rotate(-30 214 150)"'))


def sweat() -> str:
    return drop(170, 84, 1.1, "#BFE7FF") + drop(64, 96, 0.9, "#BFE7FF")


def zzz() -> str:
    return (path("M176 40 L192 40 L176 56 L192 56", sw=4) + path("M200 16 L212 16 L200 28 L212 28", sw=3.5))


def sparkle(x, y, s=1.0, c=None) -> str:
    c = c or P["sun"]
    d = f"M{x} {y-10*s} Q{x+2*s} {y-2*s} {x+10*s} {y} Q{x+2*s} {y+2*s} {x} {y+10*s} Q{x-2*s} {y+2*s} {x-10*s} {y} Q{x-2*s} {y-2*s} {x} {y-10*s} Z"
    return path(d, fill=c, sw=2.5, stroke=P["sun2"])


def mini_cloud(x, y, s=1.0, fill="#DDE5F2") -> str:
    d = (f"M{x} {y} q0 {-12*s} {12*s} {-12*s} q{4*s} {-12*s} {18*s} {-10*s} "
         f"q{14*s} {-2*s} {14*s} {12*s} q{10*s} 0 {10*s} {10*s} z")
    return path(d, fill=fill, sw=3.5)


def mascots() -> dict[str, str]:
    view = "0 0 240 220"
    floor = ellipse(120, 206, 70, 7, INK, extra=' opacity="0.08"')
    out = {}
    out["happy"] = svg(view, floor + body() + eyes_happy() + cheeks() + smile_open()
                       + sparkle(40, 50) + sparkle(204, 70, 0.7, P["pink"]), body_defs())
    g, glasses = sunglasses_mascot()
    out["sunny"] = svg(view, floor + sun_disc(196, 46, 24) + body() + glasses + cheeks() + smile_open(),
                       body_defs("#FFFFFF", "#FFF1CF") + g)
    out["rainy"] = svg(view, floor + body() + eyes_open(look=3) + cheeks() + smile() + umbrella_mascot()
                       + drop(30, 40) + drop(52, 70, 0.8) + drop(18, 96, 0.9) + drop(112, 22, 0.7),
                       body_defs("#FFFFFF", "#D3E4FA"))
    out["cold"] = svg(view, floor + body() + beanie_mascot() + eyes_closed() + cheeks("0.95", True)
                      + mouth_wavy() + scarf_mascot()
                      + sparkle(30, 60, 0.8, "#FFFFFF") + sparkle(210, 40, 0.6, "#FFFFFF"),
                      body_defs("#FFFFFF", "#CFE0FF"))
    out["windy"] = svg(view, floor + wind_lines()
                       + f'<g transform="rotate(-10 120 130) translate(14 0)">{body()}{eyes_squeeze()}{cheeks()}{mouth_o()}</g>',
                       body_defs("#FFFFFF", "#DDE9FA"))
    out["hot"] = svg(view, floor + sun_disc(200, 40, 22) + body() + eyes_closed() + cheeks("1", True)
                     + smile_open() + sweat(), body_defs("#FFFFFF", "#FFE0CC"))
    out["cloudy"] = svg(view, floor + mini_cloud(170, 46, 1.1) + body() + eyes_open() + cheeks() + smile(),
                        body_defs("#FFFFFF", "#DCE3EF"))
    out["unknown"] = svg(view, floor + body() + eyes_closed() + cheeks("0.5") + mouth_o() + zzz(),
                         body_defs("#FFFFFF", "#E3E6EE"))
    # app icon artwork (square, padded)
    out["icon"] = svg("0 0 240 240",
                      rect(0, 0, 240, 240, 0, "url(#bg)", 0)
                      + '<g transform="translate(0 8)">' + body() + eyes_happy() + cheeks() + smile_open() + "</g>",
                      body_defs() + '<linearGradient id="bg" x1="0" y1="0" x2="1" y2="1">'
                      f'<stop offset="0" stop-color="{P["sky"]}"/><stop offset="1" stop-color="{P["lav"]}"/></linearGradient>')
    return out


# ======================================================================
# Clothing and accessory items. 96 x 96 canvas.
# ======================================================================
def tee(fill, long=False, neck="crew"):
    if long:
        d = "M32 16 L18 22 L8 72 L20 75 L27 42 L27 84 L69 84 L69 42 L76 75 L88 72 L78 22 L64 16 Q48 28 32 16 Z"
    else:
        d = "M32 16 L18 22 L7 40 L20 48 L27 40 L27 84 L69 84 L69 40 L76 48 L89 40 L78 22 L64 16 Q48 28 32 16 Z"
    return path(d, fill=fill)


def item_svgs() -> dict[str, str]:
    v = "0 0 96 96"
    I: dict[str, str] = {}
    sh = shadow()
    I["tshirt"] = svg(v, sh + tee(P["sky"]) + path("M36 18 Q48 26 60 18", sw=2.5))
    I["tshirt_light"] = svg(v, sh + path("M34 12 L34 26 Q27 34 27 44 L27 84 L69 84 L69 44 Q69 34 62 26 L62 12 L56 12 Q48 32 40 12 Z", fill=P["sun"]))
    I["polo"] = svg(v, sh + tee(P["mint"]) + path("M36 17 L44 28 L48 20 L52 28 L60 17", fill=P["mint2"], sw=3)
                    + path("M48 22 L48 38", sw=2.5) + circle(48, 30, 1.6, INK, 0) + circle(48, 35, 1.6, INK, 0))
    I["shirt"] = svg(v, sh + tee(P["cream"], long=True) + path("M36 17 L44 28 L48 20 L52 28 L60 17", fill="#FFFFFF", sw=3)
                     + path("M48 22 L48 84", sw=2.5) + "".join(circle(48, y, 1.7, INK, 0) for y in (34, 46, 58, 70)))
    I["long_sleeve"] = svg(v, sh + tee(P["lav"], long=True) + path("M36 18 Q48 26 60 18", sw=2.5)
                           + path("M10 66 L21 69 M86 66 L75 69", sw=2.5))
    I["blouse"] = svg(v, sh + path("M34 16 L20 22 Q8 34 10 50 L22 52 L28 40 Q24 62 26 84 L70 84 Q72 62 68 40 L74 52 L86 50 Q88 34 76 22 L62 16 Q48 30 34 16 Z", fill=P["pink"])
                      + path("M36 18 Q42 26 48 22 Q54 26 60 18", sw=2.5) + path("M30 60 Q48 66 66 60", sw=2.5, stroke=P["rose"]))
    I["sweater"] = svg(v, sh + tee(P["coral"], long=True) + path("M36 18 Q48 28 60 18", sw=3)
                       + path("M27 76 L69 76", sw=2.5) + path("M9 66 L21 69 M87 66 L75 69", sw=2.5)
                       + path("M33 48 l5 -5 l5 5 l5 -5 l5 5 l5 -5 l5 5", sw=2.5, stroke="#FFFFFF"))
    I["cardigan"] = svg(v, sh + tee(P["olive"], long=True) + path("M36 17 L48 52 L60 17", fill=P["cream"], sw=3)
                        + path("M48 52 L48 84", sw=2.5) + "".join(circle(52, y, 2, INK, 0) for y in (58, 68, 78)))
    I["sweatshirt"] = svg(v, sh + tee(P["grey"], long=True) + path("M36 18 Q48 28 60 18", sw=3)
                          + path("M27 77 L69 77 M9 66 L21 69 M87 66 L75 69", sw=2.5))
    I["hoodie"] = svg(v, sh + tee(P["teal"], long=True) + path("M32 18 Q34 4 48 4 Q62 4 64 18 Q48 30 32 18 Z", fill=P["teal"], sw=3)
                      + path("M44 24 L43 38 M52 24 L53 38", sw=2.5) + rect(36, 56, 24, 14, 5, "none", 2.5))
    pants = "M27 12 L69 12 L73 86 L54 86 L48 38 L42 86 L23 86 Z"
    I["jeans"] = svg(v, sh + path(pants, fill=P["denim"]) + path("M27 20 L69 20", sw=2.5)
                     + path("M31 20 Q33 30 40 30 M65 20 Q63 30 56 30", sw=2.5, stroke=P["sun"])
                     + path("M48 20 L48 34", sw=2.5))
    I["trousers"] = svg(v, sh + path(pants, fill=P["khaki"]) + path("M27 20 L69 20", sw=2.5)
                        + path("M37 26 L33 82 M59 26 L63 82", sw=2, stroke=P["khaki2"]))
    I["light_trousers"] = svg(v, sh + path("M27 12 L69 12 L76 86 L55 86 L48 38 L41 86 L20 86 Z", fill=P["beige"])
                              + path("M27 20 L69 20", sw=2.5) + path("M38 28 L32 82 M58 28 L64 82", sw=2, stroke=P["khaki"]))
    I["warm_trousers"] = svg(v, sh + path(pants, fill=P["char"]) + path("M27 20 L69 20", sw=2.5)
                             + path("M37 26 L33 82 M59 26 L63 82", sw=2, stroke=P["char2"]))
    I["shorts"] = svg(v, sh + path("M24 24 L72 24 L77 64 L55 66 L48 42 L41 66 L19 64 Z", fill=P["mint"])
                      + path("M24 32 L72 32", sw=2.5) + path("M48 32 L48 42", sw=2.5))
    I["skirt"] = svg(v, sh + path("M33 20 L63 20 L78 78 Q48 86 18 78 Z", fill=P["lav"]) + rect(32, 16, 32, 8, 3, P["lav2"], 3)
                     + path("M42 26 L36 78 M54 26 L60 78", sw=2, stroke=P["lav2"]))
    I["maxi_skirt"] = svg(v, sh + path("M34 10 L62 10 L76 86 Q48 92 20 86 Z", fill=P["olive"]) + rect(33, 7, 30, 8, 3, "#8DA155", 3)
                          + path("M42 16 L34 86 M54 16 L62 86", sw=2, stroke="#8DA155"))
    I["dress"] = svg(v, sh + path("M38 8 L58 8 L60 28 Q66 34 63 42 L80 84 Q48 92 16 84 L33 42 Q30 34 36 28 Z", fill=P["coral"])
                     + path("M35 40 Q48 46 61 40", sw=2.5) + path("M38 8 Q48 20 58 8", sw=2.5)
                     + circle(40, 62, 2.4, "#FFFFFF", 0) + circle(56, 70, 2.4, "#FFFFFF", 0) + circle(46, 78, 2.4, "#FFFFFF", 0))
    jacket = "M32 14 L16 22 L8 74 L21 77 L27 44 L27 86 L69 86 L69 44 L75 77 L88 74 L80 22 L64 14 Z"
    I["light_jacket"] = svg(v, sh + path(jacket, fill=P["denim"]) + path("M32 14 L40 30 L48 22 L56 30 L64 14", fill=P["denim2"], sw=3)
                            + path("M48 22 L48 86", sw=2.5) + rect(31, 50, 11, 9, 2, "none", 2.5) + rect(54, 50, 11, 9, 2, "none", 2.5))
    I["windbreaker"] = svg(v, sh + path(jacket, fill=P["teal"]) + path("M27 50 L69 38 L69 56 L27 66 Z", fill=P["sun"], sw=0)
                           + path(jacket) + path("M34 14 Q34 2 48 2 Q62 2 62 14", fill=P["teal"], sw=3) + path("M48 14 L48 86", sw=2.5))
    I["raincoat"] = svg(v, sh + path("M32 16 L16 24 L8 74 L21 77 L26 46 L22 90 L74 90 L70 46 L75 77 L88 74 L80 24 L64 16 Z", fill=P["sun"])
                        + path("M30 18 Q30 2 48 2 Q66 2 66 18 Q48 26 30 18 Z", fill=P["sun"], sw=3)
                        + path("M48 22 L48 90", sw=2.5) + "".join(circle(53, y, 2.2, INK, 0) for y in (36, 52, 68)))
    I["warm_jacket"] = svg(v, sh + path(jacket, fill=P["coral"]) + path("M27 34 L69 34 M27 50 L69 50 M27 66 L69 66 M12 46 L25 48 M84 46 L71 48 M10 62 L23 64 M86 62 L73 64", sw=2.5)
                           + rect(34, 6, 28, 12, 6, P["coral2"], 3) + path("M48 14 L48 86", sw=2.5))
    I["coat"] = svg(v, sh + path("M32 12 L16 20 L8 74 L21 77 L26 44 L22 92 L74 92 L70 44 L75 77 L88 74 L80 20 L64 12 Z", fill=P["brown"])
                    + path("M32 12 L42 40 L48 30 L54 40 L64 12", fill=P["brown2"], sw=3)
                    + path("M24 58 L72 58", sw=4) + rect(43, 54, 10, 8, 2, P["sun"], 2.5)
                    + "".join(circle(x, y, 2, INK, 0) for x in (42, 54) for y in (68, 80)))
    shoe = "M8 64 Q10 48 26 46 L42 44 Q50 30 64 32 L70 48 Q86 50 89 62 L89 68 L8 68 Z"
    I["sneakers"] = svg(v, shadow(48, 80, 38) + path(shoe, fill="#FFFFFF") + rect(6, 66, 85, 9, 4, P["sky"], 3.2)
                        + path("M46 42 L56 46 M43 48 L53 52 M40 54 L50 58", sw=2.5) + path("M70 48 Q74 58 89 62", sw=2.5))
    I["running_shoes"] = svg(v, shadow(48, 80, 38) + path(shoe, fill=P["coral"]) + rect(6, 66, 85, 9, 4, "#FFFFFF", 3.2)
                             + path("M20 58 Q40 50 62 58", sw=3, stroke="#FFFFFF") + path("M46 42 L56 46 M43 48 L53 52", sw=2.5))
    I["loafers"] = svg(v, shadow(48, 78, 38) + path("M8 66 Q8 52 24 52 L56 50 Q80 50 88 62 L88 70 L8 70 Z", fill=P["brown2"])
                       + rect(6, 68, 84, 7, 3, INK, 0) + path("M50 52 Q58 60 70 54", sw=3, stroke=P["sun"]))
    I["sandals"] = svg(v, shadow(48, 80, 38) + rect(8, 64, 80, 10, 5, P["khaki"], 3.2)
                       + path("M24 64 Q30 44 42 64 M44 64 Q56 40 68 64", sw=4.5, stroke=P["brown2"]) + path("M30 52 L60 52", sw=3, stroke=P["brown2"]))
    I["boots"] = svg(v, shadow(48, 82, 36) + path("M28 10 L56 10 L58 52 Q80 52 86 64 L86 74 L18 74 L20 52 Z", fill=P["brown"])
                     + rect(16, 72, 72, 8, 3, INK, 0) + path("M28 18 L56 18", sw=2.5) + path("M30 30 L54 30", sw=2.5, stroke=P["brown2"]))
    I["waterproof_shoes"] = svg(v, shadow(48, 84, 34) + path("M30 8 L60 8 L60 54 Q80 54 84 68 L84 76 L22 76 L26 52 Z", fill=P["mint"])
                                + rect(20, 74, 66, 8, 3, P["mint2"], 3) + path("M30 16 L60 16", sw=2.5)
                                + path("M36 22 L36 46", sw=4, stroke="#FFFFFF", extra=' opacity="0.7"'))
    # accessories
    I["sunglasses"] = svg(v, shadow(48, 74, 30) + path("M6 40 L90 40", sw=3.5)
                          + path("M10 40 L42 40 Q42 62 26 62 Q10 62 10 40 Z", fill=INK)
                          + path("M54 40 L86 40 Q86 62 70 62 Q54 62 54 40 Z", fill=INK)
                          + path("M16 45 L26 45 M60 45 L70 45", sw=3, stroke="#FFFFFF", extra=' opacity="0.8"'))
    I["sunscreen"] = svg(v, shadow(48, 88, 20) + rect(30, 20, 36, 66, 10, P["sun"]) + rect(36, 6, 24, 16, 4, P["coral"])
                         + circle(48, 54, 11, "#FFFFFF", 2.5) + circle(48, 54, 5, P["sun2"], 0)
                         + path("M38 74 L58 74", sw=2.5))
    I["cap"] = svg(v, shadow(48, 76, 34) + path("M16 60 Q16 24 50 24 Q80 24 80 60 Z", fill=P["sky"])
                   + path("M50 60 Q74 54 92 64 Q76 72 50 66 Z", fill=P["sky2"]) + circle(48, 22, 4, P["sky2"], 2.5)
                   + path("M48 26 L48 58", sw=2, stroke=P["sky2"]))
    canopy = "M8 50 Q48 0 88 50 Q78 42 68 50 Q58 42 48 50 Q38 42 28 50 Q18 42 8 50 Z"
    I["umbrella"] = svg(v, shadow(48, 90, 20) + path(canopy, fill=P["coral"]) + path("M48 50 L48 80 Q48 88 40 88 Q34 88 34 82", sw=4)
                        + path("M28 50 Q32 22 48 12 M68 50 Q64 22 48 12", sw=2.5, stroke=P["coral2"]) + circle(48, 10, 3, INK, 0))
    I["umbrella_small"] = svg(v, shadow(48, 88, 16) + path("M44 18 L56 18 L62 74 L38 74 Z", fill=P["lav"])
                              + path("M48 18 L46 74 M52 18 L54 74", sw=2, stroke=P["lav2"]) + rect(42, 72, 12, 14, 5, INK, 0)
                              + rect(38, 40, 20, 7, 3, P["lav2"], 2.5) + path("M48 18 L48 8", sw=3))
    I["scarf"] = svg(v, shadow(48, 88, 26) + path("M14 26 Q48 46 82 26 L84 40 Q48 62 12 40 Z", fill=P["red"])
                     + path("M52 48 L48 86 L66 86 L66 44 Z", fill=P["red"]) + path("M50 72 L66 72 M50 62 L66 62", sw=3, stroke="#FFFFFF")
                     + path("M48 86 L48 92 M54 86 L54 92 M60 86 L60 92 M66 86 L66 92", sw=2.5))
    I["gloves"] = svg(v, shadow(48, 88, 30) + path("M14 50 Q10 30 22 26 Q26 14 36 18 Q44 22 42 40 L46 40 Q50 44 44 52 L40 80 L18 80 Z", fill=P["sky"])
                      + rect(16, 74, 26, 10, 4, P["sky2"], 3)
                      + path("M54 50 Q50 30 62 26 Q66 14 76 18 Q84 22 82 40 L86 40 Q90 44 84 52 L80 80 L58 80 Z", fill=P["lav"])
                      + rect(56, 74, 26, 10, 4, P["lav2"], 3))
    I["water"] = svg(v, shadow(48, 90, 18) + rect(32, 24, 32, 64, 12, "#BFE7FF") + rect(38, 8, 20, 16, 5, P["sky2"])
                     + path("M34 46 L62 46", sw=2.5) + path("M40 52 Q48 60 56 52", sw=0, fill=P["sky"])
                     + path("M40 34 L40 80", sw=3, stroke="#FFFFFF", extra=' opacity="0.7"'))
    I["jacket"] = I["light_jacket"]
    return I


# ======================================================================
# Weather condition icons. 96 x 96.
# ======================================================================
def cloud_shape(x, y, s=1.0, fill="#FFFFFF") -> str:
    d = (f"M{x+14*s} {y+40*s} Q{x} {y+40*s} {x} {y+28*s} Q{x} {y+16*s} {x+14*s} {y+16*s} "
         f"Q{x+18*s} {y} {x+36*s} {y} Q{x+52*s} {y} {x+56*s} {y+14*s} Q{x+72*s} {y+14*s} {x+72*s} {y+27*s} "
         f"Q{x+72*s} {y+40*s} {x+58*s} {y+40*s} Z")
    return path(d, fill=fill)


def weather_svgs() -> dict[str, str]:
    v = "0 0 96 96"
    W = {}

    def sun(cx, cy, r):
        import math
        rays = "".join(path(f"M{cx+math.cos(i*math.pi/4)*(r+6):.1f} {cy+math.sin(i*math.pi/4)*(r+6):.1f} "
                            f"L{cx+math.cos(i*math.pi/4)*(r+13):.1f} {cy+math.sin(i*math.pi/4)*(r+13):.1f}", sw=4, stroke=P["sun2"])
                       for i in range(8))
        return rays + circle(cx, cy, r, P["sun"], 3.5, P["sun2"])
    W["clear"] = svg(v, sun(48, 48, 20))
    W["clear_night"] = svg(v, path("M58 14 Q30 18 30 48 Q30 78 62 80 Q44 70 44 48 Q44 26 58 14 Z", fill="#FFE7A3", stroke=P["sun2"])
                           + sparkle(70, 30, 0.6) + sparkle(76, 58, 0.45))
    W["partly_cloudy"] = svg(v, sun(36, 34, 15) + cloud_shape(18, 40, 0.95))
    W["cloudy"] = svg(v, cloud_shape(30, 18, 0.8, "#DDE5F2") + cloud_shape(10, 36, 1.0))
    W["fog"] = svg(v, cloud_shape(12, 14, 1.0, "#E9EDF5") + path("M14 66 L82 66 M22 78 L74 78 M30 90 L66 90", sw=4, stroke=P["grey"]))
    W["showers"] = svg(v, sun(32, 26, 13) + cloud_shape(14, 30, 0.95) + drop(36, 74, 0.9) + drop(56, 76, 0.9))
    W["rain"] = svg(v, cloud_shape(12, 12, 1.0, "#E3EAF6") + drop(28, 62) + drop(48, 68) + drop(68, 62))
    W["thunder"] = svg(v, cloud_shape(12, 10, 1.0, "#D5DCEA") + path("M50 50 L38 72 L50 72 L42 92 L64 64 L52 64 L60 50 Z", fill=P["sun"], stroke=P["sun2"]))
    W["snow"] = svg(v, cloud_shape(12, 12, 1.0) + "".join(sparkle(x, y, 0.5, "#BFE7FF") for x, y in ((28, 70), (48, 80), (68, 70))))
    W["unknown"] = svg(v, cloud_shape(12, 22, 1.0, "#EEF0F5") + circle(48, 44, 2.5, INK, 0) + path("M42 36 Q48 28 54 34 Q56 40 48 42", sw=3))
    return W


def main() -> None:
    groups = {"mascot": mascots(), "items": item_svgs(), "weather": weather_svgs()}
    for folder, files in groups.items():
        d = ROOT / folder
        d.mkdir(parents=True, exist_ok=True)
        for name, content in files.items():
            (d / f"{name}.svg").write_text(content, encoding="utf-8")
        print(folder, len(files))


if __name__ == "__main__":
    main()
