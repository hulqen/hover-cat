// Provkörning i testbygget (verktyg/testbygge.sh). Kompileras bara in i testbygget.
// Manus för samlingen bredvid spelaren: tyst video, egen samling i /tmp, riktiga tangenthändelser (⌘B, pilar,
// Enter och Esc skickas genom NSApp respektive panelen). Resultaten skrivs med OK/FEL i provkor.log, och
// bilder av samlingen sparas som samling-*.png. Allt hamnar i /tmp/hovercat-test. Appen avslutas själv efteråt.
// Helskärm provas inte på riktigt (det skulle ta över skärmen). Bara sattDold anropas.
// Omladdningsvakten och navigeringsspärren provas i ett eget kort pass direkt efter start, eftersom sidan laddar
// långsamt när appen ligger i bakgrunden: open --env HC_SLUT=1 "/tmp/hovercat-test/Hover Cat Test.app"
// Bara ljudet och volymen: open --env HC_LJUD=1 "/tmp/hovercat-test/Hover Cat Test.app"
import Cocoa
import WebKit

private let ut = URL(fileURLWithPath: "/tmp/hovercat-test")
/// Skriver spelarens verkliga volym i loggen när den ändras.
let volymLoggScript = """
setInterval(() => document.querySelectorAll('video').forEach(v => {
  if (v.hcVolym) return; v.hcVolym = true;
  v.addEventListener('volumechange', () => webkit.messageHandlers.hcLog.postMessage('volymprov ' + v.volume.toFixed(2) + ' tyst=' + v.muted));
}), 200);
"""

private var steg: [(Double, (AppDelegate) -> Void)] = []

private func logg(_ t: String) {
    let rad = t + "\n"
    let f = ut.appendingPathComponent("provkor.log")
    if let h = try? FileHandle(forWritingTo: f) { h.seekToEndOfFile(); h.write(rad.data(using: .utf8)!); try? h.close() }
    else { try? rad.data(using: .utf8)!.write(to: f) }
}

private func koll(_ ok: Bool, _ namn: String) {
    let d = NSApp.delegate as? AppDelegate
    let nyckel = NSApp.keyWindow == nil ? "ingen" : NSApp.keyWindow === d?.window ? "video" : NSApp.keyWindow === d?.samling.panel ? "samling" : NSApp.keyWindow === d?.panel ? "listen" : "\(String(describing: NSApp.keyWindow))"
    logg("\(ok ? "OK " : "FEL") \(namn)" + (ok ? "" : "   [aktiv \(NSApp.isActive), nyckel \(nyckel), främst \(NSWorkspace.shared.frontmostApplication?.localizedName ?? "?")]"))
}

/// Kör skript i en webbvy och jämför svaret med det väntade.
private func js(_ w: WKWebView?, _ namn: String, _ kod: String, vantat: String? = nil) {
    w?.evaluateJavaScript(kod) { svar, fel in
        let s = svar.map { "\($0)" } ?? "nil"
        if let vantat { koll(s == vantat && fel == nil, "\(namn): \(s)\(fel.map { " FEL \($0.localizedDescription)" } ?? "")") }
        else { logg("    \(namn): \(s) \(fel.map { "FEL \($0)" } ?? "")") }
    }
}

private func bild(_ w: WKWebView?, _ namn: String) {
    guard let w else { return }
    let k = WKSnapshotConfiguration()
    k.snapshotWidth = NSNumber(value: Double(w.bounds.width * 2))
    w.takeSnapshot(with: k) { img, _ in
        guard let img, let tiff = img.tiffRepresentation, let rep = NSBitmapImageRep(data: tiff),
              let png = rep.representation(using: .png, properties: [:]) else { logg("bild \(namn): misslyckades"); return }
        try? png.write(to: ut.appendingPathComponent("\(namn).png"))
        logg("    bild \(namn): \(rep.pixelsWide)x\(rep.pixelsHigh)")
    }
}

private func tangent(_ f: NSWindow?, _ tecken: String, _ kod: UInt16, _ mod: NSEvent.ModifierFlags = []) -> NSEvent {
    NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: mod, timestamp: ProcessInfo.processInfo.systemUptime,
                     windowNumber: f?.windowNumber ?? 0, context: nil, characters: tecken, charactersIgnoringModifiers: tecken,
                     isARepeat: false, keyCode: kod)!
}

