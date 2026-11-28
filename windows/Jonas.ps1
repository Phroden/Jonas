#Requires -Version 5.1
# Jonas for Windows – et ikon (hunden med halsbånd) i systemstatusfeltet (nede til høyre) som sender skjermloggen til Herah (api/skjerm.ts).
#
# Hvert 5. sekund: hvilket program som er foran og vindustittelen. Når noe endrer seg, blir det forrige en oppføring
# med start og slutt. Hvert minutt sendes det som har samlet seg. Ingen skjermbilder, ingen tastetrykk, ingen tekst fra vinduene.
# Nettleservinduer hoppes alltid over: adressene sendes av nettleserutvidelsen (browser/), som aldri kjører i private vinduer.
#
# Personvern (før noe sendes):
#   • Reglene fra Herah (passord, bank, elevdata, Herah selv …) – ingenting registreres før de er hentet første gang.
#   • Titlene renses for e-post, telefon, fødselsnummer, konto- og kortnummer og nøkler (mønstrene kommer fra Herah).
#   • Ingenting registreres når du er borte (5 min uten mus/tastatur), skjermen er låst, i pause, eller loggen er av i Herah.
#   • Nøkkelen er kryptert for Windows-brukeren din (DPAPI) i %APPDATA%\Jonas\config.json, og kan bare sende.
#
# Bare Windows PowerShell 5.1 og .NET Framework, som følger med Windows 10/11 – også på ARM (Snapdragon). Installeres med install.ps1.

Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing
Add-Type -AssemblyName System.Security

# Loggfil for feil: Jonas kjører i skjult vindu, så uten den ser ingen hvorfor den stopper. Bare feilmeldinger og oppstart –
# aldri titler, programmer eller annet Jonas registrerer. Holdes under 100 kB.
$LogFile = Join-Path $env:APPDATA 'Jonas\jonas.log'
function Write-JonasLog([string]$text) {
  try {
    New-Item -ItemType Directory -Force -Path (Split-Path $LogFile) | Out-Null
    if ((Test-Path $LogFile) -and (Get-Item $LogFile).Length -gt 100KB) { Remove-Item $LogFile -Force }
    Add-Content -Path $LogFile -Encoding UTF8 -Value ('{0:yyyy-MM-dd HH:mm:ss}  {1}' -f (Get-Date), $text)
  } catch { }
}
# Stopper skriptet på en feil, står den i loggen
trap { Write-JonasLog ("Stoppet: $($_.Exception.Message) (linje $($_.InvocationInfo.ScriptLineNumber))"); break }
Write-JonasLog "Starter ($PSCommandPath, PowerShell $($PSVersionTable.PSVersion), $env:PROCESSOR_ARCHITECTURE)"
[System.Windows.Forms.Application]::EnableVisualStyles()

# Én Jonas om gangen. Holder en annen Jonas fortsatt på å avslutte (f.eks. rett etter install.ps1), venter vi litt på den
# i stedet for å gi opp – ellers startet ikke den nye etter en oppdatering.
$created = $false
$script:Mutex = New-Object System.Threading.Mutex($true, 'Local\JonasHerah', [ref]$created)
if (-not $created) {
  $owned = $false
  try { $owned = $script:Mutex.WaitOne(10000) } catch [System.Threading.AbandonedMutexException] { $owned = $true }  # den gamle ble stoppet
  if (-not $owned) {
    Write-JonasLog 'Avslutter: en annen Jonas kjører allerede'
    [System.Windows.Forms.MessageBox]::Show("Jonas kjører allerede. Se etter Jonas-ikonet (hunden) nede til høyre – det kan ligge under ˄.", 'Jonas') | Out-Null
    exit
  }
}

Add-Type -TypeDefinition @'
using System;
using System.Runtime.InteropServices;
using System.Text;
public static class JonasWin {
  [DllImport("user32.dll")] static extern IntPtr GetForegroundWindow();
  [DllImport("user32.dll", CharSet = CharSet.Unicode)] static extern int GetWindowText(IntPtr h, StringBuilder s, int n);
  [DllImport("user32.dll")] static extern uint GetWindowThreadProcessId(IntPtr h, out uint pid);
  [StructLayout(LayoutKind.Sequential)] struct LASTINPUTINFO { public uint cbSize; public uint dwTime; }
  [DllImport("user32.dll")] static extern bool GetLastInputInfo(ref LASTINPUTINFO i);
  [DllImport("kernel32.dll")] static extern IntPtr OpenProcess(uint access, bool inherit, uint pid);
  [DllImport("kernel32.dll", CharSet = CharSet.Unicode)] static extern bool QueryFullProcessImageName(IntPtr h, int flags, StringBuilder sb, ref int size);
  [DllImport("kernel32.dll")] static extern bool CloseHandle(IntPtr h);
  // Filstien til programmet – virker også for emulerte (x64) programmer på ARM, der Process.MainModule kan feile
  public static string ImagePath(uint pid) {
    IntPtr h = OpenProcess(0x1000, false, pid);  // PROCESS_QUERY_LIMITED_INFORMATION
    if (h == IntPtr.Zero) return null;
    try { var sb = new StringBuilder(1024); int n = sb.Capacity; return QueryFullProcessImageName(h, 0, sb, ref n) ? sb.ToString() : null; }
    finally { CloseHandle(h); }
  }
  public static uint ForegroundPid() { uint pid; GetWindowThreadProcessId(GetForegroundWindow(), out pid); return pid; }
  public static string ForegroundTitle() { var sb = new StringBuilder(1024); GetWindowText(GetForegroundWindow(), sb, 1024); return sb.ToString(); }
  public static double IdleSeconds() {
    var i = new LASTINPUTINFO(); i.cbSize = (uint)Marshal.SizeOf(i);
    if (!GetLastInputInfo(ref i)) return 0;
    return unchecked((uint)Environment.TickCount - i.dwTime) / 1000.0;
  }
}
'@

