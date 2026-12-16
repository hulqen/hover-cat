// Ramarna runt videon: motiven, bildpaketen i ramar/<motiv>/ram.json och reglerna för figurerna.
// Ren logik utan gränssnitt, så att testerna kan kompilera filen.

import Foundation
import AppKit

/// Ramens motiv. rawValue sparas i UserDefaults under nyckeln `ram` och är mappnamnet i ramar/.
enum RamMotiv: String, CaseIterable {
    case ingen, tv, fonster, djungel, katter, jul, vinter

    /// Namnet som visas i gränssnittet.
    var namn: String {
        switch self {
        case .ingen: return "Ingen ram"
        case .tv: return "Tv-apparat"
        case .fonster: return "Fönster med krukväxter"
        case .djungel: return "Djungel"
        case .katter: return "Katter"
        case .jul: return "Art deco-jul"
        case .vinter: return "Jul i salongen"
        }
    }

    /// Motivet som är valt i UserDefaults (`ingen` om nyckeln saknas eller är okänd).
    static var sparat: RamMotiv {
        RamMotiv(rawValue: UserDefaults.standard.string(forKey: "ram") ?? "") ?? .ingen
    }
}

/// En figur (katt, blad, krukväxt) som sitter fast vid en kant av videon och får sticka in en bit över den.
///
/// - `ankare`: `topp-vanster`, `topp`, `topp-hoger`, `vanster`, `hoger`, `botten-vanster`, `botten` eller `botten-hoger`.
///   Hörnankarna sitter på över- eller underkanten, intill hörnet.
/// - `bredd`: figurens längd längs kanten den sitter på, som andel av videons kortsida.
///   Det är bredden för figurer i topp och botten och höjden för figurer vid sidorna.
///   Längden hålls mellan `minBredd` och `maxBredd` punkter. Bildens andra mått följer bildens proportioner.
/// - `x`: läget längs över- eller underkanten, som andel av videons bredd. Vid `…-vanster` är det avståndet
///   från videons vänsterkant till figurens vänsterkant, vid `…-hoger` från högerkanten till figurens högerkant,
///   och vid `topp`/`botten` förskjutningen av figurens mitt från videons mitt (positivt åt höger).
/// - `y`: läget längs en sidokant (`vanster`, `hoger`), som andel av videons höjd: förskjutningen av figurens
///   mitt från videons mitt (positivt nedåt). Används inte för figurer i topp och botten.
/// - `inskjut`: hur långt in i videon figuren når, som andel av videons kortsida. Djupet följer längden:
///   när längden stannar vid `minBredd` eller `maxBredd` stannar djupet också, så att figuren behåller sitt
///   läge mot ramen i alla storlekar och proportioner. Resten av bilden ligger ute i ramen.
///
/// - `ankare` kan också vara `vanster-topp` eller `hoger-topp`: en figur vid sidokanten vars överkant ligger
///   `y` från videons överkant (negativt uppåt, ut i ramen). Det passar en växt som hänger från ramens överstycke.
/// - `inskjut` får vara negativt: då ligger figurens inre kant utanför videon, i ramen eller marginalen.
/// - `enhet` (valfri): `kortsida` betyder att `x` och `y` räknas i videons kortsida (begränsad som längden,
///   se `minBredd` och `maxBredd`) i stället för i videons bredd och höjd. Då står figuren på samma ställe
///   mot ramen i liggande och stående rutor.
/// - `proportion` (valfri): bildens höjd / bredd. Behövs för att räkna ut hela figurens yta (`figurRam`).
///
/// Samma formler finns i web/ram.js (`figurYta`). Ändras den ena måste den andra ändras.
struct Figur: Codable {
    let bild: String
    let ankare: String
    let bredd: CGFloat
    let minBredd, maxBredd: CGFloat
    var x, y: CGFloat
    let inskjut: CGFloat
    var enhet: String? = nil
    var proportion: CGFloat? = nil
}

