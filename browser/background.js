// Jonas for nettleseren (Vivaldi, Chrome, Edge, Brave) – bakgrunnen. Følger med på fanen du ser på, og sender adressen
// (uten ?-delen) og tittelen til skjermloggen i Herah hvert minutt, med samme nøkkel som en «Nettleser»-enhet i Herah.
//
// Personvern:
//   • Kjører aldri i private vinduer (manifest: "incognito": "not_allowed").
//   • Ingenting registreres før Herah har sendt reglene, mens loggen er av i Herah, i pause, når nettleseren ikke er
//     foran, eller etter 5 min uten aktivitet / låst skjerm.
//   • Reglene og rensemønstrene fra Herah (passord, bank, elevdata, Herah selv …) gjelder her også, og titlene renses før sending.
//   • De siste 200 som er sendt, ligger bare i utvidelsen («Vis det som er sendt» i popup-en).
importScripts("lib.js");
const { cleanUrl, makeEntry } = globalThis.JonasLib;

const IDLE_SECONDS = 300;
const MIN_SEGMENT_MS = 10_000;
const MAX_QUEUE = 2000;
const MAX_SENT = 200;
const SPLIT_MS = 120_000; // en fane som står lenge, sendes i biter (Herah slår dem sammen igjen)

const local = {
  get: async (k, d) => (await chrome.storage.local.get(k))[k] ?? d,
  set: (o) => chrome.storage.local.set(o),
};
const session = {
  get: async (k, d) => (await chrome.storage.session.get(k))[k] ?? d,
  set: (o) => chrome.storage.session.set(o),
};

// Alt som endrer tilstanden, kjøres etter hverandre (hendelsene kommer tett)
let chain = Promise.resolve();
const serial = (fn) => (chain = chain.then(fn).catch((e) => console.error("Jonas:", e)));

chrome.idle.setDetectionInterval(IDLE_SECONDS);
chrome.alarms.create("jonas", { periodInMinutes: 1 });

async function config() {
  const c = await chrome.storage.local.get(["server", "token", "app", "rules", "rensing", "active", "paused_until"]);
  return { server: c.server || "", token: c.token || "", app: c.app || "Nettleser", rules: c.rules || null, rensing: c.rensing || [], active: c.active !== false, pausedUntil: c.paused_until || 0 };
}

/** Fanen du ser på nå, eller null når ingenting skal registreres */
async function snapshot() {
  const c = await config();
  if (!c.token || !c.rules || !c.active || c.pausedUntil > Date.now()) return null;
  if ((await session.get("idle", "active")) !== "active") return null;
  if (!(await session.get("focused", true))) return null;
  const [tab] = await chrome.tabs.query({ active: true, lastFocusedWindow: true });
  if (!tab || tab.incognito) return null;
  const u = cleanUrl(tab.url || "");
  if (!u) return null; // startside, innstillinger, PDF fra disk …
  return { url: u.url, host: u.host, title: (tab.title || "").trim() };
}

async function closeSegment(endMs) {
  const cur = await session.get("current", null);
  if (!cur) return;
  await session.set({ current: null });
  const c = await config();
  const entry = makeEntry(cur, endMs, c.app, c.rules || [], MIN_SEGMENT_MS, c.rensing);
  if (!entry) return;
  const queue = await local.get("queue", []);
  queue.push(entry);
  await local.set({ queue: queue.slice(-MAX_QUEUE) });
}

function update(endMs) {
  return serial(async () => {
    const now = Date.now();
    const snap = await snapshot();
    const cur = await session.get("current", null);
    if (cur && snap && cur.url === snap.url && cur.title === snap.title) return;
    await closeSegment(endMs ?? now);
    if (snap) await session.set({ current: { ...snap, start: now } });
  });
}

async function post(path, body) {
  const c = await config();
  if (!c.server || !c.token) throw new Error("Ikke koblet til Herah");
  const res = await fetch(`${c.server.replace(/\/$/, "")}/${path}`, {
    method: "POST",
    headers: { authorization: `Bearer ${c.token}`, "content-type": "application/json" },
    body: JSON.stringify(body),
  });
  const data = await res.json().catch(() => null);
  return { status: res.status, data };
}

