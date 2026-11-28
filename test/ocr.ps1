# Prøver tekstgjenkjenningen i windows/Jonas.ps1 (Get-OcrText) på et bilde med kjent tekst. Bare på Windows.
# Har ikke maskinen tekstgjenkjenning (f.eks. Windows Server uten språkpakker), hoppes testen over.
Add-Type -AssemblyName System.Drawing
$src = Join-Path (Split-Path $PSScriptRoot) 'windows/Jonas.ps1'
$ast = [System.Management.Automation.Language.Parser]::ParseFile($src, [ref]$null, [ref]$null)
foreach ($f in $ast.FindAll({ $args[0] -is [System.Management.Automation.Language.FunctionDefinitionAst] }, $true)) {
  if ('Wait-WinRt', 'Get-OcrText' -contains $f.Name) { . ([scriptblock]::Create($f.Extent.Text)) }
}
try {
  Add-Type -AssemblyName System.Runtime.WindowsRuntime
  $null = [Windows.Media.Ocr.OcrEngine, Windows.Foundation, ContentType = WindowsRuntime]
  $null = [Windows.Graphics.Imaging.BitmapDecoder, Windows.Graphics, ContentType = WindowsRuntime]
  $script:AsTask = ([System.WindowsRuntimeSystemExtensions].GetMethods() | Where-Object {
    $_.Name -eq 'AsTask' -and $_.GetParameters().Count -eq 1 -and $_.GetParameters()[0].ParameterType.Name -eq 'IAsyncOperation`1' })[0]
  $script:Ocr = [Windows.Media.Ocr.OcrEngine]::TryCreateFromUserProfileLanguages()
  if (-not $script:Ocr) { $script:Ocr = [Windows.Media.Ocr.OcrEngine]::TryCreateFromLanguage([Windows.Globalization.Language, Windows.Globalization, ContentType = WindowsRuntime]::new('en-US')) }
} catch { Write-Host "– tekstgjenkjenning finnes ikke her ($($_.Exception.Message)) – hoppet over"; exit 0 }
if (-not $script:Ocr) { Write-Host '– ingen språk med tekstgjenkjenning her – hoppet over'; exit 0 }
$bmp = New-Object System.Drawing.Bitmap 900, 200
$g = [System.Drawing.Graphics]::FromImage($bmp)
$g.Clear([System.Drawing.Color]::White)
$g.TextRenderingHint = [System.Drawing.Text.TextRenderingHint]::AntiAlias
$g.DrawString('Jonas leser denne teksten 2026', (New-Object System.Drawing.Font('Arial', 40)), [System.Drawing.Brushes]::Black, 20, 60)
$g.Dispose()
$text = Get-OcrText $bmp
Write-Host "Gjenkjent: $text"
if ($text -match 'Jonas' -and $text -match '2026') { Write-Host '✓ tekstgjenkjenning'; exit 0 }
Write-Host '✗ tekstgjenkjenningen fant ikke teksten'; exit 1
