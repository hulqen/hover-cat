import Foundation

func korBokmarkesTester() {
    testBokmarkeLaggTillOchInnehaller()
    testBokmarkeSammaIdDubbleras()
    testBokmarkeTaBort()
    testBokmarkeSparaOchLasIgen()
    testBokmarkeTrasigFil()
    testBokmarkeTrasigFilBehallerTidigareKopior()
    testBokmarkeNyastForst()
    testBokmarkeJson()
}

private func tempFil() -> URL {
    FileManager.default.temporaryDirectory
        .appendingPathComponent("hc-bokmarken-\(UUID().uuidString)", isDirectory: true)
        .appendingPathComponent("bokmarken.json")
}

private func bm(_ id: String, titel: String = "Titel", kanal: String? = "Kanal", staende: Bool = false, tillagd: Date = Date()) -> Bokmarke {
    Bokmarke(id: id, titel: titel, kanal: kanal, staende: staende, tillagd: tillagd)
}

func testBokmarkeLaggTillOchInnehaller() {
    let s = Bokmarkessamling(fil: tempFil())
    check(!s.innehaller("aaaaaaaaaaa"), "bokmärken: tom samling innehåller inget")
    s.laggTill(bm("aaaaaaaaaaa"))
    check(s.innehaller("aaaaaaaaaaa"), "bokmärken: innehaller är true efter laggTill")
}

func testBokmarkeSammaIdDubbleras() {
    let s = Bokmarkessamling(fil: tempFil())
    s.laggTill(bm("aaaaaaaaaaa", titel: "Först"))
    s.laggTill(bm("aaaaaaaaaaa", titel: "Andra"))
    check(s.alla.count == 1, "bokmärken: samma id två gånger ger en post")
    check(s.alla.first?.titel == "Andra", "bokmärken: samma id ersätter posten")
}

func testBokmarkeTaBort() {
    let s = Bokmarkessamling(fil: tempFil())
    s.laggTill(bm("aaaaaaaaaaa"))
    s.laggTill(bm("bbbbbbbbbbb"))
    s.taBort("aaaaaaaaaaa")
    check(!s.innehaller("aaaaaaaaaaa") && s.innehaller("bbbbbbbbbbb") && s.alla.count == 1, "bokmärken: taBort tar bort rätt post")
    s.taBort("finnsinte")
    check(s.alla.count == 1, "bokmärken: taBort av okänt id gör inget")
}

func testBokmarkeSparaOchLasIgen() {
    let fil = tempFil()
    let s = Bokmarkessamling(fil: fil)
    s.laggTill(bm("aaaaaaaaaaa", titel: "Å ä ö \"citat\"", kanal: nil, staende: true, tillagd: Date(timeIntervalSince1970: 1_700_000_000)))
    s.laggTill(bm("bbbbbbbbbbb", tillagd: Date(timeIntervalSince1970: 1_700_000_100)))
    let igen = Bokmarkessamling(fil: fil)
    check(igen.alla == s.alla && igen.alla.count == 2, "bokmärken: sparat och inläst ger lika poster")
}

func testBokmarkeTrasigFil() {
    let fil = tempFil()
    try? FileManager.default.createDirectory(at: fil.deletingLastPathComponent(), withIntermediateDirectories: true)
    try? "detta är inte json {".write(to: fil, atomically: true, encoding: .utf8)
    let s = Bokmarkessamling(fil: fil)
    check(s.alla.isEmpty, "bokmärken: trasig fil ger tom samling")
    let trasig = fil.deletingLastPathComponent().appendingPathComponent("bokmarken.trasig.json")
    check(FileManager.default.fileExists(atPath: trasig.path), "bokmärken: trasig fil döps om till bokmarken.trasig.json")
    s.laggTill(bm("aaaaaaaaaaa"))
    check(Bokmarkessamling(fil: fil).alla.count == 1, "bokmärken: samlingen går att använda efter trasig fil")
}

func testBokmarkeTrasigFilBehallerTidigareKopior() {
    let fil = tempFil()
    let mapp = fil.deletingLastPathComponent()
    try? FileManager.default.createDirectory(at: mapp, withIntermediateDirectories: true)
    for n in 1...3 {
        try? "trasig \(n) {".write(to: fil, atomically: true, encoding: .utf8)
        _ = Bokmarkessamling(fil: fil)
    }
    let forsta = try? String(contentsOf: mapp.appendingPathComponent("bokmarken.trasig.json"), encoding: .utf8)
    check(forsta == "trasig 1 {", "bokmärken: första trasiga filen ligger kvar som bokmarken.trasig.json")
    let namn = (try? FileManager.default.contentsOfDirectory(atPath: mapp.path)) ?? []
    let senare = namn.filter { $0.hasPrefix("bokmarken.trasig-") && $0.hasSuffix(".json") }
    let innehall = Set(senare.compactMap { try? String(contentsOf: mapp.appendingPathComponent($0), encoding: .utf8) })
    check(senare.count == 2 && innehall == ["trasig 2 {", "trasig 3 {"], "bokmärken: senare trasiga filer sparas med tidsstämpel och skriver inte över tidigare")
}

func testBokmarkeNyastForst() {
    let s = Bokmarkessamling(fil: tempFil())
    s.laggTill(bm("aaaaaaaaaaa"))
    s.laggTill(bm("bbbbbbbbbbb"))
    s.laggTill(bm("ccccccccccc"))
    check(s.alla.map(\.id) == ["ccccccccccc", "bbbbbbbbbbb", "aaaaaaaaaaa"], "bokmärken: nyast först")
}

func testBokmarkeJson() {
    let s = Bokmarkessamling(fil: tempFil())
    s.laggTill(bm("aaaaaaaaaaa", titel: "Å\"</script>"))
    let data = s.json().data(using: .utf8) ?? Data()
    let lista = (try? JSONSerialization.jsonObject(with: data)) as? [[String: Any]]
    check(lista?.count == 1 && lista?.first?["id"] as? String == "aaaaaaaaaaa", "bokmärken: json() är en giltig lista med id")
    check(!s.json().contains("</"), "bokmärken: json() kan läggas i ett script utan att </ bryter ut")
}
