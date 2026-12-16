# Kör från projektmappen: python3 verktyg/platshallare.py ramar
# Skriver platshållarna i ramar/<motiv>/: ram.json, holje.svg, figur.svg, forhand.svg.
import json, os, sys
rot = sys.argv[1]
OVERLAPP = 3
HORN = "#e63946"                      # alla fyra hörnen
KANT = {"topp": "#3a86ff", "botten": "#2a9d8f", "vanster": "#ffbe0b", "hoger": "#8338ec"}

motiv = {
  "tv": dict(namn="TV", kant=dict(topp=18, vanster=18, botten=28, hoger=18), ton="#6b4226",
             figur=dict(ankare="topp-vanster", bredd=0.16, minBredd=36, maxBredd=90, x=0.04, y=0, inskjut=0.06),
             form="stjarna"),
  "fonster": dict(namn="FÖNSTER", kant=dict(topp=20, vanster=20, botten=26, hoger=20), ton="#f1faee",
             figur=dict(ankare="topp-hoger", bredd=0.22, minBredd=44, maxBredd=120, x=0.28, y=0, inskjut=0.10),
             form="vaxt"),
  "djungel": dict(namn="DJUNGEL", kant=dict(topp=24, vanster=24, botten=24, hoger=24), ton="#2d6a4f",
             figur=dict(ankare="hoger", bredd=0.3, minBredd=50, maxBredd=140, x=0, y=0, inskjut=0.08),
             form="lian"),
  "katter": dict(namn="KATTER", kant=dict(topp=28, vanster=18, botten=18, hoger=18), ton="#9c6644",
             figur=dict(ankare="topp", bredd=0.2, minBredd=44, maxBredd=110, x=-0.15, y=0, inskjut=0.10),
             form="katt"),
}

def holje(k, ton):
    # 2x upplösning: varje hörn är 2 × (kant + överlapp) bildpunkter.
    t, v, b, h = [2 * (k[s] + OVERLAPP) for s in ("topp", "vanster", "botten", "hoger")]
    W = H = 240
    o = 2 * OVERLAPP
    r = []
    r.append(f'<rect x="{v}" y="0" width="{W-v-h}" height="{t}" fill="{KANT["topp"]}"/>')
    r.append(f'<rect x="{v}" y="{H-b}" width="{W-v-h}" height="{b}" fill="{KANT["botten"]}"/>')
    r.append(f'<rect x="0" y="{t}" width="{v}" height="{H-t-b}" fill="{KANT["vanster"]}"/>')
    r.append(f'<rect x="{W-h}" y="{t}" width="{h}" height="{H-t-b}" fill="{KANT["hoger"]}"/>')
    for x, y, w, hh in [(0, 0, v, t), (W-h, 0, h, t), (0, H-b, v, b), (W-h, H-b, h, b)]:
        r.append(f'<rect x="{x}" y="{y}" width="{w}" height="{hh}" fill="{HORN}"/>')
    # Motivets ton som en list mitt i kanten, så att motiven går att skilja åt.
    r.append(f'<rect x="{v}" y="{t//2-3}" width="{W-v-h}" height="6" fill="{ton}"/>')
    r.append(f'<rect x="{v}" y="{H-b//2-3}" width="{W-v-h}" height="6" fill="{ton}"/>')
    r.append(f'<rect x="{v//2-3}" y="{t}" width="6" height="{H-t-b}" fill="{ton}"/>')
    r.append(f'<rect x="{W-h//2-3}" y="{t}" width="6" height="{H-t-b}" fill="{ton}"/>')
    # Överlappet (de innersta 3 punkterna, som ligger över videon) ritas mörkt med en ljus linje,
    # så att det syns att höljet går in över videon.
    r.append(f'<path d="M{v-o},{t-o} H{W-h+o} V{H-b+o} H{v-o} Z M{v},{t} V{H-b} H{W-h} V{t} Z" fill="#111" fill-rule="evenodd"/>')
    r.append(f'<rect x="{v-o+1}" y="{t-o+1}" width="{W-v-h+2*o-2}" height="{H-t-b+2*o-2}" fill="none" stroke="#fff" stroke-width="1"/>')
    return (f'<svg xmlns="http://www.w3.org/2000/svg" width="{W}" height="{H}" viewBox="0 0 {W} {H}">\n'
            + "\n".join(r) + "\n</svg>\n"), dict(topp=t, vanster=v, botten=b, hoger=h)

