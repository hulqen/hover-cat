import Foundation
import AppKit

func korRamTester() {
    testLaddaRamAllaPaket()
    testFigurerOKIAllaPaket()
    testFigurForLangtUppifran()
    testFigurVidBottenNarYoutubeZonen()
    testFigurTackerOvreHograHornet()
    testFigurerDoljsIEnLitenRuta()
    testOkantAnkareGerFel()
    testFigurensDjupFoljerKortsidan()
    testFigurensDjupFoljerStorleksgransen()
    testFigurSomTvingasStorBrytsUppifran()
    testHoljetsBildkant()
    testOppningIAllaPaket()
    testSkaladKantFoljerKortsidan()
    testSkaladKantUtanSkalaArFast()
    testSkaladKantFranFonstret()
    testStorlekMedSkaladRamHallerProportionen()
    testRamOchFigurerVaxerIHop()
    testSkaladMarginal()
    testYtterkantFranFonstret()
    testStorlekMedSkaladRamMedMarginal()
    testHoljetsBildkantMedUtstick()
    testFigurMedKortsidanSomEnhet()
    testFigurVidSidanFranToppen()
    testFigurRamMedProportion()
    testFigurIOverhangetArFri()
    testOverhangIAllaPaket()
    testYtterkantFranFonstretAllaPaket()
    testRambyteMedMarginalHallerHoljetPaSkarmen()
    testResursHanterareNekarPunktPunkt()
    testResursHanterareLaserFil()
    testDragILangsidanFoljer()
    testDragIKortsidanFoljer()
    testDragIHornet()
    testRambyteBehallerVideon()
}

private let projektrot = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
private let ramrot = projektrot.appendingPathComponent("ramar")
private let motivMedRam: [RamMotiv] = RamMotiv.allCases.filter { $0 != .ingen }

/// Ett paket med en enda figur, för att pröva reglerna en i taget.
private func paket(med figur: Figur) -> RamPaket {
    RamPaket(kant: RamKant(topp: 20, vanster: 20, botten: 20, hoger: 20), overlapp: 3,
             holje: "holje.svg", slice: RamKant(topp: 46, vanster: 46, botten: 46, hoger: 46),
             figurer: [figur])
}

private func figur(_ ankare: String, bredd: CGFloat = 0.2, x: CGFloat = 0, y: CGFloat = 0,
                   inskjut: CGFloat) -> Figur {
    Figur(bild: "figur.svg", ankare: ankare, bredd: bredd, minBredd: 40, maxBredd: 200,
          x: x, y: y, inskjut: inskjut)
}

func testLaddaRamAllaPaket() {
    for m in motivMedRam {
        do {
            let p = try laddaRam(m, rot: ramrot)
            check(p != nil, "laddaRam: \(m.rawValue)/ram.json går att läsa")
            if let p {
                check(p.overlapp == 3, "laddaRam: \(m.rawValue) har överlappet 3")
                // Tv-apparaten har inga figurer (Johans beslut 2026-11-04). De andra motiven har minst en.
                check(m == .tv || !p.figurer.isEmpty, "laddaRam: \(m.rawValue) har minst en figur (utom tv)")
                let filer = [p.holje] + p.figurer.map(\.bild)
                let finns = filer.allSatisfy {
                    FileManager.default.fileExists(atPath: ramrot.appendingPathComponent(m.rawValue).appendingPathComponent($0).path)
                }
                check(finns, "laddaRam: \(m.rawValue) har alla bildfiler som ram.json nämner")
                let forhand = ramrot.appendingPathComponent(m.rawValue).appendingPathComponent("forhand.svg")
                check(FileManager.default.fileExists(atPath: forhand.path), "laddaRam: \(m.rawValue) har forhand.svg")
            }
        } catch {
            check(false, "laddaRam: \(m.rawValue) gav fel \(error)")
        }
    }
    let ingen = Result { try laddaRam(.ingen, rot: ramrot) }
    if case .success(let p) = ingen { check(p == nil, "laddaRam: ingen ram ger nil") }
    else { check(false, "laddaRam: ingen ram ger nil, inte ett fel") }
}

