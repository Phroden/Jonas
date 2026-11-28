// Tester for utvidelsens rene hjelpefunksjoner (browser/lib.js). Kjør: deno test test/
import { assert, assertEquals } from "jsr:@std/assert@1";
await import("../browser/lib.js");
const { cleanUrl, decide, redact, patternsOk, makeEntry, guessBrowser } = globalThis.JonasLib;

// Slik Herah sender dem (et utvalg – de ekte kommer i svaret fra /api/skjerm/logg)
const RENSING = [
  { monster: String.raw`[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}`, erstatt: "[e-post]" },
  { monster: String.raw`\b(?:\d[ -]?){12,18}\d\b`, erstatt: "[kortnummer]" },
  { monster: String.raw`(?:\+47[ ]?)?\b[2-9]\d{2}[ ]?\d{2}[ ]?\d{3}\b`, erstatt: "[telefon]" },
];
const REGLER = [{ match: "bank", mode: "skjul" }, { match: "dnb.no", mode: "skjul" }, { match: "mail", mode: "bare_program" }];

Deno.test("adresser lagres uten ?-del, fragment og innlogging, bare http(s)", () => {
  assertEquals(cleanUrl("https://Example.com/sti?token=x#y"), { url: "https://example.com/sti", host: "example.com" });
  assertEquals(cleanUrl("https://user:pw@vg.no/a"), { url: "https://vg.no/a", host: "vg.no" });
  assertEquals(cleanUrl("vivaldi://startpage"), null);
  assertEquals(cleanUrl("javascript:alert(1)"), null);
});

Deno.test("reglene: domener med underdomener, ellers deler av navnet", () => {
  assertEquals(decide(REGLER, "Vivaldi", "www.dnb.no"), "skjul");
  assertEquals(decide(REGLER, "Vivaldi", "sparebank1.no"), "skjul");
  assertEquals(decide(REGLER, "Vivaldi", "mail.google.com"), "bare_program");
  assertEquals(decide(REGLER, "Vivaldi", "www.vg.no"), null);
  assertEquals(decide(REGLER, "Vivaldi", "notdnb.no"), null);
});

Deno.test("rensing med mønstrene fra Herah", () => {
  assertEquals(redact("Ring 912 34 567 eller kari@example.com", RENSING), "Ring [telefon] eller [e-post]");
  assertEquals(redact("$1 og $&", [{ monster: "og", erstatt: "$&$&" }]), "$1 $&$& $&", "erstatt tolkes som vanlig tekst");
  assert(patternsOk(RENSING));
});

Deno.test("streng: mangler mønstrene eller virker ett av dem ikke, renses ingenting – og ingenting sendes", () => {
  const broken = [...RENSING, { monster: "(", erstatt: "x" }];
  assertEquals(redact("kort 4111 1111 1111 1111", broken), null);
  assertEquals(redact("tekst", undefined), null);
  assertEquals(redact("tekst", []), null);
  assert(!patternsOk(broken) && !patternsOk(undefined) && !patternsOk([]));
  assertEquals(redact("kari@example.com", RENSING), "[e-post]", "og virker igjen når mønstrene er gode");
});

Deno.test("oppføringen: for kort, skjult, bare programnavn, og renset tittel", () => {
  const now = Date.now();
  const seg = (title, url, host, ms) => ({ title, url, host, start: now - ms });
  assertEquals(makeEntry(seg("A", "https://vg.no/", "vg.no", 3000), now, "Vivaldi", REGLER, 10000, RENSING), null);
  assertEquals(makeEntry(seg("Bank", "https://www.dnb.no/", "www.dnb.no", 60000), now, "Vivaldi", REGLER, 10000, RENSING), null);
  const mail = makeEntry(seg("Innboks", "https://mail.google.com/", "mail.google.com", 60000), now, "Vivaldi", REGLER, 10000, RENSING);
  assertEquals([mail.title, mail.url], [null, null]);
  const ok = makeEntry(seg("Skriv til kari@example.com", "https://vg.no/", "vg.no", 60000), now, "Vivaldi", REGLER, 10000, RENSING);
  assertEquals([ok.title, ok.url, ok.app], ["Skriv til [e-post]", "https://vg.no/", "Vivaldi"]);
  assert(Date.parse(ok.until) - Date.parse(ok.at) >= 59000);
  const strict = makeEntry(seg("Skriv til kari@example.com", "https://vg.no/", "vg.no", 60000), now, "Vivaldi", REGLER, 10000, [{ monster: "(", erstatt: "x" }]);
  assertEquals([strict.title, strict.url, strict.app], [null, "https://vg.no/", "Vivaldi"], "uten virkende rensing: ingen tittel");
});

Deno.test("navnet på nettleseren", () => {
  assertEquals(guessBrowser({ userAgentData: { brands: [{ brand: "Microsoft Edge" }] } }), "Edge");
  assertEquals(guessBrowser({}), "Nettleser");
});

Deno.test("ingen egne kopier av reglene eller rensemønstrene i programmene", async () => {
  for (const f of ["mac/Jonas/main.swift", "windows/Jonas.ps1", "browser/lib.js", "browser/background.js"]) {
    const src = await Deno.readTextFile(new URL(`../${f}`, import.meta.url));
    assert(!src.includes("[fødselsnummer]") && !src.includes("1password"), `${f} skal få regler og mønstre fra Herah`);
  }
});

Deno.test("manifestet slipper aldri utvidelsen inn i private vinduer", async () => {
  const m = JSON.parse(await Deno.readTextFile(new URL("../browser/manifest.json", import.meta.url)));
  assertEquals(m.incognito, "not_allowed");
});
