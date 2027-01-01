# Vacía la pantalla de verdad por unos segundos (minimiza tus ventanas) y después la restaura.
param($exe) . "$PSScriptRoot\ui.ps1"
if(Get-Process LogonUI -ErrorAction SilentlyContinue){ 'MAL  la PC está bloqueada: desbloqueala y repetí esta prueba'; exit 1 }
Add-Type 'using System;using System.Text;using System.Collections.Generic;using System.Runtime.InteropServices;public class V{
delegate bool F(IntPtr h,IntPtr l);[DllImport("user32.dll")]static extern bool EnumWindows(F f,IntPtr l);[DllImport("user32.dll")]public static extern bool IsWindowVisible(IntPtr h);[DllImport("user32.dll")]public static extern bool IsIconic(IntPtr h);
[DllImport("user32.dll")]static extern int GetWindowTextLength(IntPtr h);[DllImport("user32.dll")]static extern int GetWindowLong(IntPtr h,int i);[DllImport("dwmapi.dll")]static extern int DwmGetWindowAttribute(IntPtr h,int a,out int v,int n);
[DllImport("user32.dll",CharSet=CharSet.Unicode)]public static extern int GetClassName(IntPtr h,StringBuilder s,int n);[DllImport("user32.dll",CharSet=CharSet.Unicode)]public static extern IntPtr FindWindow(string c,string t);
[DllImport("user32.dll")]public static extern bool ShowWindowAsync(IntPtr h,int m);[DllImport("user32.dll")]public static extern IntPtr GetForegroundWindow();[DllImport("user32.dll")]public static extern bool SetForegroundWindow(IntPtr h);
[DllImport("user32.dll")]public static extern uint GetWindowThreadProcessId(IntPtr h,out uint p);[DllImport("user32.dll")]static extern void keybd_event(byte k,byte s,uint f,UIntPtr e);
[DllImport("user32.dll")]static extern bool SetCursorPos(int x,int y);[DllImport("user32.dll")]static extern bool GetCursorPos(out P p);[DllImport("user32.dll")]static extern void mouse_event(uint f,int x,int y,uint d,UIntPtr e);
public static void Tocar(int x,int y){P a;GetCursorPos(out a);SetCursorPos(x,y);System.Threading.Thread.Sleep(60);mouse_event(2,0,0,0,UIntPtr.Zero);mouse_event(4,0,0,0,UIntPtr.Zero);System.Threading.Thread.Sleep(150);SetCursorPos(a.x,a.y);}
[DllImport("user32.dll")]static extern IntPtr WindowFromPoint(P p);public struct P{public int x,y;}[DllImport("user32.dll")]static extern IntPtr GetAncestor(IntPtr h,uint f);[DllImport("user32.dll")]public static extern bool PostMessage(IntPtr h,uint m,IntPtr w,IntPtr l);
public static string Clase(IntPtr h){var s=new StringBuilder(200);GetClassName(h,s,200);return s.ToString();}
public static List<IntPtr> Abiertas(){var r=new List<IntPtr>();EnumWindows((h,l)=>{int c;if(IsWindowVisible(h)&&!IsIconic(h)&&GetWindowTextLength(h)>0&&(GetWindowLong(h,-20)&0x80)==0&&!(DwmGetWindowAttribute(h,14,out c,4)==0&&c!=0)&&Clase(h)!="Progman"&&Clase(h)!="WorkerW")r.Add(h);return true;},IntPtr.Zero);return r;}
public static uint Pid(IntPtr h){uint p;GetWindowThreadProcessId(h,out p);return p;}
public static uint En(int x,int y){return Pid(GetAncestor(WindowFromPoint(new P{x=x,y=y}),2));}
public static void Teclas(params byte[] k){foreach(var x in k)keybd_event(x,0,0,UIntPtr.Zero);System.Threading.Thread.Sleep(80);for(int i=k.Length-1;i>=0;i--)keybd_event(k[i],0,2,UIntPtr.Zero);}}'
function Barra { [V]::IsWindowVisible([V]::FindWindow('Shell_TrayWnd',$null)) }
function Frente { $q=Get-Process -Id ([V]::Pid([V]::GetForegroundWindow())) -ErrorAction SilentlyContinue; "$($q.Name)" }
$tray=[V]::FindWindow('Shell_TrayWnd',$null)
# respaldo por si esta prueba se corta
$resp='Add-Type ''using System;using System.Runtime.InteropServices;public class R{[DllImport("user32.dll")]public static extern bool ShowWindowAsync(IntPtr h,int m);}'';Start-Sleep 85;[R]::ShowWindowAsync([IntPtr]'+$tray+',8)'
$null=Start-Process powershell -WindowStyle Hidden -PassThru -ArgumentList '-NoProfile','-EncodedCommand',([Convert]::ToBase64String([Text.Encoding]::Unicode.GetBytes($resp)))
$d="$env:TEMP\estudio-pruebas\ctvacio-$(Get-Date -f HHmmss)"; New-Item -ItemType Directory $d|Out-Null; Copy-Item "$env:TEMP\estudio-pruebas\falso.exe" $d
# dos programas de mentira: uno permitido y otro no
[IO.File]::WriteAllText("$d\v.cs",'class P{[System.STAThread]static void Main(){var f=new System.Windows.Forms.Form();f.Text=System.IO.Path.GetFileNameWithoutExtension(System.Windows.Forms.Application.ExecutablePath);f.StartPosition=System.Windows.Forms.FormStartPosition.CenterScreen;System.Windows.Forms.Application.Run(f);}}')
& "$env:WINDIR\Microsoft.NET\Framework64\v4.0.30319\csc.exe" /nologo /target:winexe /out:"$d\permitido.exe" "$d\v.cs"; Copy-Item "$d\permitido.exe" "$d\ajeno.exe"
function Prog($n){ @(Get-Process $n -ErrorAction SilentlyContinue | ?{$_.Path -like "$d*"}) }
function Visible($n){ $q=Prog $n; $q.Count -and $q[0].MainWindowHandle -ne 0 -and -not [V]::IsIconic($q[0].MainWindowHandle) }
function Fondo($n){ $f=$A::RootElement.FindFirst($Scope::Children,(New-Object Windows.Automation.PropertyCondition($A::NameProperty,'Estudio: fondo'))); if($f){ $f.FindFirst($Scope::Descendants,(New-Object Windows.Automation.PropertyCondition($A::NameProperty,$n))) } }
function Icono($n){ (Fondo $n).GetCurrentPattern([Windows.Automation.InvokePattern]::Pattern).Invoke() }
$h=New-Home ('vacio-'+(Get-Date -f HHmmss)) "$d\falso.exe" '' 3 60 '' $true @("$d\permitido.exe",'Zed')
$calcAntes=[bool](Get-Process CalculatorApp -ErrorAction SilentlyContinue); $antes=[V]::Abiertas(); $frente=[V]::GetForegroundWindow()
try{
Start-App $h; Type-In TextoTarea 'Leer'; Click AgregarTarea; Toggle 'arxiv.org'
Check 'los habituales vienen marcados' ((Wait-That {FindName 'Zed'}) -and (FindName 'permitido').GetCurrentPattern([Windows.Automation.TogglePattern]::Pattern).Current.ToggleState -eq 'On')
Type-In TextoPrograma 'qqqq'; Click AgregarPrograma; Check 'avisa si no existe' (Wait-That {(Text Error) -like 'No encuentro*'})
Type-In TextoPrograma 'calcul'; Check 'busca por nombre' (Wait-That {FindName 'Permitir Calculator'}); Click AgregarPrograma; $null=Wait-That {FindName 'Calculator'}; Shot 'programas'
Click Principal
Check 'esconde la barra de tareas' (Wait-That {-not (Barra)})
Start-Sleep -Milliseconds 1500
Check 'minimiza lo que estaba abierto' (@($antes | ?{ [V]::IsWindowVisible($_) -and -not [V]::IsIconic($_) }).Count -eq 0)
Check 'el fondo tapa escritorio y esquinas' (([V]::En(3,3) -eq $p.Id) -and ([V]::En(200,700) -eq $p.Id) -and ([V]::En(1500,860) -eq $p.Id))
Check 'los sitios permitidos son enlaces' ([bool]($w.FindFirst($Scope::Descendants,(New-Object Windows.Automation.PropertyCondition($A::ControlTypeProperty,[Windows.Automation.ControlType]::Hyperlink)))))
Add-Type -AssemblyName System.Windows.Forms,System.Drawing; $bo=[Windows.Forms.Screen]::PrimaryScreen.Bounds; $b2=New-Object Drawing.Bitmap $bo.Width,$bo.Height; [Drawing.Graphics]::FromImage($b2).CopyFromScreen(0,0,0,0,$b2.Size); $b2.Save("$env:TEMP\estudio-pruebas\vacio.png")
Check 'el fondo tiene los accesos' ((Fondo 'Explorador') -and (Fondo 'Zed') -and (Fondo 'permitido') -and (Fondo 'Calculator'))
Icono 'permitido'; Check 'el icono abre el programa' (Wait-That {Visible 'permitido'} 8); Start-Sleep 2; Check 'y lo deja estar' (Visible 'permitido')
Start-Process "$d\ajeno.exe"; Check 'uno no permitido se abre...' (Wait-That {(Prog 'ajeno').Count -and (Prog 'ajeno')[0].MainWindowHandle -ne 0} 8); Check '...y se minimiza sin cerrarse' ((Wait-That {-not (Visible 'ajeno')} 5) -and (Prog 'ajeno').Count -eq 1)
Check 'el fondo dice por que' ([bool](Fondo 'ajeno no está entre los programas de esta sesión.'))
Icono 'Calculator'; $calc=Wait-That {Get-Process CalculatorApp -ErrorAction SilentlyContinue} 8; Start-Sleep 3
Check 'una de la tienda tambien queda' ($calc -and @([V]::Abiertas() | ?{[V]::Clase($_) -eq 'ApplicationFrameWindow'}).Count -ge 1)
$b3=New-Object Drawing.Bitmap $bo.Width,$bo.Height; [Drawing.Graphics]::FromImage($b3).CopyFromScreen(0,0,0,0,$b3.Size); $b3.Save("$env:TEMP\estudio-pruebas\vacio2.png")
[V]::Teclas([byte[]](0x5B,0x44)); Check 'Windows+D despeja' (Wait-That {-not (Visible 'permitido')} 4)
Icono 'permitido'; Check 'el icono trae la ventana que ya estaba' ((Wait-That {Visible 'permitido'} 5) -and (Prog 'permitido').Count -eq 1)
$bx=[int]($bo.Width/2); $by=$bo.Height-24; $hE=$p.MainWindowHandle
foreach($t in 'Estudio','Estudio: fondo','Estudio: barra'){ $null=[V]::PostMessage([V]::FindWindow([NullString]::Value,$t),0x10,[IntPtr]::Zero,[IntPtr]::Zero) }; Start-Sleep -Milliseconds 700
Check 'cerrar Estudio lo minimiza' (-not $p.HasExited -and [V]::IsIconic($hE))
$null=[V]::ShowWindowAsync((Prog 'permitido')[0].MainWindowHandle,3); Start-Sleep -Milliseconds 1300
Check 'la barrita sigue a la vista con un programa maximizado' ([V]::En($bx,$by) -eq $p.Id)
$b4=New-Object Drawing.Bitmap $bo.Width,$bo.Height; [Drawing.Graphics]::FromImage($b4).CopyFromScreen(0,0,0,0,$b4.Size); $b4.Save("$env:TEMP\estudio-pruebas\barra.png")
[V]::Tocar($bx,$by); Check 'tocar la barrita trae Estudio adelante' (Wait-That {-not [V]::IsIconic($hE) -and [V]::GetForegroundWindow() -eq $hE} 4)
$null=[V]::ShowWindowAsync((Prog 'permitido')[0].MainWindowHandle,9); $null=Wait-That {Visible 'permitido'} 4
[V]::Tocar($bx-400,$by); Check 'tocar al costado de la barrita muestra el fondo' (Wait-That {[V]::IsIconic($hE) -and -not (Visible 'permitido')} 4)
[V]::Tocar($bx,$by); Check 'y la barrita vuelve a traer Estudio' (Wait-That {-not [V]::IsIconic($hE) -and [V]::GetForegroundWindow() -eq $hE} 4)
[V]::Tocar(($bo.Width-30),[int]($bo.Height/2)); Check 'tocar el resto del fondo tambien lo muestra' (Wait-That {[V]::IsIconic($hE)} 4)
[V]::Tocar($bx,$by); $null=Wait-That {-not [V]::IsIconic($hE)} 4
if($calc -and -not $calcAntes){ Get-Process CalculatorApp -ErrorAction SilentlyContinue | Stop-Process }
foreach($c in @(@('Windows',@(0x5B)),@('Windows+S',@(0x5B,0x53)),@('Windows+X',@(0x5B,0x58)),@('Ctrl+Esc',@(0x11,0x1B)))){ $null=[V]::SetForegroundWindow($p.MainWindowHandle); Start-Sleep -Milliseconds 200; $f0=Frente; [V]::Teclas([byte[]]$c[1]); Start-Sleep -Milliseconds 700; $f=Frente; Check "$($c[0]) no abre nada (antes: $f0, despues: $f)" ($f -eq $p.Name); if($f -ne $p.Name){ [V]::Teclas([byte[]](0x1B)); Start-Sleep -Milliseconds 500 } }
$ex=[V]::Abiertas(); [V]::Teclas([byte[]](0x5B,0x45)); $null=Wait-That {@([V]::Abiertas() | ?{$ex -notcontains $_ -and [V]::Clase($_) -eq 'CabinetWClass'}).Count} 8
$nueva=@([V]::Abiertas() | ?{$ex -notcontains $_ -and [V]::Clase($_) -eq 'CabinetWClass'}); Check 'Windows+E abre el Explorador' ($nueva.Count -eq 1)
$nueva | %{ $null=[V]::PostMessage($_,0x10,[IntPtr]::Zero,[IntPtr]::Zero) }
$p.Kill(); $p.WaitForExit(); $null=[V]::ShowWindowAsync($tray,8); $null=Wait-That {Barra}
Start-App $h; Check 'al reabrirlo se vuelve a vaciar' (Wait-That {-not (Barra)})
$null=Wait-That {(Text Detalle) -like 'Período*'}; Click VerAyuda; Start-Sleep -Milliseconds 400; Shot 'ayuda'
Check 'la ayuda dice a donde ir' ((Text TextoAyuda) -like '*emergencia*Abrir candado*')
Click YaAbierto; Check 'con el candado puesto no libera' (Wait-That {(Text AvisoAyuda) -eq 'El candado sigue puesto.'})
Remove-Item "$d\on.txt"; Click YaAbierto
Check 'con el candado abierto a mano termina la sesion' (Wait-That {(Text Titulo) -eq 'Sesión interrumpida'})
Check 'vuelve la barra de tareas' (Wait-That {Barra} 5)
Check 'se va el fondo, y la barrita' ([V]::En(3,3) -ne $p.Id -and [V]::FindWindow([NullString]::Value,'Estudio: barra') -eq [IntPtr]::Zero)
Check 'la nota lo registra' ([IO.File]::ReadAllText((Get-ChildItem "$h\vault\Estudio\Ses*").FullName) -like '*clave de emergencia*')
[V]::Teclas([byte[]](0x5B)); Start-Sleep -Milliseconds 900; $f=Frente; Check "la tecla Windows vuelve a andar (al frente: $f)" ($f -match 'StartMenu|Search'); [V]::Teclas([byte[]](0x1B))
}finally{ foreach($x in 'permitido','ajeno'){ Prog $x | Stop-Process }; if($p -and -not $p.HasExited){$p.Kill()}; $null=[V]::ShowWindowAsync($tray,8)
 for($i=$antes.Count-1;$i -ge 0;$i--){ if([V]::IsIconic($antes[$i])){$null=[V]::ShowWindowAsync($antes[$i],9)} }; Start-Sleep -Milliseconds 300; $null=[V]::SetForegroundWindow($frente); "barra visible: $(Barra)"; "ok $ok, mal $mal" }
