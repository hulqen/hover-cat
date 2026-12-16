"""Tester för Ramverkstadens server: sökvägar som ska nekas och kontrollen innan ram.json sparas.

Kör: python3 verktyg/ramverkstad/test_server.py
"""
import base64
import json
import shutil
import sys
import tempfile
import threading
import unittest
import urllib.error
import urllib.request
from pathlib import Path

HAR = Path(__file__).resolve().parent
sys.path.insert(0, str(HAR))

import server  # noqa: E402

PROJEKT = HAR.parents[1]
MOTIV = ["tv", "fonster", "djungel", "katter"]
# En PNG på 1×1 bildpunkt.
PNG_1X1 = base64.b64decode(
    "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg=="
)


def kopiera_projekt():
    """En kopia av ramar/ och web/ i en tillfällig mapp, så att testerna aldrig skriver i projektet."""
    tmp = Path(tempfile.mkdtemp(prefix="ramverkstad-test-")).resolve()
    shutil.copytree(PROJEKT / "ramar", tmp / "ramar")
    (tmp / "web").mkdir()
    for namn in ("ram.js", "ram.css", "spelare.js"):
        shutil.copy(PROJEKT / "web" / namn, tmp / "web" / namn)
    (tmp / "Info.plist").write_text("hemlig")
    return tmp


class SokvagarTest(unittest.TestCase):
    def setUp(self):
        self.rot = kopiera_projekt()
        self.v = server.Verkstad(self.rot)

    def tearDown(self):
        shutil.rmtree(self.rot)

    def test_nekar_punktpunkt_och_okanda_mappar(self):
        for adress in [
            "/ramar/../Info.plist",
            "/ramar/tv/../../Info.plist",
            "/ramar/%2e%2e/Info.plist",
            "/ramar/tv/%2E%2E/%2E%2E/Info.plist",
            "/web/../Info.plist",
            "/Info.plist",
            "/ramar/okand/ram.json",
            "/ramar/tv",
            "/web/spelare.js",  # finns, men verkstaden behöver bara ram.js och ram.css
            "/verktyg/ramverkstad/server.py",
            "//etc/passwd",
            "/ramar/tv/ram.json%00.png",
        ]:
            with self.subTest(adress=adress):
                self.assertIsNone(self.v.fil_for(adress), adress)

    def test_tillater_det_som_sidan_behover(self):
        self.assertEqual(self.v.fil_for("/web/ram.js"), self.rot / "web" / "ram.js")
        self.assertEqual(self.v.fil_for("/web/ram.css"), self.rot / "web" / "ram.css")
        self.assertEqual(self.v.fil_for("/ramar/tv/ram.json"), self.rot / "ramar" / "tv" / "ram.json")
        self.assertEqual(self.v.fil_for("/ramar/katter/figur-garn.png?v=2"), self.rot / "ramar" / "katter" / "figur-garn.png")
        self.assertIsNotNone(self.v.fil_for("/"))
        self.assertIsNotNone(self.v.fil_for("/verkstad.js"))