# Hurtigtast (RegisterHotKey) og bilde av vinduet foran (til «Husk dette vinduet»)
Add-Type -ReferencedAssemblies System.Windows.Forms, System.Drawing -TypeDefinition @'
using System;
using System.Runtime.InteropServices;
public class JonasHotkey : System.Windows.Forms.NativeWindow, IDisposable {
  [DllImport("user32.dll")] static extern bool RegisterHotKey(IntPtr h, int id, uint mods, uint vk);
  [DllImport("user32.dll")] static extern bool UnregisterHotKey(IntPtr h, int id);
  public event EventHandler Pressed;
  public bool Registered;
  public JonasHotkey(uint mods, uint vk) {
    CreateHandle(new System.Windows.Forms.CreateParams());
    Registered = RegisterHotKey(Handle, 1, mods | 0x4000, vk);  // 0x4000 = MOD_NOREPEAT
  }
  protected override void WndProc(ref System.Windows.Forms.Message m) {
    if (m.Msg == 0x0312 && Pressed != null) Pressed(this, EventArgs.Empty);  // WM_HOTKEY
    base.WndProc(ref m);
  }
  public void Dispose() { if (Registered) UnregisterHotKey(Handle, 1); DestroyHandle(); }
}
public static class JonasCapture {
  [StructLayout(LayoutKind.Sequential)] struct RECT { public int Left, Top, Right, Bottom; }
  [DllImport("user32.dll")] static extern IntPtr GetForegroundWindow();
  [DllImport("user32.dll")] static extern uint GetWindowThreadProcessId(IntPtr h, out uint pid);
  [DllImport("user32.dll")] static extern bool GetWindowRect(IntPtr h, out RECT r);
  [DllImport("user32.dll")] static extern bool IsIconic(IntPtr h);
  [DllImport("dwmapi.dll")] static extern int DwmGetWindowAttribute(IntPtr h, int attr, out RECT r, int size);
  [DllImport("user32.dll")] static extern IntPtr SetThreadDpiAwarenessContext(IntPtr ctx);
  // Bildet av vinduet foran i full oppløsning (DPI-bevisst bare mens bildet tas), eller null
  [DllImport("user32.dll")] public static extern bool IsWindow(IntPtr h);
  public static IntPtr ForegroundHandle() { return GetForegroundWindow(); }
  public static System.Drawing.Bitmap Foreground(out uint pid, out IntPtr hwnd) {
    IntPtr h = GetForegroundWindow();
    hwnd = h;
    GetWindowThreadProcessId(h, out pid);
    if (h == IntPtr.Zero || IsIconic(h)) return null;
    IntPtr old = IntPtr.Zero;
    try { old = SetThreadDpiAwarenessContext(new IntPtr(-4)); } catch { }  // PER_MONITOR_AWARE_V2
    try {
      RECT r;
      if (DwmGetWindowAttribute(h, 9, out r, Marshal.SizeOf(typeof(RECT))) != 0) GetWindowRect(h, out r);  // 9 = EXTENDED_FRAME_BOUNDS
      int w = Math.Min(r.Right - r.Left, 8000), ht = Math.Min(r.Bottom - r.Top, 8000);
      if (w < 40 || ht < 40) return null;
      var bmp = new System.Drawing.Bitmap(w, ht);
      using (var g = System.Drawing.Graphics.FromImage(bmp)) g.CopyFromScreen(r.Left, r.Top, 0, 0, new System.Drawing.Size(w, ht));
      return bmp;
    } finally { if (old != IntPtr.Zero) SetThreadDpiAwarenessContext(old); }
  }
}
// Panelvinduet: finn app-vinduet med tittelen «Jonas» (Herah setter den i vindusmodus) i Vivaldi eller Edge, og legg det nede ved ikonet.
// Nettleseren bryr seg ikke om --window-size når den kjører fra før, så vinduet flyttes og krympes her.
public static class JonasWindow {
  delegate bool EnumProc(IntPtr h, IntPtr l);
  [DllImport("user32.dll")] static extern bool EnumWindows(EnumProc cb, IntPtr l);
  [DllImport("user32.dll", CharSet = CharSet.Unicode)] static extern int GetWindowText(IntPtr h, System.Text.StringBuilder s, int max);
  [DllImport("user32.dll")] static extern bool IsWindowVisible(IntPtr h);
  [DllImport("user32.dll")] static extern uint GetWindowThreadProcessId(IntPtr h, out uint pid);
  [DllImport("user32.dll")] static extern bool ShowWindow(IntPtr h, int cmd);
  [DllImport("user32.dll")] static extern bool SetWindowPos(IntPtr h, IntPtr after, int x, int y, int w, int ht, uint flags);
  [DllImport("user32.dll")] static extern bool SetForegroundWindow(IntPtr h);
  public static IntPtr Find(string title) {
    IntPtr found = IntPtr.Zero;
    EnumWindows((h, l) => {
      if (!IsWindowVisible(h)) return true;
      var sb = new System.Text.StringBuilder(256);
      GetWindowText(h, sb, 256);
      if (sb.ToString() != title) return true;
      uint pid; GetWindowThreadProcessId(h, out pid);
      string name = "";
      try { name = System.Diagnostics.Process.GetProcessById((int)pid).ProcessName.ToLowerInvariant(); } catch { }
      if (name == "vivaldi" || name == "msedge") { found = h; return false; }
      return true;
    }, IntPtr.Zero);
    return found;
  }
  public static void Place(IntPtr h, int x, int y, int w, int ht) {
    ShowWindow(h, 9);  // SW_RESTORE: ikke maksimert
    SetWindowPos(h, IntPtr.Zero, x, y, w, ht, 0x0004 | 0x0040);  // SWP_NOZORDER | SWP_SHOWWINDOW
    SetForegroundWindow(h);
  }
}
'@

# ---------------------------------------------------------------------------
# Innstillinger
# ---------------------------------------------------------------------------
$Dir = Join-Path $env:APPDATA 'Jonas'
$ConfigFile = Join-Path $Dir 'config.json'
$QueueFile = Join-Path $Dir 'queue.json'
$StartupLnk = Join-Path ([Environment]::GetFolderPath('Startup')) 'Jonas.lnk'
$IdleLimit = 300      # borte etter 5 min uten aktivitet
$MinSegment = 10      # kortere enn 10 s sendes ikke
$Browsers = @('vivaldi', 'chrome', 'msedge', 'brave', 'firefox', 'opera', 'arc', 'iexplore', 'chromium', 'librewolf', 'waterfox', 'thorium')
$SkipProcs = @('LockApp', 'LogonUI', 'SearchHost', 'SearchApp', 'StartMenuExperienceHost', 'ShellExperienceHost', 'ScreenClippingHost', 'ShellHost')

# Rensemønstrene kommer fra Herah («rensing» i svaret), og huskes i config.json. Kan ett av dem ikke brukes (eller mangler de),
# sendes ingen titler eller tekst – bare programnavn – til mønstrene virker igjen. Strengere med vilje: hellere for lite enn noe urenset.
function Update-Redactions {
  $list = New-Object System.Collections.ArrayList
  $want = 0
  foreach ($r in @($script:Config.rensing)) {
    if (-not $r) { continue }
    $want++
    try { [void]$list.Add(@([regex]::new([string]$r.monster), ([string]$r.erstatt).Replace('$', '$$'))) } catch { }
  }
  $script:Redactions = $list
  $wasOk = $script:RedactionsOk
  $script:RedactionsOk = ($want -gt 0 -and $list.Count -eq $want)
  if ($want -gt 0 -and -not $script:RedactionsOk -and $wasOk -ne $false) { Write-JonasLog "Rensing: $($want - $list.Count) av $want mønstre fra Herah kan ikke brukes – sender bare programnavn" }
}

# Renset tekst, eller $null når den ikke kan renses (da sendes den ikke)
function Remove-Sensitive([string]$s) {
  if (-not $script:RedactionsOk) { return $null }
  try { foreach ($r in $script:Redactions) { $s = $r[0].Replace($s, $r[1]) } } catch { Write-JonasLog 'Rensing feilet – teksten sendes ikke'; return $null }
  return $s
}

function Protect-Text([string]$t) { ConvertTo-SecureString $t -AsPlainText -Force | ConvertFrom-SecureString }
function Unprotect-Text([string]$t) {
  if (-not $t) { return $null }
  try { return [System.Net.NetworkCredential]::new('', (ConvertTo-SecureString $t)).Password } catch { return $null }
}