func testFigurerOKIAllaPaket() {
    let storlekar = [NSSize(width: 480, height: 270), NSSize(width: 1280, height: 720), NSSize(width: 270, height: 480)]
    for m in motivMedRam {
        guard let p = try? laddaRam(m, rot: ramrot) else {
            check(false, "kontrolleraFigurer: \(m.rawValue) kunde inte laddas")
            continue
        }
        // Johans beslut 2026-11-05: placeringen är hans val, och reglerna är bara varningar i ramverkstaden.
        // Testet kräver därför att kontrollen går att köra och känner igen alla ankare, inte att listan är tom.
        for s in storlekar {
            let fel = kontrolleraFigurer(p, video: s)
            check(!fel.contains { $0.contains("okänt ankare") },
                  "kontrolleraFigurer: \(m.rawValue) vid \(Int(s.width))x\(Int(s.height)) har bara kända ankare \(fel)")
        }
    }
}

func testFigurForLangtUppifran() {
    let video = NSSize(width: 480, height: 270)
    check(!kontrolleraFigurer(paket(med: figur("topp", inskjut: 0.2)), video: video).isEmpty,
          "kontrolleraFigurer: inskjut 0.2 uppifrån ger fel")
    check(kontrolleraFigurer(paket(med: figur("topp", inskjut: 0.1)), video: video).isEmpty,
          "kontrolleraFigurer: inskjut 0.1 uppifrån är tillåtet")
    check(!kontrolleraFigurer(paket(med: figur("vanster", inskjut: 0.15)), video: video).isEmpty,
          "kontrolleraFigurer: inskjut 0.15 från sidan ger fel")
}

func testFigurVidBottenNarYoutubeZonen() {
    let video = NSSize(width: 480, height: 270)
    check(!kontrolleraFigurer(paket(med: figur("botten", inskjut: 0.05)), video: video).isEmpty,
          "kontrolleraFigurer: figur vid botten som når in i de nedersta 60 pt ger fel")
    check(kontrolleraFigurer(paket(med: figur("botten", inskjut: 0)), video: video).isEmpty,
          "kontrolleraFigurer: figur vid botten utan inskjut är tillåten")
    // En sidofigur som är så lång att den når ner i de nedersta 60 punkterna.
    check(!kontrolleraFigurer(paket(med: figur("hoger", bredd: 0.6, y: 0.2, inskjut: 0.05)), video: video).isEmpty,
          "kontrolleraFigurer: sidofigur som når ner i de nedersta 60 pt ger fel")
}

func testFigurTackerOvreHograHornet() {
    let video = NSSize(width: 480, height: 270)
    check(!kontrolleraFigurer(paket(med: figur("topp-hoger", x: 0, inskjut: 0.1)), video: video).isEmpty,
          "kontrolleraFigurer: figur vid topp-hoger över ytan 60x60 ger fel")
    check(kontrolleraFigurer(paket(med: figur("topp-hoger", x: 0.2, inskjut: 0.1)), video: video).isEmpty,
          "kontrolleraFigurer: figur vid topp-hoger till vänster om ytan 60x60 är tillåten")
}

func testFigurerDoljsIEnLitenRuta() {
    // Under 240 pt kortsida ritas inga figurer, så de kan inte bryta mot reglerna.
    check(kontrolleraFigurer(paket(med: figur("topp", inskjut: 0.2)), video: NSSize(width: 400, height: 225)).isEmpty,
          "kontrolleraFigurer: dolda figurer (kortsida under 240) ger inga fel")
}

func testOkantAnkareGerFel() {
    check(!kontrolleraFigurer(paket(med: figur("mitten", inskjut: 0)), video: NSSize(width: 480, height: 270)).isEmpty,
          "kontrolleraFigurer: okänt ankare ger fel")
}

func testFigurensDjupFoljerKortsidan() {
    // Stående video: längden följer kortsidan (bredden), och djupet ska följa samma mått,
    // annars hamnar figuren en bit ner i videon i stället för att hänga från ramen.
    let s = figurYta(figur("topp", bredd: 0.2, inskjut: 0.1), video: NSSize(width: 270, height: 480))
    check(s?.height == 27, "figurYta: stående 270x480, inskjut 0.1 uppifrån ger djupet 27 (\(String(describing: s)))")
    let l = figurYta(figur("topp", bredd: 0.2, inskjut: 0.1), video: NSSize(width: 480, height: 270))
    check(l?.height == 27, "figurYta: liggande 480x270, inskjut 0.1 uppifrån ger djupet 27 (\(String(describing: l)))")
    let sida = figurYta(figur("vanster", bredd: 0.2, inskjut: 0.1), video: NSSize(width: 480, height: 270))
    check(sida?.width == 27, "figurYta: liggande 480x270, inskjut 0.1 från vänster ger djupet 27 (\(String(describing: sida)))")
}

