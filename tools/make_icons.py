#!/usr/bin/env python
# -*- coding: utf-8 -*-
"""
FlowLink Icon-Generator.

Erzeugt alle Mod-/Tab-Icons als 256x256 DDS (DXT5, komprimiert -> keine
"raw format"-Warnung mehr). Tab-Icons sind weisse Silhouetten auf transparent
(die GIANTS-UI toent sie selbst); das Mod-Store-Icon ist ein farbiges Logo.

Ausfuehren:  ./.iconvenv/Scripts/python.exe tools/make_icons.py
"""
import os
import math
from PIL import Image, ImageDraw, ImageFilter


def lerp(a, b, t):
    return int(round(a + (b - a) * t))

SS = 4                      # Supersampling-Faktor fuer weiche Kanten
OUT = 256
C = OUT * SS               # Arbeits-Canvas
WHITE = (255, 255, 255, 255)
CLEAR = (0, 0, 0, 0)

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))


def canvas():
    return Image.new("RGBA", (C, C), CLEAR)


def save(img, relpath):
    small = img.resize((OUT, OUT), Image.LANCZOS)
    path = os.path.join(ROOT, relpath)
    os.makedirs(os.path.dirname(path), exist_ok=True)
    small.save(path, format="DDS", pixel_format="DXT5")
    print("wrote", relpath)


def s(v):
    return int(round(v * SS))


# --- Grundformen -----------------------------------------------------------

def rrect(d, box, r, fill):
    d.rounded_rectangle([s(box[0]), s(box[1]), s(box[2]), s(box[3])],
                        radius=s(r), fill=fill)


def circle(d, cx, cy, rad, fill):
    d.ellipse([s(cx - rad), s(cy - rad), s(cx + rad), s(cy + rad)], fill=fill)


def thick_line(d, p0, p1, w, fill):
    d.line([s(p0[0]), s(p0[1]), s(p1[0]), s(p1[1])], fill=fill, width=s(w))


def arrow_head(d, tip, ang, size, fill):
    a = math.radians(ang)
    left = (tip[0] - size * math.cos(a - math.radians(28)),
            tip[1] - size * math.sin(a - math.radians(28)))
    right = (tip[0] - size * math.cos(a + math.radians(28)),
             tip[1] - size * math.sin(a + math.radians(28)))
    d.polygon([(s(tip[0]), s(tip[1])), (s(left[0]), s(left[1])),
               (s(right[0]), s(right[1]))], fill=fill)


# --- Glyphen ---------------------------------------------------------------

def glyph_flow(d, col=WHITE):
    """Verteil-Netz: eine Quelle oben, zwei Ziele unten (was FlowLink tut)."""
    src = (128, 74)
    t1, t2 = (74, 188), (182, 188)
    thick_line(d, src, (t1[0] + 6, t1[1] - 14), 13, col)
    thick_line(d, src, (t2[0] - 6, t2[1] - 14), 13, col)
    arrow_head(d, (t1[0] + 3, t1[1] - 20), 245, 34, col)
    arrow_head(d, (t2[0] - 3, t2[1] - 20), 295, 34, col)
    circle(d, src[0], src[1], 34, col)
    circle(d, t1[0], t1[1], 26, col)
    circle(d, t2[0], t2[1], 26, col)


def glyph_factory(d, col=WHITE):
    """Produktion: Fabrik mit Saegezahndach + Schornstein + Rauch."""
    # Schornstein
    rrect(d, (170, 60, 196, 150), 4, col)
    circle(d, 183, 46, 12, col)
    circle(d, 205, 34, 9, col)
    circle(d, 223, 26, 6, col)
    # Koerper
    rrect(d, (44, 150, 212, 208), 6, col)
    # Saegezahndach
    roof = []
    x = 48
    while x < 165:
        roof += [(s(x), s(150)), (s(x + 26), s(118)), (s(x + 26), s(150))]
        x += 26
    d.polygon(roof, fill=col)
    # Fenster (ausgestanzt)
    for fx in (70, 104, 138, 172):
        rrect(d, (fx, 170, fx + 20, 194), 3, CLEAR)


def glyph_silo(d, col=WHITE):
    """Silo/Lager: zwei Speicher-Zylinder mit Kuppel + Baendern."""
    def cyl(cx, top, bot, w):
        rrect(d, (cx - w, top, cx + w, bot), 4, col)
        d.pieslice([s(cx - w), s(top - w), s(cx + w), s(top + w)], 180, 360, fill=col)
        for by in range(int(top + 22), int(bot - 8), 26):
            d.line([s(cx - w + 4), s(by), s(cx + w - 4), s(by)], fill=CLEAR, width=s(3))
    cyl(92, 96, 210, 34)
    cyl(168, 74, 210, 30)


