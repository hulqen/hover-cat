# Förbereder rambilderna från ramar-forslag/<motiv>/ och skriver ramar/<motiv>/:
# holje.png, figur-*.png, ram.json och forhand.png (förhandsbilden i inställningsrutan).
#
# Kör från projektmappen (PIL finns i användarens site-packages, så inte python3 -I):
#   python3 verktyg/forbered_ram.py                 alla motiv
#   python3 verktyg/forbered_ram.py tv katter       bara de motiven
#   python3 verktyg/forbered_ram.py --matt tv       bara mätningen av höljet, inga filer skrivs
#   python3 verktyg/forbered_ram.py --prov tv 640x360 ut.png
#                                                   ritar ramen som ram.js gör, runt en provyta
#                                                   (videons storlek i punkter, bilden i 2×)
#
# Vad skriptet gör med bilderna:
# - Alfa 240 eller mer blir 255 (bildmodellens "ogenomskinliga" delar slutar på 243–254, och då
#   skulle videon skymta genom träet). Alfa 8 eller mindre blir 0. Tomma kanter skärs bort.
# - Varje motiv kan bearbetas för sig (se bearbeta_* nedan): tv:ns bildhörn görs mindre runda,
#   kattens hylla flyttas upp till överkanten och den nedre plankan görs högre, och djungelns hörnblad
#   behålls där reglerna för videon tillåter det.
# - `overhang` per motiv är den osynliga marginalen runt höljet (punkter vid kortsidan 360), där figurer
#   får sticka ut. `utstick` är hur mycket av höljesbilden som ligger utanför höljets kant (djungelns blad).
# - Figurernas `proportion` (bildens höjd / bredd) skrivs i ram.json, så att appen kan pröva att hela
#   figuren ryms i fönstret. Katterna får samma skala genom KATTHUVUD.
# - Höljet mäts: `oppning` är avståndet från bildens ytterkant till öppningen för videon, längs
#   mittersta halvan av varje sida. Det är den kortaste helt ogenomskinliga sträckan, så att
#   ramens inre kant alltid täcker videons kant.
# - `slice` (var hörnen skärs) sätts per motiv nedan. Är den större än `oppning` följer hörnens
#   dekor med i hörnbitarna, och ram.json får fältet `oppning`.
# - `kant` i ram.json gäller vid videons kortsida SKALA["kortsida"] och räknas fram ur skalan
#   (punkter per bildpunkt), så att hörnen inte blir skeva: kant = oppning × skala − overlapp.
#   Appen och ram.js låter kanten växa med kortsidan (skaladKant i Ramar.swift).
# - Figurernas minBredd och maxBredd sätts så att figurerna växer i samma takt som ramen.
import json, os, sys
from PIL import Image, ImageChops, ImageDraw, ImageFilter

KALLA = "ramar-forslag"
MAL = "ramar"
OVERLAPP = 3
# Kanten i ram.json gäller vid kortsidan 360 och följer kortsidan, mellan 0,6 och 2,5 gånger.
SKALA = dict(kortsida=360, minsta=0.6, storsta=2.5)

# Per motiv: skala (punkter per bildpunkt vid kortsidan 360), slice i höljets bildpunkter
# (sidor som saknas = oppning) och figurerna. Figurernas fält är desamma som i ram.json (se Figur
# i Ramar.swift), men minBredd och maxBredd räknas fram. `utdrag` tar figuren ur höljets källbild.
# Katterna har samma skala: huvudets bredd är KATTHUVUD × kortsidan i alla tre bilderna.
# `huvud` är huvudets bredd som andel av bildens bredd (mätt i bilderna), och figurens bredd räknas fram.
KATTHUVUD = 0.13


def maska_garn(im):
    """Garnnystanet klipps ur källbilden tillsammans med en remsa av hyllans ovansida. Remsan tas bort,
    så att nystanet ligger på höljets egen hylla och inte ser nedsjunket ut (Johans önskemål 2026-11-11).
    Kvar blir nystanet (en ellips), bladen (gröna) och garnsvansen (ljus och mindre mättad än träet)."""
    import colorsys
    im = im.convert("RGBA")
    W, H = im.size
    mask = Image.new("L", im.size, 0)
    ImageDraw.Draw(mask).ellipse([113, 2, 246, 111], fill=255)
    px, m = im.load(), mask.load()
    for y in range(H):
        for x in range(W):
            r, g, b, a = px[x, y]
            h, s, v = colorsys.rgb_to_hsv(r / 255, g / 255, b / 255)
            if 35 <= h * 360 <= 150 or (s < 0.66 and v > 0.8):
                m[x, y] = 255
    mask = mask.filter(ImageFilter.MinFilter(3)).filter(ImageFilter.MaxFilter(3)).filter(ImageFilter.GaussianBlur(0.7))
    im.putalpha(ImageChops.multiply(im.getchannel("A"), mask))
    return im


