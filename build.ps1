param($salida = "$PSScriptRoot\Estudio.exe")
# Compila Estudio.exe con el compilador que ya trae Windows.
$fw = "$env:WINDIR\Microsoft.NET\Framework64\v4.0.30319"
& "$fw\csc.exe" /nologo /codepage:65001 /target:winexe /optimize /lib:"$fw,$fw\WPF" /out:"$salida" /win32icon:"$PSScriptRoot\Estudio.ico" `
  /r:System.dll /r:System.Core.dll /r:System.Numerics.dll /r:System.Security.dll /r:System.Web.Extensions.dll /r:System.Xaml.dll `
  /r:WindowsBase.dll /r:PresentationCore.dll /r:PresentationFramework.dll /r:UIAutomationTypes.dll /r:Microsoft.CSharp.dll "$PSScriptRoot\Estudio.cs"
exit $LASTEXITCODE
