# Tester «Ikke følg» i windows/Jonas.ps1 (Test-Ignored, Get-Mode, Set-Ignored) uten Windows: funksjonene hentes ut av skriptet,
# og det de trenger utenfra (lagring, meldinger), byttes ut med enkle varianter. Virker i Windows PowerShell 5.1 og PowerShell 7.
$src = Join-Path (Split-Path $PSScriptRoot) 'windows/Jonas.ps1'
$ast = [System.Management.Automation.Language.Parser]::ParseFile($src, [ref]$null, [ref]$null)
foreach ($f in $ast.FindAll({ $args[0] -is [System.Management.Automation.Language.FunctionDefinitionAst] }, $true)) {
  if ('Test-Rule', 'Test-Ignored', 'Get-Mode', 'Set-Ignored' -contains $f.Name) { . ([scriptblock]::Create($f.Extent.Text)) }
}
$script:Saved = 0; $script:Notes = @()
function Save-Config { $script:Saved++ }
function Save-Queue { }
function Show-Note([string]$t) { $script:Notes += $t }
function Stop-Follow($why) { $script:Follow = $null }
$script:Config = @{ rules = @([pscustomobject]@{ match = 'teams'; mode = 'bare_program' }, [pscustomobject]@{ match = '1password'; mode = 'skjul' }); ikke_folg = @() }
$script:Queue = New-Object System.Collections.ArrayList
[void]$script:Queue.Add([ordered]@{ app = 'Spotify'; title = 'Lofi' })
[void]$script:Queue.Add([ordered]@{ app = 'Microsoft Word'; title = 'Notat' })
$script:Current = [pscustomobject]@{ app = 'Spotify'; title = 'Lofi' }
$script:Follow = [pscustomobject]@{ app = 'Spotify' }
$script:LastRemembered = $null
$bad = 0
function Check([bool]$c, [string]$msg) { if ($c) { Write-Host "✓ $msg" } else { Write-Host "✗ $msg"; $script:bad++ } }

Check ((Get-Mode 'Spotify') -eq $null) 'vanlig program logges'
Check ((Get-Mode 'Microsoft Teams') -eq 'bare_program' -and (Get-Mode '1Password 8') -eq 'skjul') 'reglene fra Herah gjelder fortsatt'
Set-Ignored 'Spotify' $true
Check ((Get-Mode 'Spotify') -eq 'skjul' -and (Get-Mode 'spotify') -eq 'skjul') '«Ikke følg» = skjul (uansett store/små bokstaver)'
Check ((Get-Mode 'Spotify Premium') -eq $null) 'bare akkurat det programmet'
Check ($script:Queue.Count -eq 1 -and $script:Queue[0].app -eq 'Microsoft Word') 'det som ikke er sendt fra programmet, kastes'
Check ($null -eq $script:Current -and $null -eq $script:Follow) 'pågående oppføring og «Følg» stoppes'
Check ($script:Saved -eq 1 -and @($script:Config.ikke_folg).Count -eq 1) 'lagres i innstillingene'
Set-Ignored 'Spotify' $true
Check (@($script:Config.ikke_folg).Count -eq 1) 'ingen dobbel oppføring'
Set-Ignored 'spotify' $false
Check ((Get-Mode 'Spotify') -eq $null -and @($script:Config.ikke_folg).Count -eq 0) '«Følg igjen» fjerner det'
exit $bad