func testFigurensDjupFoljerStorleksgransen() {
    // När längden når maxBredd slutar figuren växa, och djupet ska sluta växa med den.
    let f = Figur(bild: "figur.svg", ankare: "topp", bredd: 0.2, minBredd: 40, maxBredd: 100, x: 0, y: 0, inskjut: 0.1)
    let s = figurYta(f, video: NSSize(width: 1280, height: 720))
    check(s?.width == 100 && s?.height == 50, "figurYta: längden 100 (maxBredd) ger djupet 50 vid 1280x720 (\(String(describing: s)))")
}

func testFigurSomTvingasStorBrytsUppifran() {
    // minBredd gör figuren större än bredd × kortsida, och då går den djupare än inskjut × höjden.
    let f = Figur(bild: "figur.svg", ankare: "topp", bredd: 0.1, minBredd: 100, maxBredd: 200, x: 0, y: 0, inskjut: 0.12)
    let p = RamPaket(kant: RamKant(topp: 20, vanster: 20, botten: 20, hoger: 20), overlapp: 3,
                     holje: "holje.svg", slice: RamKant(topp: 46, vanster: 46, botten: 46, hoger: 46), figurer: [f])
    check(!kontrolleraFigurer(p, video: NSSize(width: 480, height: 270)).isEmpty,
          "kontrolleraFigurer: figur som minBredd gör 120 djup (över 12 % av 270) ger fel")
}

func testHoljetsBildkant() {
    // Utan `oppning` fyller höljesbilden ramens kant plus överlappet.
    let utan = RamPaket(kant: RamKant(topp: 20, vanster: 16, botten: 30, hoger: 18), overlapp: 3, holje: "holje.png",
                        slice: RamKant(topp: 60, vanster: 50, botten: 90, hoger: 55), figurer: [])
    check(holjesBildkant(utan) == RamKant(topp: 23, vanster: 19, botten: 33, hoger: 21),
          "holjesBildkant: utan oppning är bildkanten kant + overlapp")
    // Med `oppning` når bildens öppning (inte slice-linjen) kant + overlapp, och hörnen blir större.
    let med = RamPaket(kant: RamKant(topp: 20, vanster: 16, botten: 30, hoger: 18), overlapp: 3, holje: "holje.png",
                       slice: RamKant(topp: 120, vanster: 100, botten: 90, hoger: 110),
                       figurer: [], oppning: RamKant(topp: 60, vanster: 50, botten: 90, hoger: 55))
    check(holjesBildkant(med) == RamKant(topp: 46, vanster: 38, botten: 33, hoger: 42),
          "holjesBildkant: med oppning skalas slice med (kant + overlapp) / oppning")
}

func testOppningIAllaPaket() {
    for m in motivMedRam {
        guard let p = try? laddaRam(m, rot: ramrot), let o = p.oppning else { continue }
        let ok = [(o.topp, p.slice.topp), (o.vanster, p.slice.vanster), (o.botten, p.slice.botten), (o.hoger, p.slice.hoger)]
            .allSatisfy { $0.0 > 0 && $0.0 <= $0.1 }
        check(ok, "ram.json: \(m.rawValue) har oppning mellan 0 och slice på varje sida")
    }
}

private let skalpaket = RamPaket(kant: RamKant(topp: 20, vanster: 20, botten: 40, hoger: 20), overlapp: 3,
                                  holje: "holje.png", slice: RamKant(topp: 46, vanster: 46, botten: 46, hoger: 46),
                                  figurer: [], skala: RamSkala(kortsida: 360, minsta: 0.6, storsta: 2.5))

func testSkaladKantFoljerKortsidan() {
    // Kanten är ram.json:s kant vid kortsidan 360 och följer kortsidan, inom 0,6–2,5 gånger.
    check(skaladKant(skalpaket, video: NSSize(width: 640, height: 360)) == RamKant(topp: 20, vanster: 20, botten: 40, hoger: 20),
          "skaladKant: kortsidan 360 ger kanten i ram.json")
    check(skaladKant(skalpaket, video: NSSize(width: 1280, height: 720)) == RamKant(topp: 40, vanster: 40, botten: 80, hoger: 40),
          "skaladKant: kortsidan 720 ger dubbel kant")
    check(skaladKant(skalpaket, video: NSSize(width: 405, height: 720)) == RamKant(topp: 23, vanster: 23, botten: 45, hoger: 23),
          "skaladKant: stående 405x720 följer kortsidan 405")
    check(skaladKant(skalpaket, video: NSSize(width: 200, height: 160)) == RamKant(topp: 12, vanster: 12, botten: 24, hoger: 12),
          "skaladKant: liten ruta stannar vid minsta (0,6)")
    check(skaladKant(skalpaket, video: NSSize(width: 4000, height: 2250)) == RamKant(topp: 50, vanster: 50, botten: 100, hoger: 50),
          "skaladKant: stor ruta stannar vid största (2,5)")
}

