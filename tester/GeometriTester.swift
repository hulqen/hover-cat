import Foundation
import AppKit

func korGeometriTester() {
    testFonsterbeteende()
    testFonsterstorlek()
    testVideoytaOmvandning()
    testAnpassadStorlekLiggande()
    testAnpassadStorlekStaende()
    testAnpassadStorlekHalvaPunkter()
    testAnpassadStorlekOlast()
    testOmramatHallerMittpunkt()
    testOmramatFlyttasInPaSkarmen()
    testZoner()
    testVisarFigurer()
    testHoljesYtaOchZonMedMarginal()
    testOmramatMedMarginal()
    testDragKanter()
    testDragenRam()
    testSamlingsruta()
    testHovringsyta()
}

private let kant = RamKant(topp: 20, vanster: 20, botten: 34, hoger: 20)

func testFonsterstorlek() {
    let s = fonsterstorlek(video: NSSize(width: 480, height: 270), kant: kant)
    check(s == NSSize(width: 520, height: 324), "fonsterstorlek: 480x270 med kant blir 520x324")
    let ingen = fonsterstorlek(video: NSSize(width: 480, height: 270), kant: .ingen)
    check(ingen == NSSize(width: 480, height: 270), "fonsterstorlek: utan ram är fönstret lika stort som videon")
}

func testVideoytaOmvandning() {
    let video = NSSize(width: 480, height: 270)
    let f = fonsterstorlek(video: video, kant: kant)
    let y = videoyta(fonster: f, kant: kant)
    check(y == NSRect(x: 20, y: 34, width: 480, height: 270), "videoyta: ligger inom kanten, origo nere till vänster")
    check(fonsterstorlek(video: y.size, kant: kant) == f, "videoyta och fonsterstorlek är varandras omvändning")
}

func testAnpassadStorlekLiggande() {
    let s = anpassadStorlek(foreslagen: NSSize(width: 600, height: 400),
                            proportion: NSSize(width: 16, height: 9), kant: kant)
    check(s == NSSize(width: 600, height: 369), "anpassadStorlek: 600x400 med 16:9 ger fönster 600x369")
    let v = videoyta(fonster: s, kant: kant).size
    check(v == NSSize(width: 560, height: 315), "anpassadStorlek: videon blir 560x315")
}

func testAnpassadStorlekStaende() {
    // Stående: höjden behålls. Förslagets höjd ger en video på 100 pt hög, kortsidan under 160.
    let s = anpassadStorlek(foreslagen: NSSize(width: 300, height: 154),
                            proportion: NSSize(width: 9, height: 16), kant: kant)
    let v = videoyta(fonster: s, kant: kant).size
    check(min(v.width, v.height) == 160, "anpassadStorlek: 9:16 under 160 får kortsidan 160")
    check(v.height == 284, "anpassadStorlek: 9:16 med kortsida 160 får höjd 284")
    // Stående över minimum behåller höjden.
    let s2 = anpassadStorlek(foreslagen: NSSize(width: 300, height: 654),
                             proportion: NSSize(width: 9, height: 16), kant: kant)
    let v2 = videoyta(fonster: s2, kant: kant).size
    check(v2 == NSSize(width: 338, height: 600), "anpassadStorlek: stående behåller höjden (338x600)")
}

func testAnpassadStorlekHalvaPunkter() {
    let s = anpassadStorlek(foreslagen: NSSize(width: 600.5, height: 400.5),
                            proportion: NSSize(width: 16, height: 9), kant: kant)
    check(s.width == s.width.rounded() && s.height == s.height.rounded(), "anpassadStorlek: halva punkter ger heltal")
    let v = videoyta(fonster: s, kant: kant).size
    check(v.width == v.width.rounded() && v.height == v.height.rounded(), "anpassadStorlek: videoytan är heltal")
    let o = anpassadStorlek(foreslagen: NSSize(width: 333.5, height: 222.5), proportion: nil, kant: .ingen)
    check(o.width == o.width.rounded() && o.height == o.height.rounded(), "anpassadStorlek: olåst ger heltal")
}

