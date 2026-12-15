param([int]$ParentId,[string]$Stage)
$ErrorActionPreference='Stop'
$base=Join-Path $env:LOCALAPPDATA 'AuroraXP'
$dest=Join-Path $base 'Application'
$log=Join-Path $base 'auto-update.log'
$backup=Join-Path $base ('Application.backup-'+[Guid]::NewGuid().ToString('N'))
try {
 $parent=Split-Path -Parent $Stage
 if ((Split-Path -Parent $parent) -ne $base -or (Split-Path -Leaf $parent) -notlike 'AuroraUpdate-*' -or (Split-Path -Leaf $Stage) -ne 'Application') {throw 'Percorso non valido'}
 if (!(Test-Path -LiteralPath (Join-Path $Stage 'AuroraXP.exe'))) {throw 'EXE assente'}
 Wait-Process -Id $ParentId -Timeout 90 -ErrorAction SilentlyContinue
 if (Get-Process AuroraXP -ErrorAction SilentlyContinue) {throw 'Aurora ancora attivo'}
 Move-Item -LiteralPath $dest -Destination $backup
 try {
  Move-Item -LiteralPath $Stage -Destination $dest
  $p=Start-Process -FilePath (Join-Path $dest 'AuroraXP.exe') -WorkingDirectory $dest -PassThru
  Start-Sleep -Seconds 8
  if ($p.HasExited) {throw 'Avvio nuova versione non riuscito'}
 } catch {
  if (Test-Path -LiteralPath $dest) {Move-Item -LiteralPath $dest -Destination ($Stage+'-failed')}
  Move-Item -LiteralPath $backup -Destination $dest
  throw
 }
 Add-Content $log ('Aggiornamento completato: '+(Get-Date)+' Backup: '+$backup)
} catch {
 Add-Content $log ($_ | Out-String)
 if (!(Get-Process AuroraXP -ErrorAction SilentlyContinue) -and (Test-Path (Join-Path $dest 'AuroraXP.exe'))) {Start-Process (Join-Path $dest 'AuroraXP.exe') -WorkingDirectory $dest}
 Add-Type -AssemblyName System.Windows.Forms
 [Windows.Forms.MessageBox]::Show('Aggiornamento non completato. Consultare auto-update.log nella cartella AuroraXP.','Aurora XP') | Out-Null
}
