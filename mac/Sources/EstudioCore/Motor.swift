import Combine
import Foundation

/// La sesión: qué se puede hacer y cuándo. No sabe nada de ventanas, así las pruebas la manejan directo.
@MainActor
public final class Motor: ObservableObject {
    @Published public private(set) var s: Sesion
    @Published public private(set) var ocupado = false
    @Published public var aviso = ""
    @Published public private(set) var errorNota = ""
    @Published public private(set) var ultima = ""          // "Sesión completada" y similares
    @Published public private(set) var ultimaIdea = ""
    @Published public private(set) var comprobacion: Comprobacion
    @Published public private(set) var probandoEmergencia = false
    @Published public private(set) var cfg: Config

    public let disco: Disco
    public var app = Bundle.main.bundlePath
    public var esperaRetomar = 5.0
    public var limiteCT = 20.0
    /// Segundos que la Mac lleva despierta. No avanza suspendida ni cambia al tocar la hora.
    public var reloj: () -> Double = { ProcessInfo.processInfo.systemUptime }
    public var ahora: () -> Date = { Date() }

    private var ultimo: Double
    private var ticks = 0
    private var estadoNota = "en curso"
    private var pendientes: [String: (s: Sesion, estado: String)] = [:]
    private let colaNotas = DispatchQueue(label: "estudio.notas")

    public init(disco: Disco, cfg: Config, sesion: Sesion) {
        self.disco = disco; self.cfg = cfg; s = sesion
        comprobacion = disco.leerComprobacion()
        ultimo = ProcessInfo.processInfo.systemUptime
    }

    public var ct: ColdTurkey { var c = ColdTurkey(exe: cfg.ColdTurkey); c.limite = limiteCT; return c }
    public var listo: Bool { comprobacion.vale(para: ct) }
    public var bloqueFijo: Bool { s.activa ? !s.bloque.hasPrefix("Estudio: ") : !cfg.Bloque.isEmpty }

    // El mayor de los dos relojes: ni cerrar la app ni atrasar la hora estiran la gracia.
    private var corrido: Double { max(s.transcurrido, ahora().timeIntervalSince(s.inicio)) }
    public var graciaRestante: Double { max(0, s.graciaSeg - corrido) }
    public var enGracia: Bool { s.activa && graciaRestante > 0 }
    public var esperaRestante: Double { max(0, s.esperaSeg - s.esperado) }
    public var esperaCumplida: Bool { s.esperando && esperaRestante <= 0 }
    public var puedeEmpezar: Bool { !s.activa && !ocupado && listo && !probandoEmergencia }

    private func enFondo<T: Sendable>(_ f: @escaping @Sendable () throws -> T) async throws -> T {
        try await withCheckedThrowingContinuation { c in
            DispatchQueue.global(qos: .userInitiated).async { c.resume(with: Result { try f() }) }
        }
    }
    private func intentar(_ f: () throws -> Void) { do { try f() } catch { aviso = error.localizedDescription } }
    private func soltar() { ocupado = false; ultimo = reloj() }

    /// Una vez por segundo.
    public func tick() {
        let t = reloj(), d = max(0, t - ultimo)
        ultimo = t
        ticks += 1
        if s.activa && !ocupado {
            s.transcurrido += d
            if s.esperando { s.esperado = min(s.esperaSeg, s.esperado + d) }
            if ticks % 10 == 0 { intentar { try disco.guardar(s) } }
        }
        if ticks % 5 == 0 { for p in pendientes.values { escribirNota(p.s, p.estado) } }
    }

    // MARK: notas. Van en su propia cola: un disco lento o sin permiso nunca frena el candado.

    private func escribirNota(_ s: Sesion, _ estado: String) {
        guard let nota = s.nota else { return }
        pendientes[nota] = (s, estado)
        let n = Notas(cfg)
        colaNotas.async {
            let r = Result { try n.guardar(s, estado: estado) }
            DispatchQueue.main.async {
                switch r {
                case .success:
                    if self.pendientes[nota]?.s == s, self.pendientes[nota]?.estado == estado { self.pendientes[nota] = nil }
                    if self.pendientes.isEmpty { self.errorNota = "" }
                case .failure(let e): self.errorNota = "No pude guardar la nota, sigo intentando: " + e.localizedDescription
                }
            }
        }
    }