def glyph_cow(d, col=WHITE):
    """Tiere: Kuhkopf frontal (Ohren, Hoerner, Nuestern ausgestanzt)."""
    # Ohren
    d.ellipse([s(40), s(96), s(96), s(140)], fill=col)
    d.ellipse([s(160), s(96), s(216), s(140)], fill=col)
    # Hoerner
    d.polygon([(s(74), s(78)), (s(96), s(94)), (s(70), s(100))], fill=col)
    d.polygon([(s(182), s(78)), (s(160), s(94)), (s(186), s(100))], fill=col)
    # Kopf
    rrect(d, (68, 84, 188, 176), 46, col)
    # Schnauze
    rrect(d, (86, 150, 170, 200), 30, col)
    # Augen + Nuestern ausgestanzt
    circle(d, 100, 118, 9, CLEAR)
    circle(d, 156, 118, 9, CLEAR)
    circle(d, 112, 178, 7, CLEAR)
    circle(d, 144, 178, 7, CLEAR)


def glyph_stats(d, col=WHITE):
    """Statistik: aufsteigendes Balkendiagramm mit Grundlinie."""
    base = 198
    bars = [(66, 150), (110, 116), (154, 82), (198, 50)]  # (mittelpunkt-x, oberkante-y)
    w = 30
    for (cx, top) in bars:
        rrect(d, (cx - w / 2, top, cx + w / 2, base), 6, col)
    rrect(d, (38, base, 218, base + 12), 4, col)  # Grundlinie


def glyph_gear(d, col=WHITE):
    """Einstellungen: Zahnrad."""
    cx, cy = 128, 132
    teeth = 8
    r_out, r_in = 84, 66
    pts = []
    steps = teeth * 2
    for i in range(steps):
        ang = (i / steps) * 2 * math.pi
        r = r_out if i % 2 == 0 else r_in
        # abgeflachte Zaehne
        pts.append((cx + r * math.cos(ang), cy + r * math.sin(ang)))
    d.polygon([(s(x), s(y)) for x, y in pts], fill=col)
    circle(d, cx, cy, 60, col)
    circle(d, cx, cy, 26, CLEAR)   # Loch


# --- Mod-Store-Icon (farbiges Badge, transparente Ecken) ------------------

def mod_icon():
    # 1) Farbverlauf gruen -> teal/blau (zeilenweise, schnell).
    grad = Image.new("RGBA", (C, C), (0, 0, 0, 255))
    gd = ImageDraw.Draw(grad)
    top, bot = (52, 200, 130), (16, 104, 142)
    for y in range(C):
        t = y / C
        gd.line([(0, y), (C, y)], fill=(lerp(top[0], bot[0], t),
                                        lerp(top[1], bot[1], t),
                                        lerp(top[2], bot[2], t), 255))

    # 2) Glanzlicht oben-links (weiches helles Oval) fuer "Gloss"-Look.
    gloss = Image.new("L", (C, C), 0)
    ImageDraw.Draw(gloss).ellipse([s(-50), s(-110), s(210), s(130)], fill=105)
    gloss = gloss.filter(ImageFilter.GaussianBlur(s(34)))
    sheen = Image.new("RGBA", (C, C), (255, 255, 255, 0))
    sheen.putalpha(gloss)
    grad = Image.alpha_composite(grad, sheen)

    # 3) Auf abgerundetes Badge zuschneiden (transparente Ecken + Rand-Padding).
    pad, rad = s(10), s(58)
    mask = Image.new("L", (C, C), 0)
    ImageDraw.Draw(mask).rounded_rectangle([pad, pad, C - 1 - pad, C - 1 - pad], radius=rad, fill=255)
    grad.putalpha(mask)

    # 4) Feiner heller Innenrand.
    ImageDraw.Draw(grad).rounded_rectangle(
        [pad + s(3), pad + s(3), C - 1 - pad - s(3), C - 1 - pad - s(3)],
        radius=rad - s(3), outline=(255, 255, 255, 60), width=s(3))

    # 5) Flow-Glyph mit weichem Schlagschatten (Glow) fuer Tiefe.
    shadow = canvas()
    glyph_flow(ImageDraw.Draw(shadow), (0, 45, 40, 170))
    shadow = shadow.filter(ImageFilter.GaussianBlur(s(7)))
    grad.alpha_composite(shadow)
    crisp = canvas()
    glyph_flow(ImageDraw.Draw(crisp), WHITE)
    grad.alpha_composite(crisp)

    save(grad, "icon_FlowLink.dds")


def tab(glyph_fn, relpath):
    img = canvas()
    glyph_fn(ImageDraw.Draw(img))
    save(img, relpath)


def bar_pixel():
    """Weisser 8x8-Balken (wird im GUI per imageColor eingefaerbt + skaliert)."""
    img = Image.new("RGBA", (8, 8), WHITE)
    path = os.path.join(ROOT, "gui/flowlink_bar.dds")
    os.makedirs(os.path.dirname(path), exist_ok=True)
    img.save(path, format="DDS", pixel_format="DXT5")
    print("wrote gui/flowlink_bar.dds")


def main():
    mod_icon()
    tab(glyph_flow, "gui/flowlink_icon.dds")
    tab(glyph_factory, "gui/flowlink_production.dds")
    tab(glyph_silo, "gui/flowlink_silo.dds")
    tab(glyph_cow, "gui/flowlink_animals.dds")
    tab(glyph_gear, "gui/flowlink_settings.dds")
    tab(glyph_stats, "gui/flowlink_stats.dds")
    bar_pixel()


if __name__ == "__main__":
    main()
