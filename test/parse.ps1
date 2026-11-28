# Syntakssjekk av PowerShell-skriptene (virker i Windows PowerShell 5.1 og PowerShell 7). Avslutter med 1 ved feil.
$bad = 0
foreach ($f in @('windows/Jonas.ps1', 'windows/install.ps1')) {
  $path = Join-Path (Split-Path $PSScriptRoot) $f
  $bytes = [System.IO.File]::ReadAllBytes($path)
  if (-not ($bytes[0] -eq 0xEF -and $bytes[1] -eq 0xBB -and $bytes[2] -eq 0xBF)) { Write-Host "✗ $f mangler UTF-8-BOM"; $bad++ }
  $tokens = $null; $errors = $null
  [System.Management.Automation.Language.Parser]::ParseFile($path, [ref]$tokens, [ref]$errors) | Out-Null
  if ($errors.Count) { foreach ($e in $errors) { Write-Host ("✗ {0}:{1}: {2}" -f $f, $e.Extent.StartLineNumber, $e.Message) }; $bad++ }
  else { Write-Host "✓ $f" }
}
exit $bad
