// Hover Cat – ett minimalt YouTube-fönster som alltid ligger överst.
// Bygg med ./bygg.sh (kräver Xcode Command Line Tools).

import Cocoa
import WebKit

// MARK: - Vyer

/// Listen med URL-fältet. Den ligger i en egen panel ovanför videorutan.
/// Drar man i listen (utanför textfältet) flyttas videorutan, och panelen följer med.
final class HoverBar: NSVisualEffectView {
    private var dragStart: NSPoint?
    override func mouseDown(with event: NSEvent) { dragStart = NSEvent.mouseLocation }
    override func mouseDragged(with event: NSEvent) {
        guard let start = dragStart, let main = window?.parent else { return }
        let now = NSEvent.mouseLocation
        main.setFrameOrigin(NSPoint(x: main.frame.origin.x + now.x - start.x,
                                    y: main.frame.origin.y + now.y - start.y))
        dragStart = now
    }
    override func mouseUp(with event: NSEvent) { dragStart = nil }
}

/// Videorutan. Med en ram är fönstret kantlöst och genomskinligt (ramens form är appens kontur),
/// och ett kantlöst fönster måste uttryckligen få ta emot tangentbordet.
final class HuvudFonster: NSWindow {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }
}

/// Volymreglaget i listen. Det går att dra i direkt, även när en annan app är aktiv.
final class Volymreglage: NSSlider {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

/// Kantlös panel som ändå kan ta emot tangentbordet (för URL-fältet).
final class BarPanel: NSPanel {
    override var canBecomeKey: Bool { true }
}

/// Rotvy som säger till när musen kommer in över videorutan.
final class RootView: NSView {
    var onEnter: (() -> Void)?

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackingAreas.forEach(removeTrackingArea)
        addTrackingArea(NSTrackingArea(rect: bounds,
                                       options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect],
                                       owner: self, userInfo: nil))
    }
    override func mouseEntered(with event: NSEvent) { onEnter?() }
}

// MARK: - App

// MARK: - Videologg
// Skriver vad videon i YouTube-rutan gör till ~/Library/Logs/HoverCat.log,
// för att kunna felsöka när en video står still (t.ex. efter kvalitetsbyte).

let videoLogScript = """
(function(){
  if (!location.host.includes('youtube')) return;
  const post = m => { try { webkit.messageHandlers.hcLog.postMessage(m); } catch (e) {} };
  const seen = new WeakSet();
  const q = () => { const p = document.getElementById('movie_player'); return p && p.getPlaybackQuality ? p.getPlaybackQuality() : '?'; };
  function hook(v) {
    if (seen.has(v)) return; seen.add(v);
    ['loadstart','canplay','play','playing','pause','waiting','stalled','emptied','error','abort','ended'].forEach(ev =>
      v.addEventListener(ev, () => post(ev + ' t=' + v.currentTime.toFixed(1) + ' paused=' + v.paused
        + ' readyState=' + v.readyState + ' kvalitet=' + q() + (v.error ? ' fel=' + v.error.code + ' ' + v.error.message : ''))));
  }
  setInterval(() => document.querySelectorAll('video').forEach(hook), 500);
})();
"""

final class VideoLog: NSObject, WKScriptMessageHandler {
    #if TESTBYGGE
    let url = URL(fileURLWithPath: "/tmp/hovercat-test/HoverCat.log")
    #else
    let url = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Logs/HoverCat.log")
    #endif
    let stamp: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM-dd HH:mm:ss.SSS"
        return f
    }()

    func write(_ text: String) {
        let line = stamp.string(from: Date()) + " " + text + "\n"
        guard let data = line.data(using: .utf8) else { return }
        if let h = try? FileHandle(forWritingTo: url) {
            h.seekToEndOfFile()
            h.write(data)
            try? h.close()
        } else {
            try? data.write(to: url)
        }
    }

    func userContentController(_ u: WKUserContentController, didReceive message: WKScriptMessage) {
        write("\(message.body)")
    }
}

/// Tar emot meddelanden från spelarbryggan (web/spelare.js) när videon som spelas byts.
/// Bara huvudsidan får skicka: skript i YouTube-ramen ska inte kunna ange vilken video som spelas.
/// Id:t måste vara ett giltigt video-id, och titel och kanal kortas (tolkaSpelarmeddelande i Vakter.swift).
final class SpelareLyssnare: NSObject, WKScriptMessageHandler {
    var vidByte: ((_ id: String, _ titel: String, _ kanal: String) -> Void)?
    var vidTomt: (() -> Void)?

