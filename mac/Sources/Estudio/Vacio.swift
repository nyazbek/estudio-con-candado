import AppKit
import EstudioCore
import SwiftUI

enum Programas {
    /// Siempre disponibles: hacen falta para la salida de emergencia.
    static let fijos: Set<String> = ["com.apple.finder", "com.apple.Terminal", "com.apple.TextEdit", "com.apple.ActivityMonitor",
                                     "com.apple.systempreferences"]

    static func desde(_ u: URL) -> Programa? {
        guard let id = Bundle(url: u)?.bundleIdentifier else { return nil }
        return Programa(nombre: FileManager.default.displayName(atPath: u.path).replacingOccurrences(of: ".app", with: ""), id: id, ruta: u.path)
    }

    static func catalogo() -> [Programa] {
        let casa = FileManager.default.homeDirectoryForCurrentUser.path
        let dirs = ["/Applications", "/Applications/Utilities", "/System/Applications", "/System/Applications/Utilities", casa + "/Applications"]
        let l = dirs.flatMap { d in ((try? FileManager.default.contentsOfDirectory(atPath: d)) ?? []).filter { $0.hasSuffix(".app") }.map { d + "/" + $0 } }
        return unicos(l.compactMap { desde(URL(fileURLWithPath: $0)) }).filter { !fijos.contains($0.id) && $0.id != Bundle.main.bundleIdentifier }
            .sorted { $0.nombre.localizedCaseInsensitiveCompare($1.nombre) == .orderedAscending }
    }

    /// Los que vienen marcados: los de config.json, o el navegador y Obsidian.
    static func habituales(_ cfg: Config, _ todos: [Programa]) -> [Programa] {
        if !cfg.Programas.isEmpty {
            return cfg.Programas.compactMap { p in p.hasPrefix("/") ? desde(URL(fileURLWithPath: p)) : todos.first { $0.nombre.lowercased() == p.lowercased() } }
        }
        let nav = NSWorkspace.shared.urlForApplication(toOpen: URL(string: "https://example.com")!).flatMap(desde)
        return unicos([nav, todos.first { $0.id == "md.obsidian" }].compactMap { $0 })
    }
}

/// Etapa 4, opcional. Un fondo liso tapa el escritorio y las apps no permitidas se ocultan; nunca se cierran.
/// El Dock y la barra de menú se esconden solo mientras Estudio es la app activa: así funciona presentationOptions.
/// Esas opciones son del proceso: si Estudio se cae, macOS las deshace.
@MainActor
final class Vacio {
    private let motor: Motor
    private let traer: () -> Void
    private var telones: [NSWindow] = []
    private var obs: [NSObjectProtocol] = []
    private var puesto = false

    init(motor: Motor, traer: @escaping () -> Void) { self.motor = motor; self.traer = traer }

    func actualizar() {
        let hace = motor.s.activa && motor.s.vaciar
        if hace && !puesto { poner() } else if !hace && puesto { quitar() }
    }

    private func permitida(_ a: NSRunningApplication) -> Bool {
        if a.activationPolicy != .regular || a.processIdentifier == getpid() { return true }
        guard let id = a.bundleIdentifier else { return true }
        return Programas.fijos.contains(id) || a.executableURL?.path == motor.cfg.ColdTurkey || motor.s.programas.contains { $0.id == id }
    }

    private func poner() {
        puesto = true
        let nc = NSWorkspace.shared.notificationCenter
        obs.append(nc.addObserver(forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main) { [weak self] n in
            guard let a = n.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication else { return }
            MainActor.assumeIsolated { if let self, self.puesto, !self.permitida(a) { a.hide(); self.traer() } }
        })
        obs.append(NotificationCenter.default.addObserver(forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.ponerTelones() }
        })
        ponerTelones()
        for a in NSWorkspace.shared.runningApplications where !permitida(a) { a.hide() }
        NSApp.presentationOptions = [.hideDock, .hideMenuBar]
        traer()
    }

    private func quitar() {
        puesto = false
        obs.forEach { NSWorkspace.shared.notificationCenter.removeObserver($0); NotificationCenter.default.removeObserver($0) }
        obs = []
        telones.forEach { $0.orderOut(nil) }
        telones = []
        NSApp.presentationOptions = []
    }

    private func ponerTelones() {
        telones.forEach { $0.orderOut(nil) }
        telones = NSScreen.screens.map { p in
            let v = NSWindow(contentRect: p.frame, styleMask: .borderless, backing: .buffered, defer: false)
            v.isReleasedWhenClosed = false
            v.level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.desktopIconWindow)) + 1)   // sobre el escritorio, debajo de todo lo demás
            v.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle]
            v.contentView = NSHostingView(rootView: Telon(motor: motor, traer: traer))
            v.setFrame(p.frame, display: true)
            v.orderFront(nil)
            return v
        }
    }

    struct Telon: View {
        @ObservedObject var motor: Motor
        let traer: () -> Void
        var body: some View {
            let finder = Programa(nombre: "Finder", id: "com.apple.finder", ruta: "/System/Library/CoreServices/Finder.app")
            VStack {
                Spacer()
                HStack(spacing: 28) {
                    ForEach([finder] + motor.s.programas) { p in
                        Button { NSWorkspace.shared.openApplication(at: URL(fileURLWithPath: p.ruta), configuration: NSWorkspace.OpenConfiguration()) } label: {
                            VStack(spacing: 8) {
                                Image(nsImage: NSWorkspace.shared.icon(forFile: p.ruta)).resizable().frame(width: 72, height: 72)
                                Text(p.nombre).foregroundStyle(.white.opacity(0.85))
                            }
                        }.buttonStyle(.plain)
                    }
                }
                Spacer()
                Button(action: traer) {
                    Text("Lista de tareas · \(motor.s.tareas.filter(\.hecha).count) de \(motor.s.tareas.count)").fontWeight(.medium)
                        .foregroundStyle(.black).padding(.horizontal, 20).padding(.vertical, 10).background(Capsule().fill(.white))
                }.buttonStyle(.plain).padding(.bottom, 40)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity).background(Color(red: 0.08, green: 0.16, blue: 0.13))
            .ignoresSafeArea()
        }
    }
}
