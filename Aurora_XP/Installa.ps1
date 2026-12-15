$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Windows.Forms,System.Drawing
$src = $PSScriptRoot
$base = Join-Path $env:LOCALAPPDATA 'AuroraXP'
$build = Join-Path $base ('UpdateBuild-' + [Guid]::NewGuid().ToString('N'))
$dest = Join-Path $base 'Application'
$log = Join-Path $base 'installazione.log'
New-Item -ItemType Directory -Force $build | Out-Null
$form = New-Object Windows.Forms.Form
$form.Text = 'Aggiornamento Aurora XP Professional'
$form.Size = New-Object Drawing.Size(540,445)
$form.StartPosition = 'CenterScreen'
$form.FormBorderStyle = 'FixedDialog'
$form.MaximizeBox = $false
$form.Icon = New-Object Drawing.Icon((Join-Path $src 'Aurora.ico'))
$label = New-Object Windows.Forms.Label
$label.SetBounds(180,35,320,55)
$label.Font = New-Object Drawing.Font('Tahoma',12)
$label.Text = 'Installazione di Aurora XP Professional'
$form.Controls.Add($label)
$brand = New-Object Windows.Forms.PictureBox
$brand.SetBounds(20,15,145,145)
$brand.SizeMode = 'Zoom'
$brand.Image = [Drawing.Image]::FromFile((Join-Path $src 'Aurora_logo.png'))
$form.Controls.Add($brand)
$status = New-Object Windows.Forms.Label
$status.SetBounds(20,180,480,65)
$status.Text = 'Chiudere Aurora prima di aggiornare. Account e documenti saranno conservati.'
$form.Controls.Add($status)
$progress = New-Object Windows.Forms.ProgressBar
$progress.SetBounds(20,260,480,22)
$form.Controls.Add($progress)
$button = New-Object Windows.Forms.Button
$button.Text = 'Aggiorna'; $button.SetBounds(390,330,110,34)
$form.Controls.Add($button)
function Step($message,$n) { $status.Text=$message; $progress.Value=$n; [Windows.Forms.Application]::DoEvents() }
function Run($exe,$arguments) {
  Add-Content $log ("`r`n>>> " + $exe + " " + $arguments)
  $psi = New-Object System.Diagnostics.ProcessStartInfo
  $psi.FileName = $exe
  $psi.Arguments = $arguments
  $psi.WorkingDirectory = $build
  $psi.UseShellExecute = $false
  $psi.CreateNoWindow = $true
  $psi.RedirectStandardOutput = $true
  $psi.RedirectStandardError = $true
  $proc = New-Object System.Diagnostics.Process
  $proc.StartInfo = $psi
  try {
    if (-not $proc.Start()) { throw 'Impossibile avviare il processo.' }
    $stdout = $proc.StandardOutput.ReadToEndAsync()
    $stderr = $proc.StandardError.ReadToEndAsync()
    while (-not $proc.WaitForExit(150)) { [Windows.Forms.Application]::DoEvents() }
    $proc.WaitForExit()
    $code = $proc.ExitCode
    Add-Content $log $stdout.GetAwaiter().GetResult()
    Add-Content $log $stderr.GetAwaiter().GetResult()
    Add-Content $log ("Codice uscita: " + $code)
    if ($code -ne 0) { throw "Operazione non riuscita (codice $code). Consultare $log" }
  } finally { $proc.Dispose() }
}
function Find-AuroraPython {
  $probe=Join-Path $build 'probe_python.py'
  Set-Content -LiteralPath $probe -Encoding ASCII -Value 'import sys, struct; print("AURORA_OK" if (3,10) <= sys.version_info[:2] <= (3,14) and struct.calcsize("P")==8 else "NO"); print(sys.executable); print(sys.version)'
  $candidates = @((Join-Path $base 'Python312\python.exe'), (Join-Path $env:LOCALAPPDATA 'Programs\Python\Python312\python.exe'), (Join-Path $env:ProgramFiles 'Python312\python.exe'))
  foreach ($folder in @((Join-Path $env:LOCALAPPDATA 'Python'), (Join-Path $env:LOCALAPPDATA 'Programs\Python'))) {
    foreach ($dir in @(Get-ChildItem -LiteralPath $folder -Directory -ErrorAction SilentlyContinue)) { $candidates += (Join-Path $dir.FullName 'python.exe') }
  }
  foreach ($root in @('HKCU:\Software\Python\PythonCore','HKLM:\Software\Python\PythonCore','HKLM:\Software\WOW6432Node\Python\PythonCore')) {
    foreach ($entry in @(Get-ChildItem $root -ErrorAction SilentlyContinue)) {
      $key=Get-Item ($entry.PSPath + '\InstallPath') -ErrorAction SilentlyContinue
      if ($key) { $ep=$key.GetValue('ExecutablePath'); $dir=$key.GetValue(''); if ($ep) {$candidates += $ep}; if ($dir) {$candidates += (Join-Path $dir 'python.exe')} }
    }
  }
  foreach ($cmd in @(Get-Command python.exe -All -ErrorAction SilentlyContinue)) { if ($cmd.Source -notlike '*\WindowsApps\*') {$candidates += $cmd.Source} }
  foreach ($candidate in ($candidates | Where-Object { $_ } | Select-Object -Unique)) {
    if (!(Test-Path -LiteralPath $candidate -PathType Leaf)) {continue}
    try {
      $psi=New-Object Diagnostics.ProcessStartInfo
      $psi.FileName=$candidate; $psi.Arguments='"'+$probe+'"'; $psi.UseShellExecute=$false; $psi.CreateNoWindow=$true; $psi.RedirectStandardOutput=$true; $psi.RedirectStandardError=$true
      $proc=[Diagnostics.Process]::Start($psi)
      try {
        $out=$proc.StandardOutput.ReadToEndAsync(); $err=$proc.StandardError.ReadToEndAsync()
        if (!$proc.WaitForExit(15000)) { $proc.Kill(); throw 'Timeout verifica Python' }
        $result=$out.GetAwaiter().GetResult(); $errors=$err.GetAwaiter().GetResult()
        Add-Content $log ("Verifica: $candidate`r`nCodice: " + $proc.ExitCode + "`r`n$result`r`n$errors")
        if ($proc.ExitCode -eq 0 -and $result -match '(?m)^AURORA_OK\s*$') {return $candidate}
      } finally {$proc.Dispose()}
    } catch {Add-Content $log ("Python non utilizzabile: $candidate -- " + $_.Exception.Message)}
  }
  return $null
}

