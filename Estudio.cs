// Estudio: sesiones de estudio con candado de Cold Turkey. Compilar con build.ps1.
using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.IO;
using System.Linq;
using System.Numerics;
using System.Runtime.InteropServices;
using System.Security.Cryptography;
using System.Text;
using System.Text.RegularExpressions;
using System.Threading;
using System.Threading.Tasks;
using System.Web.Script.Serialization;
using Microsoft.Win32;
using System.Windows;
using System.Windows.Automation;
using System.Windows.Controls;
using System.Windows.Documents;
using System.Windows.Input;
using System.Windows.Interop;
using System.Windows.Markup;
using System.Windows.Media;
using System.Windows.Media.Imaging;
using System.Windows.Threading;

public class Config
{
    public string ColdTurkey;     // ruta al .exe; si falta se busca sola, igual que el vault
    public string Bloque = "";    // vacío: arma el bloque con los sitios elegidos; con un nombre: usa siempre ese
    public string Vault;
    public string Carpeta = "Estudio";
    public double GraciaMin = 3;
    public double EsperaMin = 60;
    public double EmergenciaMin = 10;     // lo que tarda la salida de emergencia
    public string Atajo = "Ctrl+Alt+I";   // anota una idea desde cualquier programa; vacío lo desactiva
    public bool Vaciar = true;            // sin barra de tareas, menú Inicio ni escritorio durante la sesión
    public string[] Programas;            // vienen marcados: nombre como en Inicio, o ruta a un .exe; si falta, el navegador y Obsidian
}

public class Tarea { public string Texto; public bool Hecha; }

public class App
{
    public string Nombre;
    public string Id;         // identificador en la lista de aplicaciones de Windows, o ruta a un .exe
    public string Proceso;    // nombre del .exe sin extensión; null en las de la tienda, que se reconocen por su paquete
}

// Todo lo necesario para retomar una sesión si el programa o la PC se cierran.
// Bloque, gracia y espera se copian al empezar: cambiar config.json no afloja una sesión en curso.
public class Sesion
{
    public bool Activa;
    public string Bloque;
    public string Clave;          // cifrada con DPAPI
    public string Nota;           // ruta de la nota de la sesión
    public DateTime Inicio;       // UTC
    public double Transcurrido;   // segundos con el programa abierto
    public double GraciaSeg;
    public double EsperaSeg;
    public bool Esperando;
    public double Esperado;       // segundos de espera cumplidos
    public bool Vaciar;
    public bool Filtrar;                // minimizar lo que no esté en Programas
    public List<App> Programas;         // null: todavía sin elegir
    public string Cierre;         // motivo, si ya se autorizó abrir el candado
    public List<Tarea> Tareas = new List<Tarea>();
    public List<string> Ideas = new List<string>();
    public List<string> Sitios = new List<string>();   // lo único permitido de la web
}

public static class Disco
{
    public static readonly string Dir = Environment.GetEnvironmentVariable("ESTUDIO_HOME")
        ?? Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.UserProfile), ".estudio");
    static readonly string RutaSesion = Path.Combine(Dir, "sesion.json");
    static readonly string RutaCopia = Path.Combine(Dir, "sesion.bak.json");
    static readonly UTF8Encoding Utf8 = new UTF8Encoding(false);

    public static Config LeerConfig()
    {
        Directory.CreateDirectory(Dir);
        string ruta = Path.Combine(Dir, "config.json");
        if (File.Exists(ruta)) return Completar(new JavaScriptSerializer().Deserialize<Config>(File.ReadAllText(ruta)));
        var c = Completar(new Config());
        string json = new JavaScriptSerializer().Serialize(c);
        Escribir(ruta, json.Replace("{", "{\r\n  ").Replace(",\"", ",\r\n  \"").Replace("}", "\r\n}"), null);
        return c;
    }

    static Config Completar(Config c)
    {
        if (string.IsNullOrWhiteSpace(c.ColdTurkey)) c.ColdTurkey = BuscarColdTurkey();
        if (string.IsNullOrWhiteSpace(c.Vault)) c.Vault = BuscarVault();
        return c;
    }

    static string BuscarColdTurkey()
    {
        const string exe = "Cold Turkey Blocker.exe";
        foreach (var vista in new[] { RegistryView.Registry64, RegistryView.Registry32 })
            using (var raiz = RegistryKey.OpenBaseKey(RegistryHive.LocalMachine, vista))
            using (var lista = raiz.OpenSubKey(@"Software\Microsoft\Windows\CurrentVersion\Uninstall"))
            {
                if (lista == null) continue;
                foreach (string n in lista.GetSubKeyNames())
                    using (var k = lista.OpenSubKey(n))
                    {
                        string nombre = k == null ? null : k.GetValue("DisplayName") as string, dir = k == null ? null : k.GetValue("InstallLocation") as string;
                        if (nombre == null || string.IsNullOrEmpty(dir) || !nombre.StartsWith("Cold Turkey Blocker")) continue;
                        if (File.Exists(Path.Combine(dir, exe))) return Path.Combine(dir, exe);
                    }
            }
        return Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.ProgramFiles), "Cold Turkey", exe);
    }

    // El vault abierto en Obsidian, o el último usado; sin Obsidian, Documentos.
    static string BuscarVault()
    {
        try
        {
            string lista = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.ApplicationData), "obsidian", "obsidian.json");
            if (File.Exists(lista))
            {
                var d = new JavaScriptSerializer().Deserialize<Dictionary<string, object>>(File.ReadAllText(lista));
                var v = ((Dictionary<string, object>)d["vaults"]).Values.Cast<Dictionary<string, object>>().Where(x => Directory.Exists((string)x["path"]))
                    .OrderByDescending(x => x.ContainsKey("open")).ThenByDescending(x => x.ContainsKey("ts") ? Convert.ToInt64(x["ts"]) : 0).FirstOrDefault();
                if (v != null) return (string)v["path"];
            }
        }
        catch (Exception) { }
        return Environment.GetFolderPath(Environment.SpecialFolder.MyDocuments);
    }

    // Escribe aparte y reemplaza, para no dejar nunca un archivo a medias.
    public static void Escribir(string ruta, string texto, string copia)
    {
        string tmp = ruta + ".tmp";
        using (var f = new FileStream(tmp, FileMode.Create))
        {
            byte[] b = Utf8.GetBytes(texto);
            f.Write(b, 0, b.Length);
            f.Flush(true);
        }
        if (File.Exists(ruta)) File.Replace(tmp, ruta, copia);
        else File.Move(tmp, ruta);
    }

    public static void Guardar(Sesion s) { Escribir(RutaSesion, new JavaScriptSerializer().Serialize(s), RutaCopia); }

    public static Sesion LeerSesion()
    {
        bool habia = false;
        foreach (string ruta in new[] { RutaSesion, RutaCopia })
        {
            if (!File.Exists(ruta)) continue;
            habia = true;
            try
            {
                var s = new JavaScriptSerializer().Deserialize<Sesion>(File.ReadAllText(ruta));
                if (s != null) { s.Inicio = s.Inicio.ToUniversalTime(); return s; }
            }
            catch (ArgumentException) { }
            catch (InvalidOperationException) { }
        }
        // Si seguimos de largo se perdería la clave de un candado puesto.
        if (habia) throw new InvalidDataException("No se puede leer la sesión guardada en " + Dir + ". No borres esos archivos: tienen la clave del candado.");
        return new Sesion();
    }

    static readonly string RutaSitios = Path.Combine(Dir, "sitios.json");

    // Los usados más recientemente. Los de ejemplo son solo para la primera vez: si no, no se podrían borrar.
    public static List<string> Sugerencias()
    {
        List<string> l = null;
        try { if (File.Exists(RutaSitios)) l = new JavaScriptSerializer().Deserialize<List<string>>(File.ReadAllText(RutaSitios)); }
        catch (Exception) { }
        return (l ?? new List<string> { "arxiv.org", "inspirehep.net", "overleaf.com" }).Distinct().Take(8).ToList();
    }

    public static void OlvidarSitio(string sitio)
    {
        Escribir(RutaSitios, new JavaScriptSerializer().Serialize(Sugerencias().Where(x => x != sitio)), null);
    }

    public static void RecordarSitios(List<string> usados)
    {
        Escribir(RutaSitios, new JavaScriptSerializer().Serialize(usados.Concat(Sugerencias()).Distinct().Take(8)), null);
    }

    static readonly string RutaProgramas = Path.Combine(Dir, "programas.json");

    public static List<App> ProgramasRecientes()
    {
        try { if (File.Exists(RutaProgramas)) return new JavaScriptSerializer().Deserialize<List<App>>(File.ReadAllText(RutaProgramas)) ?? new List<App>(); }
        catch (Exception) { }
        return new List<App>();
    }

    public static void OlvidarPrograma(string id)
    {
        Escribir(RutaProgramas, new JavaScriptSerializer().Serialize(ProgramasRecientes().Where(a => a.Id != id)), null);
    }

    public static void RecordarProgramas(IEnumerable<App> usados)
    {
        Escribir(RutaProgramas, new JavaScriptSerializer().Serialize(usados.Concat(ProgramasRecientes()).GroupBy(a => a.Id).Select(g => g.First()).Take(6)), null);
    }

    public static string Cifrar(string t) { return Convert.ToBase64String(ProtectedData.Protect(Utf8.GetBytes(t), null, DataProtectionScope.CurrentUser)); }
    public static string Descifrar(string t) { return Utf8.GetString(ProtectedData.Unprotect(Convert.FromBase64String(t), null, DataProtectionScope.CurrentUser)); }

    // El candado no vence solo. Esta copia permite abrirlo sin Estudio si se pierde o se daña sesion.json. Para que no sirva
    // de atajo, la clave va cifrada con el resultado de elevar 3 al cuadrado muchas veces seguidas, módulo N (Rivest, Shamir y
    // Wagner, 1996). Quien conoce los factores de N lo calcula al instante; sin ellos hay que hacer los pasos uno por uno.
    public static readonly string DirEmergencia = Environment.GetEnvironmentVariable("ESTUDIO_HOME") != null ? Path.Combine(Dir, "emergencia")
        : Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.UserProfile), "Estudio emergencia");
    const int Tanda = 1000;   // igual que en el guion

    static BigInteger Entero(byte[] b) { return new BigInteger(b.Reverse().Concat(new byte[] { 0 }).ToArray()); }

    // Cuántos pasos entran en esos minutos en esta PC, según la mediana de varias mediciones.
    static int Pasos(double minutos, BigInteger n)
    {
        var e = BigInteger.Pow(2, Tanda);
        BigInteger x = 3;
        var medidas = new List<double>();
        for (int i = 0; i < 25; i++)
        {
            var r = Stopwatch.StartNew();
            x = BigInteger.ModPow(x, e, n);
            medidas.Add(r.Elapsed.TotalSeconds);
        }
        return (int)Math.Min(2000000, Math.Max(1, Math.Ceiling(minutos * 60 / medidas.OrderBy(m => m).ElementAt(12)))) * Tanda;
    }

    public static void GuardarEmergencia(string bloque, string clave, string exe, double minutos)
    {
        BigInteger n, phi;
        using (var rsa = new RSACryptoServiceProvider(2048))
        {
            rsa.PersistKeyInCsp = false;
            var k = rsa.ExportParameters(true);
            BigInteger p = Entero(k.P), q = Entero(k.Q);
            n = p * q; phi = (p - 1) * (q - 1);
        }
        int pasos = Pasos(minutos, n);
        BigInteger x = BigInteger.ModPow(3, BigInteger.ModPow(2, pasos, phi), n);
        byte[] letras = Encoding.ASCII.GetBytes(clave);
        string cifrada, control;
        using (var h = SHA256.Create())
        {
            byte[] m = h.ComputeHash(x.ToByteArray());
            cifrada = Convert.ToBase64String(letras.Select((c, i) => (byte)(c ^ m[i])).ToArray());
            control = Convert.ToBase64String(h.ComputeHash(letras));
        }
        Func<string, string> texto = v => Regex.Replace(v, "['‘’‚‛]", "$0$0");
        string guion = Guion.Replace("@PASOS@", pasos.ToString()).Replace("@N@", n.ToString()).Replace("@CIFRADA@", cifrada).Replace("@CONTROL@", control)
            .Replace("@DATOS@", texto(Dir)).Replace("@EXE@", texto(exe)).Replace("@BLOQUE@", texto(bloque));
        Directory.CreateDirectory(DirEmergencia);
        // PowerShell 5.1 necesita la marca inicial para leer los acentos.
        Escribir(Path.Combine(DirEmergencia, "abrir.ps1"), "\uFEFF" + guion.Replace("\r\n", "\n").Replace("\n", "\r\n") + "\r\n", null);
        Escribir(Path.Combine(DirEmergencia, "Abrir candado.cmd"), "@powershell -NoProfile -ExecutionPolicy Bypass -File \"%~dp0abrir.ps1\"\r\n@pause\r\n", null);
        File.Delete(Path.Combine(DirEmergencia, "clave.txt"));   // de versiones anteriores
    }

    const string Guion = @"# Hace la cuenta que protege la clave y abre el candado. No usa el programa Estudio.
