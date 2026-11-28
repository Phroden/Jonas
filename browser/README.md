# Jonas for nettleseren

En liten utvidelse for **Vivaldi, Chrome, Edge og Brave** som sender adressen (uten `?`-delen) og tittelen på fanen du ser på til skjermloggen i Herah.
Den brukes sammen med Jonas for Windows, som ikke ser adressene i nettleseren. På Mac leser Jonas adressene selv, så der trengs den ikke (men den virker der også).

**Kjører aldri i private vinduer** – nettleseren slipper den ikke inn der (`"incognito": "not_allowed"`).

## Installere

1. Lag en enhet i Herah: **Apper → Jonas → Legg til enhet** (type **Nettleser**). Kopier nøkkelen.
2. Last ned Jonas fra [github.com/Phroden/Jonas](https://github.com/Phroden/Jonas) (**Code → Download ZIP**) og pakk det ut. Utvidelsen er mappen `browser`. Legg den et sted den kan bli liggende (f.eks. i Dokumenter),
   for nettleseren bruker mappen direkte.
3. Åpne `vivaldi://extensions` (Chrome: `chrome://extensions`, Edge: `edge://extensions`) og slå på **Utviklermodus**.
4. Trykk **Last inn upakket** og velg mappen `browser`.
5. Trykk på Jonas-ikonet (hunden) i verktøylinja – fest det gjerne. Lim inn adressen og nøkkelen, gi nettleseren et navn (f.eks. «Vivaldi») og trykk **Koble til**.

## I popup-en

Status, **Pause 15 min / 1 time**, **Glem siste 15 min**, **Vis det som er sendt** (de siste 200, bare i utvidelsen), **Åpne Jonas i Herah** og **Koble fra**.

## Personvern

- Bare fanen du ser på, bare når nettleseren er foran, og ikke etter 5 min uten aktivitet eller når skjermen er låst.
- Reglene fra Herah gjelder (passord, bank, elevdata, Herah selv …), og titlene renses for e-post, telefon, fødselsnummer, konto- og kortnummer og nøkler.
  Reglene og rensemønstrene kommer fra Herah, og ingenting registreres før de er hentet første gang.
- Startsider, innstillinger og filer fra disken sendes ikke – bare `http`/`https`.
- Nøkkelen ligger i utvidelsens lager og kan bare sende til skjermloggen.

## Oppdatere

Bytt ut innholdet i mappen med den nye versjonen og trykk ↻ på utvidelsen i `vivaldi://extensions`.
