Add-Type -AssemblyName System.Windows.Forms
if ([Windows.Forms.MessageBox]::Show('Rimuovere Aurora? I documenti personali verranno conservati.','Disinstallazione','YesNo','Question') -ne 'Yes') { exit }
if (Get-Process AuroraXP -ErrorAction SilentlyContinue) { [Windows.Forms.MessageBox]::Show('Chiudere Aurora prima di disinstallare.'); exit }
$base=Join-Path $env:LOCALAPPDATA 'AuroraXP'
Remove-Item (Join-Path ([Environment]::GetFolderPath('Desktop')) 'Aurora XP Professional.lnk') -Force -ErrorAction SilentlyContinue
Remove-Item (Join-Path ([Environment]::GetFolderPath('Programs')) 'Aurora XP Professional') -Recurse -Force -ErrorAction SilentlyContinue
Remove-Item 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Uninstall\AuroraXP' -Recurse -Force -ErrorAction SilentlyContinue
foreach ($name in @('Application','Build','Python312')) { Remove-Item (Join-Path $base $name) -Recurse -Force -ErrorAction SilentlyContinue }
[Windows.Forms.MessageBox]::Show('Disinstallazione terminata. Documenti personali conservati.')