$exe = '@EXE@'
$bloque = '@BLOQUE@'
$pasos = @PASOS@
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Numerics
$n = [Numerics.BigInteger]::Parse('@N@')
$cifrada = [Convert]::FromBase64String('@CIFRADA@')
$x = [Numerics.BigInteger]3
$tanda = 1000
$e = [Numerics.BigInteger]::Pow(2, $tanda)
Write-Host ""Salida de emergencia de Estudio. Bloque: $bloque""
Write-Host 'Dejá esta ventana abierta. Si la cerrás, la cuenta empieza de cero.'
$reloj = [Diagnostics.Stopwatch]::StartNew()
for ($i = $tanda; $i -le $pasos; $i += $tanda) {
  $x = [Numerics.BigInteger]::ModPow($x, $e, $n)
  $faltan = [math]::Ceiling($reloj.Elapsed.TotalMinutes / $i * ($pasos - $i))
  Write-Progress -Activity 'Calculando la clave' -Status ""Faltan unos $faltan min"" -PercentComplete (100 * $i / $pasos)
}
Write-Progress -Activity 'Calculando la clave' -Completed
$sha = [Security.Cryptography.SHA256]::Create()
$mascara = $sha.ComputeHash($x.ToByteArray())
$clave = -join (0..($cifrada.Length - 1) | ForEach-Object { [char]($cifrada[$_] -bxor $mascara[$_]) })
if ([Convert]::ToBase64String($sha.ComputeHash([Text.Encoding]::ASCII.GetBytes($clave))) -ne '@CONTROL@') { Write-Host 'La cuenta dio mal. Cerrá esta ventana y probá de nuevo.'; exit 1 }
Write-Host ""Clave: $clave""
while ($true) {
  $estado = ''
  try {
    & $exe -stop $bloque -password $clave | Out-Null
    Start-Sleep -Milliseconds 500
    $estado = & $exe -status $bloque | Out-String
  } catch { Write-Host $_ }
  if ($estado -match 'Disabled') { break }
  Write-Host 'El candado sigue puesto. Cerrá la ventana de Cold Turkey y su ícono junto al reloj. También podés escribir la clave de arriba en Cold Turkey.'
  $null = Read-Host 'Enter para probar de nuevo'
}
Write-Host 'Listo, el candado está abierto.'
Write-Host 'Si Estudio está abierto, volvé a su página de ayuda y tocá ""Ya abrí el candado"".'
Write-Host 'Si Estudio no abre, borrá sesion.json y sesion.bak.json de @DATOS@.'";

    public static string NuevaClave()
    {
        const string abc = "ABCDEFGHJKLMNPQRSTUVWXYZabcdefghijkmnopqrstuvwxyz23456789";
        byte[] b = new byte[24];
        using (var r = RandomNumberGenerator.Create()) r.GetBytes(b);
        return new string(b.Select(x => abc[x % abc.Length]).ToArray());
    }
}

public static class ColdTurkey
{
    static string Correr(string exe, string args)
    {
        if (!File.Exists(exe)) throw new Exception("No encuentro Cold Turkey en " + exe + ". Instalalo, o corregí la ruta en config.json.");
        var sb = new StringBuilder();
        using (var p = new Process())
        {
            p.StartInfo = new ProcessStartInfo(exe, args) { UseShellExecute = false, CreateNoWindow = true, RedirectStandardOutput = true };
            p.OutputDataReceived += (o, e) => { if (e.Data != null) lock (sb) sb.AppendLine(e.Data); };
            p.Start();
            p.BeginOutputReadLine();
            if (!p.WaitForExit(20000)) throw new Exception("Cold Turkey no respondió. Cerrá su ventana y su ícono junto al reloj, y probá de nuevo.");
            p.WaitForExit();
        }
        lock (sb) return Regex.Replace(sb.ToString(), "\x1b\\[[0-9;]*m", "").Trim();
    }

    public static bool Activo(string exe, string bloque)
    {
        string r = Correr(exe, "-status \"" + bloque + "\"");
        if (r.EndsWith("Enabled")) return true;
        if (r.EndsWith("Disabled")) return false;
        throw new Exception(r == "" ? "Cold Turkey no responde mientras su ventana está abierta. Cerrala, salí también desde su ícono junto al reloj, y probá de nuevo." : "Cold Turkey: " + r);
    }

    // Los comandos agregan sitios pero no los quitan, así que cada combinación tiene su bloque.
    public static string NombreBloque(List<string> sitios)
    {
        if (sitios.Count == 0) return "Estudio: sin web";
        string n = "Estudio: " + string.Join(", ", sitios.OrderBy(x => x, StringComparer.Ordinal));
        if (n.Length <= 80) return n;
        using (var h = SHA256.Create())
            return n.Substring(0, 70) + "… " + BitConverter.ToString(h.ComputeHash(Encoding.UTF8.GetBytes(n)), 0, 4).Replace("-", "");
    }

    public static void Preparar(string exe, string bloque, List<string> sitios)
    {
        string r = Correr(exe, "-add-block \"" + bloque + "\"");
        bool nuevo = !r.Contains("Error");
        if (!nuevo && !r.Contains("already used")) throw new Exception("Cold Turkey: " + r);
        // Si el bloque ya existía se repasa igual, por si quedó a medio cargar; "ya agregado" no es un problema.
        // "*.*" solo alcanza a las direcciones con un punto: localhost, [::1] y el nombre de la PC van aparte.
        string pc = Environment.MachineName.ToLowerInvariant();
        var pasos = new[] { "*.*", "localhost", "localhost:*", "[*]*", pc, pc + ":*" }.Select(x => "-web \"" + x + "\"").ToList();
        pasos.AddRange(sitios.Select(x => "-exception \"" + x + "\""));
        foreach (string p in pasos)
        {
            r = Correr(exe, "-add \"" + bloque + "\" " + p);
            if (r != "" && (nuevo || !r.Contains("already added"))) throw new Exception("Cold Turkey no aceptó " + p + ". " + r);
        }
    }

    static void Cambiar(string exe, string bloque, string accion, string clave, bool esperado)
    {
        string r = Correr(exe, accion + " \"" + bloque + "\" -password " + clave);
        for (int i = 0; i < 5; i++)
        {
            if (Activo(exe, bloque) == esperado) return;
            Thread.Sleep(500);
        }
        throw new Exception("Cold Turkey no " + (esperado ? "activó" : "desactivó") + " «" + bloque + "». " + r);
    }

    public static void Cerrar(string exe, string bloque, string clave) { Cambiar(exe, bloque, "-start", clave, true); }
    public static void Abrir(string exe, string bloque, string clave) { Cambiar(exe, bloque, "-stop", clave, false); }
}

// Con una sesión en curso, Windows abre Estudio al iniciar sesión: la espera solo corre con el programa abierto.
public static class Arranque
{
    static readonly bool prueba = Environment.GetEnvironmentVariable("ESTUDIO_HOME") != null;
    static readonly string clave = prueba ? @"Software\Estudio-pruebas" : @"Software\Microsoft\Windows\CurrentVersion\Run";
    static readonly string nombre = prueba ? Path.GetFileName(Disco.Dir) : "Estudio";

    public static void Ajustar(bool activo) { Poner(nombre, "", activo); }
    public static void AjustarWidget(bool activo) { Poner(nombre + " widget", " --widget", activo); }

    static void Poner(string n, string opcion, bool activo)
    {
        using (var k = Registry.CurrentUser.CreateSubKey(clave))
        {
            if (activo) k.SetValue(n, "\"" + System.Reflection.Assembly.GetExecutingAssembly().Location + "\"" + opcion);
            else k.DeleteValue(n, false);
        }
    }
}

public static class Notas
{
    const string Ini = "%% estudio:inicio (esta parte la reescribe el programa) %%";
    const string Fin = "%% estudio:fin %%";

    public static string Carpeta(Config c)
    {
        if (!Directory.Exists(c.Vault)) throw new DirectoryNotFoundException("No encuentro el vault en " + c.Vault);
        string d = Path.Combine(c.Vault, c.Carpeta);
        Directory.CreateDirectory(d);
        return d;
    }

    public static string NuevaRuta(Config c)
    {
        string b = Path.Combine(Carpeta(c), "Sesión " + DateTime.Now.ToString("yyyy-MM-dd HHmm"));
        string r = b + ".md";
        for (int i = 2; File.Exists(r); i++) r = b + " (" + i + ").md";
        return r;
    }

    public static void GuardarSesion(Sesion s, string estado)
    {
        var sb = new StringBuilder();
        sb.Append(Ini + "\n");
        sb.Append("**Estado:** " + estado + " · **Empezó:** " + s.Inicio.ToLocalTime().ToString("yyyy-MM-dd HH:mm")
            + " · **Bloqueo:** " + s.Bloque + "\n\n## Tareas\n\n");
        foreach (var t in s.Tareas) sb.Append((t.Hecha ? "- [x] " : "- [ ] ") + t.Texto + "\n");
        sb.Append("\n## Se me vino a la cabeza\n\n");
        foreach (var i in s.Ideas) sb.Append("- " + i + "\n");
        sb.Append(Fin);
        string nuevo = sb.ToString(), texto = nuevo + "\n";
        if (File.Exists(s.Nota))
        {
            string viejo = File.ReadAllText(s.Nota);
            int a = viejo.IndexOf(Ini, StringComparison.Ordinal);
            int z = a < 0 ? -1 : viejo.IndexOf(Fin, a, StringComparison.Ordinal);
            texto = z >= 0 ? viejo.Substring(0, a) + nuevo + viejo.Substring(z + Fin.Length)
                           : viejo.TrimEnd() + "\n\n" + nuevo + "\n";
            if (texto == viejo) return;
        }
        Disco.Escribir(s.Nota, texto, null);
    }

    public static void Abrir(Config c, string ruta)
    {
        if (Directory.Exists(Path.Combine(c.Vault, ".obsidian"))) Process.Start("obsidian://open?path=" + Uri.EscapeDataString(ruta));
        else Process.Start("notepad.exe", "\"" + ruta + "\"");
    }

    public static string RutaInbox(Config c) { return Path.Combine(Carpeta(c), "Inbox.md"); }

    public static void AgregarInbox(Config c, string idea, string nota)
    {
        string ruta = RutaInbox(c);
        string previo = File.Exists(ruta) ? File.ReadAllText(ruta) : "";
        string linea = "- [ ] " + idea + " · " + DateTime.Now.ToString("yyyy-MM-dd")
            + (nota == null ? "" : " · [[" + Path.GetFileNameWithoutExtension(nota) + "]]") + "\n";
        File.AppendAllText(ruta, (previo == "" || previo.EndsWith("\n") ? "" : "\n") + linea, new UTF8Encoding(false));
    }
}

// La lista de tareas: un archivo común de Obsidian. Se toca solo el renglón que cambia; el resto queda como esté.
public static class Lista
{
    static readonly Regex renglon = new Regex(@"^(\s*[-*+] \[)([ xX])(\] +)(.*\S)\s*$");
    static readonly Regex sello = new Regex(@"\s*✅\s*(\d{4}-\d{2}-\d{2})");   // la marca del plugin Tasks

    public class Item { public string Texto; public bool Hecha; public string Fecha; }

    public static string Ruta(Config c) { return Path.Combine(Notas.Carpeta(c), "Tareas.md"); }

    static Item Entender(string linea)
    {
        var m = renglon.Match(linea);
        if (!m.Success) return null;
        var f = sello.Match(m.Groups[4].Value);
        string t = sello.Replace(m.Groups[4].Value, "").Trim();
        return t == "" ? null : new Item { Texto = t, Hecha = m.Groups[2].Value != " ", Fecha = f.Success ? f.Groups[1].Value : null };
    }

    public static List<Item> Leer(Config c)
    {
        string r = Ruta(c);
        return File.Exists(r) ? File.ReadAllLines(r).Select(Entender).Where(i => i != null).ToList() : new List<Item>();
    }

    static void Cambiar(Config c, Func<List<string>, bool> cambio)
    {
        // El widget y Estudio son dos procesos, y Dropbox u Obsidian pueden tener el archivo tomado un instante.
        using (var m = new Mutex(false, Programa.Nombre("lista")))
        {
            bool mio;
            try { mio = m.WaitOne(2000); } catch (AbandonedMutexException) { mio = true; }
            if (!mio) throw new IOException("La lista de tareas está ocupada. Probá de nuevo.");
            try
            {
                for (int i = 1; ; i++)
                {
                    try
                    {
                        string r = Ruta(c), viejo = File.Exists(r) ? File.ReadAllText(r) : "";
                        var l = viejo.Split('\n').ToList();
                        if (cambio(l)) Disco.Escribir(r, string.Join("\n", l), null);
                        return;
                    }
                    catch (IOException) { if (i == 4) throw; }
                    Thread.Sleep(100);
                }
            }
            finally { m.ReleaseMutex(); }
        }
    }

    static int Buscar(List<string> l, string texto, bool hecha)
    {
        return l.FindIndex(x => { var i = Entender(x); return i != null && i.Texto == texto && i.Hecha == hecha; });
    }

    // Si la tarea no está en la lista, no hace nada.
    public static void Marcar(Config c, string texto, bool hecha)
    {
        Cambiar(c, l =>
        {
            int n = Buscar(l, texto, !hecha);
            if (n < 0) return false;
            string fin = l[n].EndsWith("\r") ? "\r" : "";
            var m = renglon.Match(l[n]);
            l[n] = m.Groups[1].Value + (hecha ? "x" : " ") + m.Groups[3].Value + sello.Replace(m.Groups[4].Value, "")
                + (hecha ? " ✅ " + DateTime.Now.ToString("yyyy-MM-dd") : "") + fin;
            return true;
        });
    }

    public static void Agregar(Config c, string texto)
    {
        Cambiar(c, l =>
        {
            if (Buscar(l, texto, false) >= 0) return false;
            string fin = l.Count > 1 && l[0].EndsWith("\r") ? "\r" : "";
            int n = l.FindLastIndex(x => Entender(x) != null);
            if (n < 0) { n = l.Count - 1; if (l[n].Trim() != "") { l[n] += fin; l.Add(""); n++; } l.Insert(n, "- [ ] " + texto + fin); return true; }
            if (n == l.Count - 1) { l[n] += fin; l.Add(""); }
            l.Insert(n + 1, "- [ ] " + texto + fin);
            return true;
        });
    }

    public static void Quitar(Config c, string texto, bool hecha)
    {
        Cambiar(c, l => { int n = Buscar(l, texto, hecha); if (n < 0) return false; l.RemoveAt(n); return true; });
    }
}

