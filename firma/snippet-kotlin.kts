// ---------------------------------------------------------------------------
// FIRMA DI RELEASE - progetti Kotlin/Android
// File: app/build.gradle.kts
// ---------------------------------------------------------------------------

// 1. In cima al file, prima di plugins { }:
import java.util.Properties

// 2. Subito dopo il blocco plugins { }:
val firma = Properties().apply {
    val file = rootProject.file("keystore.properties")
    if (file.exists()) file.inputStream().use { load(it) }
}
val haFirma = firma.getProperty("storeFile") != null

// 3. Dentro android { }, accanto a defaultConfig { }:
    signingConfigs {
        if (haFirma) {
            create("release") {
                storeFile = file(firma.getProperty("storeFile"))
                storePassword = firma.getProperty("storePassword")
                keyAlias = firma.getProperty("keyAlias")
                keyPassword = firma.getProperty("keyPassword")
            }
        }
    }

    buildTypes {
        release {
            if (!haFirma) {
                throw GradleException(
                    "Manca keystore.properties: senza chiave di firma la " +
                    "release uscirebbe non firmata e non installabile."
                )
            }
            signingConfig = signingConfigs.getByName("release")
            // ... il resto del blocco release resta com'e'
        }
    }