func testAnpassadStorlekOlast() {
    let utanRam = anpassadStorlek(foreslagen: NSSize(width: 50, height: 400), proportion: nil, kant: .ingen)
    check(utanRam == NSSize(width: 100, height: 400), "anpassadStorlek: olåst utan ram är minst 100x100")
    let medRam = anpassadStorlek(foreslagen: NSSize(width: 100, height: 100), proportion: nil, kant: kant)
    let v = videoyta(fonster: medRam, kant: kant).size
    check(v.width >= 160 && v.height >= 160, "anpassadStorlek: olåst med ram ger video minst 160 på båda sidor")
    let fri = anpassadStorlek(foreslagen: NSSize(width: 700, height: 500), proportion: nil, kant: kant)
    check(fri == NSSize(width: 700, height: 500), "anpassadStorlek: olåst och över minimum ändras inte")
}

func testOmramatHallerMittpunkt() {
    let fran = RamKant.ingen
    let fonster = NSRect(x: 300, y: 300, width: 480, height: 270)
    let r = omramat(fonster: fonster, fran: fran, till: kant, skarm: NSRect(x: 0, y: 0, width: 1920, height: 1080))
    check(r.size == NSSize(width: 520, height: 324), "omramat: fönstret växer med ramen")
    let nyVideo = videoyta(fonster: r.size, kant: kant)
    check(nyVideo.size == NSSize(width: 480, height: 270), "omramat: videon behåller sin storlek")
    let mitt = NSPoint(x: r.minX + nyVideo.midX, y: r.minY + nyVideo.midY)
    check(mitt == NSPoint(x: fonster.midX, y: fonster.midY), "omramat: videons mittpunkt ligger kvar")
}

func testOmramatFlyttasInPaSkarmen() {
    let skarm = NSRect(x: 0, y: 0, width: 1000, height: 800)
    let vid = NSRect(x: 520, y: 100, width: 480, height: 270)   // maxX == skarm.maxX
    let r = omramat(fonster: vid, fran: .ingen, till: kant, skarm: skarm)
    check(r.maxX <= skarm.maxX, "omramat: fönster vid högerkanten flyttas in (maxX)")
    check(r.minX >= skarm.minX && r.minY >= skarm.minY && r.maxY <= skarm.maxY, "omramat: fönstret ryms på skärmen")
    let hogt = NSRect(x: 100, y: 530, width: 480, height: 270)   // maxY == skarm.maxY
    let r2 = omramat(fonster: hogt, fran: .ingen, till: kant, skarm: skarm)
    check(r2.maxY <= skarm.maxY, "omramat: fönster vid övre kanten flyttas in (maxY)")
}

func testZoner() {
    let f = fonsterstorlek(video: NSSize(width: 480, height: 270), kant: kant)   // 520x324, video x 20..500, y 34..304
    check(zon(punkt: NSPoint(x: 3, y: 160), fonster: f, kant: kant) == .storlek, "zon: nära fönsterkanten är storlek")
    check(zon(punkt: NSPoint(x: 260, y: 200), fonster: f, kant: kant) == .draEllerKlick, "zon: mitt i videon är dra eller klick")
    check(zon(punkt: NSPoint(x: 260, y: 60), fonster: f, kant: kant) == .youtube, "zon: videons nedersta 60 pt är youtube")
    check(zon(punkt: NSPoint(x: 260, y: 315), fonster: f, kant: kant) == .ram, "zon: kanten utanför videon är ram")
    check(zon(punkt: NSPoint(x: 12, y: 160), fonster: f, kant: kant) == .ram, "zon: vänsterkanten utanför videon är ram")
    check(zon(punkt: NSPoint(x: 260, y: 5), fonster: f, kant: kant) == .storlek, "zon: storlek går före ram och youtube")
    check(zon(punkt: NSPoint(x: 260, y: 20), fonster: f, kant: kant) == .ram, "zon: nedre kanten under videon är ram")
    check(zon(punkt: NSPoint(x: 30, y: 40), fonster: f, kant: kant) == .youtube, "zon: youtube går före dra i videons nederdel")
}

