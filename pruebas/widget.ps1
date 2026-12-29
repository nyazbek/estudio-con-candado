param($exe) . "$PSScriptRoot\ui.ps1"
# El widget no figura como ventana principal de su proceso, porque le pertenece al escritorio: se busca por título.
Add-Type 'using System;using System.Text;using System.Runtime.InteropServices;public class VW{delegate bool F(IntPtr h,IntPtr l);[DllImport("user32.dll")]static extern bool EnumWindows(F f,IntPtr l);[DllImport("user32.dll")]static extern uint GetWindowThreadProcessId(IntPtr h,out uint p);[DllImport("user32.dll",CharSet=CharSet.Unicode)]static extern int GetWindowText(IntPtr h,StringBuilder s,int n);[DllImport("user32.dll")]public static extern bool IsWindowVisible(IntPtr h);[DllImport("user32.dll")]public static extern IntPtr GetWindow(IntPtr h,uint c);
public static IntPtr De(int pid,string t){IntPtr r=IntPtr.Zero;EnumWindows((h,l)=>{uint p;GetWindowThreadProcessId(h,out p);var s=new StringBuilder(200);GetWindowText(h,s,200);if((pid==0||p==pid)&&s.ToString()==t){r=h;return false;}return true;},IntPtr.Zero);return r;}}'
$d="$env:TEMP\estudio-pruebas\ctwidget-$(Get-Date -f HHmmss)"; New-Item -ItemType Directory $d|Out-Null; Copy-Item "$env:TEMP\estudio-pruebas\falso.exe" $d; $ct="$d\falso.exe"
$h=New-Home ("widget-"+(Get-Date -f HHmmss)) $ct 'X' 0.05 5
New-Item -ItemType Directory "$h\vault\Estudio"|Out-Null; $n="$h\vault\Estudio\Tareas.md"
function Nota { [IO.File]::ReadAllText($n) }
$hoy=Get-Date -f yyyy-MM-dd
[IO.File]::WriteAllText($n,"# Mis cosas`r`n`r`n- [ ] Leer Hull`r`n  - [ ] Capítulo 3 [[Hull]]`r`n- [x] Vieja ✅ 2020-01-01`r`n`r`nUn párrafo mío.`r`n")
function Hijos { @(Get-CimInstance Win32_Process -Filter "Name='$(Split-Path $exe -Leaf)' AND ParentProcessId=$($wp.Id)") }
try{
$env:ESTUDIO_HOME=$h; $wp=Start-Process $exe '--widget' -PassThru
$hw=[IntPtr]::Zero; $null=Wait-That { $script:hw=[VW]::De($wp.Id,'Estudio: tareas'); $hw -ne [IntPtr]::Zero }
$widget=$A::FromHandle($hw); $script:w=$widget
Check 'muestra lo pendiente y no lo hecho otro dia' ((Wait-That {FindName 'Leer Hull'}) -and (FindName 'Capítulo 3 [[Hull]]') -and -not (FindName 'Vieja'))
Shot 'widget'
Type-In Nueva 'Escribir la intro'; (Find Nueva).SetFocus()
$wp2=Start-Process $exe '--widget' -PassThru; Check 'un solo widget' ($wp2.WaitForExit(8000))
Toggle 'Leer Hull'
Check 'marcar tilda en la nota, con fecha' (Wait-That {(Nota).Contains("- [x] Leer Hull ✅ $hoy`r`n")} 5)
Toggle 'Leer Hull'
Check 'desmarcar la deja como estaba' (Wait-That {(Nota).Contains("- [ ] Leer Hull`r`n")} 5)
Check 'no toca el resto' ((Nota).StartsWith("# Mis cosas`r`n`r`n") -and (Nota).Contains("  - [ ] Capítulo 3 [[Hull]]`r`n- [x] Vieja ✅ 2020-01-01`r`n") -and (Nota).EndsWith("`r`nUn párrafo mío.`r`n"))
[IO.File]::WriteAllText($n,(Nota).Replace('Un párrafo',"- [ ] Desde Obsidian`r`n`r`nUn párrafo"))
Check 've lo que se agrega desde Obsidian' (Wait-That {FindName 'Desde Obsidian'} 5)
Click Iniciar
$null=Wait-That {@(Hijos).Count -gt 0}; $script:p=Get-Process -Id (Hijos)[0].ProcessId
$null=Wait-That {$p.Refresh(); $p.MainWindowHandle -ne 0}; $script:w=$A::FromHandle($p.MainWindowHandle)
Check 'Estudio abre con las tareas cargadas' ((Wait-That {FindName 'Quitar Leer Hull'}) -and (FindName 'Quitar Capítulo 3 [[Hull]]') -and (FindName 'Quitar Desde Obsidian') -and -not (FindName 'Quitar Vieja'))
Check 'lo escrito sin Enter tambien entra' ((FindName 'Quitar Escribir la intro') -and (Nota).Contains("- [ ] Escribir la intro`r`n"))
Check 'con el widget puesto no ofrece ponerlo' (-not (Find PonerWidget) -or (Find PonerWidget).Current.IsOffscreen)
foreach($q in 'Capítulo 3 [[Hull]]','Desde Obsidian'){ (FindName "Quitar $q").GetCurrentPattern([Windows.Automation.InvokePattern]::Pattern).Invoke() }
Check 'quitar de la sesion no borra de la lista' ((Nota).Contains('- [ ] Desde Obsidian'))
$ev=$w; $script:w=$widget; Click Iniciar; $script:w=$ev
Check 'con Estudio abierto suma lo que falta, sin repetir' ((Wait-That {FindName 'Quitar Desde Obsidian'}) -and @($w.FindAll($Scope::Descendants,(New-Object Windows.Automation.PropertyCondition($A::NameProperty,'Quitar Leer Hull')))).Count -eq 1)
(FindName 'Quitar Capítulo 3 [[Hull]]').GetCurrentPattern([Windows.Automation.InvokePattern]::Pattern).Invoke()
Click Principal; $null=Wait-That {(Text Titulo) -like '0 de 3*'}; $null=Wait-That {(Find Principal).Current.Name -eq 'Terminar sesión' -or (FindName 'Leer Hull')}
Toggle 'Leer Hull'
Check 'marcarla en la sesion la tilda en la lista' (Wait-That {(Nota).Contains("- [x] Leer Hull ✅ $hoy")} 5)
$script:w=$widget; Click Iniciar; Start-Sleep 1; $script:w=$ev
Check 'en plena sesion el boton no agrega tareas' ((Text Titulo) -like '1 de 3*')
Toggle 'Escribir la intro'; Toggle 'Desde Obsidian'; Click Principal
Check 'la sesion termina' (Wait-That {(Text Titulo) -eq 'Sesión completada'})
$null=$p.CloseMainWindow(); $null=$p.WaitForExit(5000)
$script:w=$widget
Check 'el widget las muestra hechas' (Wait-That {(FindName 'Leer Hull').GetCurrentPattern([Windows.Automation.TogglePattern]::Pattern).Current.ToggleState -eq 'On'} 5)
Shot 'widget-hechas'
Add-Type -AssemblyName System.Windows.Forms; $f=New-Object Windows.Forms.Form; $f.Text='Estudio: fondo'; $null=$f.Handle
Check 'se esconde con la pantalla vacia' (Wait-That {-not [VW]::IsWindowVisible($hw)} 5)
$f.Dispose()
Check 'y vuelve despues' (Wait-That {[VW]::IsWindowVisible($hw)} 5)
}finally{ foreach($x in $p,$wp){ if($x -and -not $x.HasExited){$x.Kill()} }; if(Test-Path $n){'--- Tareas.md'; Nota}; "ok $ok, mal $mal" }
