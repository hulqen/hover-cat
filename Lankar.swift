// Tolkning av YouTube-länkar. Ren logik utan gränssnitt, så att testerna kan kompilera filen.

import Foundation

struct Video {
    let id: String
    let list: String?
    let start: Int?
    var vertical = false   // Shorts är stående
}

func parseYouTube(_ input: String) -> Video? {
    let text = input.trimmingCharacters(in: .whitespacesAndNewlines)
    // Ett rent video-id (11 tecken)
    if text.range(of: #"^[A-Za-z0-9_-]{11}$"#, options: .regularExpression) != nil {
        return Video(id: text, list: nil, start: nil)
    }
    let withScheme = text.contains("://") ? text : "https://" + text
    guard let comps = URLComponents(string: withScheme),
          let host = comps.host?.lowercased() else { return nil }
    let query = comps.queryItems ?? []
    func q(_ name: String) -> String? { query.first { $0.name == name }?.value }
    let parts = comps.path.split(separator: "/").map(String.init)

    var id: String?
    if host.hasSuffix("youtu.be") {
        id = parts.first
    } else if host.contains("youtube") {
        if let v = q("v") {
            id = v
        } else if parts.count >= 2, ["embed", "live", "shorts", "v"].contains(parts[0]) {
            id = parts[1]
        }
    }
    guard let vid = id, arGiltigtVideoId(vid) else { return nil }

    // t=90, t=90s eller t=1m30s
    var start: Int?
    if let t = q("t") ?? q("start") {
        if let n = Int(t.trimmingCharacters(in: CharacterSet(charactersIn: "s"))) {
            start = n
        } else {
            var total = 0, num = ""
            for ch in t {
                if ch.isNumber { num.append(ch); continue }
                let n = Int(num) ?? 0
                switch ch {
                case "h": total += n * 3600
                case "m": total += n * 60
                case "s": total += n
                default: break
                }
                num = ""
            }
            start = total > 0 ? total : nil
        }
    }
    var video = Video(id: vid, list: q("list"), start: start)
    video.vertical = parts.first == "shorts"
    return video
}

/// Kort länk utan YouTubes spårningsparametrar. Behåller spellista och startposition.
func cleanURL(_ v: Video) -> String {
    var url = v.vertical ? "https://www.youtube.com/shorts/\(v.id)" : "https://www.youtube.com/watch?v=\(v.id)"
    var extra: [String] = []
    if let list = v.list { extra.append("list=\(list)") }
    if let s = v.start { extra.append("t=\(s)") }
    if !extra.isEmpty { url += (v.vertical ? "?" : "&") + extra.joined(separator: "&") }
    return url
}

/// Adressen till videons inbäddning. `tyst` lägger till mute=1, så att videon är tyst redan från start
/// och inget ljud hinner höras innan spelaren är klar. En spellista med otillåtna tecken hoppas över.
func embedAdress(_ v: Video, autoplay: Bool, tyst: Bool) -> String {
    var params = ["autoplay=\(autoplay ? 1 : 0)", "playsinline=1", "rel=0", "enablejsapi=1", "origin=https://hovercat.local"]
    if let list = v.list, arGiltigtListId(list) { params.append("list=\(list)") }
    if let s = v.start { params.append("start=\(s)") }
    if tyst { params.append("mute=1") }
    return "https://www.youtube.com/embed/\(v.id)?" + params.joined(separator: "&")
}