// Combinación de teclas global. Funciona mientras el programa está abierto, aunque esté minimizado.
public static class Atajo
{
    [DllImport("user32.dll")] static extern bool RegisterHotKey(IntPtr h, int id, uint mod, uint tecla);
    [DllImport("user32.dll")] public static extern IntPtr GetForegroundWindow();
    [DllImport("user32.dll")] public static extern bool SetForegroundWindow(IntPtr h);
    const int WM_HOTKEY = 0x312, Id = 1;
    const uint SinRepetir = 0x4000;

    // Devuelve el problema, o null si quedó registrado.
    public static string Registrar(Window w, string combo, Action alUsar)
    {
        uint mod = SinRepetir;
        Key tecla = Key.None;
        foreach (string p in combo.Split('+').Select(x => x.Trim()))
        {
            string m = p.ToLowerInvariant();
            if (m == "alt") mod |= 1;
            else if (m == "ctrl") mod |= 2;
            else if (m == "shift") mod |= 4;
            else if (m == "win") mod |= 8;
            else if (tecla != Key.None || !Enum.TryParse(p, true, out tecla)) return "El atajo «" + combo + "» de config.json no es válido.";
        }
        if (tecla == Key.None || mod == SinRepetir) return "El atajo «" + combo + "» de config.json no es válido.";
        var fuente = HwndSource.FromHwnd(new WindowInteropHelper(w).Handle);
        if (!RegisterHotKey(fuente.Handle, Id, mod, (uint)KeyInterop.VirtualKeyFromKey(tecla)))
            return combo + " ya lo usa otro programa. Podés cambiarlo en config.json.";
        fuente.AddHook((IntPtr h, int msg, IntPtr wp, IntPtr lp, ref bool listo) =>
        {
            if (msg == WM_HOTKEY && wp.ToInt32() == Id) { listo = true; alUsar(); }
            return IntPtr.Zero;
        });
        return null;
    }
}

public static class Programas
{
    [StructLayout(LayoutKind.Sequential)] struct Medida { public int An, Al; }
    [ComImport, Guid("bcc18b79-ba16-442f-80c4-8a59c30c463b"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    interface IImagen { [PreserveSig] int GetImage(Medida m, int f, out IntPtr bmp); }
    [DllImport("shell32.dll", CharSet = CharSet.Unicode, PreserveSig = false)]
    static extern void SHCreateItemFromParsingName(string n, IntPtr c, [In, MarshalAs(UnmanagedType.LPStruct)] Guid g, [MarshalAs(UnmanagedType.Interface)] out IImagen i);
    [DllImport("gdi32.dll")] static extern bool DeleteObject(IntPtr h);
    [DllImport("kernel32.dll")] static extern IntPtr OpenProcess(uint a, bool h, uint pid);
    [DllImport("kernel32.dll")] static extern bool CloseHandle(IntPtr h);
    [DllImport("kernel32.dll", CharSet = CharSet.Unicode)] static extern int GetPackageFamilyName(IntPtr p, ref int n, StringBuilder s);

    public static readonly App Explorador = new App { Nombre = "Explorador", Id = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.Windows), "explorer.exe"), Proceso = "explorer" };

    // Lo que siempre puede mostrar una ventana: el sistema y lo que hace falta para la salida de emergencia.
    static readonly HashSet<string> sistema = new HashSet<string>(StringComparer.OrdinalIgnoreCase)
    {
        "explorer", "powershell", "pwsh", "cmd", "conhost", "OpenConsole", "WindowsTerminal", "notepad", "Taskmgr", "SystemSettings", "Cold Turkey Blocker",
        "LockApp", "LogonUI", "consent", "CredentialUIBroker", "SearchHost", "StartMenuExperienceHost", "ShellExperienceHost", "ShellHost", "TextInputHost",
        "SnippingTool", "ScreenClippingHost", "osk", "Narrator", "Magnify", "dwm", "WerFault", "csrss"
    };

    // Todo lo que figura en Inicio. Tarda cerca de un segundo, así que va en su hilo.
    public static Task<List<App>> Catalogo()
    {
        var fin = new TaskCompletionSource<List<App>>();
        var t = new Thread(() =>
        {
            try
            {
                var r = new List<App>();
                dynamic shell = Activator.CreateInstance(Type.GetTypeFromProgID("Shell.Application"));
                foreach (dynamic i in shell.NameSpace("shell:AppsFolder").Items())
                {
                    string nombre = i.Name, id = i.Path;
                    string destino = i.ExtendedProperty("System.Link.TargetParsingPath") as string, args = i.ExtendedProperty("System.Link.Arguments") as string;
                    string proceso = null;
                    if (destino != null && destino.EndsWith(".exe", StringComparison.OrdinalIgnoreCase))
                    {
                        var m = Regex.Match(args ?? "", "--processStart[ =]\"?([^\"]+?)\\.exe", RegexOptions.IgnoreCase);
                        proceso = m.Success ? m.Groups[1].Value : Path.GetFileNameWithoutExtension(destino);
                    }
                    else if (!id.Contains("!")) continue;   // páginas web, ayudas y demás
                    r.Add(new App { Nombre = nombre, Id = id, Proceso = proceso });
                }
                fin.SetResult(r.OrderBy(a => a.Nombre, StringComparer.CurrentCultureIgnoreCase).ToList());
            }
            catch (Exception ex) { fin.SetException(ex); }
        });
        t.IsBackground = true;
        t.SetApartmentState(ApartmentState.STA);
        t.Start();
        return fin.Task;
    }

    [DllImport("shlwapi.dll", CharSet = CharSet.Unicode)]
    static extern int AssocQueryString(uint opciones, int dato, string protocolo, string extra, StringBuilder salida, ref uint largo);

    static string Asociado(int dato)
    {
        uint n = 1024;
        var b = new StringBuilder((int)n);
        return AssocQueryString(0x1000, dato, "https", null, b, ref n) == 0 ? b.ToString() : "";   // 0x1000: es un protocolo
    }

    // El navegador predeterminado. Se le pregunta a Windows: la clave UserChoice del registro puede quedar vieja en Windows 11.
    public static App Navegador(List<App> todos)
    {
        string id = Asociado(21), exe = Asociado(2);   // identificador de la aplicación, y su .exe
        string n = Path.GetFileNameWithoutExtension(exe);
        return todos.FirstOrDefault(x => id != "" && x.Id == id)
            ?? todos.FirstOrDefault(x => n != "" && n.Equals(x.Proceso, StringComparison.OrdinalIgnoreCase))
            ?? (exe == "" ? null : DesdeRuta(exe));
    }

    public static App DesdeRuta(string t)
    {
        t = t.Trim().Trim('"');
        if (!t.EndsWith(".exe", StringComparison.OrdinalIgnoreCase) || !File.Exists(t)) return null;
        string n = Path.GetFileNameWithoutExtension(t);
        return new App { Nombre = n, Id = Path.GetFullPath(t), Proceso = n };
    }

    public static bool Es(App a, uint pid, string proceso)
    {
        if (a.Proceso != null) return a.Proceso.Equals(proceso, StringComparison.OrdinalIgnoreCase);
        IntPtr p = OpenProcess(0x1000, false, pid);
        if (p == IntPtr.Zero) return false;
        try
        {
            int n = 256;
            var s = new StringBuilder(n);
            return GetPackageFamilyName(p, ref n, s) == 0 && a.Id.StartsWith(s + "!", StringComparison.OrdinalIgnoreCase);
        }
        finally { CloseHandle(p); }
    }

    public static bool Permitido(List<App> l, uint pid, string proceso)
    {
        return sistema.Contains(proceso) || l.Any(a => Es(a, pid, proceso));
    }

    public static void Lanzar(App a)
    {
        if (File.Exists(a.Id)) Process.Start(a.Id);
        else Process.Start("explorer.exe", "shell:AppsFolder\\" + a.Id);
    }

    public static BitmapSource Icono(App a, int lado)
    {
        IntPtr h = IntPtr.Zero;
        try
        {
            IImagen i;
            SHCreateItemFromParsingName(File.Exists(a.Id) ? a.Id : "shell:AppsFolder\\" + a.Id, IntPtr.Zero, typeof(IImagen).GUID, out i);
            if (i.GetImage(new Medida { An = lado, Al = lado }, 4, out h) != 0) return null;
            var b = Imaging.CreateBitmapSourceFromHBitmap(h, IntPtr.Zero, Int32Rect.Empty, BitmapSizeOptions.FromEmptyOptions());
            // La conversión descarta la transparencia aunque los datos la traen: se rearma con ella.
            int paso = b.PixelWidth * 4;
            byte[] px = new byte[paso * b.PixelHeight];
            b.CopyPixels(px, paso, 0);
            return BitmapSource.Create(b.PixelWidth, b.PixelHeight, 96, 96, PixelFormats.Pbgra32, null, px, paso);
        }
        catch (Exception) { return null; }
        finally { if (h != IntPtr.Zero) DeleteObject(h); }
    }
}

// La PC "vacía": esconde la barra de tareas, tapa el escritorio y filtra la tecla Windows.
// No cambia ninguna configuración: si el programa muere, reabrirlo, reiniciar el Explorador o la PC devuelve todo.
public static class Vacio
{
    delegate IntPtr Gancho(int n, IntPtr w, IntPtr l);
    delegate bool PorVentana(IntPtr h, IntPtr l);
    [DllImport("user32.dll", CharSet = CharSet.Unicode)] static extern IntPtr FindWindowEx(IntPtr padre, IntPtr tras, string clase, string titulo);
    [DllImport("user32.dll", CharSet = CharSet.Unicode)] static extern int GetClassName(IntPtr h, StringBuilder s, int n);
    [DllImport("user32.dll")] static extern int GetWindowTextLength(IntPtr h);
    [DllImport("user32.dll")] static extern bool ShowWindowAsync(IntPtr h, int modo);
    [DllImport("user32.dll")] static extern bool IsWindowVisible(IntPtr h);
    [DllImport("user32.dll")] static extern bool IsIconic(IntPtr h);
    [DllImport("user32.dll")] static extern bool EnumWindows(PorVentana f, IntPtr l);
    [DllImport("user32.dll")] static extern uint GetWindowThreadProcessId(IntPtr h, out uint pid);
    [DllImport("user32.dll")] static extern int GetWindowLong(IntPtr h, int i);
    [DllImport("user32.dll")] static extern int SetWindowLong(IntPtr h, int i, int v);
    [DllImport("user32.dll")] static extern bool SetWindowPos(IntPtr h, IntPtr tras, int x, int y, int an, int al, uint f);
    [DllImport("user32.dll")] static extern int GetSystemMetrics(int i);
    [DllImport("user32.dll")] static extern IntPtr SetWindowsHookEx(int tipo, Gancho f, IntPtr mod, uint hilo);
    [DllImport("user32.dll")] static extern bool UnhookWindowsHookEx(IntPtr g);
    [DllImport("user32.dll")] static extern IntPtr CallNextHookEx(IntPtr g, int n, IntPtr w, IntPtr l);
    [DllImport("user32.dll")] static extern short GetAsyncKeyState(int k);
    [DllImport("user32.dll")] static extern void keybd_event(byte k, byte s, uint f, UIntPtr e);
    [DllImport("kernel32.dll", CharSet = CharSet.Unicode)] static extern IntPtr GetModuleHandle(string n);
    [DllImport("dwmapi.dll")] static extern int DwmGetWindowAttribute(IntPtr h, int a, out int v, int n);

    [DllImport("user32.dll")] static extern bool EnumChildWindows(IntPtr h, PorVentana f, IntPtr l);

    static Window telon, barra;
    static TextBlock textoBarra;
    static List<App> permitidos;     // null: no se filtra
    static TextBlock avisoTelon;
    static DateTime hastaAviso;
    static IntPtr hTelon;
    static Dispatcher hiloTeclas;
    static bool win;

    static IEnumerable<IntPtr> Barras()
    {
        foreach (string clase in new[] { "Shell_TrayWnd", "Shell_SecondaryTrayWnd" })
            for (IntPtr h = FindWindowEx(IntPtr.Zero, IntPtr.Zero, clase, null); h != IntPtr.Zero; h = FindWindowEx(IntPtr.Zero, h, clase, null))
                yield return h;
    }

    public static void Poner(Action alTocar, Action alDespejar, List<App> programas)
    {
        if (telon != null) return;
        permitidos = programas;
        telon = new Window
        {
            Title = "Estudio: fondo", WindowStyle = WindowStyle.None, ResizeMode = ResizeMode.NoResize, ShowInTaskbar = false, ShowActivated = false,
            Background = new SolidColorBrush(Color.FromRgb(0x16, 0x21, 0x1D)), WindowStartupLocation = WindowStartupLocation.Manual, Left = 0, Top = 0, Width = 10, Height = 10
        };
        telon.SourceInitialized += (o, e) =>
        {
            hTelon = new WindowInteropHelper(telon).Handle;
            SetWindowLong(hTelon, -20, GetWindowLong(hTelon, -20) | 0x80 | 0x08000000);   // fuera de Alt+Tab, sin tomar el foco
            HwndSource.FromHwnd(hTelon).AddHook((IntPtr h, int msg, IntPtr w, IntPtr l, ref bool listo) =>
            {
                if (msg != 0x21) return IntPtr.Zero;   // WM_MOUSEACTIVATE: un clic no lo trae adelante
                listo = true;
                return new IntPtr(3);
            });
        };
        telon.MouseLeftButtonUp += (o, e) => alDespejar();
        if (programas != null) telon.Content = Accesos(programas);
        telon.Closing += (o, e) => { e.Cancel = telon != null; };
        telon.Show();
        PonerBarra(alTocar);
        Mantener();
        // En su propio hilo: si la ventana se demora, el teclado de toda la PC no espera.
        var t = new Thread(() =>
        {
            hiloTeclas = Dispatcher.CurrentDispatcher;
            Gancho f = null;
            IntPtr g = IntPtr.Zero;
            f = (n, w, l) => n >= 0 && Frenar(w.ToInt32(), Marshal.ReadInt32(l)) ? new IntPtr(1) : CallNextHookEx(g, n, w, l);
            g = SetWindowsHookEx(13, f, GetModuleHandle(null), 0);
            Dispatcher.Run();
            UnhookWindowsHookEx(g);
            GC.KeepAlive(f);
        });
        t.IsBackground = true;
        t.SetApartmentState(ApartmentState.STA);
        t.Start();
    }