$button.Add_Click({
  $button.Enabled=$false; $form.ControlBox=$false
  try {
    Set-Content $log 'Aurora XP - Aggiornamento'
    if (Get-Process AuroraXP -ErrorAction SilentlyContinue) { throw 'Chiudere Aurora prima di aggiornare.' }
    $payload=Join-Path $src 'dist\AuroraXP'
    if (!(Test-Path (Join-Path $payload 'AuroraXP.exe'))) {
      Step 'Ricerca di Python 3.10-3.14 a 64 bit...' 8
      $python=$null
      foreach ($candidate in @((Join-Path $base 'RuntimeV2\Scripts\python.exe'), (Join-Path $base 'Python312\python.exe'))) {
        if (Test-Path $candidate) { try { Run $candidate '-m pip show PyInstaller PySide6'; $python=$candidate; break } catch {} }
      }
      $reuse = [bool]$python
      if (!$python) { $python=Find-AuroraPython }
      if (!$python) {
        Step 'Download Python dal sito ufficiale...' 15
        $setup=Join-Path $build 'python-3.12.10-amd64.exe'
        [Net.ServicePointManager]::SecurityProtocol=[Net.SecurityProtocolType]::Tls12
        Invoke-WebRequest -UseBasicParsing -Uri 'https://www.python.org/ftp/python/3.12.10/python-3.12.10-amd64.exe' -OutFile $setup
        $sig=Get-AuthenticodeSignature $setup
        if ($sig.Status -ne 'Valid' -or $sig.SignerCertificate.Subject -notmatch 'Python Software Foundation') { throw 'Firma digitale di Python non verificata.' }
        Run $setup "/quiet InstallAllUsers=0 TargetDir=`"$base\Python312`" Include_launcher=0 Include_test=0 Include_doc=0 Include_pip=1 PrependPath=0 Shortcuts=0 /log `"$build\python-setup.log`""
        $python=Find-AuroraPython
      }
      if (!$python) { throw 'Nessun Python compatibile a 64 bit trovato dopo la ricerca. Consultare Build\python-setup.log; verificare Python 3.12 in App installate e usare Modifica/Ripristina.' }
      Set-Content -LiteralPath (Join-Path $base 'python-path.txt') -Value $python -Encoding Unicode
      Step 'Preparazione ambiente isolato...' 22
      if (!$reuse) {
        $venv=Join-Path $base 'RuntimeUpdate'
        Run $python ('-m venv "'+$venv+'"')
        $python=Join-Path $venv 'Scripts\python.exe'
      }
      if (!(Test-Path $python)) {throw 'Creazione ambiente Python non riuscita.'}
      Set-Content -LiteralPath (Join-Path $base 'python-path.txt') -Value $python -Encoding Unicode
      Step 'Installazione delle librerie grafiche e di compilazione...' 30
      Copy-Item (Join-Path $src 'aurora.py'),(Join-Path $src 'aurora_update.py'),(Join-Path $src 'Apply_Update.ps1'),(Join-Path $src 'bliss.jpg'),(Join-Path $src 'Aurora.ico'),(Join-Path $src 'requirements-build.txt'),(Join-Path $src 'Aurora_logo.png'),(Join-Path $src 'Aurora_symbol.png') $build -Force
      Run $python '-m pip install --disable-pip-version-check -r requirements-build.txt'
      Step 'Verifica delle librerie Qt...' 45
      Set-Content -LiteralPath (Join-Path $build 'probe_qt.py') -Encoding ASCII -Value 'from PySide6.QtWidgets import QApplication; from PySide6.QtWebEngineWidgets import QWebEngineView; print(123)'
      Run $python 'probe_qt.py'
      Step 'Creazione di AuroraXP.exe e delle librerie... (attendere)' 60
      Run $python '-m PyInstaller --noconfirm --clean --windowed --onedir --name AuroraXP --icon Aurora.ico --add-data "Apply_Update.ps1;." --add-data "bliss.jpg;." --add-data "Aurora.ico;." --add-data "Aurora_logo.png;." --add-data "Aurora_symbol.png;." aurora.py'
      $payload=Join-Path $build 'dist\AuroraXP'
    }
    if (!(Test-Path (Join-Path $payload 'AuroraXP.exe'))) { throw 'Eseguibile non trovato.' }
    Step 'Installazione applicazione e collegamenti...' 90
    if (Get-Process AuroraXP -ErrorAction SilentlyContinue) { throw 'Chiudere Aurora prima di aggiornare.' }
    $stage=Join-Path $base ('Application.new-'+[Guid]::NewGuid().ToString('N'))
    New-Item -ItemType Directory -Force $stage | Out-Null
    Copy-Item (Join-Path $payload '*') $stage -Recurse -Force
    $backup=Join-Path $base ('Application.backup-'+(Get-Date -Format 'yyyyMMdd-HHmmssfff'))
    if (Test-Path $dest) { Move-Item -LiteralPath $dest -Destination $backup }
    try { Move-Item -LiteralPath $stage -Destination $dest } catch { if (Test-Path $backup) { Move-Item -LiteralPath $backup -Destination $dest }; throw }
    Add-Content $log ('Backup precedente: '+$backup)
    Copy-Item (Join-Path $src 'Aurora.ico'),(Join-Path $src 'Disinstalla.ps1'),(Join-Path $src 'Disinstalla.vbs') $base -Force
    $exe=Join-Path $dest 'AuroraXP.exe'
    $ws=New-Object -ComObject WScript.Shell
    $menu=Join-Path ([Environment]::GetFolderPath('Programs')) 'Aurora XP Professional'
    New-Item -ItemType Directory -Force $menu | Out-Null
    foreach ($path in @((Join-Path ([Environment]::GetFolderPath('Desktop')) 'Aurora XP Professional.lnk'),(Join-Path $menu 'Aurora XP Professional.lnk'))) {
      $link=$ws.CreateShortcut($path); $link.TargetPath=$exe; $link.WorkingDirectory=$dest; $link.IconLocation="$base\Aurora.ico,0"; $link.Save()
    }
    $link=$ws.CreateShortcut((Join-Path $menu 'Disinstalla.lnk')); $link.TargetPath=Join-Path $env:SystemRoot 'System32\wscript.exe'; $link.Arguments='"'+(Join-Path $base 'Disinstalla.vbs')+'"'; $link.Save()
    $key='HKCU:\Software\Microsoft\Windows\CurrentVersion\Uninstall\AuroraXP'
    New-Item -Path $key -Force | Out-Null
    Set-ItemProperty $key DisplayName 'Aurora XP Professional'; Set-ItemProperty $key DisplayIcon "$base\Aurora.ico"; Set-ItemProperty $key Publisher 'Aurora'; Set-ItemProperty $key UninstallString ('wscript.exe "'+(Join-Path $base 'Disinstalla.vbs')+'"')
    Step 'Installazione completata.' 100
    if ([Windows.Forms.MessageBox]::Show('Aurora installato. Avviare ora?','Aurora XP','YesNo','Information') -eq 'Yes') { Start-Process $exe -WorkingDirectory $dest }
    $form.Close()
  } catch { Add-Content $log ("`r`nERRORE: " + ($_ | Out-String) + "`r`n" + $_.ScriptStackTrace); $status.Text='Installazione non riuscita.'; [Windows.Forms.MessageBox]::Show($_.Exception.Message,'Errore') | Out-Null; $button.Enabled=$true; $form.ControlBox=$true }
})
[void]$form.ShowDialog()
