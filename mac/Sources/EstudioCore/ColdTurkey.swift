import CryptoKit
import Foundation

/// Habla con Cold Turkey por línea de comandos. Todo bloquea: llamarlo fuera del hilo principal.
public struct ColdTurkey: Sendable {
    public let exe: String
    public var limite = 20.0          // segundos por comando
    public var consultas = 5          // cuántas veces se mira el estado tras -start o -stop
    public var pausa = 0.5

    public init(exe: String) { self.exe = exe }

    public var instalado: Bool { FileManager.default.isExecutableFile(atPath: exe) }

    /// Versión y fecha del ejecutable: si Cold Turkey cambia, hay que volver a comprobar el candado.
    public var huella: String {
        let bundle = URL(fileURLWithPath: exe).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let v = Bundle(url: bundle)?.infoDictionary?["CFBundleShortVersionString"] as? String ?? "?"
        let f = (try? FileManager.default.attributesOfItem(atPath: exe)[.modificationDate] as? Date)?.timeIntervalSince1970 ?? 0
        return "\(exe) · \(v) · \(Int(f))"
    }

    func correr(_ args: [String]) throws -> String {
        guard instalado else { throw Falla("No encuentro Cold Turkey en \(exe). Instalalo, o corregí la ruta en config.json.") }
        // La salida va a un archivo y no a un pipe: si el comando deja un proceso hijo vivo, no nos quedamos esperando.
        let tmp = FileManager.default.temporaryDirectory.appendingPathComponent("estudio-" + UUID().uuidString)
        FileManager.default.createFile(atPath: tmp.path, contents: nil, attributes: [.posixPermissions: 0o600])
        defer { try? FileManager.default.removeItem(at: tmp) }
        let p = Process(), fin = DispatchSemaphore(value: 0)
        p.executableURL = URL(fileURLWithPath: exe)
        p.arguments = args
        let salida = try FileHandle(forWritingTo: tmp)
        defer { try? salida.close() }
        p.standardOutput = salida
        p.standardError = FileHandle.nullDevice
        p.standardInput = FileHandle.nullDevice
        p.terminationHandler = { _ in fin.signal() }
        try p.run()
        if fin.wait(timeout: .now() + limite) == .timedOut {
            p.terminate()
            if fin.wait(timeout: .now() + 2) == .timedOut { kill(p.processIdentifier, SIGKILL) }
            throw Falla("Cold Turkey no respondió. Cerrá su ventana y probá de nuevo.")
        }
        let t = String(decoding: (try? Data(contentsOf: tmp)) ?? Data(), as: UTF8.self)
        return t.replacingOccurrences(of: "\u{1b}\\[[0-9;]*m", with: "", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    public func activo(_ bloque: String) throws -> Bool {
        let r = try correr(["-status", bloque])
        if r.hasSuffix("Enabled") { return true }
        if r.hasSuffix("Disabled") { return false }
        throw Falla(r.isEmpty ? "Cold Turkey no dijo si el candado está puesto. Cerrá su ventana y probá de nuevo." : "Cold Turkey: " + r)
    }

    public static func nombreBloque(_ sitios: [String]) -> String {
        if sitios.isEmpty { return "Estudio: sin web" }
        let n = "Estudio: " + sitios.sorted().joined(separator: ", ")
        if n.count <= 80 { return n }
        let h = SHA256.hash(data: Data(n.utf8)).prefix(4).map { String(format: "%02X", $0) }.joined()
        return n.prefix(70) + "… " + h
    }

    /// Crea el bloque si falta y comprueba que exista y esté abierto.
    /// -add-block no está documentado: si en Mac no existe, la persona crea el bloque a mano con ese nombre.
    public func preparar(_ bloque: String, web: [String], excepciones: [String]) throws {
        let r = try correr(["-add-block", bloque])
        let puesto: Bool
        do { puesto = try activo(bloque) } catch {
            throw Falla("No pude crear el bloque «\(bloque)». Crealo a mano en Cold Turkey, con ese nombre exacto, y probá de nuevo. "
                + (r.isEmpty ? error.localizedDescription : r))
        }
        if puesto { throw Falla("«\(bloque)» ya está activo en Cold Turkey. Desactivalo ahí y volvé a empezar.") }
        for (tipo, lista) in [("-web", web), ("-exception", excepciones)] {
            for x in lista {
                let r = try correr(["-add", bloque, tipo, x])
                if r.contains("Error") && !r.contains("already added") { throw Falla("Cold Turkey no aceptó \(tipo) \(x). \(r)") }
            }
        }
    }

    /// Toda la web. "*.*" alcanza solo a direcciones con un punto; los servidores locales van aparte.
    public static func todaLaWeb() -> [String] {
        var b = [CChar](repeating: 0, count: 256)
        gethostname(&b, 255)
        let pc = String(cString: b).lowercased()
        let corto = pc.split(separator: ".").first.map(String.init) ?? pc
        return ["*.*", "localhost", "localhost:*", "[*]*"] + (corto.isEmpty || corto == "localhost" ? [] : [corto, corto + ":*"])
    }

    private func cambiar(_ accion: String, _ bloque: String, _ clave: String, _ esperado: Bool) throws {
        let r = try correr([accion, bloque, "-password", clave])
        var ultima: Error?
        for _ in 0..<consultas {
            do { if try activo(bloque) == esperado { return }; ultima = nil } catch { ultima = error }
            Thread.sleep(forTimeInterval: pausa)
        }
        throw Falla("Cold Turkey no \(esperado ? "activó" : "desactivó") «\(bloque)». " + (ultima?.localizedDescription ?? r))
    }

    public func cerrar(_ bloque: String, clave: String) throws { try cambiar("-start", bloque, clave, true) }
    public func abrir(_ bloque: String, clave: String) throws { try cambiar("-stop", bloque, clave, false) }
}
