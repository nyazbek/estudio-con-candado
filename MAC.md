# Estudio para Mac: guía para construirlo

Este repo es una app de Windows y no corre en Mac. Esta guía es para que un agente, **trabajando en la Mac donde se va a usar**, haga una versión propia. `Estudio.cs` sirve como referencia del comportamiento, no para traducirlo línea por línea.

**Nada de esta guía se probó en una Mac.** Está separado lo que documenta el fabricante, lo que comprobamos en Windows y lo que hay que averiguar.

## Reglas para el agente

1. **El candado con contraseña no vence solo.** Un error puede dejar a la persona bloqueada sin conocer la clave. Hasta completar las pruebas de la etapa 1, usá solo un bloque de prueba que no bloquee nada importante y una contraseña que la persona conozca.
2. Contale qué vas a hacer antes de crear bloques en Cold Turkey o de activar uno.
3. No empieces sesiones reales por ella.
4. Avanzá por etapas. Cada una tiene que servir por sí sola antes de pasar a la siguiente.
5. Si te pide saltearse una sesión en curso, recordale que la app existe para eso y que tiene la espera de 60 minutos.

## Requisitos

- [Cold Turkey Blocker](https://getcoldturkey.com) **Pro**: la contraseña por comandos es solo de Pro. La compra y la activación las hace la persona.
- La extensión de Cold Turkey en cada navegador que use. Safari tiene [requisitos propios](https://getcoldturkey.com/support/extensions/mac/safari/full-disk-access).
- Las herramientas de línea de comandos de Xcode (`xcode-select --install`), para compilar Swift.

Recomendado: una app nativa en Swift con SwiftUI o AppKit. La pantalla vacía y el control de otras apps usan AppKit.

## Etapa 1: comprobar el candado

La [guía oficial](https://getcoldturkey.com/support/user-guide) documenta estos comandos para Mac:

```sh
CT="/Applications/Cold Turkey Blocker.app/Contents/MacOS/Cold Turkey Blocker"
"$CT" -add "Bloque" -web "sitio"
"$CT" -add "Bloque" -exception "sitio"
"$CT" -start "Bloque" -password CLAVE     # sin espacios ni comillas en la clave
"$CT" -stop "Bloque" -password CLAVE
```

En Windows, con la versión 4.9, usamos además `-add-block "Bloque"`, que crea un bloque, y `-status "Bloque"`, cuya respuesta termina en `Enabled` o `Disabled`. Probá si existen en Mac. Si falta `-add-block`, la persona puede crear los bloques a mano. Si falta `-status`, buscá otra forma confiable de saber si el candado está puesto. **Sin eso no sigas:** la app no podría saber si abrió o cerró.

Con un bloque de prueba, averiguá y anotá:

- [ ] ¿`-start` con contraseña lo activa, y `-stop` con la misma lo desactiva?
- [ ] ¿`-stop` con otra contraseña, o sin contraseña, lo deja puesto?
- [ ] ¿Los comandos funcionan con la ventana de Cold Turkey abierta? En Windows los ignora sin dar error.
- [ ] ¿El candado sigue después de reiniciar la Mac?
- [ ] ¿La persona puede abrirlo a mano desde Cold Turkey, escribiendo la clave? De eso depende la salida de emergencia.

No des por hecho que un comando funcionó porque no dio error: después de cada `-start` o `-stop`, comprobá el estado. En Windows lo consultamos hasta 5 veces, cada medio segundo, y usamos un límite de 20 segundos por comando.

## Etapa 2: la sesión

### Antes de empezar

- La persona escribe una o más **tareas**. Sin tareas no se puede empezar.
- Elige **qué sitios permite hoy**. Los usados antes aparecen como sugerencias, siempre sin marcar. El resto de la web se bloquea.

### Durante

- **Gracia, 3 minutos:** puede desbloquear al instante. Conserva las tareas, para corregir y volver a empezar.
- Puede marcar, desmarcar y agregar tareas, pero no quitarlas.
- **Terminar** se habilita solo con todas las tareas marcadas.
- **Salir sin terminar:** pide salir y espera 60 minutos, contados solo con la app abierta y la Mac encendida. Al tocar de nuevo cancela la espera, y si después la pide otra vez empieza de cero. Cumplida la espera, sale cuando ella lo confirma.
- Cerrar la ventana la minimiza. Si la app se cierra o la Mac se reinicia, el bloqueo sigue y la sesión se retoma.
- Los tiempos y el bloque se copian al empezar. Cambiar la configuración no afloja una sesión en curso.

### Se me vino a la cabeza

Un campo para anotar ideas sin salir de la sesión. Cada idea va a un `Inbox.md` y a la nota de la sesión:

```
- [ ] La idea · 2026-12-25 · [[Sesión 2026-12-25 1530]]
```

La nota de cada sesión es un Markdown con estado, tareas e ideas. La app reescribe solo lo que está entre `%% estudio:inicio … %%` y `%% estudio:fin %%`, y conserva lo que la persona escriba afuera. La carpeta es un vault de Obsidian, si usa, o la que ella elija. Un error al escribir notas nunca tiene que impedir abrir el candado.

### Orden para cerrar y abrir el candado

**Al empezar:**

1. Generar una clave aleatoria de letras y números.
2. Preparar el bloque y comprobar que esté inactivo.
3. **Guardar la clave en disco y la copia de emergencia antes de cerrar el candado.** Así un corte de luz no la pierde.
4. Cerrar el candado y comprobarlo.
5. Si falla, descartar la clave solo si consta que el candado no quedó puesto. Ante la duda, conservarla.

**Al terminar:**

1. Guardar que el cierre ya está autorizado, y el motivo.
2. Abrir el candado y comprobarlo.
3. Recién ahí borrar la clave y dar por terminada la sesión.

**Al abrir la app con una sesión activa:** si el cierre ya estaba autorizado, completarlo. Si no, comprobar que el candado siga puesto y volver a ponerlo con la misma clave si hace falta. Recién prendida la máquina, Cold Turkey puede tardar: en Windows reintentamos 4 veces, cada 5 segundos.

Escribí el archivo de la sesión aparte y reemplazá el anterior de una vez, con una copia de respaldo que también tenga la clave actual. En Mac, la clave puede ir al Llavero.

### Salida de emergencia

Cada sesión deja, fuera de la carpeta de la app, un guion que abre el candado **sin usar la app**. Para que no sirva de atajo, tarda unos 10 minutos: la clave está cifrada con el resultado de una cuenta que solo se puede hacer paso por paso. Un enlace discreto, "¿Algo falló?", explica dónde está, sin un botón que lleve ahí.

La cuenta es el acertijo de tiempo de Rivest, Shamir y Wagner:

1. Generar dos primos grandes, `p` y `q`, con `N = p·q` de 2048 bits. Nunca guardarlos.
2. Medir cuántas veces por segundo la máquina eleva al cuadrado módulo `N`, **con el mismo lenguaje que va a usar el guion**, y elegir `T` para llegar a los minutos buscados. Usá la mediana de varias mediciones: con la mejor, en Windows tardaba bastante más de lo pedido.
3. La app calcula `x = 3^(2^T mod φ(N)) mod N` al instante, porque conoce `φ(N) = (p-1)(q-1)`.
4. Guardar `N`, `T`, la clave combinada por XOR con `SHA-256(x)` y un hash de la clave para comprobar el resultado.
5. El guion no conoce `φ(N)`, así que eleva 3 al cuadrado `T` veces. Después muestra la clave, abre el candado y comprueba el estado. Si no se abrió, explica qué hacer y permite reintentar.

El guion tiene que mostrar el avance y usar solo lo que ya esté instalado en esa Mac. En `Estudio.cs`, mirá `GuardarEmergencia` y `Guion`.

### Qué bloquear

Los comandos agregan sitios pero no los quitan, así que cada combinación de sitios permitidos usa su propio bloque, por ejemplo "Estudio: arxiv.org, overleaf.com".

En Windows, `*.*` bloquea solo las direcciones con un punto. Para alcanzar los servidores locales agregamos también `localhost`, `localhost:*`, `[*]*`, el nombre de la máquina y el nombre con `:*`. Los permitidos van como `-exception`. Comprobá en cada navegador que un sitio permitido abra, que otro no, y que `localhost` tampoco.

## Etapa 3: comodidades

- **Abrir sola al iniciar sesión**, solo mientras haya una sesión en curso. Mirá `SMAppService` o un LaunchAgent.
- **Atajo global para anotar una idea.** Abre una ventanita, Enter guarda, Esc cierra sin guardar, y el foco vuelve a donde estaba. En Windows a veces otra ventana le robaba el foco apenas abría: probalo varias veces y desde distintas apps.

## Etapa 4: la pantalla vacía

Es opcional, y conviene dejarla para cuando lo anterior lleve unos días funcionando.

En Windows, la sesión esconde la barra de tareas y el escritorio, y muestra un fondo liso con íconos de los programas permitidos. **Las ventanas de los demás se minimizan, nunca se cierran**, para no perder trabajo sin guardar.

En Mac existe `NSApplication.presentationOptions`. Según una [nota técnica de Apple](https://developer.apple.com/library/archive/technotes/KioskMode/Introduction/Introduction.html) de 2009, que ya no se actualiza:

- `hideDock` esconde el Dock y `hideMenuBar` la barra de menú. `hideMenuBar` exige `hideDock`; una combinación inválida lanza una excepción.
- Rigen las opciones de **la app que está activa**. Es probable que el Dock y la barra vuelvan al pasar a otra app permitida: comprobalo antes de diseñar alrededor de esto.
- No dice qué pasa si la app se cierra de golpe. Probalo.

No uses `disableForceQuit`, `disableSessionTermination` ni `disableProcessSwitching`: dejarían a la persona sin salida si algo falla, y sin poder cambiar entre las apps permitidas.

Para las apps no permitidas, `NSWorkspace` avisa cuál se activa y `NSRunningApplication.hide()` puede esconderla. Dejá siempre disponibles Finder, Terminal, un editor de texto, Monitor de Actividad y Ajustes del Sistema: hacen falta para la emergencia. Los programas habituales vienen marcados y se pueden sumar otros antes de empezar.

## Antes de usarla en serio

Primero automatizá lo que puedas con un Cold Turkey simulado: un ejecutable que responda a los mismos comandos y guarde el estado en un archivo. `pruebas/coldturkey-falso.cs` es el de Windows. Cubrí también que el comando falle, tarde o no haga nada.

Después, con la persona presente y tiempos cortos (por ejemplo, 1 minuto de gracia y 2 de espera):

- [ ] Terminar con todas las tareas marcadas abre el candado.
- [ ] Desbloquear en la gracia funciona y conserva las tareas.
- [ ] Pasada la gracia, salir exige la espera completa.
- [ ] Forzar el cierre de la app y reabrirla retoma la sesión.
- [ ] Reiniciar la Mac en medio de una sesión la retoma.
- [ ] La salida de emergencia abre el candado **sin usar la app**.

La última no es opcional. Si no funciona, la app no está lista.
