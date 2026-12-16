// Samlingens egen ruta bredvid videorutan: en kantlös panel med en egen webbvy, som läser samling.js,
// skivback.* och vhs.*. Videons webbvy innehåller ingen samlingskod.
//
// Appen bestämmer här om samlingen är öppen (flaggan oppen). Sidan säger bara till när Johan stänger
// den med Esc eller stängknappen (meddelandet stang). Panelen är ett barnfönster till videorutan och
// flyttas därför med den, och AppDelegate.layoutPanel lägger den rätt när videorutan ändrar storlek.

import Cocoa
import WebKit

/// Kantlös panel som kan ta emot tangentbordet, så att piltangenterna når samlingen.
final class SamlingsPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    /// Esc som ingen annan tagit hand om, till exempel innan sidan laddats. NSPanel skulle annars stänga
    /// sig själv utan att appen får veta det.
    var avbryt: (() -> Void)?
    override func cancelOperation(_ sender: Any?) { avbryt?() }
}

/// Webbvy där första klicket gäller, även när det är videorutan som har tangentbordet.
/// Annars skulle första klicket på en skiva bara göra panelen aktiv.
final class SamlingsWebbvy: WKWebView {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

final class Samlingsfonster: NSObject, WKScriptMessageHandler, WKNavigationDelegate {
    /// Det som samlingen ska visa just nu: bokmärkena som JSON, utseendet och videon som spelas.
    typealias Innehall = (lista: String, vy: String, aktuellVideo: String?)

    private(set) var oppen = false
    private(set) var panel: SamlingsPanel?
    private(set) var webView: WKWebView?
    private let resurser: ResursHanterare
    private let sida: () -> String
    private let basadress: URL
    private let innehall: () -> Innehall
    /// Meddelanden från sidan (web/samling.js): valj, tabort, stang och bytVy.
    var meddelande: ((_ typ: String, _ obj: [String: Any]) -> Void)?
    /// Skript som väntar på att sidan ska bli klar.
    private var vantande: [String] = []
    private var sidanKlar = false
    private var omladdningar = Omladdningsvakt()
    /// Sidans process dog för ofta. Sidan laddas först när samlingen öppnas nästa gång.
    private var laddaVidOppning = false

    init(resurser: ResursHanterare, sida: @escaping () -> String, basadress: URL, innehall: @escaping () -> Innehall) {
        self.resurser = resurser
        self.sida = sida
        self.basadress = basadress
        self.innehall = innehall
    }

    // MARK: Öppna och stänga

    /// Öppnar rutan vid videorutan och ger den tangentbordet. Panelen och sidan byggs första gången.
    func oppna(vid fonster: NSWindow, ruta: NSRect, niva: NSWindow.Level, beteende: NSWindow.CollectionBehavior) {
        guard !oppen else { return }
        bygg()
        guard let panel, let webView else { return }
        if laddaVidOppning {
            laddaVidOppning = false
            ladda()
        }
        oppen = true
        panel.setFrame(ruta, display: false)
        fonster.addChildWindow(panel, ordered: .above)
        // Efter addChildWindow, som lägger till .ignoresCycle i beteendet.
        panel.level = niva
        panel.collectionBehavior = beteende
        NSApp.activate(ignoringOtherApps: true)
        panel.makeKeyAndOrderFront(nil)
        panel.makeFirstResponder(webView)
        kor(visaSkript())
    }

    /// Stänger rutan. Sidan och dess scrolläge finns kvar till nästa gång.
    func stang() {
        guard oppen, let panel else { return }
        oppen = false
        panel.parent?.removeChildWindow(panel)
        panel.orderOut(nil)
        kor("hc.stangSamling(true);")   // true: appen stänger själv, så sidan ska inte skicka stang
    }

    func placera(_ ruta: NSRect) {
        guard oppen, let panel, panel.frame != ruta else { return }
        panel.setFrame(ruta, display: true)
    }

