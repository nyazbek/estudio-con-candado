param($exe) . "$PSScriptRoot\ui.ps1"
$d="$env:TEMP\estudio-pruebas\ctsitios-$(Get-Date -f HHmmss)"; New-Item -ItemType Directory $d|Out-Null; Copy-Item "$env:TEMP\estudio-pruebas\falso.exe" $d
$ct="$d\falso.exe"; $h=New-Home ('sitios-'+(Get-Date -f HHmmss)) $ct '' 1 60
function Lock($c){ $w.FindFirst($Scope::Descendants,(New-Object Windows.Automation.PropertyCondition($A::NameProperty,$c))) }
try{
Start-App $h; Type-In TextoTarea 'Leer'; Click AgregarTarea
Check 'hay sugerencias y ninguna elegida' ((FindName 'arxiv.org') -and (Text Permitido) -like 'Sin ninguno*')
Type-In TextoSitio 'cualquier cosa'; Click Principal
Check 'rechaza lo que no es un sitio' (Wait-That {(Text Error) -like '*no parece un sitio*'})
Type-In TextoSitio 'https://www.NLab.org/nlab/show/HomePage/'; Click AgregarSitio
Toggle 'overleaf.com'; Toggle 'arxiv.org'; Toggle 'overleaf.com'
Type-In TextoTarea 'Otra'; Click AgregarTarea
Click Principal
Check 'arranca con lo elegido' (Wait-That {(Text Permitido) -eq 'Permitido: nlab.org/nlab/show/HomePage, arxiv.org' -and (Text Detalle) -like 'Período*'})
$n='Estudio: arxiv.org, nlab.org/nlab/show/HomePage'
$log=[IO.File]::ReadAllLines("$d\log.txt")
$pc=$env:COMPUTERNAME.ToLower(); $esp=@("-add-block|$n") + ('*.*','localhost','localhost:*','[*]*',$pc,"${pc}:*" | %{"-add|$n|-web|$_"}) + ('nlab.org/nlab/show/HomePage','arxiv.org' | %{"-add|$n|-exception|$_"})
Check 'comandos correctos, con las direcciones locales' (($log[0..8] -join ';') -ceq ($esp -join ';'))
Click Secundario; $null=Wait-That {(Text Titulo) -like '*terminar?'}
Check 'la gracia conserva los sitios' ((FindName 'arxiv.org').GetCurrentPattern([Windows.Automation.TogglePattern]::Pattern).Current.ToggleState -eq 'On')
Click Principal
Check 'reutiliza el bloque existente' (Wait-That {(Text Detalle) -like 'Período*'})
Toggle 'Leer'; Toggle 'Otra'; Click Principal; $null=Wait-That {(Text Titulo) -eq 'Sesión completada'}
Check 'la proxima arranca sin nada elegido' ((Text Permitido) -like 'Sin ninguno*')
Check 'y sugiere lo ultimo usado' ([bool](FindName 'nlab.org/nlab/show/HomePage'))
Type-In TextoTarea 'Sin web'; Click Principal
Check 'sin sitios bloquea toda la web' (Wait-That {(Text Permitido) -eq 'Toda la web está bloqueada.' -and (Text Detalle) -like 'Período*'})
$p.Kill(); $null=$p.WaitForExit(5000)
# Con Vaciar activado se ve la lista de programas. No se empieza ninguna sesión, así que la pantalla no se vacía.
$h=New-Home ('borrar-'+(Get-Date -f HHmmss)) $ct '' 1 60 '' $true @("$env:WINDIR\notepad.exe")
[IO.File]::WriteAllText("$h\sitios.json",'["uno.org","arxiv.org","dos.org"]')
[IO.File]::WriteAllText("$h\programas.json",'[{"Nombre":"Viejo","Id":"viejo.id","Proceso":null},{"Nombre":"Otro","Id":"otro.id","Proceso":null}]')
function Borrar($n){ (FindName "Borrar sugerencia $n").GetCurrentPattern([Windows.Automation.InvokePattern]::Pattern).Invoke() }
Start-App $h; $null=Wait-That {FindName 'Viejo'} 30
Check 'solo sugiere lo guardado' ((FindName 'uno.org') -and -not (FindName 'overleaf.com'))
Check 'los habituales no tienen x' ((FindName 'notepad') -and -not (FindName 'Borrar sugerencia notepad'))
Toggle 'uno.org'; Shot 'borrar'
Borrar 'uno.org'; Borrar 'arxiv.org'; Borrar 'Viejo'
Check 'borrar los saca de la ventana y de lo permitido' (Wait-That {-not (FindName 'uno.org') -and -not (FindName 'arxiv.org') -and -not (FindName 'Viejo') -and (Text Permitido) -like 'Sin ninguno*'})
Check 'y deja el resto' ((FindName 'dos.org') -and (FindName 'Otro'))
$p.Kill(); $null=$p.WaitForExit(5000); Start-App $h; $null=Wait-That {FindName 'Otro'} 30
Check 'siguen borrados al reabrir, tambien los de ejemplo' ((FindName 'dos.org') -and -not (FindName 'uno.org') -and -not (FindName 'arxiv.org') -and -not (FindName 'Viejo'))
}finally{ if($p -and -not $p.HasExited){$p.Kill()}; "ok $ok, mal $mal" }
