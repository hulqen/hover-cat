// Bokmärkessamlingen: videor Johan sparat. Lagras som JSON och skrivs atomiskt.
// Produktionsfilen är ~/Library/Application Support/HoverCat/bokmarken.json (skapas vid första sparningen).
// Omslagen ligger i .../HoverCat/omslag/<id>.jpg och hämtas av appen (main.swift).

import Foundation

struct Bokmarke: Codable, Equatable {
    let id: String
    var titel: String
    var kanal: String?
    let staende: Bool
    let tillagd: Date
}

final class Bokmarkessamling {
    private let fil: URL
    /// Nyast först.
    private(set) var alla: [Bokmarke] = []

    static var standardFil: URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Application Support/HoverCat/bokmarken.json")
    }

    private static func kodare() -> JSONEncoder {
        let k = JSONEncoder()
        k.dateEncodingStrategy = .iso8601
        k.outputFormatting = [.sortedKeys]   // "/" skrivs som "\/", så "</script>" kan inte bryta ut ur en sida
        return k
    }

    init(fil: URL) {
        self.fil = fil
        guard let data = try? Data(contentsOf: fil) else { return }   // ingen fil än: tom samling
        let avkodare = JSONDecoder()
        avkodare.dateDecodingStrategy = .iso8601
        if let lista = try? avkodare.decode([Bokmarke].self, from: data) {
            alla = lista
        } else {
            // Trasig fil: spara undan den och börja om, så att inget skrivs över i onödan.
            try? FileManager.default.moveItem(at: fil, to: Self.ledigtReservnamn(i: fil.deletingLastPathComponent()))
        }
    }

    /// Första trasiga filen heter bokmarken.trasig.json. Finns den redan får nästa en tidsstämpel,
    /// bokmarken.trasig-<ISO 8601>.json (och vid krock ett löpnummer), så att ingen tidigare kopia skrivs över.
    private static func ledigtReservnamn(i mapp: URL) -> URL {
        let fm = FileManager.default
        let forsta = mapp.appendingPathComponent("bokmarken.trasig.json")
        if !fm.fileExists(atPath: forsta.path) { return forsta }
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        let stampel = f.string(from: Date()).replacingOccurrences(of: ":", with: "")
        var kandidat = mapp.appendingPathComponent("bokmarken.trasig-\(stampel).json")
        var n = 2
        while fm.fileExists(atPath: kandidat.path) {
            kandidat = mapp.appendingPathComponent("bokmarken.trasig-\(stampel)-\(n).json")
            n += 1
        }
        return kandidat
    }

    func innehaller(_ id: String) -> Bool { alla.contains { $0.id == id } }

    /// Samma id ersätter den gamla posten på dess plats, annars läggs den först.
    func laggTill(_ b: Bokmarke) {
        if let i = alla.firstIndex(where: { $0.id == b.id }) {
            alla[i] = b
        } else {
            alla.insert(b, at: 0)
        }
        spara()
    }

    func taBort(_ id: String) {
        guard innehaller(id) else { return }
        alla.removeAll { $0.id == id }
        spara()
    }

    /// Samlingen som JSON-lista, för webbsidan.
    func json() -> String {
        guard let data = try? Self.kodare().encode(alla), let s = String(data: data, encoding: .utf8) else { return "[]" }
        return s
    }

    private func spara() {
        guard let data = try? Self.kodare().encode(alla) else { return }
        try? FileManager.default.createDirectory(at: fil.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? data.write(to: fil, options: .atomic)
    }
}