/// Ett riktigt klick på en knapp i listen, genom händelsekön.
private func klick(_ d: AppDelegate, _ knapp: NSView) {
    let p = knapp.convert(NSPoint(x: knapp.bounds.midX, y: knapp.bounds.midY), to: nil)
    for typ in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
        NSApp.postEvent(NSEvent.mouseEvent(with: typ, location: p, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                                           windowNumber: d.panel.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1)!, atStart: false)
    }
}

private func trycktCmdB(_ d: AppDelegate) { NSApp.sendEvent(tangent(NSApp.keyWindow, "b", 11, .command)) }
private func tryck(_ d: AppDelegate, _ tecken: String, _ kod: UInt16) {
    let p = d.samling.panel
    p?.sendEvent(tangent(p, tecken, kod))
    p?.sendEvent(NSEvent.keyEvent(with: .keyUp, location: .zero, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                                  windowNumber: p?.windowNumber ?? 0, context: nil, characters: tecken, charactersIgnoringModifiers: tecken,
                                  isARepeat: false, keyCode: kod)!)
}

/// Hur många gånger videologgen visat pause sedan start.
private func pauser() -> Int {
    let t = (try? String(contentsOf: ut.appendingPathComponent("HoverCat.log"), encoding: .utf8)) ?? ""
    return t.components(separatedBy: "\n").filter { $0.contains(" pause t=") }.count
}

private func omslagsbild(_ url: URL, farg: NSColor) {
    let bild = NSImage(size: NSSize(width: 480, height: 360), flipped: false) { r in farg.setFill(); r.fill(); return true }
    guard let tiff = bild.tiffRepresentation, let rep = NSBitmapImageRep(data: tiff) else { return }
    try? rep.representation(using: .jpeg, properties: [:])?.write(to: url)
}

/// Dödar samlingens webbprocess. Ett id på 0 betyder att processen redan är borta (kill(0) skulle träffa appen själv).
private func dodaSamlingen(_ d: AppDelegate) {
    if let pid = d.samling.webView?.value(forKey: "_webProcessIdentifier") as? Int32, pid > 0 { kill(pid, SIGKILL) }
}