func testVisarFigurer() {
    check(visarFigurer(video: NSSize(width: 427, height: 240)), "visarFigurer: 427x240 är true")
    check(!visarFigurer(video: NSSize(width: 426, height: 239)), "visarFigurer: 426x239 är false")
    check(!visarFigurer(video: NSSize(width: 239, height: 500)), "visarFigurer: smal stående under 240 är false")
}

// MARK: - Överhäng: fönstret är större än höljet med en osynlig marginal

private let marginal = RamKant(topp: 10, vanster: 10, botten: 30, hoger: 10)

func testHoljesYtaOchZonMedMarginal() {
    // Höljet runt 480x270 med `kant` är 520x324. Fönstret har marginalen runt om: 540x364.
    let f = fonsterstorlek(video: NSSize(width: 480, height: 270), kant: kant + marginal)
    check(f == NSSize(width: 540, height: 364), "fonsterstorlek: video + kant + marginal (\(f))")
    let h = holjesYta(fonster: f, marginal: marginal)
    check(h == NSRect(x: 10, y: 30, width: 520, height: 324), "holjesYta: fönstret utan marginalen (\(h))")
    check(holjesYta(fonster: f, marginal: .ingen) == NSRect(origin: .zero, size: f), "holjesYta: utan marginal är höljet hela fönstret")
    check(zon(punkt: NSPoint(x: 5, y: 100), fonster: f, kant: kant, marginal: marginal) == .utanfor, "zon: i marginalen är utanför")
    check(zon(punkt: NSPoint(x: 270, y: 362), fonster: f, kant: kant, marginal: marginal) == .utanfor, "zon: ovanför höljet är utanför")
    check(zon(punkt: NSPoint(x: 12, y: 100), fonster: f, kant: kant, marginal: marginal) == .storlek, "zon: höljets yttersta 8 pt är storlek")
    check(zon(punkt: NSPoint(x: 25, y: 200), fonster: f, kant: kant, marginal: marginal) == .ram, "zon: i höljets kant är ram")
    check(zon(punkt: NSPoint(x: 270, y: 70), fonster: f, kant: kant, marginal: marginal) == .youtube, "zon: videons nedersta 60 pt räknas från höljet")
    check(zon(punkt: NSPoint(x: 270, y: 250), fonster: f, kant: kant, marginal: marginal) == .draEllerKlick, "zon: mitt i videon är dra eller klick")
    // Utan marginal är zonerna desamma som förut.
    let g = fonsterstorlek(video: NSSize(width: 480, height: 270), kant: kant)
    for p in [NSPoint(x: 3, y: 160), NSPoint(x: 260, y: 200), NSPoint(x: 260, y: 60), NSPoint(x: 12, y: 160)] {
        check(zon(punkt: p, fonster: g, kant: kant, marginal: .ingen) == zon(punkt: p, fonster: g, kant: kant),
              "zon: utan marginal samma zon som förut vid \(p)")
    }
}

func testOmramatMedMarginal() {
    // Höljet hålls på skärmen. Marginalen får gå utanför.
    let skarm = NSRect(x: 0, y: 0, width: 1000, height: 800)
    let vid = NSRect(x: 520, y: 100, width: 480, height: 270)
    let r = omramat(fonster: vid, fran: .ingen, till: kant + marginal, skarm: skarm, marginal: marginal)
    check(r.size == NSSize(width: 540, height: 364), "omramat: fönstret får kant och marginal (\(r.size))")
    check(r.maxX - marginal.hoger == skarm.maxX, "omramat: höljets högerkant hamnar vid skärmens kant (\(r))")
    check(r.maxX > skarm.maxX, "omramat: marginalen får gå utanför skärmen")
    let lagt = NSRect(x: 300, y: 0, width: 480, height: 270)
    let r2 = omramat(fonster: lagt, fran: .ingen, till: kant + marginal, skarm: skarm, marginal: marginal)
    check(r2.minY + marginal.botten == skarm.minY && r2.minY < skarm.minY, "omramat: höljets underkant vid skärmens underkant (\(r2))")
}

