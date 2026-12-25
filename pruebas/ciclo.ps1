param($exe) . "$PSScriptRoot\ui.ps1"
$d="$env:TEMP\estudio-pruebas\ctciclo-$(Get-Date -f HHmmss)"; New-Item -ItemType Directory $d|Out-Null; Copy-Item "$env:TEMP\estudio-pruebas\falso.exe" $d; $ct="$d\falso.exe"; $b="X"
$h=New-Home ("ciclo-"+(Get-Date -f HHmmss)) $ct $b 0.15 0.08
try{
Start-App $h
Type-In TextoTarea 'Verificar traza'; Click AgregarTarea; Type-In TextoTarea 'Leer sección 3'; Click AgregarTarea
Click Principal
Check 'empieza en gracia' (Wait-That {(Text Detalle) -like 'Período*'})
Check 'bloque activo' ((Status $ct $b) -eq 'Enabled')
Check 'no deja terminar con tareas pendientes' (-not (Find Principal).Current.IsEnabled)
Click Secundario
Check 'gracia desbloquea y conserva tareas' (Wait-That {(Text Titulo) -like '*terminar?' -and (FindName 'Quitar Verificar traza')})
Check 'bloque abierto' ((Status $ct $b) -eq 'Disabled')
Click Principal; $null=Wait-That {(Text Detalle) -like 'Período*'}
Type-In TextoIdea 'Buscar paper de Hull'; Click AgregarIdea; $null=Wait-That {(Text UltimaIdea) -like 'Guardado*'}
$null=$p.CloseMainWindow(); Start-Sleep 1
Check 'cerrar la ventana no sale' (-not $p.HasExited)
$p.Kill(); $p.WaitForExit()
Check 'matar el programa no abre el bloque' ((Status $ct $b) -eq 'Enabled')
Check 'con sesion en curso queda para abrirse al reiniciar' ((Arranque $h) -eq "`"$exe`"")
Rename-Item $ct 'aun-no.exe'; Start-App $h; Start-Sleep 2; Rename-Item "$d\aun-no.exe" 'falso.exe'
Check 'espera a Cold Turkey si tarda en responder' ((Wait-That {(Text Detalle) -notlike 'Hablando*'} 12) -and (Text Error) -eq '')
Check 'retoma la sesion y vence la gracia' (Wait-That {(Text Secundario) -like 'Salir sin terminar (esperar*'} 20)
Click Secundario
Check 'pide espera' (Wait-That {(Text Detalle) -like 'Podés salir en*'})
Check 'cumple la espera' (Wait-That {(Text Detalle) -like 'Ya cumpliste*'} 15)
Check 'sigue bloqueado hasta confirmar' ((Status $ct $b) -eq 'Enabled')
Click Secundario
Check 'sale tras la espera' (Wait-That {(Text Titulo) -eq 'Sesión interrumpida'})
Check 'sin sesion ya no se abre al reiniciar' (-not (Arranque $h))
Check 'bloque abierto al final' ((Status $ct $b) -eq 'Disabled')
$null=$p.CloseMainWindow(); Check 'sin sesion la ventana cierra' ($p.WaitForExit(5000))
Get-ChildItem "$h\vault" -Recurse -File | %{"--- $($_.Name)"; [IO.File]::ReadAllText($_.FullName)}
}finally{ if($p -and -not $p.HasExited){$p.Kill()}; "estado final del bloque: $(Status $ct $b)"; "ok $ok, mal $mal" }
