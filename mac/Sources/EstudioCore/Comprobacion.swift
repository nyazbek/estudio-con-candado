import Foundation

/// Etapa 1 de la guía: ¿el candado se porta como hace falta en esta Mac?
/// Sin las partes obligatorias, la app no deja empezar sesiones.
public struct Comprobacion: Codable, Equatable, Sendable {
    public struct Paso: Codable, Equatable, Identifiable, Sendable {
        public var id: String { nombre }
        public var nombre: String
        public var ok: Bool
        public var detalle: String
    }
    public var huella = ""
    public var pasos: [Paso] = []
    public var candado = false
    public var emergencia = false
    public var manual: Set<String> = []

    public init() {}

    public func vale(para ct: ColdTurkey) -> Bool { candado && emergencia && ct.instalado && huella == ct.huella }

    public static let bloque = "Estudio: prueba"
    public static let sitio = "example.com"
    public static let clave = "prueba123"

    /// Lo que solo puede mirar una persona.
    public static let manuales: [(id: String, texto: String)] = [
        ("ventana", "La comprobación automática también da bien con la ventana de Cold Turkey abierta"),
        ("mano", "Puedo abrir el candado a mano en Cold Turkey, escribiendo la clave"),
        ("reinicio", "El candado sigue puesto después de reiniciar la Mac"),
        ("navegador", "En cada navegador que uso: un sitio permitido abre, otro no, y localhost tampoco"),
    ]

    /// Prueba con un bloque que solo alcanza a example.com y una clave que la persona conoce.
    public static func correr(_ ct: ColdTurkey) -> [Paso] {
        var pasos: [Paso] = []
        func paso(_ nombre: String, _ f: () throws -> String?) -> Bool {
            var problema: String?
            do { problema = try f() } catch { problema = error.localizedDescription }
            pasos.append(Paso(nombre: nombre, ok: problema == nil, detalle: problema ?? ""))
            return problema == nil
        }
        let abierto = "quedó abierto", cerrado = "sigue puesto"
        guard paso("El bloque de prueba existe y Cold Turkey informa su estado", {
            // Si una prueba anterior quedó a medias, se abre con la clave conocida.
            if (try? ct.activo(bloque)) == true { try ct.abrir(bloque, clave: clave) }
            try ct.preparar(bloque, web: [sitio], excepciones: [])
            return nil
        }) else { return pasos }
        guard paso("-start con clave pone el candado", { try ct.cerrar(bloque, clave: clave); return nil }) else {
            _ = try? ct.abrir(bloque, clave: clave)
            return pasos
        }
        _ = paso("-stop con otra clave no lo abre", {
            _ = try ct.correr(["-stop", bloque, "-password", "otraclave"])
            Thread.sleep(forTimeInterval: ct.pausa * 2)
            return try ct.activo(bloque) ? nil : abierto
        })
        _ = paso("-stop sin clave no lo abre", {
            _ = try ct.correr(["-stop", bloque])
            Thread.sleep(forTimeInterval: ct.pausa * 2)
            return try ct.activo(bloque) ? nil : abierto
        })
        _ = paso("-stop con la clave lo abre", {
            try ct.abrir(bloque, clave: clave)
            return try ct.activo(bloque) ? cerrado : nil
        })
        return pasos
    }
}
