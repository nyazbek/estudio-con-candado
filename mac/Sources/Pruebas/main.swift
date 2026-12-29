// Pruebas contra el Cold Turkey simulado. Cada grupo es independiente: pruebas/correr.sh los corre a la vez.
import Foundation
@testable import EstudioCore

var bien = 0, mal = 0
func ver(_ que: String, _ ok: Bool, _ extra: String = "") {
    if ok { bien += 1 } else { mal += 1 }
    print((ok ? "  ok   " : "  MAL  ") + que + (ok || extra.isEmpty ? "" : " — " + extra))
}
let fm = FileManager.default
let binarios = URL(fileURLWithPath: CommandLine.arguments[0]).resolvingSymlinksInPath().deletingLastPathComponent()

@MainActor final class Banco {
    let raiz: URL, exe: URL, disco: Disco, ct: ColdTurkey
    var t = 1000.0, cfg = Config()
    var hora = Date()
    var motor: Motor!

    init(comprobado: Bool = true) throws {
        raiz = fm.temporaryDirectory.appendingPathComponent("estudio-pruebas-" + UUID().uuidString)
        // Con espacios y apóstrofo, como puede pasar en una ruta real.
        let bin = raiz.appendingPathComponent("Cold Turkey d'prueba")
        try fm.createDirectory(at: bin, withIntermediateDirectories: true)
        try fm.createDirectory(at: raiz.appendingPathComponent("vault"), withIntermediateDirectories: true)
        exe = bin.appendingPathComponent("falso")
        try fm.copyItem(at: binarios.appendingPathComponent("ColdTurkeyFalso"), to: exe)
        disco = Disco(prueba: raiz.appendingPathComponent("datos"))
        ct = ColdTurkey(exe: exe.path)
        cfg.ColdTurkey = exe.path; cfg.Vault = raiz.appendingPathComponent("vault").path; cfg.EmergenciaMin = 0.01
        if comprobado {
            var c = Comprobacion(); c.huella = ct.huella; c.candado = true; c.emergencia = true
            try disco.guardar(c)
        }
        try abrir()
    }
    func abrir() throws {
        motor = Motor(disco: disco, cfg: cfg, sesion: try disco.leerSesion())
        motor.reloj = { [unowned self] in t }; motor.ahora = { [unowned self] in hora }
        motor.esperaRetomar = 0.3; motor.app = "/Applications/Estudio.app"
        motor.tick()
    }
    func pasar(_ seg: Double) { t += seg; hora += seg; motor.tick() }
    func poner(_ n: String, _ v: String = "1") throws { try v.write(to: exe.deletingLastPathComponent().appendingPathComponent(n), atomically: true, encoding: .utf8) }
    func sacar(_ n: String) throws { try fm.removeItem(at: exe.deletingLastPathComponent().appendingPathComponent(n)) }
    func log() -> String { (try? String(contentsOf: exe.deletingLastPathComponent().appendingPathComponent("log.txt"), encoding: .utf8)) ?? "" }
    func puesto() -> Bool { (try? ct.activo(motor.s.bloque)) == true }
    func puesto(_ b: String) -> Bool { (try? ct.activo(b)) == true }
    var agente: Bool { fm.fileExists(atPath: disco.dirAgentes.appendingPathComponent("local.estudio.retomar.plist").path) }
    var guion: URL { disco.dirEmergencia.appendingPathComponent("Abrir candado.command") }
    func nota() -> String { motor.s.nota.flatMap { try? String(contentsOfFile: $0, encoding: .utf8) } ?? "" }
    func asentar() async { try? await Task.sleep(nanoseconds: 300_000_000) }
    func cerrar() { try? fm.removeItem(at: raiz) }
}

func ejecutar(_ g: URL) -> (String, Double) {
    let p = Process(), s = Pipe(), i = Date()
    p.executableURL = g; p.standardOutput = s; p.standardError = FileHandle.nullDevice; p.standardInput = FileHandle.nullDevice
    try! p.run()
    let d = s.fileHandleForReading.readDataToEndOfFile(); p.waitUntilExit()
    return (String(decoding: d, as: UTF8.self), Date().timeIntervalSince(i))
}

