#!/usr/bin/env python3
"""Ramverkstaden: en liten lokal server där Johan placerar ramarnas figurer i webbläsaren.

Starta från projektmappen:  python3 verktyg/ramverkstad/server.py   (öppna sedan http://127.0.0.1:8777/)

Servern lyssnar bara på 127.0.0.1. Den visar verkstadens sida, läser web/ram.js, web/ram.css och filerna i
ramar/<motiv>/, och har två skrivvägar:

- POST /api/ram/<motiv>: sparar ram.json. Filen prövas först mot samma regler som Swift-testerna
  (kontrolleraFigurer och testOverhangIAllaPaket i tester/RamTester.swift). Den gamla filen kopieras till
  ramar-forslag/backup/, som inte följer med in i appen (bygg.sh kopierar bara web/ och ramar/).
- POST /api/markering: sparar en PNG med röda markeringar och en anteckning i ramar-forslag/markeringar/.

Bara standardbiblioteket. Reglerna finns också i Ramar.swift och verkstad.js. Ändras de där måste de ändras här.
"""
import argparse
import base64
import json
import math
import os
import re
import sys
import tempfile
import urllib.parse
from datetime import datetime
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path

HAR = Path(__file__).resolve().parent
PROJEKT = HAR.parents[1]
MOTIV = ("tv", "fonster", "djungel", "katter")
STANDARDPORT = 8777

# Verkstadens egna filer, som serveras från den här mappen.
SIDFILER = {"index.html", "verkstad.js", "verkstad.css", "scen.html"}
WEBBFILER = {"ram.js", "ram.css"}
TILLATNA_TILLAGG = {".png", ".json", ".svg"}
FILNAMN = re.compile(r"^[A-Za-z0-9_-]+(?:\.[A-Za-z0-9_-]+)*\.[A-Za-z0-9]+$")
TYPER = {".html": "text/html; charset=utf-8", ".js": "text/javascript; charset=utf-8",
         ".css": "text/css; charset=utf-8", ".json": "application/json; charset=utf-8",
         ".png": "image/png", ".svg": "image/svg+xml"}
MAX_KROPP = 30 * 1024 * 1024

# ---------------------------------------------------------------------------------------------------------
# Reglerna, samma tal och formler som i Ramar.swift och Geometri.swift.

MAX_INSKJUT_UPPIFRAN = 0.12
MAX_INSKJUT_FRAN_SIDAN = 0.10
FRI_YTA_NEDERST = 60
FRI_YTA_HORNET = 60
MIN_KORTSIDA_FOR_FIGURER = 240
ANKARE = {"topp-vanster", "topp", "topp-hoger", "botten-vanster", "botten", "botten-hoger",
          "vanster", "hoger", "vanster-topp", "hoger-topp"}
SIDOR = ("topp", "vanster", "botten", "hoger")
# Storlekarna som Swift-testerna prövar: reglerna (testFigurerOKIAllaPaket) och att figurerna ryms i
# fönstret (testOverhangIAllaPaket). Verkstadens förinställning Stående (300×533) prövas med båda.
REGELSTORLEKAR = [(480, 270), (1280, 720), (270, 480), (300, 533)]
FONSTERSTORLEKAR = [(480, 270), (1280, 720), (300, 533)]


def rund(x):
    """Avrundning som Swifts .rounded(): x.5 bort från noll."""
    return math.floor(x + 0.5) if x >= 0 else -math.floor(-x + 0.5)


def skalad(kant, p, vb, vh):
    if not kant:
        return {s: 0 for s in SIDOR}
    s = p.get("skala")
    if not s:
        return dict(kant)
    faktor = min(max(min(vb, vh) / s["kortsida"], s["minsta"]), s["storsta"])
    return {sida: rund(kant[sida] * faktor) for sida in SIDOR}