func testDragKanter() {
    let h = NSRect(x: 10, y: 30, width: 520, height: 324)
    check(dragKanter(punkt: NSPoint(x: 12, y: 100), holje: h) == DragKanter(vanster: true, hoger: false, topp: false, botten: false),
          "dragKanter: vänsterkanten")
    check(dragKanter(punkt: NSPoint(x: 528, y: 350), holje: h) == DragKanter(vanster: false, hoger: true, topp: true, botten: false),
          "dragKanter: övre högra hörnet")
    check(dragKanter(punkt: NSPoint(x: 300, y: 33), holje: h) == DragKanter(vanster: false, hoger: false, topp: false, botten: true),
          "dragKanter: underkanten")
    check(dragKanter(punkt: NSPoint(x: 300, y: 200), holje: h) == DragKanter(vanster: false, hoger: false, topp: false, botten: false),
          "dragKanter: mitt i höljet ingen kant")
}

func testDragenRam() {
    let start = NSRect(x: 100, y: 100, width: 540, height: 364)
    let v = DragKanter(vanster: true, hoger: false, topp: false, botten: false)
    check(dragenRam(start: start, kanter: v, dx: -40, dy: 0) { $0 } == NSRect(x: 60, y: 100, width: 580, height: 364),
          "dragenRam: vänsterkanten utåt, högerkanten står still")
    let b = DragKanter(vanster: false, hoger: false, topp: false, botten: true)
    check(dragenRam(start: start, kanter: b, dx: 0, dy: -20) { $0 } == NSRect(x: 100, y: 80, width: 540, height: 384),
          "dragenRam: underkanten nedåt, överkanten står still")
    let t = DragKanter(vanster: false, hoger: false, topp: true, botten: false)
    check(dragenRam(start: start, kanter: t, dx: 0, dy: 20) { $0 } == NSRect(x: 100, y: 100, width: 540, height: 384),
          "dragenRam: överkanten uppåt, underkanten står still")
    // Med låsta proportioner ändras höjden också. Då står överkanten still.
    let h = DragKanter(vanster: false, hoger: true, topp: false, botten: false)
    check(dragenRam(start: start, kanter: h, dx: 60, dy: 0) { NSSize(width: $0.width, height: $0.width / 2) }
          == NSRect(x: 100, y: 164, width: 600, height: 300), "dragenRam: höger med proportion, överkanten står still")
}

/// Testet prövar bara fönstrets flaggor. Att rutan utan häftstift inte syns över en annan apps helskärm
/// har Johan provat för hand 2026-11-06. Med häftstiftet syns den där ändå, och det får vara så.
func testFonsterbeteende() {
    let overst = fonsterbeteende(overst: true), vanligt = fonsterbeteende(overst: false)
    check(!overst.contains(.fullScreenAuxiliary), "fonsterbeteende: överst har inte flaggan fullScreenAuxiliary")
    check(!vanligt.contains(.fullScreenAuxiliary), "fonsterbeteende: vanligt fönster har inte flaggan fullScreenAuxiliary")
    check(overst.contains(.canJoinAllSpaces), "fonsterbeteende: överst följer med mellan skrivborden")
    check(!vanligt.contains(.canJoinAllSpaces), "fonsterbeteende: vanligt fönster stannar på sitt skrivbord")
}