async function flush(force) {
  const c = await config();
  if (!c.server || !c.token) return;
  const queue = await local.get("queue", []);
  const lastCheck = await local.get("last_check", 0);
  if (!queue.length && !force && Date.now() - lastCheck < 300_000) return;
  const batch = queue.slice(0, 500);
  await local.set({ last_check: Date.now() });
  let r;
  try {
    r = await post("api/skjerm/logg", { entries: batch });
  } catch {
    await local.set({ problem: "Får ikke kontakt med Herah – prøver igjen" });
    return;
  }
  if (r.status === 200 && r.data) {
    const now = await local.get("queue", []);
    const sent = (await local.get("sent", [])).concat(batch).slice(-MAX_SENT);
    await local.set({
      queue: now.slice(batch.length), sent, active: r.data.aktiv !== false,
      // Pause satt i Herah (Jonas-panelet) – gjelder alle enhetene
      server_pause: typeof r.data.pause_til === "string" ? Date.parse(r.data.pause_til) || null : null,
      rules: Array.isArray(r.data.regler) ? r.data.regler : c.rules, rensing: Array.isArray(r.data.rensing) ? r.data.rensing : c.rensing, problem: null,
      ...(batch.length ? { last_sent: Date.now() } : {}),
    });
    if (now.length > batch.length && batch.length === 500) await flush(true);
  } else if (r.status === 401) {
    await local.set({ problem: "Nøkkelen virker ikke – koble til på nytt" });
  } else {
    await local.set({ problem: r.data?.error || `Feil fra Herah (${r.status})` });
  }
}

// --- Hendelser ---
chrome.tabs.onActivated.addListener(() => update());
chrome.tabs.onUpdated.addListener((_id, info, tab) => { if (tab.active && (info.url || info.title)) update(); });
chrome.windows.onFocusChanged.addListener((id) => serial(() => session.set({ focused: id !== chrome.windows.WINDOW_ID_NONE })).then(() => update()));
chrome.idle.onStateChanged.addListener((state) => {
  // Borte i 5 min: oppføringen slutter da du sist var aktiv, ikke nå
  const end = state === "active" ? undefined : Date.now() - (state === "idle" ? IDLE_SECONDS * 1000 : 0);
  serial(() => session.set({ idle: state })).then(() => update(end));
});
chrome.alarms.onAlarm.addListener((a) => {
  if (a.name !== "jonas") return;
  serial(async () => {
    const cur = await session.get("current", null);
    if (cur && Date.now() - cur.start > SPLIT_MS) {
      const now = Date.now();
      await closeSegment(now);
      await session.set({ current: { ...cur, start: now } });
    }
    await flush(false);
  }).then(() => update());
});
chrome.runtime.onStartup.addListener(() => serial(() => flush(true)));
chrome.runtime.onInstalled.addListener(() => serial(() => flush(true)));

// --- Fra popup-en ---
chrome.runtime.onMessage.addListener((msg, _sender, reply) => {
  const run = async () => {
    if (msg.type === "connect") {
      await closeSegment(Date.now());
      await local.set({ server: msg.server, token: msg.token, app: msg.app, problem: null, active: true });
      await flush(true);
      return { ok: true, problem: await local.get("problem", null) };
    }
    if (msg.type === "disconnect") {
      await closeSegment(Date.now());
      await chrome.storage.local.remove(["token", "queue", "sent", "rules", "rensing", "problem", "last_sent"]);
      return { ok: true };
    }
    if (msg.type === "pause") {
      await closeSegment(Date.now());
      await local.set({ paused_until: msg.minutes ? Date.now() + msg.minutes * 60_000 : 0 });
      return { ok: true };
    }
    if (msg.type === "forget") {
      const cutoff = Date.now() - 15 * 60_000;
      await session.set({ current: null });
      const queue = await local.get("queue", []);
      await local.set({ queue: queue.filter((e) => Date.parse(e.until) < cutoff) });
      const r = await post("api/skjerm/glem", { minutter: 15 }).catch(() => ({ status: 0 }));
      return { ok: r.status === 200 };
    }
    if (msg.type === "flush") { await flush(true); return { ok: true }; }
    return { ok: false };
  };
  serial(async () => reply(await run().catch((e) => ({ ok: false, error: String(e?.message ?? e) }))));
  return true; // svaret kommer senere
});