func testSkaladKantUtanSkalaArFast() {
    let p = RamPaket(kant: RamKant(topp: 18, vanster: 18, botten: 28, hoger: 18), overlapp: 3, holje: "holje.png",
                     slice: RamKant(topp: 46, vanster: 46, botten: 46, hoger: 46), figurer: [])
    check(skaladKant(p, video: NSSize(width: 1280, height: 720)) == p.kant, "skaladKant: utan skala är kanten fast")
}

func testSkaladKantFranFonstret() {
    // Från fönstret räknas videon fram, och kanten blir densamma som från videon.
    for v in [NSSize(width: 640, height: 360), NSSize(width: 1280, height: 720), NSSize(width: 300, height: 533), NSSize(width: 480, height: 270)] {
        let k = skaladKant(skalpaket, video: v)
        let f = fonsterstorlek(video: v, kant: k)
        check(skaladKant(skalpaket, fonster: f) == k, "skaladKant: fönstret runt \(Int(v.width))x\(Int(v.height)) ger samma kant som videon")
    }
}

func testStorlekMedSkaladRamHallerProportionen() {
    // Ett drag till en större ruta: kanten växer med, och videon behåller 16:9.
    let s = storlekMedSkaladRam(skalpaket, foreslagen: NSSize(width: 1400, height: 800)) { k in
        anpassadStorlek(foreslagen: NSSize(width: 1400, height: 800), proportion: NSSize(width: 16, height: 9), kant: k)
    }
    let k = skaladKant(skalpaket, fonster: s)
    let v = videoyta(fonster: s, kant: k).size
    check(abs(v.width * 9 - v.height * 16) <= 16, "storlekMedSkaladRam: videon är 16:9 (\(v), kant \(k))")
    check(k.topp > 20, "storlekMedSkaladRam: kanten har vuxit med rutan (\(k.topp))")
}

func testRamOchFigurerVaxerIHop() {
    // Som en bild som förstoras: från 640x360 till 1280x720 blir kanten och varje figur dubbelt så stora (±1 punkt).
    let liten = NSSize(width: 640, height: 360), stor = NSSize(width: 1280, height: 720)
    for m in motivMedRam {
        guard let p = try? laddaRam(m, rot: ramrot) else { check(false, "skalning: \(m.rawValue) kunde inte laddas"); continue }
        let kl = skaladKant(p, video: liten), ks = skaladKant(p, video: stor)
        let kantOK = [(kl.topp, ks.topp), (kl.vanster, ks.vanster), (kl.botten, ks.botten), (kl.hoger, ks.hoger)]
            .allSatisfy { abs($0.1 - 2 * $0.0) <= 1 }
        check(kantOK, "skalning: \(m.rawValue) kanten dubbleras (\(kl) -> \(ks))")
        for f in p.figurer {
            guard let a = figurYta(f, video: liten), let b = figurYta(f, video: stor) else { continue }
            let langd = f.ankare == "vanster" || f.ankare == "hoger" ? (a.height, b.height) : (a.width, b.width)
            check(abs(langd.1 - 2 * langd.0) <= 1, "skalning: \(m.rawValue) \(f.bild) dubbleras (\(langd.0) -> \(langd.1))")
        }
    }
}

func testResursHanterareNekarPunktPunkt() {
    // Roten är ramar/, så att målet för varje försök finns på riktigt (projektets Info.plist
    // och ramar/tv/ram.json). Utan kontrollen av .. skulle svaren bli 200.
    let rot = projektrot.appendingPathComponent("ramar")
    let h = ResursHanterare(resurser: rot, omslag: rot.appendingPathComponent("tv"))
    check(FileManager.default.fileExists(atPath: projektrot.appendingPathComponent("Info.plist").path),
          "ResursHanterare: målet Info.plist finns, så testet kan falla")
    for adress in ["hcres://app/../Info.plist", "hcres://app/tv/../../Info.plist",
                   "hcres://app/%2e%2e/Info.plist", "hcres://omslag/../tv/ram.json"] {
        let (svar, _) = h.svar(for: URL(string: adress)!)
        check(svar.statusCode == 404, "ResursHanterare: \(adress) ger 404")
    }
    let (okand, _) = h.svar(for: URL(string: "hcres://annat/tv/ram.json")!)
    check(okand.statusCode == 404, "ResursHanterare: okänd värd ger 404")
}