/// Ett bildpaket för en ram, läst från ramar/<motiv>/ram.json.
///
/// - `kant`: ramens bredd runt videon i punkter, vid `skala.kortsida` om `skala` finns (se `skaladKant`).
/// - `overlapp`: hur många punkter höljets inre kant ligger in över videon, så att ingen skarv syns.
/// - `holje`: bildfilen med höljet, som ritas med CSS `border-image` (9-slice).
/// - `slice`: var höljesbilden skärs, i bildens egna bildpunkter (CSS `border-image-slice`).
/// - `figurer`: figurerna, se `Figur`.
/// - `skala` (valfri): hur ramen växer med rutan, se `RamSkala`.
/// - `oppning` (valfri): hur långt det är från bildens ytterkant till öppningen för videon, i bildpunkter.
///   Används när `slice` är större än så, för att hörnens dekor (tv:ns rundade hörn, hyllans konsoler)
///   ska följa med i hörnbitarna. Bildens öppning hamnar då ändå `kant + overlapp` punkter in, se `holjesBildkant`.
/// - `overhang` (valfri): den osynliga marginalen runt höljet, i punkter vid `skala.kortsida` (växer som kanten).
///   Fönstret är så mycket större än höljet på varje sida, och figurer får sticka ut i marginalen.
/// - `utstick` (valfri): hur långt höljesbilden själv når ut i marginalen, utanför höljets kant, i punkter vid
///   `skala.kortsida`. Djungelns blad sticker ut utanför lianen. Höljets kant (för storleksändring och skärmen)
///   är lianen. `oppning` och `slice` räknas då från bildens ytterkant, inklusive utsticket.
struct RamPaket: Codable {
    let kant: RamKant
    let overlapp: CGFloat
    let holje: String
    let slice: RamKant
    let figurer: [Figur]
    var oppning: RamKant? = nil
    var skala: RamSkala? = nil
    var overhang: RamKant? = nil
    var utstick: RamKant? = nil
}

/// Hur ramen växer med rutan. `kant` i ram.json gäller när videons kortsida är `kortsida` punkter.
/// Vid andra storlekar multipliceras kanten med kortsidan / `kortsida`, men aldrig mindre än `minsta`
/// eller mer än `storsta` gånger. Figurernas längd följer redan kortsidan (`Figur.bredd`), så ramen
/// och figurerna växer ihop, som en bild som förstoras. Överlappet är alltid `overlapp` punkter.
struct RamSkala: Codable, Equatable {
    let kortsida: CGFloat
    let minsta: CGFloat
    let storsta: CGFloat
}

/// Ramens kant runt en video av en viss storlek, i hela punkter. Utan `skala` är kanten fast.
/// Samma formel finns i web/ram.js (`skaladKant`).
func skaladKant(_ p: RamPaket, video: NSSize) -> RamKant {
    skalad(p.kant, p, video: video)
}

/// Faktorn som ramen förstoras med vid en viss videostorlek (1 utan `skala`).
private func skalfaktor(_ p: RamPaket, video: NSSize) -> CGFloat {
    guard let s = p.skala, s.kortsida > 0 else { return 1 }
    return min(max(min(video.width, video.height) / s.kortsida, s.minsta), s.storsta)
}

private func skalad(_ k: RamKant, _ p: RamPaket, video: NSSize) -> RamKant {
    guard p.skala != nil else { return k }
    let faktor = skalfaktor(p, video: video)
    return RamKant(topp: (k.topp * faktor).rounded(), vanster: (k.vanster * faktor).rounded(),
                   botten: (k.botten * faktor).rounded(), hoger: (k.hoger * faktor).rounded())
}

/// Den osynliga marginalen runt höljet vid en viss videostorlek. Växer med samma faktor som kanten.
/// Samma formel finns i web/ram.js (`skaladRam`).
func skaladMarginal(_ p: RamPaket, video: NSSize) -> RamKant {
    guard let o = p.overhang else { return .ingen }
    return skalad(o, p, video: video)
}

/// Hur långt höljesbilden når ut i marginalen vid en viss videostorlek.
func skaladUtstick(_ p: RamPaket, video: NSSize) -> RamKant {
    guard let u = p.utstick else { return .ingen }
    return skalad(u, p, video: video)
}

/// Hela kanten runt videon i fönstret: ramens kant plus marginalen.
func ytterkant(_ p: RamPaket, video: NSSize) -> RamKant {
    skaladKant(p, video: video) + skaladMarginal(p, video: video)
}

