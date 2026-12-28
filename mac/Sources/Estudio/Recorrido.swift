#if DEBUG
import AppKit
import EstudioCore

/// Solo en la compilación de depuración: con ESTUDIO_CAPTURAS=<carpeta>, la app recorre sus pantallas contra
/// el Cold Turkey simulado y se fotografía a sí misma, sin permisos de Accesibilidad ni de grabación de pantalla.
extension Delegado {
    func recorrer() {
        guard let dir = ProcessInfo.processInfo.environment["ESTUDIO_CAPTURAS"], ProcessInfo.processInfo.environment["ESTUDIO_HOME"] != nil else { return }
        func dormir(_ s: Double) async { try? await Task.sleep(nanoseconds: UInt64(s * 1e9)) }
        func ver(_ t: String, _ ok: Bool, _ x: String = "") { print((ok ? "  ok   " : "  MAL  ") + t + (ok ? "" : " — " + x)); fflush(stdout) }
        func foto(_ n: String, _ w: NSWindow? = nil) async {
            await dormir(0.4)
            let v = (w ?? ventana).contentView!
            let r = v.bitmapImageRepForCachingDisplay(in: v.bounds)!
            v.cacheDisplay(in: v.bounds, to: r)
            try? r.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: "\(dir)/\(n).png"))
        }
        func frente() -> String { NSWorkspace.shared.frontmostApplication?.bundleIdentifier ?? "?" }
        Task { @MainActor in
            let m = motor!
            await dormir(1)
            await foto("1-comprobacion")
            await m.comprobar(); await foto("2-comprobado")
            await m.empezarPruebaEmergencia(minutos: 0.02); await foto("3-emergencia")
            ventana.performClose(nil); await dormir(1.2)
            ver("con algo en curso, cerrar la ventana la minimiza", ventana.isMiniaturized)
            traer()
            let p = Process(); p.executableURL = m.rutaPrueba.appendingPathComponent("Abrir candado de prueba.command")
            p.standardOutput = FileHandle.nullDevice; p.standardError = FileHandle.nullDevice; try? p.run()
            while p.isRunning { await dormir(0.2) }
            await m.verificarPruebaEmergencia(); ver("queda habilitada", m.listo, m.aviso)
            m.marcarManual("mano", true)
            m.agregarTarea("Verificar la traza"); m.agregarTarea("Leer la sección 3 y anotar las dudas para la clase del martes")
            _ = m.permitir(sitio: "arxiv.org"); _ = m.permitir(sitio: "overleaf.com"); await foto("4-antes")

            if ProcessInfo.processInfo.environment["ESTUDIO_CORTAR"] != nil {
                await m.empezar(); await dormir(1); ver("corta la app en plena sesión", m.s.activa, m.aviso); kill(getpid(), SIGKILL)
            }

            // Etapa 4, sin molestar: se permite todo lo que ya estaba abierto, salvo la Calculadora que abre esta prueba.
            let calc = URL(fileURLWithPath: "/System/Applications/Calculator.app")
            let yaEstaba = NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.calculator").first != nil
            m.ponerProgramas(NSWorkspace.shared.runningApplications.filter { $0.activationPolicy == .regular && $0.bundleIdentifier != "com.apple.calculator" && $0.processIdentifier != getpid() }
                .compactMap { $0.bundleURL }.compactMap(Programas.desde))
            m.cambiarConfig { $0.Vaciar = true }; await foto("5-antes-vacia")
            await m.empezar(); ver("empieza", m.s.activa, m.aviso)
            await dormir(1.5); await foto("6-gracia")
            let telones = app.windows.filter { $0.isVisible && $0.styleMask == .borderless && $0.level.rawValue < 0 }
            ver("un telón por pantalla", telones.count == NSScreen.screens.count, "\(telones.count)")
            if let t = telones.first { await foto("7-telon", t) }
            if !yaEstaba {
                let c = try? await NSWorkspace.shared.openApplication(at: calc, configuration: NSWorkspace.OpenConfiguration())
                await dormir(2)
                ver("la app no permitida se oculta y sigue abierta", c?.isHidden == true && c?.isTerminated == false)
                c?.terminate()
            }

            // Etapa 3: el panel toma el teclado sin activar Estudio, probado desde otra app.
            for vez in 1...3 {
                NSWorkspace.shared.runningApplications.first { $0.bundleIdentifier == "com.apple.finder" }?.activate(options: [])
                await dormir(0.8)
                let antes = frente()
                rapida.alternar(); await dormir(0.9)
                let panel = app.windows.first { $0 is PanelRapido }!
                ver("idea rápida \(vez): recibe el teclado sin cambiar de app (\(antes))", panel.isVisible && panel.isKeyWindow && frente() == antes, "\(panel.isVisible) \(panel.isKeyWindow) \(frente())")
                if vez == 1 { await foto("8-rapida", panel) }
                panel.cancelOperation(nil); await dormir(0.3)
                ver("Esc la cierra y el foco queda donde estaba", !panel.isVisible && frente() == antes, frente())
            }
            _ = await m.guardarIdea("Buscar el paper de Hull")
            m.marcar(m.s.tareas[0].id, true)
            traer(); ventana.performClose(nil); await dormir(1)
            ver("con la pantalla vacía, cerrar la ventana la esconde", !ventana.isVisible && m.s.activa)
            let t0 = m.s.transcurrido; await dormir(10)
            ver("escondida, el tiempo sigue contando", abs(m.s.transcurrido - t0 - 10) < 2, "\(m.s.transcurrido - t0)")
            traer()
            while m.enGracia { await dormir(0.5) }
            await foto("9-despues-de-la-gracia")
            await m.salida(); await dormir(2); await foto("10-esperando"); await m.salida()
            m.marcar(m.s.tareas[1].id, true); await m.terminar()
            await dormir(1.2); await foto("11-terminada")
            ver("termina y saca el telón", !m.s.activa && !app.windows.contains { $0.isVisible && $0.level.rawValue < 0 } && app.presentationOptions == [], m.aviso)
            app.terminate(nil)
        }
    }
}
#endif
