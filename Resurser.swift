// Det egna URL-schemat hcres:// som webbsidan läser ramens skript, stilar och bilder från.
//
// - hcres://app/<sökväg> läser från appens Resources (web/, ramar/).
// - hcres://omslag/<id>.jpg läser från omslagsmappen.
// Sökvägar med .. ger 404, liksom allt som hamnar utanför mappen.

import Foundation
import WebKit

final class ResursHanterare: NSObject, WKURLSchemeHandler {
    let resurser: URL
    let omslag: URL

    init(resurser: URL, omslag: URL) {
        self.resurser = resurser.standardizedFileURL
        self.omslag = omslag.standardizedFileURL
    }

    private static let mimetyper = [
        "html": "text/html; charset=utf-8", "js": "text/javascript; charset=utf-8",
        "css": "text/css; charset=utf-8", "json": "application/json; charset=utf-8",
        "svg": "image/svg+xml", "png": "image/png", "jpg": "image/jpeg", "jpeg": "image/jpeg",
    ]

    /// Filen som en hcres-adress pekar på, eller nil om adressen inte är tillåten.
    func fil(for url: URL) -> URL? {
        guard url.scheme == "hcres", let vard = url.host else { return nil }
        // url.path avkodar %2e%2e till .., så kontrollen fångar även kodade punkter.
        let delar = url.path.split(separator: "/").map(String.init)
        guard !delar.isEmpty, !delar.contains(where: { $0 == ".." || $0 == "." }) else { return nil }
        let mapp: URL
        switch vard {
        case "app": mapp = resurser
        case "omslag":
            guard delar.count == 1 else { return nil }
            mapp = omslag
        default: return nil
        }
        let fil = delar.reduce(mapp) { $0.appendingPathComponent($1) }.standardizedFileURL
        guard fil.path.hasPrefix(mapp.path + "/") else { return nil }
        return fil
    }

    /// Svaret på en hcres-adress: 200 med filens innehåll, eller 404.
    func svar(for url: URL) -> (HTTPURLResponse, Data) {
        guard let fil = fil(for: url), let data = try? Data(contentsOf: fil) else {
            return (HTTPURLResponse(url: url, statusCode: 404, httpVersion: "HTTP/1.1", headerFields: nil)!, Data())
        }
        let typ = Self.mimetyper[fil.pathExtension.lowercased()] ?? "application/octet-stream"
        let huvud = ["Content-Type": typ, "Content-Length": "\(data.count)", "Cache-Control": "no-cache"]
        return (HTTPURLResponse(url: url, statusCode: 200, httpVersion: "HTTP/1.1", headerFields: huvud)!, data)
    }

    func webView(_ webView: WKWebView, start urlSchemeTask: WKURLSchemeTask) {
        guard let url = urlSchemeTask.request.url else {
            urlSchemeTask.didFailWithError(URLError(.badURL))
            return
        }
        let (svar, data) = svar(for: url)
        urlSchemeTask.didReceive(svar)
        urlSchemeTask.didReceive(data)
        urlSchemeTask.didFinish()
    }

    func webView(_ webView: WKWebView, stop urlSchemeTask: WKURLSchemeTask) {}
}
