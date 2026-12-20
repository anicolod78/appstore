# Firma di release delle app

Stato al 20 dicembre 2026. I progetti sono clonati in `D:\ITN\GITHUB`.

## Com'è messa ogni app

| App | Progetto locale | Chiave | Stato |
|---|---|---|---|
| Take Measure | `FLUTTER\takemeasure` | condivisa | sistemata |
| Doc Organizer | `FLUTTER\doc_organizer` | condivisa | sistemata |
| Ricette mediche | `FLUTTER\medical_reciepes` | condivisa | sistemata |
| La mia libreria | `FLUTTER\mylibrary` | condivisa | sistemata |
| Timeline Gallery | `photogallery` | condivisa | sistemata |
| SleepNoise | `FLUTTER\sleepnoise` | `sleepnoise-upload.jks` | tolto il ripiego su debug |
| Risultati clinici | `FLUTTER\clinical_results` | `clinical_results-release.jks` | era già a posto |
| Launcher Facile | `launcherFacile` | `launcher-facile.jks` | era già a posto |
| Lista spesa | `FLUTTER\mylist` | condivisa | sistemata |
| Armadietto | `FLUTTER\mypharmacy` | condivisa | sistemata |

Le sette app marcate "condivisa" firmavano la release con la chiave di debug,
o non firmavano affatto. Ora usano tutte `anicolod78-apps.jks`.

## Le quattro chiavi

| Chiave | Firma | SHA-256 del certificato |
|---|---|---|
| `anicolod78-apps.jks` (alias `apps`) | le sette app sopra | `1d0744e1…600f77` |
| `clinical_results-release.jks` (alias `release`) | Risultati clinici | `96d8d47a…88901f` |
| `sleepnoise-upload.jks` (alias `upload`) | SleepNoise | `55644930…c554e14` |
| `launcher-facile.jks` (alias `launcher-facile`) | Launcher Facile | `f0dc6c61…808591` |

Le impronte complete sono in `apps\<package>\app.json`, campo
`signingCertSha256`: `tools\new-release.ps1` le confronta a ogni rilascio e si
ferma se l'APK arriva firmato con un'altra chiave.

## Cosa è stato cambiato nei progetti

**Progetti Flutter** (`android\app\build.gradle.kts`):

- aggiunto `import java.util.Properties` e la lettura di `android\key.properties`;
- aggiunto il blocco `signingConfigs` che crea la configurazione `release`;
- il blocco `release` ora si ferma con `GradleException` se le credenziali
  mancano, invece di ripiegare sulla chiave di debug.

È lo stesso schema che era già in `clinical_results`.

**Timeline Gallery** (`app\build.gradle.kts`): non aveva alcuna configurazione
di firma, quindi la release usciva non firmata. Ora legge `keystore.properties`
dalla radice del progetto, con lo stesso controllo bloccante. Aggiunte anche le
esclusioni `keystore.properties`, `*.jks` e `*.keystore` al `.gitignore`, che
non c'erano.

**SleepNoise**: tolto solo il ripiego silenzioso sulla firma di debug.

**Lista spesa** e **Armadietto**: stessa patch dei progetti Flutter. Armadietto
non è un repository git, quindi le modifiche non sono versionate da nessuna
parte: vale la pena inizializzarlo.

**Launcher Facile**: nessuna modifica, era già corretto.

I file di credenziali sono stati copiati nei progetti. Git li ignora in tutti i
casi: verificato.

## Backup

La cartella di backup su `D:` contiene tutte e quattro le chiavi **e** le
password delle tre per singola app, in `per-app\`. Senza quelle password i
rispettivi `.jks` sarebbero inutilizzabili.

> L'archivio cifrato è stato rifatto dopo l'aggiunta di `launcher-facile.jks`
> e della cartella `per-app\`, e verificato riaprendolo con la password. Resta
> da portarne una copia fuori dal PC: un backup che sta solo sullo stesso
> computer non protegge dal guasto del computer.

## Prima di distribuire un'app già installata

`launcherFacile` è a `versionCode 4` e `sleepnoise` e `clinical_results` hanno
una chiave da agosto: se quelle versioni girano già su qualche telefono, l'APK
nuovo le aggiorna solo se firmato con la stessa chiave. Per le cinque app
passate alla chiave condivisa, qualunque copia installata firmata con la chiave
di debug andrà disinstallata e reinstallata.

Per controllare con cosa è firmato quello che gira ora:

```powershell
adb shell pm path it.launcherfacile
```

poi estrai l'APK e confronta il certificato:

```powershell
& "$env:LOCALAPPDATA\Android\Sdk\build-tools\36.0.0\apksigner.bat" verify --print-certs .\base.apk
```

## Dopo la prima build firmata

Registra i package name nel Play Console, sezione *Android developer
verification*, caricando per ciascuno l'APK firmato con la chiave che gli
corrisponde.
