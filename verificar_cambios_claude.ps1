# ---------------------------------------------------------------------------
# Verifica que los archivos que Claude escribio en este proyecto sigan
# intactos en disco (que ningun editor abierto -Visual Studio, VS Code,
# Android Studio- los haya sobrescrito con una version vieja en memoria).
#
# Claude deja, en cada tanda de cambios:
#   _claude_cambios\manifiesto.json   -> ruta + huella SHA256 + fecha de cada archivo
#   _claude_cambios\respaldo\...      -> copia exacta de cada archivo que escribio
#
# Uso (desde la raiz del proyecto):
#   .\verificar_cambios_claude.ps1              # solo revisa y reporta
#   .\verificar_cambios_claude.ps1 -Restaurar   # repone los revertidos desde el respaldo
#   .\verificar_cambios_claude.ps1 -Aceptar     # tus ediciones a mano son las buenas: las toma como nueva base
#   .\verificar_cambios_claude.ps1 -Dias 7      # revisa cambios de los ultimos 7 dias (default 3)
#
# Recomendado antes de compilar:
#   .\verificar_cambios_claude.ps1 -Restaurar; flutter analyze
#   .\verificar_cambios_claude.ps1 -Restaurar; dotnet build
#
# -Restaurar NUNCA pierde nada: antes de reponer un archivo guarda la version
# que habia en disco en _claude_cambios\sobrescritos\<fecha-hora>\...
# IMPORTANTE: cierra la pestana de ese archivo en tu editor antes de restaurar,
# o el editor lo volvera a pisar al guardar.
# ---------------------------------------------------------------------------
param(
    [switch]$Restaurar,
    [switch]$Aceptar,
    [int]$Dias = 3
)

$ErrorActionPreference = "Stop"
Set-Location $PSScriptRoot

$carpeta = Join-Path $PSScriptRoot "_claude_cambios"
$manifiestoRuta = Join-Path $carpeta "manifiesto.json"
if (-not (Test-Path $manifiestoRuta)) {
    Write-Host "No hay manifiesto de cambios de Claude en este proyecto (nada que verificar)." -ForegroundColor Yellow
    exit 0
}

# En Windows PowerShell 5.1, ConvertFrom-Json entrega el arreglo JSON como UN
# solo objeto; pasarlo por ForEach-Object lo desenrolla en sus elementos.
$manifiesto = @(Get-Content $manifiestoRuta -Raw -Encoding UTF8 | ConvertFrom-Json | ForEach-Object { $_ })
$limite = (Get-Date).AddDays(-$Dias)
$sello = Get-Date -Format "yyyyMMdd-HHmmss"

$ok = 0; $revertidos = @(); $faltantes = @(); $aceptados = 0

foreach ($entrada in $manifiesto) {
    if ([datetime]$entrada.fecha -lt $limite) { continue }

    $ruta = Join-Path $PSScriptRoot $entrada.ruta
    $respaldo = Join-Path (Join-Path $carpeta "respaldo") $entrada.ruta

    if (-not (Test-Path $ruta)) {
        $faltantes += $entrada
        continue
    }

    $hashActual = (Get-FileHash $ruta -Algorithm SHA256).Hash
    if ($hashActual -eq $entrada.sha256) { $ok++; continue }

    if ($Aceptar) {
        $entrada.sha256 = $hashActual
        $entrada.fecha = (Get-Date).ToString("o")
        New-Item -ItemType Directory -Force -Path (Split-Path $respaldo) | Out-Null
        Copy-Item $ruta $respaldo -Force
        $aceptados++
        Write-Host "  ACEPTADO  $($entrada.ruta)" -ForegroundColor Cyan
        continue
    }

    $revertidos += $entrada
}

if ($Aceptar) {
    ConvertTo-Json -InputObject @($manifiesto) -Depth 3 | Set-Content $manifiestoRuta -Encoding UTF8
    Write-Host ""
    Write-Host "$aceptados archivo(s) tomados como nueva base; $ok ya coincidian." -ForegroundColor Green
    exit 0
}

foreach ($e in $revertidos) {
    Write-Host "  CAMBIADO  $($e.ruta)" -ForegroundColor Red
}
foreach ($e in $faltantes) {
    Write-Host "  FALTA     $($e.ruta)" -ForegroundColor Red
}

if ($revertidos.Count -eq 0 -and $faltantes.Count -eq 0) {
    Write-Host "OK: los $ok archivo(s) que escribio Claude estan intactos." -ForegroundColor Green
    exit 0
}

Write-Host ""
if (-not $Restaurar) {
    Write-Host "$($revertidos.Count + $faltantes.Count) archivo(s) no coinciden con lo que escribio Claude (y $ok si)." -ForegroundColor Yellow
    Write-Host "Si NO los editaste tu a proposito, cierra esas pestanas en el editor y corre:" -ForegroundColor Yellow
    Write-Host "    .\verificar_cambios_claude.ps1 -Restaurar" -ForegroundColor Yellow
    Write-Host "Si SI los editaste tu y tu version es la buena:  .\verificar_cambios_claude.ps1 -Aceptar" -ForegroundColor Yellow
    exit 1
}

foreach ($e in @($revertidos + $faltantes)) {
    $ruta = Join-Path $PSScriptRoot $e.ruta
    $respaldo = Join-Path (Join-Path $carpeta "respaldo") $e.ruta
    if (-not (Test-Path $respaldo)) {
        Write-Host "  SIN RESPALDO, no se pudo reponer: $($e.ruta)" -ForegroundColor Red
        continue
    }
    if (Test-Path $ruta) {
        $guardado = Join-Path (Join-Path (Join-Path $carpeta "sobrescritos") $sello) $e.ruta
        New-Item -ItemType Directory -Force -Path (Split-Path $guardado) | Out-Null
        Copy-Item $ruta $guardado -Force
    } else {
        New-Item -ItemType Directory -Force -Path (Split-Path $ruta) | Out-Null
    }
    Copy-Item $respaldo $ruta -Force
    Write-Host "  REPUESTO  $($e.ruta)" -ForegroundColor Green
}
Write-Host ""
Write-Host "Listo. La version que estaba en disco quedo guardada en _claude_cambios\sobrescritos\$sello" -ForegroundColor Green
Write-Host "Si un editor tenia abierto alguno de esos archivos, recargalo desde disco antes de seguir." -ForegroundColor Yellow