def katt(huvud, **f):
    return dict(f, bredd=round(KATTHUVUD / huvud, 3))


MOTIV = {
    "tv": dict(
        skala=0.40,
        # Hörnbitarna rymmer bildhörnen, och nere till höger rattarna och gallret.
        slice=dict(topp=120, vanster=120, botten=200, hoger=400),
        figurer=[]),
    "fonster": dict(
        skala=0.30,
        # Karmens sidor är smalare än över- och understycket. Skär bort den tomma remsan på sidorna.
        skar=dict(topp=3, vanster=10, botten=2, hoger=8),
        slice=dict(hoger=270),   # högra hörnbitarna rymmer haspen
        # Hängväxten hänger ut över karmen till vänster, en bit ut i marginalen.
        overhang=dict(topp=0, vanster=38, botten=0, hoger=0),
        figurer=[
            # Snöret sitter i överstycket (y är överkantens läge, i kortsidor från videons överkant).
            dict(kalla="figur-hangvaxt.png", ankare="vanster-topp", enhet="kortsida", bredd=0.51, x=0, y=-0.04,
                 inskjut=0.09),
        ]),
    "djungel": dict(
        skala=0.50,
        # Öppningen mäts vid lianens kärna (djupet 66), där flätorna efter fyllningen täcker hela vägen.
        # Bearbetningen görs i bilden utan de yttersta 40 bildpunkterna. Sedan läggs den yttersta remsan
        # tillbaka orörd, så att bladen som sticker ut utanför lianen har sin egen form (utstick) och når
        # ut i marginalen. Höljets kant är lianen.
        skar=dict(topp=40, vanster=40, botten=40, hoger=40),
        utstick=40,
        karna=26,
        slice=dict(topp=330, vanster=340, botten=330, hoger=340),
        overhang=dict(topp=20, vanster=20, botten=20, hoger=20),
        figurer=[
            dict(kalla="figur-blad-topp.png", ankare="topp", bredd=0.42, x=-0.08, y=0, inskjut=0.11),
            dict(kalla="figur-lian-hoger.png", ankare="hoger", bredd=0.52, x=0, y=0.02, inskjut=0.06),
        ]),
    "katter": dict(
        skala=0.36,
        # Den högra konsolen hänger ner i YouTubes hörn och tas bort.
        slice=dict(topp=160, vanster=200, botten=160, hoger=200),
        # Den orange katten ligger på den nedre plankan, och svansen hänger ut under ramen.
        # Den sovande katten ligger på hyllan och når upp över den.
        overhang=dict(topp=28, vanster=0, botten=46, hoger=0),
        figurer=[
            # Kroppen ligger framför den nedre plankan. Tassen och svansen hänger ut i marginalen.
            # Överkanten ligger lite under videons kant, så att magen hamnar på plankans nedre del.
            katt(0.40, kalla="figur-katt-ligger.png", ankare="botten-vanster", enhet="kortsida", x=0.14, y=0,
                 inskjut=-0.012),
            # Tassarna håller i hyllans framkant (videons överkant), och huvudet hänger under.
            katt(0.667, kalla="figur-katt-tittar.png", ankare="topp", x=0.06, y=0, inskjut=0.085),
            # Den sovande katten och garnnystanet ligger på hyllan (inskjut 0 eller mindre).
            katt(0.60, kalla="figur-katt-sover.png", ankare="topp-hoger", x=0.17, y=0, inskjut=-0.02),
            dict(kalla="figur-garn.png", utdrag=(1180, 0, 1440, 108), maska=maska_garn, ankare="topp-hoger", bredd=0.12,
                 x=0.015, y=0, inskjut=0),
        ]),
}

SIDOR = ("topp", "vanster", "botten", "hoger")


def rensa_alfa(im, skar_tomt=True):
    """Alfa ≥ 240 blir 255, alfa ≤ 8 blir 0. Skär bort tomma kanter."""
    im = im.convert("RGBA")
    r, g, b, a = im.split()
    a = a.point(lambda v: 255 if v >= 240 else (0 if v <= 8 else v))
    im = Image.merge("RGBA", (r, g, b, a))
    return im.crop(a.getbbox()) if skar_tomt else im


def skar(im, kanter):
    W, H = im.size
    return im.crop((kanter.get("vanster", 0), kanter.get("topp", 0),
                    W - kanter.get("hoger", 0), H - kanter.get("botten", 0)))