    // Ocupa el lugar de la barra de tareas, que Windows sigue reservando: una ventana maximizada no queda tapada.
    static double AltoBarra { get { return Math.Max(44, SystemParameters.PrimaryScreenHeight - SystemParameters.WorkArea.Bottom); } }

    static void PonerBarra(Action alTocar)
    {
        textoBarra = new TextBlock { Text = "Lista de tareas", Foreground = new SolidColorBrush(Color.FromRgb(0x20, 0x30, 0x2B)), FontFamily = new FontFamily("Segoe UI"),
            FontSize = 14, FontWeight = FontWeights.SemiBold, HorizontalAlignment = HorizontalAlignment.Center, VerticalAlignment = VerticalAlignment.Center };
        var caja = new Border { Background = Brushes.White, BorderBrush = new SolidColorBrush(Color.FromRgb(0x1F, 0x5C, 0x4A)), BorderThickness = new Thickness(2), CornerRadius = new CornerRadius(8), Child = textoBarra };
        var b = new Button { Focusable = false, Cursor = Cursors.Hand, Content = caja };
        b.Template = (ControlTemplate)XamlReader.Parse("<ControlTemplate TargetType='Button' xmlns='http://schemas.microsoft.com/winfx/2006/xaml/presentation'><ContentPresenter/></ControlTemplate>");
        AutomationProperties.SetName(b, "Lista de tareas de Estudio");
        b.MouseEnter += (o, e) => { caja.Background = new SolidColorBrush(Color.FromRgb(0xDC, 0xE5, 0xE0)); };
        b.MouseLeave += (o, e) => { caja.Background = Brushes.White; };
        b.Click += (o, e) => alTocar();
        barra = new Window
        {
            Title = "Estudio: barra", WindowStyle = WindowStyle.None, ResizeMode = ResizeMode.NoResize, ShowInTaskbar = false, ShowActivated = false, Topmost = true,
            AllowsTransparency = true, Background = Brushes.Transparent, WindowStartupLocation = WindowStartupLocation.Manual, Width = 240, Height = 36, Content = b
        };
        barra.SourceInitialized += (o, e) =>
        {
            IntPtr h = new WindowInteropHelper(barra).Handle;
            SetWindowLong(h, -20, GetWindowLong(h, -20) | 0x80 | 0x08000000);   // fuera de Alt+Tab, sin tomar el foco
        };
        barra.Closing += (o, e) => { e.Cancel = barra != null; };
        Ubicar();
        barra.Show();
    }

    static void Ubicar()
    {
        barra.Left = (SystemParameters.PrimaryScreenWidth - barra.Width) / 2;
        barra.Top = SystemParameters.PrimaryScreenHeight - (AltoBarra + barra.Height) / 2;
    }

    public static void Contar(string t) { if (textoBarra != null) textoBarra.Text = "Lista de tareas · " + t; }

    static UIElement Accesos(List<App> programas)
    {
        // El fondo abarca todos los monitores; los íconos van en el principal.
        var todo = new Grid { Margin = new Thickness(28 - SystemParameters.VirtualScreenLeft, 28 - SystemParameters.VirtualScreenTop, 0, 0),
            HorizontalAlignment = HorizontalAlignment.Left, VerticalAlignment = VerticalAlignment.Top, Height = SystemParameters.PrimaryScreenHeight - AltoBarra - 56 };
        var claro = new SolidColorBrush(Color.FromRgb(0xDC, 0xE5, 0xE0));
        var iconos = new WrapPanel { Orientation = Orientation.Vertical, VerticalAlignment = VerticalAlignment.Top, MaxHeight = todo.Height - 50 };
        foreach (App x in new[] { Programas.Explorador }.Concat(programas))
        {
            App app = x;
            var pila = new StackPanel { Width = 96, Background = Brushes.Transparent, Margin = new Thickness(0, 0, 8, 18), Cursor = Cursors.Hand };
            pila.Children.Add(new Image { Source = Programas.Icono(app, 96), Width = 48, Height = 48, Margin = new Thickness(0, 6, 0, 6) });
            pila.Children.Add(new TextBlock { Text = app.Nombre, Foreground = claro, FontFamily = new FontFamily("Segoe UI"), FontSize = 13,
                TextAlignment = TextAlignment.Center, TextWrapping = TextWrapping.Wrap });
            var b = new Button { Focusable = false, Content = pila };
            b.Template = (ControlTemplate)XamlReader.Parse("<ControlTemplate TargetType='Button' xmlns='http://schemas.microsoft.com/winfx/2006/xaml/presentation'><ContentPresenter/></ControlTemplate>");
            AutomationProperties.SetName(b, app.Nombre);
            b.MouseEnter += (o, e) => { pila.Opacity = 0.7; };
            b.MouseLeave += (o, e) => { pila.Opacity = 1; };
            b.Click += (o, e) =>
            {
                try { if (!Traer(app)) { Avisar("Abriendo " + app.Nombre + "…"); Programas.Lanzar(app); } }
                catch (Exception ex) { Avisar("No pude abrir " + app.Nombre + ": " + ex.Message); }
            };
            iconos.Children.Add(b);
        }
        todo.Children.Add(iconos);
        avisoTelon = new TextBlock { Foreground = claro, FontFamily = new FontFamily("Segoe UI"), FontSize = 14, VerticalAlignment = VerticalAlignment.Bottom };
        todo.Children.Add(avisoTelon);
        return todo;
    }

    static void Avisar(string t)
    {
        if (avisoTelon == null) return;
        avisoTelon.Text = t;
        hastaAviso = DateTime.UtcNow.AddSeconds(8);
    }

    // Las ventanas de programas, incluidas las minimizadas, de adelante hacia atrás.
    static List<IntPtr> VentanasAjenas()
    {
        uint yo = (uint)Process.GetCurrentProcess().Id;
        var r = new List<IntPtr>();
        EnumWindows((h, l) =>
        {
            uint pid; int oculta;
            GetWindowThreadProcessId(h, out pid);
            if (pid == yo || !IsWindowVisible(h) || GetWindowTextLength(h) == 0 || (GetWindowLong(h, -20) & 0x80) != 0) return true;
            if (DwmGetWindowAttribute(h, 14, out oculta, 4) == 0 && oculta != 0) return true;
            string c = Clase(h);
            if (c != "Progman" && c != "WorkerW") r.Add(h);
            return true;
        }, IntPtr.Zero);
        return r;
    }

    static string Clase(IntPtr h)
    {
        var s = new StringBuilder(100);
        GetClassName(h, s, 100);
        return s.ToString();
    }

    // Las aplicaciones de la tienda pueden mostrarse dentro de ApplicationFrameHost: ahí cuenta el proceso de adentro.
    static string Duenio(IntPtr h, out uint pid)
    {
        uint p;
        GetWindowThreadProcessId(h, out p);
        try
        {
            string n;
            using (var q = Process.GetProcessById((int)p)) n = q.ProcessName;
            if (n == "ApplicationFrameHost")
            {
                uint marco = p;
                EnumChildWindows(h, (c, l) => { uint x; GetWindowThreadProcessId(c, out x); if (x != marco) p = x; return p == marco; }, IntPtr.Zero);
                if (p != marco) using (var q = Process.GetProcessById((int)p)) n = q.ProcessName;
            }
            pid = p;
            return n;
        }
        catch (Exception) { pid = p; return null; }   // se cerró mientras tanto
    }

    static void FiltrarVentanas()
    {
        foreach (IntPtr h in VentanasAjenas())
        {
            if (IsIconic(h)) continue;
            uint pid;
            string n = Duenio(h, out pid);
            if (n == null || Programas.Permitido(permitidos, pid, n)) continue;
            ShowWindowAsync(h, h == Atajo.GetForegroundWindow() ? 6 : 7);
            Avisar(n + " no está entre los programas de esta sesión.");
        }
    }

    static bool Traer(App a)
    {
        foreach (IntPtr h in VentanasAjenas())
        {
            uint pid;
            string n = Duenio(h, out pid);
            if (n == null || !Programas.Es(a, pid, n)) continue;
            if (a == Programas.Explorador && Clase(h) != "CabinetWClass") continue;
            if (IsIconic(h)) ShowWindowAsync(h, 9);
            Atajo.SetForegroundWindow(h);
            return true;
        }
        return false;
    }

    static bool Abajo(int k) { return (GetAsyncKeyState(k) & 0x8000) != 0; }

    // Win+D muestra el fondo. Quedan Win+E (Explorador), Win+L, Win+flechas, Win+Shift+S, Win+V y Win+Espacio. Alt+Tab y Ctrl+Shift+Esc no se tocan.
    static bool Frenar(int msg, int k)
    {
        bool baja = msg == 0x100 || msg == 0x104;
        if (k == 0x5B || k == 0x5C)
        {
            // Inicio se abre al soltar Windows sin haber tocado otra tecla. Lo que se envía desde acá
            // llega antes que la tecla en curso, así que el relleno va al soltarla y no al apretarla.
            if (!baja) { keybd_event(0xE8, 0, 0, UIntPtr.Zero); keybd_event(0xE8, 0, 2, UIntPtr.Zero); }
            win = baja;
            return false;
        }
        if (!baja) return false;
        if (k == 0x1B) return Abajo(0x11) && !Abajo(0x10);   // Ctrl+Esc también abre Inicio
        if (!win || !(Abajo(0x5B) || Abajo(0x5C))) { win = false; return false; }
        if (k == 0x4C) { win = false; return false; }          // al bloquear la PC no llega el aviso de que se soltó
        bool ctrl = Abajo(0x11);
        if (k == 0x44 && !ctrl) { Application.Current.Dispatcher.BeginInvoke(new Action(MinimizarTodo)); return true; }
        bool pasa = k == 0xE8 || (k >= 0x10 && k <= 0x12) || (k >= 0xA0 && k <= 0xA5) || k == 0x45 || k == 0x56 || k == 0x20
            || (k >= 0x25 && k <= 0x28 && !ctrl) || (k == 0x53 && Abajo(0x10));
        return !pasa;
    }

    // Se repite cada segundo: el Explorador puede volver a mostrar la barra, y los monitores pueden cambiar.
    public static void Mantener()
    {
        if (telon == null) return;
        foreach (IntPtr h in Barras()) if (IsWindowVisible(h)) ShowWindowAsync(h, 0);
        if (permitidos != null) FiltrarVentanas();
        if (avisoTelon != null && DateTime.UtcNow > hastaAviso) avisoTelon.Text = "";
        SetWindowPos(hTelon, new IntPtr(1), GetSystemMetrics(76), GetSystemMetrics(77), GetSystemMetrics(78), GetSystemMetrics(79), 0x10);
        Ubicar();
        SetWindowPos(new WindowInteropHelper(barra).Handle, new IntPtr(-1), 0, 0, 0, 0, 0x13);   // siempre adelante, sin moverla ni activarla
    }

    public static void Quitar()
    {
        if (hiloTeclas != null) { hiloTeclas.BeginInvokeShutdown(DispatcherPriority.Send); hiloTeclas = null; }
        win = false;
        permitidos = null; avisoTelon = null;
        foreach (IntPtr h in Barras()) if (!IsWindowVisible(h)) ShowWindowAsync(h, 8);
        if (telon != null) { var t = telon; telon = null; t.Close(); }
        if (barra != null) { var t = barra; barra = null; textoBarra = null; t.Close(); }
    }

    public static void MinimizarTodo()
    {
        foreach (IntPtr h in VentanasAjenas()) if (!IsIconic(h)) ShowWindowAsync(h, 7);
    }
}