function Read-Config {
  $c = @{ server = 'https://herah.frodewerner.no'; token = ''; rules = $null; rensing = $null }
  if (Test-Path $ConfigFile) {
    try {
      $j = Get-Content -Path $ConfigFile -Raw -Encoding UTF8 | ConvertFrom-Json
      foreach ($k in 'server', 'token', 'rules', 'rensing') { if ($null -ne $j.$k) { $c[$k] = $j.$k } }
    } catch { }
  }
  return $c
}
function Save-Config {
  New-Item -ItemType Directory -Force -Path $Dir | Out-Null
  ConvertTo-Json -InputObject $script:Config -Depth 5 | Set-Content -Path $ConfigFile -Encoding UTF8
}
function Save-Queue {
  New-Item -ItemType Directory -Force -Path $Dir | Out-Null
  ConvertTo-Json -InputObject @($script:Queue.ToArray()) -Depth 5 | Set-Content -Path $QueueFile -Encoding UTF8
}

$script:Config = Read-Config
$script:Token = Unprotect-Text $script:Config.token
$script:Redactions = @()
$script:RedactionsOk = $null
Update-Redactions
$script:Queue = New-Object System.Collections.ArrayList
$script:Sent = New-Object System.Collections.ArrayList
$script:Skipped = @{}
$script:Current = $null
$script:PausedUntil = $null
$script:Active = $true
$script:ServerPause = $null       # pause satt i Herah (svaret har pause_til)
$script:Problem = $null
$script:LastSent = $null
$script:LastCheck = [datetime]::MinValue
if (Test-Path $QueueFile) {
  try { foreach ($e in @(Get-Content -Path $QueueFile -Raw -Encoding UTF8 | ConvertFrom-Json)) { if ($e) { [void]$script:Queue.Add($e) } } } catch { }
}

# ---------------------------------------------------------------------------
# Regler (fra Herah) – samme logikk som ruleHits/decide i api/skjerm.ts
# ---------------------------------------------------------------------------
function Test-Rule($r, [string]$app) {
  $m = ([string]$r.match).ToLower(); $a = $app.ToLower()
  if ($m.Contains('.')) { return $a -eq $m }   # nettsteder: Windows-appen ser ingen adresser
  return $a.Contains($m)
}
function Get-Mode([string]$app) {
  $out = $null
  foreach ($r in @($script:Config.rules)) {
    if ($r -and (Test-Rule $r $app)) {
      if ($r.mode -eq 'skjul') { return 'skjul' }
      $out = 'bare_program'
    }
  }
  return $out
}

# ---------------------------------------------------------------------------
# Det som er foran
# ---------------------------------------------------------------------------
function Get-AppName([uint32]$procId, $p, [string]$title) {
  $app = $null
  $path = [JonasWin]::ImagePath($procId)
  if ($path) { try { $app = [System.Diagnostics.FileVersionInfo]::GetVersionInfo($path).FileDescription } catch { } }
  if (-not $app) { try { $app = $p.MainModule.FileVersionInfo.FileDescription } catch { } }
  if (-not $app) { $app = $p.ProcessName }
  if ($p.ProcessName -eq 'ApplicationFrameHost' -and $title) { $app = ($title -split ' [-–—] ')[-1] }  # apper fra Microsoft Store
  $app = $app.Trim(); if ($app.Length -gt 100) { $app = $app.Substring(0, 100) }
  return $app
}

function Get-Snapshot {
  $procId = [JonasWin]::ForegroundPid()
  if ($procId -eq 0 -or $procId -eq $PID) { return $null }
  $p = Get-Process -Id $procId -ErrorAction SilentlyContinue
  if (-not $p) { return $null }
  $name = $p.ProcessName
  if ($SkipProcs -contains $name) { return $null }
  if ($Browsers -contains $name.ToLower()) { return $null }   # adressene kommer fra nettleserutvidelsen
  $title = ([JonasWin]::ForegroundTitle()).Trim()
  if ($name -eq 'explorer' -and -not $title) { return $null }  # skrivebordet
  $app = Get-AppName $procId $p $title
  # Programmer som aldri skal lagres: ikke ta vare på tittelen en gang
  if ((Get-Mode $app) -eq 'skjul') { $title = '' }
  if ($title.Length -gt 300) { $title = $title.Substring(0, 300) }
  return [pscustomobject]@{ app = $app; title = $title }
}

function Get-Iso([datetime]$d) { $d.ToUniversalTime().ToString('yyyy-MM-ddTHH:mm:ss.fffZ') }

function Add-Skipped([string]$what) {
  if ($script:Skipped.ContainsKey($what)) { $script:Skipped[$what]++ } else { $script:Skipped[$what] = 1 }
}

function Close-Segment([datetime]$end) {
  $c = $script:Current
  if (-not $c) { return }
  $script:Current = $null
  $now = Get-Date
  if ($end -gt $now) { $end = $now }
  if ($end -lt $c.start) { $end = $c.start }
  if (($end - $c.start).TotalSeconds -lt $MinSegment) { return }
  $mode = Get-Mode $c.app
  if ($mode -eq 'skjul') { Add-Skipped $c.app; return }
  $title = $null
  if ($mode -ne 'bare_program' -and $c.title) { $title = Remove-Sensitive $c.title }
  [void]$script:Queue.Add([ordered]@{ at = (Get-Iso $c.start); until = (Get-Iso $end); app = $c.app; title = $title })
  while ($script:Queue.Count -gt 2000) { $script:Queue.RemoveAt(0) }
}

function Invoke-Tick {
  $now = Get-Date
  if ($script:PausedUntil -and $now -ge $script:PausedUntil) { $script:PausedUntil = $null }
  Update-Icon
  if (-not $script:Token -or $null -eq $script:Config.rules -or -not $script:Active -or $script:PausedUntil) { Close-Segment $now; return }
  $idle = [JonasWin]::IdleSeconds()
  if ($idle -gt $IdleLimit) { Close-Segment $now.AddSeconds(-$idle); return }
  $snap = Get-Snapshot
  if (-not $snap) { Close-Segment $now; return }
  if ($script:Current -and $script:Current.app -eq $snap.app -and $script:Current.title -eq $snap.title) { return }
  Close-Segment $now
  $script:Current = [pscustomobject]@{ app = $snap.app; title = $snap.title; start = $now }
}

# ---------------------------------------------------------------------------
# Sending
# ---------------------------------------------------------------------------
function Invoke-Herah([string]$path, $body) {
  $json = ConvertTo-Json -InputObject $body -Depth 6 -Compress
  $resp = Invoke-WebRequest -Uri ($script:Config.server.TrimEnd('/') + '/' + $path) -Method Post -UseBasicParsing -TimeoutSec 15 `
    -Headers @{ Authorization = "Bearer $($script:Token)" } -ContentType 'application/json; charset=utf-8' `
    -Body ([System.Text.Encoding]::UTF8.GetBytes($json))
  return ($resp.Content | ConvertFrom-Json)
}

