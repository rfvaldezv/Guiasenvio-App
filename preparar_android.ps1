<#
.SINOPSIS
  Deja Guiasenvio_App lista para el primer build de Android real:
  1) Mueve el paquete Kotlin de com.example.guias_envio_app -> com.guiasenvio.app
     (el build.gradle.kts ya se actualizó aparte con el mismo applicationId).
  2) Genera un keystore de subida REAL (release) si todavía no existe uno,
     y escribe key.properties para que build.gradle.kts lo firme con él.

  Correr UNA SOLA VEZ, desde la raíz de Guiasenvio_App:
    powershell -ExecutionPolicy Bypass -File preparar_android.ps1

  Es seguro volver a correrlo: si el paquete ya se movió o el keystore ya
  existe, se salta ese paso y avisa.
#>

$ErrorActionPreference = "Stop"
$raiz = Get-Location

Write-Host "=== 1) Renombrando paquete Kotlin (com.example.guias_envio_app -> com.guiasenvio.app) ===" -ForegroundColor Cyan

$origenKt = "android\app\src\main\kotlin\com\example\guias_envio_app\MainActivity.kt"
$destinoDir = "android\app\src\main\kotlin\com\guiasenvio\app"
$destinoKt = "$destinoDir\MainActivity.kt"

if (Test-Path $destinoKt) {
    Write-Host "Ya existe $destinoKt -- este paso ya se hizo antes, se salta." -ForegroundColor Yellow
} elseif (-not (Test-Path $origenKt)) {
    Write-Host "ADVERTENCIA: no se encontró $origenKt -- revisa a mano si el paquete ya se movió o el proyecto cambió de estructura." -ForegroundColor Yellow
} else {
    New-Item -ItemType Directory -Force -Path $destinoDir | Out-Null
    $contenido = Get-Content $origenKt -Raw
    $contenidoNuevo = $contenido -replace "package\s+com\.example\.guias_envio_app", "package com.guiasenvio.app"
    Set-Content -Path $destinoKt -Value $contenidoNuevo -NoNewline
    Remove-Item $origenKt

    # Limpia las carpetas viejas "example/guias_envio_app" si quedaron vacías.
    $carpetaVieja = "android\app\src\main\kotlin\com\example\guias_envio_app"
    if ((Test-Path $carpetaVieja) -and ((Get-ChildItem $carpetaVieja -Force | Measure-Object).Count -eq 0)) {
        Remove-Item $carpetaVieja -Force
    }
    $carpetaExample = "android\app\src\main\kotlin\com\example"
    if ((Test-Path $carpetaExample) -and ((Get-ChildItem $carpetaExample -Force | Measure-Object).Count -eq 0)) {
        Remove-Item $carpetaExample -Force
    }

    Write-Host "Movido: $destinoKt (package actualizado adentro del archivo)." -ForegroundColor Green
}

Write-Host ""
Write-Host "=== 2) Keystore de release (firma real de subida) ===" -ForegroundColor Cyan

$keystorePath = "android\app\upload-keystore.jks"
$keyPropertiesPath = "key.properties"