func testResursHanterareLaserFil() {
    let h = ResursHanterare(resurser: projektrot, omslag: projektrot.appendingPathComponent("omslag"))
    let (svar, data) = h.svar(for: URL(string: "hcres://app/ramar/tv/ram.json")!)
    check(svar.statusCode == 200 && !data.isEmpty, "ResursHanterare: hcres://app/ramar/tv/ram.json ger 200 och innehåll")
    check(svar.value(forHTTPHeaderField: "Content-Type")?.hasPrefix("application/json") == true,
          "ResursHanterare: json får rätt Content-Type")
    let (svg, _) = h.svar(for: URL(string: "hcres://app/ramar/tv/forhand.svg")!)
    check(svg.value(forHTTPHeaderField: "Content-Type") == "image/svg+xml", "ResursHanterare: svg får image/svg+xml")
    let (png, _) = h.svar(for: URL(string: "hcres://app/ramar/tv/holje.png")!)
    check(png.value(forHTTPHeaderField: "Content-Type") == "image/png", "ResursHanterare: png får image/png")
}

private let tvKant = RamKant(topp: 18, vanster: 18, botten: 28, hoger: 18)

func testDragILangsidanFoljer() {
    // Liggande video: ett drag bara i underkanten (höjden ändras) ska ändra storleken.
    let nu = fonsterstorlek(video: NSSize(width: 480, height: 270), kant: tvKant)          // 516x316
    let s = dragenStorlek(foreslagen: NSSize(width: nu.width, height: nu.height + 90), nuvarande: nu,
                          proportion: NSSize(width: 16, height: 9), kant: tvKant)
    let v = videoyta(fonster: s, kant: tvKant).size
    check(v == NSSize(width: 640, height: 360), "dragenStorlek: liggande, drag i underkanten ger 640x360 (\(v))")
    // Stående video: ett drag bara i sidokanten (bredden ändras) ska ändra storleken.
    let nu2 = fonsterstorlek(video: NSSize(width: 270, height: 480), kant: tvKant)
    let s2 = dragenStorlek(foreslagen: NSSize(width: nu2.width + 90, height: nu2.height), nuvarande: nu2,
                           proportion: NSSize(width: 9, height: 16), kant: tvKant)
    let v2 = videoyta(fonster: s2, kant: tvKant).size
    check(v2 == NSSize(width: 360, height: 640), "dragenStorlek: stående, drag i sidokanten ger 360x640 (\(v2))")
}

func testDragIKortsidanFoljer() {
    // Drag i den styrande kanten fungerar som anpassadStorlek.
    let nu = fonsterstorlek(video: NSSize(width: 480, height: 270), kant: tvKant)
    let f = NSSize(width: nu.width + 160, height: nu.height)
    check(dragenStorlek(foreslagen: f, nuvarande: nu, proportion: NSSize(width: 16, height: 9), kant: tvKant)
          == anpassadStorlek(foreslagen: f, proportion: NSSize(width: 16, height: 9), kant: tvKant),
          "dragenStorlek: liggande, drag i sidokanten följer bredden")
    // Olåst: förslaget släpps igenom (med minimimåtten).
    let fri = NSSize(width: 700, height: 300)
    check(dragenStorlek(foreslagen: fri, nuvarande: nu, proportion: nil, kant: tvKant) == fri,
          "dragenStorlek: olåst ändras inte")
}

func testDragIHornet() {
    // Hörn: den kant som rört sig mest styr. Här höjden mest, så höjden styr.
    let nu = fonsterstorlek(video: NSSize(width: 480, height: 270), kant: tvKant)
    let s = dragenStorlek(foreslagen: NSSize(width: nu.width + 10, height: nu.height + 90), nuvarande: nu,
                          proportion: NSSize(width: 16, height: 9), kant: tvKant)
    check(videoyta(fonster: s, kant: tvKant).size == NSSize(width: 640, height: 360),
          "dragenStorlek: hörn där höjden ändras mest följer höjden")
}

