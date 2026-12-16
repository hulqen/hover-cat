<p align="center"><img src="AppIcon.png" width="128" alt="Hover Cats appikon"></p>

# Hover Cat

Hover Cat är en liten Mac-app som visar YouTube-videor i en ruta ovanpå alla andra fönster. Du klistrar in en länk och fortsätter arbeta medan videon spelar. Runt videon kan du lägga en tecknad ram, till exempel en gammal tv-apparat eller en hylla med sovande katter.

<p align="center">
  <img src="ramar/katter/forhand.png" width="320" alt="Ramen Katter: en trähylla med två sovande katter och ett garnnystan">
  <img src="ramar/vinter/forhand.png" width="320" alt="Ramen Jul i salongen: en röd ram med julkulor och en sovande katt">
</p>

## Det här kan appen

- **Videon ligger överst.** Rutan syns ovanpå andra fönster. Med häftstiftet gör du den till ett vanligt fönster.
- **Vanliga videor, Shorts och spellistor.** Appen tar emot länkar från youtube.com och youtu.be, även med starttid.
- **Samlingen.** Spara videor med bokmärket och bläddra bland dem som skivor i en skivback eller som kassetter i en VHS-hylla.
- **Ramar.** Välj mellan Tv-apparat, Fönster med krukväxter, Djungel, Katter, Art deco-jul och Jul i salongen, eller ingen ram alls.
- **Ljud.** Stäng av ljudet eller ändra volymen i listen. Valen gäller alla videor.
- **Storlek.** Rutan följer videons proportioner. Öppna hänglåset om du vill ha fri form.

## Installera

Du behöver en Mac med macOS 13 eller senare och Apples Command Line Tools. Det finns ingen färdig app att ladda ner, så du bygger den själv. Saknar du Command Line Tools installerar du dem så här:

```bash
xcode-select --install
```

Hämta sedan koden och bygg appen:

```bash
git clone https://github.com/hulqen/hover-cat.git
cd hover-cat
bash bygg.sh
```

Skriptet bygger appen, lägger den i `~/Applications` och öppnar den. Om Hover Cat redan är igång stänger skriptet den först. Vill du bygga utan att installera kör du `bash bygg.sh --bara-bygg`.

## Använda appen

För musen över rutan så visas listen med länkfältet och knapparna. Klistra in en YouTube-länk och tryck Enter.

| Det du vill göra | Så gör du |
|---|---|
| Flytta rutan | Dra i videon, men inte i den nedersta kontrollraden |
| Ändra storlek | Dra i kanten |
| Ändra volymen | Dra i reglaget, eller scrolla över högtalaren |
| Hoppa till länkfältet | ⌘L |
| Öppna eller stänga samlingen | ⌘B |
| Bläddra i samlingen | Piltangenterna eller scroll, Enter spelar |
| Ta bort en video ur samlingen | Högerklicka på den |
| Byta ram eller utseende på samlingen | ⌘, |
| Avsluta | ⌘Q |

Volymreglaget döljs när rutan är smal. Då ändrar du volymen genom att scrolla över högtalaren.

## Data och integritet

Samlingen sparas på din Mac i `~/Library/Application Support/HoverCat`. Appen skriver också en logg i `~/Library/Logs/HoverCat.log`, där bland annat titlarna på videor du spelar finns med.

Videorna spelas i YouTubes inbäddade spelare. Appen hämtar också titlar och omslagsbilder från YouTube. Den har ingen egen server.

## För dig som vill ändra i koden

Appen är skriven i Swift med AppKit och WKWebView. Samlingen och ramarna ritas med vanlig JavaScript och CSS. Kod, kommentarer och gränssnitt är på svenska.

| Plats | Innehåll |
|---|---|
| `main.swift` | Fönstren, listen och spelaren |
| `Lankar.swift`, `Geometri.swift`, `Bokmarken.swift`, `Volym.swift`, `Vakter.swift` | Logik som testas |
| `web/` | Spelarbryggan, samlingen och ramarnas ritning |
| `ramar/` | En mapp per ram, med bilder och måtten i `ram.json` |
| `verktyg/ramverkstad/` | Ett lokalt webbverktyg där du placerar ramarnas figurer |
| `tester/` | Enhetstester |

Kör testerna:

```bash
bash tester/kor.sh
```

Bygg en separat testversion, som aldrig spelar ljud och inte rör din egen samling:

```bash
bash verktyg/testbygge.sh
```

Testversionen hamnar i `/tmp/hovercat-test`. Den kör ett provmanus när du öppnar den och avslutar sig själv efteråt.

## Känd begränsning

Om du ändrar volymen i YouTubes egen kontroll följer reglaget i Hover Cat inte med.

## Om projektet

Johan Wallén har gjort Hover Cat tillsammans med Claude från Anthropic. Projektet har ingen koppling till YouTube eller Google.

## Licens

Hover Cat har MIT-licens. Du får använda, ändra och sprida koden så länge licenstexten följer med. Hela texten står i [LICENSE](LICENSE).
