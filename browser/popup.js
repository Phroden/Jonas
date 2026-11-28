// Jonas for nettleseren – popup-en: oppsett, status, pause, «Glem siste 15 min» og det som er sendt.
const $ = (id) => document.getElementById(id);
const send = (msg) => chrome.runtime.sendMessage(msg);
const clock = (t) => new Date(t).toLocaleTimeString("nb-NO", { hour: "2-digit", minute: "2-digit" });

async function render() {
  const s = await chrome.storage.local.get(["server", "token", "app", "rules", "rensing", "active", "paused_until", "server_pause", "problem", "last_sent", "queue"]);
  $("setup").hidden = !!s.token;
  $("main").hidden = !s.token;
  if (!s.token) {
    if (s.server) $("server").value = s.server;
    $("app").value = s.app || JonasLib.guessBrowser(navigator);
    return;
  }
  const paused = (s.paused_until || 0) > Date.now();
  const st = $("status");
  st.className = "status";
  if (s.problem) { st.textContent = s.problem; st.classList.add("err"); }
  else if (paused) st.textContent = `Pause til kl. ${clock(s.paused_until)}`;
  else if (s.active === false && (s.server_pause || 0) > Date.now()) st.textContent = `Pause fra Herah til kl. ${clock(s.server_pause)}`;
  else if (s.active === false) st.textContent = "Skjermloggen er av i Herah";
  else if (!s.rules) st.textContent = "Venter på svar fra Herah …";
  else if (!JonasLib.patternsOk(s.rensing)) { st.textContent = "Logger bare nettleserens navn – rensingen fra Herah virker ikke"; st.classList.add("err"); }
  else { st.textContent = `Logger ${s.app || "nettleseren"}`; st.classList.add("on"); }
  const waiting = (s.queue || []).length;
  $("last").textContent = [s.last_sent ? `Sist sendt kl. ${clock(s.last_sent)}` : "Ingenting sendt ennå", waiting ? `${waiting} venter` : ""].filter(Boolean).join(" · ");
  $("resume").hidden = !paused;
  for (const b of document.querySelectorAll("[data-pause]")) b.hidden = paused;
}

$("connect").addEventListener("click", async () => {
  const msg = $("setup-msg");
  msg.className = "msg";
  let origin;
  try {
    const u = new URL($("server").value.trim());
    if (u.protocol !== "https:" && u.hostname !== "localhost") throw new Error();
    origin = u.origin;
  } catch { msg.textContent = "Adressen må begynne med https://"; msg.classList.add("err"); return; }
  const token = $("token").value.trim();
  if (!token.startsWith("fws_")) { msg.textContent = "Nøkkelen skal begynne med fws_ – lag den under Apper → Jonas i Herah."; msg.classList.add("err"); return; }
  // Nettleseren må gi lov til å sende til Herah (herah.frodewerner.no er godkjent fra før)
  const ok = await chrome.permissions.request({ origins: [`${origin}/*`] }).catch(() => false);
  if (!ok) { msg.textContent = "Nettleseren ga ikke lov til å sende til den adressen."; msg.classList.add("err"); return; }
  msg.textContent = "Kobler til …";
  const r = await send({ type: "connect", server: origin, token, app: $("app").value.trim() || "Nettleser" });
  if (r?.problem) { msg.textContent = r.problem; msg.classList.add("err"); }
  await render();
});

for (const b of document.querySelectorAll("[data-pause]")) b.addEventListener("click", async () => { await send({ type: "pause", minutes: Number(b.dataset.pause) }); render(); });
$("resume").addEventListener("click", async () => { await send({ type: "pause", minutes: 0 }); render(); });
$("forget").addEventListener("click", async (e) => {
  const r = await send({ type: "forget" });
  e.target.textContent = r?.ok ? "Glemt ✓" : "Fikk ikke slettet – bruk Jonas-siden i Herah";
});
$("show").addEventListener("click", async () => {
  const list = $("sent");
  if (!list.hidden) { list.hidden = true; return; }
  const sent = ((await chrome.storage.local.get("sent")).sent || []).slice().reverse();
  list.replaceChildren(...(sent.length ? sent.map((e) => {
    const li = document.createElement("li");
    const head = document.createElement("small");
    head.textContent = `${clock(e.at)}–${clock(e.until)} · ${e.app}`;
    const body = document.createElement("div");
    body.textContent = [e.title, e.url].filter(Boolean).join(" — ") || "(bare nettleserens navn)";
    li.append(head, body);
    return li;
  }) : [Object.assign(document.createElement("li"), { textContent: "Ingenting er sendt ennå." })]));
  list.hidden = false;
});
$("open").addEventListener("click", async (e) => {
  e.preventDefault();
  const { server } = await chrome.storage.local.get("server");
  if (server) chrome.tabs.create({ url: `${server}/#/jonas` });
});
$("disconnect").addEventListener("click", async () => {
  if (!confirm("Koble fra Herah? Det som ikke er sendt, forsvinner.")) return;
  await send({ type: "disconnect" });
  render();
});
render();