func testRambyteBehallerVideon() {
    let skarm = NSRect(x: 0, y: 0, width: 1920, height: 1080)
    // 200:113 är vad oEmbed ger för en 16:9-video. Videon får inte ändras vid ett rambyte.
    let f = NSRect(x: 400, y: 300, width: 704, height: 397)
    let r = ramfonster(fonster: f, fran: .ingen, till: tvKant, skarm: skarm, proportion: NSSize(width: 200, height: 113))
    check(videoyta(fonster: r.size, kant: tvKant).size == NSSize(width: 704, height: 397),
          "ramfonster: videon behåller storleken (704x397) vid byte till ram")
    // Under 160 i kortsidan växer videon kring sin mittpunkt.
    let liten = NSRect(x: 400, y: 300, width: 200, height: 113)
    let r2 = ramfonster(fonster: liten, fran: .ingen, till: tvKant, skarm: skarm, proportion: NSSize(width: 16, height: 9))
    let v2 = videoyta(fonster: r2.size, kant: tvKant)
    check(min(v2.width, v2.height) == 160, "ramfonster: kortsida under 160 växer till 160")
    let mitt = NSPoint(x: r2.minX + v2.midX, y: r2.minY + v2.midY)
    check(abs(mitt.x - liten.midX) <= 1 && abs(mitt.y - liten.midY) <= 1, "ramfonster: uppskalningen sker kring mittpunkten")
}

// MARK: - Överhäng

private let hangpaket = RamPaket(kant: RamKant(topp: 20, vanster: 20, botten: 40, hoger: 20), overlapp: 3,
                                  holje: "holje.png", slice: RamKant(topp: 46, vanster: 46, botten: 46, hoger: 46),
                                  figurer: [], skala: RamSkala(kortsida: 360, minsta: 0.6, storsta: 2.5),
                                  overhang: RamKant(topp: 10, vanster: 0, botten: 30, hoger: 5))

func testSkaladMarginal() {
    check(skaladMarginal(hangpaket, video: NSSize(width: 640, height: 360)) == RamKant(topp: 10, vanster: 0, botten: 30, hoger: 5),
          "skaladMarginal: kortsidan 360 ger marginalen i ram.json")
    check(skaladMarginal(hangpaket, video: NSSize(width: 1280, height: 720)) == RamKant(topp: 20, vanster: 0, botten: 60, hoger: 10),
          "skaladMarginal: växer med samma faktor som kanten")
    check(skaladMarginal(skalpaketUtanHang, video: NSSize(width: 1280, height: 720)) == .ingen,
          "skaladMarginal: utan overhang ingen marginal")
}

private let skalpaketUtanHang = RamPaket(kant: RamKant(topp: 20, vanster: 20, botten: 40, hoger: 20), overlapp: 3,
                                          holje: "holje.png", slice: RamKant(topp: 46, vanster: 46, botten: 46, hoger: 46),
                                          figurer: [], skala: RamSkala(kortsida: 360, minsta: 0.6, storsta: 2.5))

func testYtterkantFranFonstret() {
    for v in [NSSize(width: 640, height: 360), NSSize(width: 1280, height: 720), NSSize(width: 300, height: 533)] {
        let k = skaladKant(hangpaket, video: v), m = skaladMarginal(hangpaket, video: v)
        check(ytterkant(hangpaket, video: v) == k + m, "ytterkant: kant + marginal vid \(Int(v.width))x\(Int(v.height))")
        let f = fonsterstorlek(video: v, kant: k + m)
        check(f.width == v.width + k.vanster + k.hoger + m.vanster + m.hoger, "fönstret är video + kant + marginal")
        check(skaladKant(hangpaket, fonster: f) == k, "skaladKant: från fönstret med marginal samma kant (\(Int(v.width))x\(Int(v.height)))")
        check(skaladMarginal(hangpaket, fonster: f) == m, "skaladMarginal: från fönstret samma marginal")
        check(ytterkant(hangpaket, fonster: f) == k + m, "ytterkant: från fönstret samma som från videon")
    }
}

func testStorlekMedSkaladRamMedMarginal() {
    let s = storlekMedSkaladRam(hangpaket, foreslagen: NSSize(width: 1400, height: 900)) { k in
        anpassadStorlek(foreslagen: NSSize(width: 1400, height: 900), proportion: NSSize(width: 16, height: 9), kant: k)
    }
    let v = videoyta(fonster: s, kant: ytterkant(hangpaket, fonster: s)).size
    check(abs(v.width * 9 - v.height * 16) <= 16, "storlekMedSkaladRam: med marginal är videon 16:9 (\(v))")
}