    private func persistir() {
        guard s.activa else { return }
        intentar { try disco.guardar(s) }
        escribirNota(s, estadoNota)
    }

    /// Devuelve el problema, o nil si se guardó.
    public func guardarIdea(_ crudo: String) async -> String? {
        let t = unaLinea(crudo), n = Notas(cfg), nota = s.activa ? s.nota : nil
        if t.isEmpty { return nil }
        do {
            try await withCheckedThrowingContinuation { (c: CheckedContinuation<Void, Error>) in
                colaNotas.async { c.resume(with: Result { try n.agregarInbox(t, nota: nota) }) }
            }
        } catch { return "No pude escribir en el inbox: " + error.localizedDescription }
        if s.activa && s.nota == nota { s.ideas.append(t); persistir() }
        ultimaIdea = "Guardado: " + t
        return nil
    }

    // MARK: tareas

    public func agregarTarea(_ crudo: String) {
        let t = unaLinea(crudo)
        if t.isEmpty || ocupado || s.cierre != nil { return }
        s.tareas.append(Tarea(texto: t))
        ultima = ""
        persistir()
    }
    public func marcar(_ id: UUID, _ hecha: Bool) {
        guard s.activa, !ocupado, s.cierre == nil, let i = s.tareas.firstIndex(where: { $0.id == id }) else { return }
        s.tareas[i].hecha = hecha
        persistir()
    }
    /// Solo antes de empezar: durante la sesión no se quitan.
    public func quitar(_ id: UUID) {
        if s.activa || ocupado { return }
        s.tareas.removeAll { $0.id == id }
    }

    // MARK: sitios y programas

    @Published public private(set) var sugeridos: [String] = []
    public func cargarSugeridos() { sugeridos = unicos(s.sitios + disco.sitiosRecientes()).prefix(12).map { $0 } }
    /// Devuelve false si no parece un sitio.
    public func permitir(sitio crudo: String) -> Bool {
        if s.activa || ocupado { return false }
        aviso = ""
        guard let t = normalizarSitio(crudo) else { aviso = "«\(crudo)» no parece un sitio. Escribilo como arxiv.org."; return false }
        if !sugeridos.contains(t) { sugeridos.append(t) }
        if !s.sitios.contains(t) { s.sitios.append(t) }
        return true
    }
    public func alternar(sitio t: String) {
        if s.activa || ocupado { return }
        if let i = s.sitios.firstIndex(of: t) { s.sitios.remove(at: i) } else { s.sitios.append(t) }
    }
    public func ponerProgramas(_ p: [Programa]) { if !s.activa && !ocupado { s.programas = p } }

    public func cambiarConfig(_ f: (inout Config) -> Void) {
        // Se parte de lo que hay en el archivo, para no pisar un cambio hecho a mano.
        intentar { var c = try disco.leerConfig(); f(&c); try disco.guardar(c) }
        f(&cfg)
    }

    // MARK: empezar