public class Ventana
{
    public const string Xaml = @"
<Window xmlns='http://schemas.microsoft.com/winfx/2006/xaml/presentation' xmlns:x='http://schemas.microsoft.com/winfx/2006/xaml'
  Title='Estudio' Width='460' Height='800' MinWidth='380' MinHeight='620' WindowStartupLocation='CenterScreen'
  Background='#F5F6F3' Foreground='#20302B' FontFamily='Segoe UI' FontSize='14' UseLayoutRounding='True'>
  <Window.Resources>
    <Style TargetType='Button'>
      <Setter Property='Foreground' Value='#1F5C4A'/><Setter Property='Background' Value='Transparent'/>
      <Setter Property='BorderBrush' Value='#9DB5AB'/><Setter Property='BorderThickness' Value='1'/>
      <Setter Property='Padding' Value='14,8'/><Setter Property='Cursor' Value='Hand'/>
      <Setter Property='Template'><Setter.Value><ControlTemplate TargetType='Button'>
        <Border x:Name='b' CornerRadius='8' Padding='{TemplateBinding Padding}' Background='{TemplateBinding Background}'
          BorderBrush='{TemplateBinding BorderBrush}' BorderThickness='{TemplateBinding BorderThickness}'>
          <ContentPresenter HorizontalAlignment='Center' VerticalAlignment='Center'/></Border>
        <ControlTemplate.Triggers>
          <Trigger Property='IsMouseOver' Value='True'><Setter TargetName='b' Property='Opacity' Value='0.8'/></Trigger>
          <Trigger Property='IsKeyboardFocused' Value='True'><Setter TargetName='b' Property='BorderBrush' Value='#20302B'/></Trigger>
          <Trigger Property='IsEnabled' Value='False'><Setter TargetName='b' Property='Opacity' Value='0.4'/></Trigger>
        </ControlTemplate.Triggers></ControlTemplate></Setter.Value></Setter>
    </Style>
    <Style TargetType='ToggleButton'>
      <Setter Property='Foreground' Value='#1F5C4A'/><Setter Property='Cursor' Value='Hand'/><Setter Property='Margin' Value='0,0,6,6'/>
      <Setter Property='Template'><Setter.Value><ControlTemplate TargetType='ToggleButton'>
        <Border x:Name='b' CornerRadius='12' Padding='11,4' Background='Transparent' BorderBrush='#9DB5AB' BorderThickness='1'><ContentPresenter/></Border>
        <ControlTemplate.Triggers>
          <Trigger Property='IsChecked' Value='True'><Setter TargetName='b' Property='Background' Value='#1F5C4A'/><Setter Property='Foreground' Value='White'/></Trigger>
          <Trigger Property='IsKeyboardFocused' Value='True'><Setter TargetName='b' Property='BorderBrush' Value='#20302B'/></Trigger>
        </ControlTemplate.Triggers></ControlTemplate></Setter.Value></Setter>
    </Style>
    <Style TargetType='TextBox'>
      <Setter Property='MaxLength' Value='500'/><Setter Property='Foreground' Value='#20302B'/>
      <Setter Property='Template'><Setter.Value><ControlTemplate TargetType='TextBox'>
        <Border x:Name='b' CornerRadius='8' Background='White' BorderBrush='#C9D6D0' BorderThickness='1'>
          <Grid Margin='9,8'>
            <TextBlock x:Name='guia' Margin='2,0,0,0' Text='{TemplateBinding Tag}' Foreground='#66776F' TextTrimming='CharacterEllipsis' Visibility='Collapsed' IsHitTestVisible='False'/>
            <ScrollViewer x:Name='PART_ContentHost'/>
          </Grid></Border>
        <ControlTemplate.Triggers>
          <Trigger Property='Text' Value=''><Setter TargetName='guia' Property='Visibility' Value='Visible'/></Trigger>
          <Trigger Property='IsKeyboardFocused' Value='True'><Setter TargetName='b' Property='BorderBrush' Value='#1F5C4A'/></Trigger>
        </ControlTemplate.Triggers></ControlTemplate></Setter.Value></Setter>
    </Style>
    <Style TargetType='CheckBox'>
      <Setter Property='Cursor' Value='Hand'/><Setter Property='Foreground' Value='#20302B'/>
      <Setter Property='Template'><Setter.Value><ControlTemplate TargetType='CheckBox'>
        <DockPanel Background='Transparent'>
          <Border x:Name='b' DockPanel.Dock='Left' Width='20' Height='20' CornerRadius='6' Background='White' BorderBrush='#7F9A8F' BorderThickness='1.5' VerticalAlignment='Top' Margin='0,1,10,0'>
            <Path x:Name='tilde' Data='M4,8.5 L7.2,11.7 L13,5.5' Stroke='White' StrokeThickness='2' StrokeStartLineCap='Round' StrokeEndLineCap='Round' Visibility='Hidden'/>
          </Border>
          <ContentPresenter/>
        </DockPanel>
        <ControlTemplate.Triggers>
          <Trigger Property='IsMouseOver' Value='True'><Setter TargetName='b' Property='BorderBrush' Value='#1F5C4A'/></Trigger>
          <Trigger Property='IsKeyboardFocused' Value='True'><Setter TargetName='b' Property='BorderBrush' Value='#20302B'/></Trigger>
          <Trigger Property='IsChecked' Value='True'><Setter TargetName='b' Property='Background' Value='#1F5C4A'/><Setter TargetName='tilde' Property='Visibility' Value='Visible'/></Trigger>
        </ControlTemplate.Triggers></ControlTemplate></Setter.Value></Setter>
    </Style>
    <Style TargetType='ProgressBar'>
      <Setter Property='Template'><Setter.Value><ControlTemplate TargetType='ProgressBar'>
        <Grid><Border x:Name='PART_Track' CornerRadius='3' Background='#DCE5E0'/>
          <Border x:Name='PART_Indicator' CornerRadius='3' Background='#1F5C4A' HorizontalAlignment='Left'/></Grid>
      </ControlTemplate></Setter.Value></Setter>
    </Style>
  </Window.Resources>
  <Grid>
  <Grid x:Name='Raiz' Margin='24,20'>
    <Grid.RowDefinitions><RowDefinition Height='Auto'/><RowDefinition Height='*'/><RowDefinition Height='Auto'/><RowDefinition Height='Auto'/><RowDefinition Height='Auto'/><RowDefinition Height='Auto'/></Grid.RowDefinitions>
    <StackPanel>
      <TextBlock x:Name='Titulo' FontSize='24' FontWeight='SemiBold'/>
      <TextBlock x:Name='Detalle' Foreground='#53665F' TextWrapping='Wrap' Margin='0,4,0,0'/>
      <ProgressBar x:Name='Avance' Height='6' Margin='0,14,0,0' AutomationProperties.Name='Tareas hechas'/>
    </StackPanel>
    <ScrollViewer Grid.Row='1' VerticalScrollBarVisibility='Auto' Margin='0,18,0,0'><StackPanel>
      <StackPanel x:Name='Lista'/>
      <DockPanel Margin='0,4,0,0'>
        <Button x:Name='AgregarTarea' DockPanel.Dock='Right' Margin='8,0,0,0' Content='Agregar'/>
        <TextBox x:Name='TextoTarea' Tag='Por ejemplo, terminar la sección 3' AutomationProperties.Name='Nueva tarea'/>
      </DockPanel>
      <StackPanel x:Name='Sitios' Margin='0,26,0,0'>
        <TextBlock FontWeight='SemiBold' Text='¿Qué sitios permitís hoy?'/>
        <WrapPanel x:Name='Chips' Margin='0,8,0,2'/>
        <DockPanel>
          <Button x:Name='AgregarSitio' DockPanel.Dock='Right' Margin='8,0,0,0' Content='Permitir'/>
          <TextBox x:Name='TextoSitio' Tag='Otro sitio o enlace' AutomationProperties.Name='Otro sitio'/>
        </DockPanel>
      </StackPanel>
      <TextBlock x:Name='Permitido' Foreground='#53665F' TextWrapping='Wrap' Margin='0,8,0,0'/>
      <StackPanel x:Name='Programas' Margin='0,26,0,0'>
        <TextBlock FontWeight='SemiBold' Text='¿Qué programas usás hoy?'/>
        <WrapPanel x:Name='ChipsProgramas' Margin='0,8,0,2'/>
        <DockPanel>
          <Button x:Name='AgregarPrograma' DockPanel.Dock='Right' Margin='8,0,0,0' Content='Permitir'/>
          <TextBox x:Name='TextoPrograma' Tag='Buscar otro programa' AutomationProperties.Name='Otro programa'/>
        </DockPanel>
        <WrapPanel x:Name='Hallados' Margin='0,6,0,0'/>
      </StackPanel>
      <TextBlock x:Name='TextoProgramas' Foreground='#53665F' TextWrapping='Wrap' Margin='0,8,0,0'/>
    </StackPanel></ScrollViewer>
    <StackPanel Grid.Row='3' Margin='0,16,0,0'>
      <Border Height='1' Background='#DCE5E0' Margin='0,0,0,14'/>
      <DockPanel>
        <Button x:Name='VerInbox' DockPanel.Dock='Right' Padding='6,2' BorderThickness='0' Content='Ver inbox'/>
        <TextBlock FontWeight='SemiBold' VerticalAlignment='Center' Text='Se me vino a la cabeza'/>
      </DockPanel>
      <DockPanel Margin='0,6,0,0'>
        <Button x:Name='AgregarIdea' DockPanel.Dock='Right' Margin='8,0,0,0' Content='Al inbox'/>
        <TextBox x:Name='TextoIdea' Tag='Anotalo y seguí' AutomationProperties.Name='Idea para el inbox'/>
      </DockPanel>
      <TextBlock x:Name='UltimaIdea' Foreground='#53665F' FontSize='12' TextTrimming='CharacterEllipsis' Margin='0,5,0,0' Text=' '/>
    </StackPanel>
    <TextBlock x:Name='Error' Grid.Row='4' Foreground='#A3341F' TextWrapping='Wrap' Margin='0,8,0,0'/>
    <StackPanel Grid.Row='5' Margin='0,12,0,0'>
      <Button x:Name='Principal' Background='#1F5C4A' Foreground='White' BorderBrush='#1F5C4A' Padding='14,11' FontWeight='SemiBold'/>
      <Button x:Name='Secundario' Margin='0,8,0,0'/>
      <Button x:Name='VerAyuda' Margin='0,6,0,-10' Padding='6,2' BorderThickness='0' FontSize='11' Foreground='#66776F' HorizontalAlignment='Center' Content='¿Algo falló?'/>
      <Button x:Name='PonerWidget' Margin='0,6,0,-10' Padding='6,2' BorderThickness='0' FontSize='11' Foreground='#66776F' HorizontalAlignment='Center' Content='Poner la lista de tareas en el escritorio'/>
    </StackPanel>
  </Grid>
  <DockPanel x:Name='Ayuda' Background='#F5F6F3' Visibility='Collapsed'>
    <StackPanel DockPanel.Dock='Bottom' Margin='24,12,24,20'>
      <TextBlock x:Name='AvisoAyuda' Foreground='#A3341F' TextWrapping='Wrap' Margin='0,0,0,8'/>
      <Button x:Name='CerrarAyuda' Content='Volver a la sesión' Background='#1F5C4A' Foreground='White' BorderBrush='#1F5C4A' Padding='14,11' FontWeight='SemiBold'/>
      <Button x:Name='YaAbierto' Margin='0,8,0,0' Content='Ya abrí el candado'/>
    </StackPanel>
    <ScrollViewer VerticalScrollBarVisibility='Auto' Margin='24,20,24,0'>
      <TextBlock x:Name='TextoAyuda' TextWrapping='Wrap' LineHeight='21'/>
    </ScrollViewer>
  </DockPanel>
  </Grid>
</Window>";

    const string XamlRapida = @"
<Window xmlns='http://schemas.microsoft.com/winfx/2006/xaml/presentation' xmlns:x='http://schemas.microsoft.com/winfx/2006/xaml'
  Title='Idea para el inbox' Width='500' SizeToContent='Height' WindowStyle='None' ResizeMode='NoResize' AllowsTransparency='True' Background='Transparent'
  ShowInTaskbar='False' Topmost='True' WindowStartupLocation='CenterScreen' Foreground='#20302B' FontFamily='Segoe UI' FontSize='15' UseLayoutRounding='True'>
  <Border CornerRadius='12' Background='#F5F6F3' BorderBrush='#1F5C4A' BorderThickness='1' Padding='16,14'>
    <StackPanel>
      <DockPanel>
        <Button x:Name='GuardarRapida' DockPanel.Dock='Right' Margin='8,0,0,0' Content='Al inbox' IsDefault='True'/>
        <TextBox x:Name='TextoRapida' Tag='Se me vino a la cabeza…' AutomationProperties.Name='Idea para el inbox'/>
      </DockPanel>
      <TextBlock x:Name='AvisoRapida' Foreground='#53665F' FontSize='12' TextWrapping='Wrap' Margin='2,8,0,0'/>
    </StackPanel>
  </Border>
</Window>";
    const string AyudaRapida = "Enter la guarda y volvés a lo tuyo. Esc cierra.";

    public readonly Window W;
    Window rapida;
    IntPtr anterior;
    DateTime abierta;
    string ayudaIdea = " ";
    readonly Config cfg;
    Sesion s;
    bool ocupado, cerrandoWindows, notaPendiente;
    string aviso = "", estadoNota = "en curso", errorNota = "";
    DateTime ultimo = DateTime.UtcNow;
    int ticks;
    List<string> sugerencias = Disco.Sugerencias();
    readonly TextBlock titulo, detalle, error, ultimaIdea;
    readonly StackPanel lista;
    readonly TextBox textoTarea, textoIdea;
    readonly Button principal, secundario;

    T B<T>(string n) where T : class { return (T)W.FindName(n); }

    public Ventana(Config c, Sesion sesion)
    {
        cfg = c; s = sesion;
        W = (Window)XamlReader.Parse(Xaml);
        titulo = B<TextBlock>("Titulo"); detalle = B<TextBlock>("Detalle"); error = B<TextBlock>("Error"); ultimaIdea = B<TextBlock>("UltimaIdea");
        lista = B<StackPanel>("Lista"); textoTarea = B<TextBox>("TextoTarea"); textoIdea = B<TextBox>("TextoIdea");
        principal = B<Button>("Principal"); secundario = B<Button>("Secundario");

        B<Button>("AgregarTarea").Click += (o, e) => AgregarTarea();
        B<Button>("AgregarSitio").Click += (o, e) => AgregarSitio();
        B<TextBox>("TextoSitio").KeyDown += (o, e) => { if (e.Key == Key.Enter) AgregarSitio(); };
        B<Button>("AgregarPrograma").Click += (o, e) => AgregarPrograma();
        B<TextBox>("TextoPrograma").KeyDown += (o, e) => { if (e.Key == Key.Enter) AgregarPrograma(); };
        B<TextBox>("TextoPrograma").TextChanged += (o, e) => MostrarHallados();
        B<Button>("AgregarIdea").Click += (o, e) => AgregarIdea();
        B<Button>("VerInbox").Click += (o, e) => VerInbox();
        textoTarea.KeyDown += (o, e) => { if (e.Key == Key.Enter) AgregarTarea(); };
        textoIdea.KeyDown += (o, e) => { if (e.Key == Key.Enter) AgregarIdea(); };
        principal.Click += (o, e) => { if (s.Activa) Cerrar("completada"); else Empezar(); };
        secundario.Click += (o, e) => Salida();
        B<Button>("PonerWidget").Click += (o, e) => { aviso = ""; Intentar(() =>
        {
            Arranque.AjustarWidget(true);
            Process.Start(System.Reflection.Assembly.GetExecutingAssembly().Location, "--widget");
        }); Dibujar(); };
        B<Button>("VerAyuda").Click += (o, e) => { B<TextBlock>("AvisoAyuda").Text = ""; Ayuda(true); };
        B<Button>("CerrarAyuda").Click += (o, e) => Ayuda(false);
        B<Button>("YaAbierto").Click += (o, e) => YaAbierto();
        B<TextBlock>("TextoAyuda").Text =
            "Esto es para cuando Estudio no puede abrir el candado: marcaste todo o cumpliste la espera, y aun así da error.\n\n"
            + "Si solo querés salir antes, el camino es «Salir sin terminar».\n\n"
            + "Antes que nada, probá reiniciar la PC. Estudio vuelve solo y la sesión sigue donde estaba.\n\n"
            + "Si sigue sin abrir:\n\n"
            + "1. Apretá Windows + E. Se abre el Explorador de archivos.\n\n"
            + "2. Entrá a Este equipo, disco " + Disco.DirEmergencia.Substring(0, 2) + ", y desde ahí a esta carpeta:\n" + Disco.DirEmergencia.Substring(3).Replace("\\", "  ›  ") + "\n\n"
            + "3. Doble clic en «Abrir candado». Tiene que hacer una cuenta larga, de varios minutos, y después abre el candado solo. No cierres esa ventana.\n\n"
            + "4. Volvé acá y tocá «Ya abrí el candado».";
        if (cfg.Vaciar && !s.Activa) Vacio.Quitar();   // por si una sesión anterior se cortó con la barra escondida
        AppDomain.CurrentDomain.UnhandledException += (o, e) => { try { if (s.Vaciar) Vacio.Quitar(); } catch (Exception) { } };
        W.Closing += (o, e) =>
        {
            if (cerrandoWindows || (!s.Activa && !ocupado)) return;
            e.Cancel = true;
            W.WindowState = WindowState.Minimized;
        };
        Application.Current.SessionEnding += (o, e) => { cerrandoWindows = true; };
        W.SourceInitialized += (o, e) =>
        {
            if (string.IsNullOrWhiteSpace(cfg.Atajo)) return;
            ayudaIdea = Atajo.Registrar(W, cfg.Atajo, AbrirRapida) ?? cfg.Atajo + " la anota desde cualquier programa.";
            ultimaIdea.Text = ayudaIdea;
        };
        W.Loaded += (o, e) => { CargarProgramas(); textoTarea.Focus(); if (s.Activa) Retomar(); };

        var t = new DispatcherTimer { Interval = TimeSpan.FromSeconds(1) };
        t.Tick += (o, e) => Tick();
        t.Start();
        DibujarLista();
        Dibujar();
    }

