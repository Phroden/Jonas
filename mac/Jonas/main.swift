// Jonas – liten app i menylinjen på Macen som sender skjermloggen til Herah (api/skjerm.ts).
//
// Hvert 5. sekund: hvilket program som er foran, vindustittelen (Tilgjengelighet) og adressen i nettleseren (AppleScript).
// Når noe endrer seg, blir det forrige en oppføring med start og slutt. Hvert minutt sendes det som har samlet seg.
// Ingen skjermbilder, ingen tastetrykk, ingen tekst fra vinduene – bare program, tittel og adresse.
//
// Personvern på Macen også (før noe sendes):
//   • Reglene og rensemønstrene fra Herah: passord, bank, elevdata og Herah selv sendes aldri, meldinger/e-post bare som programnavn.
//     Ingenting registreres før Herah har sendt dem første gang.
//   • Private vinduer i Vivaldi, Chrome, Edge og Brave sendes aldri. Safari sier ikke fra om private vinduer – bruk pause.
//   • Ingenting registreres når du er borte (5 min uten mus/tastatur), skjermen er låst, i pause, eller loggen er av i Herah.
//   • Adresser sendes uten ?spørring og #fragment. Nøkkelen ligger i nøkkelringen og kan bare sende (og glemme egne siste minutter).
//
// Bygges med mac/install.sh (swiftc, Command Line Tools). macOS 13 eller nyere.
import AppKit
import ApplicationServices
import ServiceManagement
import Security

let defaults = UserDefaults.standard
let keychainService = "no.frodewerner.herah.jonas"
let idleLimit: TimeInterval = 300      // borte etter 5 min uten aktivitet
let minSegment: TimeInterval = 10      // kortere enn 10 s sendes ikke
let maxQueue = 2000

// MARK: - Nøkkelringen

enum Keychain {
  static var base: [String: Any] {
    [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: keychainService, kSecAttrAccount as String: "token"]
  }
  static func save(_ token: String) {
    SecItemDelete(base as CFDictionary)
    var add = base
    add[kSecValueData as String] = Data(token.utf8)
    add[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
    SecItemAdd(add as CFDictionary, nil)
  }
  static func load() -> String? {
    var q = base
    q[kSecReturnData as String] = true
    q[kSecMatchLimit as String] = kSecMatchLimitOne
    var out: AnyObject?
    guard SecItemCopyMatching(q as CFDictionary, &out) == errSecSuccess, let d = out as? Data else { return nil }
    return String(data: d, encoding: .utf8)
  }
}

// MARK: - Regler og rensing – kommer fra Herah i svaret på hver sending («regler» og «rensing»), så de finnes bare der.
// Ingenting registreres før de er hentet første gang (de huskes mellom oppstarter).

struct Rule: Codable { let match: String; let mode: String }
struct Redaction: Codable { let monster: String; let erstatt: String }

func ruleHits(_ r: Rule, app: String, host: String) -> Bool {
  let m = r.match.lowercased(), a = app.lowercased()
  if m.contains(".") { return (!host.isEmpty && (host == m || host.hasSuffix("." + m))) || a == m }
  return a.contains(m) || (!host.isEmpty && host.contains(m))
}

/// nil = sendes som den er, "skjul" = sendes ikke, "bare_program" = bare programnavnet
func decide(_ list: [Rule], app: String, host: String) -> String? {
  var out: String? = nil
  for r in list where ruleHits(r, app: app, host: host) {
    if r.mode == "skjul" { return "skjul" }
    out = "bare_program"
  }
  return out
}

/// Gjør mønstrene fra Herah om til regulære uttrykk – eller nil når de mangler eller ett av dem ikke kan brukes.
/// Da sendes ingen titler (bare programnavn) til mønstrene virker igjen: hellere for lite enn noe urenset.
func compileRedactions(_ list: [Redaction]) -> [(NSRegularExpression, String)]? {
  if list.isEmpty { return nil }
  var out: [(NSRegularExpression, String)] = []
  for r in list {
    guard let re = try? NSRegularExpression(pattern: r.monster) else { return nil }
    out.append((re, NSRegularExpression.escapedTemplate(for: r.erstatt)))
  }
  return out
}

/// Renset tekst, eller nil når den ikke kan renses (da sendes den ikke)
func redact(_ s: String, _ redactions: [(NSRegularExpression, String)]?) -> String? {
  guard let redactions else { return nil }
  var out = s
  for (re, template) in redactions {
    out = re.stringByReplacingMatches(in: out, range: NSRange(out.startIndex..., in: out), withTemplate: template)
  }
  return out
}

func cleanURL(_ raw: String) -> (url: String, host: String)? {
  guard var c = URLComponents(string: raw), let scheme = c.scheme?.lowercased(), scheme == "https" || scheme == "http",
        let h = c.host?.lowercased(), !h.isEmpty else { return nil }
  c.query = nil; c.fragment = nil; c.user = nil; c.password = nil; c.host = h
  guard let s = c.string else { return nil }
  return (String(s.prefix(500)), h)
}

// MARK: - Det som er på skjermen

struct Snap: Equatable { var app: String; var bundle: String; var title: String?; var url: String?; var host: String; var isPrivate: Bool }
struct Entry: Codable { var at: String; var until: String; var app: String; var title: String?; var url: String? }
extension ISO8601DateFormatter {
  /// Herah sender tidspunkter med millisekunder (toISOString)
  static let withFraction: ISO8601DateFormatter = { let f = ISO8601DateFormatter(); f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]; return f }()
}
struct Reply: Decodable { let aktiv: Bool; let regler: [Rule]?; let rensing: [Redaction]?; let pause_til: String? }
struct ErrorReply: Decodable { let error: String }