    public func empezar() async {
        if s.tareas.isEmpty || s.activa || ocupado { return }
        guard listo else { aviso = "Antes de la primera sesión hay que comprobar el candado."; return }
        ocupado = true; aviso = ""; ultima = ""
        defer { soltar() }
        let ct = ct, cfg = cfg, disco = disco, sitios = s.sitios, clave = Disco.nuevaClave()
        let fijo = !cfg.Bloque.isEmpty, bloque = fijo ? cfg.Bloque : ColdTurkey.nombreBloque(sitios)
        do {
            try await enFondo {
                if fijo {
                    if try ct.activo(bloque) { throw Falla("«\(bloque)» ya está activo en Cold Turkey. Desactivalo ahí y volvé a empezar.") }
                } else { try ct.preparar(bloque, web: ColdTurkey.todaLaWeb(), excepciones: sitios) }
            }
            var n = s
            for i in n.tareas.indices { n.tareas[i].hecha = false }
            if n.nota == nil { n.nota = Notas(cfg).nuevaRuta(ahora()) }
            n.bloque = bloque; n.clave = try Disco.cifrar(clave)
            n.graciaSeg = cfg.GraciaMin * 60; n.esperaSeg = cfg.EsperaMin * 60
            n.transcurrido = 0; n.esperando = false; n.esperado = 0; n.cierre = nil; n.vaciar = cfg.Vaciar
            // La clave y la salida de emergencia van a disco antes de cerrar el candado: así un corte no las pierde.
            _ = try await enFondo {
                try Emergencia.guardar(en: disco.dirEmergencia, bloque: bloque, clave: clave, exe: ct.exe, minutos: cfg.EmergenciaMin, datos: disco.dir)
            }
            n.inicio = ahora(); n.activa = true
            try disco.guardar(n, doble: true)
            s = n
            intentar { try Arranque.ajustar(true, dir: disco.dirAgentes, app: app) }
            do { try await enFondo { try ct.cerrar(bloque, clave: clave) } } catch {
                // La clave solo se descarta si consta que el candado no quedó puesto. Ante la duda, la sesión sigue.
                if let puesto = try? await enFondo({ try ct.activo(bloque) }), !puesto { descartar() }
                throw error
            }
            estadoNota = "en curso"
            escribirNota(s, estadoNota)
            if !fijo { intentar { try disco.recordar(sitios: sitios) } }
            if cfg.Vaciar { intentar { try disco.recordar(programas: s.programas) } }
        } catch { aviso = error.localizedDescription }
    }

    private func descartar() {
        s.activa = false; s.clave = ""; s.cierre = nil
        intentar { try disco.guardar(s, doble: true) }
        intentar { try Arranque.ajustar(false, dir: disco.dirAgentes, app: app) }
    }

    // MARK: retomar

    /// Al abrir la app.
    public func retomar() async {
        cargarSugeridos()
        guard s.activa, !ocupado else { return }
        intentar { try Arranque.ajustar(true, dir: disco.dirAgentes, app: app) }
        if let m = s.cierre { await cerrar(m); return }
        ocupado = true
        let ct = ct, bloque = s.bloque, cifrada = s.clave, pausa = esperaRetomar
        do {
            try await enFondo {
                let clave = try Disco.descifrar(cifrada)
                // Recién prendida la Mac, Cold Turkey puede tardar en responder.
                for i in 1...4 {
                    do { if try !ct.activo(bloque) { try ct.cerrar(bloque, clave: clave) }; return } catch { if i == 4 { throw error } }
                    Thread.sleep(forTimeInterval: pausa)
                }
            }
        } catch { aviso = error.localizedDescription }
        soltar()
        escribirNota(s, estadoNota)
    }

    // MARK: terminar

    public func terminar() async {
        if s.activa && s.todoHecho && s.cierre == nil { await cerrar("completada") }
    }

    /// El botón de salida: desbloquea en la gracia; después pide la espera, la cancela, o sale si ya se cumplió.
    public func salida() async {
        guard s.activa, !ocupado, s.cierre == nil else { return }
        aviso = ""
        if enGracia { await cerrar("gracia"); return }
        if esperaCumplida { await cerrar("interrumpida"); return }
        s.esperando.toggle()
        s.esperado = 0
        persistir()
    }

    /// El cierre ya estaba autorizado y Cold Turkey falló.
    public func reintentarCierre() async { if s.activa, let m = s.cierre { await cerrar(m) } }

    /// Tras la salida de emergencia. Devuelve el problema, o nil.
    public func yaAbierto() async -> String? {
        guard s.activa, !ocupado else { return nil }
        ocupado = true
        let ct = ct, bloque = s.bloque
        var problema: String?
        do { if try await enFondo({ try ct.activo(bloque) }) { problema = "El candado sigue puesto." } } catch { problema = error.localizedDescription }
        soltar()
        if problema == nil { await cerrar(s.cierre ?? "abierta con la clave de emergencia") }
        return problema
    }