function Invoke-Flush([bool]$force) {
  if (-not $script:Token -or -not $script:Config.server) { return }
  if ($script:Queue.Count -eq 0 -and -not $force -and ((Get-Date) - $script:LastCheck).TotalSeconds -lt 300) { return }
  $n = [Math]::Min(500, $script:Queue.Count)
  $batch = @()
  if ($n -gt 0) { $batch = $script:Queue.GetRange(0, $n).ToArray() }
  $script:LastCheck = Get-Date
  try {
    $data = Invoke-Herah 'api/skjerm/logg' @{ entries = @($batch) }
    if ($n -gt 0) {
      $script:Queue.RemoveRange(0, [Math]::Min($n, $script:Queue.Count))
      foreach ($e in $batch) { [void]$script:Sent.Add($e) }
      while ($script:Sent.Count -gt 200) { $script:Sent.RemoveAt(0) }
      $script:LastSent = Get-Date
    }
    $script:Active = [bool]$data.aktiv
    # Pause satt i Herah (Jonas-panelet): gjelder alle enhetene, ingenting lagres til den er over
    $script:ServerPause = $null
    if ($data.pause_til) {
      try {
        if ($data.pause_til -is [datetime]) { $script:ServerPause = $data.pause_til.ToLocalTime() }
        else { $script:ServerPause = [datetime]::Parse([string]$data.pause_til, [Globalization.CultureInfo]::InvariantCulture, [Globalization.DateTimeStyles]::AdjustToUniversal).ToLocalTime() }
      } catch { }
    }
    if ($null -ne $data.regler) { $script:Config.rules = @($data.regler) }
    if ($null -ne $data.rensing) { $script:Config.rensing = @($data.rensing); Update-Redactions }
    if ($null -ne $data.regler -or $null -ne $data.rensing) { Save-Config }
    $script:Problem = $null
  } catch {
    $code = 0
    try { $code = [int]$_.Exception.Response.StatusCode } catch { }
    if ($code -eq 401) { $script:Problem = 'Nøkkelen virker ikke – koble til på nytt' }
    elseif ($code -gt 0) { $script:Problem = "Feil fra Herah ($code)" }
    else { $script:Problem = 'Får ikke kontakt med Herah – prøver igjen' }
  }
  Update-Icon
}

# ---------------------------------------------------------------------------
# Ikonet (hunden med halsbånd) og menyen
# ---------------------------------------------------------------------------
# Logoen (32 × 32 PNG) ligger i skriptet, så installeringen fortsatt er én fil. Statusen vises som en prikk nede til høyre
# (grønn = følger med, gul = pause, rød = feil); av og pause er gråtonet. Går noe galt, brukes det gamle øyet.
$JonasPng = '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'
function New-EyeIcon([System.Drawing.Color]$color) {
  $bmp = New-Object System.Drawing.Bitmap 32, 32
  $g = [System.Drawing.Graphics]::FromImage($bmp)
  $g.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::AntiAlias
  $pen = New-Object System.Drawing.Pen($color, 3)
  $g.DrawEllipse($pen, 2, 8, 27, 16)
  $brush = New-Object System.Drawing.SolidBrush($color)
  $g.FillEllipse($brush, 11, 11, 10, 10)
  $g.Dispose()
  return [System.Drawing.Icon]::FromHandle($bmp.GetHicon())
}
function New-JonasIcon([string]$state) {
  try {
    $bytes = [Convert]::FromBase64String($JonasPng)
    $ms = New-Object System.IO.MemoryStream(,$bytes)
    $src = [System.Drawing.Image]::FromStream($ms)
    $bmp = New-Object System.Drawing.Bitmap 32, 32
    $g = [System.Drawing.Graphics]::FromImage($bmp)
    $g.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::AntiAlias
    $g.InterpolationMode = [System.Drawing.Drawing2D.InterpolationMode]::HighQualityBicubic
    $rect = New-Object System.Drawing.Rectangle 0, 0, 32, 32
    if ($state -eq 'on' -or $state -eq 'feil') {
      $g.DrawImage($src, $rect)
    } else {
      $gray = [float[][]]@([float[]]@(0.3, 0.3, 0.3, 0, 0), [float[]]@(0.59, 0.59, 0.59, 0, 0), [float[]]@(0.11, 0.11, 0.11, 0, 0), [float[]]@(0, 0, 0, 0.85, 0), [float[]]@(0, 0, 0, 0, 1))
      $attr = New-Object System.Drawing.Imaging.ImageAttributes
      $attr.SetColorMatrix((New-Object System.Drawing.Imaging.ColorMatrix(,$gray)))
      $g.DrawImage($src, $rect, 0, 0, $src.Width, $src.Height, [System.Drawing.GraphicsUnit]::Pixel, $attr)
    }
    $dot = switch ($state) { 'on' { [System.Drawing.Color]::FromArgb(47, 107, 80) } 'pause' { [System.Drawing.Color]::FromArgb(214, 150, 20) } 'feil' { [System.Drawing.Color]::FromArgb(192, 57, 43) } default { $null } }
    if ($dot) {
      $g.FillEllipse([System.Drawing.Brushes]::White, 19, 19, 13, 13)
      $g.FillEllipse((New-Object System.Drawing.SolidBrush($dot)), 21, 21, 9, 9)
    }
    $g.Dispose(); $src.Dispose(); $ms.Dispose()
    return [System.Drawing.Icon]::FromHandle($bmp.GetHicon())
  } catch {
    Write-JonasLog "Ikonet: $($_.Exception.Message)"
    if ($state -eq 'on') { return New-EyeIcon ([System.Drawing.Color]::FromArgb(240, 138, 75)) }
    return New-EyeIcon ([System.Drawing.Color]::FromArgb(150, 145, 165))
  }
}
$Icons = @{ on = (New-JonasIcon 'on'); off = (New-JonasIcon 'off'); pause = (New-JonasIcon 'pause'); feil = (New-JonasIcon 'feil') }

$Tray = New-Object System.Windows.Forms.NotifyIcon
$Tray.Icon = $Icons.off
$Tray.Text = 'Jonas'
$Tray.Visible = $true
$Menu = New-Object System.Windows.Forms.ContextMenuStrip
$Tray.ContextMenuStrip = $Menu

function Get-StatusText {
  if (-not $script:Token) { return 'Ikke koblet til Herah' }
  if ($script:Problem) { return $script:Problem }
  if ($script:PausedUntil) {
    if ($script:PausedUntil.Date -eq (Get-Date).Date) { return 'Pause til kl. ' + $script:PausedUntil.ToString('HH:mm') }
    return 'Pause til i morgen kl. ' + $script:PausedUntil.ToString('HH:mm')
  }
  if ($script:ServerPause -and -not $script:Active) { return 'Pause fra Herah til kl. ' + $script:ServerPause.ToString('HH:mm') }
  if (-not $script:Active) { return 'Skjermloggen er av i Herah' }
  if ($null -eq $script:Config.rules) { return 'Venter på svar fra Herah …' }
  $only = ''
  if (-not $script:RedactionsOk) { $only = ' (bare programnavn – rensingen virker ikke)' }
  if ($script:Current) { return 'Logger: ' + $script:Current.app + $only }
  return 'Logger (venter på aktivitet)' + $only
}

function Update-Icon {
  $on = $script:Token -and $script:Active -and -not $script:PausedUntil -and -not $script:Problem -and $null -ne $script:Config.rules
  if ($script:Problem) { $Tray.Icon = $Icons.feil }
  elseif ($on) { $Tray.Icon = $Icons.on }
  elseif ($script:PausedUntil -or ($script:ServerPause -and -not $script:Active)) { $Tray.Icon = $Icons.pause }
  else { $Tray.Icon = $Icons.off }
  $t = 'Jonas – ' + (Get-StatusText)
  if ($t.Length -gt 63) { $t = $t.Substring(0, 62) + '…' }
  $Tray.Text = $t
}