/// Samlingen ligger bredvid videons synliga ram, på den sida där den får plats, och alltid på skärmen.
func testSamlingsruta() {
    let skarm = NSRect(x: 0, y: 25, width: 1920, height: 1055)

    // Plats på båda sidor: höger, lika hög som videon, överkanterna i linje.
    let mitten = NSRect(x: 600, y: 300, width: 640, height: 360)
    let r = samlingsruta(video: mitten, skarm: skarm)
    check(r.minX > mitten.maxX, "samlingsruta: plats på båda sidor ger högersidan")
    check(r.height == 360 && r.maxY == mitten.maxY, "samlingsruta: samma höjd som videon och överkanterna i linje")
    check(r.width == 420, "samlingsruta: bredden är 420")
    check(!r.intersects(mitten), "samlingsruta: täcker inte videon")

    // Ingen plats till höger: vänster.
    let hoger = NSRect(x: 1300, y: 300, width: 600, height: 400)
    let v = samlingsruta(video: hoger, skarm: skarm)
    check(v.maxX < hoger.minX, "samlingsruta: utan plats till höger hamnar rutan till vänster")
    check(!v.intersects(hoger), "samlingsruta: täcker inte videon på vänstersidan")

    // Videon når nästan hela skärmens bredd: den sida som har mest plats, och rutan stannar på skärmen.
    let bred = NSRect(x: 300, y: 300, width: 1500, height: 400)
    let b = samlingsruta(video: bred, skarm: skarm)
    check(b.minX == skarm.minX, "samlingsruta: får den inte plats går den till sidan med mest plats, inom skärmen")
    let bredHoger = NSRect(x: 100, y: 300, width: 1500, height: 400)
    let bh = samlingsruta(video: bredHoger, skarm: skarm)
    check(bh.maxX == skarm.maxX, "samlingsruta: mest plats till höger ger högerkanten, inom skärmen")

    // Liten video: minsta höjden gäller.
    let liten = NSRect(x: 600, y: 500, width: 300, height: 170)
    let l = samlingsruta(video: liten, skarm: skarm)
    check(l.height == 320, "samlingsruta: minsta höjden är 320")
    check(l.maxY == liten.maxY, "samlingsruta: den högre rutan hänger från videons överkant")

    // Liten video längst ner: rutan flyttas upp, så att den inte hamnar under skärmen.
    let nere = NSRect(x: 600, y: 25, width: 300, height: 170)
    check(samlingsruta(video: nere, skarm: skarm).minY == skarm.minY, "samlingsruta: stannar inom skärmens underkant")

    // Video som går utanför skärmen och är högre än skärmen.
    let hog = NSRect(x: 600, y: -200, width: 500, height: 1600)
    let h = samlingsruta(video: hog, skarm: skarm)
    check(h.height == skarm.height && skarm.contains(h), "samlingsruta: högre video än skärmen ger en ruta inom skärmen")
    let utanfor = NSRect(x: 2500, y: 2000, width: 480, height: 270)
    check(skarm.contains(samlingsruta(video: utanfor, skarm: skarm)), "samlingsruta: video utanför skärmen ger ändå en ruta på skärmen")

    // Skärm som inte börjar i origo (en andra skärm till vänster).
    let andra = NSRect(x: -1440, y: 0, width: 1440, height: 900)
    let a = samlingsruta(video: NSRect(x: -1000, y: 200, width: 480, height: 270), skarm: andra)
    check(andra.contains(a) && a.minX > -520, "samlingsruta: fungerar på en skärm med negativa koordinater")

    // Liten skärm: rutan blir aldrig bredare än skärmen.
    let smal = NSRect(x: 0, y: 0, width: 400, height: 300)
    check(smal.contains(samlingsruta(video: NSRect(x: 50, y: 50, width: 200, height: 100), skarm: smal)),
          "samlingsruta: smalare skärm än rutan ger en ruta inom skärmen")
}

/// Listen ska stå kvar när musen går från videon till samlingen, även över glipan mellan dem.
func testHovringsyta() {
    let holje = NSRect(x: 100, y: 100, width: 480, height: 270)
    let lista = NSRect(x: 100, y: 374, width: 480, height: 34)
    let utan = hovringsyta(holje: holje, lista: lista, samling: nil)
    check(utan == NSRect(x: 100, y: 100, width: 480, height: 308), "hovringsyta: utan samling är ytan videon och listen")
    let samling = NSRect(x: 584, y: 100, width: 420, height: 270)
    let med = hovringsyta(holje: holje, lista: lista, samling: samling)
    check(med.contains(NSPoint(x: 800, y: 200)), "hovringsyta: musen i samlingen räknas")
    check(med.contains(NSPoint(x: 582, y: 200)), "hovringsyta: glipan mellan videon och samlingen räknas")
    check(!med.contains(NSPoint(x: 1100, y: 200)), "hovringsyta: musen utanför samlingen räknas inte")
}
