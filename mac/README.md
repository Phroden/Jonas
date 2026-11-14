# Herah Skjerm (Mac)

En liten app i menylinjen som sender **skjermloggen** til Herah: hvilket program som er foran, vindustittelen og adressen i nettleseren, med tid.
Ingen skjermbilder, ingen tastetrykk, ingen tekst fra vinduene. Claude kan lese loggen gjennom KI-koblingen (verktøyet `skjermlogg`) når du har slått det på.

## Installere

1. Lag en enhet i Herah: **Apper → Skjermlogg → Legg til enhet** (type Mac). Kopier nøkkelen (`fws_…`). Den vises bare én gang.
2. Last ned denne mappen og kjør i Terminal:
   ```
   bash mac/install.sh
   ```
   Første gang ber macOS om å installere Command Line Tools. Kjør skriptet på nytt når det er ferdig.
3. Appen åpner «Koble til Herah». Lim inn adressen (`https://herah.frodewerner.no`) og nøkkelen.
4. Gi tillatelse under **Systeminnstillinger → Personvern og sikkerhet → Tilgjengelighet** (vindustitler). Første gang du bruker Safari/Chrome/Edge/Brave,
   spør macOS om appen får styre nettleseren (for adressen). Sier du nei, sendes bare programnavn og tittel.
5. Slå på **Start ved innlogging** i menyen (øyet i menylinjen).
6. Slå på loggen i Herah (**Lagre det enhetene sender**). Til da sendes ingenting.

## Menyen

- Status: hva som logges nå, pause, eller hvorfor ingenting logges
- **Pause 15 min / 1 time / til i morgen**, **Fortsett nå**
- **Glem siste 15 min**: sletter det Macen har sendt de siste 15 minuttene (nøkkelen kan bare slette sine egne siste minutter, aldri lese noe)
- **Åpne Skjermlogg i Herah**, **Koble til Herah …**, **Start ved innlogging**

## Personvern

- Passordbehandlere, bank/BankID/Vipps, offentlige tjenester og helse, skolesystemer med elevdata (Klassekart, Visma InSchool, Vigilo, itslearning,
  Feide …) og Herah selv sendes aldri. Meldinger, e-post og Teams sendes bare som programnavn. Egne regler lager du i Herah. De gjelder både på Macen og i Herah,
  også for det som allerede er lagret.
- Private vinduer i Chrome, Edge og Brave sendes aldri. **Safari sier ikke fra om private vinduer.** Bruk pause der.
- Ingenting registreres når du er borte (5 min uten mus/tastatur), når skjermen er låst, i pause, eller når loggen er av i Herah.
- Adresser sendes uten det som står etter `?` og `#`. Herah fjerner i tillegg e-post, telefon, fødselsnummer, konto- og kortnummer og nøkler.
- Nøkkelen ligger i nøkkelringen. Det som ikke er sendt ennå, ligger i `~/Library/Application Support/HerahSkjerm/queue.json`.
- Loggen slettes i Herah etter 7 dager (kan endres til 1–90).

## Oppdatere

Kjør `bash mac/install.sh` igjen. Appen er signert lokalt (ad hoc), så macOS kan be om tillatelsen til Tilgjengelighet på nytt etter en oppdatering:
slå Herah Skjerm av og på i lista.

## Avinstallere

Slå av **Start ved innlogging**, avslutt appen, og slett `~/Applications/Herah Skjerm.app` og `~/Library/Application Support/HerahSkjerm`.
Stopp enheten under Skjermlogg i Herah.