def strack_rader(im, y0, y1, faktor):
    """Sträcker raderna y0..y1 lodrätt med `faktor` (för plana partier som en fönsterbräda)."""
    W, H = im.size
    band = im.crop((0, y0, W, y1))
    ny_h = round((y1 - y0) * faktor)
    ut = Image.new("RGBA", (W, H - (y1 - y0) + ny_h), (0, 0, 0, 0))
    ut.paste(im.crop((0, 0, W, y0)), (0, 0))
    ut.paste(band.resize((W, ny_h), Image.LANCZOS), (0, y0))
    ut.paste(im.crop((0, y1, W, H)), (0, y0 + ny_h))
    return ut


def upprepa_rader(im, y0, y1, ganger):
    """Upprepar raderna y0..y1 `ganger` gånger, varannan gång spegelvänd, så att skarvarna inte syns.
    Används i stället för att sträcka, så att mönstret (flagnad färg) inte blir utdraget."""
    W, H = im.size
    band = im.crop((0, y0, W, y1))
    bh = y1 - y0
    ut = Image.new("RGBA", (W, H + bh * (ganger - 1)), (0, 0, 0, 0))
    ut.paste(im.crop((0, 0, W, y0)), (0, 0))
    for i in range(ganger):
        ut.paste(band if i % 2 == 0 else band.transpose(Image.FLIP_TOP_BOTTOM), (0, y0 + i * bh))
    ut.paste(im.crop((0, y1, W, H)), (0, y0 + ganger * bh))
    return ut


def linje(a, W, H, sida, k):
    """Alfavärdena längs en linje från ytterkanten inåt, vid läget k längs sidan."""
    if sida == "topp":
        return [a[k, y] for y in range(H)]
    if sida == "botten":
        return [a[k, H - 1 - y] for y in range(H)]
    if sida == "vanster":
        return [a[x, k] for x in range(W)]
    return [a[W - 1 - x, k] for x in range(W)]


