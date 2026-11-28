# Kompilerer C#-koden i windows/Jonas.ps1 (Add-Type: hurtigtast, bilde av vinduet, panelvinduet) i Windows PowerShell 5.1.
# En feil her ville stoppe Jonas ved oppstart, så den sjekkes for seg. Bare på Windows.
Add-Type -AssemblyName System.Windows.Forms, System.Drawing
$src = Join-Path (Split-Path $PSScriptRoot) 'windows/Jonas.ps1'
$ast = [System.Management.Automation.Language.Parser]::ParseFile($src, [ref]$null, [ref]$null)
$cmds = $ast.FindAll({ $args[0] -is [System.Management.Automation.Language.CommandAst] -and $args[0].GetCommandName() -eq 'Add-Type' -and $args[0].Extent.Text -match '-TypeDefinition' }, $true)
if (-not $cmds) { Write-Host '✗ fant ikke Add-Type -TypeDefinition'; exit 1 }
try { foreach ($c in $cmds) { . ([scriptblock]::Create($c.Extent.Text)) } } catch { Write-Host "✗ C#-koden kompilerer ikke: $($_.Exception.Message)"; exit 1 }
Write-Host '✓ C#-koden kompilerer'
if ([JonasWindow]::Find('Jonas-test som ikke finnes 123') -eq [IntPtr]::Zero) { Write-Host '✓ panelvinduet: ukjent tittel gir ingen treff' } else { Write-Host '✗ panelvinduet fant et vindu som ikke finnes'; exit 1 }
exit 0
