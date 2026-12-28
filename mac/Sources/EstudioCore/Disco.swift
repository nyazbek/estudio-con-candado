import CryptoKit
import Foundation
import IOKit

/// Archivos de la app. Con ESTUDIO_HOME (pruebas) todo queda dentro de esa carpeta.
public struct Disco: Sendable {
    public let dir: URL
    public let dirEmergencia: URL
    public let dirAgentes: URL

    public init(dir: URL, dirEmergencia: URL, dirAgentes: URL) {
        self.dir = dir; self.dirEmergencia = dirEmergencia; self.dirAgentes = dirAgentes
    }

    public init(prueba d: URL) {
        self.init(dir: d, dirEmergencia: d.appendingPathComponent("emergencia"), dirAgentes: d.appendingPathComponent("agentes"))
    }

    public static func habitual() -> Disco {
        if let h = ProcessInfo.processInfo.environment["ESTUDIO_HOME"] { return Disco(prueba: URL(fileURLWithPath: h)) }
        let casa = FileManager.default.homeDirectoryForCurrentUser
        return Disco(dir: casa.appendingPathComponent(".estudio"), dirEmergencia: casa.appendingPathComponent("Estudio emergencia"),
                     dirAgentes: casa.appendingPathComponent("Library/LaunchAgents"))
    }

    public var rutaConfig: URL { dir.appendingPathComponent("config.json") }
    var rutaSesion: URL { dir.appendingPathComponent("sesion.json") }
    var rutaCopia: URL { dir.appendingPathComponent("sesion.bak.json") }

    /// Escribe aparte, asegura el disco y reemplaza de una vez: nunca queda un archivo a medias.
    static func escribir(_ datos: Data, en ruta: URL, copia: URL? = nil, permisos: mode_t = 0o644) throws {
        let fm = FileManager.default
        try fm.createDirectory(at: ruta.deletingLastPathComponent(), withIntermediateDirectories: true)
        func poner(_ d: Data, _ destino: URL) throws {
            let tmp = destino.path + ".tmp"
            unlink(tmp)
            let fd = open(tmp, O_WRONLY | O_CREAT | O_EXCL | O_CLOEXEC, permisos)
            guard fd >= 0 else { throw Falla("No pude escribir \(destino.path): \(String(cString: strerror(errno)))") }
            let f = FileHandle(fileDescriptor: fd, closeOnDealloc: true)
            do {
                try f.write(contentsOf: d)
                if fcntl(fd, F_FULLFSYNC) != 0 { try f.synchronize() }
                try f.close()
            } catch { unlink(tmp); throw error }
            guard rename(tmp, destino.path) == 0 else {
                let e = String(cString: strerror(errno)); unlink(tmp)
                throw Falla("No pude escribir \(destino.path): \(e)")
            }
        }
        if let copia, let viejo = try? Data(contentsOf: ruta) { try poner(viejo, copia) }
        try poner(datos, ruta)
    }

    static func json<T: Encodable>(_ x: T) throws -> Data {
        let e = JSONEncoder()
        e.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        return try e.encode(x)
    }

    // MARK: configuración

    public func leerConfig() throws -> Config {
        var c = Config()
        if let d = try? Data(contentsOf: rutaConfig) {
            do { c = try JSONDecoder().decode(Config.self, from: d) } catch { throw Falla("No entiendo config.json; uso los valores de fábrica. Corregilo y volvé a abrir Estudio.") }
        } else {
            c.Vault = Self.buscarVault()
            try guardar(c)
        }
        if c.Vault.isEmpty { c.Vault = Self.buscarVault() }
        return c
    }

    public func guardar(_ c: Config) throws { try Self.escribir(Self.json(c), en: rutaConfig) }

    /// El vault abierto en Obsidian, o el último usado; sin Obsidian, la carpeta personal.
    /// (Documentos pediría un permiso de macOS que puede quedar sin responder.)
    public static func buscarVault() -> String {
        let casa = FileManager.default.homeDirectoryForCurrentUser
        let lista = casa.appendingPathComponent("Library/Application Support/obsidian/obsidian.json")
        if let d = try? Data(contentsOf: lista), let j = try? JSONSerialization.jsonObject(with: d) as? [String: Any],
           let vs = (j["vaults"] as? [String: [String: Any]])?.values {
            func peso(_ v: [String: Any]) -> Double { (v["open"] as? Bool == true ? 1e15 : 0) + (v["ts"] as? Double ?? 0) }
            let hay = vs.filter { FileManager.default.fileExists(atPath: $0["path"] as? String ?? "") }
            if let v = hay.max(by: { peso($0) < peso($1) }), let p = v["path"] as? String { return p }
        }
        return casa.path
    }