func chromium(_ id: String) -> String {
  """
  tell application id "\(id)"
    if (count of windows) = 0 then return ""
    if mode of front window is "incognito" then return "PRIVATE"
    return URL of active tab of front window
  end tell
  """
}
/// Vivaldi bygger på Chromium. Kan den ikke si om vinduet er privat, svarer skriptet «UNKNOWN» foran adressen,
/// og da behandles Vivaldi som Safari (bruk pause i private vinduer).
let vivaldi = """
tell application id "com.vivaldi.Vivaldi"
  if (count of windows) = 0 then return ""
  set m to "UNKNOWN"
  try
    set m to (mode of front window) as text
  end try
  if m is "incognito" then return "PRIVATE"
  return URL of active tab of front window
end tell
"""
let browserScripts: [String: String] = [
  "com.vivaldi.Vivaldi": vivaldi,
  "com.apple.Safari": "tell application id \"com.apple.Safari\" to if (count of windows) > 0 then return URL of current tab of front window",
  "com.google.Chrome": chromium("com.google.Chrome"),
  "com.microsoft.edgemac": chromium("com.microsoft.edgemac"),
  "com.brave.Browser": chromium("com.brave.Browser"),
]

func windowTitle(pid: pid_t) -> String? {
  guard AXIsProcessTrusted() else { return nil }
  let appEl = AXUIElementCreateApplication(pid)
  AXUIElementSetMessagingTimeout(appEl, 1.0)
  var win: CFTypeRef?
  guard AXUIElementCopyAttributeValue(appEl, kAXFocusedWindowAttribute as CFString, &win) == .success, let w = win,
        CFGetTypeID(w) == AXUIElementGetTypeID() else { return nil }
  var title: CFTypeRef?
  guard AXUIElementCopyAttributeValue(w as! AXUIElement, kAXTitleAttribute as CFString, &title) == .success,
        let t = (title as? String)?.trimmingCharacters(in: .whitespacesAndNewlines), !t.isEmpty else { return nil }
  return String(t.prefix(300))
}

// MARK: - Appen

