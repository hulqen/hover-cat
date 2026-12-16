# Lägger provkörningens bilder av webbvyn (genomskinliga utanför ramen) på en påhittad skrivbordsbakgrund
# med ett fönster bakom, så att det syns hur ramens egen form blir appens kontur.
# webbvyns takeSnapshot visar inte fönstrets egna hörn och skugga; med ram har fönstret ingen skugga
# och inga egna hörn, så bilden motsvarar det som syns på skärmen.
#
#   python3 verktyg/skrivbordsbild.py [/tmp/hovercat-test] [ramar-forslag/skarmbilder]
import os, sys
from PIL import Image, ImageDraw, ImageFilter

KALLA = sys.argv[1] if len(sys.argv) > 1 else "/tmp/hovercat-test"
MAL = sys.argv[2] if len(sys.argv) > 2 else "ramar-forslag/skarmbilder"
K = 2          # bildpunkter per punkt i resultatet
LUFT = 60      # punkter runt rutan


def skrivbord(b, h):
    ut = Image.new("RGBA", (b, h))
    d = ImageDraw.Draw(ut)
    for y in range(h):
        t = y / max(1, h - 1)
        d.line([(0, y), (b, y)], fill=(int(48 + 60 * t), int(84 + 40 * t), int(140 - 20 * t), 255))
    # Ett fönster bakom rutan (ljust, med namnlist), så att det syns vad som ligger under marginalen.
    fx0, fy0, fx1, fy1 = int(b * 0.04), int(h * 0.30), int(b * 0.62), int(h * 0.97)
    skugga = Image.new("RGBA", ut.size, (0, 0, 0, 0))
    ImageDraw.Draw(skugga).rounded_rectangle([fx0, fy0 + 8, fx1, fy1 + 8], radius=20, fill=(0, 0, 0, 90))
    ut.alpha_composite(skugga.filter(ImageFilter.GaussianBlur(14)))
    d.rounded_rectangle([fx0, fy0, fx1, fy1], radius=20, fill=(246, 246, 244, 255))
    d.rounded_rectangle([fx0, fy0, fx1, fy0 + 56], radius=20, fill=(228, 228, 226, 255))
    d.rectangle([fx0, fy0 + 36, fx1, fy0 + 56], fill=(228, 228, 226, 255))
    for i, c in enumerate([(255, 95, 87), (254, 188, 46), (40, 200, 64)]):
        d.ellipse([fx0 + 24 + i * 36, fy0 + 18, fx0 + 44 + i * 36, fy0 + 38], fill=c + (255,))
    for r in range(8):
        y = fy0 + 100 + r * 44
        if y + 16 < fy1:
            d.rounded_rectangle([fx0 + 40, y, fx0 + 40 + int((fx1 - fx0 - 80) * (0.9 - 0.08 * (r % 4))), y + 16],
                                radius=8, fill=(205, 208, 214, 255))
    return ut


for namn in sorted(os.listdir(KALLA)):
    if not any(namn.startswith(m + "-") for m in ("tv", "fonster", "djungel", "katter")) or not namn.endswith(".png"):
        continue
    ruta = Image.open(os.path.join(KALLA, namn)).convert("RGBA")
    # Webbvyns bild kan vara i 2× eller 4× beroende på skärmen. Skala till K bildpunkter per punkt.
    with open(os.path.join(KALLA, "provkor.log")) as f:
        rad = next((r for r in f if r.startswith(namn[:-4] + ":")), None)
    if rad and '"fonster":"' in rad:
        b_pt = int(rad.split('"fonster":"')[1].split("x")[0])
        ruta = ruta.resize((b_pt * K, round(ruta.size[1] * b_pt * K / ruta.size[0])), Image.LANCZOS)
    b, h = ruta.size[0] + 2 * LUFT * K, ruta.size[1] + 2 * LUFT * K
    ut = skrivbord(b, h)
    ut.alpha_composite(ruta, (LUFT * K, LUFT * K))
    ut.convert("RGB").save(os.path.join(MAL, namn), optimize=True)
    print(namn, ut.size)
