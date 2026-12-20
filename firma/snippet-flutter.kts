// ---------------------------------------------------------------------------
// FIRMA DI RELEASE - progetti Flutter
// File: android/app/build.gradle.kts
// ---------------------------------------------------------------------------

// 1. In cima al file, prima di plugins { }:
import java.util.Properties

// 2. Subito dopo il blocco plugins { }:
val keystoreProperties = Properties()
val keystorePropertiesFile = rootProject.file("key.properties")
val hasReleaseSigning = keystorePropertiesFile.exists()
if (hasReleaseSigning) {
    keystorePropertiesFile.inputStream().use { keystoreProperties.load(it) }
}

// 3. Dentro android { }, accanto a defaultConfig { }:
    signingConfigs {
        if (hasReleaseSigning) {
            create("release") {
                keyAlias = keystoreProperties.getProperty("keyAlias")
                keyPassword = keystoreProperties.getProperty("keyPassword")
                storeFile = file(keystoreProperties.getProperty("storeFile"))
                storePassword = keystoreProperties.getProperty("storePassword")
            }
        }
    }

    buildTypes {
        release {
            // Nessun ripiego silenzioso sulla chiave di debug: un APK firmato
            // con una chiave diversa non puo' aggiornare quello installato.
            // Meglio che la build si fermi.
            if (!hasReleaseSigning) {
                throw GradleException(
                    "Manca android/key.properties: senza chiave di firma la " +
                    "release non sarebbe installabile in aggiornamento."
                )
            }
            signingConfig = signingConfigs.getByName("release")
        }
    }

// 4. ELIMINARE la riga preesistente:
//      signingConfig = signingConfigs.getByName("debug")