final class App: NSObject, NSApplicationDelegate, NSMenuDelegate {
  let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
  let menu = NSMenu()
  let iso = ISO8601DateFormatter()
  var token: String? = Keychain.load()
  var current: (snap: Snap, start: Date)?
  var queue: [Entry] = []
  var serverRules: [Rule] = []
  var redactions: [(NSRegularExpression, String)]? = nil
  var pausedUntil: Date?
  var serverActive = true
  var serverPause: Date?
  var locked = false
  var sending = false
  var lastCheck = Date.distantPast
  var lastSent: Date?
  var problem: String?
  var scripts: [String: NSAppleScript] = [:]
  var sent: [Entry] = []                 // de siste som gikk til Herah (bare i minnet, borte når Jonas avsluttes)
  var skipped: [String: Int] = [:]       // hva Macen hoppet over siden oppstart, og hvorfor
  let maxSent = 200

  var allRules: [Rule] {
    var list = serverRules
    if let h = serverURL?.host?.lowercased() { list.append(Rule(match: h, mode: "skjul")) }
    return list
  }
  var serverURL: URL? { defaults.string(forKey: "server").flatMap { URL(string: $0) } }

  var queueFile: URL {
    let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("Jonas")
    try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    return dir.appendingPathComponent("queue.json")
  }

