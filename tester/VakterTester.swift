import Foundation

func korVakterTester() {
    testVideoIdGiltigt()
    testListIdGiltigt()
    testKortad()
    testSpelarmeddelande()
    testOmladdningsvakt()
    testParseAvvisarOgiltigtId()
}

func testVideoIdGiltigt() {
    check(arGiltigtVideoId("abcdefghijk"), "videoId: elva tillåtna tecken godkänns")
    check(arGiltigtVideoId("A_b-C9d0E1f"), "videoId: _ och - godkänns")
    check(!arGiltigtVideoId("abcdefghij"), "videoId: tio tecken avvisas")
    check(!arGiltigtVideoId("abcdefghijkl"), "videoId: tolv tecken avvisas")
    check(!arGiltigtVideoId("abcdefghi\"k"), "videoId: citattecken avvisas")
    check(!arGiltigtVideoId("abc\"><scrip"), "videoId: html avvisas")
    check(!arGiltigtVideoId("abcdefghijk\n"), "videoId: radbrytning avvisas")
    check(!arGiltigtVideoId(""), "videoId: tom sträng avvisas")
}

func testListIdGiltigt() {
    check(arGiltigtListId("PLabc_DEF-123"), "listId: vanlig spellista godkänns")
    check(!arGiltigtListId(""), "listId: tom sträng avvisas")
    check(!arGiltigtListId("PL\"onload=x"), "listId: citattecken avvisas")
    check(!arGiltigtListId("PL&autoplay=1"), "listId: & avvisas")
}

func testKortad() {
    let lang = String(repeating: "å", count: 500)
    check(kortad(lang).count == 300, "kortad: 500 tecken blir 300")
    check(kortad("kort") == "kort", "kortad: kort text lämnas")
    check(kortad(String(repeating: "x", count: 300)).count == 300, "kortad: exakt 300 tecken lämnas")
}

func testSpelarmeddelande() {
    let ok = tolkaSpelarmeddelande(#"{"id":"abcdefghijk","titel":"T","kanal":"K"}"#)
    check(ok?.id == "abcdefghijk" && ok?.titel == "T" && ok?.kanal == "K", "spelarmeddelande: giltigt meddelande tolkas")
    check(tolkaSpelarmeddelande(#"{"id":"abc\"><script>","titel":"T"}"#) == nil, "spelarmeddelande: ogiltigt id avvisas")
    check(tolkaSpelarmeddelande("null") == nil, "spelarmeddelande: null ger nil")
    let lang = String(repeating: "a", count: 1000)
    let l = tolkaSpelarmeddelande(#"{"id":"abcdefghijk","titel":"\#(lang)","kanal":"\#(lang)"}"#)
    check(l?.titel.count == 300 && l?.kanal.count == 300, "spelarmeddelande: titel och kanal kortas till 300 tecken")
    let utan = tolkaSpelarmeddelande(#"{"id":"abcdefghijk"}"#)
    check(utan?.titel == "" && utan?.kanal == "", "spelarmeddelande: saknad titel och kanal blir tomma")
}

func testOmladdningsvakt() {
    var vakt = Omladdningsvakt()
    let t0 = Date(timeIntervalSince1970: 1_000_000)
    check(vakt.far(t0), "omladdning: första godkänns")
    check(vakt.far(t0.addingTimeInterval(1)), "omladdning: andra godkänns")
    check(vakt.far(t0.addingTimeInterval(2)), "omladdning: tredje godkänns")
    check(!vakt.far(t0.addingTimeInterval(3)), "omladdning: fjärde inom 10 s avvisas")
    check(!vakt.far(t0.addingTimeInterval(9.9)), "omladdning: fortfarande avvisad inom 10 s från den första")
    check(vakt.far(t0.addingTimeInterval(10.5)), "omladdning: godkänns igen när den första är äldre än 10 s")
}

func testParseAvvisarOgiltigtId() {
    check(parseYouTube("https://www.youtube.com/watch?v=abc\"><b>x") == nil, "parseYouTube: id med citattecken avvisas")
    check(parseYouTube("https://youtu.be/kort") == nil, "parseYouTube: för kort id avvisas")
    check(parseYouTube("https://www.youtube.com/watch?v=abcdefghijk")?.id == "abcdefghijk", "parseYouTube: giltigt id tolkas fortfarande")
}