    func userContentController(_ u: WKUserContentController, didReceive message: WKScriptMessage) {
        guard message.frameInfo.isMainFrame else { return }
        guard let text = message.body as? String, let v = tolkaSpelarmeddelande(text) else {
            vidTomt?()
            return
        }
        vidByte?(v.id, v.titel, v.kanal)
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate, NSTextFieldDelegate, WKUIDelegate, WKNavigationDelegate, NSWindowDelegate {
    var window: NSWindow!
    var panel: BarPanel!
    let videoLog = VideoLog()
    let spelare = SpelareLyssnare()
    #if TESTBYGGE
    // Testbygget (verktyg/testbygge.sh) rör aldrig Johans riktiga samling.
    let bokmarken = Bokmarkessamling(fil: URL(fileURLWithPath: "/tmp/hovercat-test/bokmarken.json"))
    let omslagsmapp = URL(fileURLWithPath: "/tmp/hovercat-test/omslag", isDirectory: true)
    #else
    let bokmarken = Bokmarkessamling(fil: Bokmarkessamling.standardFil)
    let omslagsmapp = FileManager.default.homeDirectoryForCurrentUser
        .appendingPathComponent("Library/Application Support/HoverCat/omslag", isDirectory: true)
    #endif
    let samlingButton = NSButton()
    let installningar = Installningsfonster()
    /// Samlingen visas i en egen ruta bredvid videorutan (Samlingsfonster.swift).
    lazy var samling = Samlingsfonster(resurser: resurser, sida: { [unowned self] in self.samlingssida() }, basadress: baseURL) { [unowned self] in
        (self.bokmarken.json(), self.samlingsvy == "vhs" ? "vhs" : "skivback", self.bokmarkesId)
    }
    let samlingsvyKey = "samlingsvy"
    /// Samlingens utseende: "skivback" (standard) eller "vhs". Inställningsrutan skriver samma nyckel.
    var samlingsvy: String {
        get { UserDefaults.standard.string(forKey: samlingsvyKey) ?? "skivback" }
        set { UserDefaults.standard.set(newValue, forKey: samlingsvyKey) }
    }
    let bookmarkButton = NSButton()
    let infoButton = NSButton()
    let ljudButton = NSButton()
    let tystKey = "tyst"
    /// Ljudet avstängt. Gäller alla videor tills Johan ändrar det.
    var tyst: Bool {
        get { UserDefaults.standard.bool(forKey: tystKey) }
        set { UserDefaults.standard.set(newValue, forKey: tystKey) }
    }
    let volymSlider = Volymreglage()
    let volymKey = "volym"
    /// Volymen 0–100 för alla videor. nil tills Johan har ändrat den; då gäller spelarens egen volym.
    var volym: Int? {
        get { (UserDefaults.standard.object(forKey: volymKey) as? Double).map(klampadVolym) }
        set { UserDefaults.standard.set(newValue.map(Double.init), forKey: volymKey) }
    }
    /// Samlar upp små scrollsteg från styrplattan till hela volymsteg.
    var volymScroll = 0.0
    /// Videon som laddades senast (länken). Spellistor kan gå vidare, se aktuellVideo.
    var laddadVideo: Video?
    /// Räknar omladdningar efter att webbsidans process dött (webViewWebContentProcessDidTerminate).
    var omladdningar = Omladdningsvakt()
    /// Videon som faktiskt spelas enligt spelarbryggan (kan skilja från länken om en spellista gått vidare).
    var aktuellVideo: (id: String, titel: String, kanal: String)?
    // Ramen runt videon. Bilder, skript och stilar läses via hcres:// (Resurser.swift).
    let resursmapp = Bundle.main.resourceURL ?? URL(fileURLWithPath: ".")
    lazy var resurser = ResursHanterare(
        resurser: resursmapp,
        omslag: omslagsmapp)
    var ram: RamMotiv = .ingen
    var ramPaket: RamPaket?
    /// Hela kanten runt videon i fönstret som det är nu: ramens kant plus den osynliga marginalen
    /// (ytterkant i Ramar.swift). All geometri för fönstrets storlek räknar med den. Kanten växer med rutan.
    var kant: RamKant {
        guard let p = ramPaket else { return .ingen }
        return ytterkant(p, fonster: window?.frame.size ?? .zero)
    }
    /// Ramens kant utan marginalen (höljets tjocklek runt videon).
    var holjesKant: RamKant {
        guard let p = ramPaket else { return .ingen }
        return skaladKant(p, fonster: window?.frame.size ?? .zero)
    }
    /// Den osynliga marginalen runt höljet (överhänget), där figurer får sticka ut.
    var marginal: RamKant {
        guard let p = ramPaket else { return .ingen }
        return skaladMarginal(p, fonster: window?.frame.size ?? .zero)
    }
    /// Höljets yta på skärmen: fönstret utan marginalen. Utan ram är det hela fönstret.
    var holjeRam: NSRect {
        let f = window.frame
        let h = holjesYta(fonster: f.size, marginal: marginal)
        return h.offsetBy(dx: f.minX, dy: f.minY)
    }
    /// Kanten som gäller för musen just nu. I helskärm syns ingen ram.
    var aktivKant: RamKant { webView.fullscreenState == .notInFullscreen ? holjesKant : .ingen }
    var aktivMarginal: RamKant { webView.fullscreenState == .notInFullscreen ? marginal : .ingen }
    /// Storleksändring i höljets kant med ram (egen hantering, eftersom fönstrets kant ligger i marginalen).
    var storleksdrag: (start: NSRect, kanter: DragKanter, mus: NSPoint)?
    /// Ställer in om fönstret släpper igenom musen, efter var musen är (se foljMusen).
    var musTimer: Timer?
    /// Bevakar när videon går in i och ut ur helskärm (foljHelskarm).
    var helskarmsBevakning: NSKeyValueObservation?
    lazy var webView: WKWebView = {
        let config = WKWebViewConfiguration()
        config.setURLSchemeHandler(resurser, forURLScheme: "hcres")
        config.userContentController.add(videoLog, name: "hcLog")
        config.userContentController.add(spelare, name: "hcSpelare")
        config.userContentController.addUserScript(WKUserScript(source: videoLogScript,
                                                                injectionTime: .atDocumentEnd,
                                                                forMainFrameOnly: false))
        #if TESTBYGGE
        config.userContentController.addUserScript(WKUserScript(source: volymLoggScript, injectionTime: .atDocumentEnd,
                                                                forMainFrameOnly: false))
        #endif
        config.mediaTypesRequiringUserActionForPlayback = []
        config.allowsAirPlayForMediaPlayback = true
        // Utan detta gör YouTubes helskärmsknapp ingenting i en app.
        config.preferences.isElementFullscreenEnabled = true
        // YouTube öppnar länkar (loggan, "Fler videor") med JavaScript. Det måste tillåtas
        // för att länkarna ska nå oss och kunna skickas vidare till webbläsaren.
        config.preferences.javaScriptCanOpenWindowsAutomatically = true
        return WKWebView(frame: .zero, configuration: config)
    }()
    let bar = HoverBar()
    let urlField = NSTextField()
    let barHeight: CGFloat = 34
    let gap: CGFloat = 4
    let lastURLKey = "senasteLank"
    var hasVideo = false
    var barVisible = false
    var hoverTimer: Timer?
    // Dra-var-som-helst
    var pendingDown: NSEvent?
    var pendingZon = Zon.draEllerKlick
    var dragStart = NSPoint.zero
    var windowStart = NSPoint.zero
    var draggingWindow = false
    let lockButton = NSButton()
    let pinButton = NSButton()
    let pinKey = "flytOverst"
    var floatOnTop: Bool {
        get { UserDefaults.standard.object(forKey: pinKey) as? Bool ?? true }
        set { UserDefaults.standard.set(newValue, forKey: pinKey) }
    }
    let gold = NSColor(srgbRed: 0.85, green: 0.65, blue: 0.13, alpha: 1)   // hänglåset när det är låst
    let lockKey = "lasProportioner"
    var aspect = NSSize(width: 16, height: 9)
    var aspectLocked: Bool {
        get { UserDefaults.standard.object(forKey: lockKey) as? Bool ?? true }
        set { UserDefaults.standard.set(newValue, forKey: lockKey) }
    }

    func applicationDidFinishLaunching(_ note: Notification) {
        buildMenu()
        spelare.vidByte = { [weak self] id, titel, kanal in
            self?.aktuellVideo = (id, titel, kanal)
            self?.updateBookmarkIcon()
            self?.videoLog.write("spelaren: video \(id) \"\(titel)\" (\(kanal))")
        }
        spelare.vidTomt = { [weak self] in
            self?.aktuellVideo = nil
            self?.updateBookmarkIcon()
        }
        samling.meddelande = { [weak self] typ, obj in self?.samlingsmeddelande(typ, obj) }
        NotificationCenter.default.addObserver(forName: Installningsfonster.andrad, object: nil, queue: .main) { [weak self] n in
            self?.installningAndrad(n)
        }
        (ram, ramPaket) = laddaPaket(RamMotiv.sparat)
        buildWindow()
        buildPanel()
        installDragMonitor()
        installEscMonitor()
        installVolymMonitor()
        tillampaUtseende()
        musTimer = Timer.scheduledTimer(withTimeInterval: 1.0 / 30, repeats: true) { [weak self] _ in self?.foljMusen() }

        if let last = UserDefaults.standard.string(forKey: lastURLKey), let v = parseYouTube(last) {
            urlField.stringValue = cleanURL(v)
            load(v)
        } else {
            showStartPage()
        }
        window.makeKeyAndOrderFront(nil)
        window.addChildWindow(panel, ordered: .above)
        layoutPanel()
        applyPin()
        setBarVisible(!hasVideo)
        NSApp.activate(ignoringOtherApps: true)
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ app: NSApplication) -> Bool { true }

    // Rutan görs synlig igen även om WebKit avslutar helskärmen utan att säga till (foljHelskarm).
    func applicationDidBecomeActive(_ note: Notification) { foljHelskarm() }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        foljHelskarm()
        tillampaLjud()   // Johan kan ha tryckt på ljudknappen medan sidan laddades
    }

    /// Dör webbsidans process ritas inget mer, och en ev. helskärm är borta. Rutan visas igen och videon laddas om
    /// utan autoplay, så att en pausad video inte börjar låta. Dör processen fler än tre gånger på tio sekunder
    /// visas startsidan i stället, så att omladdningen inte går i en evig slinga.
    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
        foljHelskarm()
        guard let v = laddadVideo else {
            videoLog.write("webbsidans process avslutades, visar startsidan")
            showStartPage()
            return
        }
        if omladdningar.far() {
            videoLog.write("webbsidans process avslutades, laddar om utan autoplay")
            load(v, autoplay: false)
        } else {
            videoLog.write("webbsidans process avslutades för ofta, visar startsidan")
            showStartPage()
        }
    }