function Add-Item([string]$text, [scriptblock]$action) {
  $i = New-Object System.Windows.Forms.ToolStripMenuItem($text)
  if ($action) { $i.add_Click($action) } else { $i.Enabled = $false }
  [void]$Menu.Items.Add($i)
  return $i
}
function Add-Separator { [void]$Menu.Items.Add((New-Object System.Windows.Forms.ToolStripSeparator)) }

function Set-Pause($until) { $script:PausedUntil = $until; Close-Segment (Get-Date); Update-Icon }

function Show-Info([string]$text) { [System.Windows.Forms.MessageBox]::Show($text, 'Jonas') | Out-Null }

function Build-Menu {
  $Menu.Items.Clear()
  Add-Item (Get-StatusText) $null | Out-Null
  if ($script:LastSent) { Add-Item ('Sist sendt kl. ' + $script:LastSent.ToString('HH:mm')) $null | Out-Null }
  if ($script:Queue.Count -gt 0) { Add-Item ("$($script:Queue.Count) venter på å bli sendt") $null | Out-Null }
  Add-Separator
  if ($script:PausedUntil) {
    Add-Item 'Fortsett nå' { Set-Pause $null } | Out-Null
  } else {
    Add-Item 'Pause 15 min' { Set-Pause ((Get-Date).AddMinutes(15)) } | Out-Null
    Add-Item 'Pause 1 time' { Set-Pause ((Get-Date).AddHours(1)) } | Out-Null
    Add-Item 'Pause til i morgen' { Set-Pause ((Get-Date).Date.AddDays(1).AddHours(6)) } | Out-Null
  }
  Add-Item 'Glem siste 15 min' { Invoke-Forget } | Out-Null
  Add-Separator
  if ($script:Hotkey -and $script:Hotkey.Registered) {
    Add-Item "Husk dette vinduet: trykk $($script:HotkeyName) mens vinduet er foran" { Show-Info "Trykk $($script:HotkeyName) mens vinduet du vil huske, er foran. Jonas leser teksten i vinduet med Windows' egen tekstgjenkjenning, renser den og sender den til Herah. Bildet lagres ikke. Nettlesere, meldinger og e-post leses aldri.`n`nKlikk på meldingen etterpå (eller velg «Følg» her) for å følge vinduet: da leses det på nytt hvert 10. minutt mens du jobber i det." } | Out-Null
  } else {
    Add-Item 'Husk dette vinduet: hurtigtasten er opptatt av et annet program' $null | Out-Null
  }
  if ($script:Follow) {
    $t = $script:Follow.title; if ($t.Length -gt 40) { $t = $t.Substring(0, 40) + '…' }
    Add-Item ("Følger: $($script:Follow.app) – $t (sist lest kl. " + $script:Follow.last.ToString('HH:mm') + ')') $null | Out-Null
    Add-Item 'Slutt å følge' { Stop-Follow 'Sluttet å følge vinduet.' } | Out-Null
  } elseif ($script:LastRemembered -and [JonasCapture]::IsWindow($script:LastRemembered.hwnd)) {
    Add-Item "Følg vinduet du husket sist ($($script:LastRemembered.app))" { Start-Follow } | Out-Null
  }
  Add-Item 'Finn i alt Jonas har logget … (venstreklikk på ikonet)' { Open-Finn } | Out-Null
  Add-Item 'Vis det Jonas har sendt …' { Show-Sent } | Out-Null
  Add-Item 'Åpne Jonas i Herah' { Start-Process ($script:Config.server.TrimEnd('/') + '/#/jonas') } | Out-Null
  Add-Item 'Koble til Herah …' { Show-Connect } | Out-Null
  $s = Add-Item 'Start ved innlogging' { if (Test-Path $StartupLnk) { Remove-Item $StartupLnk -ErrorAction SilentlyContinue } else { New-JonasShortcut $StartupLnk } }
  $s.Checked = (Test-Path $StartupLnk)
  Add-Separator
  Add-Item 'Avslutt Jonas' { Stop-Jonas } | Out-Null
}
$Menu.add_Opening({ param($sender, $e) Build-Menu; $e.Cancel = $false })
$Tray.add_BalloonTipClicked({ if ($script:NoteAction -eq 'follow') { $script:NoteAction = $null; Start-Follow } })
# Venstreklikk åpner «Finn» (søk i alt Jonas har logget), høyreklikk menyen
$Tray.add_MouseClick({
  param($sender, $e)
  if ($e.Button -eq [System.Windows.Forms.MouseButtons]::Left) { Open-Finn }
})

# «Finn» er en side i Herah (#/jonas/finn), åpnet som et lite app-vindu nede ved ikonet – i Vivaldi hvis den finnes (der er du
# logget inn i Herah), ellers i Edge, som alltid finnes i Windows. Søket bruker vanlig innlogging; Jonas-nøkkelen kan ikke lese noe.
# Panelvinduet legges nede til høyre ved ikonet, 460 × 720 (skalert etter skjermens DPI når Jonas er DPI-bevisst)
function Get-PanelBounds {
  $wa = [System.Windows.Forms.Screen]::PrimaryScreen.WorkingArea
  $scale = 1.0
  try { $g = [System.Drawing.Graphics]::FromHwnd([IntPtr]::Zero); $scale = $g.DpiX / 96.0; $g.Dispose() } catch { }
  $w = [int][Math]::Min(460 * $scale, $wa.Width - 24); $h = [int][Math]::Min(720 * $scale, $wa.Height - 24)
  return @{ x = [int]($wa.Right - $w - 12); y = [int]($wa.Bottom - $h - 12); w = $w; h = $h }
}
function Move-Panel([IntPtr]$hwnd) {
  $b = Get-PanelBounds
  [JonasWindow]::Place($hwnd, $b.x, $b.y, $b.w, $b.h)
}
$script:PanelTimer = $null
function Open-Finn {
  try {
    # Er panelet åpent fra før, hentes det fram i stedet for å åpne et nytt
    $open = [JonasWindow]::Find('Jonas')
    if ($open -ne [IntPtr]::Zero) { Move-Panel $open; return }
    $url = $script:Config.server.TrimEnd('/') + '/#/jonas/finn?vindu=1'
    $b = Get-PanelBounds
    $w = $b.w; $h = $b.h; $x = $b.x; $y = $b.y
    $exe = @(
      (Join-Path $env:LOCALAPPDATA 'Vivaldi\Application\vivaldi.exe'),
      (Join-Path $env:ProgramFiles 'Vivaldi\Application\vivaldi.exe'),
      (Join-Path ${env:ProgramFiles(x86)} 'Microsoft\Edge\Application\msedge.exe'),
      (Join-Path $env:ProgramFiles 'Microsoft\Edge\Application\msedge.exe')
    ) | Where-Object { Test-Path $_ } | Select-Object -First 1
    if ($exe) {
      Start-Process -FilePath $exe -ArgumentList "--app=$url", "--window-size=$w,$h", "--window-position=$x,$y"
      # Kjører nettleseren fra før, brukes størrelsen den husket sist (ofte hele skjermen): vent på vinduet (høyst 10 s) og legg det på plass
      if ($script:PanelTimer) { $script:PanelTimer.Stop(); $script:PanelTimer.Dispose() }
      $script:PanelTries = 0
      $script:PanelTimer = New-Object System.Windows.Forms.Timer
      $script:PanelTimer.Interval = 250
      $script:PanelTimer.add_Tick({
        $script:PanelTries++
        $hwnd = [JonasWindow]::Find('Jonas')
        if ($hwnd -ne [IntPtr]::Zero -or $script:PanelTries -ge 40) {
          $script:PanelTimer.Stop()
          if ($hwnd -ne [IntPtr]::Zero) { try { Move-Panel $hwnd } catch { Write-JonasLog "Panelvinduet: $($_.Exception.Message)" } }
        }
      })
      $script:PanelTimer.Start()
    }
    else { Start-Process $url }
  } catch {
    Write-JonasLog "Finn: $($_.Exception.Message)"
    Show-Info 'Fikk ikke åpnet Finn. Prøv «Åpne Jonas i Herah» i menyen.'
  }
}

