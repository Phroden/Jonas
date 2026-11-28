#Requires -Version 5.1
# Jonas for Windows – et øye i systemstatusfeltet (nede til høyre) som sender skjermloggen til Herah (api/skjerm.ts).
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
    [System.Windows.Forms.MessageBox]::Show("Jonas kjører allerede. Se etter øyet nede til høyre – det kan ligge under ˄.", 'Jonas') | Out-Null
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

# Rensemønstrene kommer fra Herah («rensing» i svaret), og huskes i config.json. Et mønster som ikke kan leses, hoppes over.
function Update-Redactions {
  $list = New-Object System.Collections.ArrayList
  foreach ($r in @($script:Config.rensing)) {
    if (-not $r) { continue }
    try { [void]$list.Add(@([regex]::new([string]$r.monster), ([string]$r.erstatt).Replace('$', '$$'))) } catch { }
  }
  $script:Redactions = $list
}

function Remove-Sensitive([string]$s) {
  foreach ($r in $script:Redactions) { $s = $r[0].Replace($s, $r[1]) }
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
Update-Redactions
$script:Queue = New-Object System.Collections.ArrayList
$script:Sent = New-Object System.Collections.ArrayList
$script:Skipped = @{}
$script:Current = $null
$script:PausedUntil = $null
$script:Active = $true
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
  $app = $null
  $path = [JonasWin]::ImagePath([uint32]$procId)
  if ($path) { try { $app = [System.Diagnostics.FileVersionInfo]::GetVersionInfo($path).FileDescription } catch { } }
  if (-not $app) { try { $app = $p.MainModule.FileVersionInfo.FileDescription } catch { } }
  if (-not $app) { $app = $name }
  if ($name -eq 'ApplicationFrameHost' -and $title) { $app = ($title -split ' [-–—] ')[-1] }  # apper fra Microsoft Store
  $app = $app.Trim(); if ($app.Length -gt 100) { $app = $app.Substring(0, 100) }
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
# Øyet og menyen
# ---------------------------------------------------------------------------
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
$IconOn = New-EyeIcon ([System.Drawing.Color]::FromArgb(240, 138, 75))
$IconOff = New-EyeIcon ([System.Drawing.Color]::FromArgb(150, 145, 165))

$Tray = New-Object System.Windows.Forms.NotifyIcon
$Tray.Icon = $IconOff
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
  if (-not $script:Active) { return 'Skjermloggen er av i Herah' }
  if ($null -eq $script:Config.rules) { return 'Venter på svar fra Herah …' }
  if ($script:Current) { return 'Logger: ' + $script:Current.app }
  return 'Logger (venter på aktivitet)'
}

function Update-Icon {
  $on = $script:Token -and $script:Active -and -not $script:PausedUntil -and -not $script:Problem -and $null -ne $script:Config.rules
  if ($on) { $Tray.Icon = $IconOn } else { $Tray.Icon = $IconOff }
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
  Add-Item 'Vis det Jonas har sendt …' { Show-Sent } | Out-Null
  Add-Item 'Åpne Jonas i Herah' { Start-Process ($script:Config.server.TrimEnd('/') + '/#/jonas') } | Out-Null
  Add-Item 'Koble til Herah …' { Show-Connect } | Out-Null
  $s = Add-Item 'Start ved innlogging' { if (Test-Path $StartupLnk) { Remove-Item $StartupLnk -ErrorAction SilentlyContinue } else { New-JonasShortcut $StartupLnk } }
  $s.Checked = (Test-Path $StartupLnk)
  Add-Separator
  Add-Item 'Avslutt Jonas' { Stop-Jonas } | Out-Null
}
$Menu.add_Opening({ param($sender, $e) Build-Menu; $e.Cancel = $false })
# Venstreklikk åpner også menyen
$Tray.add_MouseClick({
  param($sender, $e)
  if ($e.Button -eq [System.Windows.Forms.MouseButtons]::Left) {
    $m = $Tray.GetType().GetMethod('ShowContextMenu', [System.Reflection.BindingFlags]'Instance,NonPublic')
    if ($m) { $m.Invoke($Tray, $null) }
  }
})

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
  $cutoff = (Get-Date).AddMinutes(-15)
  $script:Current = $null
  foreach ($e in @($script:Queue.ToArray())) {
    if ([datetime]::Parse($e.until).ToLocalTime() -ge $cutoff) { $script:Queue.Remove($e) }
  }
  try { $null = Invoke-Herah 'api/skjerm/glem' @{ minutter = 15 }; Show-Info 'De siste 15 minuttene er glemt.' }
  catch { Show-Info 'Fikk ikke slettet i Herah. Bruk «Slett siste 15 min» på Jonas-siden i Herah.' }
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
    if ($e.title) { $lines.Add("    Tittel:  $($e.title)") } else { $lines.Add('    (bare programnavnet)') }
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

$T5 = New-Object System.Windows.Forms.Timer
$T5.Interval = 5000
$T5.add_Tick({
  try { Invoke-Tick } catch {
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
Write-JonasLog 'Kjører – øyet er i systemstatusfeltet'
try {
  [System.Windows.Forms.Application]::Run()
} finally {
  Write-JonasLog 'Avsluttet'
  $Tray.Visible = $false
  $Tray.Dispose()
  $script:Mutex.ReleaseMutex()
}
