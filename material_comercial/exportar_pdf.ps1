$dir  = "C:\Aplica\Guiasenvio_App\material_comercial"
$html = Join-Path $dir "presentacion_guiasenvio.html"
$pdf  = Join-Path $dir "GuiasEnvio_Presentacion.pdf"

$browsers = @(
  "$env:ProgramFiles\Google\Chrome\Application\chrome.exe",
  "${env:ProgramFiles(x86)}\Google\Chrome\Application\chrome.exe",
  "$env:ProgramFiles\Microsoft\Edge\Application\msedge.exe",
  "${env:ProgramFiles(x86)}\Microsoft\Edge\Application\msedge.exe"
)
$browser = $browsers | Where-Object { Test-Path $_ } | Select-Object -First 1

if (-not $browser) {
    Write-Host "No se encontró Chrome ni Edge." -ForegroundColor Red
    exit 1
}

$fileUrl = ([System.Uri]$html).AbsoluteUri
Write-Host "Usando: $browser" -ForegroundColor Yellow
& $browser --headless --disable-gpu --no-pdf-header-footer --print-to-pdf="$pdf" $fileUrl
Start-Sleep -Seconds 3

if (Test-Path $pdf) {
    Write-Host "PDF generado: $pdf" -ForegroundColor Green
} else {
    Write-Host "No se pudo generar el PDF." -ForegroundColor Red
}