    // Utan Redigera-meny fungerar inte ⌘V/⌘C/⌘A i textfältet.
    func buildMenu() {
        let main = NSMenu()
        let appItem = NSMenuItem()
        let appMenu = NSMenu()
        appMenu.addItem(withTitle: "Om Hover Cat", action: #selector(showOm), keyEquivalent: "")
        appMenu.addItem(.separator())
        appMenu.addItem(withTitle: "Inställningar…", action: #selector(showInstallningar), keyEquivalent: ",")
        appMenu.addItem(.separator())
        appMenu.addItem(withTitle: "Avsluta Hover Cat", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        appItem.submenu = appMenu
        main.addItem(appItem)

        let editItem = NSMenuItem()
        let edit = NSMenu(title: "Redigera")
        edit.addItem(withTitle: "Klipp ut", action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        edit.addItem(withTitle: "Kopiera", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        edit.addItem(withTitle: "Klistra in", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        edit.addItem(withTitle: "Markera allt", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        editItem.submenu = edit
        main.addItem(editItem)

        let winItem = NSMenuItem()
        let winMenu = NSMenu(title: "Fönster")
        winMenu.addItem(withTitle: "Ny länk", action: #selector(focusURL), keyEquivalent: "l")
        winMenu.addItem(withTitle: "Samlingen", action: #selector(toggleSamling), keyEquivalent: "b")
        winMenu.addItem(withTitle: "Stäng", action: #selector(stangFonster), keyEquivalent: "w")
        winItem.submenu = winMenu
        main.addItem(winItem)

        let helpItem = NSMenuItem()
        let help = NSMenu(title: "Hjälp")
        help.addItem(withTitle: "Hover Cat-hjälp", action: #selector(showHelp), keyEquivalent: "?")
        helpItem.submenu = help
        main.addItem(helpItem)
        NSApp.helpMenu = help

        NSApp.mainMenu = main
    }

    func buildWindow() {
        window = HuvudFonster(contentRect: NSRect(x: 0, y: 0, width: 480, height: 270),
                          styleMask: [.titled, .resizable, .fullSizeContentView],
                          backing: .buffered, defer: false)
        window.titlebarAppearsTransparent = true
        window.titleVisibility = .hidden
        for b in [NSWindow.ButtonType.closeButton, .miniaturizeButton, .zoomButton] {
            window.standardWindowButton(b)?.isHidden = true
        }
        window.level = .floating
        window.collectionBehavior = fonsterbeteende(overst: floatOnTop)
        window.backgroundColor = .black
        window.minSize = NSSize(width: 100, height: 100)
        window.isReleasedWhenClosed = false

        // Startposition: nere i högra hörnet. Därefter minns fönstret sin plats och storlek.
        if !window.setFrameUsingName("HoverCat"), let screen = NSScreen.main?.visibleFrame {
            window.setFrameOrigin(NSPoint(x: screen.maxX - 500, y: screen.minY + 20))
        }
        window.setFrameAutosaveName("HoverCat")
        window.delegate = self
        // Den sparade storleken gäller samma ram som nu. Med ram hålls bara minimimåtten här,
        // proportionerna rättas när videon har laddats (applyAspect).
        if let p = ramPaket {
            let s = storlekMedSkaladRam(p, foreslagen: window.frame.size) { k in
                anpassadStorlek(foreslagen: self.window.frame.size, proportion: nil, kant: k)
            }
            if s != window.frame.size {
                window.setFrame(NSRect(origin: window.frame.origin, size: s), display: false)
            }
        }

        let root = RootView()
        root.wantsLayer = true
        root.layer?.backgroundColor = NSColor.black.cgColor
        // Med ram visas listen först när musen är över höljet, inte i den osynliga marginalen.
        root.onEnter = { [weak self] in
            guard let self, self.holjeRam.contains(NSEvent.mouseLocation) else { return }
            self.setBarVisible(true)
        }
        window.contentView = root

        webView.frame = root.bounds
        webView.autoresizingMask = [.width, .height]
        // Webbvyn ritar ingen egen bakgrund. Utan ram syns rotvyns svarta bakgrund, med ram syns
        // skrivbordet runt ramens form.
        webView.setValue(false, forKey: "drawsBackground")
        if #available(macOS 12.0, *) { webView.underPageBackgroundColor = .clear }
        webView.uiDelegate = self
        webView.navigationDelegate = self
        root.addSubview(webView)
        helskarmsBevakning = webView.observe(\.fullscreenState) { [weak self] _, _ in
            DispatchQueue.main.async { self?.foljHelskarm() }
        }

        // Panelen måste följa med när videorutan ändrar storlek eller flyttas
        // (t.ex. byta från ovanför till nedanför när rutan ligger högst upp på skärmen).
        for name in [NSWindow.didResizeNotification, NSWindow.didMoveNotification] {
            NotificationCenter.default.addObserver(forName: name, object: window, queue: .main) { [weak self] _ in
                self?.layoutPanel()
            }
        }
    }

    func buildPanel() {
        panel = BarPanel(contentRect: NSRect(x: 0, y: 0, width: 480, height: barHeight),
                         styleMask: [.borderless], backing: .buffered, defer: false)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.level = .floating
        panel.hidesOnDeactivate = false
        // Knapparna i listen tar inte tangentbordet från samlingen eller videon. URL-fältet får det ändå.
        panel.becomesKeyOnlyIfNeeded = true
        panel.collectionBehavior = fonsterbeteende(overst: floatOnTop)
        panel.alphaValue = 0
        panel.ignoresMouseEvents = true

        bar.material = .hudWindow
        bar.blendingMode = .behindWindow
        bar.state = .active
        bar.wantsLayer = true
        bar.layer?.cornerRadius = 9
        bar.layer?.masksToBounds = true
        bar.frame = NSRect(x: 0, y: 0, width: 480, height: barHeight)
        bar.autoresizingMask = [.width, .height]
        panel.contentView = bar

        let close = NSButton(title: "✕", target: self, action: #selector(quit))
        close.isBordered = false
        close.font = .systemFont(ofSize: 13, weight: .medium)
        close.contentTintColor = .secondaryLabelColor
        close.toolTip = "Stäng Hover Cat (⌘Q)"
        close.frame = NSRect(x: bar.bounds.width - 30, y: 5, width: 24, height: 24)
        close.autoresizingMask = [.minXMargin]
        bar.addSubview(close)

        urlField.placeholderString = "Klistra in YouTube-länk och tryck Enter"
        urlField.font = .systemFont(ofSize: 12)
        urlField.bezelStyle = .roundedBezel
        urlField.focusRingType = .none
        urlField.target = self
        urlField.action = #selector(urlEntered)
        urlField.delegate = self
        lockButton.isBordered = false
        lockButton.target = self
        lockButton.action = #selector(toggleLock)
        lockButton.contentTintColor = .secondaryLabelColor
        lockButton.frame = NSRect(x: bar.bounds.width - 56, y: 5, width: 24, height: 24)
        lockButton.autoresizingMask = [.minXMargin]
        bar.addSubview(lockButton)
        updateLockIcon()

        pinButton.isBordered = false
        pinButton.target = self
        pinButton.action = #selector(togglePin)
        pinButton.contentTintColor = .secondaryLabelColor
        pinButton.frame = NSRect(x: bar.bounds.width - 82, y: 5, width: 24, height: 24)
        pinButton.autoresizingMask = [.minXMargin]
        bar.addSubview(pinButton)

        // Bokmärke: sparar videon som spelas. Sitter närmast häftstiftet.
        bookmarkButton.isBordered = false
        bookmarkButton.target = self
        bookmarkButton.action = #selector(toggleBookmark)
        bookmarkButton.frame = NSRect(x: bar.bounds.width - 108, y: 5, width: 24, height: 24)
        bookmarkButton.autoresizingMask = [.minXMargin]
        bar.addSubview(bookmarkButton)
        updateBookmarkIcon()

        // Menyraden syns inte när rutan ligger överst, så Om och Hjälp nås även härifrån.
        infoButton.isBordered = false
        infoButton.image = NSImage(systemSymbolName: "questionmark.circle", accessibilityDescription: "Hjälp")
        infoButton.contentTintColor = .secondaryLabelColor
        infoButton.toolTip = "Hjälp och Om Hover Cat"
        infoButton.target = self
        infoButton.action = #selector(showInfoMenu(_:))
        infoButton.frame = NSRect(x: bar.bounds.width - 186, y: 5, width: 24, height: 24)
        infoButton.autoresizingMask = [.minXMargin]
        bar.addSubview(infoButton)

        // Ljudet: stänger av och slår på ljudet. Sitter närmast vänster om bokmärket.
        ljudButton.isBordered = false
        ljudButton.target = self
        ljudButton.action = #selector(toggleLjud)
        ljudButton.frame = NSRect(x: bar.bounds.width - 134, y: 5, width: 24, height: 24)
        ljudButton.autoresizingMask = [.minXMargin]
        bar.addSubview(ljudButton)

        // Volymen: sitter till vänster om högtalaren och visas när listen är bred nog (placeraVolym).
        volymSlider.minValue = 0
        volymSlider.maxValue = 100
        volymSlider.controlSize = .mini
        volymSlider.isContinuous = true
        volymSlider.target = self
        volymSlider.action = #selector(volymDragen)
        volymSlider.setAccessibilityLabel("Volym")
        volymSlider.autoresizingMask = [.minXMargin]
        bar.addSubview(volymSlider)
        updateLjudIcon()

        // Samlingen: öppnar och stänger bokmärkena i rutan bredvid videon. Sitter bredvid ljudknappen.
        samlingButton.isBordered = false
        samlingButton.image = NSImage(systemSymbolName: "square.stack", accessibilityDescription: "Samlingen")
        samlingButton.contentTintColor = .secondaryLabelColor
        samlingButton.toolTip = "Samlingen (⌘B)"
        samlingButton.target = self
        samlingButton.action = #selector(toggleSamling)
        samlingButton.frame = NSRect(x: bar.bounds.width - 160, y: 5, width: 24, height: 24)
        samlingButton.autoresizingMask = [.minXMargin]
        bar.addSubview(samlingButton)

        urlField.frame = NSRect(x: 8, y: 6, width: bar.bounds.width - 200, height: 22)
        urlField.autoresizingMask = [.width]
        bar.addSubview(urlField)
    }

    /// Gör att man kan dra i rutan var som helst. Ett klick hålls kvar tills vi vet
    /// om det är ett klick (då skickas det vidare till YouTube) eller en dragning
    /// (då flyttas fönstret). Kontrollraden längst ner och kanterna lämnas orörda.
    /// I ramen runt videon flyttar ett drag alltid fönstret, och ett klick gör ingenting.
    func installDragMonitor() {
        NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown, .leftMouseDragged, .leftMouseUp]) { [weak self] e in
            guard let self, e.window === self.window else { return e }
            switch e.type {
            case .leftMouseDown:
                let z = zon(punkt: e.locationInWindow, fonster: self.window.frame.size, kant: self.aktivKant,
                            marginal: self.aktivMarginal)
                // Med ram ändras storleken i höljets kant av oss, inte av AppKit (fönstrets kant är marginalen).
                if z == .storlek && self.ramPaket != nil {
                    let h = holjesYta(fonster: self.window.frame.size, marginal: self.marginal)
                    self.storleksdrag = (self.window.frame, dragKanter(punkt: e.locationInWindow, holje: h), NSEvent.mouseLocation)
                    return nil
                }
                if z == .storlek || z == .youtube || z == .utanfor { return e }
                self.pendingDown = e
                self.pendingZon = z
                self.dragStart = NSEvent.mouseLocation
                self.windowStart = self.window.frame.origin
                self.draggingWindow = false
                return nil
            case .leftMouseDragged:
                if let d = self.storleksdrag {
                    self.dragStorlek(d, till: NSEvent.mouseLocation)
                    return nil
                }
                guard self.pendingDown != nil else { return e }
                let now = NSEvent.mouseLocation
                let dx = now.x - self.dragStart.x, dy = now.y - self.dragStart.y
                if !self.draggingWindow && hypot(dx, dy) < 4 { return nil }
                self.draggingWindow = true
                self.window.setFrameOrigin(NSPoint(x: self.windowStart.x + dx, y: self.windowStart.y + dy))
                return nil
            case .leftMouseUp:
                if self.storleksdrag != nil {
                    self.storleksdrag = nil
                    return nil
                }
                guard let down = self.pendingDown else { return e }
                self.pendingDown = nil
                if self.draggingWindow {
                    self.draggingWindow = false
                    return nil
                }
                if self.pendingZon == .ram { return nil }   // klick i ramen gör ingenting
                self.window.sendEvent(down)   // det var ett klick: skicka det till YouTube
                return e
            default:
                return e
            }
        }
    }

    /// Esc stänger en öppen samling även när fokus ligger utanför den. Har samlingen tangentbordet sköter
    /// sidan Esc, eftersom en öppen meny ska stängas först. I helskärm hör Esc till videon, i URL-fältet
    /// till fältet och i en dialogruta till den.
    func installEscMonitor() {
        NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] e in
            guard let self, e.keyCode == 53, self.samling.oppen, NSApp.modalWindow == nil,
                  NSApp.keyWindow !== self.samling.panel,
                  self.webView.fullscreenState == .notInFullscreen, !self.redigerarURL else { return e }
            self.stangSamling()
            return nil
        }
    }

    /// Storleksändring i höljets kant med ram. Videon följer proportionen (om den är låst), kanten växer
    /// med rutan, och kanten mitt emot den man drar i står still (dragenRam i Geometri.swift).
    func dragStorlek(_ d: (start: NSRect, kanter: DragKanter, mus: NSPoint), till mus: NSPoint) {
        guard let p = ramPaket else { return }
        let proportion = aspectLocked ? aspect : nil
        let r = dragenRam(start: d.start, kanter: d.kanter, dx: mus.x - d.mus.x, dy: mus.y - d.mus.y) { foreslagen in
            storlekMedSkaladRam(p, foreslagen: foreslagen) { k in
                dragenStorlek(foreslagen: foreslagen, nuvarande: d.start.size, proportion: proportion, kant: k)
            }
        }
        if r != window.frame { window.setFrame(r, display: true) }
    }

    /// Med ram släpper fönstret igenom musen utanför höljet, så att klick i den genomskinliga marginalen
    /// når fönstret bakom. macOS gör det inte själv för det här fönstret (se rapporten för uppgift 10).
    /// Under ett drag eller en storleksändring tar fönstret alltid emot musen.
    func foljMusen() {
        guard ramPaket != nil, webView.fullscreenState == .notInFullscreen else { return }
        let overHoljet = holjeRam.contains(NSEvent.mouseLocation)
        let inne = pendingDown != nil || storleksdrag != nil || overHoljet
        if window.ignoresMouseEvents == inne {
            window.ignoresMouseEvents = !inne
            // Musen kom in över höljet från marginalen. Rotvyns mouseEntered kan ha kommit medan fönstret
            // släppte igenom musen, så listen visas härifrån.
            if overHoljet && !barVisible { setBarVisible(true) }
        }
    }

    /// Fönstrets utseende efter ramen. Utan ram är det som i 0.7: svart, rundade hörn, skugga och vanlig
    /// storleksändring i kanten. Med ram är fönstret kantlöst och genomskinligt, så att ramens egen form
    /// (och figurerna i marginalen) är appens kontur. Skuggan är av med ram, eftersom den annars skulle
    /// följa hela fönstret och synas runt den osynliga marginalen.
    func tillampaUtseende() {
        let medRam = ramPaket != nil
        let stil: NSWindow.StyleMask = medRam ? [.borderless, .resizable] : [.titled, .resizable, .fullSizeContentView]
        if window.styleMask != stil {
            let f = window.frame
            window.styleMask = stil
            if !medRam {
                window.titlebarAppearsTransparent = true
                window.titleVisibility = .hidden
                for b in [NSWindow.ButtonType.closeButton, .miniaturizeButton, .zoomButton] {
                    window.standardWindowButton(b)?.isHidden = true
                }
            }
            window.setFrame(f, display: true)
        }
        window.isOpaque = !medRam
        window.backgroundColor = medRam ? .clear : .black
        window.hasShadow = !medRam
        window.contentView?.layer?.backgroundColor = medRam ? NSColor.clear.cgColor : NSColor.black.cgColor
        if !medRam && webView.fullscreenState == .notInFullscreen { window.ignoresMouseEvents = false }
        foljMusen()
    }

    /// Lägger panelen precis ovanför höljet, eller nedanför om det inte finns plats, och en öppen samling
    /// bredvid höljet. Med ram räknas från höljet, inte från fönstret med dess osynliga marginal.
    func layoutPanel() {
        guard let panel else { return }
        let f = holjeRam
        let screen = window.screen?.visibleFrame ?? f
        var y = f.maxY + gap
        if y + barHeight > screen.maxY { y = f.minY - gap - barHeight }
        panel.setFrame(NSRect(x: f.minX, y: y, width: f.width, height: barHeight), display: true)
        placeraVolym()
        samling.placera(samlingsruta(video: f, skarm: screen))
    }

    /// WebKit flyttar videon till ett eget helskärmsfönster och lämnar en platshållare med texten
    /// "Click to Exit Full Screen" i rutan. Rutan ligger på flytande nivå och följer med till alla
    /// skrivbord, även helskärmens, så platshållaren skulle annars ligga ovanpå videon.
    /// Därför är rutan osynlig och släpper igenom musen tills helskärmen är helt avslutad.
    func foljHelskarm() {
        let iHelskarm = webView.fullscreenState != .notInFullscreen
        window.alphaValue = iHelskarm ? 0 : 1
        window.ignoresMouseEvents = iHelskarm
        if iHelskarm { setBarVisible(false) }
        samling.sattDold(iHelskarm)
    }

    func setBarVisible(_ visible: Bool) {
        if visible && webView.fullscreenState != .notInFullscreen { return }   // se foljHelskarm
        guard visible != barVisible || panel.alphaValue != (visible ? 1 : 0) else { return }
        barVisible = visible
        panel.ignoresMouseEvents = !visible
        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = 0.18
            panel.animator().alphaValue = visible ? 1 : 0
        }
        hoverTimer?.invalidate()
        hoverTimer = nil
        if visible {
            // Kolla med jämna mellanrum om musen har lämnat både rutan och panelen.
            hoverTimer = Timer.scheduledTimer(withTimeInterval: 0.3, repeats: true) { [weak self] _ in
                self?.checkHover()
            }
        }
    }

    var redigerarURL: Bool { panel.isKeyWindow && panel.firstResponder === urlField.currentEditor() }

    func checkHover() {
        let mouse = NSEvent.mouseLocation
        // Inkluderar glipan emellan. Musen i samlingen räknas som över rutan, så att listen står kvar.
        let area = hovringsyta(holje: holjeRam, lista: panel.frame, samling: samling.oppen ? samling.panel?.frame : nil)
        if !(area.contains(mouse) || redigerarURL || !hasVideo) {
            setBarVisible(false)
        }
    }

    // MARK: Åtgärder

    @objc func urlEntered() {
        guard let v = parseYouTube(urlField.stringValue) else {
            NSSound.beep()
            return
        }
        urlField.stringValue = cleanURL(v)
        UserDefaults.standard.set(cleanURL(v), forKey: lastURLKey)
        load(v)
        panel.makeFirstResponder(nil)
        window.makeKey()
    }

    @objc func focusURL() {
        setBarVisible(true)
        panel.makeKey()
        panel.makeFirstResponder(urlField)
    }

    @objc func quit() { NSApp.terminate(nil) }

    /// ⌘W: stänger samlingen eller inställningsrutan om den har tangentbordet, annars avslutas appen.
    @objc func stangFonster() {
        if samling.oppen, NSApp.keyWindow === samling.panel {
            stangSamling()
        } else if let f = installningar.window, NSApp.keyWindow === f {
            f.close()
        } else {
            quit()
        }
    }

    // Länkar som YouTube vill öppna i ett nytt fönster: är det en video (t.ex. från
    // "Fler videor") spelas den i Hover Cat. Annat (loggan, kanalsidor) öppnas i webbläsaren.
    // Håll ⌘ nedtryckt vid klicket för att öppna även en video i webbläsaren.
    func webView(_ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration,
                 for navigationAction: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
        guard let url = navigationAction.request.url else { return nil }
        let external = navigationAction.modifierFlags.contains(.command)
        if !external, let v = parseYouTube(url.absoluteString) {
            urlField.stringValue = cleanURL(v)
            UserDefaults.standard.set(cleanURL(v), forKey: lastURLKey)
            load(v)
        } else {
            NSWorkspace.shared.open(url)
        }
        return nil
    }

    @objc func toggleLock() {
        aspectLocked.toggle()
        updateLockIcon()
        if aspectLocked {
            applyAspect(aspect)
        } else {
            // Att sätta storleksstegen tar bort proportionslåset. Med ram släpper
            // windowWillResize proportionen när aspectLocked är av.
            window.contentResizeIncrements = NSSize(width: 1, height: 1)
        }
    }

    // MARK: Om och hjälp

    @objc func showInfoMenu(_ sender: NSButton) {
        let menu = NSMenu()
        menu.addItem(withTitle: "Hover Cat-hjälp", action: #selector(showHelp), keyEquivalent: "").target = self
        menu.addItem(withTitle: "Inställningar…", action: #selector(showInstallningar), keyEquivalent: "").target = self
        menu.addItem(withTitle: "Om Hover Cat", action: #selector(showOm), keyEquivalent: "").target = self
        menu.popUp(positioning: nil, at: NSPoint(x: 0, y: sender.bounds.height + 4), in: sender)
    }

    @objc func showInstallningar() { installningar.visa(flik: .ram) }

    @objc func showOm() { installningar.visa(flik: .om) }

    /// Ett byte i inställningsrutan: ramen byts direkt, och en öppen samling byter utseende.
    /// Rutan har redan sparat valet i UserDefaults.
    func installningAndrad(_ n: Notification) {
        switch n.userInfo?["nyckel"] as? String {
        case "ram":
            sattRam(RamMotiv.sparat)
        case "samlingsvy":
            samling.vynAndrad()
        default:
            break
        }
    }

    @objc func showHelp() {
        NSApp.activate(ignoringOtherApps: true)
        let alert = NSAlert()
        alert.messageText = "Så använder du Hover Cat"
        alert.informativeText = """
        • Ny video: hovra över rutan och klistra in en YouTube-länk i fältet ovanför. Tryck Enter. (⌘L hoppar till fältet.)
        • Flytta: dra var som helst i videon. Undantag är den nedersta kontrollraden.
        • Storlek: dra i kanterna.
        • 🔒 Hänglås: rutan följer videons proportioner, eller fri form.
        • 🔖 Bokmärke: sparar videon som spelas. Klicka igen för att ta bort den.
        • Ljud: högtalaren i listen stänger av och slår på ljudet. Reglaget bredvid ändrar volymen. I en smal ruta scrollar du över högtalaren i stället. Valen gäller alla videor tills du ändrar dem.
        • Samlingen (⌘B): bokmärkena i en egen ruta bredvid videon, som fortsätter spela. Bläddra med piltangenterna eller scroll, Enter eller klick spelar. Högerklick tar bort. Esc stänger.
        • Inställningar (⌘,): här väljer du ram runt videon och utseende på samlingen (skivback eller VHS-hylla).
        • 📌 Häftstift: ligger överst, eller vanligt fönster (då syns appen i Dock och ⌘Tab).
        • "Fler videor" och videotiteln spelas i rutan. ⌘-klick öppnar i webbläsaren.
        • Avsluta: ✕ eller ⌘Q. ⌘W stänger samlingen eller inställningsrutan om den har fokus, annars avslutar den appen. Starta igen: ⌘Mellanslag och skriv "Hover Cat".
        """
        alert.addButton(withTitle: "OK")
        alert.runModal()
    }

    @objc func togglePin() {
        floatOnTop.toggle()
        applyPin()
    }

    /// Överst: flytande nivå och ingen Dock-ikon.
    /// Inte överst: vanligt fönster, och då syns appen i Dock och ⌘Tab så att den går att hitta.
    func applyPin() {
        let level: NSWindow.Level = floatOnTop ? .floating : .normal
        window.level = level
        panel.level = level
        window.collectionBehavior = fonsterbeteende(overst: floatOnTop)
        panel.collectionBehavior = fonsterbeteende(overst: floatOnTop)
        samling.sattNiva(level, beteende: fonsterbeteende(overst: floatOnTop))
        let wanted: NSApplication.ActivationPolicy = floatOnTop ? .accessory : .regular
        if NSApp.activationPolicy() != wanted {
            NSApp.setActivationPolicy(wanted)
        }
        let name = floatOnTop ? "pin.fill" : "pin.slash"
        pinButton.image = NSImage(systemSymbolName: name, accessibilityDescription: nil)
        pinButton.contentTintColor = floatOnTop ? .systemRed : .secondaryLabelColor
        pinButton.toolTip = floatOnTop ? "Ligger överst. Klicka för vanligt fönster."
                                       : "Vanligt fönster. Klicka för att lägga överst."
        NSApp.activate(ignoringOtherApps: true)
    }

    func updateLockIcon() {
        let name = aspectLocked ? "lock.fill" : "lock.open"
        lockButton.image = NSImage(systemSymbolName: name, accessibilityDescription: nil)
        lockButton.contentTintColor = aspectLocked ? gold : .secondaryLabelColor
        lockButton.toolTip = aspectLocked ? "Proportionerna följer videon. Klicka för fri form."
                                          : "Fri form. Klicka för att låsa till videons proportioner."
    }

    // MARK: Ljud

    /// Visar volymreglaget när listen är bred nog och flyttar då samlingen, hjälpen och länkfältet åt vänster.
    func placeraVolym() {
        let bredd = bar.bounds.width
        let visas = volymreglagetFarPlats(listbredd: bredd)
        let plats = visas ? volymreglagetsBredd : 0
        volymSlider.isHidden = !visas
        volymSlider.frame = NSRect(x: bredd - 134 - plats, y: 9, width: volymreglagetsBredd - 4, height: 16)
        samlingButton.frame.origin.x = bredd - 160 - plats
        infoButton.frame.origin.x = bredd - 186 - plats
        urlField.frame = NSRect(x: 8, y: 6, width: max(0, bredd - 200 - plats), height: 22)
    }

    @objc func volymDragen() { sattVolym(klampadVolym(volymSlider.doubleValue)) }

    /// Sparar och tillämpar volymen. Är ljudet avstängt slås det på när volymen höjs över noll.
    func sattVolym(_ ny: Int) {
        guard ny != volym || tyst else { return }
        volym = ny
        if tyst && ny > 0 {
            toggleLjud()
        } else {
            updateLjudIcon()
            webView.evaluateJavaScript("if (window.hc && hc.volym) { hc.volym(\(ny)); }")
        }
    }

    /// Scroll över högtalaren eller reglaget ändrar volymen. I en smal list är det enda sättet.
    func installVolymMonitor() {
        NSEvent.addLocalMonitorForEvents(matching: .scrollWheel) { [weak self] e in
            guard let self, e.window === self.panel else { return e }
            let p = self.bar.convert(e.locationInWindow, from: nil)
            guard self.ljudButton.frame.contains(p) || (!self.volymSlider.isHidden && self.volymSlider.frame.contains(p)) else { return e }
            if e.phase == .began { self.volymScroll = 0 }
            // Uppåt med fingrarna eller hjulet höjer, oavsett macOS inställning för naturlig rullning.
            let dy = e.isDirectionInvertedFromDevice ? -e.scrollingDeltaY : e.scrollingDeltaY
            self.volymScroll += e.hasPreciseScrollingDeltas ? dy / 4 : dy * 4
            let steg = self.volymScroll.rounded(.towardZero)
            guard steg != 0 else { return nil }
            self.volymScroll -= steg
            if self.tyst && steg < 0 { return nil }
            self.sattVolym(klampadVolym(Double(self.volym ?? 100) + steg))
            return nil
        }
    }

    @objc func toggleLjud() {
        tyst.toggle()
        updateLjudIcon()
        tillampaLjud()
    }

    func updateLjudIcon() {
        let niva = volym ?? 100
        volymSlider.doubleValue = tyst ? 0 : Double(niva)
        volymSlider.toolTip = tyst ? "Ljudet är avstängt. Dra för att slå på det." : "Volym \(niva) %"
        ljudButton.image = NSImage(systemSymbolName: ljudsymbol(tyst: tyst, volym: niva),
                                   accessibilityDescription: tyst ? "Ljudet är avstängt" : "Ljudet är på")
        ljudButton.contentTintColor = tyst ? .systemRed : .secondaryLabelColor
        ljudButton.toolTip = tyst ? "Slå på ljudet" : "Stäng av ljudet"
    }

    /// Ger spelarbryggan valet. Bryggan tillämpar det på nytt när spelaren är klar och när videon byts.
    func tillampaLjud() {
        webView.evaluateJavaScript("if (window.hc && hc.ljud) { \(ljudSkript()) }")
    }

    func ljudSkript() -> String {
        let niva = volym.map { "hc.volym?.(\($0)); " } ?? ""
        #if TESTBYGGE
        return niva + "hc.aldrigLjud = true; hc.ljud(\(!tyst));"   // testbygget får aldrig spela ljud
        #else
        return niva + "hc.ljud(\(!tyst));"
        #endif
    }

    // MARK: Bokmärken

    /// Videon som bokmärket gäller: den som faktiskt spelas (spelarbryggan), annars den som länken laddade.
    var bokmarkesId: String? { aktuellVideo?.id ?? laddadVideo?.id }

    func updateBookmarkIcon() {
        let id = bokmarkesId
        let sparad = id.map { bokmarken.innehaller($0) } ?? false
        bookmarkButton.image = NSImage(systemSymbolName: sparad ? "bookmark.fill" : "bookmark", accessibilityDescription: "Bokmärke")
        bookmarkButton.contentTintColor = sparad ? .systemRed : .secondaryLabelColor
        bookmarkButton.isEnabled = id != nil
        bookmarkButton.toolTip = id == nil ? "Ingen video att spara."
            : sparad ? "Sparad som bokmärke. Klicka för att ta bort."
                     : "Spara videon som bokmärke."
    }

    @objc func toggleBookmark() {
        guard let id = bokmarkesId else { NSSound.beep(); return }
        if bokmarken.innehaller(id) {
            bokmarken.taBort(id)
            updateBookmarkIcon()
            samling.listanAndrad()
            return
        }
        let staende = laddadVideo?.vertical == true || aspect.height > aspect.width
        // Titeln finns hos spelarbryggan. Saknas den blir titeln id:t, och oEmbed får fylla i den efteråt.
        let titel = (aktuellVideo?.id == id ? aktuellVideo?.titel : nil).flatMap { $0.isEmpty ? nil : $0 }
        let kanal = (aktuellVideo?.id == id ? aktuellVideo?.kanal : nil).flatMap { $0.isEmpty ? nil : $0 }
        bokmarken.laggTill(Bokmarke(id: id, titel: titel ?? id, kanal: kanal, staende: staende, tillagd: Date()))
        updateBookmarkIcon()
        samling.listanAndrad()
        // När omslaget har kommit ritas en öppen samling om, så att det syns direkt.
        hamtaOmslag(id) { [weak self] in self?.samling.listanAndrad() }
        if titel == nil { fyllIFranOEmbed(id) }
    }

    /// Hämtar titel och kanal från oEmbed när spelaren inte gett dem. Utan nät blir titeln kvar som id:t.
    func fyllIFranOEmbed(_ id: String) {
        var c = URLComponents(string: "https://www.youtube.com/oembed")!
        c.queryItems = [URLQueryItem(name: "url", value: "https://www.youtube.com/watch?v=\(id)"),
                        URLQueryItem(name: "format", value: "json")]
        URLSession.shared.dataTask(with: c.url!) { [weak self] data, _, _ in
            guard let data, let obj = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
                  let titel = obj["title"] as? String, !titel.isEmpty else { return }
            let kanal = obj["author_name"] as? String
            DispatchQueue.main.async {
                guard let self, var b = self.bokmarken.alla.first(where: { $0.id == id }), b.titel == id else { return }
                b.titel = titel
                b.kanal = kanal
                self.bokmarken.laggTill(b)
                self.samling.listanAndrad()
            }
        }.resume()
    }

    /// Hämtar omslaget i bakgrunden. Misslyckas hämtningen blir ingen fil, och samlingen visar ett neutralt omslag.
    /// `klar` anropas på huvudtråden när ett nytt omslag har sparats.
    func hamtaOmslag(_ id: String, klar: (() -> Void)? = nil) {
        guard id.range(of: "^[A-Za-z0-9_-]+$", options: .regularExpression) != nil else { return }
        let mapp = omslagsmapp
        let mal = mapp.appendingPathComponent("\(id).jpg")
        if FileManager.default.fileExists(atPath: mal.path) { return }
        guard let url = URL(string: "https://i.ytimg.com/vi/\(id)/hqdefault.jpg") else { return }
        URLSession.shared.dataTask(with: url) { data, svar, _ in
            guard let data, !data.isEmpty, (svar as? HTTPURLResponse)?.statusCode == 200 else { return }
            try? FileManager.default.createDirectory(at: mapp, withIntermediateDirectories: true)
            try? data.write(to: mal, options: .atomic)
            if let klar { DispatchQueue.main.async(execute: klar) }
        }.resume()
    }

    // MARK: Samlingen

    /// ⌘B och samlingsknappen: öppnar samlingen, eller stänger den om den är öppen. Videon påverkas inte.
    @objc func toggleSamling() {
        if webView.fullscreenState != .notInFullscreen { return }
        if samling.oppen { stangSamling(); return }
        // Omslag som saknas (t.ex. sparade utan nät) hämtas nu, och syns nästa gång samlingen öppnas.
        bokmarken.alla.forEach { hamtaOmslag($0.id) }
        // Tangenterna (pilar, Enter, Esc) ska nå samlingen, inte URL-fältet.
        panel.makeFirstResponder(nil)
        let ruta = samlingsruta(video: holjeRam, skarm: window.screen?.visibleFrame ?? holjeRam)
        samling.oppna(vid: window, ruta: ruta, niva: window.level, beteende: fonsterbeteende(overst: floatOnTop))
    }

    /// Stänger samlingen. Hade den tangentbordet går det tillbaka till videorutan.
    func stangSamling() {
        guard samling.oppen else { return }
        let hadeTangentbordet = samling.panel?.isKeyWindow == true
        samling.stang()
        if hadeTangentbordet {
            window.makeKey()
            window.makeFirstResponder(webView)
        }
    }

    func samlingsmeddelande(_ typ: String, _ obj: [String: Any]) {
        switch typ {
        case "valj":
            // Videon laddas i videorutan. Samlingen står kvar, så att Johan kan fortsätta bläddra.
            guard let id = obj["id"] as? String, let b = bokmarken.alla.first(where: { $0.id == id }) else { return }
            var v = Video(id: b.id, list: nil, start: nil)
            v.vertical = b.staende
            urlField.stringValue = cleanURL(v)
            UserDefaults.standard.set(cleanURL(v), forKey: lastURLKey)
            load(v)
        case "tabort":
            guard let id = obj["id"] as? String else { return }
            bokmarken.taBort(id)
            updateBookmarkIcon()
        case "stang":
            stangSamling()
        case "bytVy":
            guard let vy = obj["vy"] as? String, ["skivback", "vhs"].contains(vy) else { return }
            samlingsvy = vy
            installningar.uppdateraFranSparat()
        default:
            break
        }
    }

    func controlTextDidEndEditing(_ obj: Notification) { checkHover() }

    // MARK: Innehåll

    // Baslänken ger inbäddningen en https-referens. Utan den vägrar YouTube ibland
    // att spela upp i appar ("fel 153").
    let baseURL = URL(string: "https://hovercat.local/")!

    /// Laddar videon i rutan. Id:t skrivs in i sidans HTML och måste därför vara ett giltigt video-id;
    /// annars laddas ingenting. En spellista med otillåtna tecken hoppas över.
    func load(_ v: Video, autoplay: Bool = true) {
        guard arGiltigtVideoId(v.id) else {
            videoLog.write("--- ogiltigt video-id, laddar inte")
            return
        }
        #if TESTBYGGE
        let src = embedAdress(v, autoplay: autoplay, tyst: true)   // testbygget får aldrig spela ljud
        #else
        let src = embedAdress(v, autoplay: autoplay, tyst: tyst)
        #endif
        videoLog.write("--- laddar \(v.id)")
        aktuellVideo = nil
        laddadVideo = v
        updateBookmarkIcon()
        let html = sida("""
        <iframe id="video" src="\(src)" allow="autoplay; encrypted-media; picture-in-picture; fullscreen"
        allowfullscreen referrerpolicy="strict-origin-when-cross-origin"></iframe>
        """)
        hasVideo = true
        fetchAspect(v) { [weak self] size in
            guard let self, self.laddadVideo?.id == v.id else { return }
            self.aspect = size
            if self.aspectLocked { self.applyAspect(size) }
        }
        webView.loadHTMLString(html, baseURL: baseURL)
    }

    /// Hämtar videons proportioner från YouTubes oEmbed-tjänst.
    /// Faller tillbaka på 16:9 (eller 9:16 för Shorts) om det inte går.
    func fetchAspect(_ v: Video, completion: @escaping (NSSize) -> Void) {
        let fallback = v.vertical ? NSSize(width: 9, height: 16) : NSSize(width: 16, height: 9)
        if v.vertical { completion(fallback); return }
        var c = URLComponents(string: "https://www.youtube.com/oembed")!
        c.queryItems = [URLQueryItem(name: "url", value: "https://www.youtube.com/watch?v=\(v.id)"),
                        URLQueryItem(name: "format", value: "json")]
        URLSession.shared.dataTask(with: c.url!) { data, _, _ in
            var size = fallback
            if let data,
               let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
               let w = (obj["width"] as? NSNumber)?.doubleValue,
               let h = (obj["height"] as? NSNumber)?.doubleValue, w > 0, h > 0 {
                size = NSSize(width: w, height: h)
            }
            DispatchQueue.main.async { completion(size) }
        }.resume()
    }

    /// Låser rutan till videons proportioner. Liggande video behåller bredden,
    /// stående behåller höjden. Rutans nedre högra hörn står still.
    /// Med ram är det videoytan som följer proportionerna, och kortsidan hålls på minst 160.
    func applyAspect(_ size: NSSize) {
        if let p = ramPaket {
            tillampaProportionslas()
            var f = window.frame
            let s = storlekMedSkaladRam(p, foreslagen: f.size) { k in
                anpassadStorlek(foreslagen: f.size, proportion: size, kant: k)
            }
            f.origin.x = f.maxX - s.width
            f.size = s
            window.setFrame(f, display: true, animate: true)
            return
        }
        window.contentAspectRatio = size
        let ratio = size.width / size.height
        var f = window.frame
        if ratio >= 1 {
            f.size.height = (f.width / ratio).rounded()
        } else {
            let w = (f.height * ratio).rounded()
            f.origin.x = f.maxX - w
            f.size.width = w
        }
        window.setFrame(f, display: true, animate: true)
    }

    func showStartPage() {
        hasVideo = false
        laddadVideo = nil
        aktuellVideo = nil
        updateBookmarkIcon()
        let html = sida("""
        <div id="video" style="display:flex;align-items:center;justify-content:center;
        background:#111;color:#888;font:13px -apple-system">Klistra in en YouTube-länk i fältet ovan</div>
        """)
        webView.loadHTMLString(html, baseURL: baseURL)
    }

    /// Sidan runt videon (eller startsidans text). `#video` ligger i ramen som ram.js ritar,
    /// så ramen finns kvar varje gång sidan laddas om.
    func sida(_ innehall: String) -> String {
        """
        <!doctype html><html><head>
        <meta name="referrer" content="strict-origin-when-cross-origin">
        <style>html,body{margin:0;height:100%;background:transparent;overflow:hidden}
        #video{position:absolute;left:0;top:0;width:100%;height:100%;border:0;display:block;box-sizing:border-box;background:#000}</style>
        <style>\(webfil("ram.css"))</style>
        <script>\(webfil("ram.js"))</script>
        <script>\(webfil("spelare.js"))</script>
        </head><body>
        \(innehall)
        <script>if (window.hc) { \(ramSkript()) \(ljudSkript()) } else { try { webkit.messageHandlers.hcLog.postMessage('ram.js kunde inte laddas'); } catch (e) {} }</script>
        </body></html>
        """
    }

    /// Sidan i samlingens egen ruta. Samlingen fyller hela rutan.
    func samlingssida() -> String {
        """
        <!doctype html><html lang="sv"><head><meta charset="utf-8">
        <style>html,body{margin:0;height:100%;background:transparent;overflow:hidden}</style>
        <style>\(webfil("skivback.css"))</style>
        <style>\(webfil("vhs.css"))</style>
        <script>\(webfil("samling.js"))</script>
        <script>\(webfil("skivback.js"))</script>
        <script>\(webfil("vhs.js"))</script>
        </head><body></body></html>
        """
    }

    // MARK: Ram

    /// En fil ur Resources/web. Skript och stilar läggs direkt i sidan: sidan har https-adress
    /// (för YouTube), och WebKit spärrar skript från hcres:// på en https-sida.
    func webfil(_ namn: String) -> String {
        (try? String(contentsOf: resursmapp.appendingPathComponent("web").appendingPathComponent(namn), encoding: .utf8)) ?? ""
    }

    /// Läser ramens bildpaket. Går det inte att läsa blir det ingen ram.
    func laddaPaket(_ m: RamMotiv) -> (RamMotiv, RamPaket?) {
        do {
            if let p = try laddaRam(m, rot: resursmapp.appendingPathComponent("ramar")) { return (m, p) }
        } catch {
            videoLog.write("ramen \(m.rawValue) kunde inte läsas: \(error)")
        }
        return (.ingen, nil)
    }

    /// JavaScript som ritar den aktuella ramen i sidan.
    func ramSkript() -> String {
        // Julramens små emblem ryms även på den smalaste listen.
        let grans = "hc.figurGrans = \(ram == .jul || ram == .vinter ? 0 : Int(minKortsidaForFigurer));"
        guard let p = ramPaket, let data = try? JSONEncoder().encode(p),
              let json = String(data: data, encoding: .utf8) else {
            return grans + " hc.sattRam(null, '');"
        }
        return grans + " hc.sattRam(\(json), 'hcres://app/ramar/\(ram.rawValue)/');"
    }

    /// Byter ram medan appen körs. Videon behåller storlek och mittpunkt, och fönstret hålls på skärmen.
    /// Anropas när inställningsrutan byter ram. Sparandet i UserDefaults gör rutan.
    func sattRam(_ m: RamMotiv) {
        let fran = kant
        let video = videoyta(fonster: window.frame.size, kant: fran).size
        (ram, ramPaket) = laddaPaket(m)
        // Videon behåller sin storlek, så den nya kanten (och marginalen) räknas från videon.
        let till = ramPaket.map { ytterkant($0, video: video) } ?? .ingen
        let nyMarginal = ramPaket.map { skaladMarginal($0, video: video) } ?? .ingen
        let skarm = window.screen?.visibleFrame ?? NSScreen.main?.visibleFrame ?? window.frame
        let r = ramfonster(fonster: window.frame, fran: fran, till: till, skarm: skarm,
                           proportion: aspectLocked ? aspect : nil, marginal: nyMarginal)
        // Proportionslåset först, så att AppKit inte rättar den nya storleken efter den gamla regeln.
        tillampaProportionslas()
        tillampaUtseende()
        window.setFrame(r, display: true)
        webView.evaluateJavaScript("if (window.hc) { \(ramSkript()) }")
    }

    /// Utan ram låser AppKit proportionerna (contentAspectRatio). Med ram gör windowWillResize det,
    /// eftersom det är videoytan och inte hela fönstret som ska följa videons proportioner.
    func tillampaProportionslas() {
        if aspectLocked && kant == .ingen {
            window.contentAspectRatio = aspect
        } else {
            window.contentResizeIncrements = NSSize(width: 1, height: 1)
        }
    }

    func windowWillResize(_ sender: NSWindow, to frameSize: NSSize) -> NSSize {
        guard sender === window, let p = ramPaket else { return frameSize }
        let nu = sender.frame.size
        let proportion = aspectLocked ? aspect : nil
        return storlekMedSkaladRam(p, foreslagen: frameSize) { k in
            dragenStorlek(foreslagen: frameSize, nuvarande: nu, proportion: proportion, kant: k)
        }
    }
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
#if TESTBYGGE
startaProvkorning(delegate)   // verktyg/Provkorning.swift, bara i testbygget (verktyg/testbygge.sh)
#endif
app.run()
