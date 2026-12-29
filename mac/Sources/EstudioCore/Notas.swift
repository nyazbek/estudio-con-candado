import Foundation

public struct Notas: Sendable {
    static let ini = "%% estudio:inicio (esta parte la reescribe la app) %%"
    static let marcaIni = "%% estudio:inicio"
    static let fin = "%% estudio:fin %%"

    public let carpeta: URL
    public init(_ c: Config) { carpeta = URL(fileURLWithPath: (c.Vault as NSString).expandingTildeInPath).appendingPathComponent(c.Carpeta) }

    public var inbox: URL { carpeta.appendingPathComponent("Inbox.md") }

    private static func fecha(_ d: Date, _ f: String) -> String {
        let x = DateFormatter(); x.locale = Locale(identifier: "en_US_POSIX"); x.dateFormat = f
        return x.string(from: d)
    }

    private func crearCarpeta() throws {
        guard FileManager.default.fileExists(atPath: carpeta.deletingLastPathComponent().path) else {
            throw Falla("No encuentro la carpeta de notas \(carpeta.deletingLastPathComponent().path).")
        }
        try FileManager.default.createDirectory(at: carpeta, withIntermediateDirectories: true)
    }

    func nuevaRuta(_ d: Date = Date()) -> String {
        let b = "Sesión " + Self.fecha(d, "yyyy-MM-dd HHmm")
        var r = carpeta.appendingPathComponent(b + ".md"), i = 2
        while FileManager.default.fileExists(atPath: r.path) { r = carpeta.appendingPathComponent("\(b) (\(i)).md"); i += 1 }
        return r.path
    }

    /// Reescribe solo lo que está entre las marcas; lo que la persona agregue afuera se conserva.
    func guardar(_ s: Sesion, estado: String) throws {
        guard let nota = s.nota else { return }
        var b = "\(Self.ini)\n**Estado:** \(estado) · **Empezó:** \(Self.fecha(s.inicio, "yyyy-MM-dd HH:mm")) · **Bloqueo:** \(s.bloque)\n\n## Tareas\n\n"
        for t in s.tareas { b += (t.hecha ? "- [x] " : "- [ ] ") + t.texto + "\n" }
        b += "\n## Se me vino a la cabeza\n\n"
        for i in s.ideas { b += "- \(i)\n" }
        b += Self.fin
        var texto = b + "\n"
        let ruta = URL(fileURLWithPath: nota)
        if FileManager.default.fileExists(atPath: nota) {
            // Si existe y no se puede leer, mejor fallar que pisarla.
            let viejo = try String(contentsOf: ruta, encoding: .utf8)
            if let a = viejo.range(of: Self.marcaIni), let z = viejo.range(of: Self.fin, range: a.upperBound..<viejo.endIndex) {
                texto = viejo[..<a.lowerBound] + b + viejo[z.upperBound...]
            } else {
                texto = viejo + (viejo.hasSuffix("\n") ? "\n" : "\n\n") + b + "\n"
            }
            if texto == viejo { return }
        } else { try crearCarpeta() }
        try Disco.escribir(Data(texto.utf8), en: ruta)
    }

    func agregarInbox(_ idea: String, nota: String?) throws {
        try crearCarpeta()
        var previo = ""
        if FileManager.default.fileExists(atPath: inbox.path) { previo = try String(contentsOf: inbox, encoding: .utf8) }
        if !previo.isEmpty && !previo.hasSuffix("\n") { previo += "\n" }
        let enlace = nota.map { " · [[" + (($0 as NSString).lastPathComponent as NSString).deletingPathExtension + "]]" } ?? ""
        try Disco.escribir(Data((previo + "- [ ] \(idea) · \(Self.fecha(Date(), "yyyy-MM-dd"))\(enlace)\n").utf8), en: inbox)
    }
}