  func applicationDidFinishLaunching(_ n: Notification) {
    NSApp.setActivationPolicy(.accessory)
    if let d = defaults.data(forKey: "rules"), let r = try? JSONDecoder().decode([Rule].self, from: d) { serverRules = r }
    if let d = defaults.data(forKey: "rensing"), let r = try? JSONDecoder().decode([Redaction].self, from: d) { redactions = compileRedactions(r) }
    if let d = try? Data(contentsOf: queueFile), let q = try? JSONDecoder().decode([Entry].self, from: d) { queue = q }
    menu.delegate = self
    item.menu = menu
    updateIcon()

    let dnc = DistributedNotificationCenter.default()
    dnc.addObserver(self, selector: #selector(screenLocked(_:)), name: NSNotification.Name("com.apple.screenIsLocked"), object: nil)
    dnc.addObserver(self, selector: #selector(screenUnlocked(_:)), name: NSNotification.Name("com.apple.screenIsUnlocked"), object: nil)
    let wnc = NSWorkspace.shared.notificationCenter
    wnc.addObserver(self, selector: #selector(screenLocked(_:)), name: NSWorkspace.willSleepNotification, object: nil)
    wnc.addObserver(self, selector: #selector(screenUnlocked(_:)), name: NSWorkspace.didWakeNotification, object: nil)

    Timer.scheduledTimer(timeInterval: 5, target: self, selector: #selector(tick), userInfo: nil, repeats: true)
    Timer.scheduledTimer(timeInterval: 60, target: self, selector: #selector(minute), userInfo: nil, repeats: true)

    if !AXIsProcessTrusted() {
      let opts = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
      _ = AXIsProcessTrustedWithOptions(opts)
    }
    if token == nil {
      DispatchQueue.main.asyncAfter(deadline: .now() + 1) { self.showConnect() }
    } else {
      flush(force: true)
    }
  }

  func applicationWillTerminate(_ n: Notification) {
    closeSegment(end: Date())
    if let d = try? JSONEncoder().encode(queue) { try? d.write(to: queueFile, options: .atomic) }
  }

  // MARK: Registrering

  var isPaused: Bool { if let p = pausedUntil { return p > Date() } else { return false } }

  @objc func tick() {
    let now = Date()
    if let p = pausedUntil, p <= now { pausedUntil = nil }
    updateIcon()
    guard token != nil, !serverRules.isEmpty, serverActive, !isPaused, !locked else { closeSegment(end: now); return }
    let kinds: [CGEventType] = [.mouseMoved, .keyDown, .leftMouseDown, .rightMouseDown, .scrollWheel, .leftMouseDragged]
    let idle = kinds.map { CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: $0) }.min() ?? 0
    if idle > idleLimit { closeSegment(end: now.addingTimeInterval(-idle)); return }
    guard let snap = snapshot() else { closeSegment(end: now); return }
    if let c = current, c.snap == snap { return }
    closeSegment(end: now)
    current = (snap, now)
  }

  func snapshot() -> Snap? {
    guard let fa = NSWorkspace.shared.frontmostApplication else { return nil }
    let bundle = fa.bundleIdentifier ?? ""
    if bundle == Bundle.main.bundleIdentifier || bundle == "com.apple.loginwindow" || bundle == "com.apple.ScreenSaver.Engine" { return nil }
    let name = fa.localizedName ?? bundle
    // Programmer som aldri skal lagres: ikke les tittelen en gang
    if decide(allRules, app: name, host: "") == "skjul" { return Snap(app: name, bundle: bundle, title: nil, url: nil, host: "", isPrivate: false) }
    var title = windowTitle(pid: fa.processIdentifier)
    var url: String? = nil, host = "", priv = false
    if let src = browserScripts[bundle] {
      let s = scripts[bundle] ?? NSAppleScript(source: src)
      scripts[bundle] = s
      var err: NSDictionary?
      if let r = s?.executeAndReturnError(&err), err == nil, let v = r.stringValue {
        if v == "PRIVATE" { priv = true } else if let c = cleanURL(v) { url = c.url; host = c.host }
      }
    }
    if priv { title = nil }
    return Snap(app: name, bundle: bundle, title: title, url: url, host: host, isPrivate: priv)
  }

  func closeSegment(end: Date) {
    guard let c = current else { return }
    current = nil
    let stop = max(c.start, min(end, Date()))
    guard stop.timeIntervalSince(c.start) >= minSegment else { return }
    let s = c.snap
    let mode = decide(allRules, app: s.app, host: s.host)
    if s.isPrivate { skipped["\(s.app) – privat vindu", default: 0] += 1; return }
    if mode == "skjul" { skipped[s.host.isEmpty ? s.app : "\(s.app) – \(s.host)", default: 0] += 1; return }
    let keep = mode != "bare_program"
    queue.append(Entry(at: iso.string(from: c.start), until: iso.string(from: stop), app: s.app,
                       title: keep ? s.title.flatMap { redact($0, redactions) } : nil, url: keep ? s.url : nil))
    if queue.count > maxQueue { queue.removeFirst(queue.count - maxQueue) }
  }

  @objc func minute() {
    // Et vindu som står lenge, sendes i biter (Herah slår dem sammen igjen)
    if let c = current, Date().timeIntervalSince(c.start) > 120 {
      let snap = c.snap, now = Date()
      closeSegment(end: now)
      current = (snap, now)
    }
    flush(force: false)
  }

  // MARK: Sending

  func request(_ path: String, body: Data) -> URLRequest? {
    guard let token, let base = serverURL else { return nil }
    var req = URLRequest(url: base.appendingPathComponent(path))
    req.httpMethod = "POST"
    req.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
    req.setValue("application/json", forHTTPHeaderField: "Content-Type")
    req.httpBody = body
    req.timeoutInterval = 20
    return req
  }

  func flush(force: Bool) {
    if sending { return }
    // Er loggen av i Herah, spør vi bare hvert 5. minutt om den er slått på
    if queue.isEmpty && !force && Date().timeIntervalSince(lastCheck) < 300 { return }
    let batch = Array(queue.prefix(500))
    guard let body = try? JSONEncoder().encode(["entries": batch]), let req = request("api/skjerm/logg", body: body) else { return }
    sending = true
    lastCheck = Date()
    URLSession.shared.dataTask(with: req) { data, resp, err in
      let code = (resp as? HTTPURLResponse)?.statusCode ?? 0
      DispatchQueue.main.async {
        self.sending = false
        if code == 200, let data, let r = try? JSONDecoder().decode(Reply.self, from: data) {
          self.queue.removeFirst(min(batch.count, self.queue.count))
          self.sent.append(contentsOf: batch)
          if self.sent.count > self.maxSent { self.sent.removeFirst(self.sent.count - self.maxSent) }
          self.serverActive = r.aktiv
          // Pause satt i Herah (Jonas-panelet): gjelder alle enhetene
          self.serverPause = r.pause_til.flatMap { ISO8601DateFormatter.withFraction.date(from: $0) ?? ISO8601DateFormatter().date(from: $0) }
          if let regler = r.regler {
            self.serverRules = regler
            if let d = try? JSONEncoder().encode(regler) { defaults.set(d, forKey: "rules") }
          }
          if let rensing = r.rensing {
            self.redactions = compileRedactions(rensing)
            if let d = try? JSONEncoder().encode(rensing) { defaults.set(d, forKey: "rensing") }
          }
          if !batch.isEmpty { self.lastSent = Date() }
          self.problem = nil
          if self.queue.count > 0 && batch.count == 500 { self.flush(force: true) }
        } else if code == 401 {
          self.problem = "Nøkkelen virker ikke – koble til på nytt"
        } else if let data, let e = try? JSONDecoder().decode(ErrorReply.self, from: data) {
          self.problem = e.error
        } else {
          self.problem = err != nil ? "Får ikke kontakt med Herah – prøver igjen" : "Feil fra Herah (\(code))"
        }
        self.updateIcon()
      }
    }.resume()
  }

  // MARK: Menyen

  func updateIcon() {
    let on = token != nil && !serverRules.isEmpty && serverActive && !isPaused && problem == nil
    let img = NSImage(systemSymbolName: on ? "eye" : "eye.slash", accessibilityDescription: on ? "Jonas logger" : "Jonas logger ikke")
    img?.isTemplate = true
    item.button?.image = img
  }

  func hhmm(_ d: Date) -> String {
    let f = DateFormatter(); f.locale = Locale(identifier: "nb_NO"); f.dateFormat = "HH:mm"; return f.string(from: d)
  }

  func statusText() -> String {
    if token == nil { return "Ikke koblet til Herah" }
    if let p = problem { return p }
    if let p = pausedUntil, p > Date() {
      return Calendar.current.isDateInToday(p) ? "Pause til kl. \(hhmm(p))" : "Pause til i morgen kl. \(hhmm(p))"
    }
    if !serverActive, let p = serverPause, p > Date() { return "Pause fra Herah til kl. \(hhmm(p))" }
    if !serverActive { return "Skjermloggen er av i Herah" }
    if serverRules.isEmpty { return "Venter på svar fra Herah …" }
    if redactions == nil { return "Logger bare programnavn – rensingen fra Herah virker ikke" }
    if locked { return "Venter – skjermen er låst" }
    if let c = current { return "Logger: \(c.snap.app)" }
    return "Logger (venter på aktivitet)"
  }

  @discardableResult
  func add(_ title: String, _ action: Selector?, key: String = "") -> NSMenuItem {
    let i = NSMenuItem(title: title, action: action, keyEquivalent: key)
    i.target = action == nil ? nil : self
    i.isEnabled = action != nil
    menu.addItem(i)
    return i
  }

  func menuNeedsUpdate(_ m: NSMenu) {
    menu.removeAllItems()
    menu.autoenablesItems = false
    add(statusText(), nil)
    if let s = lastSent { add("Sist sendt kl. \(hhmm(s))", nil) }
    if queue.count > 0 { add("\(queue.count) venter på å bli sendt", nil) }
    menu.addItem(.separator())
    if isPaused {
      add("Fortsett nå", #selector(resume))
    } else {
      add("Pause 15 min", #selector(pause15))
      add("Pause 1 time", #selector(pause60))
      add("Pause til i morgen", #selector(pauseTomorrow))
    }
    add("Glem siste 15 min", #selector(forget15))
    menu.addItem(.separator())
    add("Vis det Jonas har sendt …", #selector(showSent))
    add("Åpne Jonas i Herah", #selector(openHerah))
    add("Koble til Herah …", #selector(showConnect))
    add("Start ved innlogging", #selector(toggleLogin)).state = SMAppService.mainApp.status == .enabled ? .on : .off
    if !AXIsProcessTrusted() { add("Gi tillatelse til vindustitler …", #selector(openAccessibility)) }
    menu.addItem(.separator())
    add("Avslutt Jonas", #selector(quit), key: "q")
  }

  func pause(until d: Date) { pausedUntil = d; closeSegment(end: Date()); updateIcon() }
  @objc func pause15() { pause(until: Date().addingTimeInterval(15 * 60)) }
  @objc func pause60() { pause(until: Date().addingTimeInterval(60 * 60)) }
  @objc func pauseTomorrow() {
    let tomorrow = Calendar.current.date(byAdding: .day, value: 1, to: Date())!
    pause(until: Calendar.current.date(bySettingHour: 6, minute: 0, second: 0, of: tomorrow) ?? tomorrow)
  }
  @objc func resume() { pausedUntil = nil; updateIcon() }

  @objc func forget15() {
    let cutoff = Date().addingTimeInterval(-15 * 60)
    current = nil
    queue.removeAll { (iso.date(from: $0.until) ?? .distantPast) >= cutoff }
    guard let body = try? JSONSerialization.data(withJSONObject: ["minutter": 15]), let req = request("api/skjerm/glem", body: body) else { return }
    URLSession.shared.dataTask(with: req) { _, resp, _ in
      let code = (resp as? HTTPURLResponse)?.statusCode ?? 0
      DispatchQueue.main.async {
        self.info(code == 200 ? "De siste 15 minuttene er glemt." : "Fikk ikke slettet i Herah (\(code)). Bruk «Slett siste 15 min» på Jonas-siden i Herah.")
      }
    }.resume()
  }

  @objc func openHerah() {
    guard let base = serverURL, let u = URL(string: base.absoluteString.trimmingCharacters(in: CharacterSet(charactersIn: "/")) + "/#/jonas") else { return }
    NSWorkspace.shared.open(u)
  }

  @objc func openAccessibility() {
    if let u = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") { NSWorkspace.shared.open(u) }
  }

  @objc func toggleLogin() {
    do {
      if SMAppService.mainApp.status == .enabled { try SMAppService.mainApp.unregister() } else { try SMAppService.mainApp.register() }
    } catch {
      info("Fikk ikke endret oppstart ved innlogging: \(error.localizedDescription)")
    }
  }

  @objc func quit() { NSApp.terminate(nil) }

  /// Lesbar liste over det som gikk til Herah, nyeste først. Skrives til en midlertidig fil og åpnes i standard tekstprogram.
  @objc func showSent() {
    let df = DateFormatter(); df.locale = Locale(identifier: "nb_NO"); df.dateFormat = "d.M. 'kl.' HH:mm:ss"
    let tf = DateFormatter(); tf.locale = Locale(identifier: "nb_NO"); tf.dateFormat = "HH:mm:ss"
    var lines = ["Det Jonas har sendt til Herah – de siste \(sent.count), nyeste først",
                 "Lista finnes bare på denne Macen og forsvinner når Jonas avsluttes.",
                 "Herah renser og sjekker reglene én gang til før noe lagres. Det som faktisk er lagret, ser du på Jonas-siden i Herah.", ""]
    if sent.isEmpty { lines.append("(Ingenting er sendt siden Jonas startet.)") }
    for e in sent.reversed() {
      let a = iso.date(from: e.at), b = iso.date(from: e.until)
      lines.append("\(a.map { df.string(from: $0) } ?? e.at)–\(b.map { tf.string(from: $0) } ?? e.until)   \(e.app)")
      if let t = e.title { lines.append("    Tittel:  \(t)") }
      if let u = e.url { lines.append("    Adresse: \(u)") }
      if e.title == nil && e.url == nil { lines.append("    (bare programnavnet)") }
    }
    if !queue.isEmpty { lines += ["", "Venter på å bli sendt: \(queue.count)"] }
    lines += ["", "Hoppet over på Macen siden oppstart (sendes aldri):"]
    if skipped.isEmpty { lines.append("    (ingenting)") }
    for (what, n) in skipped.sorted(by: { $0.value > $1.value }) { lines.append("    \(what): \(n)") }
    let url = FileManager.default.temporaryDirectory.appendingPathComponent("Jonas – sendt til Herah.txt")
    do {
      try lines.joined(separator: "\n").write(to: url, atomically: true, encoding: .utf8)
      NSWorkspace.shared.open(url)
    } catch {
      info("Fikk ikke laget lista: \(error.localizedDescription)")
    }
  }

  /// Åpner du Jonas fra Programmer mens den kjører (f.eks. når øyet er skjult bak kamerahakket), vises status her.
  func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
    NSApp.activate(ignoringOtherApps: true)
    let a = NSAlert()
    a.messageText = "Jonas kjører"
    a.informativeText = statusText() + (lastSent.map { "\nSist sendt kl. \(hhmm($0))" } ?? "") +
      "\n\nSer du ikke øyet i menylinjen, kan det være skjult bak kamerahakket når programmet foran har mange menyer. " +
      "Klikk på skrivebordet, så kommer det fram."
    a.addButton(withTitle: "OK")
    a.addButton(withTitle: "Vis det Jonas har sendt")
    a.addButton(withTitle: isPaused ? "Fortsett nå" : "Pause 15 min")
    switch a.runModal() {
    case .alertSecondButtonReturn: showSent()
    case .alertThirdButtonReturn: if isPaused { resume() } else { pause15() }
    default: break
    }
    return false
  }

  @objc func screenLocked(_ n: Notification) { locked = true; closeSegment(end: Date()) }
  @objc func screenUnlocked(_ n: Notification) { locked = false }

  func info(_ text: String) {
    NSApp.activate(ignoringOtherApps: true)
    let a = NSAlert()
    a.messageText = "Jonas"
    a.informativeText = text
    a.runModal()
  }

  @objc func showConnect() {
    NSApp.activate(ignoringOtherApps: true)
    let a = NSAlert()
    a.messageText = "Koble til Herah"
    a.informativeText = "Lag en enhet under Apper → Jonas i Herah og lim inn nøkkelen her. Den lagres i nøkkelringen og kan bare sende til skjermloggen."
    let server = NSTextField(string: defaults.string(forKey: "server") ?? "https://herah.frodewerner.no")
    let key = NSSecureTextField(string: "")
    key.placeholderString = "fws_…"
    server.frame = NSRect(x: 0, y: 32, width: 340, height: 24)
    key.frame = NSRect(x: 0, y: 0, width: 340, height: 24)
    let box = NSView(frame: NSRect(x: 0, y: 0, width: 340, height: 56))
    box.addSubview(server)
    box.addSubview(key)
    a.accessoryView = box
    a.addButton(withTitle: "Koble til")
    a.addButton(withTitle: "Avbryt")
    a.window.initialFirstResponder = key
    guard a.runModal() == .alertFirstButtonReturn else { return }
    let s = server.stringValue.trimmingCharacters(in: .whitespacesAndNewlines).trimmingCharacters(in: CharacterSet(charactersIn: "/"))
    let t = key.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
    guard let u = URL(string: s), u.scheme == "https" || ["localhost", "127.0.0.1"].contains(u.host ?? "") else {
      info("Adressen må begynne med https://"); return
    }
    guard t.hasPrefix("fws_") else { info("Nøkkelen skal begynne med fws_ – lag den under Apper → Jonas i Herah."); return }
    defaults.set(s, forKey: "server")
    Keychain.save(t)
    token = t
    problem = nil
    serverActive = true
    flush(force: true)
    if !AXIsProcessTrusted() {
      info("Koblet til. Gi også Jonas tillatelse under Personvern og sikkerhet → Tilgjengelighet, ellers sendes bare programnavnene.")
      openAccessibility()
    }
  }
}

let app = NSApplication.shared
let delegate = App()
app.delegate = delegate
app.run()