def figur(form):
    ram = '<rect x="1" y="1" width="{w}" height="{h}" fill="none" stroke="#fff" stroke-width="2" stroke-dasharray="6 4"/>'
    if form == "stjarna":
        w, h = 100, 80
        s = '<polygon points="50,6 61,34 92,34 67,52 76,78 50,62 24,78 33,52 8,34 39,34" fill="#ffd60a" stroke="#000" stroke-width="3"/>'
    elif form == "vaxt":
        w, h = 100, 90
        s = ('<path d="M20,0 C40,30 50,50 52,88" stroke="#386641" stroke-width="6" fill="none"/>'
             '<ellipse cx="38" cy="45" rx="22" ry="10" transform="rotate(30 38 45)" fill="#6a994e"/>'
             '<ellipse cx="62" cy="62" rx="24" ry="11" transform="rotate(-25 62 62)" fill="#a7c957"/>'
             '<ellipse cx="45" cy="80" rx="18" ry="8" transform="rotate(15 45 80)" fill="#6a994e"/>')
    elif form == "lian":
        w, h = 60, 100
        s = ('<path d="M58,0 C20,25 50,60 10,100" stroke="#40916c" stroke-width="6" fill="none"/>'
             '<ellipse cx="22" cy="30" rx="16" ry="8" transform="rotate(-30 22 30)" fill="#74c69d"/>'
             '<ellipse cx="30" cy="70" rx="18" ry="8" transform="rotate(25 30 70)" fill="#52b788"/>')
    else:  # katt som tittar ner från hyllan
        w, h = 100, 80
        s = ('<polygon points="18,30 30,4 42,26" fill="#f4a261" stroke="#000" stroke-width="3"/>'
             '<polygon points="58,26 70,4 82,30" fill="#f4a261" stroke="#000" stroke-width="3"/>'
             '<ellipse cx="50" cy="48" rx="36" ry="28" fill="#f4a261" stroke="#000" stroke-width="3"/>'
             '<circle cx="37" cy="46" r="5"/><circle cx="63" cy="46" r="5"/>'
             '<polygon points="46,58 54,58 50,63"/>')
    return (f'<svg xmlns="http://www.w3.org/2000/svg" width="{w}" height="{h}" viewBox="0 0 {w} {h}">\n'
            + ram.format(w=w-2, h=h-2) + "\n" + s + "\n</svg>\n")

def forhand(m):
    k = m["kant"]
    return (f'<svg xmlns="http://www.w3.org/2000/svg" width="160" height="110" viewBox="0 0 160 110">\n'
            f'<rect width="160" height="110" rx="8" fill="{HORN}"/>\n'
            f'<rect x="14" y="0" width="132" height="{k["topp"]//2+4}" fill="{KANT["topp"]}"/>\n'
            f'<rect x="14" y="{110-k["botten"]//2-4}" width="132" height="{k["botten"]//2+4}" fill="{KANT["botten"]}"/>\n'
            f'<rect x="12" y="{k["topp"]//2+4}" width="136" height="{110-k["topp"]//2-k["botten"]//2-8}" fill="#000"/>\n'
            f'<text x="80" y="62" fill="#fff" font-family="-apple-system, Helvetica" font-size="14" text-anchor="middle">{m["namn"]}</text>\n'
            f'<text x="80" y="80" fill="#aaa" font-family="-apple-system, Helvetica" font-size="9" text-anchor="middle">platshållare</text>\n'
            '</svg>\n')

for namn, m in motiv.items():
    d = os.path.join(rot, namn)
    os.makedirs(d, exist_ok=True)
    svg, slice_ = holje(m["kant"], m["ton"])
    open(os.path.join(d, "holje.svg"), "w").write(svg)
    open(os.path.join(d, "figur.svg"), "w").write(figur(m["form"]))
    open(os.path.join(d, "forhand.svg"), "w").write(forhand(m))
    paket = dict(kant=m["kant"], overlapp=OVERLAPP, holje="holje.svg", slice=slice_,
                 figurer=[dict(bild="figur.svg", **m["figur"])])
    open(os.path.join(d, "ram.json"), "w").write(json.dumps(paket, indent=2, ensure_ascii=False) + "\n")
print("klart")
