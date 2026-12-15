$ErrorActionPreference = 'Stop'
$repo = 'Toni707/Aurora-XP-Professional'
$version = '2027.1.4'
$tag = "v$version"
$base = Join-Path $env:LOCALAPPDATA 'AuroraXP'
$source = $PSScriptRoot
$root = Join-Path $env:USERPROFILE '.aurora_xp_professional'
$publisher = Join-Path $env:LOCALAPPDATA 'AuroraPublisher'
try {
    Write-Host 'Aurora Update - pubblicazione versione 2027.1.4'
    $gh = Get-Command gh.exe -ErrorAction SilentlyContinue
    if (!$gh) {
        $fallback = Join-Path $env:ProgramFiles 'GitHub CLI\gh.exe'
        if (Test-Path $fallback) { $gh = Get-Command $fallback }
    }
    if (!$gh) { throw 'Installare GitHub CLI dal sito ufficiale https://cli.github.com/ e ripetere.' }
    function Invoke-Gh { & $gh.Source @args; if ($LASTEXITCODE -ne 0) { throw "GitHub CLI: operazione non riuscita (codice $LASTEXITCODE)" } }
    & $gh.Source auth status --hostname github.com
    if ($LASTEXITCODE -ne 0) { Invoke-Gh auth login --hostname github.com --web --git-protocol https }
    $login = (Invoke-Gh api user --jq '.login' | Out-String).Trim()
    if ($login -ine 'Toni707') { throw "Account GitHub diverso: $login. Accedere come Toni707." }
    Write-Host 'Controllo delle release esistenti...'
    $tags = @(Invoke-Gh api --paginate "repos/$repo/releases" --jq '.[].tag_name')
    if ($tags -contains $tag) { throw "La release $tag esiste gia. Controllarla su GitHub prima di ripetere." }
    Write-Host "La release $tag non esiste ancora: procedo con la preparazione."
    $match = $null
    foreach ($b in @(Get-ChildItem -LiteralPath $base -Directory -Filter 'UpdateBuild-*' -ErrorAction SilentlyContinue | Sort-Object LastWriteTime -Descending)) {
        $ok = $true
        foreach ($name in @('aurora.py','aurora_update.py','Apply_Update.ps1','Aurora.ico','Aurora_logo.png','Aurora_symbol.png','bliss.jpg')) {
            $candidate = Join-Path $b.FullName $name
            if (!(Test-Path -LiteralPath $candidate) -or (Get-FileHash -LiteralPath $candidate).Hash -ne (Get-FileHash -LiteralPath (Join-Path $source $name)).Hash) { $ok = $false; break }
        }
        $dist = Join-Path $b.FullName 'dist\AuroraXP'
        if ($ok -and (Test-Path (Join-Path $dist 'AuroraXP.exe'))) { $match = $dist; break }
    }
    if (!$match) { throw 'Compilazione esatta 2027.1.4 non trovata. Eseguire prima Aggiorna_Aurora.vbs di questo pacchetto e completare la compilazione.' }
    $pythonPath = Join-Path $base 'python-path.txt'
    if (!(Test-Path $pythonPath)) { throw 'Ambiente Python di Aurora non trovato.' }
    $python = (Get-Content -LiteralPath $pythonPath -Raw).Trim()
    if (!(Test-Path -LiteralPath $python)) { throw 'Percorso Python non valido.' }
    New-Item -ItemType Directory -Force $publisher | Out-Null
    $key = Join-Path $publisher 'aurora-ed25519.key'
    $out = Join-Path $publisher $version
    $url = "https://github.com/$repo/releases/download/$tag"
    Write-Host 'Preparazione archivio e firma digitale...'
    & $python (Join-Path $source 'Pubblica_Aggiornamento.py') $version $match $url --key $key --out $out
    if ($LASTEXITCODE -ne 0) { throw 'Firma o creazione archivio non riuscita.' }
    $config = Get-Content (Join-Path $out 'update-channel.json') -Raw | ConvertFrom-Json
    $config.manifest = "https://github.com/$repo/releases/latest/download/manifest.json"
    $config | ConvertTo-Json | Set-Content -Encoding UTF8 (Join-Path $out 'update-channel.json')
    if ((Read-Host 'Pubblicare la release su GitHub PUBBLICO? Conferma di avere diritto a distribuire le risorse grafiche. Digitare SI') -cne 'SI') { throw 'Pubblicazione annullata.' }
    Invoke-Gh release create $tag --repo $repo --draft --title "Aurora XP Professional $version" --notes 'Luna Transitions: dissolvenze di avvio, accesso, disconnessione e spegnimento.' (Join-Path $out "AuroraXP-$version.zip") (Join-Path $out 'manifest.json') (Join-Path $out 'update-channel.json')
    Invoke-Gh release edit $tag --repo $repo --draft=false --latest
    Write-Host "Release pubblicata: https://github.com/$repo/releases/tag/$tag"
    Write-Host "Importare nel Centro aggiornamenti il file: $out\update-channel.json"
    Write-Host 'Conservare la chiave privata nella cartella AuroraPublisher; non caricarla mai online.'
    Start-Process explorer.exe -ArgumentList ('"'+$out+'"')
} catch { Write-Host $_.Exception.Message -ForegroundColor Red; Read-Host 'Premere Invio per chiudere'; exit 1 }
Read-Host 'Premere Invio per chiudere'
