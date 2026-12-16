import Foundation

func korVolymTester() {
    check(klampadVolym(-5) == 0, "volym: under 0 blir 0")
    check(klampadVolym(140) == 100, "volym: över 100 blir 100")
    check(klampadVolym(42.4) == 42, "volym: avrundas till heltal")
    check(klampadVolym(.nan) == 100, "volym: ogiltigt värde ger full volym")
    check(volymreglagetFarPlats(listbredd: 480), "volym: reglaget syns i standardbredden")
    check(!volymreglagetFarPlats(listbredd: 300), "volym: reglaget döljs i en smal list")
    check(ljudsymbol(tyst: true, volym: 80) == "speaker.slash.fill", "volym: tyst har överstruken högtalare")
    check(ljudsymbol(tyst: false, volym: 0) == "speaker.fill", "volym: noll har högtalare utan vågor")
    check(ljudsymbol(tyst: false, volym: 30) == "speaker.wave.1.fill", "volym: låg har en våg")
    check(ljudsymbol(tyst: false, volym: 100) == "speaker.wave.2.fill", "volym: hög har två vågor")
}