function New-JonasShortcut([string]$path) {
  $sh = New-Object -ComObject WScript.Shell
  $l = $sh.CreateShortcut($path)
  $l.TargetPath = Join-Path $env:WINDIR 'System32\WindowsPowerShell\v1.0\powershell.exe'
  $l.Arguments = "-NoProfile -WindowStyle Hidden -ExecutionPolicy Bypass -File `"$PSCommandPath`""
  $l.WorkingDirectory = Split-Path $PSCommandPath
  $l.Description = 'Jonas – skjermloggen til Herah'
  $l.Save()
}

function Invoke-Forget {
  Stop-Follow $null   # det du glemmer, skal ikke leses på nytt
  $cutoff = (Get-Date).AddMinutes(-15)
  $script:Current = $null
  foreach ($e in @($script:Queue.ToArray())) {
    if ([datetime]::Parse($e.until).ToLocalTime() -ge $cutoff) { $script:Queue.Remove($e) }
  }
  try { $null = Invoke-Herah 'api/skjerm/glem' @{ minutter = 15 }; Show-Info 'De siste 15 minuttene er glemt.' }
  catch { Show-Info 'Fikk ikke slettet i Herah. Bruk «Slett siste 15 min» på Jonas-siden i Herah.' }
}

# ---------------------------------------------------------------------------
# «Husk dette vinduet»: teksten i vinduet foran, lest med Windows' egen tekstgjenkjenning (OCR) – bare når du trykker hurtigtasten.
# Bildet forlater aldri PC-en og lagres ikke; bare den rensede teksten sendes. Nettlesere, meldinger/e-post og alt reglene skjuler, leses aldri.
# ---------------------------------------------------------------------------
$script:OcrError = $null
try {
  Add-Type -AssemblyName System.Runtime.WindowsRuntime
  $null = [Windows.Media.Ocr.OcrEngine, Windows.Foundation, ContentType = WindowsRuntime]
  $null = [Windows.Graphics.Imaging.BitmapDecoder, Windows.Graphics, ContentType = WindowsRuntime]
  $script:AsTask = ([System.WindowsRuntimeSystemExtensions].GetMethods() | Where-Object {
    $_.Name -eq 'AsTask' -and $_.GetParameters().Count -eq 1 -and $_.GetParameters()[0].ParameterType.Name -eq 'IAsyncOperation`1' })[0]
  $script:Ocr = [Windows.Media.Ocr.OcrEngine]::TryCreateFromUserProfileLanguages()
  if (-not $script:Ocr) { $script:OcrError = 'Windows har ikke tekstgjenkjenning for språkene dine (Innstillinger → Tid og språk → Språk).' }
} catch { $script:OcrError = 'Tekstgjenkjenning finnes ikke på denne PC-en.'; Write-JonasLog "Tekstgjenkjenning: $($_.Exception.Message)" }

function Wait-WinRt($op, [type]$type) {
  $task = $script:AsTask.MakeGenericMethod($type).Invoke($null, @($op))
  if (-not $task.Wait(15000)) { throw 'Tekstgjenkjenningen svarte ikke innen 15 sekunder' }
  return $task.Result
}

function Get-OcrText([System.Drawing.Bitmap]$bmp) {
  $max = [Windows.Media.Ocr.OcrEngine]::MaxImageDimension
  if ($bmp.Width -gt $max -or $bmp.Height -gt $max) {
    $f = [Math]::Min($max / $bmp.Width, $max / $bmp.Height)
    $small = New-Object System.Drawing.Bitmap $bmp, ([int]($bmp.Width * $f)), ([int]($bmp.Height * $f))
    $bmp.Dispose(); $bmp = $small
  }
  $ms = New-Object System.IO.MemoryStream
  try {
    $bmp.Save($ms, [System.Drawing.Imaging.ImageFormat]::Png)
    $ms.Position = 0
    $stream = [System.IO.WindowsRuntimeStreamExtensions]::AsRandomAccessStream($ms)
    $decoder = Wait-WinRt ([Windows.Graphics.Imaging.BitmapDecoder]::CreateAsync($stream)) ([Windows.Graphics.Imaging.BitmapDecoder])
    $soft = Wait-WinRt ($decoder.GetSoftwareBitmapAsync()) ([Windows.Graphics.Imaging.SoftwareBitmap])
    $result = Wait-WinRt ($script:Ocr.RecognizeAsync($soft)) ([Windows.Media.Ocr.OcrResult])
    return (($result.Lines | ForEach-Object { $_.Text }) -join "`n").Trim()
  } finally { $ms.Dispose(); $bmp.Dispose() }
}

$script:NoteAction = $null   # hva som skjer når meldingen klikkes ('follow' eller ingenting)
function Show-Note([string]$text, [bool]$warn = $false, [string]$action = $null) {
  $icon = [System.Windows.Forms.ToolTipIcon]::Info
  if ($warn) { $icon = [System.Windows.Forms.ToolTipIcon]::Warning }
  $script:NoteAction = $action
  $Tray.ShowBalloonTip(8000, 'Jonas', $text, $icon)
}