/// Ramens kant och marginal i ett fönster av en viss storlek. Kanten beror på videon och videon på kanten.
/// Kanten bestäms helt av videons kortsida, så kortsidan söks: först en uppskattning i fyra steg från
/// ram.json:s kant, sedan den kortsida närmast uppskattningen där videon som blir över faktiskt har den
/// kortsidan. Med stor marginal (katterna) räcker inte stegen, eftersom avrundningen då kan hoppa
/// fram och tillbaka mellan två storlekar. Samma sökning finns i web/ram.js, så att sidan och appen får
/// samma kant.
private func skaladRam(_ p: RamPaket, fonster: NSSize) -> (kant: RamKant, marginal: RamKant) {
    func rest(_ k: RamKant, _ m: RamKant) -> NSSize {
        NSSize(width: fonster.width - k.vanster - k.hoger - m.vanster - m.hoger,
               height: fonster.height - k.topp - k.botten - m.topp - m.botten)
    }
    var k = p.kant
    var m = p.overhang ?? .ingen
    for _ in 0..<4 {
        let v = rest(k, m)
        k = skaladKant(p, video: v)
        m = skaladMarginal(p, video: v)
    }
    let uppskattad = rest(k, m)
    let s0 = min(uppskattad.width, uppskattad.height).rounded()
    for d in 0...60 {
        for s in d == 0 ? [s0] : [s0 + CGFloat(d), s0 - CGFloat(d)] where s > 0 {
            let prov = NSSize(width: s, height: s)
            let pk = skaladKant(p, video: prov), pm = skaladMarginal(p, video: prov)
            let v = rest(pk, pm)
            if min(v.width, v.height).rounded() == s { return (pk, pm) }
        }
    }
    return (k, m)
}

/// Ramens kant (utan marginalen) i ett fönster av en viss storlek.
func skaladKant(_ p: RamPaket, fonster: NSSize) -> RamKant { skaladRam(p, fonster: fonster).kant }

/// Den osynliga marginalen i ett fönster av en viss storlek.
func skaladMarginal(_ p: RamPaket, fonster: NSSize) -> RamKant { skaladRam(p, fonster: fonster).marginal }

/// Hela kanten runt videon (kant plus marginal) i ett fönster av en viss storlek.
func ytterkant(_ p: RamPaket, fonster: NSSize) -> RamKant {
    let r = skaladRam(p, fonster: fonster)
    return r.kant + r.marginal
}

/// Fönsterstorlek när kanten beror på storleken. `storlek` räknar fram fönstret för en given kant
/// (till exempel `anpassadStorlek` eller `dragenStorlek`). Kanten är hela kanten runt videon, alltså
/// ramens kant plus marginalen (`ytterkant`). Den tas först för det föreslagna fönstret och sedan en gång
/// till för resultatet, så att kanten och storleken stämmer med varandra.
func storlekMedSkaladRam(_ p: RamPaket, foreslagen: NSSize, _ storlek: (RamKant) -> NSSize) -> NSSize {
    let forsta = storlek(ytterkant(p, fonster: foreslagen))
    return storlek(ytterkant(p, fonster: forsta))
}

/// Höljesbildens kant på skärmen i hela punkter (CSS `border-image-width`). Utan `oppning` är den
/// `kant + overlapp`. Med `oppning` skalas `slice` så att bildens öppning hamnar `kant + overlapp` in.
/// Samma formel finns i web/ram.js (`bildkant`).
/// `kant` är den kant som gäller just nu (`skaladKant`). Utan den används ram.json:s kant.
/// Med `utstick` når bilden så långt ut i marginalen, och bildkanten blir `kant + overlapp + utstick`.
/// `utstick` är det skalade utsticket (`skaladUtstick`). Utan det används ram.json:s utstick.
func holjesBildkant(_ p: RamPaket, kant: RamKant? = nil, utstick: RamKant? = nil) -> RamKant {
    let k = kant ?? p.kant
    let u = utstick ?? p.utstick ?? .ingen
    func sida(_ k: CGFloat, _ u: CGFloat, _ s: CGFloat, _ o: CGFloat?) -> CGFloat {
        let bredd = k.rounded() + p.overlapp.rounded() + u.rounded()
        guard let o, o > 0 else { return bredd }
        return (bredd * s.rounded() / o).rounded()
    }
    return RamKant(topp: sida(k.topp, u.topp, p.slice.topp, p.oppning?.topp),
                   vanster: sida(k.vanster, u.vanster, p.slice.vanster, p.oppning?.vanster),
                   botten: sida(k.botten, u.botten, p.slice.botten, p.oppning?.botten),
                   hoger: sida(k.hoger, u.hoger, p.slice.hoger, p.oppning?.hoger))
}

