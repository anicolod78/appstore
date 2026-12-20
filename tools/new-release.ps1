<#
.SYNOPSIS
    Pubblica una nuova versione di un'app nello store personale.

.DESCRIPTION
    Legge versionCode, versionName e firma direttamente dall'APK, carica il file
    come asset di una GitHub Release, aggiorna apps/<package>/app.json e
    rigenera il sito.

    Richiede: Android SDK build-tools (aapt2, apksigner), git e GitHub CLI (gh).

.EXAMPLE
    .\tools\new-release.ps1 -App it.nicolodi.listaspesa -Apk C:\build\listaspesa-release.apk -Changelog "- Sistemato il crash all'avvio"

.EXAMPLE
    .\tools\new-release.ps1 -App it.nicolodi.listaspesa -Apk .\app.apk -Changelog .\changelog.txt -SkipUpload
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)][string]$App,
    [Parameter(Mandatory = $true)][string]$Apk,
    [string]$Changelog = "",
    [string]$Tag = "",
    [switch]$SkipUpload,
    [switch]$NoPush
)

$ErrorActionPreference = 'Stop'
$repoRoot = Split-Path -Parent $PSScriptRoot

function Fail($message) {
    Write-Host "ERRORE: $message" -ForegroundColor Red
    exit 1
}

function Find-BuildTool($name) {
    $roots = @()
    if ($env:ANDROID_HOME) { $roots += $env:ANDROID_HOME }
    if ($env:ANDROID_SDK_ROOT) { $roots += $env:ANDROID_SDK_ROOT }
    $roots += (Join-Path $env:LOCALAPPDATA 'Android\Sdk')
    foreach ($root in $roots) {
        $dir = Join-Path $root 'build-tools'
        if (-not (Test-Path $dir)) { continue }
        $versions = Get-ChildItem $dir -Directory | Sort-Object Name -Descending
        foreach ($v in $versions) {
            foreach ($ext in @('.exe', '.bat', '')) {
                $candidate = Join-Path $v.FullName ($name + $ext)
                if (Test-Path $candidate) { return $candidate }
            }
        }
    }
    return $null
}

# ---------------------------------------------------------------- controlli

$apkPath = (Resolve-Path $Apk -ErrorAction SilentlyContinue)
if (-not $apkPath) { Fail "APK non trovato: $Apk" }
$apkPath = $apkPath.Path

$appDir = Join-Path $repoRoot (Join-Path 'apps' $App)
$appJsonPath = Join-Path $appDir 'app.json'
if (-not (Test-Path $appJsonPath)) { Fail "Non esiste $appJsonPath. Crea prima la cartella dell'app." }

$aapt2 = Find-BuildTool 'aapt2'
if (-not $aapt2) { Fail "aapt2 non trovato. Imposta ANDROID_HOME o installa gli Android SDK build-tools." }
$apksigner = Find-BuildTool 'apksigner'

$appJson = Get-Content $appJsonPath -Raw -Encoding UTF8 | ConvertFrom-Json

# ------------------------------------------------------- dati letti dall'APK

Write-Host "Leggo l'APK..." -ForegroundColor Cyan
$badging = & $aapt2 dump badging $apkPath 2>$null
if ($LASTEXITCODE -ne 0) { Fail "aapt2 non e' riuscito a leggere l'APK." }
$badging = $badging -join "`n"

$m = [regex]::Match($badging, "package:\s+name='([^']+)'\s+versionCode='([^']+)'\s+versionName='([^']+)'")
if (-not $m.Success) { Fail "Non riesco a leggere package/versione dall'APK." }

$packageName = $m.Groups[1].Value
$versionCode = [int]$m.Groups[2].Value
$versionName = $m.Groups[3].Value

if ($packageName -ne $appJson.packageName) {
    Fail "L'APK dichiara il package '$packageName' ma app.json dice '$($appJson.packageName)'."
}

$minSdk = [regex]::Match($badging, "sdkVersion:'(\d+)'")
if ($minSdk.Success) { $appJson.minSdk = [int]$minSdk.Groups[1].Value }

$existing = @(@($appJson.releases) | ForEach-Object { [int]$_.versionCode })
if ($existing -contains $versionCode) { Fail "La versione $versionCode esiste gia' in app.json." }
if ($existing.Count -gt 0) {
    $max = ($existing | Measure-Object -Maximum).Maximum
    if ($versionCode -le $max) {
        Fail "versionCode $versionCode non e' maggiore di $max. Android rifiuta i downgrade."
    }
}

# ------------------------------------------------- controllo chiave di firma

