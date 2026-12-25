Add-Type -AssemblyName UIAutomationClient,UIAutomationTypes
$A=[Windows.Automation.AutomationElement]; $Scope=[Windows.Automation.TreeScope]
$script:ok=0;$script:mal=0
function New-Home($name,$ct,$bloque,$gracia,$espera,$atajo='',$vaciar=$false,$programas=@()){ $h="$env:TEMP\estudio-pruebas\$name"; New-Item -ItemType Directory -Force "$h\vault"|Out-Null
 $j=@{ColdTurkey=$ct;Bloque=$bloque;Vault="$h\vault";Carpeta='Estudio';GraciaMin=$gracia;EsperaMin=$espera;EmergenciaMin=0.1;Atajo=$atajo;Vaciar=$vaciar;Programas=@($programas)}|ConvertTo-Json
 [IO.File]::WriteAllText("$h\config.json",$j); $h }
function Start-App($h){ $env:ESTUDIO_HOME=$h; $p=Start-Process $exe -PassThru; $script:p=$p
 Wait-That {$p.Refresh(); $p.MainWindowHandle -ne 0} 15 | Out-Null; $script:w=$A::FromHandle($p.MainWindowHandle) }
function Wait-That($c,$s=15){ $e=(Get-Date).AddSeconds($s); while((Get-Date) -lt $e){ if(& $c){return $true}; Start-Sleep -Milliseconds 150 }; $false }
function Find($id){ $w.FindFirst($Scope::Descendants,(New-Object Windows.Automation.PropertyCondition($A::AutomationIdProperty,$id))) }
function FindName($n){ $w.FindFirst($Scope::Descendants,(New-Object Windows.Automation.PropertyCondition($A::NameProperty,$n))) }
function Text($id){ $x=Find $id; if($x){$x.Current.Name}else{''} }
function Click($id){ $null=Wait-That {(Find $id).Current.IsEnabled}; (Find $id).GetCurrentPattern([Windows.Automation.InvokePattern]::Pattern).Invoke() }
function Type-In($id,$t){ $null=Wait-That {(Find $id).Current.IsEnabled}; (Find $id).GetCurrentPattern([Windows.Automation.ValuePattern]::Pattern).SetValue($t) }
function Toggle($n){ $null=Wait-That {(FindName $n).Current.IsEnabled}; (FindName $n).GetCurrentPattern([Windows.Automation.TogglePattern]::Pattern).Toggle() }
function Check($n,$c){ if($c){$script:ok++;"OK   $n"}else{$script:mal++;"MAL  $n  [titulo=$(Text Titulo) | detalle=$(Text Detalle) | error=$(Text Error)]"} }
function Arranque($h){ (Get-ItemProperty 'HKCU:\Software\Estudio-pruebas' -ErrorAction SilentlyContinue).(Split-Path $h -Leaf) }
function Status($ct,$b){ (& $ct -status $b | Out-String).Trim() -replace '.*\s','' }

Add-Type -AssemblyName System.Drawing
Add-Type 'using System;using System.Runtime.InteropServices;public class PW{[DllImport("user32.dll")]public static extern bool PrintWindow(IntPtr h,IntPtr d,uint f);}'
function Shot($f){ $r=$w.Current.BoundingRectangle; $b2=New-Object Drawing.Bitmap ([int]$r.Width),([int]$r.Height); $g=[Drawing.Graphics]::FromImage($b2); $dc=$g.GetHdc(); $null=[PW]::PrintWindow([IntPtr]$w.Current.NativeWindowHandle,$dc,2); $g.ReleaseHdc($dc); $b2.Save("$env:TEMP\estudio-pruebas\$f.png") }