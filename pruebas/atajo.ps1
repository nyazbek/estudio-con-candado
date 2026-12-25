# Usa teclas reales: aprieta Ctrl+Alt+J (sin Shift: Alt+Shift cambia el idioma del teclado y quita el foco) y solo escribe si la ventanita tiene el foco.
param($exe) . "$PSScriptRoot\ui.ps1"
if(Get-Process LogonUI -ErrorAction SilentlyContinue){ 'MAL  la PC está bloqueada: desbloqueala y repetí esta prueba'; exit 1 }
Add-Type 'using System;using System.Runtime.InteropServices;public class HK{
[DllImport("user32.dll")]public static extern void keybd_event(byte k,byte s,uint f,UIntPtr e);[DllImport("user32.dll")]public static extern IntPtr GetForegroundWindow();[DllImport("user32.dll")]public static extern bool SetForegroundWindow(IntPtr h);
[DllImport("user32.dll")]public static extern uint GetWindowThreadProcessId(IntPtr h,out uint p);[DllImport("user32.dll",CharSet=CharSet.Unicode)]public static extern int GetWindowText(IntPtr h,System.Text.StringBuilder s,int n);
public static string Frente(){var h=GetForegroundWindow();uint p;GetWindowThreadProcessId(h,out p);var s=new System.Text.StringBuilder(200);GetWindowText(h,s,200);return p+"|"+s;}
public static void Teclas(params byte[] k){foreach(var x in k)keybd_event(x,0,0,UIntPtr.Zero);System.Threading.Thread.Sleep(60);for(int i=k.Length-1;i>=0;i--)keybd_event(k[i],0,2,UIntPtr.Zero);}}'
Add-Type -AssemblyName System.Windows.Forms
$d="$env:TEMP\estudio-pruebas\ctatajo-$(Get-Date -f HHmmss)"; New-Item -ItemType Directory $d|Out-Null; Copy-Item "$env:TEMP\estudio-pruebas\falso.exe" $d
$h=New-Home ('atajo-'+(Get-Date -f HHmmss)) "$d\falso.exe" 'X' 3 60 'Ctrl+Alt+J'
function Hotkey { [HK]::Teclas(0x11,0x12,0x4A) }
function Popup { [HK]::Frente() -eq "$($p.Id)|Idea para el inbox" }
function Quien { $f=[HK]::Frente(); "al frente: $((Get-Process -Id ([int]$f.Split('|')[0]) -ErrorAction SilentlyContinue).Name), mouse: $([Windows.Forms.Cursor]::Position)" }
function Send($k){ if(Popup){ [Windows.Forms.SendKeys]::SendWait($k); $true }else{ "     sin foco; $(Quien)" | Out-Host; $false } }
try{
Start-App $h; $main=$w
Check 'muestra el atajo' ((Text UltimaIdea) -like 'Ctrl+Alt+J*')
Type-In TextoTarea 'Leer'; Click AgregarTarea; Click Principal; $null=Wait-That {(Text Detalle) -like 'Período*'}
$main.GetCurrentPattern([Windows.Automation.WindowPattern]::Pattern).SetWindowVisualState('Minimized'); Start-Sleep -Milliseconds 700
$antes=[HK]::GetForegroundWindow()
"     antes; $(Quien)"; Hotkey; Check 'abre la ventanita con el foco, con Estudio minimizado' (Wait-That {Popup} 5)
$script:w=$A::FromHandle([HK]::GetForegroundWindow()); if(Popup){Shot 'atajo'}; $script:w=$main
$null=Send 'idea desde otro programa'; Check 'Enter la acepta' (Send '{ENTER}')
Check 'se cierra y devuelve el foco' (Wait-That {[HK]::GetForegroundWindow() -eq $antes} 5)
$inbox=[IO.File]::ReadAllText("$h\vault\Estudio\Inbox.md"); $nota=[IO.File]::ReadAllText((Get-ChildItem "$h\vault\Estudio\Ses*").FullName)
Check 'queda en el inbox y en la nota de la sesion' ($inbox -like '*idea desde otro programa*`[`[Sesión*' -and $nota -like '*- idea desde otro programa*')
Hotkey; $null=Wait-That {Popup} 5; $null=Send 'a medias'; $null=Send '{ESC}'
Check 'Esc cierra sin guardar' ((Wait-That {-not (Popup)} 5) -and [IO.File]::ReadAllText("$h\vault\Estudio\Inbox.md") -eq $inbox)
Hotkey; $null=Wait-That {Popup} 5; $robo=[HK]::SetForegroundWindow($antes); Start-Sleep -Milliseconds 500
Check "recupera el foco si se lo roban al abrir (robo aceptado: $robo)" (Popup)
Start-Sleep -Milliseconds 700; $robo=[HK]::SetForegroundWindow($antes); Start-Sleep -Milliseconds 400; Check "y despues se esconde si cambias de ventana (cambio aceptado: $robo)" (-not (Popup))
$p.Kill(); $p.WaitForExit(); Remove-Item "$h\sesion*.json"
Start-App $h; Hotkey; $null=Wait-That {Popup} 5; $null=Send '{ESC}'; Start-Sleep -Milliseconds 300
$null=$p.CloseMainWindow(); Check 'sin sesion el programa cierra del todo' ($p.WaitForExit(5000))
}finally{ if($p -and -not $p.HasExited){$p.Kill()}; "ok $ok, mal $mal" }