    bool EnGracia
    {
        get
        {
            // El mayor de los dos relojes: ni cerrar el programa ni atrasar la hora estiran la gracia.
            return Math.Max(s.Transcurrido, (DateTime.UtcNow - s.Inicio).TotalSeconds) < s.GraciaSeg;
        }
    }
    bool TodoHecho { get { return s.Tareas.Count > 0 && s.Tareas.All(t => t.Hecha); } }

    void Tick()
    {
        // Tope por tick: el tiempo suspendido o un cambio de hora no cuentan como espera.
        double d = Math.Max(0, Math.Min(3, (DateTime.UtcNow - ultimo).TotalSeconds));
        ultimo = DateTime.UtcNow;
        if (s.Activa && !ocupado)
        {
            s.Transcurrido += d;
            if (s.Esperando) s.Esperado += d;
            if (++ticks % 10 == 0) Intentar(() => Disco.Guardar(s));
        }
        if (notaPendiente && ticks % 5 == 0) GuardarNota();
        if (s.Activa && s.Vaciar) Intentar(Vacio.Mantener);
        Dibujar();
    }

    void Traer()
    {
        W.WindowState = WindowState.Normal;
        W.Activate();
    }

    // Deja a la vista solo el fondo.
    void Despejar()
    {
        Vacio.MinimizarTodo();
        W.WindowState = WindowState.Minimized;
    }

    // Al abrir Estudio desde el widget: suma lo pendiente de la lista. Con una sesión en curso solo la muestra.
    public void CargarTareas()
    {
        if (s.Activa || ocupado) return;
        aviso = "";
        Intentar(() =>
        {
            foreach (var i in Lista.Leer(cfg)) if (!i.Hecha && s.Tareas.All(t => t.Texto != i.Texto)) s.Tareas.Add(new Tarea { Texto = i.Texto });
        });
        DibujarLista(); Dibujar();
    }

    // Se intentó abrir Estudio de nuevo.
    public void Reabrir(bool tareas)
    {
        Traer();
        if (tareas) CargarTareas();
    }

    void Vaciar(bool minimizar)
    {
        if (!s.Activa || !s.Vaciar) return;
        Intentar(() => { if (minimizar) Vacio.MinimizarTodo(); Vacio.Poner(Traer, Despejar, s.Filtrar ? s.Programas : null); });
        Traer();
    }

    void Ayuda(bool ver)
    {
        B<DockPanel>("Ayuda").Visibility = ver ? Visibility.Visible : Visibility.Collapsed;
        B<Grid>("Raiz").Visibility = ver ? Visibility.Collapsed : Visibility.Visible;
    }

    async void YaAbierto()
    {
        if (ocupado || !s.Activa) return;
        var nota = B<TextBlock>("AvisoAyuda");
        ocupado = true;
        nota.Text = "Consultando a Cold Turkey…";
        string problema = null;
        try
        {
            string exe = cfg.ColdTurkey, bloque = s.Bloque;
            if (await Task.Run(() => ColdTurkey.Activo(exe, bloque))) problema = "El candado sigue puesto.";
        }
        catch (Exception ex) { problema = ex.Message; }
        ocupado = false; ultimo = DateTime.UtcNow;
        nota.Text = problema ?? "";
        if (problema != null) return;
        Ayuda(false);
        Cerrar("abierta con la clave de emergencia");
    }

    void Intentar(Action a) { try { a(); } catch (Exception ex) { aviso = ex.Message; } }

    void GuardarNota()
    {
        try { Notas.GuardarSesion(s, estadoNota); notaPendiente = false; errorNota = ""; }
        catch (Exception ex) { notaPendiente = true; errorNota = "No pude guardar la nota, sigo intentando: " + ex.Message; }
    }

    void Persistir()
    {
        if (!s.Activa) return;
        Intentar(() => Disco.Guardar(s));
        GuardarNota();
    }

    void AgregarTarea()
    {
        string t = textoTarea.Text.Trim();
        if (t == "" || ocupado) return;
        s.Tareas.Add(new Tarea { Texto = t });
        textoTarea.Clear(); textoTarea.Focus();
        Persistir(); DibujarLista(); Dibujar();
    }

    // Devuelve false si lo escrito no es un sitio.
    bool AgregarSitio()
    {
        var caja = B<TextBox>("TextoSitio");
        string t = Regex.Replace(caja.Text.Trim(), "^https?://", "", RegexOptions.IgnoreCase);
        t = Regex.Replace(t, "^www\\.", "", RegexOptions.IgnoreCase).TrimEnd('/');
        if (t == "") return true;
        int barra = t.IndexOf('/');
        t = barra < 0 ? t.ToLowerInvariant() : t.Substring(0, barra).ToLowerInvariant() + t.Substring(barra);
        aviso = "";
        if (!Regex.IsMatch(t, "^localhost:\\d+$") && !Regex.IsMatch(t, "^[a-z0-9-]+(\\.[a-z0-9-]+)+(:\\d+)?(/[^\\s\"\\\\]*)?$"))
        {
            aviso = "«" + caja.Text.Trim() + "» no parece un sitio. Escribilo como arxiv.org.";
            Dibujar();
            return false;
        }
        if (!sugerencias.Contains(t)) sugerencias.Add(t);
        if (!s.Sitios.Contains(t)) s.Sitios.Add(t);
        caja.Clear(); caja.Focus();
        DibujarSitios(); Dibujar();
        return true;
    }

    // La × que saca una sugerencia de la lista.
    void PonerBorrar(System.Windows.Controls.Primitives.ToggleButton chip, string nombre, Action borrar)
    {
        var x = new Button { Content = "×", Padding = new Thickness(5, 0, 3, 0), Margin = new Thickness(3, -2, -6, -2), BorderThickness = new Thickness(0), Background = Brushes.Transparent, ToolTip = "Borrar esta sugerencia", IsTabStop = false };
        x.SetBinding(Control.ForegroundProperty, new System.Windows.Data.Binding("Foreground") { Source = chip });
        AutomationProperties.SetName(x, "Borrar sugerencia " + nombre);
        x.Click += (o, e) => { e.Handled = true; borrar(); };
        chip.KeyDown += (o, e) => { if (e.Key == Key.Delete) { e.Handled = true; borrar(); } };
        var fila = new StackPanel { Orientation = Orientation.Horizontal };
        fila.Children.Add((UIElement)Desprender(chip));
        fila.Children.Add(x);
        chip.Content = fila;
    }

    static object Desprender(ContentControl c) { object o = c.Content; c.Content = null; return o; }

    void DibujarSitios()
    {
        var chips = B<WrapPanel>("Chips");
        chips.Children.Clear();
        foreach (string x in sugerencias.Union(s.Sitios))
        {
            string sitio = x;
            var b = new System.Windows.Controls.Primitives.ToggleButton { Content = new TextBlock { Text = sitio }, IsChecked = s.Sitios.Contains(sitio) };
            AutomationProperties.SetName(b, sitio);
            RoutedEventHandler cambio = (o, e) =>
            {
                s.Sitios.Remove(sitio);
                if (b.IsChecked == true) s.Sitios.Add(sitio);
                Dibujar();
            };
            b.Checked += cambio; b.Unchecked += cambio;
            PonerBorrar(b, sitio, () =>
            {
                if (ocupado) return;
                Intentar(() => Disco.OlvidarSitio(sitio));
                sugerencias.Remove(sitio); s.Sitios.Remove(sitio);
                DibujarSitios(); Dibujar();
            });
            chips.Children.Add(b);
        }
    }

    Task<List<App>> catalogo;
    List<App> todos;   // null hasta que termina de cargar

    async void CargarProgramas()
    {
        catalogo = Programas.Catalogo();
        try { todos = await catalogo; }
        catch (Exception ex) { aviso = "No pude leer la lista de programas, así que esta vez no se van a limitar: " + ex.Message; todos = new List<App>(); }
        DibujarProgramas(); Dibujar();
    }

    List<App> Habituales()
    {
        if (cfg.Programas == null)
            return new[] { Programas.Navegador(todos), todos.FirstOrDefault(a => a.Nombre == "Obsidian") }.Where(a => a != null).ToList();
        return cfg.Programas.Select(n => Programas.DesdeRuta(n) ?? todos.FirstOrDefault(a => a.Nombre.Equals(n, StringComparison.OrdinalIgnoreCase)))
            .Where(a => a != null).ToList();
    }

    void DibujarProgramas()
    {
        if (s.Activa || todos == null) return;
        var fijos = Habituales();
        if (s.Programas == null) s.Programas = fijos.ToList();
        var chips = B<WrapPanel>("ChipsProgramas");
        chips.Children.Clear();
        foreach (App x in fijos.Concat(Disco.ProgramasRecientes()).Concat(s.Programas).GroupBy(a => a.Id).Select(g => g.First()))
        {
            App app = x;
            var b = new System.Windows.Controls.Primitives.ToggleButton { Content = new TextBlock { Text = app.Nombre }, IsChecked = s.Programas.Any(a => a.Id == app.Id) };
            AutomationProperties.SetName(b, app.Nombre);
            RoutedEventHandler cambio = (o, e) =>
            {
                s.Programas.RemoveAll(a => a.Id == app.Id);
                if (b.IsChecked == true) s.Programas.Add(app);
                Dibujar();
            };
            b.Checked += cambio; b.Unchecked += cambio;
            // Los habituales salen de config.json: esos se desmarcan, no se borran.
            if (fijos.All(f => f.Id != app.Id)) PonerBorrar(b, app.Nombre, () =>
            {
                if (ocupado) return;
                Intentar(() => Disco.OlvidarPrograma(app.Id));
                s.Programas.RemoveAll(a => a.Id == app.Id);
                DibujarProgramas(); Dibujar();
            });
            chips.Children.Add(b);
        }
    }

    List<App> Buscar(string t)
    {
        t = t.Trim();
        if (t == "") return new List<App>();
        var ruta = Programas.DesdeRuta(t);
        if (ruta != null) return new List<App> { ruta };
        if (todos == null) return new List<App>();
        return todos.Where(a => a.Nombre.IndexOf(t, StringComparison.CurrentCultureIgnoreCase) >= 0)
            .OrderBy(a => a.Nombre.StartsWith(t, StringComparison.CurrentCultureIgnoreCase) ? 0 : 1).ThenBy(a => a.Nombre.Length).Take(5).ToList();
    }

    void MostrarHallados()
    {
        var p = B<WrapPanel>("Hallados");
        p.Children.Clear();
        foreach (App x in Buscar(B<TextBox>("TextoPrograma").Text))
        {
            App app = x;
            var b = new Button { Content = "+ " + app.Nombre, Padding = new Thickness(6, 3, 6, 3), BorderThickness = new Thickness(0) };
            AutomationProperties.SetName(b, "Permitir " + app.Nombre);
            b.Click += (o, e) => PermitirPrograma(app);
            p.Children.Add(b);
        }
    }

    void PermitirPrograma(App a)
    {
        if (s.Programas == null) return;
        aviso = "";
        if (!s.Programas.Any(x => x.Id == a.Id)) s.Programas.Add(a);
        B<TextBox>("TextoPrograma").Clear();
        DibujarProgramas(); Dibujar();
    }

    // Devuelve false si lo escrito no corresponde a ningún programa.
    bool AgregarPrograma()
    {
        string t = B<TextBox>("TextoPrograma").Text.Trim();
        if (t == "") return true;
        var a = Buscar(t).FirstOrDefault();
        if (a == null) { aviso = "No encuentro «" + t + "». Escribí el nombre como figura en Inicio, o pegá la ruta a su .exe."; Dibujar(); return false; }
        PermitirPrograma(a);
        return true;
    }

    void AgregarIdea()
    {
        string t = textoIdea.Text.Trim();
        if (t == "" || ocupado) return;
        aviso = GuardarIdea(t) ?? "";
        if (aviso == "") textoIdea.Clear();
        Dibujar();
    }

