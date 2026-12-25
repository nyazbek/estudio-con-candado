param($exe) . "$PSScriptRoot\ui.ps1"
$d="$env:TEMP\estudio-pruebas\ctfalso"; New-Item -ItemType Directory -Force $d|Out-Null; Copy-Item "$env:TEMP\estudio-pruebas\falso.exe" $d -Force; Remove-Item "$d\*.txt"
$ct="$d\falso.exe"; $h=New-Home ('falso-'+(Get-Date -f HHmmss)) $ct 'X' 0.02 60
try{
New-Item "$d\falla.txt" -ItemType File|Out-Null
Start-App $h; Type-In TextoTarea 'Uno'; Click Principal
Check 'si no se activa, avisa y no arranca' (Wait-That {(Text Error) -like '*falla simulada*' -and (Text Titulo) -like '*terminar?'})
Remove-Item "$d\falla.txt"; Click Principal
Check 'segundo intento arranca' (Wait-That {(Text Titulo) -eq '0 de 1 tarea'})
$clave=[IO.File]::ReadAllText("$d\on.txt"); $g=[IO.File]::ReadAllText("$h\emergencia\abrir.ps1")
Check 'la clave de emergencia no queda a la vista' (-not $g.Contains($clave) -and -not (Test-Path "$h\emergencia\clave.txt"))
$q=[Diagnostics.Stopwatch]::StartNew(); $sal='' | cmd /c "$h\emergencia\Abrir candado.cmd" | Out-String; $seg=$q.Elapsed.TotalSeconds
Check "la emergencia abre el candado sin Estudio, y tarda ($([math]::Round($seg,1)) s de 6 pedidos)" ($sal.Contains($clave) -and -not (Test-Path "$d\on.txt") -and $seg -ge 5.5)
[IO.File]::WriteAllText("$d\on.txt",$clave)
$nota=(Get-ChildItem "$h\vault\Estudio\Ses*").FullName; [IO.File]::AppendAllText($nota,"`nmi comentario`n")
$j=[IO.File]::ReadAllText("$h\config.json") -replace '"EsperaMin":\s*60','"EsperaMin": 0'; [IO.File]::WriteAllText("$h\config.json",$j)
$p.Kill();$p.WaitForExit(); [IO.File]::WriteAllText("$h\sesion.json",'{roto')
Start-App $h
Check 'sesion.json roto: recupera de la copia' (Wait-That {(Text Titulo) -eq '0 de 1 tarea'})
Check 'cambiar config no acorta la espera' (Wait-That {(Text Secundario) -like '*esperar 60 min*'})
New-Item "$d\falla.txt" -ItemType File|Out-Null
$null=Wait-That {FindName 'Uno'}; Toggle 'Uno'; Click Principal
Check 'si no abre, avisa y conserva la sesion' (Wait-That {(Text Error) -like '*falla simulada*'})
Remove-Item "$d\falla.txt"; Click Principal
Check 'completar abre el candado' (Wait-That {(Text Titulo) -eq 'Sesión completada' -and -not (Test-Path "$d\on.txt")})
$n=[IO.File]::ReadAllText($nota); Check 'la nota respeta lo escrito a mano' ($n -like '*mi comentario*' -and $n -like '*`[x`] Uno*' -and $n -like '*completada*')
}finally{ if($p -and -not $p.HasExited){$p.Kill()}; "ok $ok, mal $mal" }
