// Jonas for nettleseren – rene hjelpefunksjoner (ingen nettleser-API-er), brukt av background.js og popup.js.
// redact, cleanUrl, ruleHits og decide er kopier av de samme funksjonene i api/skjerm.ts – endre begge.
// test/jonas_kopier_test.ts sjekker at rensemønstrene er like i Herah, Mac-appen, Windows-appen og her.
(function (g) {
  function redact(s) {
    return s
      .replace(/[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}/g, "[e-post]")
      .replace(/\b(?:sk|pk|rk|fw|fws|fwo|ghp|gho|ghs|github_pat|xox[abpr]|AKIA)[-_][A-Za-z0-9_-]{12,}/g, "[nøkkel]")
      .replace(/[A-Za-z0-9_\-+/=]{40,}/g, "[nøkkel]")
      .replace(/\b\d{4}[ .]\d{2}[ .]\d{5}\b/g, "[kontonummer]")
      .replace(/\b[0-7]\d[01]\d{3}[ ]?\d{5}\b/g, "[fødselsnummer]")
      .replace(/\b(?:\d[ -]?){12,18}\d\b/g, "[kortnummer]")
      .replace(/(?:\+47[ ]?)?\b[2-9]\d{2}[ ]?\d{2}[ ]?\d{3}\b/g, "[telefon]")
      .replace(/(?:\+47[ ]?)?\b[2-9]\d[ ]\d{2}[ ]\d{2}[ ]\d{2}\b/g, "[telefon]");
  }

  /** Adressen uten spørring, fragment og innlogging. Bare http(s). */
  function cleanUrl(raw) {
    if (typeof raw !== "string" || !raw.trim()) return null;
    try {
      const u = new URL(raw.trim().slice(0, 2000));
      if (u.protocol !== "https:" && u.protocol !== "http:") return null;
      const host = u.hostname.toLowerCase();
      return { url: `${u.protocol}//${host}${u.port ? `:${u.port}` : ""}${u.pathname}`.slice(0, 500), host };
    } catch {
      return null;
    }
  }

  function ruleHits(r, app, host) {
    const m = r.match.toLowerCase();
    if (m.includes(".")) return !!host && (host === m || host.endsWith(`.${m}`)) || app.toLowerCase() === m;
    return app.toLowerCase().includes(m) || (!!host && host.includes(m));
  }

  /** null = sendes som den er, "skjul" = sendes ikke, "bare_program" = bare nettleserens navn */
  function decide(rules, app, host) {
    let out = null;
    for (const r of rules) {
      if (!ruleHits(r, app, host)) continue;
      if (r.mode === "skjul") return "skjul";
      out = "bare_program";
    }
    return out;
  }

  /** Lager oppføringen som sendes, eller null når den ikke skal sendes (for kort, eller skjult av reglene) */
  function makeEntry(seg, endMs, app, rules, minMs) {
    if (!seg) return null;
    const end = Math.max(seg.start, Math.min(endMs, Date.now()));
    if (end - seg.start < minMs) return null;
    const mode = decide(rules, app, seg.host || "");
    if (mode === "skjul") return null;
    const keep = mode !== "bare_program";
    return {
      at: new Date(seg.start).toISOString(), until: new Date(end).toISOString(), app,
      title: keep && seg.title ? redact(seg.title).slice(0, 300) : null,
      url: keep ? seg.url : null,
    };
  }

  /** Gjetter navnet på nettleseren (Vivaldi sier ikke fra – det skriver du selv i oppsettet) */
  function guessBrowser(nav) {
    const brands = (nav && nav.userAgentData && nav.userAgentData.brands || []).map((b) => b.brand);
    for (const name of ["Microsoft Edge", "Brave", "Opera", "Google Chrome"]) if (brands.includes(name)) return name.replace(/^(Microsoft|Google) /, "");
    return "Nettleser";
  }

  g.JonasLib = { redact, cleanUrl, ruleHits, decide, makeEntry, guessBrowser };
})(globalThis);