    // Devuelve el problema, o null si se guardó.
    string GuardarIdea(string t)
    {
        try { Notas.AgregarInbox(cfg, t, s.Activa ? s.Nota : null); }
        catch (Exception ex) { return "No pude escribir en el inbox: " + ex.Message; }
        if (s.Activa) s.Ideas.Add(t);
        ultimaIdea.Text = "Guardado: " + t;
        Persistir();
        return null;
    }

    void AbrirRapida()
    {
        if (rapida == null)
        {
            rapida = (Window)XamlReader.Parse(XamlRapida);
            rapida.Resources = W.Resources;
            var caja = (TextBox)rapida.FindName("TextoRapida");
            var nota = (TextBlock)rapida.FindName("AvisoRapida");
            ((Button)rapida.FindName("GuardarRapida")).Click += (o, e) =>
            {
                string t = caja.Text.Trim();
                if (t == "") return;
                string problema = GuardarIdea(t);
                if (problema != null) { nota.Text = problema; return; }
                caja.Clear();
                CerrarRapida();
            };
            rapida.PreviewKeyDown += (o, e) => { if (e.Key == Key.Escape) { e.Handled = true; CerrarRapida(); } };
            // Si pasás a otra ventana se esconde, pero lo escrito queda para la próxima.
            // Recién abierta no es una decisión tuya: a veces otra ventana le roba el foco, y entonces lo recupera.
            rapida.Deactivated += (o, e) =>
            {
                if (!rapida.IsVisible) return;
                if ((DateTime.UtcNow - abierta).TotalMilliseconds > 700) { rapida.Hide(); return; }
                W.Dispatcher.BeginInvoke(new Action(() => { if (rapida.IsVisible) EnfocarRapida(); }), DispatcherPriority.Background);
            };
        }
        if (rapida.IsVisible) { CerrarRapida(); return; }
        anterior = Atajo.GetForegroundWindow();
        ((TextBlock)rapida.FindName("AvisoRapida")).Text = AyudaRapida;
        abierta = DateTime.UtcNow;
        rapida.Show();
        EnfocarRapida();
    }

    void EnfocarRapida()
    {
        rapida.Activate();
        ((TextBox)rapida.FindName("TextoRapida")).Focus();
    }

    void CerrarRapida()
    {
        rapida.Hide();
        if (anterior != IntPtr.Zero) Atajo.SetForegroundWindow(anterior);
    }

    void VerInbox()
    {
        aviso = "";
        Intentar(() =>
        {
            string r = Notas.RutaInbox(cfg);
            if (!File.Exists(r)) File.WriteAllText(r, "");
            Notas.Abrir(cfg, r);
        });
        Dibujar();
    }

    async void Empezar()
    {
        AgregarTarea();
        if (ocupado || s.Tareas.Count == 0 || !AgregarSitio() || !AgregarPrograma()) return;
        ocupado = true; aviso = ""; Dibujar();
        try
        {
            bool hayCatalogo = true;
            try { todos = await catalogo; } catch (Exception) { hayCatalogo = false; todos = new List<App>(); }
            if (s.Programas == null) s.Programas = Habituales();
            s.Filtrar = cfg.Vaciar && hayCatalogo;
            bool fijo = !string.IsNullOrEmpty(cfg.Bloque);
            var sitios = s.Sitios.ToList();
            string exe = cfg.ColdTurkey, bloque = fijo ? cfg.Bloque : ColdTurkey.NombreBloque(sitios), clave = Disco.NuevaClave();
            if (!fijo) await Task.Run(() => ColdTurkey.Preparar(exe, bloque, sitios));
            if (await Task.Run(() => ColdTurkey.Activo(exe, bloque)))
                throw new Exception("«" + bloque + "» ya está activo en Cold Turkey. Desactivalo ahí y volvé a empezar.");
            if (s.Nota == null) s.Nota = Notas.NuevaRuta(cfg);
            s.Bloque = bloque; s.Clave = Disco.Cifrar(clave);
            s.GraciaSeg = cfg.GraciaMin * 60; s.EsperaSeg = cfg.EsperaMin * 60;
            s.Inicio = DateTime.UtcNow; s.Transcurrido = 0; s.Esperando = false; s.Esperado = 0; s.Cierre = null; s.Vaciar = cfg.Vaciar;
            Intentar(() => Arranque.Ajustar(true));
            // La clave va a disco antes de cerrar el candado: así un corte no la pierde.
            double minutos = cfg.EmergenciaMin;
            await Task.Run(() => Disco.GuardarEmergencia(bloque, clave, exe, minutos));
            s.Activa = true;
            Disco.Guardar(s);
            Disco.Guardar(s); // dos veces, para que sesion.bak.json también tenga esta clave
            Exception falla = null;
            try { await Task.Run(() => ColdTurkey.Cerrar(exe, bloque, clave)); }
            catch (Exception ex) { falla = ex; }
            if (falla != null)
            {
                // Solo se descarta la clave si consta que el candado no quedó puesto.
                if (!await Task.Run(() => ColdTurkey.Activo(exe, bloque))) { s.Activa = false; Disco.Guardar(s); }
                throw falla;
            }
            estadoNota = "en curso";
            GuardarNota();
            if (!fijo) Intentar(() => Disco.RecordarSitios(sitios));
            var fijos = Habituales();
            Intentar(() => Disco.RecordarProgramas(s.Programas.Where(a => fijos.All(f => f.Id != a.Id))));
        }
        catch (Exception ex) { aviso = ex.Message; }
        if (!s.Activa) Intentar(() => Arranque.Ajustar(false));
        Vaciar(true);
        ocupado = false; ultimo = DateTime.UtcNow;
        DibujarLista(); Dibujar();
    }

    async void Retomar()
    {
        Intentar(() => Arranque.Ajustar(true));
        if (s.Cierre != null) { Cerrar(s.Cierre); return; }
        ocupado = true; Dibujar();
        Vaciar(false);
        try
        {
            string exe = cfg.ColdTurkey, bloque = s.Bloque, clave = Disco.Descifrar(s.Clave);
            await Task.Run(() =>
            {
                // Recién prendida la PC, Cold Turkey puede tardar en responder.
                for (int i = 1; ; i++)
                {
                    try { if (!ColdTurkey.Activo(exe, bloque)) ColdTurkey.Cerrar(exe, bloque, clave); return; }
                    catch (Exception) { if (i == 4) throw; }
                    Thread.Sleep(5000);
                }
            });
        }
        catch (Exception ex) { aviso = ex.Message; }
        ocupado = false; ultimo = DateTime.UtcNow;
        GuardarNota(); DibujarLista(); Dibujar();
    }

    void Salida()
    {
        if (!s.Activa || ocupado) return;
        aviso = "";
        if (EnGracia) { Cerrar("gracia"); return; }
        if (s.Esperando && s.Esperado >= s.EsperaSeg) { Cerrar("interrumpida"); return; }
        s.Esperando = !s.Esperando;
        s.Esperado = 0;
        Persistir(); Dibujar();
    }

    async void Cerrar(string motivo)
    {
        if (ocupado || (motivo == "completada" && !TodoHecho)) return;
        ocupado = true; aviso = ""; Dibujar();
        try
        {
            s.Cierre = motivo;
            Disco.Guardar(s);
            string exe = cfg.ColdTurkey, bloque = s.Bloque, clave = Disco.Descifrar(s.Clave);
            await Task.Run(() => { if (ColdTurkey.Activo(exe, bloque)) ColdTurkey.Abrir(exe, bloque, clave); });
            s.Activa = false;
            if (s.Vaciar) Intentar(Vacio.Quitar);
            Ayuda(false);
            estadoNota = motivo == "gracia" ? "cancelada en el período de gracia"
                : motivo + " a los " + Math.Max(1, (int)Math.Round(s.Transcurrido / 60)) + " min";
            GuardarNota();
            // Tras la gracia quedan las tareas y la nota, para corregir y volver a empezar.
            var sig = motivo == "gracia" ? s : new Sesion();
            if (notaPendiente && motivo != "gracia") aviso = errorNota;
            s = sig;
            notaPendiente = false; errorNota = "";
            Disco.Guardar(s);
            Intentar(() => Arranque.Ajustar(false));
            ultimaIdea.Text = ayudaIdea;
            if (motivo == "completada") titulo.Tag = "Sesión completada";
            if (motivo != "completada" && motivo != "gracia") titulo.Tag = "Sesión interrumpida";
        }
        catch (Exception ex) { if (s.Activa) s.Cierre = null; aviso = ex.Message; }
        ocupado = false; ultimo = DateTime.UtcNow;
        DibujarLista(); Dibujar();
    }

    static string Reloj(double seg)
    {
        var t = TimeSpan.FromSeconds(Math.Max(0, Math.Ceiling(seg)));
        return ((int)t.TotalMinutes) + ":" + t.Seconds.ToString("00");
    }

    void DibujarLista()
    {
        if (!s.Activa) { sugerencias = Disco.Sugerencias().Union(s.Sitios).ToList(); DibujarSitios(); DibujarProgramas(); }
        lista.Children.Clear();
        foreach (var t in s.Tareas)
        {
            var tarea = t;
            var fila = new DockPanel { Margin = new Thickness(0, 0, 0, 8) };
            var txt = new TextBlock { Text = t.Texto, TextWrapping = TextWrapping.Wrap, FontSize = 15 };
            if (s.Activa)
            {
                Action pintar = () => { txt.TextDecorations = tarea.Hecha ? TextDecorations.Strikethrough : null; txt.Opacity = tarea.Hecha ? 0.55 : 1; };
                var cb = new CheckBox { Content = txt, IsChecked = t.Hecha };
                AutomationProperties.SetName(cb, t.Texto);
                RoutedEventHandler marcar = (o, e) => { tarea.Hecha = cb.IsChecked == true; pintar(); Persistir(); Intentar(() => Lista.Marcar(cfg, tarea.Texto, tarea.Hecha)); Dibujar(); };
                cb.Checked += marcar; cb.Unchecked += marcar;
                pintar();
                fila.Children.Add(cb);
            }
            else
            {
                var x = new Button { Content = "Quitar", Padding = new Thickness(6, 2, 6, 2), BorderThickness = new Thickness(0), FontSize = 12 };
                AutomationProperties.SetName(x, "Quitar " + t.Texto);
                x.Click += (o, e) => { if (ocupado) return; s.Tareas.Remove(tarea); DibujarLista(); Dibujar(); };
                DockPanel.SetDock(x, Dock.Right);
                fila.Children.Add(x);
                fila.Children.Add(txt);
            }
            lista.Children.Add(fila);
        }
    }

    string permitidoVisto;

    // Durante la sesión los sitios son enlaces: sin barra ni Inicio, es la forma de abrir el navegador.
    void MostrarPermitido(string texto, bool enlaces)
    {
        string marca = texto + enlaces;
        if (marca == permitidoVisto) return;
        permitidoVisto = marca;
        var tb = B<TextBlock>("Permitido");
        tb.Inlines.Clear();
        AutomationProperties.SetName(tb, texto);
        if (!enlaces) { tb.Inlines.Add(texto); return; }
        tb.Inlines.Add("Permitido: ");
        for (int i = 0; i < s.Sitios.Count; i++)
        {
            string sitio = s.Sitios[i];
            bool local = sitio.StartsWith("localhost") || Regex.IsMatch(sitio, "^[0-9.]+(:|/|$)");
            var a = new Hyperlink(new Run(sitio)) { Foreground = new SolidColorBrush(Color.FromRgb(0x1F, 0x5C, 0x4A)) };
            a.Click += (o, e) => { Intentar(() => Process.Start((local ? "http://" : "https://") + sitio)); };
            if (i > 0) tb.Inlines.Add(", ");
            tb.Inlines.Add(a);
        }
    }

    void Dibujar()
    {
        B<Grid>("Raiz").IsEnabled = !ocupado;
        bool fijo = !string.IsNullOrEmpty(s.Activa ? (s.Bloque.StartsWith("Estudio: ") ? "" : s.Bloque) : cfg.Bloque);
        B<StackPanel>("Sitios").Visibility = s.Activa || fijo ? Visibility.Collapsed : Visibility.Visible;
        B<StackPanel>("Programas").Visibility = s.Activa || !cfg.Vaciar ? Visibility.Collapsed : Visibility.Visible;
        var tp = B<TextBlock>("TextoProgramas");
        tp.Visibility = (s.Activa ? s.Filtrar : cfg.Vaciar) ? Visibility.Visible : Visibility.Collapsed;
        tp.Text = !s.Activa ? "El Explorador está siempre. Lo que no elijas se minimiza."
            : "Programas: " + string.Join(", ", new[] { "Explorador" }.Concat((s.Programas ?? new List<App>()).Select(a => a.Nombre))) + ". Los abrís desde el fondo.";
        string permitido = fijo ? "Bloqueo: " + (s.Activa ? s.Bloque : cfg.Bloque)
            : s.Sitios.Count == 0 ? (s.Activa ? "Toda la web está bloqueada." : "Sin ninguno elegido se bloquea toda la web.")
            : s.Activa ? "Permitido: " + string.Join(", ", s.Sitios) : "El resto de la web se bloquea.";
        MostrarPermitido(permitido, s.Activa && !fijo && s.Sitios.Count > 0);
        var avance = B<ProgressBar>("Avance");
        avance.Visibility = s.Activa ? Visibility.Visible : Visibility.Collapsed;
        avance.Maximum = Math.Max(1, s.Tareas.Count);
        avance.Value = s.Tareas.Count(t => t.Hecha);
        B<Button>("PonerWidget").Visibility = s.Activa || Programa.HayWidget() ? Visibility.Collapsed : Visibility.Visible;
        error.Text = aviso != "" ? aviso : errorNota;
        error.Visibility = error.Text == "" ? Visibility.Collapsed : Visibility.Visible;
        if (!s.Activa)
        {
            titulo.Text = s.Tareas.Count == 0 && titulo.Tag != null ? (string)titulo.Tag : "¿Qué vas a terminar?";
            detalle.Text = "El bloqueo se abre cuando marcás todas las tareas, o " + cfg.EsperaMin + " minutos después de pedir salir.";
            principal.Content = ocupado ? "Activando el bloqueo…" : "Empezar sesión";
            principal.IsEnabled = s.Tareas.Count > 0 || textoTarea.Text.Trim() != "";
            secundario.Visibility = Visibility.Collapsed;
            B<Button>("VerAyuda").Visibility = Visibility.Collapsed;
            return;
        }
        titulo.Tag = null;
        int hechas = s.Tareas.Count(t => t.Hecha);
        bool gracia = EnGracia, lista = s.Esperando && s.Esperado >= s.EsperaSeg;
        titulo.Text = hechas + " de " + s.Tareas.Count + (s.Tareas.Count == 1 ? " tarea" : " tareas");
        Vacio.Contar(hechas + " de " + s.Tareas.Count);
        detalle.Text = ocupado ? "Hablando con Cold Turkey…"
            : gracia ? "Período de gracia: " + Reloj(s.GraciaSeg - Math.Max(s.Transcurrido, (DateTime.UtcNow - s.Inicio).TotalSeconds)) + " para desbloquear sin esperar."
            : lista ? "Ya cumpliste la espera."
            : s.Esperando ? "Podés salir en " + Reloj(s.EsperaSeg - s.Esperado) + ". Cuenta con el programa abierto y la PC encendida."
            : "Llevás " + (int)(s.Transcurrido / 60) + " min.";
        principal.Content = "Terminar sesión";
        principal.IsEnabled = TodoHecho;
        secundario.Visibility = Visibility.Visible;
        B<Button>("VerAyuda").Visibility = Visibility.Visible;
        secundario.Content = gracia ? "Desbloquear y corregir"
            : lista ? "Salir sin terminar"
            : s.Esperando ? "Sigo estudiando (cancela la espera)"
            : "Salir sin terminar (esperar " + Math.Round(s.EsperaSeg / 60, 1) + " min)";
    }
}

