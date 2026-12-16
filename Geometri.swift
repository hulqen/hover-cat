// Geometrin för ramen runt videon. Ren logik utan gränssnitt, så att testerna kan kompilera filen.
// Fönsterkoordinater har origo nere till vänster (som i AppKit).

import Foundation
import AppKit

/// Ramens tjocklek runt videon på varje sida, i punkter.
struct RamKant: Equatable, Codable {
    var topp: CGFloat
    var vanster: CGFloat
    var botten: CGFloat
    var hoger: CGFloat

    static let ingen = RamKant(topp: 0, vanster: 0, botten: 0, hoger: 0)

    /// Två kanter lagda utanpå varandra, till exempel ramens kant och den osynliga marginalen.
    static func + (a: RamKant, b: RamKant) -> RamKant {
        RamKant(topp: a.topp + b.topp, vanster: a.vanster + b.vanster, botten: a.botten + b.botten, hoger: a.hoger + b.hoger)
    }
}

/// Vad en punkt i fönstret hör till. Ordningen i `zon` avgör vid överlapp.
/// `utanfor` är den osynliga marginalen runt höljet, där klick ska gå igenom till fönstret bakom.
enum Zon { case storlek, youtube, draEllerKlick, ram, utanfor }

private let storleksZon: CGFloat = 8
private let youtubeZon: CGFloat = 60
private let minKortsidaMedRam: CGFloat = 160
private let minFonsterUtanRam: CGFloat = 100
/// Inte privat: appen skickar värdet till ram.js, så att talet bara finns här.
let minKortsidaForFigurer: CGFloat = 240

/// Fönstrets storlek för en given videostorlek.
func fonsterstorlek(video: NSSize, kant: RamKant) -> NSSize {
    NSSize(width: video.width + kant.vanster + kant.hoger,
           height: video.height + kant.topp + kant.botten)
}

/// Videons yta inuti fönstret (omvändning av `fonsterstorlek`).
func videoyta(fonster: NSSize, kant: RamKant) -> NSRect {
    NSRect(x: kant.vanster, y: kant.botten,
           width: fonster.width - kant.vanster - kant.hoger,
           height: fonster.height - kant.topp - kant.botten)
}

/// Fönsterstorlek efter att användaren dragit i fönstret. Videoytan följer proportionen:
/// liggande video behåller bredden, stående behåller höjden. Utan proportion (olåst)
/// tillämpas bara minimimåtten. Alla mått blir hela punkter.
func anpassadStorlek(foreslagen: NSSize, proportion: NSSize?, kant: RamKant) -> NSSize {
    let harRam = kant != .ingen
    let kantB = kant.vanster + kant.hoger
    let kantH = kant.topp + kant.botten
    var vb = (foreslagen.width - kantB).rounded()
    var vh = (foreslagen.height - kantH).rounded()

    if let p = proportion, p.width > 0, p.height > 0 {
        if p.width >= p.height {
            vh = (vb * p.height / p.width).rounded()
        } else {
            vb = (vh * p.width / p.height).rounded()
        }
        // Skala upp till minimimåttet och behåll proportionen.
        let minKort: CGFloat = harRam ? minKortsidaMedRam : minFonsterUtanRam
        let minVideoB = harRam ? minKort : max(minKort - kantB, 0)
        let minVideoH = harRam ? minKort : max(minKort - kantH, 0)
        let faktor = max(minVideoB / max(vb, 1), minVideoH / max(vh, 1), 1)
        if faktor > 1 {
            // Uppskalningen utgår från kortsidan, så att den hamnar på minimum.
            if p.width >= p.height {
                vh = (vh * faktor).rounded(.up)
                vb = (vh * p.width / p.height).rounded()
            } else {
                vb = (vb * faktor).rounded(.up)
                vh = (vb * p.height / p.width).rounded()
            }
        }
    } else if harRam {
        vb = max(vb, minKortsidaMedRam)
        vh = max(vh, minKortsidaMedRam)
    }

    var fb = vb + kantB
    var fh = vh + kantH
    if !harRam {
        fb = max(fb, minFonsterUtanRam)
        fh = max(fh, minFonsterUtanRam)
    }
    return NSSize(width: fb.rounded(), height: fh.rounded())
}

/// Fönstrets nya läge när ramen byts: videon behåller storlek och mittpunkt,
/// och höljet hålls inom skärmen. `fran` och `till` är hela kanten runt videon (ramens kant plus
/// marginalen). `marginal` är den nya ramens osynliga marginal, som får gå utanför skärmen.
func omramat(fonster: NSRect, fran: RamKant, till: RamKant, skarm: NSRect, marginal: RamKant = .ingen) -> NSRect {
    let gammalVideo = videoyta(fonster: fonster.size, kant: fran)
    let mitt = NSPoint(x: fonster.minX + gammalVideo.midX, y: fonster.minY + gammalVideo.midY)
    let storlek = fonsterstorlek(video: gammalVideo.size, kant: till)
    let nyVideo = videoyta(fonster: storlek, kant: till)
    var x = (mitt.x - nyVideo.midX).rounded()
    var y = (mitt.y - nyVideo.midY).rounded()
    x = max(min(x, skarm.maxX - storlek.width + marginal.hoger), skarm.minX - marginal.vanster)
    y = max(min(y, skarm.maxY - storlek.height + marginal.topp), skarm.minY - marginal.botten)
    return NSRect(x: x, y: y, width: storlek.width, height: storlek.height)
}

/// Figurerna visas bara när videons kortsida är minst 240 punkter.
func visarFigurer(video: NSSize) -> Bool {
    min(video.width, video.height) >= minKortsidaForFigurer
}