def mat_oppning(im):
    """Per sida: slutet på den första helt ogenomskinliga sträckan, kortast längs mittersta halvan."""
    a = im.getchannel("A").load()
    W, H = im.size
    ut, start = {}, {}
    for sida in SIDOR:
        n = W if sida in ("topp", "botten") else H
        slut, borjan = [], []
        for k in range(n // 4, 3 * n // 4):
            l = linje(a, W, H, sida, k)
            i = next((j for j, v in enumerate(l) if v == 255), None)
            if i is None:
                continue
            j = next((j for j in range(i, len(l)) if l[j] < 255), len(l))
            slut.append(j)
            borjan.append(i)
        ut[sida] = min(slut)
        start[sida] = max(borjan)
    return ut, start


def mat_karna(im, karna, marginal=10):
    """Som mat_oppning, men för en ram vars ytterkant är ojämn (lianens blad): per sida slutet på
    den ogenomskinliga sträcka som täcker djupet `karna`, kortast längs sidan utom hörnen. Kontrollerar
    att sträckan börjar minst `marginal` bildpunkter före slutet på varje linje, så att videons kant
    (som ligger överlappet innanför öppningen) alltid är täckt."""
    a = im.getchannel("A").load()
    W, H = im.size
    ut = {}
    for sida in SIDOR:
        n = W if sida in ("topp", "botten") else H
        slut, borjan = [], []
        for k in range(int(n * 0.22), int(n * 0.78)):
            l = linje(a, W, H, sida, k)
            assert l[karna] == 255, f"{sida}: linjen {k} är inte täckt vid djupet {karna}"
            i = karna
            while i > 0 and l[i - 1] == 255:
                i -= 1
            j = karna
            while j < len(l) and l[j] == 255:
                j += 1
            slut.append(j)
            borjan.append(i)
        ut[sida] = min(slut)
        assert max(borjan) <= ut[sida] - marginal, f"{sida}: sträckan är för kort ({max(borjan)}–{ut[sida]})"
    return ut


# --- Bearbetning per motiv --------------------------------------------------------------------

def bearbeta_tv(im):
    """Tv:ns bildhörn har en radie på cirka 190 bildpunkter. När ramen växer med rutan skulle hörnen
    täcka YouTubes kontroller nere i hörnen och kugghjulsytan uppe till höger. Öppningen görs därför
    om till en rektangel med radien 28 bildpunkter, och bildramens mörka list ritas om i hörnen."""
    opp, _ = mat_oppning(im)
    W, H = im.size
    x0, y0, x1, y1 = opp["vanster"], opp["topp"], W - opp["hoger"], H - opp["botten"]
    radie, list_b = 28, 13
    # Listens färg: medianen av listen mitt på överkanten.
    px = im.load()
    prov = sorted((px[x, y][:3] for x in range(W // 3, 2 * W // 3, 7) for y in range(y0 - 10, y0 - 3)),
                  key=lambda c: sum(c))
    farg = prov[len(prov) // 2] + (255,)
    # Listen i hörnen (bara där trä låg innanför den gamla, stora rundningen).
    # Listen ritas runt hela öppningen, men bara där bilden är ljusare än listen (ImageChops.darker),
    # så att den befintliga listen med sin skuggning står kvar och luckorna i hörnen fylls.
    lst = Image.new("L", im.size, 0)
    d = ImageDraw.Draw(lst)
    d.rounded_rectangle([x0 - list_b, y0 - list_b, x1 + list_b - 1, y1 + list_b - 1], radius=radie + list_b, fill=255)
    d.rounded_rectangle([x0, y0, x1 - 1, y1 - 1], radius=radie, fill=0)
    lst = lst.filter(ImageFilter.GaussianBlur(0.8))
    morkare = ImageChops.darker(im, Image.new("RGBA", im.size, farg))
    im = Image.composite(morkare, im, lst)
    # Öppningen: allt innanför den nya rektangeln tas bort (även den gamla rundningen och utbuktningen).
    hal = Image.new("L", im.size, 255)
    ImageDraw.Draw(hal).rounded_rectangle([x0, y0, x1 - 1, y1 - 1], radius=radie, fill=0)
    a = Image.composite(im.getchannel("A"), Image.new("L", im.size, 0), hal)
    im.putalpha(a)
    return im


def bearbeta_fonster(im):
    """Fönstret används som det är (Johans beslut 2026-11-04: ingen extra planka nederst)."""
    return im


def bearbeta_djungel(im):
    """Lianen har hål mellan flätorna. Hålen fylls med lianens mörka skuggfärg (bara mellan flätorna,
    inte utanför lianen), så att videons kant inte syns genom dem. Hörnens blad får sticka in över
    videon i alla hörn, även över YouTubes kontroller och kugghjul (Johans beslut 2026-11-06)."""
    W, H = im.size
    px = im.load()
    a = im.getchannel("A").load()
    skugga = (74, 52, 30, 255)
    # Fyllningen når till djupet 42, strax förbi öppningen (cirka 40), så att videons kant är täckt
    # men inga mörka rutor hamnar inne i öppningen.
    lo, hi, inre = 0, 55, 42
    for sida in SIDOR:
        n = W if sida in ("topp", "botten") else H
        for k in range(n):
            def xy(d):
                if sida == "topp": return (k, d)
                if sida == "botten": return (k, H - 1 - d)
                if sida == "vanster": return (d, k)
                return (W - 1 - d, k)
            tackt = [a[xy(d)] >= 128 for d in range(hi + 30)]
            if not any(tackt[lo:hi]):
                continue
            forsta = next(d for d in range(hi + 30) if tackt[d])
            sista = max(d for d in range(hi + 30) if tackt[d])
            for d in range(max(forsta, lo - 10), min(sista, inre)):
                if a[xy(d)] < 255:
                    p = xy(d)
                    f = px[p]
                    t = f[3] / 255
                    px[p] = tuple(round(f[i] * t + skugga[i] * (1 - t)) for i in range(3)) + (255,)
    return im


def bearbeta_katter(im):
    """Hyllan flyttas upp till överkanten: garnnystanet (som blir en egen figur) tas bort, och
    hyllplanet lagas med en bit plan hylla från vänster. Det tomma ovanför hyllan och remsorna
    utanför stolpen och listen skärs bort. Musen nere till vänster tas bort. Hyllplanets framkant sträcks 1,4 gånger, så att katterna
    får plats att ligga på det. Den högra konsolen och garnsvansen under hyllan tas bort."""
    W, H = im.size
    x0, x1 = 1180, 1440
    lag = im.crop((x0 - 300, 60, x1 - 300, 152))
    # Ta bort garnet (ovanför och på hyllan) och svansen under hyllan.
    tomt = lambda w, h: Image.new("RGBA", (w, h), (0, 0, 0, 0))
    im.paste(tomt(x1 - x0, 152), (x0, 0))
    im.paste(lag, (x0, 60))
    # Garnsvansen och den högra konsolen under hyllan, fram till listen (x = W - 98).
    im.paste(tomt(W - 98 - 1100, 100), (1100, 150))
    # Musen nere till vänster sitter på listen och når upp i YouTubes kontroller. Den tas bort och
    # listen lagas med en plan bit längre åt höger.
    im.paste(im.crop((330, H - 70, 490, H)), (70, H - 70))
    # Från x = 112, strax till höger om klösstolpen (kanten ligger vid 111), så att stolpens fot står kvar hel.
    im.paste(tomt(121, 47), (112, H - 117))
    # Sidorna skärs inte: hyllan sticker ut en bit utanför klösstolpen och den högra stolpen, som i
    # källbilden, och klösstolpen syns i hela sin bredd (Johans önskemål 2026-11-11). Tidigare skars
    # 22 bildpunkter till vänster och 19 till höger, och då såg stolpen avklippt ut.
    im = im.crop((0, 68, W, H - 8))
    im = strack_rader(im, 24, 78, 1.4)
    # Den nedre plankan görs tre gånger så hög, så att den orange katten kan ligga med magen på den
    # (hela kroppen framför plankan, utan att nå in i videon).
    H2 = im.size[1]
    im = spegla_hyllanden(laga_katthornet(strack_rader(im, H2 - 48, H2 - 6, 3.0)))
    # En lös prick från musen ligger kvar inne i öppningen. Allt mellan konsolerna och plankan tas bort.
    W2, H2 = im.size
    im.paste(Image.new("RGBA", (W2 - 220, H2 - 370), (0, 0, 0, 0)), (115, 220))
    return putsa_stolparna(im)


def putsa_stolparna(im):
    """Stolparna möter hyllan och plankan utan springor (Johans genomgång 2026-11-11).
    - Den högra stolpen: mellan hyllan och stolpen fanns en genomskinlig springa, och på stolpens insida
      låg en mörk rest av konsolen som togs bort. Stolpens översta del ersätts med en bit av stolpen längre ned.
    - Klösstolpen: springan mellan stolpens fot och plankan fylls med stolpens nedersta rad.
    - Plankans vänstra ände slutar jäms med klösstolpen i stället för att sticka ut en bit,
      med ett rundat nedre hörn och en svagt mörkare ände."""
    W, H = im.size
    # Den högra stolpen, från hyllans underkant (y = 103) och 128 rader nedåt.
    bit = im.crop((W - 114, 260, W, 388))
    hoger = im.crop((W - 114, 103, W, 231))
    hoger.alpha_composite(bit)
    im.paste(hoger, (W - 114, 103))
    # Springan under klösstolpen: raderna H-146 och H-145 får stolpens rad H-147 under sig.
    for y in (H - 146, H - 145):
        rad = im.crop((0, H - 147, 140, H - 146))
        rad.alpha_composite(im.crop((0, y, 140, y + 1)))
        im.paste(rad, (0, y))
    # Plankans vänstra ände: jäms med stolpen (x = 20), rundat nedre hörn, mörkare ände.
    x0, topp = 20, H - 146
    a = im.getchannel("A")
    ImageDraw.Draw(a).rectangle([0, topp, x0 - 1, H], fill=0)
    horn = Image.new("L", (24, 24), 0)
    ImageDraw.Draw(horn).pieslice([0, -24, 48, 24], 90, 180, fill=255)
    a.paste(ImageChops.multiply(a.crop((x0, H - 24, x0 + 24, H)), horn), (x0, H - 24))
    im.putalpha(a)
    px = im.load()
    for x in range(x0, x0 + 6):
        f = 0.78 + 0.22 * (x - x0) / 6
        for y in range(topp, H):
            r, g, b, al = px[x, y]
            px[x, y] = (round(r * f), round(g * f), round(b * f), al)
    return im


def spegla_hyllanden(im, bredd=300):
    """Hyllans högra ände i källbilden är ritad snett uppifrån och möter den lagade biten med en skarv.
    Den byts mot hyllans vänstra ände, spegelvänd, så att hyllan sticker ut likadant på båda sidor
    (Johans önskemål 2026-11-11). Biten är så bred att den täcker hela lagningen efter garnet."""
    W = im.size[0]
    a = im.getchannel("A").load()
    # Hyllans underkant: första genomskinliga raden mitt på hyllan.
    botten = next(y for y in range(im.size[1]) if a[W // 2, y] < 255 and y > 10)
    bit = im.crop((0, 0, bredd, botten)).transpose(Image.FLIP_LEFT_RIGHT)
    gammal = im.crop((W - bredd, 0, W, botten))
    # De första 60 bildpunkterna tonas över från den gamla hyllan, så att skarven inte syns.
    # Där den gamla hyllan är genomskinlig (garnets plats) tar den speglade biten över helt.
    over = 60
    maske = Image.new("L", (bredd, botten), 255)
    ImageDraw.Draw(maske).rectangle([0, 0, over, botten], fill=0)
    for x in range(over):
        ImageDraw.Draw(maske).line([(x, 0), (x, botten)], fill=round(255 * x / over))
    maske = ImageChops.lighter(maske, ImageChops.invert(gammal.getchannel("A")))
    im.paste(Image.composite(bit, gammal, maske), (W - bredd, 0))
    return im


def laga_katthornet(im, dx=22):
    """Den nedre plankan går ut under klösstolpen, och klösstolpen står på plankan.
    Annars möter den höga plankan en gammal hörnbit, och stolpens fot sticker ner över plankan.
    Plankans vänstra ände får den gamla hörnbitens form. `dx` är var bilden tidigare skars."""
    H = im.size[1]
    topp, sprang = H - 146, 48 + dx                  # plankans överkant och var den gamla hörnbiten slutar
    alfa = im.getchannel("A").crop((0, topp, sprang, H))
    bit = im.crop((sprang, topp, sprang * 2, H)).transpose(Image.FLIP_LEFT_RIGHT)
    bit.putalpha(alfa.point(lambda v: 255 if v > 0 else 0))
    im.paste(bit, (0, topp))
    return im


BEARBETA = {"tv": bearbeta_tv, "fonster": bearbeta_fonster, "djungel": bearbeta_djungel, "katter": bearbeta_katter}


def gransbredd(bredd):
    return round(bredd * SKALA["kortsida"] * SKALA["minsta"]), round(bredd * SKALA["kortsida"] * SKALA["storsta"])


def paket_for(m, opp, proportioner):
    """`opp` är öppningen i den bearbetade bilden utan utsticket. Med utstick läggs det till i oppning och
    slice, eftersom bilden som sparas har kvar den yttersta remsan."""
    c = MOTIV[m]
    u = c.get("utstick", 0)
    kant = {s: round(opp[s] * c["skala"]) - OVERLAPP for s in SIDOR}
    sl = {s: (c.get("slice") or {}).get(s) or opp[s] for s in SIDOR}
    for s in SIDOR:
        assert sl[s] >= opp[s], f"{m}: slice {s} {sl[s]} är mindre än oppning {opp[s]}"
    p = dict(kant=kant, overlapp=OVERLAPP, holje="holje.png", slice={s: sl[s] + u for s in SIDOR}, figurer=[],
             skala=dict(SKALA))
    if sl != opp or u:
        p["oppning"] = {s: opp[s] + u for s in SIDOR}
    if u:
        p["utstick"] = {s: round(u * c["skala"]) for s in SIDOR}
    if c.get("overhang"):
        p["overhang"] = dict(c["overhang"])
    for f in c["figurer"]:
        lo, hi = gransbredd(f["bredd"])
        d = dict(bild=f["kalla"], ankare=f["ankare"], bredd=f["bredd"], minBredd=lo, maxBredd=hi,
                 x=f["x"], y=f["y"], inskjut=f["inskjut"], proportion=proportioner[f["kalla"]])
        if f.get("enhet"):
            d["enhet"] = f["enhet"]
        p["figurer"].append(d)
    return p


# --- Ritning som i web/ram.js -------------------------------------------------------------

def skalad(k, p, vb, vh):
    s = p.get("skala")
    if not s:
        return dict(k)
    faktor = min(max(min(vb, vh) / s["kortsida"], s["minsta"]), s["storsta"])
    return {n: round(k[n] * faktor) for n in SIDOR}


def skalad_kant(p, vb, vh):
    return skalad(p["kant"], p, vb, vh)


INGEN = dict(topp=0, vanster=0, botten=0, hoger=0)


def bildkant(p, kant, utstick=None):
    o = round(p["overlapp"])
    u = utstick if utstick is not None else (p.get("utstick") or INGEN)
    ut = {}
    for s in SIDOR:
        b = round(kant[s]) + o + round(u[s])
        opp = (p.get("oppning") or {}).get(s)
        ut[s] = round(b * round(p["slice"][s]) / opp) if opp else b
    return ut


def figur_yta(f, vb, vh):
    kortsida = min(vb, vh)
    langd = round(min(max(f["bredd"] * kortsida, f["minBredd"]), f["maxBredd"]))
    enhet = langd / f["bredd"] if f["bredd"] > 0 else kortsida
    djup = round(f["inskjut"] * enhet)
    ks = f.get("enhet") == "kortsida"
    ex, ey = (enhet, enhet) if ks else (vb, vh)
    a = f["ankare"]
    if a.startswith("topp") or a.startswith("botten"):
        if a.endswith("-vanster"):
            x = round(f["x"] * ex)
        elif a.endswith("-hoger"):
            x = vb - round(f["x"] * ex) - langd
        else:
            x = round(vb / 2 + f["x"] * ex - langd / 2)
        return dict(x=x, y=0 if a.startswith("topp") else vh - djup, langd=langd, djup=djup, led="vagrat")
    y = round(f["y"] * ey) if a.endswith("-topp") else round(vh / 2 + f["y"] * ey - langd / 2)
    return dict(x=0 if a.startswith("vanster") else vb - djup, y=y, langd=langd, djup=djup, led="lodratt")


def rita(p, mapp, vb, vh, k=2, video=None, markera=True, alltid_figurer=False, bakgrund=(0, 0, 0, 0)):
    """Ritar fönstret runt en video på vb×vh punkter, i k bildpunkter per punkt. Som ram.js.
    Fönstret har den osynliga marginalen runt höljet. Utanför höljet är bilden genomskinlig."""
    kant = skalad_kant(p, vb, vh)
    mg = skalad(p.get("overhang") or INGEN, p, vb, vh)
    us = skalad(p.get("utstick") or INGEN, p, vb, vh)
    kt, kv, kb, kh = (kant[s] for s in ("topp", "vanster", "botten", "hoger"))
    mt, mv, mb, mh = (mg[s] for s in ("topp", "vanster", "botten", "hoger"))
    ox, oy = mv + kv, mt + kt
    B, H = vb + kv + kh + mv + mh, vh + kt + kb + mt + mb
    ut = Image.new("RGBA", (B * k, H * k), bakgrund)
    if video is None:
        v = Image.new("RGBA", (vb * k, vh * k))
        d = ImageDraw.Draw(v)
        for y in range(vh * k):
            t = y / max(1, vh * k - 1)
            d.line([(0, y), (vb * k, y)], fill=(int(70 + 60 * t), int(110 + 40 * t), int(150 - 30 * t), 255))
        if markera:
            # YouTubes zoner: nedersta 60 punkterna och 60×60 uppe till höger.
            d.rectangle([0, (vh - 60) * k, vb * k, vh * k], outline=(255, 255, 255, 255), width=k)
            d.rectangle([(vb - 60) * k, 0, vb * k - 1, 60 * k], outline=(255, 255, 255, 255), width=k)
            d.rectangle([12 * k, (vh - 40) * k, 36 * k, (vh - 16) * k], fill=(255, 255, 255, 200))   # spela
            d.rectangle([(vb - 36) * k, (vh - 40) * k, (vb - 12) * k, (vh - 16) * k], fill=(255, 255, 255, 200))
            d.ellipse([(vb - 44) * k, 12 * k, (vb - 16) * k, 40 * k], fill=(255, 255, 255, 200))   # kugghjul
    else:
        v = video.resize((vb * k, vh * k), Image.LANCZOS)
    ut.alpha_composite(v, (ox * k, oy * k))
    hol = Image.open(os.path.join(mapp, p["holje"])).convert("RGBA")
    W, Hh = hol.size
    s = {n: round(p["slice"][n]) for n in SIDOR}
    w = bildkant(p, kant, us)
    # Höljesbilden börjar utsticket utanför höljets kant.
    x0, y0 = (mv - us["vanster"]) * k, (mt - us["topp"]) * k
    x3, y3 = (B - mh + us["hoger"]) * k, (H - mb + us["botten"]) * k
    xs = [0, s["vanster"], W - s["hoger"], W]
    ys = [0, s["topp"], Hh - s["botten"], Hh]
    X = [x0, x0 + w["vanster"] * k, x3 - w["hoger"] * k, x3]
    Y = [y0, y0 + w["topp"] * k, y3 - w["botten"] * k, y3]
    for i in range(3):
        for j in range(3):
            if i == 1 and j == 1:
                continue
            bit = hol.crop((xs[i], ys[j], xs[i + 1], ys[j + 1]))
            dw, dh = X[i + 1] - X[i], Y[j + 1] - Y[j]
            if dw > 0 and dh > 0 and bit.size[0] > 0 and bit.size[1] > 0:
                ut.alpha_composite(bit.resize((dw, dh), Image.LANCZOS), (X[i], Y[j]))
    if alltid_figurer or min(vb, vh) >= 240:
        for f in p["figurer"]:
            fig = Image.open(os.path.join(mapp, f["bild"])).convert("RGBA")
            y = figur_yta(f, vb, vh)
            if y["led"] == "vagrat":
                fw = y["langd"]
                fh = fw * fig.size[1] / fig.size[0]
                left = ox + y["x"]
                top = oy + y["djup"] - fh if f["ankare"].startswith("topp") else oy + vh - y["djup"]
            else:
                fh = y["langd"]
                fw = fh * fig.size[0] / fig.size[1]
                top = oy + y["y"]
                left = ox + y["djup"] - fw if f["ankare"].startswith("vanster") else ox + vb - y["djup"]
            bild = fig.resize((max(1, round(fw * k)), max(1, round(fh * k))), Image.LANCZOS)
            lager = Image.new("RGBA", ut.size, (0, 0, 0, 0))
            lager.paste(bild, (round(left * k), round(top * k)))
            ut.alpha_composite(lager)
    return ut


def forhand(p, mapp):
    """Förhandsbild 320×180 (16:9, som rutan i inställningarna): ramen runt en mörk neutral yta,
    med figurerna, ritad runt en video på 640×360 och förminskad."""
    stor = rita(p, mapp, 640, 360, k=1, video=Image.new("RGBA", (8, 8), (46, 46, 50, 255)), markera=False,
                alltid_figurer=True)
    return stor.resize((320, round(320 * stor.size[1] / stor.size[0])), Image.LANCZOS)


def forbered(m, bara_mat=False):
    c = MOTIV[m]
    kalla = os.path.join(KALLA, m)
    mal = os.path.join(MAL, m)
    kallbild = rensa_alfa(Image.open(os.path.join(kalla, "holje.png")))
    hol = kallbild.copy()
    if c.get("skar"):
        hol = skar(hol, c["skar"])
    hol = BEARBETA[m](hol)
    opp, start = mat_oppning(hol)
    if c.get("karna"):
        opp = mat_karna(hol, c["karna"])
    # Djungelns blad får sticka in över videon även nere och i hörnen (Johans beslut 2026-11-06).
    # maska_djungel används därför inte längre.
    if c.get("utstick"):
        # Den yttersta remsan läggs tillbaka orörd runt den bearbetade bilden.
        u = c["utstick"]
        assert all(c["skar"][s] == u for s in SIDOR), f"{m}: utstick måste vara lika med skar"
        hel = kallbild.copy()
        hel.paste(hol, (u, u))
        hol = hel
    print(f"{m}: höljet {hol.size[0]}×{hol.size[1]}, oppning {opp}, ogenomskinligt från {start}")
    if bara_mat:
        return
    os.makedirs(mal, exist_ok=True)
    for gammal in os.listdir(mal):
        if gammal.startswith("figur") or gammal in ("holje.svg", "holje.png"):
            os.remove(os.path.join(mal, gammal))
    hol.save(os.path.join(mal, "holje.png"), optimize=True)
    proportioner = {}
    for f in c["figurer"]:
        if "utdrag" in f:
            fig = kallbild.crop(f["utdrag"])
            if f.get("maska"):
                fig = f["maska"](fig)
            fig = rensa_alfa(fig)
        else:
            fig = rensa_alfa(Image.open(os.path.join(kalla, f["kalla"])))
        # Figuren visas högst maxBredd punkter lång. Spara den i 2,5 × det (Retina med marginal),
        # men aldrig större än källbilden.
        mal_px = round(gransbredd(f["bredd"])[1] * 2.5)
        sida = fig.size[1] if f["ankare"] in ("vanster", "hoger") else fig.size[0]
        if sida > mal_px:
            fig = fig.resize((round(fig.size[0] * mal_px / sida), round(fig.size[1] * mal_px / sida)), Image.LANCZOS)
        fig.save(os.path.join(mal, f["kalla"]), optimize=True)
        proportioner[f["kalla"]] = round(fig.size[1] / fig.size[0], 4)
        print(f"{m}: {f['kalla']} {fig.size[0]}×{fig.size[1]}")
    p = paket_for(m, opp, proportioner)
    with open(os.path.join(mal, "ram.json"), "w") as fil:
        json.dump(p, fil, indent=2, ensure_ascii=False)
        fil.write("\n")
    forhand(p, mal).save(os.path.join(mal, "forhand.png"), optimize=True)
    print(f"{m}: kant vid 360 {p['kant']}, marginal {p.get('overhang')}, slice {p['slice']}, "
          f"bildkant {bildkant(p, p['kant'])}")


if __name__ == "__main__":
    arg = sys.argv[1:]
    if arg[:1] == ["--prov"]:
        m, storlek, ut = arg[1], arg[2], arg[3]
        vb, vh = (int(v) for v in storlek.split("x"))
        with open(os.path.join(MAL, m, "ram.json")) as fil:
            p = json.load(fil)
        rita(p, os.path.join(MAL, m), vb, vh).save(ut)
    elif arg[:1] == ["--matt"]:
        for m in arg[1:] or MOTIV:
            forbered(m, bara_mat=True)
    else:
        for m in arg or MOTIV:
            forbered(m)
