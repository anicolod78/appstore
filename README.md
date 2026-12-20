# Store personale di app Android

Un piccolo "app store" per distribuire le proprie app ad amici e familiari,
senza passare dal Google Play Store.

- **Le schede e l'elenco** stanno su GitHub Pages (sito statico, gratis).
- **Gli APK** stanno nelle GitHub Releases: fino a 2 GB per file, serviti da CDN,
  e non appesantiscono il repository.
- **Gli aggiornamenti** arrivano ai telefoni tramite Obtainium, che controlla da
  solo se c’è una versione nuova.

```
apps/<package.name>/app.json   metadati e storico versioni di un'app
apps/<package.name>/icon.svg   icona (va bene anche icon.png)
site/style.css                 aspetto del sito
tools/build-site.js            genera docs/ a partire da apps/
tools/new-release.ps1          pubblica una nuova versione
docs/                          sito generato (non va committato)
```

---

## 1. Setup iniziale (una volta sola)

1. Crea un repository su GitHub, per esempio `mio-store`, e carica questi file.
2. Apri `store.config.json` e sostituisci i segnaposto:

   ```json
   {
     "storeName": "Le app di Alessandro",
     "repo": "anicolod78/appstore",
     "siteUrl": "https://anicolod78.github.io/appstore"
   }
   ```

3. Su GitHub: **Settings &rarr; Pages &rarr; Source: GitHub Actions**.
   (Non "Deploy from a branch": il sito lo costruisce la action.)
4. Fai push su `main`. Dopo circa un minuto il sito è online.

Strumenti utili in locale:

```powershell
winget install GitHub.cli
```

Node e Android SDK build-tools li hai già.

---

## 2. Aggiungere un'app

Crea la cartella `apps/<package.name>/` con dentro `icon.svg` e un `app.json`:

```json
{
  "packageName": "it.photogallery",
  "name": "Mia App",
  "summary": "Una riga che spiega a cosa serve.",
  "description": "Testo più lungo.\n\n- Anche elenchi puntati\n- Una riga per voce",
  "category": "Utilità",
  "author": "Tuo Nome",
  "sourceUrl": "",
  "icon": "icon.svg",
  "screenshots": [],
  "minSdk": 26,
  "permissions": ["INTERNET"],
  "releases": []
}
```

`releases` lo riempie lo script di rilascio: non serve scriverlo a mano.
Per gli screenshot, metti i PNG nella cartella dell'app ed elencali in
`"screenshots": ["1.png", "2.png"]`.

---

## 3. Pubblicare un aggiornamento

Compila e firma l'APK come fai di solito, poi:

```powershell
.\tools\new-release.ps1 -App it.photogallery -Apk .\app\build\outputs\apk\release\app-release.apk -Changelog "- Sistemato il crash all'avvio"
```

Lo script fa tutto il resto:

1. legge `versionCode`, `versionName` e `minSdk` direttamente dall'APK con `aapt2`;
2. **verifica che la chiave di firma sia la stessa delle versioni precedenti** e si
   ferma se non lo è (altrimenti l'aggiornamento fallirebbe sui telefoni);
3. controlla che il `versionCode` sia maggiore del precedente;
4. calcola SHA-256 e dimensione;
5. crea la GitHub Release e carica l'APK;
6. aggiorna `app.json`, rigenera il sito, fa commit e push.

Opzioni utili: `-Changelog .\note.txt` per leggere le note da file,
`-SkipUpload` se preferisci caricare l'APK a mano, `-NoPush` per fermarti
prima del push.

Per rigenerare solo il sito e guardarlo in locale:

```powershell
node tools/build-site.js
```

Poi apri `docs/index.html` nel browser.

---

## 4. Come fanno a installarle gli altri

**Prima volta.** Apri il link del sito dal telefono, scarica l'APK dalla scheda
dell'app e conferma "Installa app sconosciute" quando Android lo chiede.
Al primo avvio Play Protect mostra un avviso: è normale per le app installate
fuori dal Play Store.

**Aggiornamenti automatici.** Installa [Obtainium](https://github.com/ImranR98/Obtainium),
premi *Aggiungi app* e incolla l'indirizzo della scheda dell'app, per esempio:

```
https://anicolod78.github.io/appstore/app/it.photogallery/
```

Obtainium controllerà la pagina e avviserà a ogni nuova versione. In alternativa
si può' incollare l'indirizzo del repository GitHub e filtrare gli asset per nome
dell'app, se preferisci un'unica voce per tutto lo store.

---

## 5. Firma delle app

Le istruzioni per la chiave di firma e le patch da applicare ai progetti stanno
in [firma/README.md](firma/README.md). Il keystore condiviso è già stato creato
nella cartella `keystores` del tuo profilo utente.

---

## 6. Le tre regole da non violare mai

1. **Il keystore è insostituibile.** Backup del file `.jks` e delle password in
   due posti diversi. Se lo perdi non puoi più aggiornare le app già installate
   **e** non puoi più registrare i package name presso Google.
2. **`versionCode` sempre crescente.** Android rifiuta i downgrade.
3. **Il package name non si cambia.** Cambiarlo significa, per il telefono, una
   app completamente diversa.

---

## 7. Promemoria: verifica sviluppatori Android

Dal 2027 Google estenderà a livello globale la verifica degli sviluppatori: sui
dispositivi Android certificati si potranno installare solo app il cui *package
name* risulti registrato da uno sviluppatore verificato, **da qualunque canale
arrivino** (questo store incluso).

Il percorso, con un account Play Console già verificato, è:

1. verifica d'identità completata (fatto);
2. registrare i package name dalla sezione *Android developer verification* del
   Play Console, caricando l'APK firmato con la propria chiave;
3. distribuire gli APK da dove si vuole.

Il closed test con 12 tester per 14 giorni **non c'entra**: serve solo per
pubblicare un'app in produzione sul Play Store, non per registrare i package name
né per distribuire fuori da Play.

Riferimenti: [guida ufficiale](https://developer.android.com/developer-verification/guides)
e [FAQ](https://developer.android.com/developer-verification/guides/faq).
