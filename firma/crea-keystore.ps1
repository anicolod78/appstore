<#
.SYNOPSIS
    Crea il keystore di firma condiviso per le app che ancora non ne hanno uno.

.DESCRIPTION
    Genera una chiave RSA 4096 valida 27 anni dentro %USERPROFILE%\keystores,
    con una password casuale, e scrive i due file di credenziali pronti da
    copiare nei progetti:

      key.properties       per i progetti Flutter      -> android\key.properties
      keystore.properties  per i progetti Kotlin       -> keystore.properties

    Se il keystore esiste gia' lo script si ferma: non sovrascrive nulla.
    La password non viene mostrata a schermo, sta solo dentro i due file.
#>
[CmdletBinding()]
param(
    [string]$Nome = 'anicolod78-apps',
    [string]$Alias = 'apps',
    [string]$Cartella = (Join-Path $env:USERPROFILE 'keystores')
)

$ErrorActionPreference = 'Stop'

$keystore = Join-Path $Cartella "$Nome.jks"
if (Test-Path $keystore) {
    Write-Host "Il keystore esiste gia': $keystore" -ForegroundColor Yellow
    Write-Host "Non tocco nulla. Se vuoi ricrearlo, spostalo prima altrove." -ForegroundColor Yellow
    exit 0
}

if (-not (Test-Path $Cartella)) { New-Item -ItemType Directory -Path $Cartella | Out-Null }

$keytool = Join-Path $env:JAVA_HOME 'bin\keytool.exe'
if (-not (Test-Path $keytool)) {
    $cmd = Get-Command keytool -ErrorAction SilentlyContinue
    if (-not $cmd) { Write-Host "ERRORE: keytool non trovato. Serve una JDK." -ForegroundColor Red; exit 1 }
    $keytool = $cmd.Source
}

# Password casuale di 32 caratteri, solo lettere e cifre: niente da proteggere
# con virgolette nei file .properties o nella riga di comando.
$alfabeto = 'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789'
$bytes = New-Object byte[] 32
[System.Security.Cryptography.RandomNumberGenerator]::Create().GetBytes($bytes)
$password = -join ($bytes | ForEach-Object { $alfabeto[$_ % $alfabeto.Length] })

Write-Host "Genero la chiave di firma..." -ForegroundColor Cyan
& $keytool -genkeypair -v `
    -keystore $keystore `
    -alias $Alias `
    -keyalg RSA -keysize 4096 `
    -validity 10000 `
    -storetype PKCS12 `
    -dname "CN=Alessandro Nicolodi, O=Alessandro Nicolodi, C=IT" `
    -storepass $password -keypass $password | Out-Null

if ($LASTEXITCODE -ne 0 -or -not (Test-Path $keystore)) {
    Write-Host "ERRORE: keytool non e' riuscito a creare il keystore." -ForegroundColor Red
    exit 1
}

# Nei file .properties il backslash e' un carattere di escape: il percorso va
# scritto con le barre normali.
$percorso = $keystore -replace '\\', '/'

$flutter = @"
storeFile=$percorso
storePassword=$password
keyAlias=$Alias
keyPassword=$password
"@

$kotlin = @"
storeFile=$percorso
storePassword=$password
keyAlias=$Alias
keyPassword=$password
"@

$fileFlutter = Join-Path $Cartella 'key.properties'
$fileKotlin  = Join-Path $Cartella 'keystore.properties'
[System.IO.File]::WriteAllText($fileFlutter, $flutter, (New-Object System.Text.UTF8Encoding($false)))
[System.IO.File]::WriteAllText($fileKotlin,  $kotlin,  (New-Object System.Text.UTF8Encoding($false)))

# Impronta del certificato: serve per registrare il package name presso Google
# e per il controllo che fa tools\new-release.ps1.
$fingerprint = (& $keytool -list -v -keystore $keystore -alias $Alias -storepass $password |
    Select-String 'SHA256:' | Select-Object -First 1).ToString().Trim()

Write-Host ""
Write-Host "Fatto." -ForegroundColor Green
Write-Host "  keystore    : $keystore"
Write-Host "  alias       : $Alias"
Write-Host "  credenziali : $fileFlutter"
Write-Host "                $fileKotlin"
Write-Host "  $fingerprint"
Write-Host ""
Write-Host "La password sta solo dentro quei due file: non viene mostrata qui." -ForegroundColor Yellow
Write-Host "Fai subito una copia dell'intera cartella $Cartella in due posti" -ForegroundColor Yellow
Write-Host "diversi (per esempio un disco esterno e un gestore di password)." -ForegroundColor Yellow
Write-Host "Perso il keystore, le app gia' installate non si aggiornano piu'." -ForegroundColor Yellow