if (Test-Path $keyPropertiesPath) {
    Write-Host "Ya existe key.properties -- este paso ya se hizo antes, se salta." -ForegroundColor Yellow
    Write-Host "(Si perdiste el keystore o las contraseñas, borra key.properties y $keystorePath y vuelve a correr este script para generar uno NUEVO -- pero ojo: si ya subiste una versión a Play Store firmada con el keystore viejo, uno nuevo NO sirve para actualizarla; Play Store exige la MISMA firma en cada actualización.)" -ForegroundColor Yellow
} else {
    # keytool casi nunca está en el PATH en Windows -- viene con el JDK que
    # trae empaquetado Android Studio (JBR), no con un JDK "del sistema". Se
    # busca primero en el PATH y, si no aparece, en las rutas típicas donde
    # Android Studio lo instala.
    $keytoolCmd = Get-Command keytool -ErrorAction SilentlyContinue
    $keytoolExe = $null
    if ($keytoolCmd) {
        $keytoolExe = $keytoolCmd.Source
    } else {
        $candidatos = @(
            "$env:ProgramFiles\Android\Android Studio\jbr\bin\keytool.exe",
            "${env:ProgramFiles(x86)}\Android\Android Studio\jbr\bin\keytool.exe",
            "$env:LOCALAPPDATA\Android Studio\jbr\bin\keytool.exe",
            "$env:ProgramFiles\Android\Android Studio\jre\bin\keytool.exe",
            "$env:JAVA_HOME\bin\keytool.exe"
        )
        foreach ($candidato in $candidatos) {
            if ($candidato -and (Test-Path $candidato)) {
                $keytoolExe = $candidato
                break
            }
        }
    }

    if (-not $keytoolExe) {
        Write-Host "ERROR: no se encontró 'keytool' ni en el PATH ni en las rutas típicas de Android Studio." -ForegroundColor Red
        Write-Host "Busca a mano: abre Android Studio, ve a File > Settings > Build Tools > Gradle, y ahí dice la ruta del 'Gradle JDK' -- keytool.exe está en <esa ruta>\bin\keytool.exe. Vuelve a correr este script después de confirmar esa ruta (o dime cuál es y la agrego)." -ForegroundColor Yellow
        exit 1
    }
    Write-Host "keytool encontrado en: $keytoolExe" -ForegroundColor Green

    Write-Host "Vas a crear el keystore de subida REAL para Play Store. Guarda estas contraseñas en un lugar seguro (gestor de contraseñas) -- si las pierdes junto con el archivo .jks, Google NO puede recuperarlas ni regenerarlas, y perderías la capacidad de publicar actualizaciones a esta misma app." -ForegroundColor Yellow
    Write-Host ""

    $storePassword = Read-Host "Contraseña del keystore (mínimo 6 caracteres)" -AsSecureString
    $storePasswordConfirm = Read-Host "Repite la contraseña del keystore" -AsSecureString
    $bstr1 = [System.Runtime.InteropServices.Marshal]::SecureStringToBSTR($storePassword)
    $bstr2 = [System.Runtime.InteropServices.Marshal]::SecureStringToBSTR($storePasswordConfirm)
    $plain1 = [System.Runtime.InteropServices.Marshal]::PtrToStringAuto($bstr1)
    $plain2 = [System.Runtime.InteropServices.Marshal]::PtrToStringAuto($bstr2)
    if ($plain1 -ne $plain2) {
        Write-Host "Las contraseñas no coinciden. Vuelve a correr el script." -ForegroundColor Red
        exit 1
    }
    $storePasswordPlain = $plain1

    New-Item -ItemType Directory -Force -Path "android\app" | Out-Null

    & "$keytoolExe" -genkeypair -v `
        -keystore $keystorePath `
        -alias guiasenvio_upload `
        -keyalg RSA -keysize 2048 -validity 10000 `
        -storepass $storePasswordPlain -keypass $storePasswordPlain `
        -dname "CN=Guias de Envio, OU=GuiasEnvio, O=GuiasEnvio, L=Guadalajara, ST=Jalisco, C=MX"

    if ($LASTEXITCODE -ne 0) {
        Write-Host "ERROR: keytool terminó con error -- revisa el mensaje de arriba." -ForegroundColor Red
        exit 1
    }

    $propiedades = @"
storePassword=$storePasswordPlain
keyPassword=$storePasswordPlain
keyAlias=guiasenvio_upload
storeFile=app/upload-keystore.jks
"@
    Set-Content -Path $keyPropertiesPath -Value $propiedades -NoNewline

    Write-Host "Keystore creado en $keystorePath y key.properties escrito en la raíz del proyecto." -ForegroundColor Green

    # Asegura que .gitignore excluya el keystore y key.properties -- NUNCA deben subirse a git.
    $gitignorePath = ".gitignore"
    $lineasProtegidas = @("key.properties", "*.jks", "*.keystore")
    if (-not (Test-Path $gitignorePath)) { New-Item -ItemType File -Path $gitignorePath | Out-Null }
    $gitignoreActual = Get-Content $gitignorePath -Raw -ErrorAction SilentlyContinue
    foreach ($linea in $lineasProtegidas) {
        if ($gitignoreActual -notmatch [regex]::Escape($linea)) {
            Add-Content -Path $gitignorePath -Value $linea
        }
    }
    Write-Host "Confirmado: key.properties, *.jks y *.keystore están en .gitignore (nunca se suben a git)." -ForegroundColor Green
}

Write-Host ""
Write-Host "=== Siguiente paso ===" -ForegroundColor Cyan
Write-Host "flutter clean"
Write-Host "flutter pub get"
Write-Host "flutter build appbundle --release"
Write-Host ""
Write-Host "Si el build sale bien, el .aab queda en build\app\outputs\bundle\release\app-release.aab -- ese es el archivo que se sube a Play Console (no el .apk)." -ForegroundColor Green