/// Läser ram.json för ett motiv. `rot` är mappen som innehåller en undermapp per motiv. Ger nil för `.ingen`.
func laddaRam(_ m: RamMotiv, rot: URL) throws -> RamPaket? {
    guard m != .ingen else { return nil }
    let fil = rot.appendingPathComponent(m.rawValue).appendingPathComponent("ram.json")
    return try JSONDecoder().decode(RamPaket.self, from: Data(contentsOf: fil))
}

private let maxInskjutUppifran: CGFloat = 0.12
private let maxInskjutFranSidan: CGFloat = 0.10
private let friYtaNederst: CGFloat = 60
private let friYtaHornet: CGFloat = 60

/// Den del av figuren som ligger över videon, i videons koordinater med origo uppe till vänster
/// (y växer nedåt, som i webbsidan). Ger nil för ett okänt ankare. Alla mått är hela punkter.
func figurYta(_ f: Figur, video: NSSize) -> NSRect? {
    let vb = video.width, vh = video.height
    let kortsida = min(vb, vh)
    let langd = min(max(f.bredd * kortsida, f.minBredd), f.maxBredd).rounded()
    // Kortsidan begränsad som längden: den enhet som djupet (och x, y med enhet "kortsida") räknas i.
    let enhet = f.bredd > 0 ? langd / f.bredd : kortsida
    // Djupet är inskjut × kortsidan, skalat som längden (som alltså kan ha stannat vid en gräns).
    let djup = (f.inskjut * enhet).rounded()
    let iKortsidor = f.enhet == "kortsida"
    let ex = iKortsidor ? enhet : vb
    let ey = iKortsidor ? enhet : vh
    switch f.ankare {
    case "topp-vanster", "topp", "topp-hoger", "botten-vanster", "botten", "botten-hoger":
        let x: CGFloat
        if f.ankare.hasSuffix("-vanster") {
            x = (f.x * ex).rounded()
        } else if f.ankare.hasSuffix("-hoger") {
            x = vb - (f.x * ex).rounded() - langd
        } else {
            x = (vb / 2 + f.x * ex - langd / 2).rounded()
        }
        let y = f.ankare.hasPrefix("topp") ? 0 : vh - djup
        return NSRect(x: x, y: y, width: langd, height: djup)
    case "vanster", "hoger", "vanster-topp", "hoger-topp":
        let y = f.ankare.hasSuffix("-topp") ? (f.y * ey).rounded() : (vh / 2 + f.y * ey - langd / 2).rounded()
        let x = f.ankare.hasPrefix("vanster") ? 0 : vb - djup
        return NSRect(x: x, y: y, width: djup, height: langd)
    default:
        return nil
    }
}

/// Hela figurens yta i videons koordinater (origo uppe till vänster), inklusive delarna i ramen och
/// marginalen. Kräver `proportion`. Utan den ges delen över videon (`figurYta`).
func figurRam(_ f: Figur, video: NSSize) -> NSRect? {
    guard let y = figurYta(f, video: video) else { return nil }
    guard let p = f.proportion, p > 0 else { return y }
    if f.ankare.hasPrefix("topp") || f.ankare.hasPrefix("botten") {
        let h = (y.width * p).rounded()
        let top = f.ankare.hasPrefix("topp") ? y.height - h : y.minY
        return NSRect(x: y.minX, y: top, width: y.width, height: h)
    }
    let b = (y.height / p).rounded()
    let left = f.ankare.hasPrefix("vanster") ? y.width - b : y.minX
    return NSRect(x: left, y: y.minY, width: b, height: y.height)
}