    // MARK: sesión

    /// Con `doble`, la copia de respaldo también queda con el estado actual (y su clave).
    public func guardar(_ s: Sesion, doble: Bool = false) throws {
        let d = try Self.json(s)
        for _ in 0..<(doble ? 2 : 1) { try Self.escribir(d, en: rutaSesion, copia: rutaCopia, permisos: 0o600) }
    }

    public func leerSesion() throws -> Sesion {
        var habia = false
        for r in [rutaSesion, rutaCopia] where FileManager.default.fileExists(atPath: r.path) {
            habia = true
            if let d = try? Data(contentsOf: r), let s = try? JSONDecoder().decode(Sesion.self, from: d) { return s }
        }
        // Si siguiéramos de largo se perdería la clave de un candado puesto.
        if habia { throw Falla("No se puede leer la sesión guardada en \(dir.path). No borres esos archivos: tienen la clave del candado. Podés abrirlo con la salida de emergencia, en \(dirEmergencia.path).") }
        return Sesion()
    }

    // MARK: listas y comprobación

    func leer<T: Decodable>(_ n: String, _ falta: T) -> T {
        guard let d = try? Data(contentsOf: dir.appendingPathComponent(n)) else { return falta }
        return (try? JSONDecoder().decode(T.self, from: d)) ?? falta
    }
    func poner<T: Encodable>(_ n: String, _ x: T) throws { try Self.escribir(Self.json(x), en: dir.appendingPathComponent(n)) }

    public func sitiosRecientes() -> [String] { leer("sitios.json", []) }
    public func recordar(sitios: [String]) throws { try poner("sitios.json", Array(unicos(sitios + sitiosRecientes()).prefix(30))) }
    public func programasRecientes() -> [Programa] { leer("programas.json", []) }
    public func recordar(programas: [Programa]) throws { try poner("programas.json", Array(unicos(programas + programasRecientes()).prefix(8))) }
    public func leerComprobacion() -> Comprobacion { leer("comprobacion.json", Comprobacion()) }
    public func guardar(_ c: Comprobacion) throws { try poner("comprobacion.json", c) }

    // MARK: clave

    /// 24 caracteres sin los que se confunden a la vista.
    public static func nuevaClave() -> String {
        let abc = Array("ABCDEFGHJKLMNPQRSTUVWXYZabcdefghijkmnopqrstuvwxyz23456789")
        var g = SystemRandomNumberGenerator()
        return String((0..<24).map { _ in abc.randomElement(using: &g)! })
    }

    /// Atada a esta Mac y a este usuario, como DPAPI en Windows: evita leerla de un vistazo, no es una caja fuerte.
    /// No va al Llavero porque, sin una firma de desarrollador, recompilar la app podría dejarla sin acceso a la clave.
    private static let llave: SymmetricKey = {
        let s = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("IOPlatformExpertDevice"))
        defer { IOObjectRelease(s) }
        let u = IORegistryEntryCreateCFProperty(s, "IOPlatformUUID" as CFString, kCFAllocatorDefault, 0)?.takeRetainedValue() as? String ?? "estudio"
        return HKDF<SHA256>.deriveKey(inputKeyMaterial: SymmetricKey(data: Data("\(u)|\(getuid())".utf8)), info: Data("estudio-sesion".utf8), outputByteCount: 32)
    }()
    static func cifrar(_ t: String) throws -> String { try AES.GCM.seal(Data(t.utf8), using: llave).combined!.base64EncodedString() }
    static func descifrar(_ t: String) throws -> String {
        guard let d = Data(base64Encoded: t), let c = try? AES.GCM.SealedBox(combined: d), let k = try? AES.GCM.open(c, using: llave)
        else { throw Falla("No puedo leer la clave guardada. Usá la salida de emergencia: está en «¿Algo falló?».") }
        return String(decoding: k, as: UTF8.self)
    }
}

public func unicos<T: Hashable>(_ l: [T]) -> [T] {
    var v = Set<T>()
    return l.filter { v.insert($0).inserted }
}