def figur_yta(f, vb, vh):
    """Delen av figuren som ligger över videon: (x, y, bredd, höjd) med origo uppe till vänster."""
    kortsida = min(vb, vh)
    langd = rund(min(max(f["bredd"] * kortsida, f["minBredd"]), f["maxBredd"]))
    enhet = langd / f["bredd"] if f["bredd"] > 0 else kortsida
    djup = rund(f["inskjut"] * enhet)
    ks = f.get("enhet") == "kortsida"
    ex, ey = (enhet, enhet) if ks else (vb, vh)
    a = f["ankare"]
    if a in ("topp-vanster", "topp", "topp-hoger", "botten-vanster", "botten", "botten-hoger"):
        if a.endswith("-vanster"):
            x = rund(f["x"] * ex)
        elif a.endswith("-hoger"):
            x = vb - rund(f["x"] * ex) - langd
        else:
            x = rund(vb / 2 + f["x"] * ex - langd / 2)
        y = 0 if a.startswith("topp") else vh - djup
        return (x, y, langd, djup)
    if a in ("vanster", "hoger", "vanster-topp", "hoger-topp"):
        y = rund(f["y"] * ey) if a.endswith("-topp") else rund(vh / 2 + f["y"] * ey - langd / 2)
        x = 0 if a.startswith("vanster") else vb - djup
        return (x, y, djup, langd)
    return None


def figur_ram(f, vb, vh):
    """Hela figurens yta, även delarna i ramen och marginalen (som figurRam i Ramar.swift)."""
    y = figur_yta(f, vb, vh)
    if y is None:
        return None
    p = f.get("proportion")
    if not p or p <= 0:
        return y
    x0, y0, w, h = y
    if f["ankare"].startswith("topp") or f["ankare"].startswith("botten"):
        hh = rund(w * p)
        top = h - hh if f["ankare"].startswith("topp") else y0
        return (x0, top, w, hh)
    b = rund(h / p)
    left = w - b if f["ankare"].startswith("vanster") else x0
    return (left, y0, b, h)


def _skar(a, b):
    """Snittet av två rektanglar (x, y, b, h), eller None."""
    x1, y1 = max(a[0], b[0]), max(a[1], b[1])
    x2, y2 = min(a[0] + a[2], b[0] + b[2]), min(a[1] + a[3], b[1] + b[3])
    if x2 <= x1 or y2 <= y1:
        return None
    return (x1, y1, x2 - x1, y2 - y1)


def kontrollera_figurer(p, vb, vh):
    """Samma prövning som kontrolleraFigurer i Ramar.swift. Tom lista: allt är tillåtet."""
    if min(vb, vh) < MIN_KORTSIDA_FOR_FIGURER:
        return []
    nederst = (0, vh - FRI_YTA_NEDERST, vb, FRI_YTA_NEDERST)
    hornet = (vb - FRI_YTA_HORNET, 0, FRI_YTA_HORNET, FRI_YTA_HORNET)
    fel = []
    for f in p["figurer"]:
        yta = figur_yta(f, vb, vh)
        if yta is None:
            fel.append(f"{f['bild']}: okänt ankare {f['ankare']}")
            continue
        a = f["ankare"]
        fran_sidan = a.startswith("vanster") or a.startswith("hoger")
        if a.startswith("topp") and f["inskjut"] > MAX_INSKJUT_UPPIFRAN:
            fel.append(f"{f['bild']}: sticker in {f['inskjut']} uppifrån, högst {MAX_INSKJUT_UPPIFRAN} är tillåtet")
        if fran_sidan and f["inskjut"] > MAX_INSKJUT_FRAN_SIDAN:
            fel.append(f"{f['bild']}: sticker in {f['inskjut']} från sidan, högst {MAX_INSKJUT_FRAN_SIDAN} är tillåtet")
        if a.startswith("topp") and yta[3] > rund(MAX_INSKJUT_UPPIFRAN * vh):
            fel.append(f"{f['bild']}: når {yta[3]} punkter in uppifrån, mer än 12 % av höjden")
        if fran_sidan and yta[2] > rund(MAX_INSKJUT_FRAN_SIDAN * vb):
            fel.append(f"{f['bild']}: når {yta[2]} punkter in från sidan, mer än 10 % av bredden")
        # Rektangeln normaliseras som NSRect.standardized (negativ bredd eller höjd vänds).
        x0, y0, w, h = yta
        if w < 0:
            x0, w = x0 + w, -w
        if h < 0:
            y0, h = y0 + h, -h
        del_ = _skar((x0, y0, w, h), (0, 0, vb, vh))
        if del_ and _skar(del_, nederst):
            fel.append(f"{f['bild']}: täcker de nedersta {FRI_YTA_NEDERST} punkterna")
        if del_ and _skar(del_, hornet):
            fel.append(f"{f['bild']}: täcker ytan {FRI_YTA_HORNET}×{FRI_YTA_HORNET} i övre högra hörnet")
    return fel