func testHoljetsBildkantMedUtstick() {
    // Höljesbilden når `utstick` punkter ut i marginalen. Bildkanten räknas då från bildens ytterkant.
    var p = RamPaket(kant: RamKant(topp: 20, vanster: 16, botten: 30, hoger: 18), overlapp: 3, holje: "holje.png",
                     slice: RamKant(topp: 60, vanster: 50, botten: 90, hoger: 55), figurer: [])
    p.utstick = RamKant(topp: 10, vanster: 10, botten: 0, hoger: 2)
    check(holjesBildkant(p) == RamKant(topp: 33, vanster: 29, botten: 33, hoger: 23),
          "holjesBildkant: utan oppning är bildkanten kant + overlapp + utstick")
    check(skaladUtstick(p, video: NSSize(width: 640, height: 360)) == p.utstick, "skaladUtstick: utan skala fast")
}

func testFigurMedKortsidanSomEnhet() {
    // Med enhet "kortsida" räknas x i kortsidor, så att läget är detsamma i liggande och stående.
    var f = Figur(bild: "f.png", ankare: "topp-vanster", bredd: 0.2, minBredd: 40, maxBredd: 200, x: -0.1, y: 0, inskjut: 0.1)
    f.enhet = "kortsida"
    let l = figurYta(f, video: NSSize(width: 640, height: 360))
    let s = figurYta(f, video: NSSize(width: 360, height: 640))
    check(l?.minX == -36 && s?.minX == -36, "figurYta: x i kortsidor ger samma läge liggande och stående (\(String(describing: l)), \(String(describing: s)))")
    // Enheten följer storleksgränsen, som längden: vid maxBredd stannar läget också.
    let stor = figurYta(f, video: NSSize(width: 3000, height: 2000))
    check(stor?.minX == -100, "figurYta: x i kortsidor stannar med maxBredd (\(String(describing: stor)))")
}

func testFigurVidSidanFranToppen() {
    // vanster-topp: en figur vid vänsterkanten vars överkant ligger y kortsidor från videons överkant.
    var f = Figur(bild: "f.png", ankare: "vanster-topp", bredd: 0.5, minBredd: 40, maxBredd: 400, x: 0, y: -0.05, inskjut: 0.05)
    f.enhet = "kortsida"
    let y = figurYta(f, video: NSSize(width: 640, height: 360))
    check(y == NSRect(x: 0, y: -18, width: 18, height: 180), "figurYta: vanster-topp hänger från överkanten (\(String(describing: y)))")
    let h = figurYta(Figur(bild: "f.png", ankare: "hoger-topp", bredd: 0.5, minBredd: 40, maxBredd: 400, x: 0, y: 0.1, inskjut: 0.05),
                     video: NSSize(width: 640, height: 360))
    check(h == NSRect(x: 622, y: 36, width: 18, height: 180), "figurYta: hoger-topp (\(String(describing: h)))")
    check(kontrolleraFigurer(paket(med: f), video: NSSize(width: 640, height: 360)).isEmpty, "kontrolleraFigurer: vanster-topp är ett känt ankare")
}

func testFigurRamMedProportion() {
    // Hela figuren, inte bara delen över videon. proportion är bildens höjd / bredd.
    var f = Figur(bild: "f.png", ankare: "topp", bredd: 0.2, minBredd: 40, maxBredd: 200, x: 0, y: 0, inskjut: 0.05)
    f.proportion = 2
    check(figurRam(f, video: NSSize(width: 480, height: 270)) == NSRect(x: 213, y: -94, width: 54, height: 108),
          "figurRam: toppfigur sträcker sig uppåt från djupet")
    var s = Figur(bild: "f.png", ankare: "vanster", bredd: 0.4, minBredd: 40, maxBredd: 200, x: 0, y: 0, inskjut: 0.05)
    s.proportion = 2
    check(figurRam(s, video: NSSize(width: 480, height: 270)) == NSRect(x: -40, y: 81, width: 54, height: 108),
          "figurRam: sidofigur sträcker sig utåt från djupet")
}

