// Volymens logik utan gränssnitt, så att testerna kan kompilera filen.

import Foundation

/// Volymreglagets bredd i listen, inklusive luften till knappen bredvid.
let volymreglagetsBredd: CGFloat = 72

/// Volymen som heltal 0–100, YouTubes skala.
func klampadVolym(_ v: Double) -> Int {
    v.isFinite ? Int(min(100, max(0, v)).rounded()) : 100
}

/// I en smal list behövs platsen till knapparna och länkfältet. Då ändras volymen med scroll över högtalaren.
func volymreglagetFarPlats(listbredd: CGFloat) -> Bool { listbredd >= 380 }

func ljudsymbol(tyst: Bool, volym: Int) -> String {
    if tyst { return "speaker.slash.fill" }
    if volym == 0 { return "speaker.fill" }
    return volym < 50 ? "speaker.wave.1.fill" : "speaker.wave.2.fill"
}
