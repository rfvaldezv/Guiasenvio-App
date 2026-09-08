import java.io.FileInputStream
import java.util.Properties

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

// Firma de release real — key.properties NO se versiona (ver .gitignore);
// si no existe (p. ej. un checkout limpio antes de generar el keystore),
// cae de vuelta a la firma de debug para que `flutter run`/`flutter build
// --debug` sigan funcionando sin tronar, pero `flutter build appbundle`/
// `--release` en esa máquina no producirá un AAB válido para subir a Play
// Store hasta que exista el keystore real — ver preparar_android.ps1 en la
// raíz del proyecto.
val keystorePropertiesFile = rootProject.file("key.properties")
val keystoreProperties = Properties()
val tieneKeystoreReal = keystorePropertiesFile.exists()
if (tieneKeystoreReal) {
    keystoreProperties.load(FileInputStream(keystorePropertiesFile))
}

android {
    // Permanente una vez publicado en Play Store — no se puede cambiar después.
    namespace = "com.guiasenvio.app"
    // Play Store exige apuntar a Android 16 (API 36) para apps/actualizaciones
    // nuevas desde el 31 de agosto de 2026 — fijado explícito en vez de
    // depender de flutter.compileSdkVersion/targetSdkVersion (que varían
    // según la versión de Flutter instalada). Requiere tener "Android SDK
    // Platform 36" instalado (Android Studio → SDK Manager) en esta máquina.
    compileSdk = 36
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        applicationId = "com.guiasenvio.app"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = flutter.minSdkVersion
        targetSdk = 36
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    signingConfigs {
        if (tieneKeystoreReal) {
            create("release") {
                keyAlias = keystoreProperties["keyAlias"] as String
                keyPassword = keystoreProperties["keyPassword"] as String
                storeFile = file(keystoreProperties["storeFile"] as String)
                storePassword = keystoreProperties["storePassword"] as String
            }
        }
    }

    buildTypes {
        release {
            // Usa la firma real de subida en cuanto exista key.properties
            // (ver generar_keystore_release.ps1); mientras tanto cae a la de
            // debug para no romper `flutter run --release` en una máquina
            // que todavía no generó el keystore.
            signingConfig = if (tieneKeystoreReal) signingConfigs.getByName("release") else signingConfigs.getByName("debug")
        }
    }
}

kotlin {
    compilerOptions {
        jvmTarget = org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17
    }
}

flutter {
    source = "../.."
}