    private func cerrar(_ motivo: String) async {
        if ocupado { return }
        ocupado = true; aviso = ""
        defer { soltar() }
        do {
            s.cierre = motivo
            try disco.guardar(s, doble: true)
        } catch {
            // Un disco lleno no puede dejar a nadie encerrado: el candado se abre igual.
            aviso = error.localizedDescription
        }
        let ct = ct, bloque = s.bloque, cifrada = s.clave
        do {
            // La clave se descifra solo si hace falta: con el candado ya abierto, una clave dañada no importa.
            try await enFondo { if try ct.activo(bloque) { try ct.abrir(bloque, clave: Disco.descifrar(cifrada)) } }
        } catch { aviso = error.localizedDescription; return }
        let min = max(1, Int((s.transcurrido / 60).rounded()))
        escribirNota(s, motivo == "gracia" ? "cancelada en el período de gracia" : "\(motivo) a los \(min) min")
        if motivo == "gracia" {
            descartar()   // quedan las tareas y la nota, para corregir y volver a empezar
        } else {
            s = Sesion()
            descartar()
            ultima = motivo == "completada" ? "Sesión completada" : "Sesión interrumpida"
        }
        try? FileManager.default.removeItem(at: disco.dirEmergencia.appendingPathComponent("Abrir candado.command"))
        cargarSugeridos()
    }

    /// Al salir de la app o apagar la Mac.
    public func guardarAlSalir() {
        if s.activa { try? disco.guardar(s) }
        // Con límite: una carpeta que no responde no puede impedir que la Mac se apague.
        let fin = DispatchSemaphore(value: 0)
        colaNotas.async { fin.signal() }
        _ = fin.wait(timeout: .now() + 3)
    }

    // MARK: comprobación del candado (etapa 1)

    public var rutaPrueba: URL { disco.dirEmergencia.appendingPathComponent("prueba") }

    public func comprobar() async {
        if ocupado || s.activa || probandoEmergencia { return }
        ocupado = true; aviso = ""
        defer { soltar() }
        let ct = ct
        do {
            let (pasos, huella) = try await enFondo { (Comprobacion.correr(ct), ct.huella) }
            var c = comprobacion.huella == huella ? comprobacion : Comprobacion()
            c.huella = huella; c.pasos = pasos
            c.candado = pasos.count == 5 && pasos.allSatisfy(\.ok)
            comprobacion = c
            try disco.guardar(c)
        } catch { aviso = error.localizedDescription }
    }

    /// Pone el candado de prueba y deja un guion de alrededor de un minuto para abrirlo sin la app.
    public func empezarPruebaEmergencia(minutos: Double = 1) async {
        if ocupado || s.activa || !comprobacion.candado { return }
        ocupado = true; aviso = ""
        defer { soltar() }
        let ct = ct, dir = rutaPrueba, datos = disco.dir
        do {
            try await enFondo {
                try ct.preparar(Comprobacion.bloque, web: [Comprobacion.sitio], excepciones: [])
                try Emergencia.guardar(en: dir, archivo: "Abrir candado de prueba.command", bloque: Comprobacion.bloque, clave: Comprobacion.clave,
                                       exe: ct.exe, minutos: minutos, datos: datos)
                try ct.cerrar(Comprobacion.bloque, clave: Comprobacion.clave)
            }
            probandoEmergencia = true
        } catch { aviso = error.localizedDescription }
    }

    public func verificarPruebaEmergencia() async {
        if ocupado || !probandoEmergencia { return }
        ocupado = true; aviso = ""
        defer { soltar() }
        let ct = ct
        do {
            if try await enFondo({ try ct.activo(Comprobacion.bloque) }) { aviso = "El candado de prueba sigue puesto. Esperá a que el guion termine."; return }
            probandoEmergencia = false
            comprobacion.emergencia = true
            try disco.guardar(comprobacion)
        } catch { aviso = error.localizedDescription }
    }

    public func cancelarPruebaEmergencia() async {
        if ocupado || !probandoEmergencia { return }
        ocupado = true; aviso = ""
        defer { soltar() }
        let ct = ct
        do {
            try await enFondo { if try ct.activo(Comprobacion.bloque) { try ct.abrir(Comprobacion.bloque, clave: Comprobacion.clave) } }
            probandoEmergencia = false
        } catch { aviso = error.localizedDescription }
    }

    public func marcarManual(_ id: String, _ si: Bool) {
        if si { comprobacion.manual.insert(id) } else { comprobacion.manual.remove(id) }
        intentar { try disco.guardar(comprobacion) }
    }
}
