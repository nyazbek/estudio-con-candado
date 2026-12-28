import AppKit
import Carbon.HIToolbox
import EstudioCore
import SwiftUI

/// Combinación global. RegisterEventHotKey no necesita permisos de Accesibilidad.
@MainActor
final class Atajo {
    private var ref: EventHotKeyRef?
    private var alUsar: (() -> Void)?

    private static let teclas: [String: Int] = [
        "a": kVK_ANSI_A, "b": kVK_ANSI_B, "c": kVK_ANSI_C, "d": kVK_ANSI_D, "e": kVK_ANSI_E, "f": kVK_ANSI_F, "g": kVK_ANSI_G, "h": kVK_ANSI_H,
        "i": kVK_ANSI_I, "j": kVK_ANSI_J, "k": kVK_ANSI_K, "l": kVK_ANSI_L, "m": kVK_ANSI_M, "n": kVK_ANSI_N, "o": kVK_ANSI_O, "p": kVK_ANSI_P,
        "q": kVK_ANSI_Q, "r": kVK_ANSI_R, "s": kVK_ANSI_S, "t": kVK_ANSI_T, "u": kVK_ANSI_U, "v": kVK_ANSI_V, "w": kVK_ANSI_W, "x": kVK_ANSI_X,
        "y": kVK_ANSI_Y, "z": kVK_ANSI_Z, "0": kVK_ANSI_0, "1": kVK_ANSI_1, "2": kVK_ANSI_2, "3": kVK_ANSI_3, "4": kVK_ANSI_4, "5": kVK_ANSI_5,
        "6": kVK_ANSI_6, "7": kVK_ANSI_7, "8": kVK_ANSI_8, "9": kVK_ANSI_9, "space": kVK_Space, "espacio": kVK_Space,
    ]

    /// Devuelve el texto de ayuda, o el problema.
    func registrar(_ combo: String, _ f: @escaping () -> Void) -> String {
        if combo.trimmingCharacters(in: .whitespaces).isEmpty { return "" }
        var mod = 0, tecla: Int?, valido = true
        for p in combo.lowercased().split(separator: "+").map({ $0.trimmingCharacters(in: .whitespaces) }) {
            switch p {
            case "ctrl", "control": mod |= controlKey
            case "alt", "option", "opcion", "opción": mod |= optionKey
            case "cmd", "command", "comando": mod |= cmdKey
            case "shift": mod |= shiftKey
            default: if tecla == nil, let t = Self.teclas[p] { tecla = t } else { valido = false }
            }
        }
        guard valido, let tecla, mod != 0 else { return "El atajo «\(combo)» de config.json no es válido." }
        alUsar = f
        var tipo = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), { _, _, yo in
            let a = Unmanaged<Atajo>.fromOpaque(yo!).takeUnretainedValue()
            MainActor.assumeIsolated { a.alUsar?() }
            return noErr
        }, 1, &tipo, Unmanaged.passUnretained(self).toOpaque(), nil)
        let id = EventHotKeyID(signature: OSType(0x4553_5455), id: 1)
        guard RegisterEventHotKey(UInt32(tecla), UInt32(mod), id, GetApplicationEventTarget(), 0, &ref) == noErr
        else { return "\(combo) ya lo usa otra app. Podés cambiarlo en config.json." }
        return "\(combo) la anota desde cualquier app."
    }
}

final class PanelRapido: NSPanel {
    override var canBecomeKey: Bool { true }
    override func cancelOperation(_ s: Any?) { orderOut(nil) }
}

/// Un panel que recibe el teclado sin activar Estudio: la app de abajo nunca deja de ser la activa, y el foco vuelve solo.
@MainActor
final class IdeaRapida: NSObject, NSWindowDelegate {
    private let panel: PanelRapido
    private let motor: Motor
    private let estado = Estado()
    private var abierta = Date.distantPast

    final class Estado: ObservableObject { @Published var texto = ""; @Published var problema = ""; @Published var veces = 0 }

    init(motor: Motor) {
        self.motor = motor
        panel = PanelRapido(contentRect: NSRect(x: 0, y: 0, width: 500, height: 92), styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        super.init()
        panel.level = .floating
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.hidesOnDeactivate = false
        panel.isOpaque = false; panel.backgroundColor = .clear; panel.hasShadow = true
        panel.isMovableByWindowBackground = true
        panel.title = "Idea para el inbox"
        panel.delegate = self
        panel.contentView = NSHostingView(rootView: Vista(estado: estado) { [weak self] in self?.guardar() })
    }

    func alternar() {
        if panel.isVisible { panel.orderOut(nil); return }
        estado.problema = ""
        abierta = Date()
        if let p = NSScreen.main?.visibleFrame { panel.setFrameOrigin(NSPoint(x: p.midX - 250, y: p.minY + p.height * 0.66)) }
        panel.orderFrontRegardless()
        panel.makeKey()
        estado.veces += 1
    }

    // Recién abierta, perder el foco no es una decisión de la persona: lo recupera. Después se esconde, y lo escrito queda.
    func windowDidResignKey(_ n: Notification) {
        guard panel.isVisible else { return }
        if Date().timeIntervalSince(abierta) > 0.7 { panel.orderOut(nil) } else {
            DispatchQueue.main.async { if self.panel.isVisible { self.panel.makeKey() } }
        }
    }

    private func guardar() {
        let t = estado.texto
        if t.trimmingCharacters(in: .whitespaces).isEmpty { return }
        Task {
            if let p = await motor.guardarIdea(t) { estado.problema = p; return }
            estado.texto = ""
            panel.orderOut(nil)
        }
    }

    struct Vista: View {
        @ObservedObject var estado: Estado
        let guardar: () -> Void
        @FocusState private var foco: Bool
        var body: some View {
            VStack(alignment: .leading, spacing: 8) {
                TextField("Se me vino a la cabeza…", text: $estado.texto).textFieldStyle(.plain).font(.title3).focused($foco).onSubmit(guardar)
                Text(estado.problema.isEmpty ? "Enter la guarda y volvés a lo tuyo. Esc cierra." : estado.problema)
                    .font(.caption).foregroundStyle(estado.problema.isEmpty ? Color.secondary : .red).lineLimit(2)
            }
            .padding(18).frame(width: 500, height: 92, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 14).fill(Color(nsColor: .windowBackgroundColor)))
            .overlay(RoundedRectangle(cornerRadius: 14).stroke(Color.verde.opacity(0.6)))
            .onChange(of: estado.veces) { foco = true }
            .onAppear { foco = true }
        }
    }
}