def ryms_i_fonstret(p, vb, vh):
    """Samma prövning som testOverhangIAllaPaket: varje figur ryms i fönstret (video + kant + marginal)."""
    if min(vb, vh) < MIN_KORTSIDA_FOR_FIGURER:
        return []
    k = skalad(p["kant"], p, vb, vh)
    m = skalad(p.get("overhang"), p, vb, vh)
    fx, fy = -(k["vanster"] + m["vanster"]) - 1, -(k["topp"] + m["topp"]) - 1
    fb = vb + k["vanster"] + k["hoger"] + m["vanster"] + m["hoger"] + 2
    fh = vh + k["topp"] + k["botten"] + m["topp"] + m["botten"] + 2
    fel = []
    for f in p["figurer"]:
        r = figur_ram(f, vb, vh)
        if r is None:
            continue
        if not (r[0] >= fx and r[1] >= fy and r[0] + r[2] <= fx + fb and r[1] + r[3] <= fy + fh):
            fel.append(f"{f['bild']}: klipps av vid fönstrets kant")
    return fel


def vaxer_ihop(p):
    """Samma prövning som testRamOchFigurerVaxerIHop: från 640×360 till 1280×720 dubbleras varje figur."""
    fel = []
    for f in p["figurer"]:
        a, b = figur_yta(f, 640, 360), figur_yta(f, 1280, 720)
        if a is None or b is None:
            continue
        i = 3 if f["ankare"] in ("vanster", "hoger") else 2
        if abs(b[i] - 2 * a[i]) > 1:
            fel.append(f"{f['bild']}: växer inte i takt med ramen (minBredd eller maxBredd stoppar den)")
    return fel


# ---------------------------------------------------------------------------------------------------------
# Kontrollen av hela filen.

def _ar_tal(v):
    return isinstance(v, (int, float)) and not isinstance(v, bool) and math.isfinite(v)


def _kontrollera_kant(namn, v, fel):
    if not isinstance(v, dict) or set(v) != set(SIDOR) or not all(_ar_tal(v[s]) for s in SIDOR):
        fel.append(f"{namn} ska ha talen topp, vanster, botten och hoger")
        return False
    return True


