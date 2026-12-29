import Foundation

public struct Falla: LocalizedError {
    public let texto: String
    public init(_ t: String) { texto = t }
    public var errorDescription: String? { texto }
}

/// Lo que se puede tocar en config.json. Las claves son las mismas que en la versión de Windows.
public struct Config: Codable, Equatable, Sendable {
    public var ColdTurkey = "/Applications/Cold Turkey Blocker.app/Contents/MacOS/Cold Turkey Blocker"
    public var Bloque = ""              // vacío: un bloque por combinación de sitios; con un nombre: usa siempre ese
    public var Vault = ""               // vacío: el vault de Obsidian, o la carpeta personal
    public var Carpeta = "Estudio"
    public var GraciaMin = 3.0
    public var EsperaMin = 60.0
    public var EmergenciaMin = 10.0
    public var Atajo = "Ctrl+Alt+I"     // vacío lo desactiva
    public var Vaciar = false           // pantalla vacía (etapa 4)
    public var Programas: [String] = [] // nombres o rutas que vienen marcados; vacío: el navegador y Obsidian

    public init() {}

    public init(from d: Decoder) throws {
        let c = try d.container(keyedBy: CodingKeys.self)
        func t<T: Decodable>(_ k: CodingKeys, _ x: T) throws -> T { try c.decodeIfPresent(T.self, forKey: k) ?? x }
        let b = Config()
        ColdTurkey = try t(.ColdTurkey, b.ColdTurkey); Bloque = try t(.Bloque, b.Bloque)
        Vault = try t(.Vault, b.Vault); Carpeta = try t(.Carpeta, b.Carpeta)
        GraciaMin = max(0, try t(.GraciaMin, b.GraciaMin)); EsperaMin = max(0, try t(.EsperaMin, b.EsperaMin))
        EmergenciaMin = max(0, try t(.EmergenciaMin, b.EmergenciaMin))
        Atajo = try t(.Atajo, b.Atajo); Vaciar = try t(.Vaciar, b.Vaciar); Programas = try t(.Programas, b.Programas)
    }
}

public struct Tarea: Codable, Equatable, Identifiable, Sendable {
    public var id = UUID()
    public var texto: String
    public var hecha = false
    public init(texto: String) { self.texto = texto }
}

public struct Programa: Codable, Hashable, Identifiable, Sendable {
    public var nombre: String
    public var id: String      // bundle identifier
    public var ruta: String
    public init(nombre: String, id: String, ruta: String) { self.nombre = nombre; self.id = id; self.ruta = ruta }
}

/// Todo lo necesario para retomar una sesión. Tiempos y bloque se copian al empezar:
/// cambiar config.json no afloja una sesión en curso.
public struct Sesion: Codable, Equatable, Sendable {
    public var activa = false
    public var bloque = ""
    public var clave = ""                // ver Disco.cifrar
    public var nota: String?
    public var inicio = Date(timeIntervalSince1970: 0)
    public var transcurrido = 0.0        // segundos con la app abierta y la Mac despierta
    public var graciaSeg = 0.0
    public var esperaSeg = 0.0
    public var esperando = false
    public var esperado = 0.0
    public var vaciar = false
    public var programas: [Programa] = []
    public var cierre: String?           // motivo, si ya se autorizó abrir el candado
    public var tareas: [Tarea] = []
    public var ideas: [String] = []
    public var sitios: [String] = []
    public init() {}
    public var todoHecho: Bool { !tareas.isEmpty && tareas.allSatisfy(\.hecha) }
}

/// Deja un sitio como lo espera Cold Turkey, o nil si no parece un sitio.
public func normalizarSitio(_ crudo: String) -> String? {
    var t = crudo.trimmingCharacters(in: .whitespacesAndNewlines)
    t = t.replacingOccurrences(of: "^https?://", with: "", options: [.regularExpression, .caseInsensitive])
    t = t.replacingOccurrences(of: "^www\\.", with: "", options: [.regularExpression, .caseInsensitive])
    while t.hasSuffix("/") { t.removeLast() }
    if let b = t.firstIndex(of: "/") { t = t[..<b].lowercased() + t[b...] } else { t = t.lowercased() }
    let formas = ["^localhost:[0-9]+$", "^[a-z0-9-]+(\\.[a-z0-9-]+)+(:[0-9]+)?(/[^\\s\"\\\\*]*)?$"]
    return formas.contains { t.range(of: $0, options: .regularExpression) != nil } ? t : nil
}

/// Una sola línea, y sin las marcas que delimitan la parte que reescribe la app.
func unaLinea(_ t: String) -> String {
    t.components(separatedBy: .newlines).joined(separator: " ").replacingOccurrences(of: "%%", with: "% %")
        .trimmingCharacters(in: .whitespaces)
}
