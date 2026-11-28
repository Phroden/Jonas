# Lager ikonene i windows/Jonas.ps1 (New-JonasIcon: logoen fra $JonasPng, gråtonet ved av/pause, statusprikk) og sjekker at det er
# Jonas-ikonet og ikke reserveøyet. Bare på Windows (System.Drawing).
Add-Type -AssemblyName System.Drawing
$src = Join-Path (Split-Path $PSScriptRoot) 'windows/Jonas.ps1'
$ast = [System.Management.Automation.Language.Parser]::ParseFile($src, [ref]$null, [ref]$null)
foreach ($f in $ast.FindAll({ $args[0] -is [System.Management.Automation.Language.FunctionDefinitionAst] }, $true)) {
  if ('New-EyeIcon', 'New-JonasIcon' -contains $f.Name) { . ([scriptblock]::Create($f.Extent.Text)) }
}
$a = $ast.FindAll({ $args[0] -is [System.Management.Automation.Language.AssignmentStatementAst] -and $args[0].Left.Extent.Text -eq '$JonasPng' }, $true) | Select-Object -First 1
if (-not $a) { Write-Host '✗ fant ikke $JonasPng'; exit 1 }
. ([scriptblock]::Create($a.Extent.Text))
$script:Logged = @()
function Write-JonasLog([string]$text) { $script:Logged += $text }
$fail = 0
foreach ($state in 'on', 'off', 'pause', 'feil') {
  $icon = New-JonasIcon $state
  $bmp = $icon.ToBitmap()
  # Midt i bildet er hunden (ikke gjennomsiktig); det gamle reserveøyet er gjennomsiktig der
  $px = $bmp.GetPixel(16, 12)
  $dot = $bmp.GetPixel(25, 25)
  $okSize = $bmp.Width -eq 32 -and $bmp.Height -eq 32
  $okDog = $script:Logged.Count -eq 0 -and $px.A -gt 200
  $okGray = if ($state -eq 'on' -or $state -eq 'feil') { $true } else { [Math]::Abs($px.R - $px.G) -le 6 -and [Math]::Abs($px.G - $px.B) -le 6 }
  $okDot = if ($state -eq 'off') { $true } elseif ($state -eq 'on') { $dot.G -gt $dot.R } elseif ($state -eq 'feil') { $dot.R -gt $dot.G } else { $dot.R -gt 150 -and $dot.B -lt 100 }
  if ($okSize -and $okDog -and $okGray -and $okDot) { Write-Host "✓ ikonet: $state" }
  else { Write-Host "✗ ikonet: $state (størrelse $okSize, logo $okDog, grå $okGray, prikk $okDot, logg: $($script:Logged -join '; '))"; $fail++ }
}
exit $fail
