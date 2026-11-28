// Jonas for nettleseren – rene hjelpefunksjoner (ingen nettleser-API-er), brukt av background.js og popup.js.
// cleanUrl, ruleHits og decide følger de samme funksjonene i Herah (api/skjerm.ts). Reglene og rensemønstrene kommer fra Herah
// i svaret på hver sending («regler» og «rensing») – her finnes ingen egne kopier.
(function (g) {
  /**
   * Mønstrene fra Herah ({ monster, erstatt }) gjort om til regulære uttrykk – eller null når de mangler eller ett av dem ikke kan
   * brukes. Da sendes ingen titler (bare nettleserens navn) til mønstrene virker igjen: hellere for lite enn noe urenset.
   */
  let cacheKey = null, cache = null;
  function compile(patterns) {
    const key = JSON.stringify(patterns || []);
    if (key !== cacheKey) {
      cacheKey = key;
      try {
        cache = Array.isArray(patterns) && patterns.length ? patterns.map((p) => [new RegExp(p.monster, "g"), String(p.erstatt)]) : null;
      } catch {
        cache = null;
      }
    }
    return cache;
  }

  /** Virker rensemønstrene fra Herah? (popup-en sier fra når de ikke gjør det) */
  function patternsOk(patterns) { return compile(patterns) !== null; }

  /** Renset tekst, eller null når den ikke kan renses (da sendes den ikke) */
  function redact(s, patterns) {
    const list = compile(patterns);
    if (!list) return null;
    try {
      let out = s;
      for (const [re, rep] of list) out = out.replace(re, () => rep);
      return out;
    } catch {
      return null;
    }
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
  function makeEntry(seg, endMs, app, rules, minMs, patterns) {
    if (!seg) return null;
    const end = Math.max(seg.start, Math.min(endMs, Date.now()));
    if (end - seg.start < minMs) return null;
    const mode = decide(rules, app, seg.host || "");
    if (mode === "skjul") return null;
    const keep = mode !== "bare_program";
    return {
      at: new Date(seg.start).toISOString(), until: new Date(end).toISOString(), app,
      title: keep && seg.title ? (redact(seg.title, patterns) ?? "").slice(0, 300) || null : null,
      url: keep ? seg.url : null,
    };
  }

  /** Gjetter navnet på nettleseren (Vivaldi sier ikke fra – det skriver du selv i oppsettet) */
  function guessBrowser(nav) {
    const brands = (nav && nav.userAgentData && nav.userAgentData.brands || []).map((b) => b.brand);
    for (const name of ["Microsoft Edge", "Brave", "Opera", "Google Chrome"]) if (brands.includes(name)) return name.replace(/^(Microsoft|Google) /, "");
    return "Nettleser";
  }

  g.JonasLib = { redact, patternsOk, cleanUrl, ruleHits, decide, makeEntry, guessBrowser };
})(globalThis);