    /// Under videons helskärm är rutan osynlig och släpper igenom musen, som videorutan (foljHelskarm).
    /// Den är fortfarande öppen och syns igen efteråt.
    func sattDold(_ dold: Bool) {
        panel?.alphaValue = dold ? 0 : 1
        panel?.ignoresMouseEvents = dold
    }

    func sattNiva(_ niva: NSWindow.Level, beteende: NSWindow.CollectionBehavior) {
        panel?.level = niva
        panel?.collectionBehavior = beteende
    }

    // MARK: Innehåll

    /// Bokmärkena har ändrats utanför samlingen. Bläddringsläget behålls.
    func listanAndrad() {
        guard oppen else { return }
        kor("hc.uppdateraSamling(\(innehall().lista));")
    }

    /// Utseendet har bytts i inställningsrutan. Bläddringsläget behålls.
    func vynAndrad() {
        guard oppen else { return }
        kor("hc.bytSamlingsvy('\(innehall().vy)');")
    }

    private func visaSkript() -> String {
        let i = innehall()
        let aktuell = i.aktuellVideo.flatMap { arGiltigtVideoId($0) ? "'\($0)'" : nil } ?? "null"
        return "hc.visaSamling(\(i.lista), '\(i.vy)', \(aktuell));"
    }

    private func kor(_ skript: String) {
        if sidanKlar { webView?.evaluateJavaScript(skript) } else { vantande.append(skript) }
    }

    // MARK: Uppbyggnad

    private func bygg() {
        guard panel == nil else { return }
        let p = SamlingsPanel(contentRect: NSRect(x: 0, y: 0, width: 420, height: 320),
                              styleMask: [.borderless], backing: .buffered, defer: false)
        p.isOpaque = false
        p.backgroundColor = .clear
        p.hasShadow = true
        p.hidesOnDeactivate = false
        p.isMovable = false
        p.isReleasedWhenClosed = false
        p.avbryt = { [weak self] in self?.meddelande?("stang", [:]) }

        // Sidan har https-adress, så omslagen läses via hcres:// på samma sätt som i videons sida.
        let config = WKWebViewConfiguration()
        config.setURLSchemeHandler(resurser, forURLScheme: "hcres")
        config.userContentController.add(self, name: "hcSamling")
        let w = SamlingsWebbvy(frame: NSRect(x: 0, y: 0, width: 420, height: 320), configuration: config)
        w.autoresizingMask = [.width, .height]
        w.setValue(false, forKey: "drawsBackground")
        w.navigationDelegate = self
        w.wantsLayer = true
        w.layer?.cornerRadius = 9
        w.layer?.masksToBounds = true
        p.contentView = w
        panel = p
        webView = w
        ladda()
    }

    private func ladda() {
        sidanKlar = false
        webView?.loadHTMLString(sida(), baseURL: basadress)
    }

    // MARK: WKScriptMessageHandler

    func userContentController(_ u: WKUserContentController, didReceive message: WKScriptMessage) {
        guard message.frameInfo.isMainFrame,
              let text = message.body as? String, let data = text.data(using: .utf8),
              let obj = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
              let typ = obj["typ"] as? String else { return }
        meddelande?(typ, obj)
    }

    // MARK: WKNavigationDelegate

    /// Bara rutans egen sida får laddas, så att till exempel en länk som dras till rutan inte ersätter den.
    func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction,
                 decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
        decisionHandler(navigationAction.request.url == basadress ? .allow : .cancel)
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        sidanKlar = true
        let skript = vantande
        vantande = []
        skript.forEach { webView.evaluateJavaScript($0) }
    }

    /// Dör sidans process laddas den om. Är rutan öppen visas samlingen igen. Dör processen för ofta
    /// stängs rutan och sidan laddas först vid nästa öppning, så att omladdningen inte går i en evig slinga.
    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
        vantande = []
        guard omladdningar.far() else {
            sidanKlar = false
            laddaVidOppning = true
            meddelande?("stang", [:])
            return
        }
        if oppen { vantande = [visaSkript()] }
        ladda()
    }
}