class Verkstad:
    """Allt som rör filerna. `rot` är projektmappen (den som har ramar/ och web/)."""

    def __init__(self, rot=PROJEKT):
        self.rot = Path(rot).resolve()

    # -- läsa ------------------------------------------------------------------------------------------

    def fil_for(self, sokvag):
        """Filen för en adress, eller None om adressen inte är tillåten."""
        sokvag = sokvag.split("?", 1)[0].split("#", 1)[0]
        avkodad = urllib.parse.unquote(sokvag)
        if ".." in avkodad or "\\" in avkodad or "\x00" in avkodad or "//" in avkodad:
            return None
        delar = avkodad.split("/")[1:]
        if delar in ([""], ["index.html"]):
            return HAR / "index.html"
        if len(delar) == 1 and delar[0] in SIDFILER:
            return HAR / delar[0]
        if len(delar) == 2 and delar[0] == "web" and delar[1] in WEBBFILER:
            f = self.rot / "web" / delar[1]
            return f if f.is_file() else None
        if len(delar) == 3 and delar[0] == "ramar" and delar[1] in MOTIV and FILNAMN.match(delar[2]):
            f = self.rot / "ramar" / delar[1] / delar[2]
            if f.suffix.lower() in TILLATNA_TILLAGG and f.is_file() and f.resolve().parent == (self.rot / "ramar" / delar[1]).resolve():
                return f
        return None

    def figurbilder(self, motiv):
        if motiv not in MOTIV:
            return None
        return sorted(f.name for f in (self.rot / "ramar" / motiv).glob("figur-*.png"))

    # -- kontrollera ram.json --------------------------------------------------------------------------

    def validera_ram(self, motiv, p):
        """Fel som gör en ram.json oläsbar för appen, som svenska meddelanden. Tom lista: filen får sparas."""
        if motiv not in MOTIV:
            return [f"okänt motiv: {motiv}"]
        if not isinstance(p, dict):
            return ["ram.json ska vara ett objekt"]
        fel = []
        kravs = {"kant", "overlapp", "holje", "slice", "figurer"}
        valfria = {"oppning", "skala", "overhang", "utstick"}
        if not kravs <= set(p):
            fel.append("saknar " + ", ".join(sorted(kravs - set(p))))
        if set(p) - kravs - valfria:
            fel.append("okända fält: " + ", ".join(sorted(set(p) - kravs - valfria)))
        if fel:
            return fel
        mapp = self.rot / "ramar" / motiv
        for namn in ("kant", "slice", "oppning", "overhang", "utstick"):
            if namn in p:
                _kontrollera_kant(namn, p[namn], fel)
        if p["overlapp"] != 3:
            fel.append("overlapp ska vara 3")
        if not isinstance(p["holje"], str) or not FILNAMN.match(p["holje"]) or not (mapp / p["holje"]).is_file():
            fel.append("holje ska vara en bildfil i motivets mapp")
        if "skala" in p:
            s = p["skala"]
            if not isinstance(s, dict) or set(s) != {"kortsida", "minsta", "storsta"} or not all(_ar_tal(s[k]) for k in s) or s["kortsida"] <= 0:
                fel.append("skala ska ha talen kortsida, minsta och storsta")
        if not isinstance(p["figurer"], list):
            return fel + ["figurer ska vara en lista"]
        if motiv != "tv" and not p["figurer"]:
            fel.append("motivet ska ha minst en figur (bara tv får vara utan)")
        for i, f in enumerate(p["figurer"]):
            namn = f"figur {i + 1}"
            if not isinstance(f, dict):
                fel.append(f"{namn} ska vara ett objekt")
                continue
            fk = {"bild", "ankare", "bredd", "minBredd", "maxBredd", "x", "y", "inskjut"}
            if not fk <= set(f) or set(f) - fk - {"enhet", "proportion"}:
                fel.append(f"{namn} ska ha fälten bild, ankare, bredd, minBredd, maxBredd, x, y, inskjut (och enhet, proportion)")
                continue
            if not isinstance(f["bild"], str) or not FILNAMN.match(f["bild"]) or not (mapp / f["bild"]).is_file():
                fel.append(f"{namn}: bilden {f['bild']} finns inte i ramar/{motiv}/")
            if f["ankare"] not in ANKARE:
                fel.append(f"{namn}: okänt ankare {f['ankare']}")
            if not all(_ar_tal(f[k]) for k in ("bredd", "minBredd", "maxBredd", "x", "y", "inskjut")):
                fel.append(f"{namn}: bredd, minBredd, maxBredd, x, y och inskjut ska vara tal")
            elif f["bredd"] <= 0 or f["minBredd"] > f["maxBredd"]:
                fel.append(f"{namn}: bredd ska vara större än 0 och minBredd högst maxBredd")
            if "enhet" in f and f["enhet"] != "kortsida":
                fel.append(f"{namn}: enhet kan bara vara kortsida")
            if not _ar_tal(f.get("proportion")) or f["proportion"] <= 0:
                fel.append(f"{namn}: proportion (bildens höjd / bredd) saknas")
        if "oppning" in p and not fel:
            if not all(0 < p["oppning"][s] <= p["slice"][s] for s in SIDOR):
                fel.append("oppning ska ligga mellan 0 och slice på varje sida")
        if "utstick" in p and not fel:
            o = p.get("overhang") or {s: 0 for s in SIDOR}
            if not all(p["utstick"][s] <= o[s] for s in SIDOR):
                fel.append("utstick ska rymmas i overhang")
        return fel

    def varningar_ram(self, motiv, p):
        """Regelbrott i placeringen. Verkstaden varnar för dem men sparar ändå (Johans beslut 2026-11-05)."""
        varn = []
        for vb, vh in REGELSTORLEKAR:
            varn += [f"vid {vb}×{vh}: {t}" for t in kontrollera_figurer(p, vb, vh)]
        for vb, vh in FONSTERSTORLEKAR:
            varn += [f"vid {vb}×{vh}: {t}" for t in ryms_i_fonstret(p, vb, vh)]
        return varn + vaxer_ihop(p)

    # -- skriva ----------------------------------------------------------------------------------------

    def _tidsstampel(self):
        return datetime.now().strftime("%Y%m%d-%H%M%S")

    def _ledigt_namn(self, mapp, stam, tillagg):
        mapp.mkdir(parents=True, exist_ok=True)
        f = mapp / f"{stam}{tillagg}"
        n = 2
        while f.exists():
            f = mapp / f"{stam}-{n}{tillagg}"
            n += 1
        return f

    def _skriv(self, fil, data):
        """Skriver filen via en tillfällig fil i samma mapp, så att den aldrig blir halvskriven."""
        fd, tmp = tempfile.mkstemp(dir=fil.parent, prefix=".ramverkstad-")
        try:
            with os.fdopen(fd, "wb") as ut:
                ut.write(data)
            os.replace(tmp, fil)
        except BaseException:
            if os.path.exists(tmp):
                os.unlink(tmp)
            raise

    def spara_ram(self, motiv, kropp):
        """Sparar ram.json. Ger (True, {fil, backup}) eller (False, {fel: [...]})."""
        if motiv not in MOTIV:
            return False, {"fel": [f"okänt motiv: {motiv}"]}
        try:
            p = json.loads(kropp.decode("utf-8"))
        except (UnicodeDecodeError, json.JSONDecodeError) as e:
            return False, {"fel": [f"inte giltig JSON: {e}"]}
        fel = self.validera_ram(motiv, p)
        if fel:
            return False, {"fel": fel}
        fil = self.rot / "ramar" / motiv / "ram.json"
        backup = None
        if fil.exists():
            backup = self._ledigt_namn(self.rot / "ramar-forslag" / "backup", f"{motiv}-ram-{self._tidsstampel()}", ".json")
            backup.write_bytes(fil.read_bytes())
        self._skriv(fil, (json.dumps(p, indent=2, ensure_ascii=False) + "\n").encode("utf-8"))
        return True, {"fil": str(fil), "backup": str(backup) if backup else None, "varningar": self.varningar_ram(motiv, p)}

    def spara_markering(self, d):
        """Sparar en markering: PNG plus en textfil med anteckningen och verkstadens läge."""
        if not isinstance(d, dict) or d.get("motiv") not in MOTIV:
            return False, {"fel": ["okänt motiv"]}
        prefix = "data:image/png;base64,"
        url = d.get("png")
        if not isinstance(url, str) or not url.startswith(prefix):
            return False, {"fel": ["bilden ska vara en PNG"]}
        try:
            png = base64.b64decode(url[len(prefix):], validate=True)
        except ValueError:
            return False, {"fel": ["bilden gick inte att läsa"]}
        if not png.startswith(b"\x89PNG\r\n\x1a\n"):
            return False, {"fel": ["bilden ska vara en PNG"]}
        anteckning = d.get("anteckning") or ""
        if not isinstance(anteckning, str):
            return False, {"fel": ["anteckningen ska vara text"]}
        mapp = self.rot / "ramar-forslag" / "markeringar"
        pngfil = self._ledigt_namn(mapp, f"{d['motiv']}-{self._tidsstampel()}", ".png")
        txtfil = pngfil.with_suffix(".txt")
        pngfil.write_bytes(png)
        rader = [
            f"Motiv: {d['motiv']}",
            f"Tid: {datetime.now().strftime('%Y-%m-%d %H:%M:%S')}",
            f"Storlek: {d.get('storlek') or 'okänd'}",
            f"Bild: {pngfil.name}",
            "",
            "Anteckning:",
            anteckning.strip() or "(ingen)",
            "",
            "Ramen i verkstaden när markeringen sparades (kanske inte sparad i ram.json):",
            json.dumps(d.get("tillstand"), indent=2, ensure_ascii=False),
            "",
        ]
        txtfil.write_text("\n".join(rader), encoding="utf-8")
        return True, {"png": str(pngfil), "txt": str(txtfil)}