# Leser vinduet foran og sender den rensede teksten. $follow = $null: du trykket hurtigtasten (meldinger om alt);
# ellers: følgingen leser på nytt (stille – bare hvis det er samme vindu og tittel, og teksten er endret).
function Send-WindowText($follow) {
  $auto = $null -ne $follow
  $note = { param($t, $w) if (-not $auto) { Show-Note $t $w } }
  # Vinduet foran leses før noe annet skjer (ellers kunne det blitt et av Jonas' egne)
  $procId = [uint32]0; $hwnd = [IntPtr]::Zero
  $bmp = [JonasCapture]::Foreground([ref]$procId, [ref]$hwnd)
  try {
    if ($script:OcrError) { & $note $script:OcrError $true; return }
    if (-not $script:Token) { & $note 'Koble Jonas til Herah først (høyreklikk på ikonet).' $true; return }
    if ($null -eq $script:Config.rules -or -not $script:RedactionsOk) { & $note 'Jonas husker ikke tekst før reglene og rensemønstrene fra Herah er hentet og virker.' $true; return }
    if ($script:PausedUntil) { & $note 'Jonas har pause – ingenting huskes.' $true; return }
    if (-not $script:Active) { & $note 'Skjermloggen er av i Herah – slå på «Lagre det enhetene sender» på Jonas-siden.' $true; return }
    if (-not $bmp -or $procId -eq 0 -or $procId -eq $PID) { & $note 'Fant ikke noe vindu å lese.' $true; return }
    $p = Get-Process -Id $procId -ErrorAction SilentlyContinue
    if (-not $p -or $SkipProcs -contains $p.ProcessName) { & $note 'Fant ikke noe vindu å lese.' $true; return }
    $title = ([JonasWin]::ForegroundTitle()).Trim()
    if ($auto -and ($hwnd -ne $follow.hwnd -or $title -ne $follow.title)) { return }   # et annet vindu eller dokument er foran
    $app = Get-AppName $procId $p $title
    if ($Browsers -contains $p.ProcessName.ToLower()) { & $note "Jonas leser ikke nettlesere (det kan være et privat vindu). Claude kan lese åpne nettsider fra loggen med les_side." $true; return }
    $mode = Get-Mode $app
    if ($mode -eq 'skjul') { Add-Skipped $app; & $note "Jonas leser aldri $app." $true; if ($auto) { Stop-Follow "Sluttet å følge $app – reglene i Herah skjuler det." }; return }
    if ($mode -eq 'bare_program') { & $note "Jonas leser ikke tekst fra $app (meldinger og e-post kan ha navn og personopplysninger)." $true; if ($auto) { Stop-Follow "Sluttet å følge $app." }; return }
    if ($auto) { $follow.last = Get-Date }   # neste forsøk om 10 min, uansett hvordan dette går
    $raw = Get-OcrText $bmp; $bmp = $null
    if (-not $raw) { & $note "Fant ingen tekst i $app." $true; return }
    if ($raw.Length -gt 20000) { $raw = $raw.Substring(0, 20000) }
    $text = Remove-Sensitive $raw
    $cleanTitle = $null
    if ($title) { $t300 = $title; if ($t300.Length -gt 300) { $t300 = $t300.Substring(0, 300) }; $cleanTitle = Remove-Sensitive $t300 }
    if ($null -eq $text) { & $note 'Teksten kunne ikke renses, så den ble ikke sendt.' $true; return }
    if ($auto -and $text -eq $follow.lastText) { return }   # uendret siden sist: ingenting å sende
    $now = Get-Iso (Get-Date)
    $entry = [ordered]@{ at = $now; until = $now; app = $app; title = $cleanTitle; text = $text }
    try {
      $data = Invoke-Herah 'api/skjerm/logg' @{ entries = @($entry) }
      if ($null -ne $data.aktiv -and -not $data.aktiv) {
        $script:Active = $false
        if ($data.pause_til) { & $note 'Pause fra Herah – teksten ble ikke lagret.' $true } else { & $note 'Skjermloggen er av i Herah – teksten ble ikke lagret.' $true }
        return
      }
      [void]$script:Sent.Add($entry); while ($script:Sent.Count -gt 200) { $script:Sent.RemoveAt(0) }
      $script:LastSent = Get-Date
    } catch {
      [void]$script:Queue.Add($entry)
      & $note 'Fikk ikke kontakt med Herah – teksten sendes med neste sending.' $true
    }
    if ($auto) { $follow.lastText = $text; $follow.count++; return }
    $script:LastRemembered = [pscustomobject]@{ hwnd = $hwnd; title = $title; app = $app; text = $text }
    if ($script:Follow -and $script:Follow.hwnd -eq $hwnd -and $script:Follow.title -eq $title) {
      $script:Follow.last = Get-Date; $script:Follow.lastText = $text
      Show-Note "Husket teksten i $app ($($text.Length) tegn). Jonas følger vinduet allerede."
    } else {
      Show-Note "Husket teksten i $app ($($text.Length) tegn).`nKlikk her for å følge vinduet – da leses det på nytt hvert 10. minutt mens du jobber i det." $false 'follow'
    }
  } catch {
    Write-JonasLog "Husk dette vinduet: $($_.Exception.Message) (linje $($_.InvocationInfo.ScriptLineNumber))"
    & $note 'Noe gikk galt da vinduet skulle leses. Se %APPDATA%\Jonas\jonas.log.' $true
  } finally { if ($bmp) { $bmp.Dispose() } }
}

function Invoke-Remember { Send-WindowText $null }

# ---------------------------------------------------------------------------
# «Følg dette vinduet»: det vinduet du husket sist, leses på nytt hvert 10. minutt – bare mens akkurat det vinduet (med samme
# tittel, altså samme dokument) er foran og du er aktiv, og bare når teksten er endret. Slutter når vinduet lukkes eller du sier stopp.
# Én om gangen, og bare så lenge Jonas kjører (huskes ikke etter omstart).
# ---------------------------------------------------------------------------
$FollowEvery = 600   # sekunder
$script:Follow = $null
$script:LastRemembered = $null

function Start-Follow {
  $r = $script:LastRemembered
  if (-not $r -or -not [JonasCapture]::IsWindow($r.hwnd)) { Show-Note 'Vinduet er lukket – trykk hurtigtasten i vinduet du vil følge.' $true; return }
  $script:Follow = [pscustomobject]@{ hwnd = $r.hwnd; title = $r.title; app = $r.app; started = Get-Date; last = Get-Date; lastText = $r.text; count = 0 }
  Write-JonasLog 'Følger et vindu'
  Show-Note "Følger vinduet i $($r.app): det leses på nytt hvert 10. minutt mens du jobber i det. Slå av i menyen («Slutt å følge»)."
}

function Stop-Follow([string]$why) {
  if (-not $script:Follow) { return }
  $script:Follow = $null
  Write-JonasLog 'Sluttet å følge et vindu'
  if ($why) { Show-Note $why }
}

function Invoke-FollowTick {
  $f = $script:Follow
  if (-not $f) { return }
  if (-not [JonasCapture]::IsWindow($f.hwnd)) { Stop-Follow "Sluttet å følge $($f.app) – vinduet er lukket."; return }
  if (((Get-Date) - $f.last).TotalSeconds -lt $FollowEvery) { return }
  if (-not $script:Token -or -not $script:Active -or $script:PausedUntil -or -not $script:RedactionsOk -or $script:OcrError) { return }
  if ([JonasWin]::IdleSeconds() -gt 60) { return }                                    # bare mens du jobber
  if ([JonasCapture]::ForegroundHandle() -ne $f.hwnd) { return }                     # bare når det er foran
  if (([JonasWin]::ForegroundTitle()).Trim() -ne $f.title) { return }               # og samme dokument
  Send-WindowText $f
}

