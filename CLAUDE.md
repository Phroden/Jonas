# Jonas

Klientene til skjermloggen i Herah (herah.frodewerner.no): `mac/` (Swift, én fil, bygges med `mac/install.sh`), `windows/` (Windows PowerShell 5.1 + WinForms)
og `browser/` (Manifest V3-utvidelse for Chromium-nettlesere). Serverdelen (`api/skjerm.ts`, tabellene, MCP-verktøyene) ligger i Herah-repoet `Phroden/data` (privat).
Repoet er **offentlig**: ingen nøkler, adresser til private tjenester, elevnavn eller andre personopplysninger – heller ikke i commit-meldinger.

## Regler
- Alt brukeren ser, er på norsk.
- Programmene snakker bare med `POST /api/skjerm/logg` og `POST /api/skjerm/glem` (se README). Reglene (`regler`) og rensemønstrene (`rensing`) kommer fra Herah –
  ingen egne kopier, og ingenting registreres før de er hentet. Gamle versjoner kjører hos brukeren, så svaret må tolkes tolerant (manglende felt = behold det forrige).
- Personvern før alt: ingen skjermbilder eller tastetrykk; private nettleservinduer sendes aldri; adresser uten `?`/`#`; titler renses før sending; pause, «Glem siste 15 min»
  og «Vis det Jonas har sendt» finnes i alle tre.
- `windows/*.ps1` lagres som UTF-8 **med BOM** (ellers viser Windows PowerShell 5.1 æøå feil) og må virke i PowerShell 5.1 (ingen `??`, `?:` eller andre 7-ting).
- `browser/lib.js` er rene funksjoner uten nettleser-API (testes med Deno). `"incognito": "not_allowed"` i manifestet skal aldri fjernes.
- Mac: macOS 13+, Swift 5-modus, ad hoc-signert lokalt (tillatelsen til Tilgjengelighet må kanskje gis på nytt etter oppdatering).

## Test
- `deno test test/` – utvidelsens hjelpefunksjoner.
- `pwsh -File test/parse.ps1` – syntakssjekk av PowerShell-skriptene.
- GitHub Actions (`.github/workflows/test.yml`) kjører Deno-testene, typesjekker Swift på macOS og sjekker PowerShell-skriptene i Windows PowerShell 5.1 på Windows.
