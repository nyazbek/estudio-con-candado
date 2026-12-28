import AppKit
import EstudioCore
import SwiftUI

@MainActor
final class Delegado: NSObject, NSApplicationDelegate, NSWindowDelegate {
    var motor: Motor!
    var ventana: NSWindow!
    var rapida: IdeaRapida!
    var vacio: Vacio!
    let atajo = Atajo()
    private var actividad: NSObjectProtocol?
    private var reloj: Timer?

    func applicationDidFinishLaunching(_ n: Notification) {
        var cfg = Config(), problema = ""
        do { cfg = try disco.leerConfig() } catch { problema = error.localizedDescription }
        let sesion: Sesion
        do { sesion = try disco.leerSesion() } catch {
            alerta("Estudio no puede abrir la sesión", error.localizedDescription)
            exit(2)
        }
        motor = Motor(disco: disco, cfg: cfg, sesion: sesion)
        motor.aviso = problema
        vacio = Vacio(motor: motor) { [weak self] in self?.traer() }
        rapida = IdeaRapida(motor: motor)
        let ayudaAtajo = atajo.registrar(cfg.Atajo) { [weak self] in self?.rapida.alternar() }

        ventana = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 460, height: 760),
                           styleMask: [.titled, .closable, .miniaturizable, .resizable], backing: .buffered, defer: false)
        ventana.title = "Estudio"
        ventana.isReleasedWhenClosed = false
        ventana.contentMinSize = NSSize(width: 400, height: 560)
        ventana.contentView = NSHostingView(rootView: VistaPrincipal(motor: motor, ayudaAtajo: ayudaAtajo))
        ventana.delegate = self
        ventana.center()
        ventana.setFrameAutosaveName("Estudio")
        app.mainMenu = menu()
        traer()

        let t = Timer(timeInterval: 1, repeats: true) { [weak self] _ in MainActor.assumeIsolated { self?.tick() } }
        RunLoop.main.add(t, forMode: .common)
        reloj = t
        Task { await motor.retomar(); vacio.actualizar() }
        #if DEBUG
        recorrer()
        #endif
    }

    private func tick() {
        motor.tick()
        // Sin esto macOS frena el reloj de una app minimizada, y la espera no contaría bien. No impide que la Mac se duerma.
        if motor.s.activa, actividad == nil {
            actividad = ProcessInfo.processInfo.beginActivity(options: .userInitiatedAllowingIdleSystemSleep, reason: "Sesión de estudio en curso")
        } else if !motor.s.activa, let a = actividad { ProcessInfo.processInfo.endActivity(a); actividad = nil }
        vacio.actualizar()
    }

    func traer() {
        if ventana.isMiniaturized { ventana.deminiaturize(nil) }
        ventana.makeKeyAndOrderFront(nil)
        app.activate(ignoringOtherApps: true)
    }

    func applicationShouldHandleReopen(_ a: NSApplication, hasVisibleWindows v: Bool) -> Bool { traer(); return true }

    func windowShouldClose(_ v: NSWindow) -> Bool {
        if motor.s.activa && motor.s.vaciar { v.orderOut(nil); return false }   // sin Dock no se puede minimizar; se vuelve desde el fondo
        if motor.s.activa || motor.ocupado || motor.probandoEmergencia { v.miniaturize(nil); return false }
        app.terminate(nil)
        return true
    }

    /// Salir (⌘Q) no abre nada: el candado queda puesto y la sesión se retoma al volver.
    func applicationShouldTerminate(_ a: NSApplication) -> NSApplication.TerminateReply {
        guard motor.ocupado else { return .terminateNow }
        // En medio de poner o abrir el candado se espera a que termine. Si no termina, la clave ya está en disco.
        Task {
            for _ in 0..<300 where motor.ocupado { try? await Task.sleep(nanoseconds: 100_000_000) }
            a.reply(toApplicationShouldTerminate: true)
        }
        return .terminateLater
    }

    func applicationWillTerminate(_ n: Notification) { motor.guardarAlSalir() }

    // MARK: menú

    private func menu() -> NSMenu {
        let m = NSMenu()
        func sub(_ t: String, _ items: [NSMenuItem]) {
            let i = NSMenuItem(), s = NSMenu(title: t); items.forEach(s.addItem); i.submenu = s; m.addItem(i)
        }
        func item(_ t: String, _ a: Selector, _ k: String = "", _ destino: AnyObject? = nil) -> NSMenuItem {
            let i = NSMenuItem(title: t, action: a, keyEquivalent: k); i.target = destino; return i
        }
        sub("Estudio", [
            item("Elegir carpeta de notas…", #selector(elegirCarpeta), "", self),
            item("Abrir config.json", #selector(abrirConfig), ",", self),
            .separator(),
            item("Ocultar Estudio", #selector(NSApplication.hide(_:)), "h"),
            item("Salir de Estudio", #selector(NSApplication.terminate(_:)), "q"),
        ])
        sub("Edición", [
            item("Deshacer", Selector(("undo:")), "z"), .separator(),
            item("Cortar", #selector(NSText.cut(_:)), "x"), item("Copiar", #selector(NSText.copy(_:)), "c"),
            item("Pegar", #selector(NSText.paste(_:)), "v"), item("Seleccionar todo", #selector(NSText.selectAll(_:)), "a"),
        ])
        sub("Ventana", [item("Minimizar", #selector(NSWindow.performMiniaturize(_:)), "m"), item("Cerrar", #selector(NSWindow.performClose(_:)), "w")])
        return m
    }

    @objc private func elegirCarpeta() {
        let p = NSOpenPanel()
        p.canChooseDirectories = true; p.canChooseFiles = false; p.canCreateDirectories = true
        p.message = "Las notas van a una subcarpeta «\(motor.cfg.Carpeta)» dentro de la que elijas."
        p.directoryURL = URL(fileURLWithPath: motor.cfg.Vault)
        if p.runModal() == .OK, let u = p.url { motor.cambiarConfig { $0.Vault = u.path } }
    }
    @objc private func abrirConfig() {
        NSWorkspace.shared.open([disco.rutaConfig], withApplicationAt: URL(fileURLWithPath: "/System/Applications/TextEdit.app"), configuration: NSWorkspace.OpenConfiguration())
    }
}