func testFigurIOverhangetArFri() {
    // Delar i ramen och marginalen är fria. Figurer som inte når in i videon bryter inga regler.
    var botten = Figur(bild: "f.png", ankare: "botten-vanster", bredd: 0.3, minBredd: 40, maxBredd: 200, x: 0.1, y: 0, inskjut: -0.02)
    botten.enhet = "kortsida"
    check(kontrolleraFigurer(paket(med: botten), video: NSSize(width: 640, height: 360)).isEmpty,
          "kontrolleraFigurer: figur under videon (negativt inskjut) är fri")
    var horn = Figur(bild: "f.png", ankare: "topp-hoger", bredd: 0.3, minBredd: 40, maxBredd: 200, x: -0.4, y: 0, inskjut: 0.1)
    horn.enhet = "kortsida"
    check(kontrolleraFigurer(paket(med: horn), video: NSSize(width: 640, height: 360)).isEmpty,
          "kontrolleraFigurer: hörnfigur helt till höger om videon är fri")
    // Men en hörnfigur som når in i 60x60-ytan är fortfarande fel.
    horn.x = -0.1
    check(!kontrolleraFigurer(paket(med: horn), video: NSSize(width: 640, height: 360)).isEmpty,
          "kontrolleraFigurer: hörnfigur som når in i 60x60-ytan ger fel")
}

func testOverhangIAllaPaket() {
    // Varje figur ryms i fönstret (video + kant + marginal), så att ingen del klipps av vid fönstrets kant.
    // Höljesbildens utstick ryms i marginalen.
    let storlekar = [NSSize(width: 480, height: 270), NSSize(width: 1280, height: 720), NSSize(width: 300, height: 533)]
    for m in motivMedRam {
        guard let p = try? laddaRam(m, rot: ramrot) else { check(false, "overhang: \(m.rawValue) kunde inte laddas"); continue }
        let o = p.overhang ?? .ingen, u = p.utstick ?? .ingen
        check(u.topp <= o.topp && u.vanster <= o.vanster && u.botten <= o.botten && u.hoger <= o.hoger,
              "overhang: \(m.rawValue) höljets utstick ryms i marginalen")
        for v in storlekar where visarFigurer(video: v) {
            let k = skaladKant(p, video: v), mg = skaladMarginal(p, video: v)
            let fonster = NSRect(x: -(k.vanster + mg.vanster), y: -(k.topp + mg.topp),
                                 width: fonsterstorlek(video: v, kant: k + mg).width, height: fonsterstorlek(video: v, kant: k + mg).height)
            for f in p.figurer {
                check(f.proportion != nil, "overhang: \(m.rawValue) \(f.bild) har proportion")
                guard let r = figurRam(f, video: v) else { continue }
                check(fonster.insetBy(dx: -1, dy: -1).contains(r),
                      "overhang: \(m.rawValue) \(f.bild) ryms i fönstret vid \(Int(v.width))x\(Int(v.height)) (\(r) i \(fonster))")
            }
        }
    }
}

func testRambyteMedMarginalHallerHoljetPaSkarmen() {
    let skarm = NSRect(x: 0, y: 0, width: 1920, height: 1080)
    let m = RamKant(topp: 10, vanster: 10, botten: 30, hoger: 10)
    let f = NSRect(x: 1920 - 704, y: 0, width: 704, height: 396)
    let r = ramfonster(fonster: f, fran: .ingen, till: tvKant + m, skarm: skarm, proportion: NSSize(width: 16, height: 9), marginal: m)
    check(videoyta(fonster: r.size, kant: tvKant + m).size == NSSize(width: 704, height: 396), "ramfonster: med marginal behåller videon storleken")
    check(r.maxX - m.hoger <= skarm.maxX && r.minY + m.botten >= skarm.minY, "ramfonster: höljet hålls på skärmen (\(r))")
}

func testYtterkantFranFonstretAllaPaket() {
    // Med stor marginal (katterna) måste kanten från fönstret ändå bli densamma som från videon,
    // annars hamnar videon några punkter fel i sidan.
    for m in motivMedRam {
        guard let p = try? laddaRam(m, rot: ramrot) else { continue }
        for v in [NSSize(width: 480, height: 270), NSSize(width: 1280, height: 720), NSSize(width: 300, height: 533),
                  NSSize(width: 1920, height: 1080)] {
            let f = fonsterstorlek(video: v, kant: ytterkant(p, video: v))
            check(ytterkant(p, fonster: f) == ytterkant(p, video: v),
                  "ytterkant: \(m.rawValue) från fönstret runt \(Int(v.width))x\(Int(v.height)) samma som från videon (\(ytterkant(p, fonster: f)) / \(ytterkant(p, video: v)))")
        }
    }
}
