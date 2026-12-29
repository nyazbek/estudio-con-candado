param($exe = "$PSScriptRoot\..\Estudio.exe")
# Prueba la ventana con un Cold Turkey simulado: no toca tus bloques, tu vault ni tu sesión.
$tmp = "$env:TEMP\estudio-pruebas"; New-Item -ItemType Directory -Force $tmp | Out-Null
$exe = (Resolve-Path $exe).Path
& "$env:WINDIR\Microsoft.NET\Framework64\v4.0.30319\csc.exe" /nologo /out:"$tmp\falso.exe" "$PSScriptRoot\coldturkey-falso.cs"
function Start-Suite($t) {
  Start-Process powershell -ArgumentList "-NoProfile -ExecutionPolicy Bypass -Command `"[Console]::OutputEncoding=[Text.Encoding]::UTF8; & '$PSScriptRoot\$t.ps1' '$exe'`"" -RedirectStandardOutput "$tmp\$t.log" -RedirectStandardError "$tmp\$t.err" -PassThru -WindowStyle Hidden
}
# atajo va sola: necesita el foco del teclado y las otras abren ventanas
Start-Suite atajo | Wait-Process -Timeout 60
'ciclo','fallas','sitios','widget' | ForEach-Object { Start-Suite $_ } | Wait-Process -Timeout 90
$suites = 'atajo','ciclo','fallas','sitios','widget'
foreach ($t in $suites) { "== $t"; Get-Content "$tmp\$t.log","$tmp\$t.err" -Encoding UTF8 | Where-Object { $_ -match '^(OK|MAL|ok )|Exception' } }
Remove-Item 'HKCU:\Software\Estudio-pruebas' -Recurse -ErrorAction SilentlyContinue
