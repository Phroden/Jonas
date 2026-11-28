# Jonas

Jonas er skjermloggen til [Herah](https://herah.frodewerner.no): små programmer som sender hva som var på skjermen – program, vindustittel og
nettadresse, med tid – så Claude kan svare på «hva jobbet jeg med i går?» eller «finn artikkelen jeg leste om …».
Ingen skjermbilder, ingen tastetrykk. Tekst fra et vindu leses bare når du ber om det (Windows: Win+Shift+J), og bildet forlater aldri maskinen.

| Mappe | For | Hva den sender |
| --- | --- | --- |
| [`mac/`](mac/README.md) | Mac (macOS 13+) | Program, vindustittel og adressen i nettleseren |
| [`windows/`](windows/README.md) | Windows 10/11, også ARM (Snapdragon) | Program og vindustittel (ikke nettleseren), og teksten i vinduet når du trykker Win+Shift+J (eller følger det) |
| [`browser/`](browser/README.md) | Vivaldi, Chrome, Edge, Brave | Adressen og tittelen på fanen du ser på – aldri i private vinduer |

På Windows bruker du både `windows/` og `browser/`. På Mac holder `mac/`.

På Windows åpner et venstreklikk på ikonet (hunden med halsbånd) Jonas-panelet i et lite Herah-vindu (med din vanlige innlogging i Herah): I dag, Møter, **Finn** (søk i alt Jonas har logget) og Rutiner.

En **pause satt i Herah-panelet** gjelder alle enhetene: svaret fra `POST /api/skjerm/logg` har da `aktiv: false` og `pause_til` (ISO-tid), og programmene viser «Pause fra Herah til kl. …». Logoen ligger i `logo/jonas.png`.

## Slik kommer du i gang

1. Lag en enhet i Herah under **Apper → Jonas → Legg til enhet**, og kopier nøkkelen (`fws_…`). Den vises bare én gang.
2. Last ned dette repoet (**Code → Download ZIP**) og pakk det ut.
3. Følg README-en i mappen for maskinen din.
4. Slå på **Lagre det enhetene sender** på Jonas-siden i Herah. Til da lagres ingenting.

## Personvern

- **Herah bestemmer.** Reglene (passord, bank, offentlige tjenester og helse, elevdata og Herah selv lagres aldri; meldinger, e-post og Teams bare som
  programnavn) og rensemønstrene (e-post, telefon, fødselsnummer, konto- og kortnummer, nøkler) kommer fra Herah i svaret på hver sending.
  Programmene registrerer ingenting før de har fått dem første gang, og renser titlene før de sender. Herah renser og sjekker én gang til.
  Kan ett av mønstrene ikke brukes, sendes bare programnavn – aldri noe urenset.
- Adresser sendes uten det som står etter `?` og `#`.
- Ingenting registreres i pause, når du er borte (5 min uten aktivitet), når skjermen er låst, eller når loggen er av i Herah.
- Hver enhet har sin egen nøkkel som bare kan sende og glemme sine egne siste minutter – aldri lese noe.
- Alle programmene kan vise det de har sendt («Vis det Jonas har sendt»).

## Slik snakker de med Herah

```
POST /api/skjerm/logg   Authorization: Bearer fws_…
     { "entries": [{ "at": "ISO-tid", "until": "ISO-tid", "app": "…", "title": "…", "url": "https://…" }] }
  →  { "lagret", "slatt_sammen", "hoppet", "aktiv", "regler": [{ "match", "mode" }], "rensing": [{ "monster", "erstatt" }] }

POST /api/skjerm/glem   { "minutter": 15 }   sletter det denne enheten har sendt de siste minuttene
```

`regler`: ord med punktum er nettsteder (med underdomener), ellers deler av program- eller vertsnavnet; `mode` er `skjul` (sendes ikke) eller
`bare_program` (bare programnavnet). `rensing`: regulære uttrykk som må virke likt i JavaScript, Swift (ICU) og .NET.

Serverdelen ligger i Herah (privat repo).
