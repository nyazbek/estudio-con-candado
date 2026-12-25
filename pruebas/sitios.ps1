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
}finally{ if($p -and -not $p.HasExited){$p.Kill()}; "ok $ok, mal $mal" }
