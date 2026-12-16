// Kontroller av det som kommer utifrån: meddelanden från webbsidan och YouTube-ramen, och id:n som
// skrivs in i sidans HTML. Ren logik utan gränssnitt, så att testerna kan kompilera filen.

import Foundation

private let idTecken = Set("ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789_-")

/// Ett YouTube-video-id: exakt elva tecken av A–Z, a–z, 0–9, _ och -.
/// Bara sådana id:n får skrivas in i sidans HTML (load i main.swift).
func arGiltigtVideoId(_ id: String) -> Bool {
    id.count == 11 && id.allSatisfy { idTecken.contains($0) }
}

/// Ett spellist-id: minst ett tecken, bara A–Z, a–z, 0–9, _ och -.
func arGiltigtListId(_ id: String) -> Bool {
    !id.isEmpty && id.count <= 200 && id.allSatisfy { idTecken.contains($0) }
}

/// Texten avkortad till högst max tecken.
func kortad(_ s: String, max: Int = 300) -> String {
    s.count > max ? String(s.prefix(max)) : s
}

/// Tolkar ett meddelande från spelarbryggan (web/spelare.js): {"id", "titel", "kanal"}.
/// Ger nil om meddelandet inte är ett objekt med ett giltigt video-id. Titel och kanal kortas till 300 tecken.
func tolkaSpelarmeddelande(_ text: String) -> (id: String, titel: String, kanal: String)? {
    guard let data = text.data(using: .utf8),
          let obj = (try? JSONSerialization.jsonObject(with: data, options: [.fragmentsAllowed])) as? [String: Any],
          let id = obj["id"] as? String, arGiltigtVideoId(id) else { return nil }
    return (id, kortad(obj["titel"] as? String ?? ""), kortad(obj["kanal"] as? String ?? ""))
}

/// Begränsar hur ofta videon laddas om efter att webbsidans process dött:
/// högst max gånger inom fonster sekunder. Därefter ger far() false tills den äldsta omladdningen är för gammal.
struct Omladdningsvakt {
    let max = 3
    let fonster: TimeInterval = 10
    private var tider: [Date] = []

    /// Får vi ladda om nu? Ett ja räknas som en omladdning.
    mutating func far(_ nu: Date = Date()) -> Bool {
        tider.removeAll { nu.timeIntervalSince($0) >= fonster }
        guard tider.count < max else { return false }
        tider.append(nu)
        return true
    }
}
