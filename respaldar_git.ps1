# Respaldo en git de GuiasEnvio_App (local + GitHub)
# 1) Completa el .gitignore (firmas de release, variables de entorno, y excluye una copia
#    residual del backend .NET que quedo adentro de esta carpeta por una entrega anterior)
# 2) Inicializa el repo local si hace falta y comitea lo pendiente
# 3) Conecta el remoto de GitHub y sube (push)
# Seguro de volver a correr las veces que quieras.

$ErrorActionPreference = "Stop"
Set-Location $PSScriptRoot

if (-not (Get-Command git -ErrorAction SilentlyContinue)) {
    Write-Host "No se encontro 'git' en esta maquina. Instalalo desde https://git-scm.com/download/win y vuelve a correr este script." -ForegroundColor Red
    exit 1
}

$remoteUrl = "https://github.com/rfvaldezv/Guiasenvio-App.git"

$gitignoreContent = @'
.dart_tool/
.packages
build/
.flutter-plugins
.flutter-plugins-dependencies
*.iml
.idea/
.vscode/
android/local.properties
ios/Flutter/flutter_export_environment.sh

# Firmas de release (cuando existan)
android/key.properties
*.jks
*.keystore
*.p12

# Variables de entorno
.env

# Copia residual del backend .NET que quedo adentro de esta carpeta por una entrega anterior
# (el codigo real con su propio historial vive en Guiasenvio_API) - se excluye aqui para no
# duplicar codigo ni secretos (esa copia tambien trae su propio appsettings.Production.json)
src/
tests/
scripts/
GuiasEnvio.sln
bin/
obj/
'@

Set-Content -Path ".gitignore" -Value $gitignoreContent -Encoding UTF8
Write-Host "Escrito .gitignore" -ForegroundColor Cyan

if (-not (Test-Path ".git")) {
    git init
} else {
    Write-Host "Ya existe un repositorio git aqui, se omite 'git init'." -ForegroundColor Yellow
}

$userName = git config user.name
$userEmail = git config user.email
if (-not $userName -or -not $userEmail) {
    Write-Host ""
    Write-Host "Git todavia no tiene tu nombre/correo configurados en esta maquina." -ForegroundColor Yellow
    Write-Host "Corre esto una sola vez (con tus datos reales) y vuelve a ejecutar este script:" -ForegroundColor Yellow
    Write-Host '  git config --global user.name "Tu Nombre"'
    Write-Host '  git config --global user.email "tu-correo@ejemplo.com"'
    exit 1
}

git branch -M main

git add .
Write-Host ""
Write-Host "Archivos que se van a incluir en el respaldo (revisa que no aparezca src/, tests/, scripts/ ni ningun appsettings real):" -ForegroundColor Cyan
git status

$pendientes = git status --porcelain
if ($pendientes) {
    git commit -m "Respaldo de GuiasEnvio_App"
} else {
    Write-Host "No hay cambios nuevos que comitear (el ultimo respaldo ya tiene todo)." -ForegroundColor Yellow
}

$remotes = git remote
if ($remotes -contains "origin") {
    Write-Host "Ya existe un remoto 'origin' configurado, se omite 'git remote add'." -ForegroundColor Yellow
} else {
    git remote add origin $remoteUrl
    Write-Host "Remoto 'origin' conectado a $remoteUrl" -ForegroundColor Cyan
}

Write-Host ""
Write-Host "Subiendo a GitHub (la primera vez puede pedirte iniciar sesion en una ventana del navegador)..." -ForegroundColor Cyan
git push -u origin main

Write-Host ""
Write-Host "Listo. Respaldo local + en GitHub: https://github.com/rfvaldezv/Guiasenvio-App" -ForegroundColor Green
