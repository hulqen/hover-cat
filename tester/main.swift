// Minimalt testprogram för Hover Cat. Kör med: bash tester/kor.sh
// Varje testfil har en funktion kor…Tester() som anropas härifrån.

import Foundation

var antalFel = 0
var antalKontroller = 0

func check(_ ok: Bool, _ namn: String, file: StaticString = #file, line: UInt = #line) {
    antalKontroller += 1
    if ok {
        print("PASS  \(namn)")
    } else {
        antalFel += 1
        print("FAIL  \(namn)  (\(file):\(line))")
    }
}

korLankTester()
korGeometriTester()
korBokmarkesTester()
korRamTester()
korVakterTester()
korVolymTester()

print("\(antalKontroller) kontroller, \(antalFel) fel")
exit(antalFel == 0 ? 0 : 1)