function Show-Sent {
  $lines = New-Object System.Collections.Generic.List[string]
  $lines.Add("Det Jonas har sendt til Herah – de siste $($script:Sent.Count), nyeste først")
  $lines.Add('Lista finnes bare på denne PC-en og forsvinner når Jonas avsluttes.')
  $lines.Add('Herah renser og sjekker reglene én gang til før noe lagres. Det som faktisk er lagret, ser du på Jonas-siden i Herah.')
  $lines.Add('Nettleservinduer sendes ikke herfra – de kommer fra nettleserutvidelsen.')
  $lines.Add('')
  if ($script:Sent.Count -eq 0) { $lines.Add('(Ingenting er sendt siden Jonas startet.)') }
  for ($i = $script:Sent.Count - 1; $i -ge 0; $i--) {
    $e = $script:Sent[$i]
    $a = ([datetime]::Parse($e.at)).ToLocalTime(); $b = ([datetime]::Parse($e.until)).ToLocalTime()
    $lines.Add(('{0:d.M. HH:mm:ss}–{1:HH:mm:ss}   {2}' -f $a, $b, $e.app))
    if ($e.title) { $lines.Add("    Tittel:  $($e.title)") } elseif (-not $e.text) { $lines.Add('    (bare programnavnet)') }
    if ($e.text) {
      $preview = ($e.text -replace '\s+', ' ')
      if ($preview.Length -gt 300) { $preview = $preview.Substring(0, 300) + ' …' }
      $lines.Add("    Tekst ($($e.text.Length) tegn):  $preview")
    }
  }
  if ($script:Queue.Count -gt 0) { $lines.Add(''); $lines.Add("Venter på å bli sendt: $($script:Queue.Count)") }
  $lines.Add(''); $lines.Add('Hoppet over på PC-en siden oppstart (sendes aldri):')
  if ($script:Skipped.Count -eq 0) { $lines.Add('    (ingenting)') }
  foreach ($k in ($script:Skipped.Keys | Sort-Object { -$script:Skipped[$_] })) { $lines.Add("    ${k}: $($script:Skipped[$k])") }
  $file = Join-Path $env:TEMP 'Jonas – sendt til Herah.txt'
  $lines | Set-Content -Path $file -Encoding UTF8
  Start-Process notepad.exe -ArgumentList "`"$file`""
}

function Show-Connect {
  $f = New-Object System.Windows.Forms.Form
  $f.Text = 'Koble Jonas til Herah'
  $f.ClientSize = New-Object System.Drawing.Size(440, 220)
  $f.StartPosition = 'CenterScreen'; $f.FormBorderStyle = 'FixedDialog'; $f.MaximizeBox = $false; $f.MinimizeBox = $false; $f.TopMost = $true
  $f.Font = New-Object System.Drawing.Font('Segoe UI', 9)
  $info = New-Object System.Windows.Forms.Label
  $info.Text = "Lag en enhet av typen «Windows» under Apper → Jonas i Herah, og lim inn nøkkelen her. Den kan bare sende til skjermloggen."
  $info.SetBounds(16, 12, 408, 40)
  $l1 = New-Object System.Windows.Forms.Label; $l1.Text = 'Adresse'; $l1.SetBounds(16, 60, 408, 18)
  $srv = New-Object System.Windows.Forms.TextBox; $srv.Text = $script:Config.server; $srv.SetBounds(16, 80, 408, 24)
  $l2 = New-Object System.Windows.Forms.Label; $l2.Text = 'Nøkkel'; $l2.SetBounds(16, 112, 408, 18)
  $tok = New-Object System.Windows.Forms.TextBox; $tok.UseSystemPasswordChar = $true; $tok.SetBounds(16, 132, 408, 24)
  $ok = New-Object System.Windows.Forms.Button; $ok.Text = 'Koble til'; $ok.SetBounds(244, 176, 88, 30); $ok.DialogResult = 'OK'
  $cancel = New-Object System.Windows.Forms.Button; $cancel.Text = 'Avbryt'; $cancel.SetBounds(336, 176, 88, 30); $cancel.DialogResult = 'Cancel'
  $f.Controls.AddRange(@($info, $l1, $srv, $l2, $tok, $ok, $cancel))
  $f.AcceptButton = $ok; $f.CancelButton = $cancel
  $f.add_Shown({ $tok.Focus() })
  if ($f.ShowDialog() -ne [System.Windows.Forms.DialogResult]::OK) { return }
  $s = $srv.Text.Trim().TrimEnd('/')
  $t = $tok.Text.Trim()
  $u = $null
  if (-not [Uri]::TryCreate($s, [UriKind]::Absolute, [ref]$u) -or ($u.Scheme -ne 'https' -and $u.Host -ne 'localhost')) { Show-Info 'Adressen må begynne med https://'; return }
  if (-not $t.StartsWith('fws_')) { Show-Info 'Nøkkelen skal begynne med fws_ – lag den under Apper → Jonas i Herah.'; return }
  $script:Config.server = $s
  $script:Config.token = Protect-Text $t
  Save-Config
  $script:Token = $t
  $script:Problem = $null
  $script:Active = $true
  Invoke-Flush $true
  if ($script:Problem) { Show-Info $script:Problem }
  elseif (-not $script:Active) { Show-Info 'Koblet til! Skjermloggen er av i Herah – slå på «Lagre det enhetene sender» på Jonas-siden.' }
  else { Show-Info 'Koblet til! Jonas logger nå programmer og vindustitler. Nettleseren logges av nettleserutvidelsen.' }
}

function Stop-Jonas {
  Close-Segment (Get-Date)
  Save-Queue
  $Tray.Visible = $false
  [System.Windows.Forms.Application]::Exit()
}

# ---------------------------------------------------------------------------
# Start
# ---------------------------------------------------------------------------
[Microsoft.Win32.SystemEvents]::add_SessionEnding({ Close-Segment (Get-Date); Save-Queue })

# Hurtigtasten: Win+Shift+J, eller Ctrl+Alt+Shift+J hvis den er opptatt (ikke Ctrl+Alt+J – det er AltGr+J på norsk tastatur)
$script:Hotkey = $null; $script:HotkeyName = $null
foreach ($k in @(@{ mods = 0x8 -bor 0x4; name = 'Win+Shift+J' }, @{ mods = 0x2 -bor 0x1 -bor 0x4; name = 'Ctrl+Alt+Shift+J' })) {
  $h = New-Object JonasHotkey ([uint32]$k.mods), ([uint32]0x4A)
  if ($h.Registered) { $script:Hotkey = $h; $script:HotkeyName = $k.name; break }
  $h.Dispose()
}
if ($script:Hotkey) { $script:Hotkey.add_Pressed({ Invoke-Remember }); Write-JonasLog "Hurtigtast: $($script:HotkeyName)" }
else { Write-JonasLog 'Hurtigtast: verken Win+Shift+J eller Ctrl+Alt+Shift+J kunne registreres' }

$T5 = New-Object System.Windows.Forms.Timer
$T5.Interval = 5000
$T5.add_Tick({
  try { Invoke-Tick; Invoke-FollowTick } catch {
    $msg = "Feil: $($_.Exception.Message)"
    if ($msg -ne $script:Problem) { Write-JonasLog "$msg (linje $($_.InvocationInfo.ScriptLineNumber))" }
    $script:Problem = $msg
  }
})
$T5.Start()

$T60 = New-Object System.Windows.Forms.Timer
$T60.Interval = 60000
$T60.add_Tick({
  try {
    # Et vindu som står lenge, sendes i biter (Herah slår dem sammen igjen)
    $c = $script:Current
    if ($c -and ((Get-Date) - $c.start).TotalSeconds -gt 120) {
      $now = Get-Date
      Close-Segment $now
      $script:Current = [pscustomobject]@{ app = $c.app; title = $c.title; start = $now }
    }
    Invoke-Flush $false
  } catch { }
})
$T60.Start()

$Start = New-Object System.Windows.Forms.Timer
$Start.Interval = 1500
$Start.add_Tick({
  $Start.Stop()
  if (-not $script:Token) { Show-Connect } else { Invoke-Flush $true }
})
$Start.Start()

Update-Icon
Write-JonasLog 'Kjører – ikonet er i systemstatusfeltet'
try {
  [System.Windows.Forms.Application]::Run()
} finally {
  Write-JonasLog 'Avsluttet'
  if ($script:Hotkey) { $script:Hotkey.Dispose() }
  $Tray.Visible = $false
  $Tray.Dispose()
  $script:Mutex.ReleaseMutex()
}
