// Inställningsrutan: flikarna Ram, Samling och Om. Ersätter den gamla Om-rutan.
// Filen känner inte till AppDelegate. Ett byte sparas i UserDefaults och meddelas med
// notisen hcInstallningAndrad, som AppDelegate lyssnar på.

import AppKit

final class Installningsfonster: NSWindowController {
    enum Flik: Int { case ram = 0, samling, om }

    /// Skickas efter varje byte. userInfo["nyckel"] är "ram" eller "samlingsvy".
    static let andrad = Notification.Name("hcInstallningAndrad")

    private let flikar = NSTabView()
    private var ramVal: [RamMotiv: NSButton] = [:]
    private let samlingsval = NSSegmentedControl(labels: ["Skivback", "VHS-hylla"], trackingMode: .selectOne,
                                                 target: nil, action: nil)

    init() {
        let f = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 460, height: 564),
                         styleMask: [.titled, .closable], backing: .buffered, defer: false)
        f.title = "Inställningar"
        f.isReleasedWhenClosed = false
        // Videorutan kan ligga på .floating. Rutan ska alltid synas ovanför den.
        f.level = .modalPanel
        super.init(window: f)
        bygg()
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) används inte") }

    /// Öppnar rutan på en viss flik och läser om de sparade valen.
    func visa(flik: Flik) {
        uppdateraFranSparat()
        flikar.selectTabViewItem(at: flik.rawValue)
        window?.center()
        NSApp.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(nil)
        window?.level = .modalPanel
    }

    // MARK: Uppbyggnad

    private func bygg() {
        guard let content = window?.contentView else { return }
        flikar.translatesAutoresizingMaskIntoConstraints = false
        content.addSubview(flikar)
        NSLayoutConstraint.activate([
            flikar.leadingAnchor.constraint(equalTo: content.leadingAnchor, constant: 12),
            flikar.trailingAnchor.constraint(equalTo: content.trailingAnchor, constant: -12),
            flikar.topAnchor.constraint(equalTo: content.topAnchor, constant: 12),
            flikar.bottomAnchor.constraint(equalTo: content.bottomAnchor, constant: -12),
        ])
        for (titel, vy) in [("Ram", byggRam()), ("Samling", byggSamling()), ("Om", byggOm())] {
            let item = NSTabViewItem(identifier: titel)
            item.label = titel
            item.view = vy
            flikar.addTabViewItem(item)
        }
        uppdateraFranSparat()
    }

    private func etikett(_ text: String, storlek: CGFloat = 12, fet: Bool = false, grå: Bool = false) -> NSTextField {
        let t = NSTextField(wrappingLabelWithString: text)
        t.font = fet ? .boldSystemFont(ofSize: storlek) : .systemFont(ofSize: storlek)
        if grå { t.textColor = .secondaryLabelColor }
        return t
    }

    private func byggRam() -> NSView {
        let kolumn = NSStackView()
        kolumn.orientation = .vertical
        kolumn.alignment = .leading
        kolumn.spacing = 8
        kolumn.edgeInsets = NSEdgeInsets(top: 12, left: 12, bottom: 12, right: 12)
        kolumn.addArrangedSubview(etikett("Ramen läggs runt videon och byts direkt.", grå: true))
        for m in RamMotiv.allCases {
            let knapp = NSButton(radioButtonWithTitle: m.namn, target: self, action: #selector(ramVald(_:)))
            knapp.identifier = NSUserInterfaceItemIdentifier(m.rawValue)
            ramVal[m] = knapp
            let bild = NSImageView(image: Self.forhandsbild(m))
            bild.imageScaling = .scaleProportionallyUpOrDown
            bild.wantsLayer = true
            bild.layer?.cornerRadius = 4
            bild.layer?.masksToBounds = true
            bild.widthAnchor.constraint(equalToConstant: 96).isActive = true
            bild.heightAnchor.constraint(equalToConstant: 54).isActive = true
            knapp.widthAnchor.constraint(greaterThanOrEqualToConstant: 190).isActive = true
            let rad = NSStackView(views: [knapp, bild])
            rad.orientation = .horizontal
            rad.alignment = .centerY
            rad.spacing = 12
            kolumn.addArrangedSubview(rad)
        }
        return kolumn
    }

    private func byggSamling() -> NSView {
        samlingsval.target = self
        samlingsval.action = #selector(samlingsvalAndrat(_:))
        samlingsval.segmentStyle = .rounded
        let kolumn = NSStackView(views: [
            etikett("Så ser bokmärkessamlingen ut när du öppnar den med ⌘B.", grå: true),
            samlingsval,
        ])
        kolumn.orientation = .vertical
        kolumn.alignment = .leading
        kolumn.spacing = 12
        kolumn.edgeInsets = NSEdgeInsets(top: 12, left: 12, bottom: 12, right: 12)
        return kolumn
    }

    private func byggOm() -> NSView {
        let info = Bundle.main.infoDictionary ?? [:]
        let version = info["CFBundleShortVersionString"] as? String ?? "?"
        let bygge = info["CFBundleVersion"] as? String ?? "?"

        let ikon = NSImageView(image: NSApp.applicationIconImage ?? NSImage())
        ikon.widthAnchor.constraint(equalToConstant: 96).isActive = true
        ikon.heightAnchor.constraint(equalToConstant: 96).isActive = true

        let namn = etikett("Hover Cat", storlek: 20, fet: true)
        let ver = etikett("Version \(version) (\(bygge))", grå: true)
        let gjord = etikett("Gjord av Johan Wallén tillsammans med Claude (Anthropic), hösten 2026.")
        gjord.alignment = .center
        gjord.preferredMaxLayoutWidth = 360

        let kolumn = NSStackView(views: [ikon, namn, ver, gjord])
        kolumn.orientation = .vertical
        kolumn.alignment = .centerX
        kolumn.spacing = 10
        kolumn.setCustomSpacing(18, after: ver)
        kolumn.edgeInsets = NSEdgeInsets(top: 24, left: 12, bottom: 12, right: 12)
        return kolumn
    }

    // MARK: Förhandsbilder

    /// ramar/<motiv>/forhand.png om den finns, annars forhand.svg. Ingen ram och saknade bilder ritas i kod.
    static func forhandsbild(_ m: RamMotiv) -> NSImage {
        if m != .ingen, let mapp = Bundle.main.resourceURL?.appendingPathComponent("ramar/\(m.rawValue)") {
            for namn in ["forhand.png", "forhand.svg"] {
                let url = mapp.appendingPathComponent(namn)
                if FileManager.default.fileExists(atPath: url.path), let b = NSImage(contentsOf: url) { return b }
            }
        }
        let storlek = NSSize(width: 96, height: 54)
        return NSImage(size: storlek, flipped: false) { r in
            NSColor(white: 0.16, alpha: 1).setFill()
            r.fill()
            NSColor(white: 0.45, alpha: 1).setStroke()
            let rand = NSBezierPath(rect: r.insetBy(dx: 0.5, dy: 0.5))
            rand.lineWidth = 1
            rand.stroke()
            if m != .ingen {
                let t = NSAttributedString(string: m.namn, attributes: [.font: NSFont.systemFont(ofSize: 9),
                                                                         .foregroundColor: NSColor.lightGray])
                let s = t.size()
                t.draw(at: NSPoint(x: (r.width - s.width) / 2, y: (r.height - s.height) / 2))
            }
            return true
        }
    }

    // MARK: Val

    /// Visar de sparade valen. Anropas också när samlingens växlare byter utseende.
    func uppdateraFranSparat() {
        let sparad = RamMotiv.sparat
        for (m, knapp) in ramVal { knapp.state = m == sparad ? .on : .off }
        samlingsval.selectedSegment = UserDefaults.standard.string(forKey: "samlingsvy") == "vhs" ? 1 : 0
    }

    @objc private func ramVald(_ s: NSButton) {
        guard let id = s.identifier?.rawValue, let m = RamMotiv(rawValue: id) else { return }
        for (andra, knapp) in ramVal { knapp.state = andra == m ? .on : .off }
        if m == RamMotiv.sparat { return }
        UserDefaults.standard.set(m.rawValue, forKey: "ram")
        NotificationCenter.default.post(name: Self.andrad, object: self, userInfo: ["nyckel": "ram"])
    }

    @objc private func samlingsvalAndrat(_ s: NSSegmentedControl) {
        let vy = s.selectedSegment == 1 ? "vhs" : "skivback"
        if vy == (UserDefaults.standard.string(forKey: "samlingsvy") ?? "skivback") { return }
        UserDefaults.standard.set(vy, forKey: "samlingsvy")
        NotificationCenter.default.post(name: Self.andrad, object: self, userInfo: ["nyckel": "samlingsvy"])
    }
}
