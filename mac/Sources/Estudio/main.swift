import AppKit
import EstudioCore

let disco = Disco.habitual()

func alerta(_ t: String, _ detalle: String) {
    let a = NSAlert(); a.messageText = t; a.informativeText = detalle
    NSApp.activate(ignoringOtherApps: true); a.runModal()
}

// Una sola instancia por carpeta de datos: dos pisarían la misma sesión.
let candadoInstancia: Int32 = {
    try? FileManager.default.createDirectory(at: disco.dir, withIntermediateDirectories: true)
    return open(disco.dir.appendingPathComponent("instancia.lock").path, O_CREAT | O_RDWR | O_CLOEXEC, 0o600)
}()

let app = NSApplication.shared
app.setActivationPolicy(.regular)
if candadoInstancia < 0 || flock(candadoInstancia, LOCK_EX | LOCK_NB) != 0 {
    alerta("Estudio ya está abierto", "Buscalo con ⌘ Tab o en el Dock.")
    exit(1)
}
let delegado = MainActor.assumeIsolated { Delegado() }
app.delegate = delegado
app.run()