@MainActor func candado() async throws {
    let b = try Banco(comprobado: false); defer { b.cerrar() }
    let m = b.motor!
    m.agregarTarea("Uno"); await m.empezar()
    ver("sin comprobar el candado no se puede empezar", !m.s.activa && !m.aviso.isEmpty && b.log().isEmpty)
    await m.comprobar()
    ver("la comprobación completa da bien", m.comprobacion.candado && m.comprobacion.pasos.count == 5, "\(m.comprobacion.pasos)")
    ver("deja el bloque de prueba abierto", !b.puesto(Comprobacion.bloque))
    ver("la prueba solo bloquea example.com", !b.log().contains("*.*"))
    ver("falta la prueba de emergencia: todavía no se habilita", !m.listo)
    await m.empezarPruebaEmergencia(minutos: 0.05)
    ver("pone el candado de prueba", m.probandoEmergencia && b.puesto(Comprobacion.bloque), m.aviso)
    await m.verificarPruebaEmergencia()
    ver("no la da por buena con el candado puesto", !m.listo && m.probandoEmergencia)
    let (sal, _) = ejecutar(m.rutaPrueba.appendingPathComponent("Abrir candado de prueba.command"))
    ver("el guion de prueba abre el candado", !b.puesto(Comprobacion.bloque), sal)
    await m.verificarPruebaEmergencia()
    ver("con eso queda habilitada", m.listo)
    try b.abrir(); ver("la comprobación se recuerda", b.motor.listo)
    try fm.setAttributes([.modificationDate: Date(timeIntervalSince1970: 1_000_000)], ofItemAtPath: b.exe.path)
    ver("si cambia Cold Turkey hay que comprobar otra vez", !b.motor.listo)
    try b.poner("mudo.txt"); await b.motor.comprobar()
    ver("si -status no responde, no se habilita", !b.motor.comprobacion.candado && b.motor.comprobacion.pasos.count == 1)
    try b.sacar("mudo.txt"); try b.poner("nada.txt"); await b.motor.comprobar()
    ver("si -start no hace nada, se da cuenta", !b.motor.comprobacion.candado && b.motor.comprobacion.pasos.last?.ok == false)
}

@MainActor func ciclo() async throws {
    let b = try Banco(); defer { b.cerrar() }
    var m = b.motor!
    ver("sin tareas no se puede empezar", await { await m.empezar(); return !m.s.activa }())
    m.agregarTarea("Verificar traza"); m.agregarTarea("Leer sección 3")
    ver("acepta sitios y rechaza lo que no lo es", m.permitir(sitio: "https://www.ArXiv.org/") && !m.permitir(sitio: "hola que tal") && m.s.sitios == ["arxiv.org"])
    await m.empezar()
    ver("empieza en gracia con el candado puesto", m.enGracia && b.puesto() && m.s.bloque == "Estudio: arxiv.org", m.aviso)
    ver("bloquea la web, localhost y permite el sitio", ["-web|*.*", "-web|localhost", "-web|localhost:*", "-web|[*]*", "-exception|arxiv.org"].allSatisfy { b.log().contains($0) })
    ver("queda para abrirse al iniciar sesión", b.agente)
    let uno = m.s.tareas[0].id
    m.quitar(uno); ver("durante la sesión no se quitan tareas", m.s.tareas.count == 2)
    await m.terminar(); ver("no deja terminar con tareas pendientes", m.s.activa)
    await m.salida()
    ver("la gracia desbloquea y conserva las tareas", !m.s.activa && m.s.tareas.count == 2 && !b.puesto("Estudio: arxiv.org") && !b.agente)
    ver("la clave se borra del disco y de la copia", try ["sesion.json", "sesion.bak.json"].allSatisfy {
        try JSONDecoder().decode(Sesion.self, from: Data(contentsOf: b.disco.dir.appendingPathComponent($0))).clave.isEmpty })
    await m.empezar()
    let idea = await m.guardarIdea("Buscar paper\nde Hull")
    await b.asentar()
    let inbox = (try? String(contentsOf: Notas(b.cfg).inbox, encoding: .utf8)) ?? ""
    ver("la idea va al inbox con enlace a la nota", idea == nil && inbox.contains("- [ ] Buscar paper de Hull · ") && inbox.contains(" · [[Sesión "), inbox)
    ver("y a la nota de la sesión", b.nota().contains("- Buscar paper de Hull"), b.nota())
    let bloque = m.s.bloque
    b.pasar(10); try b.abrir(); m = b.motor
    ver("al cortarse la app el candado sigue", b.puesto(bloque) && m.s.activa)
    // Cold Turkey tarda en estar disponible, y el candado se había soltado.
    try b.poner("mudo.txt"); try fm.removeItem(at: b.exe.deletingLastPathComponent().appendingPathComponent("on-\(bloque).txt"))
    let n = m; async let r: Void = n.retomar()
    try await Task.sleep(nanoseconds: 450_000_000); try b.sacar("mudo.txt"); await r
    ver("al retomar espera a Cold Turkey y vuelve a poner el candado", b.puesto(bloque) && m.aviso.isEmpty, m.aviso)
    b.t += 0; b.hora += 200; m.tick()
    ver("la gracia vence aunque la app haya estado cerrada", !m.enGracia)
    b.hora -= 100_000; ver("atrasar la hora no la estira", { b.pasar(180); return !m.enGracia }())
    await m.salida(); ver("pide la espera de 60 minutos", m.s.esperando && m.esperaRestante == 3600)
    b.pasar(1800); await m.salida(); await m.salida()
    ver("cancelarla y pedirla de nuevo empieza de cero", m.s.esperando && m.esperaRestante == 3600)
    b.hora += 7200; m.tick(); ver("el tiempo suspendida no cuenta", m.esperaRestante == 3600)
    b.pasar(3000); for _ in 0..<10 { b.pasar(0) }
    try b.abrir(); m = b.motor; ver("la espera cumplida sobrevive a un reinicio", m.esperaRestante == 600)
    b.pasar(601); ver("cumplida la espera, sigue bloqueado hasta confirmar", m.esperaCumplida && b.puesto(bloque))
    await m.salida()
    ver("al confirmar, sale", !m.s.activa && m.ultima == "Sesión interrumpida" && !b.puesto(bloque) && !b.agente)
    ver("y borra la salida de emergencia usada", !fm.fileExists(atPath: b.guion.path))
}

