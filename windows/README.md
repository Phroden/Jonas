# Jonas for Windows

Jonas er et ikon – hunden med halsbånd – i systemstatusfeltet (nede til høyre på oppgavelinja) som sender **skjermloggen** til Herah: hvilket program som er foran,
og vindustittelen, med tid. Ingen skjermbilder, ingen tastetrykk, ingen tekst fra vinduene.

**Nettleseren logges ikke herfra.** Adressene og titlene i Vivaldi, Chrome og Edge sendes av nettleserutvidelsen (`browser/`), som aldri kjører i private vinduer.
Installer begge.

Virker på Windows 10 og 11, også på ARM (Snapdragon X). Bruker bare Windows PowerShell og .NET Framework, som følger med Windows – ingenting annet må installeres.

## Installere

1. Lag en enhet i Herah: **Apper → Jonas → Legg til enhet** (type **Windows**). Kopier nøkkelen (`fws_…`). Den vises bare én gang.
2. Last ned Jonas fra [github.com/Phroden/Jonas](https://github.com/Phroden/Jonas) (**Code → Download ZIP**) og pakk det ut.
3. Åpne mappen `windows` og dobbeltklikk på **`install.cmd`**. (Høyreklikk på `install.ps1` → «Kjør med PowerShell» virker ofte ikke: Windows stopper skript
   som er lastet ned, og vinduet blinker bare.) Installasjonen sjekker til slutt at Jonas kjører, og viser loggen hvis ikke.
   Spør Windows om du vil kjøre skriptet, svar ja. Det trengs ikke administrator.
4. Jonas åpner **Koble Jonas til Herah**. Lim inn adressen (`https://herah.frodewerner.no`) og nøkkelen.
5. Høyreklikk på ikonet og slå på **Start ved innlogging**. Ligger ikonet under **˄**, kan du dra det ned på oppgavelinja.
6. Installer nettleserutvidelsen (se `browser/README.md`).
7. Slå på loggen i Herah (**Lagre det enhetene sender**), hvis den ikke er på fra før.

Når Jonas starter, kan et PowerShell-vindu blinke kort. Det er normalt.

## Panelet (venstreklikk på ikonet)

Et venstreklikk på ikonet åpner **Jonas-panelet**: et lite vindu nede til høyre med fanene I dag, Møter, Finn og Rutiner – bare panelet, uten resten av Herah
(er det åpent fra før, hentes det fram). **Finn** søker i alt Jonas har logget (alle dagene loggen tar vare på) – programmer, titler, adresser og tekst du har husket.
Panelet er en side i Herah (`#/jonas/finn?vindu=1`), åpnet som app-vindu i Vivaldi (der du er logget inn) eller Edge. Første gang i Edge må du logge inn i Herah.
Det bruker din vanlige innlogging – Jonas-nøkkelen på PC-en kan fortsatt bare sende. Lenker til resten av Herah åpnes i en vanlig fane.
**Ctrl+Shift+Mellomrom** åpner panelet med markøren i **Spør Jonas**: skriv et spørsmål («Hvor slapp jeg?», «Hva jobbet jeg med i formiddag?»), så svarer Claude ut fra
skjermloggen i dag og i går, møtene og dagboken. Det virker bare når KI-tilgang til skjermloggen er slått på i Herah. (Er Ctrl+Shift+Mellomrom opptatt, brukes Ctrl+Alt+Shift+Mellomrom.
Hurtigtasten gjelder overalt – i Word betyr den ellers hardt mellomrom.)
Høyreklikk gir menyen som før.

## Husk dette vinduet (Win+Shift+J)

Trykk **Win+Shift+J** mens et vindu er foran, så leser Jonas teksten i vinduet med Windows' egen tekstgjenkjenning og sender den til Herah.
Da kan Claude svare på spørsmål om det du så, også etter at vinduet er lukket. Er Win+Shift+J opptatt, brukes **Ctrl+Alt+Shift+J** (menyen viser hvilken).

- Bare når du trykker – aldri av seg selv.
- Bildet av vinduet forlater aldri PC-en og lagres ikke. Bare den rensede teksten sendes (høyst 20 000 tegn).
- **Nettlesere leses aldri** (det kan være et privat vindu – Claude kan lese åpne nettsider med `les_side`). Heller ikke meldinger og e-post
  (Teams, Outlook …) eller noe reglene i Herah skjuler.
- En melding nede til høyre sier hva som skjedde («Husket teksten i Word (1 234 tegn)», eller hvorfor ikke).
- Teksten vises på Jonas-siden i Herah under «Tekst fra skjermen», og i «Vis det Jonas har sendt».
- Trenger språkpakke med tekstgjenkjenning (norsk og engelsk har det). Mangler den, sier Jonas fra.
- Jonas leser det som **vises** i vinduet – ikke hele dokumentet. Vil du ha mer med, bla og trykk igjen.

### Følg dette vinduet

Klikk på meldingen etter Win+Shift+J (eller velg **Følg vinduet du husket sist** i menyen), så følger Jonas vinduet: det leses på nytt
**hvert 10. minutt**, men bare mens akkurat det vinduet med samme tittel (altså samme dokument) er foran og du jobber i det, og teksten
sendes bare når den er endret. Følgingen stopper når vinduet lukkes, når du velger **Slutt å følge**, eller når du trykker **Glem siste 15 min**.
Ett vindu om gangen, og bare så lenge Jonas kjører. Menyen viser hva som følges og når det sist ble lest.

## Ikonet

Hunden viser status med en prikk nede til høyre: **grønn** = følger med, **gul** = pause (din egen eller satt i Herah-panelet), **rød** = noe er galt
(holder du musa over ikonet, står det hva). Gråtonet hund uten prikk = loggen er av i Herah eller Jonas er ikke koblet til ennå.

## Ikke følg et program

Vil du ikke at Jonas skal logge et program på denne PC-en, høyreklikker du på hunden og velger **Ikke følg «Program»** – det er programmet som var foran
før du klikket. Da logges det ikke lenger (heller ikke tittelen), «Husk dette vinduet» og «Følg» virker ikke der, og det som lå klart til å sendes
fra det, kastes. Lista ligger bare på denne PC-en. Under **Følges ikke** i menyen ser du programmene og kan slå dem på igjen.
Det som er sendt fra før, sletter du på Jonas-siden i Herah. Skal noe aldri logges fra noen av enhetene dine, legger du det inn som en regel der i stedet.

## Menyen (høyreklikk på ikonet)

- Status: hva som logges nå, pause, eller hvorfor ingenting logges
- **Pause 15 min / 1 time / til i morgen**, **Fortsett nå**
- **Glem siste 15 min**: sletter det PC-en har sendt de siste 15 minuttene (nøkkelen kan bare slette sine egne siste minutter, aldri lese noe)
- **Vis det Jonas har sendt …**: åpner en liste i Notisblokk med de siste 200 oppføringene slik de gikk til Herah, og hva PC-en hoppet over
- **Åpne Jonas i Herah**, **Koble til Herah …**, **Start ved innlogging**, **Avslutt Jonas**

## Personvern

- Reglene fra Herah gjelder: passordbehandlere og bank sendes aldri, Teams, Outlook og meldinger bare som programnavn. Egne regler lager du i Herah.
  Ingenting registreres før Jonas har hentet reglene og rensemønstrene fra Herah første gang.
- Titlene (og teksten fra «Husk dette vinduet») renses for e-post, telefon, fødselsnummer, konto- og kortnummer og nøkler før de sendes,
  og Herah gjør det samme én gang til. Virker ikke rensemønstrene fra Herah, sendes bare programnavn – aldri noe urenset.
- Ingenting registreres når du er borte (5 min uten mus/tastatur), når skjermen er låst, i pause, eller når loggen er av i Herah.
- Nøkkelen er kryptert for Windows-brukeren din i `%APPDATA%\Jonas\config.json`. Det som ikke er sendt når du avslutter, ligger i `%APPDATA%\Jonas\queue.json`.

## Oppdatere

Last ned zip-fila på nytt og dobbeltklikk på `install.cmd` igjen. Den stopper Jonas, bytter ut skriptet og starter Jonas på nytt. Innstillingene beholdes.

## Hvis ikonet ikke kommer

Se i `%APPDATA%\Jonas\jonas.log`. Der skriver Jonas når den starter og avslutter, og feilen hvis den stopper (bare feilmeldinger – aldri titler
eller programmer). Ligger ikonet under **˄**, kan du dra det ned på oppgavelinja, eller slå på **Windows PowerShell** under
**Innstillinger → Personalisering → Oppgavelinje → Andre ikoner i systemstatusfeltet**.

## Avinstallere

Slå av **Start ved innlogging**, velg **Avslutt Jonas**, og slett mappene `%LOCALAPPDATA%\Jonas` og `%APPDATA%\Jonas` og snarveien **Jonas** i Start-menyen.
Stopp enheten under Apper → Jonas i Herah.
