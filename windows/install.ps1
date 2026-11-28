#Requires -Version 5.1
# Installerer Jonas for Windows: kopierer Jonas.ps1 til %LOCALAPPDATA%\Jonas, lager en snarvei i Start-menyen og starter Jonas.
# Kjør: dobbeltklikk på install.cmd (ved siden av). Trenger ikke administrator, og ingenting annet må installeres.
$ErrorActionPreference = 'Stop'
try {
  $src = Join-Path $PSScriptRoot 'Jonas.ps1'
  if (-not (Test-Path $src)) { throw "Fant ikke Jonas.ps1 ved siden av install.ps1 ($PSScriptRoot)" }
  $dir = Join-Path $env:LOCALAPPDATA 'Jonas'
  $dst = Join-Path $dir 'Jonas.ps1'
  New-Item -ItemType Directory -Force -Path $dir | Out-Null

  # Stopp Jonas hvis den kjører (ved oppdatering), og vent til den faktisk er borte før den nye startes
  $old = @(Get-CimInstance Win32_Process -Filter "Name = 'powershell.exe'" -ErrorAction SilentlyContinue |
    Where-Object { $_.CommandLine -like '*\Jonas\Jonas.ps1*' -and $_.ProcessId -ne $PID } | ForEach-Object { $_.ProcessId })
  if ($old.Count) {
    Write-Host 'Stopper Jonas som kjører …'
    foreach ($id in $old) { Stop-Process -Id $id -Force -ErrorAction SilentlyContinue }
    Wait-Process -Id $old -Timeout 15 -ErrorAction SilentlyContinue
    Start-Sleep -Milliseconds 500
  }

  Copy-Item $src $dst -Force
  Unblock-File $dst
  # Ikonet (hunden) ligger som egen fil ved siden av skriptet; mangler den, viser Jonas det gamle øyet
  $png = Join-Path $PSScriptRoot 'jonas.png'
  if (Test-Path $png) { Copy-Item $png (Join-Path $dir 'jonas.png') -Force; Unblock-File (Join-Path $dir 'jonas.png') }

  $ps = Join-Path $env:WINDIR 'System32\WindowsPowerShell\v1.0\powershell.exe'
  $launch = "-NoProfile -WindowStyle Hidden -ExecutionPolicy Bypass -File `"$dst`""
  $sh = New-Object -ComObject WScript.Shell
  $lnk = $sh.CreateShortcut((Join-Path ([Environment]::GetFolderPath('Programs')) 'Jonas.lnk'))
  $lnk.TargetPath = $ps
  $lnk.Arguments = $launch
  $lnk.WorkingDirectory = $dir
  $lnk.Description = 'Jonas – skjermloggen til Herah'
  $lnk.Save()
  # Er «Start ved innlogging» slått på, peker den snarveien hit fra før – oppdater den også
  $startup = Join-Path ([Environment]::GetFolderPath('Startup')) 'Jonas.lnk'
  if (Test-Path $startup) { $s = $sh.CreateShortcut($startup); $s.TargetPath = $ps; $s.Arguments = $launch; $s.WorkingDirectory = $dir; $s.Save() }

  Start-Process -FilePath $ps -ArgumentList $launch -WindowStyle Hidden
  Write-Host 'Starter Jonas …'
  Start-Sleep -Seconds 5
  $running = @(Get-CimInstance Win32_Process -Filter "Name = 'powershell.exe'" -ErrorAction SilentlyContinue |
    Where-Object { $_.CommandLine -like '*\Jonas\Jonas.ps1*' -and $_.ProcessId -ne $PID })
  Write-Host ''
  if ($running.Count) {
    Write-Host 'Jonas er installert og kjører.' -ForegroundColor Green
    Write-Host 'Se etter Jonas-ikonet (hunden med halsbånd) nede til høyre på oppgavelinja (det kan ligge under ˄). Høyreklikk på det for menyen.'
    Write-Host 'Du finner også Jonas i Start-menyen.'
  } else {
    Write-Host 'Jonas er installert, men startet ikke.' -ForegroundColor Red
    $log = Join-Path $env:APPDATA 'Jonas\jonas.log'
    if (Test-Path $log) { Write-Host 'Siste linjer i loggen:'; Get-Content $log -Tail 8 | ForEach-Object { Write-Host "  $_" } }
    Write-Host 'Kopier teksten over og send den til Claude, eller prøv å starte Jonas fra Start-menyen.'
  }
} catch {
  Write-Host ''
  Write-Host "Installasjonen feilet: $($_.Exception.Message)" -ForegroundColor Red
  Write-Host 'Kopier teksten over og send den til Claude.'
}
Write-Host ''
Read-Host 'Trykk Enter for å lukke'
