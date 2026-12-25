param($exe) . "$PSScriptRoot\ui.ps1"
$d="$env:TEMP\estudio-pruebas\ctfalso"; New-Item -ItemType Directory -Force $d|Out-Null; Copy-Item "$env:TEMP\estudio-pruebas\falso.exe" $d -Force; Remove-Item "$d\*.txt"
$ct="$d\falso.exe"; $h=New-Home ('falso-'+(Get-Date -f HHmmss)) $ct 'X' 0.02 60
try{
New-Item "$d\falla.txt" -ItemType File|Out-Null
Start-App $h; Type-In TextoTarea 'Uno'; Click Principal
Check 'si no se activa, avisa y no arranca' (Wait-That {(Text Error) -like '*falla simulada*' -and (Text Titulo) -like '*terminar?'})
Remove-Item "$d\falla.txt"; Click Principal
Check 'segundo intento arranca' (Wait-That {(Text Titulo) -eq '0 de 1 tarea'})
$lin=[IO.File]::ReadAllLines("$h\emergencia\clave.txt") | ?{$_ -match '^(\d+) = (.)$'} | %{[pscustomobject]@{n=[int]$_.Split(' ')[0];c=$_[-1]}} | sort n
Check 'la clave de emergencia rearmada es la del candado' ((-join $lin.c) -ceq [IO.File]::ReadAllText("$d\on.txt"))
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
