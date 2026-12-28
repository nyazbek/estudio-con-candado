# Estudio para Mac

Sesiones de estudio con candado. Escribís qué vas a terminar y qué sitios necesitás; el resto de la web queda bloqueado con Cold Turkey hasta que marcás todo, o hasta 60 minutos después de pedir salir.

Hecha siguiendo [MAC.md](../MAC.md), con el programa de Windows de este repo como referencia.

## Puesta en marcha

**Todavía no se probó con el Cold Turkey real**, solo con uno simulado. La app no deja empezar sesiones hasta que hagas los pasos 1 a 3.

1. Instalá [Cold Turkey Blocker](https://getcoldturkey.com), activá **Pro** y poné su extensión en cada navegador que uses. Un navegador sin la extensión no se bloquea. Safari pide además [acceso total al disco](https://getcoldturkey.com/support/extensions/mac/safari/full-disk-access) para Cold Turkey.
2. Compilá con `./build.sh` (necesita `xcode-select --install`), abrí `Estudio.app` y tocá **Crear el bloque de prueba y comprobar**. Solo bloquea example.com, con la clave `prueba123`.
3. Tocá **Probar la salida de emergencia** y seguí lo que dice. Es obligatorio: si algo falla en una sesión real, es tu única salida.
4. Hacé las comprobaciones manuales de la lista. Para probar el reinicio y la apertura a mano podés activar en Cold Turkey el bloque «Estudio: prueba» con una clave que conozcas.
5. Antes de usarla en serio, probá una sesión corta. En el menú Estudio › Abrir config.json poné `"GraciaMin": 1`, `"EsperaMin": 2` y `"EmergenciaMin": 1`, y volvé a abrir la app:
   - terminar con todas las tareas marcadas;
   - desbloquear en la gracia;
   - pasada la gracia, pedir salir y cumplir la espera;
   - forzar el cierre (⌥⌘Esc) y reabrir;
   - reiniciar la Mac en medio de una sesión;
   - abrir el candado con la salida de emergencia.

   Después volvé a 3, 60 y 10.

Si el paso 2 falla en «El bloque de prueba existe…», puede ser por esto: la guía oficial de Cold Turkey no documenta `-add-block` ni `-status`, que en Windows sí funcionan.
- Sin `-add-block`: creá a mano en Cold Turkey un bloque con el nombre exacto que indica el error. Cada combinación de sitios usa uno; para no repetirlo, creá un único bloque y poné su nombre en `Bloque`.
- Sin `-status`: la app no puede saber si el candado está puesto y no va a dejar empezar. Hay que buscar otra forma de consultarlo antes de usarla.

## Si algo falla

El candado no vence solo. **Con una sesión en curso, no borres `~/.estudio` ni `~/Estudio emergencia`.**

1. Reiniciá la Mac: Estudio se abre solo y retoma la sesión.
2. Si no abre el candado, hacé doble clic en `~/Estudio emergencia/Abrir candado.command`. No usa la app: hace una cuenta de unos 10 minutos, muestra la clave y abre el candado.

## Configuración

`~/.estudio/config.json`. Se lee al abrir la app y no afecta una sesión en curso.

| Clave | Qué es | De fábrica |
|---|---|---|
| `ColdTurkey` | Ruta al ejecutable | La de Aplicaciones |
| `Vault`, `Carpeta` | Dónde van las notas | El vault de Obsidian, o `~/Estudio` |
| `GraciaMin`, `EsperaMin`, `EmergenciaMin` | Minutos | 3, 60, 10 |
| `Atajo` | Anotar una idea desde cualquier app; vacío lo desactiva | `Ctrl+Alt+I` (Alt es ⌥) |
| `Vaciar` | Pantalla vacía | `false` |
| `Programas` | Apps que vienen marcadas en la pantalla vacía | El navegador y Obsidian |
| `Bloque` | Usar siempre este bloque de Cold Turkey | Vacío |

**Pantalla vacía:** tapa el escritorio y oculta, sin cerrarlas, las apps que no elegiste. Viene apagada porque la guía aconseja sumarla después de unos días de uso. El Dock y la barra de menú se esconden solo con Estudio al frente; es un límite de macOS.

## Desarrollo

- `./build.sh` compila `Estudio.app` con las herramientas de línea de comandos de Xcode. No lo corras durante una sesión.
- `pruebas/correr.sh` prueba la lógica con un Cold Turkey simulado.
- `pruebas/ventana.sh [carpeta]` recorre la app real y deja fotos; `pruebas/ventana.sh [carpeta] corte` la mata en plena sesión y la retoma.

La clave se guarda cifrada en `~/.estudio/sesion.json`, atada a esta Mac y a tu usuario. No está en el Llavero porque, sin firma de desarrollador, recompilar la app podría dejarla sin acceso.

## Límites

Es tu Mac: siempre hay formas de saltearlo. La idea es que sea más trabajo que volver a estudiar.

## Desinstalar

Sin una sesión en curso, borrá la carpeta `mac`, `~/.estudio`, `~/Estudio emergencia`, `~/Library/LaunchAgents/local.estudio.retomar.plist` si existe, y los bloques «Estudio: …» de Cold Turkey.