if ($apksigner) {
    $certs = & $apksigner verify --print-certs $apkPath 2>&1
    if ($LASTEXITCODE -ne 0) { Fail "L'APK non risulta firmato correttamente:`n$certs" }
    $certMatch = [regex]::Match(($certs -join "`n"), 'certificate SHA-256 digest:\s*([0-9a-fA-F]+)')
    if ($certMatch.Success) {
        $certSha = $certMatch.Groups[1].Value.ToLower()
        if ($appJson.PSObject.Properties.Name -contains 'signingCertSha256' -and $appJson.signingCertSha256) {
            if ($appJson.signingCertSha256.ToLower() -ne $certSha) {
                Fail ("APK firmato con una chiave DIVERSA da quella delle versioni precedenti.`n" +
                      "  atteso: $($appJson.signingCertSha256)`n  trovato: $certSha`n" +
                      "L'aggiornamento fallirebbe sui telefoni. Controlla quale keystore stai usando.")
            }
            Write-Host "  chiave di firma: corrisponde a quella delle versioni precedenti" -ForegroundColor Green
        } else {
            $appJson | Add-Member -NotePropertyName 'signingCertSha256' -NotePropertyValue $certSha -Force
            Write-Host "  chiave di firma registrata: $certSha" -ForegroundColor Yellow
        }
    }
} else {
    Write-Host "  apksigner non trovato: salto il controllo della chiave di firma" -ForegroundColor Yellow
}

# ------------------------------------------------------------ hash e metadati

$size = (Get-Item $apkPath).Length
$sha256 = (Get-FileHash $apkPath -Algorithm SHA256).Hash.ToLower()

if ($Changelog -and (Test-Path $Changelog)) {
    $Changelog = Get-Content $Changelog -Raw -Encoding UTF8
}
if (-not $Changelog) { $Changelog = "- Correzioni varie" }

$slug = if ($appJson.PSObject.Properties.Name -contains 'slug' -and $appJson.slug) {
    $appJson.slug
} else {
    ($packageName -split '\.')[-1]
}
if (-not $Tag) { $Tag = "$slug-v$versionName" }
$assetName = "$slug-$versionName.apk"

Write-Host ""
Write-Host "  app          : $($appJson.name)"
Write-Host "  package      : $packageName"
Write-Host "  versione     : $versionName ($versionCode)"
Write-Host "  dimensione   : $([math]::Round($size / 1MB, 1)) MB"
Write-Host "  sha256       : $sha256"
Write-Host "  tag release  : $Tag"
Write-Host ""

# --------------------------------------------------------- GitHub Release

$repoSlug = (Get-Content (Join-Path $repoRoot 'store.config.json') -Raw -Encoding UTF8 | ConvertFrom-Json).repo
$apkUrl = "https://github.com/$repoSlug/releases/download/$Tag/$assetName"

if (-not $SkipUpload) {
    $gh = Get-Command gh -ErrorAction SilentlyContinue
    if (-not $gh) {
        Fail ("GitHub CLI non trovata. Installala con:  winget install GitHub.cli`n" +
              "Oppure rilancia con -SkipUpload e carica l'APK a mano nella release $Tag.")
    }
    $staged = Join-Path ([System.IO.Path]::GetTempPath()) $assetName
    Copy-Item $apkPath $staged -Force
    Write-Host "Creo la release $Tag su GitHub..." -ForegroundColor Cyan
    & gh release create $Tag $staged --repo $repoSlug --title "$($appJson.name) $versionName" --notes $Changelog
    if ($LASTEXITCODE -ne 0) { Fail "gh release create non e' andato a buon fine." }
    Remove-Item $staged -Force -ErrorAction SilentlyContinue
} else {
    Write-Host "-SkipUpload: carica l'APK a mano come '$assetName' nella release '$Tag'." -ForegroundColor Yellow
}

# ------------------------------------------------------------ aggiorna json

$newRelease = [ordered]@{
    versionName = $versionName
    versionCode = $versionCode
    date        = (Get-Date -Format 'yyyy-MM-dd')
    apk         = $apkUrl
    size        = $size
    sha256      = $sha256
    changelog   = $Changelog.Trim()
}

$appJson.releases = @([pscustomobject]$newRelease) + @($appJson.releases)
$json = $appJson | Select-Object -Property * -ExcludeProperty '_dir' | ConvertTo-Json -Depth 12
[System.IO.File]::WriteAllText($appJsonPath, $json, (New-Object System.Text.UTF8Encoding($false)))
Write-Host "app.json aggiornato." -ForegroundColor Green

# ------------------------------------------------------------- sito e commit

Push-Location $repoRoot
try {
    & node (Join-Path 'tools' 'build-site.js')
    if (-not $NoPush) {
        & git add 'apps'
        & git commit -m "$($appJson.name) $versionName"
        & git push
        Write-Host "Fatto. Fra un minuto il sito sara' aggiornato." -ForegroundColor Green
    } else {
        Write-Host "-NoPush: ricordati di fare commit e push di apps/." -ForegroundColor Yellow
    }
} finally {
    Pop-Location
}