@MainActor func fallas() async throws {
    let b = try Banco(); defer { b.cerrar() }
    var m = b.motor!
    m.agregarTarea("Uno")
    try b.poner("falla.txt"); await m.empezar()
    ver("si el candado no cierra, avisa y no arranca", !m.s.activa && m.aviso.contains("falla simulada") && m.s.tareas.count == 1 && !b.agente, m.aviso)
    try b.sacar("falla.txt"); await m.empezar()
    ver("el segundo intento arranca", m.s.activa && b.puesto(), m.aviso)
    await b.asentar()
    try (b.nota() + "\nmi comentario\n").write(toFile: m.s.nota!, atomically: true, encoding: .utf8)
    try "{roto".write(to: b.disco.dir.appendingPathComponent("sesion.json"), atomically: true, encoding: .utf8)
    b.cfg.EsperaMin = 0; b.cfg.GraciaMin = 0
    try b.abrir(); m = b.motor; await m.retomar()
    ver("con sesion.json roto recupera la copia, con su clave", m.s.activa && !m.s.clave.isEmpty)
    ver("cambiar la configuración no afloja la sesión", m.s.esperaSeg == 3600 && m.s.graciaSeg == 180)
    m.marcar(m.s.tareas[0].id, true)
    try b.poner("falla.txt"); await m.terminar()
    ver("si no abre, avisa y conserva la sesión autorizada", m.s.activa && m.s.cierre == "completada" && m.aviso.contains("falla simulada"))
    let nota = m.s.nota!, bloque = m.s.bloque
    try b.sacar("falla.txt"); try b.abrir(); m = b.motor; await m.retomar()
    ver("al reabrir completa el cierre pendiente", !m.s.activa && m.ultima == "Sesión completada" && !b.puesto(bloque))
    await b.asentar()
    let n = (try? String(contentsOfFile: nota, encoding: .utf8)) ?? ""
    ver("la nota respeta lo escrito a mano", n.contains("mi comentario") && n.contains("- [x] Uno") && n.contains("completada a los"), n)

    // Las notas no pueden impedir abrir ni cerrar el candado.
    b.cfg.Vault = "/no/existe"; try b.abrir(); m = b.motor
    m.agregarTarea("Dos"); await m.empezar(); await b.asentar()
    ver("sin carpeta de notas la sesión arranca igual y avisa", m.s.activa && m.errorNota.contains("No encuentro"), m.errorNota)
    m.marcar(m.s.tareas[0].id, true); await m.terminar()
    ver("y se puede terminar", !m.s.activa && !b.puesto("Estudio: sin web"))

    for r in ["sesion.json", "sesion.bak.json"] { try "{roto".write(to: b.disco.dir.appendingPathComponent(r), atomically: true, encoding: .utf8) }
    ver("con las dos copias rotas se niega a seguir de largo", (try? b.disco.leerSesion()) == nil)
}