/// Prövar figurerna mot reglerna vid en viss videostorlek. Tom lista betyder att allt är tillåtet.
/// Figurer som inte visas (kortsidan under 240) kan inte bryta mot reglerna.
/// Reglerna gäller bara den del av figuren som ligger över videon. Delarna i ramen och i den osynliga
/// marginalen (överhänget) är fria, till exempel en svans som hänger ut under ramen.
func kontrolleraFigurer(_ p: RamPaket, video: NSSize) -> [String] {
    guard visarFigurer(video: video) else { return [] }
    let nederst = NSRect(x: 0, y: video.height - friYtaNederst, width: video.width, height: friYtaNederst)
    let hornet = NSRect(x: video.width - friYtaHornet, y: 0, width: friYtaHornet, height: friYtaHornet)
    var fel: [String] = []
    for f in p.figurer {
        guard let yta = figurYta(f, video: video) else {
            fel.append("\(f.bild): okänt ankare \(f.ankare)")
            continue
        }
        let franSidan = f.ankare.hasPrefix("vanster") || f.ankare.hasPrefix("hoger")
        if f.ankare.hasPrefix("topp") && f.inskjut > maxInskjutUppifran {
            fel.append("\(f.bild): sticker in \(f.inskjut) uppifrån, högst \(maxInskjutUppifran) är tillåtet")
        }
        if franSidan && f.inskjut > maxInskjutFranSidan {
            fel.append("\(f.bild): sticker in \(f.inskjut) från sidan, högst \(maxInskjutFranSidan) är tillåtet")
        }
        // minBredd kan göra figuren, och därmed djupet, större än inskjut × kortsidan. Pröva det verkliga djupet.
        if f.ankare.hasPrefix("topp") && yta.height > (maxInskjutUppifran * video.height).rounded() {
            fel.append("\(f.bild): når \(Int(yta.height)) punkter in uppifrån, mer än 12 % av höjden")
        }
        if franSidan && yta.width > (maxInskjutFranSidan * video.width).rounded() {
            fel.append("\(f.bild): når \(Int(yta.width)) punkter in från sidan, mer än 10 % av bredden")
        }
        // Bara delen över videon räknas. Delar utanför (i ramen och marginalen) är fria.
        let del = yta.standardized.intersection(NSRect(origin: .zero, size: video))
        let iVideon = !del.isNull && del.width > 0 && del.height > 0
        if iVideon && del.intersects(nederst) {
            fel.append("\(f.bild): täcker de nedersta \(Int(friYtaNederst)) punkterna")
        }
        if iVideon && del.intersects(hornet) {
            fel.append("\(f.bild): täcker ytan \(Int(friYtaHornet))×\(Int(friYtaHornet)) i övre högra hörnet")
        }
    }
    return fel
}

// MARK: - Fönstret med ram

/// Fönsterstorlek medan användaren drar i fönstret med en ram vald. Med låsta proportioner
/// styr i `anpassadStorlek` bredden för liggande video och höjden för stående. Har användaren
/// i stället dragit mest i den andra riktningen (t.ex. bara i underkanten på en liggande video),
/// räknas förslaget först om efter den riktningen, så att alla kanter och hörn ändrar storleken.
func dragenStorlek(foreslagen: NSSize, nuvarande: NSSize, proportion: NSSize?, kant: RamKant) -> NSSize {
    var f = foreslagen
    if let p = proportion, p.width > 0, p.height > 0 {
        let kantB = kant.vanster + kant.hoger
        let kantH = kant.topp + kant.botten
        let db = abs(foreslagen.width - nuvarande.width)
        let dh = abs(foreslagen.height - nuvarande.height)
        if p.width >= p.height && dh > db {
            f.width = (foreslagen.height - kantH) * p.width / p.height + kantB
        } else if p.width < p.height && db > dh {
            f.height = (foreslagen.width - kantB) * p.height / p.width + kantH
        }
    }
    return anpassadStorlek(foreslagen: f, proportion: proportion, kant: kant)
}

/// Fönstrets läge när ramen byts. Videon behåller storlek och mittpunkt (`omramat`).
/// Bara om videons kortsida då är under 160 med en ram växer videon till minimimåttet,
/// kring samma mittpunkt. Fönstret hålls på skärmen.
/// `fran` och `till` är hela kanten runt videon (kant plus marginal). `marginal` är den nya ramens marginal:
/// höljet hålls på skärmen, men marginalen får gå utanför.
func ramfonster(fonster: NSRect, fran: RamKant, till: RamKant, skarm: NSRect, proportion: NSSize?,
                marginal: RamKant = .ingen) -> NSRect {
    let r = omramat(fonster: fonster, fran: fran, till: till, skarm: skarm, marginal: marginal)
    let v = videoyta(fonster: r.size, kant: till)
    guard till != .ingen, min(v.width, v.height) < 160 else { return r }
    let s = anpassadStorlek(foreslagen: r.size, proportion: proportion, kant: till)
    let nv = videoyta(fonster: s, kant: till)
    let ny = NSRect(x: r.minX + v.midX - nv.midX, y: r.minY + v.midY - nv.midY, width: s.width, height: s.height)
    return omramat(fonster: ny, fran: till, till: till, skarm: skarm, marginal: marginal)
}