// La lista de tareas pegada al escritorio. Corre en su propio proceso: Estudio.exe --widget
public class Widget
{
    const string Xaml = @"
<Window xmlns='http://schemas.microsoft.com/winfx/2006/xaml/presentation' xmlns:x='http://schemas.microsoft.com/winfx/2006/xaml'
  Title='Estudio: tareas' Width='320' SizeToContent='Height' WindowStyle='None' ResizeMode='NoResize' AllowsTransparency='True' Background='Transparent'
  ShowInTaskbar='False' ShowActivated='False' WindowStartupLocation='Manual' Foreground='#20302B' FontFamily='Segoe UI' FontSize='14' UseLayoutRounding='True'>
  <Border CornerRadius='14' Background='#F5F6F3' BorderBrush='#C9D6D0' BorderThickness='1' Padding='18,14,18,18'>
    <StackPanel>
      <DockPanel x:Name='Cabecera' Background='Transparent' Cursor='SizeAll' Margin='0,0,0,8'>
        <Button x:Name='VerLista' DockPanel.Dock='Right' Padding='6,2' Margin='0,0,-6,0' BorderThickness='0' FontSize='12' Content='Abrir nota'/>
        <TextBlock FontSize='18' FontWeight='SemiBold' Text='Tareas'/>
      </DockPanel>
      <ScrollViewer VerticalScrollBarVisibility='Auto' MaxHeight='360'><StackPanel x:Name='Lista'/></ScrollViewer>
      <TextBlock x:Name='Vacia' Foreground='#53665F' TextWrapping='Wrap' Margin='0,0,0,8' Text='Nada pendiente.'/>
      <TextBox x:Name='Nueva' Tag='Agregar tarea' Margin='0,4,0,0' AutomationProperties.Name='Agregar tarea'/>
      <TextBlock x:Name='Error' Foreground='#A3341F' FontSize='12' TextWrapping='Wrap' Margin='0,8,0,0' Visibility='Collapsed'/>
      <Button x:Name='Iniciar' Margin='0,12,0,0' Background='#1F5C4A' Foreground='White' BorderBrush='#1F5C4A' Padding='14,10' FontWeight='SemiBold' Content='Iniciar sesión de estudio'/>
    </StackPanel>
  </Border>
</Window>";

    [DllImport("user32.dll", CharSet = CharSet.Unicode)] static extern IntPtr FindWindow(string clase, string titulo);
    [DllImport("user32.dll")] static extern bool IsWindow(IntPtr h);
    [DllImport("user32.dll")] static extern int GetWindowLong(IntPtr h, int i);
    [DllImport("user32.dll")] static extern int SetWindowLong(IntPtr h, int i, int v);

    static readonly string exe = System.Reflection.Assembly.GetExecutingAssembly().Location;
    static readonly string rutaLugar = Path.Combine(Disco.Dir, "widget.json");
    readonly Config cfg;
    readonly ResourceDictionary estilos;
    Window w;
    IntPtr hw;
    string visto;

    T B<T>(string n) where T : class { return (T)w.FindName(n); }

    public Widget(Config c)
    {
        cfg = c;
        estilos = ((Window)XamlReader.Parse(Ventana.Xaml)).Resources;
        var t = new DispatcherTimer { Interval = TimeSpan.FromSeconds(1) };
        t.Tick += (o, e) => Tick();
        t.Start();
        Tick();
    }

    void Tick()
    {
        // La ventana le pertenece al escritorio: si el Explorador se reinicia, se la lleva. También puede tardar en aparecer al prender la PC.
        if (w != null && !IsWindow(hw)) w = null;
        if (w == null)
        {
            IntPtr escritorio = FindWindow("Progman", null);
            if (escritorio == IntPtr.Zero) return;
            Crear(escritorio);
        }
        // Con la pantalla vacía de una sesión no se muestra.
        bool ver = FindWindow(null, "Estudio: fondo") == IntPtr.Zero;
        if (ver != w.IsVisible) { if (ver) w.Show(); else w.Hide(); }
        if (ver) Dibujar();
    }

    void Crear(IntPtr escritorio)
    {
        visto = null;
        w = (Window)XamlReader.Parse(Xaml);
        w.Resources = estilos;
        var ayuda = new WindowInteropHelper(w) { Owner = escritorio };   // así "Mostrar escritorio" no lo esconde
        hw = ayuda.EnsureHandle();
        SetWindowLong(hw, -20, GetWindowLong(hw, -20) | 0x80);   // fuera de Alt+Tab
        HwndSource.FromHwnd(hw).AddHook((IntPtr h, int msg, IntPtr a, IntPtr l, ref bool listo) =>
        {
            // WM_WINDOWPOSCHANGING: siempre debajo de los programas, también al hacerle clic.
            if (msg == 0x46 && (Marshal.ReadInt32(l, 2 * IntPtr.Size + 16) & 4) == 0) Marshal.WriteIntPtr(l, IntPtr.Size, new IntPtr(1));
            return IntPtr.Zero;
        });
        Ubicar();
        B<DockPanel>("Cabecera").MouseLeftButtonDown += (o, e) => { w.DragMove(); Intentar(GuardarLugar); };
        B<Button>("VerLista").Click += (o, e) => Intentar(() =>
        {
            string r = Lista.Ruta(cfg);
            if (!File.Exists(r)) File.WriteAllText(r, "");
            Notas.Abrir(cfg, r);
        });
        B<Button>("Iniciar").Click += (o, e) => Intentar(() => { Agregar(); Process.Start(exe, "--tareas"); });
        B<TextBox>("Nueva").KeyDown += (o, e) => { if (e.Key == Key.Enter) Intentar(Agregar); };
        var quitar = new MenuItem { Header = "Quitar el widget del escritorio" };
        quitar.Click += (o, e) => { try { Arranque.AjustarWidget(false); } catch (Exception) { } Application.Current.Shutdown(); };
        w.ContextMenu = new ContextMenu();
        w.ContextMenu.Items.Add(quitar);
    }

    void Ubicar()
    {
        w.Left = SystemParameters.WorkArea.Right - w.Width - 28;
        w.Top = SystemParameters.WorkArea.Top + 28;
        try
        {
            if (!File.Exists(rutaLugar)) return;
            var p = new JavaScriptSerializer().Deserialize<Dictionary<string, double>>(File.ReadAllText(rutaLugar));
            double x = p["Left"], y = p["Top"], x0 = SystemParameters.VirtualScreenLeft, y0 = SystemParameters.VirtualScreenTop;
            // Si quedó en un monitor que ya no está, vuelve a su esquina.
            if (x > x0 - 200 && x < x0 + SystemParameters.VirtualScreenWidth - 100 && y >= y0 && y < y0 + SystemParameters.VirtualScreenHeight - 100) { w.Left = x; w.Top = y; }
        }
        catch (Exception) { }
    }

    void GuardarLugar()
    {
        Disco.Escribir(rutaLugar, new JavaScriptSerializer().Serialize(new Dictionary<string, double> { { "Left", w.Left }, { "Top", w.Top } }), null);
    }

    void Error(string t)
    {
        var e = B<TextBlock>("Error");
        e.Text = t;
        e.Visibility = t == "" ? Visibility.Collapsed : Visibility.Visible;
    }

    void Intentar(Action a)
    {
        string problema = "";
        try { a(); } catch (Exception ex) { problema = ex.Message; }
        visto = null;
        Dibujar();
        if (problema != "") Error(problema);
    }

    void Agregar()
    {
        var caja = B<TextBox>("Nueva");
        string t = caja.Text.Trim();
        if (t == "") return;
        Lista.Agregar(cfg, t);
        caja.Clear();
    }

    // Se relee solo si el archivo cambió, por ejemplo desde Obsidian o el celular.
    void Dibujar()
    {
        string hoy = DateTime.Now.ToString("yyyy-MM-dd"), ahora;
        List<Lista.Item> items;
        try
        {
            var f = new FileInfo(Lista.Ruta(cfg));
            ahora = hoy + (f.Exists ? f.LastWriteTimeUtc.Ticks + "/" + f.Length : "");
            if (ahora == visto) return;
            items = Lista.Leer(cfg);
        }
        catch (Exception ex) { visto = null; Error(ex.Message); return; }
        visto = ahora;
        Error("");
        var p = B<StackPanel>("Lista");
        p.Children.Clear();
        // Las hechas se ven solo el día en que se marcaron.
        foreach (var x in items.Where(i => !i.Hecha).Concat(items.Where(i => i.Hecha && i.Fecha == hoy)))
        {
            var i = x;
            var txt = new TextBlock { Text = i.Texto, TextWrapping = TextWrapping.Wrap, Opacity = i.Hecha ? 0.55 : 1, TextDecorations = i.Hecha ? TextDecorations.Strikethrough : null };
            var cb = new CheckBox { Content = txt, IsChecked = i.Hecha, Margin = new Thickness(0, 0, 4, 9) };
            AutomationProperties.SetName(cb, i.Texto);
            RoutedEventHandler marcar = (o, e) => { bool si = cb.IsChecked == true; Intentar(() => Lista.Marcar(cfg, i.Texto, si)); };
            cb.Checked += marcar; cb.Unchecked += marcar;
            var borrar = new MenuItem { Header = "Borrar esta tarea" };
            borrar.Click += (o, e) => Intentar(() => Lista.Quitar(cfg, i.Texto, i.Hecha));
            cb.ContextMenu = new ContextMenu();
            cb.ContextMenu.Items.Add(borrar);
            p.Children.Add(cb);
        }
        B<TextBlock>("Vacia").Visibility = p.Children.Count == 0 ? Visibility.Visible : Visibility.Collapsed;
    }
}

public static class Programa
{
    [DllImport("user32.dll")] static extern bool AllowSetForegroundWindow(int pid);

    static readonly string id = Convert.ToBase64String(Encoding.UTF8.GetBytes(Disco.Dir.ToLowerInvariant())).Replace('/', '_');
    public static string Nombre(string que) { return "Estudio-" + (que == "" ? "" : que + "-") + id; }   // uno por carpeta de datos

    public static bool HayWidget()
    {
        Mutex m;
        if (!Mutex.TryOpenExisting(Nombre("widget"), out m)) return false;
        m.Dispose();
        return true;
    }

    [STAThread]
    public static int Main(string[] args)
    {
        bool widget = args.Contains("--widget"), tareas = args.Contains("--tareas"), primera;
        // Una sola instancia: dos pisarían la misma sesión.
        using (var m = new Mutex(true, Nombre(widget ? "widget" : ""), out primera))
        {
            try
            {
                if (!primera) { if (!widget) Avisar(tareas); return 0; }
                if (widget)
                {
                    var a = new Application { ShutdownMode = ShutdownMode.OnExplicitShutdown };
                    var x = new Widget(Disco.LeerConfig());
                    a.Run();
                    GC.KeepAlive(x);
                    return 0;
                }
                var app = new Application { ShutdownMode = ShutdownMode.OnMainWindowClose };
                var v = new Ventana(Disco.LeerConfig(), Disco.LeerSesion());
                if (tareas) v.CargarTareas();
                foreach (bool x in new[] { false, true })
                {
                    bool con = x;
                    ThreadPool.RegisterWaitForSingleObject(new EventWaitHandle(false, EventResetMode.AutoReset, Nombre(con ? "tareas" : "traer")),
                        (o, e) => app.Dispatcher.BeginInvoke(new Action(() => v.Reabrir(con))), null, -1, false);
                }
                app.Run(v.W);
                return 0;
            }
            catch (Exception ex) { MessageBox.Show(ex.Message, "Estudio"); return 2; }
        }
    }

    // Ya hay un Estudio abierto: que venga adelante.
    static void Avisar(bool tareas)
    {
        AllowSetForegroundWindow(-1);
        EventWaitHandle e;
        if (!EventWaitHandle.TryOpenExisting(Nombre(tareas ? "tareas" : "traer"), out e)) { MessageBox.Show("Estudio ya está abierto. Buscalo con Alt+Tab.", "Estudio"); return; }
        e.Set();
        e.Dispose();
    }
}