# ---------------------------------------------------------------------------------------------------------
# HTTP

def skapa_server(verkstad, port=STANDARDPORT):
    class Hanterare(BaseHTTPRequestHandler):
        server_version = "Ramverkstaden"

        def log_message(self, fmt, *args):
            sys.stderr.write("[ramverkstad] " + (fmt % args) + "\n")

        def _vardar(self):
            p = self.server.server_address[1]
            return {f"127.0.0.1:{p}", f"localhost:{p}"}

        def _tillaten_vard(self):
            # Skydd mot DNS-rebinding: bara adresser till den här datorn.
            return self.headers.get("Host", "") in self._vardar()

        def _svara(self, status, kropp, typ="application/json; charset=utf-8"):
            self.send_response(status)
            self.send_header("Content-Type", typ)
            self.send_header("Content-Length", str(len(kropp)))
            self.send_header("Cache-Control", "no-store")
            self.send_header("X-Content-Type-Options", "nosniff")
            self.end_headers()
            self.wfile.write(kropp)

        def _json(self, status, obj):
            self._svara(status, json.dumps(obj, ensure_ascii=False).encode("utf-8"))

        def do_GET(self):
            if not self._tillaten_vard():
                return self._json(403, {"ok": False, "fel": ["fel värd"]})
            vag = self.path.split("?", 1)[0]
            if vag.startswith("/api/figurer/"):
                lista = verkstad.figurbilder(urllib.parse.unquote(vag[len("/api/figurer/"):]))
                if lista is None:
                    return self._json(404, {"ok": False, "fel": ["okänt motiv"]})
                return self._json(200, {"ok": True, "figurer": lista})
            fil = verkstad.fil_for(self.path)
            if fil is None:
                return self._json(404, {"ok": False, "fel": ["finns inte"]})
            self._svara(200, fil.read_bytes(), TYPER.get(fil.suffix.lower(), "application/octet-stream"))

        def do_POST(self):
            if not self._tillaten_vard():
                return self._json(403, {"ok": False, "fel": ["fel värd"]})
            origin = self.headers.get("Origin")
            if origin and urllib.parse.urlsplit(origin).netloc not in self._vardar():
                return self._json(403, {"ok": False, "fel": ["fel ursprung"]})
            try:
                langd = int(self.headers.get("Content-Length", "0"))
            except ValueError:
                langd = -1
            if langd < 0 or langd > MAX_KROPP:
                return self._json(413, {"ok": False, "fel": ["för stor"]})
            kropp = self.rfile.read(langd)
            vag = self.path.split("?", 1)[0]
            if vag.startswith("/api/ram/"):
                ok, svar = verkstad.spara_ram(urllib.parse.unquote(vag[len("/api/ram/"):]), kropp)
            elif vag == "/api/markering":
                try:
                    d = json.loads(kropp.decode("utf-8"))
                except (UnicodeDecodeError, json.JSONDecodeError):
                    d = None
                ok, svar = verkstad.spara_markering(d)
            else:
                return self._json(404, {"ok": False, "fel": ["finns inte"]})
            self._json(200 if ok else 400, {"ok": ok, **svar})

    return ThreadingHTTPServer(("127.0.0.1", port), Hanterare)


def main():
    ap = argparse.ArgumentParser(description="Ramverkstaden för Hover Cat")
    ap.add_argument("--port", type=int, default=STANDARDPORT)
    ap.add_argument("--rot", default=str(PROJEKT), help="projektmappen med ramar/ och web/")
    a = ap.parse_args()
    srv = skapa_server(Verkstad(a.rot), a.port)
    print(f"Ramverkstaden: http://127.0.0.1:{a.port}/  (projekt: {Path(a.rot).resolve()})", flush=True)
    try:
        srv.serve_forever()
    except KeyboardInterrupt:
        pass


if __name__ == "__main__":
    main()
