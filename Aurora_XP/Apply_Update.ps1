param([int]$ParentId,[string]$Stage)
$ErrorActionPreference='Stop'
$base=Join-Path $env:LOCALAPPDATA 'AuroraXP'
$dest=Join-Path $base 'Application'
$log=Join-Path $base 'auto-update.log'
$backup=Join-Path $base ('Application.backup-'+[Guid]::NewGuid().ToString('N'))
$exe=Join-Path $dest 'AuroraXP.exe'
function Write-Log([string]$Message) {
 Add-Content -LiteralPath $log -Value ("{0:yyyy-MM-dd HH:mm:ss} {1}" -f (Get-Date),$Message)
}
function Installed-Processes {
 @(Get-Process -Name AuroraXP,QtWebEngineProcess -ErrorAction SilentlyContinue | Where-Object {
  try { $_.Path -and $_.Path.StartsWith($dest+'\',[StringComparison]::OrdinalIgnoreCase) } catch { $false }
 })
}
function Move-WithRetry([string]$From,[string]$To) {
 for ($attempt=0;$attempt -lt 30;$attempt++) {
  try { Move-Item -LiteralPath $From -Destination $To -ErrorAction Stop; return }
  catch { if ($attempt -eq 29) { throw }; Start-Sleep -Seconds 1 }
 }
}
try {
 $Stage=[IO.Path]::GetFullPath($Stage)
 $parent=Split-Path -Parent $Stage
 if ((Split-Path -Parent $parent) -ne $base -or (Split-Path -Leaf $parent) -notlike 'AuroraUpdate-*' -or (Split-Path -Leaf $Stage) -ne 'Application') {throw 'Percorso non valido'}
 if (!(Test-Path -LiteralPath (Join-Path $Stage 'AuroraXP.exe'))) {throw 'EXE assente'}
 Set-Location -LiteralPath $parent
 Write-Log "Installazione avviata. PID precedente: $ParentId"
 if ($ParentId -gt 0) {
  $old=Get-Process -Id $ParentId -ErrorAction SilentlyContinue
  if ($old -and $old.Path -eq $exe) {
   Wait-Process -Id $ParentId -Timeout 30 -ErrorAction SilentlyContinue
   $old=Get-Process -Id $ParentId -ErrorAction SilentlyContinue
   if ($old -and $old.Path -eq $exe) {
    Write-Log 'Processo principale non terminato dopo la richiesta di chiusura: arresto mirato.'
    Stop-Process -Id $ParentId -Force -ErrorAction Stop
   }
  }
 }
 for ($i=0;$i -lt 20;$i++) {
  if (@(Installed-Processes).Count -eq 0) {break}
  Start-Sleep -Seconds 1
 }
 $remaining=@(Installed-Processes)
 if (@($remaining | Where-Object {$_.ProcessName -eq 'AuroraXP'}).Count -gt 0) {throw 'Altra istanza di Aurora attiva: chiuderla e riprovare'}
 foreach ($proc in $remaining) {
  Write-Log "Chiusura processo browser residuo: $($proc.Id)"
  Stop-Process -Id $proc.Id -Force -ErrorAction SilentlyContinue
 }
 if (@(Installed-Processes).Count -gt 0) {throw 'Processi residui ancora attivi'}
 Move-WithRetry $dest $backup
 $newProcess=$null
 try {
  Move-WithRetry $Stage $dest
  $newProcess=Start-Process -FilePath $exe -WorkingDirectory $dest -PassThru
  Start-Sleep -Seconds 8
  if ($newProcess.HasExited) {throw 'Avvio nuova versione non riuscito'}
 } catch {
  if ($newProcess -and !$newProcess.HasExited) {Stop-Process -Id $newProcess.Id -Force -ErrorAction SilentlyContinue}
  if (Test-Path -LiteralPath $dest) {Move-WithRetry $dest ($Stage+'-failed')}
  Move-WithRetry $backup $dest
  throw
 }
 Write-Log "Aggiornamento completato. Backup: $backup"
} catch {
 Write-Log ($_ | Out-String)
 if (@(Installed-Processes).Count -eq 0 -and (Test-Path -LiteralPath $exe)) {Start-Process -FilePath $exe -WorkingDirectory $dest}
 Add-Type -AssemblyName System.Windows.Forms
 [Windows.Forms.MessageBox]::Show('Aggiornamento non completato. Consultare auto-update.log nella cartella AuroraXP.','Aurora XP') | Out-Null
}
