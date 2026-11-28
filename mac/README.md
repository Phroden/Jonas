# Jonas (Mac)

Jonas er en liten app i menylinjen som sender **skjermloggen** til Herah: hvilket program som er foran, vindustittelen og adressen i nettleseren, med tid.
Ingen skjermbilder, ingen tastetrykk, ingen tekst fra vinduene. Claude kan lese loggen gjennom KI-koblingen (verktøyet `skjermlogg`) når du har slått det på,
og hente teksten på en side fra loggen med `les_side` når du spør om den (hentes da av Herah-serveren, uten innlogging, og lagres ikke).

## Installere

1. Lag en enhet i Herah: **Apper → Jonas → Legg til enhet** (type Mac). Kopier nøkkelen (`fws_…`). Den vises bare én gang.
2. Last ned Jonas fra [github.com/Phroden/Jonas](https://github.com/Phroden/Jonas) (**Code → Download ZIP**), pakk ut, og kjør i Terminal:
   ```
   cd ~/Downloads/Jonas-main && bash mac/install.sh
   ```
   Første gang ber macOS om å installere Command Line Tools. Kjør skriptet på nytt når det er ferdig.
3. Appen åpner «Koble til Herah». Lim inn adressen (`https://herah.frodewerner.no`) og nøkkelen.
4. Gi tillatelse under **Systeminnstillinger → Personvern og sikkerhet → Tilgjengelighet** (vindustitler). Første gang du bruker Vivaldi/Safari/Chrome/Edge/Brave,
   spør macOS om appen får styre nettleseren (for adressen). Sier du nei, sendes bare programnavn og tittel.
5. Slå på **Start ved innlogging** i menyen (øyet i menylinjen).
6. Slå på loggen i Herah (**Lagre det enhetene sender**). Til da sendes ingenting.

## Menyen

- Status: hva som logges nå, pause, eller hvorfor ingenting logges
- **Pause 15 min / 1 time / til i morgen**, **Fortsett nå**
- **Vis det Jonas har sendt …**: åpner en lesbar liste med de siste 200 oppføringene akkurat slik de gikk til Herah, og hva Macen hoppet over.
  Lista finnes bare i minnet og forsvinner når Jonas avsluttes.
- **Glem siste 15 min**: sletter det Macen har sendt de siste 15 minuttene (nøkkelen kan bare slette sine egne siste minutter, aldri lese noe)
- **Åpne Jonas i Herah**, **Koble til Herah …**, **Start ved innlogging**

## Personvern

- Reglene kommer fra Herah, og ingenting registreres før Jonas har hentet dem første gang. Passordbehandlere, bank/BankID/Vipps, offentlige tjenester og helse, skolesystemer med elevdata (Klassekart, Visma InSchool, Vigilo, itslearning,
  Feide …) og Herah selv sendes aldri. Meldinger, e-post og Teams sendes bare som programnavn. Egne regler lager du i Herah. De gjelder både på Macen og i Herah,
  også for det som allerede er lagret.
- Private vinduer i Vivaldi, Chrome, Edge og Brave sendes aldri. **Safari sier ikke fra om private vinduer.** Bruk pause der.
  Vivaldi bygger på Chromium. Hvis en Vivaldi-versjon ikke kan si om vinduet er privat, behandles den som Safari.
- Ingenting registreres når du er borte (5 min uten mus/tastatur), når skjermen er låst, i pause, eller når loggen er av i Herah.
- Adresser sendes uten det som står etter `?` og `#`. E-post, telefon, fødselsnummer, konto- og kortnummer og nøkler fjernes fra titlene på Macen før de sendes,
  og Herah gjør det samme én gang til.
- Nøkkelen ligger i nøkkelringen. Det som ikke er sendt ennå, ligger i `~/Library/Application Support/Jonas/queue.json`.
- Loggen slettes i Herah etter 7 dager (kan endres til 1–90).

## Hvis øyet er borte fra menylinjen

Åpne Jonas fra Programmer. Kjører den allerede, viser den et statusvindu med «Vis det Jonas har sendt» og pause.
På MacBook med kamerahakk skjules ikonene når programmet foran har mange menyer: klikk på skrivebordet, så kommer øyet fram.

## Hvis byggingen feiler med «this SDK is not supported by the compiler»

Da er Command Line Tools halvveis oppdatert: en ny SDK, men den gamle kompilatoren. `install.sh` prøver da de eldre SDK-ene av seg selv.
Passer ingen, oppdater Command Line Tools under **Systeminnstillinger → Generelt → Programvareoppdatering** (eller `softwareupdate --list` og
`softwareupdate --install "<navnet på Command Line Tools>"`), og kjør skriptet igjen.

## Oppdatere

Kjør `bash mac/install.sh` igjen. Appen er signert lokalt (ad hoc), så macOS kan be om tillatelsen til Tilgjengelighet på nytt etter en oppdatering:
slå Jonas av og på i lista.

## Avinstallere

Slå av **Start ved innlogging**, avslutt appen, og slett `~/Applications/Jonas.app` og `~/Library/Application Support/Jonas`.
Stopp enheten under Apper → Jonas i Herah.

## Nettleserutvidelsen

På Mac leser Jonas adressene i nettleseren selv. Utvidelsen i `browser/` (laget for Windows) virker også på Mac, men trengs ikke her.

## Jonas og Claude i Chrome

De gjør to forskjellige ting og fungerer fint sammen:

- **Jonas** husker i bakgrunnen *hva* du hadde på skjermen (program, tittel, adresse), så Claude kan svare på «hva jobbet jeg med i går?».
- **Claude i Chrome** leser og bruker nettsiden du har åpen, når du ber om det: oppsummere, fylle ut, klikke seg gjennom.

Eksempel: «Spør Jonas hvilken artikkel om surdeig jeg leste i går», og så «åpne den og lag en handleliste». Jonas finner adressen, og Claude i Chrome åpner siden.

Claude i Chrome støttes offisielt bare i Google Chrome, ikke i Vivaldi (Anthropics hjelpesider sier at andre Chromium-nettlesere ikke støttes).
Jonas virker i Vivaldi uansett.