func startaProvkorning(_ d: AppDelegate) {
    try? FileManager.default.removeItem(at: ut.appendingPathComponent("provkor.log"))
    try? FileManager.default.removeItem(at: ut.appendingPathComponent("HoverCat.log"))
    var t = 0.0
    func s(_ dt: Double, _ f: @escaping (AppDelegate) -> Void) { t += dt * 2.5; steg.append((t, f)) }
    let ids = ["aaaaaaaaaa1", "aaaaaaaaaa2", "aaaaaaaaaa3", "aaaaaaaaaa4", "aqz-KE-bpKQ", "dQw4w9WgXcQ"]
    var pauserFore = 0

    // Tangentbordet kan bara provas medan appen är aktiv, och det är den bara strax efter starten
    // om Johan arbetar i en annan app. Därför går det blocket först, med startsidan i videorutan.
    let t0 = 0.8
    func snabb(_ dt: Double, _ f: @escaping (AppDelegate) -> Void) { t += dt; steg.append((t, f)) }
    snabb(t0) { d in
        d.bokmarken.alla.map(\.id).forEach { d.bokmarken.taBort($0) }
        try? FileManager.default.createDirectory(at: d.omslagsmapp, withIntermediateDirectories: true)
        for (i, id) in ids.enumerated() {
            d.bokmarken.laggTill(Bokmarke(id: id, titel: "Provvideo \(i + 1)", kanal: "Provkanal", staende: false, tillagd: Date()))
            omslagsbild(d.omslagsmapp.appendingPathComponent("\(id).jpg"),
                        farg: NSColor(hue: CGFloat(i) / 6, saturation: 0.7, brightness: 0.8, alpha: 1))
        }
        UserDefaults.standard.set("skivback", forKey: "samlingsvy")
        koll(NSApp.keyWindow === d.window, "start: videorutan har tangentbordet")
        d.toggleSamling()
    }
    // Fix I2 och M3: knappar i listen tar inte tangentbordet, och Esc stänger var fokus än ligger.
    snabb(1.2) { d in
        koll(NSApp.keyWindow === d.samling.panel, "fix: panelen har tangentbordet före klicket i listen")
        d.setBarVisible(true)
        klick(d, d.ljudButton)
    }
    snabb(0.6) { d in
        koll(d.tyst, "fix: klicket i listen når ljudknappen")
        koll(NSApp.keyWindow === d.samling.panel, "fix: klick på ljudknappen tar inte tangentbordet från samlingen")
        d.toggleLjud()
        d.window.makeKey()
    }
    snabb(0.3) { d in
        NSApp.postEvent(tangent(d.window, "\u{1B}", 53), atStart: false)
    }
    snabb(0.5) { d in
        koll(!d.samling.oppen, "fix: Esc stänger samlingen med fokus i videorutan")
        if !d.samling.oppen { d.toggleSamling() }
    }
    snabb(0.7) { d in
        d.focusURL()
        NSApp.postEvent(tangent(d.panel, "\u{1B}", 53), atStart: false)
    }
    snabb(0.5) { d in
        koll(d.samling.oppen, "fix: Esc i URL-fältet stänger inte samlingen")
        koll(NSApp.keyWindow === d.panel, "fix: URL-fältet får tangentbordet")
        d.toggleSamling()
    }
    snabb(0.4) { d in
        koll(NSApp.keyWindow === d.panel, "fix: stängning med fokus i URL-fältet lämnar tangentbordet där")
        d.panel.makeFirstResponder(nil)
        d.window.makeKey()
        d.window.makeFirstResponder(d.webView)
        trycktCmdB(d)
    }
    snabb(1.2) { d in
        koll(d.samling.oppen && NSApp.keyWindow === d.samling.panel, "⌘B öppnar och panelen får tangentbordet")
        koll(d.samling.panel?.firstResponder === d.samling.webView, "samlingens webbvy är firstResponder")
        NSApp.sendEvent(tangent(NSApp.keyWindow, "\u{F703}", 124))
    }
    snabb(0.5) { d in
        // Var samlingen börjar beror på testappens senaste video. Det väntade är ett steg efter början.
        js(d.samling.webView, "riktig pil via NSApp når samlingen", "String(document.querySelector('.sb-skiva.aktuell') !== null && document.querySelectorAll('.sb-skiva.falld').length > 0)", vantat: "true")
        trycktCmdB(d)
    }
    snabb(0.7) { d in
        koll(!d.samling.oppen, "⌘B med fokus i samlingen stänger")
        koll(NSApp.keyWindow === d.window && d.window.firstResponder === d.webView, "stängt: tangentbordet tillbaka hos videon")
        trycktCmdB(d)
    }
    snabb(0.7) { d in
        koll(d.samling.oppen && NSApp.keyWindow === d.samling.panel, "⌘B från videon öppnar igen")
        NSApp.sendEvent(tangent(NSApp.keyWindow, "\u{1B}", 53))
    }
    snabb(0.7) { d in
        koll(!d.samling.oppen && NSApp.keyWindow === d.window, "Esc stänger, tangentbordet tillbaka hos videon")
        d.toggleSamling()
    }
    snabb(0.7) { d in
        js(d.samling.webView, "stängknappen", "document.querySelector('.hc-stang').click(); 'klick'", vantat: "klick")
    }
    snabb(0.7) { d in
        koll(!d.samling.oppen && NSApp.keyWindow === d.window, "stängknappen stänger, tangentbordet tillbaka hos videon")
        d.toggleSamling()
    }
    snabb(0.7) { d in
        NSApp.sendEvent(tangent(NSApp.keyWindow, "\r", 36))
    }
    snabb(1.2) { d in
        koll(d.samling.oppen && d.laddadVideo != nil, "Enter spelar, samlingen står kvar: \(d.laddadVideo?.id ?? "?")")
        koll(NSApp.keyWindow === d.samling.panel, "panelen har kvar tangentbordet efter valet")
        // ⌘W med fokus i samlingen stänger bara samlingen. Utan fokus där skulle ⌘W avsluta provet, så det hoppas över då.
        if NSApp.keyWindow === d.samling.panel { NSApp.sendEvent(tangent(NSApp.keyWindow, "w", 13, .command)) }
        else { logg("HOPPAT ⌘W i samlingen: panelen har inte tangentbordet"); d.toggleSamling() }
    }
    snabb(0.8) { d in
        koll(!d.samling.oppen, "⌘W i samlingen stänger samlingen, och appen lever")
        d.showInstallningar()
    }
    snabb(0.6) { d in
        if NSApp.keyWindow === d.installningar.window { NSApp.sendEvent(tangent(NSApp.keyWindow, "w", 13, .command)) }
        else { logg("HOPPAT ⌘W i inställningsrutan: rutan har inte tangentbordet"); d.installningar.window?.close() }
    }
    snabb(0.6) { d in
        koll(d.installningar.window?.isVisible == false, "⌘W i inställningsrutan stänger rutan, och appen lever")
    }

    // Resten kräver inte att appen är aktiv.
    s(0.5) { d in
        d.sattRam(.tv)
        d.window.setFrame(NSRect(x: 300, y: 300, width: 560, height: 360), display: true)
        d.load(Video(id: "aqz-KE-bpKQ", list: nil, start: nil))
        logg("laddar video med tv-ramen")
    }
    s(7) { d in
        js(d.webView, "videosidan har ingen samlingskod", "String(typeof hc.visaSamling + typeof hc.samlingsvyer + typeof hc.paus + typeof hc.fortsatt)",
           vantat: "undefinedundefinedundefinedundefined")
        js(d.webView, "videosidan har ingen samlingsstil", "String(document.documentElement.outerHTML.includes('sb-skiva'))", vantat: "false")
        pauserFore = pauser()
        d.toggleSamling()
    }
    s(2) { d in
        let p = d.samling.panel
        koll(d.samling.oppen, "samlingen öppnas medan videon spelar")
        koll(p?.parent === d.window, "panelen är barnfönster till videorutan")
        koll(p?.level == d.window.level, "samma nivå som videorutan")
        koll(p?.collectionBehavior == d.window.collectionBehavior, "samma beteende mellan skrivbord: panel \(p?.collectionBehavior.rawValue ?? 0) video \(d.window.collectionBehavior.rawValue) listen \(d.panel.collectionBehavior.rawValue)")
        let f = d.holjeRam
        koll(p?.frame.minX == f.maxX + 4, "ligger vid höljet, inte vid marginalen: panel \(p?.frame ?? .zero) hölje \(f) fönster \(d.window.frame)")
        koll(p?.frame.maxY == f.maxY, "överkanterna i linje")
        js(d.samling.webView, "fokus på samlingen", "document.activeElement.id", vantat: "hc-samling")
        js(d.samling.webView, "rutans mått", "innerWidth + 'x' + innerHeight", vantat: "420x\(Int(p?.frame.height ?? 0))")
        js(d.samling.webView, "start vid videon som spelas", "document.querySelector('.sb-kanal').textContent", vantat: "Provkanal, 2 av 6")
        let pid = { (w: WKWebView?) in w?.value(forKey: "_webProcessIdentifier") as? Int ?? -1 }
        logg("    process: video \(pid(d.webView)) samling \(pid(d.samling.webView))")
        js(d.samling.webView, "omslagen laddas från hcres", "String(Array.from(document.querySelectorAll('.sb-fram img')).filter(i => i.src.startsWith('hcres://omslag/') && i.complete && i.naturalWidth > 0).length)", vantat: "6")
        js(d.samling.webView, "stängknappen syns", "(() => { const r = document.querySelector('.hc-stang').getBoundingClientRect(); return r.left + ',' + r.top + ',' + r.width; })()", vantat: "8,8,26")
        bild(d.samling.webView, "samling-1-skivback")
        tryck(d, "\u{F703}", 124)   // högerpil
        tryck(d, "\u{F703}", 124)
    }
    s(1) { d in
        js(d.samling.webView, "högerpil bläddrar", "document.querySelector('.sb-kanal').textContent", vantat: "Provkanal, 4 av 6")
        tryck(d, "\u{F702}", 123)   // vänsterpil
    }
    s(1) { d in
        js(d.samling.webView, "vänsterpil bläddrar", "document.querySelector('.sb-kanal').textContent", vantat: "Provkanal, 3 av 6")
        // Rutan följer med när videorutan flyttas och ändrar storlek.
        d.window.setFrameOrigin(NSPoint(x: 200, y: 200))
    }
    s(0.5) { d in
        koll(d.samling.panel?.frame == samlingsruta(video: d.holjeRam, skarm: d.window.screen!.visibleFrame), "följer med när videorutan flyttas")
        d.window.setFrame(NSRect(x: 200, y: 100, width: 700, height: 460), display: true)
    }
    s(0.5) { d in
        let p = d.samling.panel
        koll(p?.frame.height == d.holjeRam.height, "samma höjd när videorutan växer: \(p?.frame.height ?? 0)")
        let skarm = d.window.screen!.visibleFrame
        d.window.setFrameOrigin(NSPoint(x: skarm.maxX - d.window.frame.width, y: 200))
    }
    s(0.5) { d in
        let p = d.samling.panel!
        koll(p.frame.maxX < d.holjeRam.minX, "byter till vänster sida vid skärmens högerkant: \(p.frame)")
        d.window.setFrame(NSRect(x: 300, y: 300, width: 560, height: 360), display: true)
        // Bokmärke från listen medan samlingen är öppen. Videon som spelas tas bort och läggs till igen.
        d.toggleBookmark()
    }
    s(1) { d in
        js(d.samling.webView, "borttaget bokmärke syns i öppen samling, aktuell post kvar", "document.querySelector('.sb-kanal').textContent", vantat: "Provkanal, 2 av 5")
        d.toggleBookmark()
    }
    s(1.5) { d in
        js(d.samling.webView, "nytt bokmärke syns i öppen samling, aktuell post kvar", "document.querySelector('.sb-kanal').textContent", vantat: "Provkanal, 3 av 6")
        // Inställningsrutan byter utseende.
        UserDefaults.standard.set("vhs", forKey: "samlingsvy")
        NotificationCenter.default.post(name: Installningsfonster.andrad, object: nil, userInfo: ["nyckel": "samlingsvy"])
    }
    s(1) { d in
        js(d.samling.webView, "inställningen byter till vhs", "String(!!document.querySelector('.hc-vy-vhs .vhs-vagg'))", vantat: "true")
        js(d.samling.webView, "bläddringsläget behålls vid byte", "document.querySelector('.vhs-kassett.aktuell .vhs-titel').textContent", vantat: "Provvideo 4")
        js(d.samling.webView, "hyllans omslag laddas", "String(Array.from(document.querySelectorAll('.vhs-bild img')).filter(i => i.naturalWidth > 0).length > 0)", vantat: "true")
        bild(d.samling.webView, "samling-2-vhs")
    }
    s(0.5) { d in
        js(d.samling.webView, "växlaren byter tillbaka", "document.querySelector('.hc-vaxlare [data-vy=skivback]').click(); 'klick'", vantat: "klick")
    }
    s(3) { d in
        koll(d.samlingsvy == "skivback", "växlaren sparar valet")
        js(d.samling.webView, "skivbacken syns igen", "String(!!document.querySelector('.hc-vy-skivback .sb-scen'))", vantat: "true")
        pauserFore = pauser()
        koll(pauserFore == 0, "ingen paus i videologgen medan samlingen varit öppen (\(pauserFore))")
        // Enter väljer den aktuella posten, Provvideo 4.
        tryck(d, "\r", 36)
    }
    s(2) { d in
        koll(d.laddadVideo?.id == "aaaaaaaaaa4", "Enter laddar videon i videorutan: \(d.laddadVideo?.id ?? "?")")
        koll(d.samling.oppen && d.samling.panel?.isVisible == true, "samlingen står kvar efter valet")
        js(d.samling.webView, "skivan har gått tillbaka", "String(document.querySelectorAll('.drar').length)", vantat: "0")
        tryck(d, "\u{F702}", 123)
    }
    s(1) { d in
        js(d.samling.webView, "går att bläddra vidare efter valet", "document.querySelector('.sb-kanal').textContent", vantat: "Provkanal, 2 av 6")
        // Ta bort via sidans meny.
        js(d.samling.webView, "högerklicksmeny", "(() => { const e = document.querySelector('.sb-skiva.aktuell'); e.dispatchEvent(new MouseEvent('contextmenu', {bubbles: true, clientX: 100, clientY: 100})); document.querySelector('.hc-meny button').click(); return 'borttagen'; })()", vantat: "borttagen")
    }
    s(1) { d in
        koll(d.bokmarken.alla.count == 5, "borttagning i samlingen sparas (\(d.bokmarken.alla.count))")
        js(d.samling.webView, "listan uppdaterad efter borttagning", "document.querySelector('.sb-kanal').textContent", vantat: "Provkanal, 2 av 5")
        // Häftstiftet.
        d.togglePin()
        koll(d.samling.panel?.level == .normal && d.window.level == .normal, "häftstiftet av: båda på vanlig nivå")
        koll(d.samling.panel?.collectionBehavior == fonsterbeteende(overst: false), "häftstiftet av: samma beteende")
        d.togglePin()
        koll(d.samling.panel?.level == .floating, "häftstiftet på: flytande nivå")
    }
    s(0.5) { d in
        d.samling.sattDold(true)
        koll(d.samling.panel?.alphaValue == 0 && d.samling.oppen, "dold under helskärm men fortfarande öppen")
        d.samling.sattDold(false)
        koll(d.samling.panel?.alphaValue == 1, "syns igen efter helskärm")
        d.foljHelskarm()
        koll(d.samling.panel?.alphaValue == 1, "foljHelskarm utan helskärm låter rutan synas")
    }
    s(0.5) { d in d.toggleSamling() }
    s(1) { d in
        koll(!d.samling.oppen && d.samling.panel?.isVisible == false, "samlingsknappens åtgärd stänger")
        koll(d.window.childWindows?.contains(d.samling.panel!) == false, "panelen är inte längre barnfönster")
        d.toggleSamling()
    }
    s(1) { d in
        koll(d.samling.oppen, "samlingsknappens åtgärd öppnar igen")
        js(d.samling.webView, "start vid videon som spelas efter val", "document.querySelector('.sb-titel').textContent", vantat: "Provvideo 4")
        d.toggleSamling()
    }
    s(1) { d in
        koll(!d.samling.oppen, "samlingsknappens åtgärd stänger igen")
        d.toggleSamling()
    }
    // Fix M5: listan ändras medan skivan dras upp. Valet ska ändå gå fram, och listan ritas om efteråt.
    let tryckJS = { (tangent: String) in "document.dispatchEvent(new KeyboardEvent('keydown', {key: '\(tangent)', bubbles: true})); 'ok'" }
    s(0.5) { d in js(d.samling.webView, "bläddrar ett steg", tryckJS("ArrowRight"), vantat: "ok") }
    s(0.5) { d in
        js(d.samling.webView, "väljer", tryckJS("Enter"), vantat: "ok")
        d.samling.listanAndrad()
    }
    s(3) { d in
        koll(d.laddadVideo?.id == "aaaaaaaaaa3", "fix: valet går fram trots att listan ändrades under animationen: \(d.laddadVideo?.id ?? "?")")
        // Fix M7: Enter på en knapp ska inte välja en video.
        js(d.samling.webView, "bläddrar ett steg till", tryckJS("ArrowRight"), vantat: "ok")
        js(d.samling.webView, "Enter på stängknappen", "(() => { const b = document.querySelector('.hc-stang'); b.focus(); b.dispatchEvent(new KeyboardEvent('keydown', {key: 'Enter', bubbles: true})); document.getElementById('hc-samling').focus(); return 'ok'; })()", vantat: "ok")
    }
    s(3) { d in
        koll(d.laddadVideo?.id == "aaaaaaaaaa3", "fix: Enter på en knapp väljer ingen video: \(d.laddadVideo?.id ?? "?")")
        // Fix M4: ⌘B två gånger snabbt. Stängningen från appen ska inte stänga den nyöppnade rutan.
        d.toggleSamling()
        d.toggleSamling()
    }
    s(1) { d in
        koll(d.samling.oppen && d.samling.panel?.isVisible == true, "fix: rutan står kvar efter stäng och öppna direkt efter varandra")
        if !d.samling.oppen { d.toggleSamling() }
    }
    // Fix M8: cancelOperation går genom samma stängning.
    s(0.5) { d in d.samling.panel?.cancelOperation(nil) }
    s(0.5) { d in
        koll(!d.samling.oppen && d.samling.panel?.isVisible == false, "fix: cancelOperation stänger och nollställer öppen-flaggan")
        if d.samling.oppen { d.stangSamling() }
        d.toggleSamling()
    }
    s(1) { d in
        // Sidans process dör medan rutan är öppen.
        dodaSamlingen(d)
    }
    s(2) { d in
        koll(d.samling.oppen, "rutan är kvar efter att sidans process dött")
        js(d.samling.webView, "samlingen visas igen efter omladdning", "String(hc.samlingOppen && document.querySelectorAll('.sb-skiva').length)", vantat: "5")
        // Liten video utan ram: minsta höjden.
        d.sattRam(.ingen)
        d.aspectLocked = false
        d.tillampaProportionslas()
        d.window.setFrame(NSRect(x: 300, y: 300, width: 300, height: 170), display: true)
    }
    s(1) { d in
        koll(d.samling.panel?.frame.height == 320, "minsta höjden 320 med liten video: \(d.samling.panel?.frame ?? .zero)")
        bild(d.samling.webView, "samling-3-minsta")
        let v = d.bokmarken.alla.map(\.id)
        v.forEach { d.bokmarken.taBort($0) }
        d.samling.listanAndrad()
    }
    s(1) { d in
        js(d.samling.webView, "tom samling visar texten", "getComputedStyle(document.querySelector('.hc-tom')).display", vantat: "block")
        bild(d.samling.webView, "samling-4-tom")
    }

    // Listen i olika bredder. Ljudknappen sitter närmast vänster om bokmärket.
    for bredd in [480.0, 300.0, 226.0, 190.0, 186.0, 160.0] {
        s(0.3) { d in d.window.setFrame(NSRect(x: 300, y: 300, width: bredd, height: 170), display: true) }
        s(0.3) { d in
            let knappar = d.bar.subviews.filter { $0 is NSButton }.sorted { $0.frame.minX < $1.frame.minX }
            let w = d.bar.bounds.width
            let synliga = knappar.filter { $0.frame.minX >= 0 && $0.frame.maxX <= w }.count
            let krock = zip(knappar, knappar.dropFirst()).contains { $0.frame.maxX > $1.frame.minX }
            let f = d.urlField.frame
            koll(d.ljudButton.frame.maxX <= d.bookmarkButton.frame.minX && !krock && (f.width <= 0 || f.maxX <= knappar[0].frame.minX),
                 "listen \(Int(w)): \(synliga) av \(knappar.count) knappar synliga, fältet \(Int(f.width)) brett")
        }
    }

    let ljudStart = steg.count
    // Ljudet. Testbygget skickar aldrig unMute, så det som provas är mute och loggen.
    func ljudrader(_ text: String) -> Int {
        let t = (try? String(contentsOf: ut.appendingPathComponent("HoverCat.log"), encoding: .utf8)) ?? ""
        return t.components(separatedBy: "\n").filter { $0.hasSuffix(text) }.count
    }
    var mutes = 0
    s(0.5) { d in
        d.tyst = false
        d.updateLjudIcon()
        koll(d.ljudButton.toolTip == "Stäng av ljudet" && d.ljudButton.contentTintColor == .secondaryLabelColor, "ljud på: verktygstips och grå ikon")
        d.aspectLocked = true
        d.window.setFrame(NSRect(x: 300, y: 300, width: 480, height: 270), display: true)
        d.load(Video(id: "aqz-KE-bpKQ", list: nil, start: nil))
    }
    s(4) { d in
        koll(ljudrader("ljud: unMute (spärrat i testbygget)") > 0, "ljud på: spelaren klar, valet tillämpas (unMute spärras i testbygget)")
        mutes = ljudrader("ljud: mute")
        d.ljudButton.performClick(nil)
    }
    s(1) { d in
        koll(d.tyst && UserDefaults.standard.bool(forKey: "tyst"), "klick stänger av ljudet och sparar valet")
        koll(d.ljudButton.toolTip == "Slå på ljudet" && d.ljudButton.contentTintColor == .systemRed, "tyst: verktygstips och röd ikon")
        koll(ljudrader("ljud: mute") == mutes + 1, "klick skickar mute till spelaren")
        mutes = ljudrader("ljud: mute")
        // Samma väg som när en spellista går vidare: spelaren byter video utan att sidan laddas om.
        js(d.webView, "byter video i spelaren", "document.getElementById('video').contentWindow.postMessage(JSON.stringify({event:'command',func:'loadVideoById',args:['dQw4w9WgXcQ']}),'https://www.youtube.com'); 'skickat'", vantat: "skickat")
    }
    s(3) { d in
        koll(d.aktuellVideo?.id == "dQw4w9WgXcQ", "spelaren har bytt video: \(d.aktuellVideo?.id ?? "?")")
        koll(ljudrader("ljud: mute") > mutes, "mute tillämpas igen när videon byts (\(ljudrader("ljud: mute")))")
        mutes = ljudrader("ljud: mute")
        d.load(Video(id: "aqz-KE-bpKQ", list: nil, start: nil))
    }
    s(3) { d in
        koll(ljudrader("ljud: mute") > mutes, "mute tillämpas efter ny laddning (\(ljudrader("ljud: mute")))")
        js(d.webView, "mute=1 i inbäddningen", "String(document.getElementById('video').src.includes('mute=1'))", vantat: "true")
        d.toggleLjud()
    }
    s(1) { d in
        koll(!d.tyst && ljudrader("ljud: unMute (spärrat i testbygget)") > 1, "klick igen: ljud på, unMute spärrat i testbygget")
        d.volymSlider.doubleValue = 30
        d.volymDragen()
    }
    // YouTube får sänka nivån ytterligare (normalisering), så här jämförs två nivåer i stället för exakta värden.
    func spelarvolymer() -> [(Double, Bool)] {
        let t = (try? String(contentsOf: ut.appendingPathComponent("HoverCat.log"), encoding: .utf8)) ?? ""
        return t.components(separatedBy: "\n").compactMap { rad in
            guard let r = rad.range(of: "volymprov ") else { return nil }
            let d = rad[r.upperBound...].components(separatedBy: " tyst=")
            return Double(d[0]).map { ($0, d[1] == "true") }
        }
    }
    var hog = 0.0
    s(1.5) { d in
        hog = spelarvolymer().last?.0 ?? -1
        koll(d.volym == 30 && hog > 0 && hog <= 0.3, "volym: 30 sparas och når spelaren (\(hog))")
        koll(d.volymSlider.frame.maxX <= d.ljudButton.frame.minX && !d.volymSlider.isHidden, "volym: reglaget syns bredvid högtalaren")
        d.sattVolym(10)
    }
    s(1.5) { d in
        let v = spelarvolymer()
        koll((v.last?.0 ?? 1) < hog, "volym: 10 är lägre än 30 (\(v.last?.0 ?? -1))")
        koll(v.allSatisfy { $0.1 }, "volym: testbygget har varit tyst hela tiden")
        d.load(Video(id: "dQw4w9WgXcQ", list: nil, start: nil))
    }
    s(4) { d in
        koll((spelarvolymer().last?.0 ?? 1) < hog, "volym: gäller även nästa video (\(spelarvolymer().last?.0 ?? -1))")
        d.toggleLjud()
        koll(d.tyst && d.volymSlider.doubleValue == 0 && d.volym == 10, "volym: reglaget visar noll när ljudet är av, valet finns kvar")
        d.sattVolym(20)
        koll(!d.tyst && d.volym == 20, "volym: ett drag slår på ljudet igen")
        if let rep = d.bar.bitmapImageRepForCachingDisplay(in: d.bar.bounds) {
            d.bar.cacheDisplay(in: d.bar.bounds, to: rep)
            try? rep.representation(using: .png, properties: [:])?.write(to: ut.appendingPathComponent("listen.png"))
        }
    }
    let slut = steg.count
    // Fix M2: samlingens webbvy laddar bara sin egen sida.
    s(0.5) { d in d.samling.webView?.load(URLRequest(url: URL(string: "https://example.com/")!)) }
    s(1) { d in
        js(d.samling.webView, "fix: en annan adress ersätter inte sidan", "typeof hc.visaSamling + ' ' + location.href", vantat: "function https://hovercat.local/")
    }
    // Fix M1: dör processen för ofta stängs rutan, och sidan laddas först när samlingen öppnas igen.
    // Sidan kan ladda långsamt medan videon spelar, så processen dödas varje gång den finns.
    for _ in 0..<16 { snabb(0.5) { d in if d.samling.oppen { dodaSamlingen(d) } } }
    s(1.5) { d in
        koll(!d.samling.oppen, "fix: för många krascher stänger rutan")
        let pid = d.samling.webView?.value(forKey: "_webProcessIdentifier") as? Int32 ?? -1
        koll(pid == 0, "fix: sidan laddas inte om i stängd ruta (process \(pid))")
        if d.samling.oppen { d.stangSamling() }
        d.toggleSamling()
    }
    s(1) { d in
        js(d.samling.webView, "fix: sidan laddas när samlingen öppnas igen", "String(hc.samlingOppen)", vantat: "true")
    }
    s(1.5) { _ in logg("klart") }
    s(0.5) { _ in NSApp.terminate(nil) }
    if ProcessInfo.processInfo.environment["HC_SLUT"] != nil {
        let t1 = steg[slut].0
        steg = [steg[0]] + steg[slut...].map { ($0.0 - t1 + 4, $0.1) }
    } else if ProcessInfo.processInfo.environment["HC_LJUD"] != nil {
        let t1 = steg[ljudStart].0
        steg = steg[ljudStart..<slut].map { ($0.0 - t1 + 3, $0.1) } + [(t - t1 + 4, { _ in logg("klart") }), (t - t1 + 5, { _ in NSApp.terminate(nil) })]
    } else {
        steg = Array(steg[..<slut]) + [(t, { _ in logg("klart") }), (t + 1, { _ in NSApp.terminate(nil) })]
    }
    for (tid, f) in steg {
        DispatchQueue.main.asyncAfter(deadline: .now() + tid) { if let d = NSApp.delegate as? AppDelegate { f(d) } }
    }
}
