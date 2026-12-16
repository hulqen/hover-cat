import Foundation

func korLankTester() {
    testEmbedAdress()
    testParseShorts()
    testCleanURLTarBortSparning()
}

func testParseShorts() {
    let v = parseYouTube("https://www.youtube.com/shorts/abcdefghijk")
    check(v?.id == "abcdefghijk", "parseYouTube: shorts ger rätt id")
    check(v?.vertical == true, "parseYouTube: shorts ger vertical true")
}

func testCleanURLTarBortSparning() {
    guard let v = parseYouTube("https://www.youtube.com/watch?v=abcdefghijk&si=SPARNING&t=90") else {
        check(false, "cleanURL: länken kunde tolkas")
        return
    }
    let url = cleanURL(v)
    check(!url.contains("si="), "cleanURL: si= försvinner")
    check(url.contains("t=90"), "cleanURL: t=90 behålls")
}

/// Är ljudet avstängt ska videon starta tyst redan i adressen, så att inget ljud hinner höras innan spelaren är klar.
func testEmbedAdress() {
    let v = Video(id: "aqz-KE-bpKQ", list: nil, start: nil)
    let tyst = embedAdress(v, autoplay: true, tyst: true)
    check(tyst.contains("mute=1"), "embedAdress: tyst video har mute=1")
    check(tyst.hasPrefix("https://www.youtube.com/embed/aqz-KE-bpKQ?"), "embedAdress: börjar med videons inbäddning")
    check(!embedAdress(v, autoplay: true, tyst: false).contains("mute"), "embedAdress: video med ljud har ingen mute-parameter")
    check(embedAdress(v, autoplay: true, tyst: false).contains("autoplay=1"), "embedAdress: autoplay=1 när videon ska starta")
    check(embedAdress(v, autoplay: false, tyst: true).contains("autoplay=0"), "embedAdress: omladdning utan autoplay")
    check(embedAdress(v, autoplay: false, tyst: true).contains("mute=1"), "embedAdress: omladdning utan autoplay är också tyst")
    for del in ["playsinline=1", "rel=0", "enablejsapi=1", "origin=https://hovercat.local"] {
        check(embedAdress(v, autoplay: true, tyst: false).contains(del), "embedAdress: innehåller \(del)")
    }
    let lista = Video(id: "aqz-KE-bpKQ", list: "PLabc_-1", start: 42)
    let a = embedAdress(lista, autoplay: true, tyst: true)
    check(a.contains("list=PLabc_-1") && a.contains("start=42") && a.contains("mute=1"), "embedAdress: spellista, start och mute")
    let trasig = Video(id: "aqz-KE-bpKQ", list: "a\"><script>", start: nil)
    check(!embedAdress(trasig, autoplay: true, tyst: false).contains("list="), "embedAdress: otillåten spellista hoppas över")
}