class SparaRamTest(unittest.TestCase):
    def setUp(self):
        self.rot = kopiera_projekt()
        self.v = server.Verkstad(self.rot)

    def tearDown(self):
        shutil.rmtree(self.rot)

    def ram(self, motiv):
        return json.loads((self.rot / "ramar" / motiv / "ram.json").read_text())

    def test_alla_nuvarande_ramar_godkanns(self):
        # Samma ram.json som Swift-testerna godkänner ska godkännas här.
        for m in MOTIV:
            with self.subTest(motiv=m):
                self.assertEqual(self.v.validera_ram(m, self.ram(m)), [])

    def test_okant_motiv_nekas(self):
        ok, svar = self.v.spara_ram("ingen", json.dumps(self.ram("tv")).encode())
        self.assertFalse(ok)
        ok, svar = self.v.spara_ram("../tv", json.dumps(self.ram("tv")).encode())
        self.assertFalse(ok)

    def test_ogiltig_json_nekas(self):
        ok, svar = self.v.spara_ram("tv", b"{inte json")
        self.assertFalse(ok)
        self.assertEqual((self.rot / "ramar" / "tv" / "ram.json").read_text(),
                         (PROJEKT / "ramar" / "tv" / "ram.json").read_text())

    def test_saknad_eller_okand_nyckel_nekas(self):
        p = self.ram("tv")
        del p["slice"]
        self.assertTrue(self.v.validera_ram("tv", p))
        p = self.ram("tv")
        p["konstig"] = 1
        self.assertTrue(self.v.validera_ram("tv", p))
        p = self.ram("katter")
        p["figurer"][0]["bild"] = "../tv/holje.png"
        self.assertTrue(self.v.validera_ram("katter", p))
        p = self.ram("katter")
        p["figurer"][0]["bild"] = "figur-finns-inte.png"
        self.assertTrue(self.v.validera_ram("katter", p))

    def test_figur_som_bryter_mot_reglerna_nekas(self):
        p = self.ram("katter")
        p["figurer"][1]["inskjut"] = 0.2  # tittande katten, för långt in uppifrån
        fel = self.v.varningar_ram("katter", p)
        self.assertTrue(any("uppifrån" in f for f in fel), fel)

        p = self.ram("djungel")
        p["figurer"][0]["ankare"] = "topp-hoger"
        p["figurer"][0]["x"] = 0  # bladen över 60×60-ytan uppe till höger
        fel = self.v.varningar_ram("djungel", p)
        self.assertTrue(any("60×60" in f for f in fel), fel)

        p = self.ram("katter")
        p["figurer"][0]["inskjut"] = 0.1  # liggande katten ner i de nedersta 60 punkterna
        fel = self.v.varningar_ram("katter", p)
        self.assertTrue(any("nedersta" in f for f in fel), fel)

        p = self.ram("fonster")
        p["figurer"][0]["inskjut"] = -0.6  # hängväxten långt utanför fönstret
        fel = self.v.varningar_ram("fonster", p)
        self.assertTrue(any("fönstrets kant" in f for f in fel), fel)

        p = self.ram("djungel")
        p["figurer"] = []
        self.assertTrue(self.v.validera_ram("djungel", p))

    def test_regelbrott_hindrar_inte_sparandet(self):
        """Johans beslut 2026-11-05: verkstaden varnar, men hindrar inte."""
        p = self.ram("katter")
        p["figurer"][0]["ankare"] = "botten"
        p["figurer"][0]["inskjut"] = 0.5
        self.assertEqual(self.v.validera_ram("katter", p), [])
        ok, svar = self.v.spara_ram("katter", json.dumps(p).encode("utf-8"))
        self.assertTrue(ok, svar)
        self.assertTrue(svar["varningar"])

    def test_giltig_ram_sparas_med_reservkopia_utanfor_ramar(self):
        p = self.ram("katter")
        original = (self.rot / "ramar" / "katter" / "ram.json").read_text()
        p["figurer"][1]["x"] = 0.1
        ok, svar = self.v.spara_ram("katter", json.dumps(p).encode())
        self.assertTrue(ok, svar)
        sparad = (self.rot / "ramar" / "katter" / "ram.json").read_text()
        self.assertEqual(json.loads(sparad)["figurer"][1]["x"], 0.1)
        self.assertTrue(sparad.endswith("}\n"))
        kopior = list((self.rot / "ramar-forslag" / "backup").glob("katter-ram-*.json"))
        self.assertEqual(len(kopior), 1)
        self.assertEqual(kopior[0].read_text(), original)
        # Inga reservkopior i ramar/, som bygg.sh kopierar in i appen.
        self.assertEqual([f.name for f in (self.rot / "ramar" / "katter").iterdir() if "bak" in f.name], [])

    def test_oforandrad_ram_skrivs_tillbaka_byte_for_byte(self):
        for m in MOTIV:
            original = (self.rot / "ramar" / m / "ram.json").read_text()
            ok, svar = self.v.spara_ram(m, json.dumps(json.loads(original)).encode())
            self.assertTrue(ok, svar)
            self.assertEqual((self.rot / "ramar" / m / "ram.json").read_text(), original, m)

    def test_markering_sparas(self):
        url = "data:image/png;base64," + base64.b64encode(PNG_1X1).decode()
        ok, svar = self.v.spara_markering({"motiv": "tv", "png": url, "anteckning": "Flytta katten", "tillstand": {}})
        self.assertTrue(ok, svar)
        png = Path(svar["png"])
        self.assertEqual(png.parent, self.rot / "ramar-forslag" / "markeringar")
        self.assertEqual(png.read_bytes(), PNG_1X1)
        self.assertIn("Flytta katten", png.with_suffix(".txt").read_text())

    def test_markering_utan_png_nekas(self):
        ok, svar = self.v.spara_markering({"motiv": "tv", "png": "data:text/html;base64,PGI+", "anteckning": ""})
        self.assertFalse(ok)
        ok, svar = self.v.spara_markering({"motiv": "..", "png": "", "anteckning": ""})
        self.assertFalse(ok)


class HttpTest(unittest.TestCase):
    """Servern lyssnar bara på 127.0.0.1 och svarar 404 på otillåtna sökvägar."""

    @classmethod
    def setUpClass(cls):
        cls.rot = kopiera_projekt()
        cls.srv = server.skapa_server(server.Verkstad(cls.rot), 0)
        cls.port = cls.srv.server_address[1]
        threading.Thread(target=cls.srv.serve_forever, daemon=True).start()

    @classmethod
    def tearDownClass(cls):
        cls.srv.shutdown()
        cls.srv.server_close()
        shutil.rmtree(cls.rot)

    def hamta(self, sokvag, data=None):
        req = urllib.request.Request(f"http://127.0.0.1:{self.port}{sokvag}", data=data)
        try:
            with urllib.request.urlopen(req) as r:
                return r.status, r.read()
        except urllib.error.HTTPError as e:
            with e:
                return e.code, e.read()

    def test_bunden_till_localhost(self):
        self.assertEqual(self.srv.server_address[0], "127.0.0.1")

    def test_punktpunkt_ger_404(self):
        self.assertEqual(self.hamta("/ramar/%2e%2e/Info.plist")[0], 404)
        self.assertEqual(self.hamta("/web/..%2fInfo.plist")[0], 404)

    def test_ram_json_och_figurlista(self):
        status, kropp = self.hamta("/ramar/katter/ram.json")
        self.assertEqual(status, 200)
        status, kropp = self.hamta("/api/figurer/katter")
        self.assertEqual(status, 200)
        self.assertIn("figur-garn.png", json.loads(kropp)["figurer"])

    def test_spara_ogiltig_ram_ger_400(self):
        status, kropp = self.hamta("/api/ram/tv", data=b"{}")
        self.assertEqual(status, 400)
        self.assertFalse(json.loads(kropp)["ok"])


if __name__ == "__main__":
    unittest.main(verbosity=1)
