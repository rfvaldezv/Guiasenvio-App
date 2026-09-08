pluginManagement {
    val flutterSdkPath =
        run {
            val properties = java.util.Properties()
            file("local.properties").inputStream().use { properties.load(it) }
            val flutterSdkPath = properties.getProperty("flutter.sdk")
            require(flutterSdkPath != null) { "flutter.sdk not set in local.properties" }
            flutterSdkPath
        }

    includeBuild("$flutterSdkPath/packages/flutter_tools/gradle")

    repositories {
        google()
        mavenCentral()
        gradlePluginPortal()
    }
}

plugins {
    id("dev.flutter.flutter-plugin-loader") version "1.0.0"
    // Bajado de 9.0.1 a 8.13.0 (2026-09-03): AGP 9.0 dejó de aceptar
    // getDefaultProguardFile('proguard-android.txt'), que sigue usando
    // flutter_inappwebview_android 1.1.3 (la última versión estable
    // publicada, sin fix todavía — ver issues #2852/#2765 en su repo de
    // GitHub, abiertos y sin resolver). AGP 8.13.0 sí soporta compileSdk 36
    // (hasta API 36.1) — cumple el requisito de Play Store sin depender de
    // que ese plugin se actualice. Si más adelante flutter_inappwebview
    // saca una versión compatible con AGP 9, se puede volver a subir.
    id("com.android.application") version "8.13.0" apply false
    id("org.jetbrains.kotlin.android") version "2.3.20" apply false
}

include(":app")