/// Vilken zon en punkt i fönstret ligger i. Storlek går före YouTube, YouTube före dra/klick.
func zon(punkt: NSPoint, fonster: NSSize, kant: RamKant) -> Zon {
    if punkt.x < storleksZon || punkt.y < storleksZon
        || punkt.x > fonster.width - storleksZon || punkt.y > fonster.height - storleksZon {
        return .storlek
    }
    let video = videoyta(fonster: fonster, kant: kant)
    guard video.contains(punkt) else { return .ram }
    if punkt.y < video.minY + youtubeZon { return .youtube }
    return .draEllerKlick
}

// MARK: - Överhäng

/// Ytan som höljet täcker: fönstret utan den osynliga marginalen, i fönstrets koordinater.
func holjesYta(fonster: NSSize, marginal: RamKant) -> NSRect {
    NSRect(x: marginal.vanster, y: marginal.botten,
           width: fonster.width - marginal.vanster - marginal.hoger,
           height: fonster.height - marginal.topp - marginal.botten)
}

/// Som `zon(punkt:fonster:kant:)`, men i ett fönster med en osynlig marginal runt höljet.
/// `kant` är ramens kant (utan marginalen). Zonerna räknas från höljet, och marginalen är `utanfor`.
func zon(punkt: NSPoint, fonster: NSSize, kant: RamKant, marginal: RamKant) -> Zon {
    let h = holjesYta(fonster: fonster, marginal: marginal)
    guard h.contains(punkt) else { return .utanfor }
    return zon(punkt: NSPoint(x: punkt.x - h.minX, y: punkt.y - h.minY), fonster: h.size, kant: kant)
}

/// Vilka av höljets kanter en punkt ligger vid (inom de yttersta 8 punkterna). Ett hörn ger två kanter.
struct DragKanter: Equatable {
    var vanster, hoger, topp, botten: Bool
}

/// `holje` är höljets yta i fönstrets koordinater (origo nere till vänster).
func dragKanter(punkt: NSPoint, holje: NSRect) -> DragKanter {
    DragKanter(vanster: punkt.x < holje.minX + storleksZon, hoger: punkt.x > holje.maxX - storleksZon,
               topp: punkt.y > holje.maxY - storleksZon, botten: punkt.y < holje.minY + storleksZon)
}

/// Fönstrets läge och storlek när användaren drar i höljets kant `dx`, `dy` punkter (skärmkoordinater,
/// y uppåt) från läget `start`. `storlek` rättar den föreslagna storleken (proportioner och minimimått).
/// Kanten mitt emot den man drar i står still. Drar man bara i en sidokant står överkanten still.
func dragenRam(start: NSRect, kanter: DragKanter, dx: CGFloat, dy: CGFloat, storlek: (NSSize) -> NSSize) -> NSRect {
    var b = start.width, h = start.height
    if kanter.vanster { b -= dx } else if kanter.hoger { b += dx }
    if kanter.topp { h += dy } else if kanter.botten { h -= dy }
    let s = storlek(NSSize(width: b, height: h))
    let x = kanter.vanster ? start.maxX - s.width : start.minX
    let y = kanter.topp ? start.minY : start.maxY - s.height
    return NSRect(x: x, y: y, width: s.width, height: s.height)
}

// MARK: - Samlingen bredvid videon

private let samlingsBredd: CGFloat = 420
private let samlingsMinHojd: CGFloat = 320
private let samlingsGlipa: CGFloat = 4

/// Samlingsrutans läge på skärmen. `video` är videons synliga ram (höljet, utan den osynliga marginalen).
/// Rutan ligger till höger om den får plats där, annars till vänster. Får den inte plats på någon sida
/// väljs sidan med mest plats, och då täcker rutan en del av videon. Rutan är lika hög som videon, minst
/// samlingsMinHojd, och överkanterna ligger i linje. Rutan hålls alltid inom skärmen.
func samlingsruta(video: NSRect, skarm: NSRect) -> NSRect {
    let bredd = min(samlingsBredd, skarm.width)
    let hojd = min(max(video.height, samlingsMinHojd), skarm.height)
    let platsHoger = skarm.maxX - video.maxX - samlingsGlipa
    let platsVanster = video.minX - skarm.minX - samlingsGlipa
    let tillHoger = platsHoger >= bredd || platsHoger >= platsVanster
    let x = tillHoger ? video.maxX + samlingsGlipa : video.minX - samlingsGlipa - bredd
    let y = video.maxY - hojd
    return NSRect(x: max(min(x, skarm.maxX - bredd), skarm.minX).rounded(),
                  y: max(min(y, skarm.maxY - hojd), skarm.minY).rounded(),
                  width: bredd, height: hojd)
}

/// Ytan där listen står kvar: videon, listen och en öppen samling, med glipan mellan dem.
func hovringsyta(holje: NSRect, lista: NSRect, samling: NSRect?) -> NSRect {
    let yta = NSUnionRect(holje, lista)
    return samling.map { NSUnionRect(yta, $0) } ?? yta
}

/// Hur fönstret beter sig mellan skrivbord och helskärm. Utan häftstift stannar rutan på sitt skrivbord
/// som ett vanligt fönster och syns inte över andra appars helskärm. Med häftstiftet följer den med mellan
/// skrivborden. Då syns den ändå över andra appars helskärm, trots att .fullScreenAuxiliary saknas (Johan
/// provade 2026-11-06 och godtog det): häftstiftet gör appen till en .accessory-app på flytande nivå.
func fonsterbeteende(overst: Bool) -> NSWindow.CollectionBehavior {
    overst ? [.canJoinAllSpaces] : [.managed]
}