@MainActor func demoras() async throws {
    let b = try Banco(); defer { b.cerrar() }
    let m = b.motor!
    m.agregarTarea("Uno")
    try b.poner("tarda.txt", "3"); m.limiteCT = 1
    let i = Date(); await m.empezar()
    ver("si un comando se cuelga, lo corta y no arranca", !m.s.activa && m.aviso.contains("no respondió") && Date().timeIntervalSince(i) < 10, m.aviso)
    try b.sacar("tarda.txt"); m.limiteCT = 20; await m.empezar()
    ver("después funciona", m.s.activa, m.aviso)
    m.marcar(m.s.tareas[0].id, true)
    try b.poner("nada.txt"); await m.terminar()
    ver("si -stop no hace nada, no da la sesión por terminada", m.s.activa && b.puesto() && !m.s.clave.isEmpty)
    let bloque = m.s.bloque
    try b.sacar("nada.txt"); await m.reintentarCierre()
    ver("reintentar la termina", !m.s.activa && !b.puesto(bloque))

    // El candado se pone pero -status deja de responder: no consta que esté abierto, así que la clave se conserva.
    let c = try Banco(); defer { c.cerrar() }
    c.motor.agregarTarea("Uno")
    try c.poner("enmudece.txt"); await c.motor.empezar()
    ver("ante la duda conserva la clave y la sesión", c.motor.s.activa && !c.motor.s.clave.isEmpty && !c.motor.aviso.isEmpty, c.motor.aviso)
}

@MainActor func emergencia() async throws {
    let (n, phi) = try Emergencia.modulo()
    let lento = try Emergencia.js("\(Emergencia.cuenta) tanda(3n, 0x\(n)n, 5000).toString(16)")
    ver("el atajo da lo mismo que la cuenta larga", try Emergencia.atajo(n: n, phi: phi, pasos: 5000) == lento)
    ver("N tiene 2048 bits", n.count == 512 && "89abcdef".contains(n.first!))
    let b = try Banco(); defer { b.cerrar() }
    b.cfg.EmergenciaMin = 0.12; try b.abrir()
    let m = b.motor!
    m.agregarTarea("Uno"); await m.empezar()
    let sesion = try String(contentsOf: b.disco.rutaSesion, encoding: .utf8)
    let clave = try Disco.descifrar(m.s.clave), g = try String(contentsOf: b.guion, encoding: .utf8)
    ver("la clave no queda a la vista", !g.contains(clave) && !g.contains(phi) && !sesion.contains(clave))
    let (sal, seg) = ejecutar(b.guion)
    ver("la emergencia abre el candado sin Estudio", sal.contains("Clave: " + clave) && sal.contains("Listo") && !b.puesto(), sal)
    ver("y tarda lo pedido (\(String(format: "%.1f", seg)) s de 7.2)", seg > 5.4 && seg < 13)
    let p = await m.yaAbierto()
    ver("«Ya abrí el candado» cierra la sesión", p == nil && !m.s.activa)
}

let grupos: [String: @MainActor () async throws -> Void] = ["candado": candado, "ciclo": ciclo, "fallas": fallas, "demoras": demoras, "emergencia": emergencia]
let nombre = CommandLine.arguments.dropFirst().first ?? ""
guard let grupo = grupos[nombre] else { print("Grupos: " + grupos.keys.sorted().joined(separator: " ")); exit(2) }
print("[\(nombre)]")
Task { @MainActor in
    do { try await grupo() } catch { ver("sin errores inesperados", false, "\(error)") }
    print("  \(nombre): \(bien) bien, \(mal) mal")
    exit(mal == 0 ? 0 : 1)
}
RunLoop.main.run()
