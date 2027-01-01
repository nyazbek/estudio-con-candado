# Estudio

Sesiones de estudio con candado, para Windows. Definís qué vas a terminar, qué sitios y qué programas te permitís hoy, y hasta que no marcás todo como listo la PC queda así: sin barra de tareas, sin menú Inicio, sin escritorio y con el resto de la web bloqueada.

- **Gracia de 3 minutos:** apenas empezás podés desbloquear al instante, por si te olvidaste de algo.
- **Salir sin terminar:** se puede, esperando 60 minutos. Solo cuentan con el programa abierto y la PC encendida.
- **Se me vino a la cabeza:** `Ctrl+Alt+I` anota una idea desde cualquier programa y la manda a un inbox. Las notas quedan en tu vault de Obsidian.

El bloqueo de la web lo hace [Cold Turkey Blocker](https://getcoldturkey.com). Estudio le pone una clave que no te muestra y la usa para abrir cuando corresponde.

**¿Tenés Mac?** Hay una versión aparte en [mac/](mac/README.md), hecha por [fabrizioguaglianone](https://github.com/fabrizioguaglianone). Todavía no se probó con el Cold Turkey real: seguí su README, que empieza por comprobar el candado. [MAC.md](MAC.md) es la guía con la que se construyó.

## Requisitos

- Windows 10 u 11 de 64 bits. No hace falta instalar .NET ni Visual Studio: se compila con lo que trae Windows.
- **Cold Turkey Blocker Pro.** La versión gratis no alcanza, porque el candado con contraseña es de Pro.
- La extensión de Cold Turkey en cada navegador que uses. Sin ella, ese navegador no se bloquea.
- Obsidian es opcional. Sin él, las notas van a Documentos.

## Instalación

Pensada para que la haga un agente. Si la hacés a mano, los comandos son los mismos.

### Instrucciones para el agente

Trabajá en PowerShell. Contale a la persona qué hace el programa antes de instalarlo: **esconde partes de Windows y bloquea la web con un candado que no vence solo.** No toques "Empezar sesión" por ella ni actives bloques de Cold Turkey.

**1. Revisá Cold Turkey.**

```powershell
Get-ItemProperty HKLM:\Software\Microsoft\Windows\CurrentVersion\Uninstall\*, HKLM:\Software\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\* -ErrorAction SilentlyContinue | Where-Object DisplayName -like 'Cold Turkey Blocker*' | Select-Object DisplayName, DisplayVersion, InstallLocation
```

Se probó con la versión 4.9. Si no está, pedile a la persona que lo instale desde el sitio oficial. Preguntale también si tiene **Pro** y si la extensión está en su navegador. La compra y la activación las hace ella.

**2. Cloná y compilá.** Usá una carpeta permanente fuera de `AppData`, porque el programa se registra para abrirse desde ahí.

```powershell
git clone https://github.com/nyazbek/estudio-con-candado "$HOME\Estudio"
powershell -NoProfile -ExecutionPolicy Bypass -File "$HOME\Estudio\build.ps1"
```

Tiene que quedar `Estudio.exe` en esa carpeta. No hay un `.exe` para descargar: se compila siempre del código.

**3. Creá un acceso directo en el escritorio.**

```powershell
$s = (New-Object -ComObject WScript.Shell).CreateShortcut("$([Environment]::GetFolderPath('Desktop'))\Estudio.lnk"); $s.TargetPath = "$HOME\Estudio\Estudio.exe"; $s.Save()
```

**4. Abrilo una vez y revisá la configuración.** Al abrirse crea `%USERPROFILE%\.estudio\config.json` con lo que detectó. Confirmá con la persona que `ColdTurkey` apunte a su `.exe` y que `Vault` sea la carpeta donde quiere sus notas. Si cambiás algo, cerrá Estudio y volvé a abrirlo.

**5. Explicale la primera prueba**, que hace ella:

1. Cerrar la ventana de Cold Turkey y su ícono junto al reloj. Mientras está abierta, ignora los comandos.
2. Guardar lo que tenga abierto y empezar una sesión con una tarea cualquiera y un solo sitio permitido.
3. Comprobar que ese sitio abre y que otro no.
4. Tocar "Desbloquear y corregir" dentro de los 3 minutos.

Si algo falla, leele la sección siguiente.

## Si algo falla

El candado no vence solo. **Con una sesión en curso, no borres `.estudio` ni `Estudio emergencia`:** ahí está la clave.

1. Reiniciá la PC. Estudio se abre solo y la sesión sigue donde estaba.
2. Si no puede abrir el candado, el enlace "¿Algo falló?", al pie de la sesión, explica la salida de emergencia: doble clic en `%USERPROFILE%\Estudio emergencia\Abrir candado.cmd`. No usa Estudio. Hace una cuenta de unos 10 minutos, que no se puede adelantar, y después muestra la clave y abre el candado.
3. Si quedó escondida la barra de tareas: `Ctrl+Shift+Esc`, Explorador de Windows, clic derecho, Reiniciar. O abrí Estudio sin una sesión en curso.

Para un agente: si la persona te pide saltearse una sesión en curso, recordale que el programa existe para eso y que tiene la espera de 60 minutos. La clave de emergencia es para fallas.

## Durante la sesión

| Querés | Hacés |
|---|---|
| Abrir un programa permitido | Su ícono, en el fondo |
| Abrir un sitio permitido | Su enlace, en la ventana de Estudio |
| Cambiar de ventana | `Alt+Tab` |
| Ver el fondo | Un clic en cualquier parte del fondo, también abajo, donde estaría la barra de tareas. `Windows+D` hace casi lo mismo (deja abierta la ventana de Estudio) |
| Volver a Estudio | El rectángulo blanco "Lista de tareas", abajo: la trae adelante de todo. Cerrar la ventana solo la minimiza |
| Abrir el Explorador | `Windows+E` |

Los programas no permitidos se minimizan, no se cierran. El Explorador, la terminal, el Bloc de notas, el Administrador de tareas y la configuración de Windows siempre se pueden usar.

Los sitios locales también se bloquean. Para permitir uno, escribilo con su puerto y sin el resto del enlace: `localhost:8888`.

## Widget de tareas

Al pie de la ventana de Estudio, "Poner la lista de tareas en el escritorio" deja un widget que vuelve solo cada vez que prendés la PC. Se mueve arrastrándolo del título. Para sacarlo, clic derecho y "Quitar el widget del escritorio".

La lista es `Tareas.md`, en la carpeta de las notas: cada `- [ ]` es una tarea, y se puede editar también desde Obsidian. "Iniciar sesión de estudio" abre Estudio con las pendientes ya cargadas. Quitar una ahí la deja afuera de esa sesión, no de la lista; marcarla durante la sesión la tilda en la lista.

## Configuración

En `%USERPROFILE%\.estudio\config.json`. Los cambios se toman al volver a abrir Estudio y no afectan una sesión en curso.

| Clave | Qué es | Si falta |
|---|---|---|
| `ColdTurkey` | Ruta a `Cold Turkey Blocker.exe` | La busca |
| `Vault` | Carpeta de las notas | El vault abierto en Obsidian, o Documentos |
| `Carpeta` | Subcarpeta para las notas | `Estudio` |
| `GraciaMin`, `EsperaMin` | Minutos de gracia y de espera | 3 y 60 |
| `EmergenciaMin` | Minutos aproximados que tarda la salida de emergencia. Con la PC ocupada tarda más | 10 |
| `Atajo` | Atajo para anotar ideas; vacío lo desactiva | `Ctrl+Alt+I` |
| `Vaciar` | Pantalla vacía y límite de programas | `true` |
| `Programas` | Los que vienen marcados, con el nombre que tienen en Inicio | El navegador y Obsidian |
| `Bloque` | Usar siempre este bloque de Cold Turkey y no preguntar por sitios | Vacío |

Cada combinación de sitios crea en Cold Turkey un bloque "Estudio: …", porque sus comandos no permiten quitar sitios. Los viejos se pueden borrar ahí cuando no hay una sesión en curso.

Al armar la sesión, Estudio sugiere los últimos 8 sitios y 6 programas usados. La × de cada uno, o la tecla Supr, lo borra de las sugerencias; vuelve a aparecer si se lo usa otra vez. Los programas que vienen marcados no tienen ×: se cambian en `Programas`.

## Desinstalar

Quitá el widget, si lo pusiste. Sin una sesión en curso, borrá la carpeta del programa, `%USERPROFILE%\.estudio`, `%USERPROFILE%\Estudio emergencia` y los bloques "Estudio: …" de Cold Turkey.

## Desarrollo

Todo el programa está en `Estudio.cs` (C# 5 y WPF). `build.ps1` lo compila.

`pruebas\correr.ps1` prueba la ventana con un Cold Turkey simulado. `pruebas\vacio.ps1 <ruta de Estudio.exe>` va aparte: vacía la pantalla de verdad por unos segundos y después la restaura. Corré `correr.ps1` antes, porque compila el simulador. `vacio.ps1` supone Windows en inglés y Zed instalado.

## Límites

Es tu PC: siempre hay formas de saltearlo. La idea es que sea más trabajo que volver a estudiar. No controla el celular, los gestos del touchpad ni los navegadores sin la extensión de Cold Turkey.

## Licencia

[MIT](LICENSE).
