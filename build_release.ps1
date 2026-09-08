<#
.SINOPSIS
  Compila Guiasenvio_App en modo release apuntando a la Api de PRODUCCIÓN
  (api.guiasenvio.com) -- sin esto, el build usa por default
  http://10.0.2.2:5145/api (el alias del emulador para tu PC local), que no
  sirve en un teléfono físico ni en Play Store ("no se pudo conectar al
  servidor").

  Uso, desde la raíz de Guiasenvio_App:
    powershell -ExecutionPolicy Bypass -File build_release.ps1 apk         # para probar en un teléfono
    powershell -ExecutionPolicy Bypass -File build_release.ps1 appbundle   # .aab para subir a Play Store
    powershell -ExecutionPolicy Bypass -File build_release.ps1 ambos       # los dos
#>

param(
    [Parameter(Position = 0)]
    [ValidateSet("apk", "appbundle", "ambos")]
    [string]$objetivo = "ambos"
)

$ErrorActionPreference = "Stop"

# Openpay (pago con tarjeta) -- cuenta de SANDBOX del cliente, registrada
# 2026-09-03 (Merchant Id mq0otr0gyy91gzdvhnnx). Solo la llave PÚBLICA va
# aquí (es segura de exponer del lado del cliente, ver AppConfig); la llave
# PRIVADA nunca sale del backend (appsettings). OPENPAY_SANDBOX no se manda
# explícito porque su default (true) ya coincide con ModoPrueba=true del
# backend -- cuando el cliente comparta llaves de PRODUCCIÓN de Openpay, hay
# que cambiar estos dos valores Y agregar --dart-define=OPENPAY_SANDBOX=false.
$apiBaseUrl = "https://api.guiasenvio.com/api"
$openpayMerchantId = "mq0otr0gyy91gzdvhnnx"
$openpayLlavePublica = "pk_3e0cf60e66a847fdae7b7b16c3af8847"

Write-Host "Compilando contra: $apiBaseUrl" -ForegroundColor Cyan
Write-Host ""

if ($objetivo -eq "apk" -or $objetivo -eq "ambos") {
    Write-Host "=== flutter build apk --release ===" -ForegroundColor Cyan
    flutter build apk --release `
        --dart-define=API_BASE_URL=$apiBaseUrl `
        --dart-define=OPENPAY_MERCHANT_ID=$openpayMerchantId `
        --dart-define=OPENPAY_LLAVE_PUBLICA=$openpayLlavePublica
    if ($LASTEXITCODE -ne 0) { exit 1 }
    Write-Host "APK: build\app\outputs\flutter-apk\app-release.apk" -ForegroundColor Green
    Write-Host ""
}

if ($objetivo -eq "appbundle" -or $objetivo -eq "ambos") {
    Write-Host "=== flutter build appbundle --release ===" -ForegroundColor Cyan
    flutter build appbundle --release `
        --dart-define=API_BASE_URL=$apiBaseUrl `
        --dart-define=OPENPAY_MERCHANT_ID=$openpayMerchantId `
        --dart-define=OPENPAY_LLAVE_PUBLICA=$openpayLlavePublica
    if ($LASTEXITCODE -ne 0) { exit 1 }
    Write-Host "AAB (para Play Store): build\app\outputs\bundle\release\app-release.aab" -ForegroundColor Green
}
