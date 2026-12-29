import Foundation

/// Con una sesión en curso, macOS abre Estudio al iniciar sesión: la espera solo corre con la app abierta.
/// El LaunchAgent se escribe pero no se carga, así recién actúa en el próximo inicio de sesión.
public enum Arranque {
    static let nombre = "local.estudio.retomar"

    static func ajustar(_ activo: Bool, dir: URL, app: String) throws {
        let r = dir.appendingPathComponent(nombre + ".plist")
        if activo {
            let p: [String: Any] = ["Label": nombre, "ProgramArguments": ["/usr/bin/open", app], "RunAtLoad": true, "ProcessType": "Interactive"]
            try Disco.escribir(PropertyListSerialization.data(fromPropertyList: p, format: .xml, options: 0), en: r)
        } else if FileManager.default.fileExists(atPath: r.path) { try FileManager.default.removeItem(at: r) }
    }
}
