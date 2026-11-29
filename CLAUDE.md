# Jonas

Klientene til skjermloggen i Herah (herah.frodewerner.no): `mac/` (Swift, én fil, bygges med `mac/install.sh`), `windows/` (Windows PowerShell 5.1 + WinForms)
og `browser/` (Manifest V3-utvidelse for Chromium-nettlesere). Serverdelen (`api/skjerm.ts`, tabellene, MCP-verktøyene) ligger i Herah-repoet `Phroden/data` (privat).
Repoet er **offentlig**: ingen nøkler, adresser til private tjenester, elevnavn eller andre personopplysninger – heller ikke i commit-meldinger.

## Regler
- Alt brukeren ser, er på norsk.
- Programmene snakker bare med `POST /api/skjerm/logg` og `POST /api/skjerm/glem` (se README). Reglene (`regler`) og rensemønstrene (`rensing`) kommer fra Herah –
  ingen egne kopier, og ingenting registreres før de er hentet. Gamle versjoner kjører hos brukeren, så svaret må tolkes tolerant (manglende felt = behold det forrige).
  **Streng rensing:** mangler mønstrene, eller kan ett av dem ikke brukes (eller rensingen feiler), sendes ingen titler eller tekst – bare programnavn – og programmet sier fra.
- «Husk dette vinduet» (Windows: Win+Shift+J, ellers Ctrl+Alt+Shift+J; `Invoke-Remember`): bilde av vinduet foran → Windows.Media.Ocr → renset tekst som `text` i én oppføring.
  Bare når brukeren trykker; bildet lagres aldri. Aldri nettlesere, `bare_program` eller `skjul`, og ikke i pause, når loggen er av eller rensingen ikke virker.
  «Følg dette vinduet» (`Start-Follow`/`Invoke-FollowTick`, valgt ved å klikke meldingen eller i menyen): samme vindu (handle + tittel) leses på nytt hvert 10. min
  bare når det er foran og brukeren er aktiv, og sendes bare når teksten er endret; ett vindu, bare i minnet; stopper når vinduet lukkes, «Slutt å følge» eller «Glem siste 15 min».
- Ikonet er logoen (hunden med halsbånd, `logo/jonas.png`): på Windows er den fila `windows/jonas.png` (32 × 32) ved siden av skriptet, kopiert av `install.ps1` – **aldri base64 inne i skriptet**, for det fikk Windows Defender til å melde virus (`$JonasPng`, `New-JonasIcon`: gråtonet ved av/pause, prikk grønn/gul/rød; øyet er bare reserve), i utvidelsen `browser/icons/`. Mac beholder øyet (menylinjen vil ha enfargede ikoner). `test/icon.ps1` lager ikonene på Windows.
- «Spør Jonas» (Windows: Ctrl+Shift+Mellomrom, ellers Ctrl+Alt+Shift+Mellomrom; `Open-Finn -Ask`) åpner panelet med `&spor=1` (markøren i spørsmålsfeltet). Selve spørsmålet besvares i Herah – programmet sender ingenting ekstra.
- «Ikke følg «Program»» (Windows-menyen, `Set-Ignored`/`Test-Ignored`): programmet som sist var foran (`$script:LastApp`) legges i `ikke_folg` i config.json og behandles som `skjul` i `Get-Mode` (bare på denne PC-en); usendte oppføringer fra det kastes, pågående og «Følg» stoppes. «Følges ikke» i menyen slår på igjen. Menyklikk bruker `Tag`, ikke `GetNewClosure` (da ser ikke klikket skriptets funksjoner). `test/ignore.ps1` tester det (også uten Windows).
- `pause_til` i svaret = pause satt i Herah: vis «Pause fra Herah til kl. …» (manglende felt = ingen pause).
- Venstreklikk på ikonet (Windows, `Open-Finn`) åpner Herah-siden `#/jonas/finn?vindu=1` (Jonas-panelet i vindusmodus: uten Herahs sidemeny, tittel «Jonas») som app-vindu (`--app=`) i Vivaldi, ellers Edge.
  Nettleseren ignorerer `--window-size` når den kjører fra før, så `JonasWindow.Find`/`Place` finner vinduet på tittelen og legger det nede ved ikonet (460 × 720 etter DPI); er det åpent fra før, hentes det fram. Programmene leser aldri
  fra Herah selv – søket bruker brukerens innlogging i nettleseren, og enhetsnøkkelen kan bare sende.
- Personvern før alt: ingen skjermbilder sendes eller lagres (bare det lokale bildet «Husk dette vinduet» leser tekst fra, og det kastes med en gang), ingen tastetrykk; private nettleservinduer sendes aldri; adresser uten `?`/`#`; titler renses før sending; pause, «Glem siste 15 min»
  og «Vis det Jonas har sendt» finnes i alle tre.
- `windows/*.ps1` lagres som UTF-8 **med BOM** (ellers viser Windows PowerShell 5.1 æøå feil) og må virke i PowerShell 5.1 (ingen `??`, `?:` eller andre 7-ting).
- `browser/lib.js` er rene funksjoner uten nettleser-API (testes med Deno). `"incognito": "not_allowed"` i manifestet skal aldri fjernes.
- Mac: macOS 13+, Swift 5-modus, ad hoc-signert lokalt (tillatelsen til Tilgjengelighet må kanskje gis på nytt etter oppdatering).

## Test
- `deno test test/` – utvidelsens hjelpefunksjoner.
- `pwsh -File test/parse.ps1` – syntakssjekk av PowerShell-skriptene. `test/ocr.ps1` prøver tekstgjenkjenningen (bare på Windows; hoppes over uten). `test/icon.ps1` lager ikonene (bare på Windows). `test/ignore.ps1` tester «Ikke følg» (virker også i pwsh på Linux/Mac). `test/compile.ps1` kompilerer C#-koden i `Add-Type` (bare på Windows) – en feil der stopper Jonas ved oppstart.
- GitHub Actions (`.github/workflows/test.yml`) kjører Deno-testene, typesjekker Swift på macOS og sjekker PowerShell-skriptene i Windows PowerShell 5.1 på Windows.
