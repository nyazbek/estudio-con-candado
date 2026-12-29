import AppKit
import EstudioCore
import SwiftUI

extension Color {
    static let verde = Color(nsColor: NSColor(name: nil) { $0.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
        ? NSColor(red: 0.30, green: 0.62, blue: 0.49, alpha: 1) : NSColor(red: 0.12, green: 0.36, blue: 0.29, alpha: 1) })
}

func hhmm(_ seg: Double) -> String { let t = Int(seg.rounded(.up)); return String(format: "%d:%02d", t / 60, t % 60) }
func minutos(_ m: Double) -> String { m.formatted(.number.precision(.fractionLength(0...1))) }

struct Grande: ButtonStyle {
    var lleno = true
    @Environment(\.isEnabled) private var activo
    func makeBody(configuration c: Configuration) -> some View {
        c.label.fontWeight(lleno ? .semibold : .regular).frame(maxWidth: .infinity).padding(.vertical, 10)
            .foregroundStyle(lleno ? Color.white : .verde)
            .background(RoundedRectangle(cornerRadius: 9).fill(lleno ? Color.verde : .clear))
            .overlay(RoundedRectangle(cornerRadius: 9).stroke(Color.verde.opacity(lleno ? 0 : 0.5)))
            .contentShape(Rectangle()).opacity(activo ? (c.isPressed ? 0.75 : 1) : 0.4)
    }
}

struct Ficha: View {
    let texto: String, marcada: Bool, tocar: () -> Void
    var body: some View {
        Button(action: tocar) {
            HStack(spacing: 5) {
                if marcada { Image(systemName: "checkmark").font(.caption2.bold()) }
                Text(texto).lineLimit(1)
            }
            .padding(.horizontal, 11).padding(.vertical, 5).foregroundStyle(marcada ? Color.white : .verde)
            .background(Capsule().fill(marcada ? Color.verde : .clear)).overlay(Capsule().stroke(Color.verde.opacity(0.5)))
            .contentShape(Capsule())
        }
        .buttonStyle(.plain).accessibilityAddTraits(marcada ? .isSelected : [])
    }
}

/// Acomoda las fichas en renglones.
struct Renglones: Layout {
    var aire: CGFloat = 6
    private func ubicar(_ ancho: CGFloat, _ s: Subviews) -> (CGSize, [CGPoint]) {
        var x: CGFloat = 0, y: CGFloat = 0, alto: CGFloat = 0, p: [CGPoint] = []
        for v in s {
            let t = v.sizeThatFits(.init(width: ancho, height: nil))
            if x > 0 && x + t.width > ancho { x = 0; y += alto + aire; alto = 0 }
            p.append(CGPoint(x: x, y: y)); x += t.width + aire; alto = max(alto, t.height)
        }
        return (CGSize(width: ancho, height: y + alto), p)
    }
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize { ubicar(proposal.width ?? 400, subviews).0 }
    func placeSubviews(in b: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for (v, p) in zip(subviews, ubicar(b.width, subviews).1) {
            v.place(at: CGPoint(x: b.minX + p.x, y: b.minY + p.y), proposal: .init(width: b.width, height: nil))
        }
    }
}

struct VistaPrincipal: View {
    @ObservedObject var motor: Motor
    let ayudaAtajo: String
    @State private var ayuda = false
    @State private var comprobando = false

    var body: some View {
        Group {
            if ayuda && motor.s.activa { VistaAyuda(motor: motor) { ayuda = false } }
            else if !motor.s.activa && (comprobando || !motor.listo) { VistaComprobacion(motor: motor) { comprobando = false } }
            else { VistaSesion(motor: motor, ayudaAtajo: ayudaAtajo, verAyuda: { ayuda = true }, verComprobacion: { comprobando = true }) }
        }
        .frame(minWidth: 400, minHeight: 560)
        .onChange(of: motor.s.activa) { ayuda = false; comprobando = false }
    }
}

struct VistaSesion: View {
    @ObservedObject var motor: Motor
    let ayudaAtajo: String
    let verAyuda: () -> Void, verComprobacion: () -> Void
    @State private var tarea = ""
    @State private var sitio = ""
    @State private var idea = ""
    @State private var busca = ""
    @State private var catalogo: [Programa] = []
    @State private var recientes: [Programa] = []
    @FocusState private var foco: String?

    private var s: Sesion { motor.s }
    private var hechas: Int { s.tareas.filter(\.hecha).count }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            encabezado
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    tareas
                    sitios
                    if s.activa ? s.vaciar : true { programas }
                }.padding(.vertical, 18).frame(maxWidth: .infinity, alignment: .leading)
            }
            Divider()
            ideas.padding(.vertical, 14)
            if !motor.aviso.isEmpty || !motor.errorNota.isEmpty {
                Text(motor.aviso.isEmpty ? motor.errorNota : motor.aviso).foregroundStyle(.red).textSelection(.enabled)
                    .fixedSize(horizontal: false, vertical: true).padding(.bottom, 10)
            }
            botones
        }
        .padding(.horizontal, 24).padding(.vertical, 20)
        .disabled(motor.ocupado)
        .onAppear {
            foco = "tarea"
            catalogo = Programas.catalogo()
            recientes = unicos(Programas.habituales(motor.cfg, catalogo) + motor.disco.programasRecientes())
            if !s.activa && s.programas.isEmpty { motor.ponerProgramas(Programas.habituales(motor.cfg, catalogo)) }
        }
        .onChange(of: s.activa) {
            if !s.activa && s.programas.isEmpty { motor.ponerProgramas(Programas.habituales(motor.cfg, catalogo)) }
        }
    }

    private var encabezado: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(titulo).font(.system(size: 26, weight: .semibold, design: .rounded))
            Text(detalle).foregroundStyle(.secondary).monospacedDigit().fixedSize(horizontal: false, vertical: true)
            if s.activa { ProgressView(value: Double(hechas), total: Double(max(1, s.tareas.count))).tint(.verde).padding(.top, 4) }
        }
    }
    private var titulo: String {
        if s.activa { return "\(hechas) de \(s.tareas.count) \(s.tareas.count == 1 ? "tarea" : "tareas")" }
        return s.tareas.isEmpty && !motor.ultima.isEmpty ? motor.ultima : "¿Qué vas a terminar?"
    }
    private var detalle: String {
        if !s.activa { return "El bloqueo se abre cuando marcás todas las tareas, o \(minutos(motor.cfg.EsperaMin)) minutos después de pedir salir." }
        if motor.ocupado { return "Hablando con Cold Turkey…" }
        if s.cierre != nil { return "Ya podés salir, pero Cold Turkey no abrió el candado." }
        if motor.enGracia { return "Período de gracia: \(hhmm(motor.graciaRestante)) para desbloquear sin esperar." }
        if motor.esperaCumplida { return "Ya cumpliste la espera." }
        if s.esperando { return "Podés salir en \(hhmm(motor.esperaRestante)). Cuenta con la app abierta y la Mac encendida." }
        return "Llevás \(Int(s.transcurrido / 60)) min."
    }

    private var tareas: some View {
        VStack(alignment: .leading, spacing: 9) {
            ForEach(s.tareas) { t in
                HStack(alignment: .firstTextBaseline) {
                    if s.activa {
                        Toggle(isOn: Binding(get: { t.hecha }, set: { motor.marcar(t.id, $0) })) {
                            Text(t.texto).strikethrough(t.hecha).opacity(t.hecha ? 0.55 : 1).font(.system(size: 15)).padding(.leading, 4)
                        }.toggleStyle(.checkbox)
                        Spacer(minLength: 0)
                    } else {
                        Text(t.texto).font(.system(size: 15)); Spacer()
                        Button("Quitar") { motor.quitar(t.id) }.buttonStyle(.plain).font(.caption).foregroundStyle(Color.verde).accessibilityLabel("Quitar \(t.texto)")
                    }
                }
            }
            if s.cierre == nil {
                campo("Agregar tarea", $tarea, "tarea", "Agregar") { motor.agregarTarea(tarea); tarea = ""; foco = "tarea" }
            }
        }
    }

    private func campo(_ ayuda: String, _ t: Binding<String>, _ id: String, _ boton: String, _ f: @escaping () -> Void) -> some View {
        HStack {
            TextField(ayuda, text: t).textFieldStyle(.roundedBorder).controlSize(.large).focused($foco, equals: id).onSubmit(f)
            Button(boton, action: f).controlSize(.large)
        }
    }

    @ViewBuilder private var sitios: some View {
        VStack(alignment: .leading, spacing: 9) {
            if motor.bloqueFijo {
                Text("Bloqueo: \(s.activa ? s.bloque : motor.cfg.Bloque)").foregroundStyle(.secondary)
            } else if s.activa {
                Text(s.sitios.isEmpty ? "Toda la web está bloqueada." : "Sitios permitidos").foregroundStyle(.secondary)
                Renglones { ForEach(s.sitios, id: \.self) { x in Ficha(texto: x, marcada: false) { abrir(x) } } }
            } else {
                Text("¿Qué sitios necesitás hoy?").fontWeight(.semibold)
                if !motor.sugeridos.isEmpty {
                    Renglones { ForEach(motor.sugeridos, id: \.self) { x in Ficha(texto: x, marcada: s.sitios.contains(x)) { motor.alternar(sitio: x) } } }
                }
                campo("arxiv.org", $sitio, "sitio", "Permitir") { _ = tomarSitio() }
                Text(s.sitios.isEmpty ? "Sin ninguno elegido se bloquea toda la web." : "El resto de la web se bloquea.").font(.callout).foregroundStyle(.secondary)
            }
        }
    }
    private func tomarSitio() -> Bool {
        if sitio.trimmingCharacters(in: .whitespaces).isEmpty { return true }
        guard motor.permitir(sitio: sitio) else { return false }
        sitio = ""
        return true
    }
    private func abrir(_ x: String) {
        let local = x.range(of: "^(localhost|[0-9.]+)(:|/|$)", options: .regularExpression) != nil
        if let u = URL(string: (local ? "http://" : "https://") + x) { NSWorkspace.shared.open(u) }
    }

    @ViewBuilder private var programas: some View {
        VStack(alignment: .leading, spacing: 9) {
            if s.activa {
                Text("Apps: " + (["Finder"] + s.programas.map(\.nombre)).joined(separator: ", ") + ". Las abrís desde el fondo.").foregroundStyle(.secondary)
            } else {
                Toggle("Pantalla vacía: ocultar las apps que no elija", isOn: Binding(get: { motor.cfg.Vaciar }, set: { v in motor.cambiarConfig { $0.Vaciar = v } }))
                if motor.cfg.Vaciar {
                    Renglones {
                        ForEach(unicos(recientes + s.programas)) { p in Ficha(texto: p.nombre, marcada: s.programas.contains(p)) { alternar(p) } }
                    }
                    TextField("Buscar otra app", text: $busca).textFieldStyle(.roundedBorder).controlSize(.large)
                    let hallados = busca.isEmpty ? [] : catalogo.filter { $0.nombre.localizedCaseInsensitiveContains(busca) && !s.programas.contains($0) }.prefix(6)
                    Renglones { ForEach(Array(hallados)) { p in Ficha(texto: p.nombre, marcada: false) { alternar(p); busca = "" } } }
                    Text("Las demás se ocultan, no se cierran. Finder, Terminal, TextEdit, Monitor de Actividad y Ajustes están siempre.")
                        .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }
    private func alternar(_ p: Programa) { motor.ponerProgramas(s.programas.contains(p) ? s.programas.filter { $0 != p } : s.programas + [p]) }

    private var ideas: some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack {
                Text("Se me vino a la cabeza").fontWeight(.semibold)
                Spacer()
                Button("Ver inbox", action: verInbox).buttonStyle(.plain).foregroundStyle(Color.verde)
            }
            campo("Anotalo y seguí", $idea, "idea", "Al inbox") {
                let t = idea
                Task { if let p = await motor.guardarIdea(t) { motor.aviso = p } else if idea == t { idea = "" } }
            }
            let pie = motor.ultimaIdea.isEmpty ? ayudaAtajo : motor.ultimaIdea
            if !pie.isEmpty { Text(pie).font(.caption).foregroundStyle(.secondary).lineLimit(1) }
        }
    }
    private func verInbox() {
        let u = Notas(motor.cfg).inbox
        guard FileManager.default.fileExists(atPath: u.path) else { motor.aviso = "Todavía no anotaste ninguna idea."; return }
        if FileManager.default.fileExists(atPath: motor.cfg.Vault + "/.obsidian") {
            var c = URLComponents(string: "obsidian://open")!; c.queryItems = [.init(name: "path", value: u.path)]
            if let o = c.url, NSWorkspace.shared.open(o) { return }
        }
        NSWorkspace.shared.open([u], withApplicationAt: URL(fileURLWithPath: "/System/Applications/TextEdit.app"), configuration: NSWorkspace.OpenConfiguration())
    }

    @ViewBuilder private var botones: some View {
        VStack(spacing: 8) {
            if !s.activa {
                Button(motor.ocupado ? "Activando el bloqueo…" : "Empezar sesión") {
                    motor.agregarTarea(tarea); tarea = ""
                    if tomarSitio() { Task { await motor.empezar() } }
                }.buttonStyle(Grande()).disabled(s.tareas.isEmpty && tarea.trimmingCharacters(in: .whitespaces).isEmpty)
                Button("Comprobación del candado", action: verComprobacion).buttonStyle(.plain).font(.caption).foregroundStyle(.secondary)
            } else {
                if s.cierre != nil {
                    Button("Reintentar abrir el candado") { Task { await motor.reintentarCierre() } }.buttonStyle(Grande())
                } else {
                    Button("Terminar sesión") { Task { await motor.terminar() } }.buttonStyle(Grande()).disabled(!s.todoHecho)
                    Button(textoSalida) { Task { await motor.salida() } }.buttonStyle(Grande(lleno: false))
                }
                Button("¿Algo falló?", action: verAyuda).buttonStyle(.plain).font(.caption).foregroundStyle(.secondary)
            }
        }
    }
    private var textoSalida: String {
        motor.enGracia ? "Desbloquear y corregir" : motor.esperaCumplida ? "Salir sin terminar"
            : s.esperando ? "Sigo estudiando (cancela la espera)" : "Salir sin terminar (esperar \(minutos(s.esperaSeg / 60)) min)"
    }
}

struct VistaAyuda: View {
    @ObservedObject var motor: Motor
    let volver: () -> Void
    @State private var aviso = ""
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("¿Algo falló?").font(.system(size: 26, weight: .semibold, design: .rounded))
            ScrollView {
                Text("""
                Esto es para cuando Estudio no puede abrir el candado: marcaste todo o cumpliste la espera, y aun así da error.

                Si solo querés salir antes, el camino es «Salir sin terminar».

                Antes que nada, probá reiniciar la Mac. Estudio vuelve solo y la sesión sigue donde estaba.

                Si sigue sin abrir:

                1. En el Finder, elegí Ir › Ir a la carpeta (⇧⌘G) y escribí:
                \((motor.disco.dirEmergencia.path as NSString).abbreviatingWithTildeInPath)

                2. Doble clic en «Abrir candado.command». Se abre la Terminal y hace una cuenta larga, de varios minutos. Después muestra la clave y abre el candado sola. No cierres esa ventana.

                3. Volvé acá y tocá «Ya abrí el candado».
                """).lineSpacing(3).textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading)
            }
            if !aviso.isEmpty { Text(aviso).foregroundStyle(.red).fixedSize(horizontal: false, vertical: true) }
            Button("Volver a la sesión", action: volver).buttonStyle(Grande())
            Button("Ya abrí el candado") { Task { aviso = "Consultando a Cold Turkey…"; aviso = await motor.yaAbierto() ?? "" } }.buttonStyle(Grande(lleno: false))
        }.padding(24).disabled(motor.ocupado)
    }
}

/// La etapa 1 de la guía, para hacerla con la persona presente. Nada se activa sin que toque un botón.
struct VistaComprobacion: View {
    @ObservedObject var motor: Motor
    let volver: () -> Void
    private var c: Comprobacion { motor.comprobacion }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Comprobar el candado").font(.system(size: 26, weight: .semibold, design: .rounded))
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    Text("El candado de Cold Turkey no vence solo. Antes de la primera sesión hay que ver que acá se pueda poner, consultar y abrir. Se usa un bloque de prueba, «\(Comprobacion.bloque)», que solo alcanza a \(Comprobacion.sitio), con la clave **\(Comprobacion.clave)**.")
                        .fixedSize(horizontal: false, vertical: true)
                    if !motor.ct.instalado {
                        Text("No encuentro Cold Turkey Blocker en Aplicaciones. Hace falta la versión Pro, y su extensión en cada navegador que uses.").foregroundStyle(.red)
                        Link("Abrir getcoldturkey.com", destination: URL(string: "https://getcoldturkey.com")!)
                    }
                    seccion("1. Poner y abrir", c.candado) {
                        ForEach(c.pasos) { p in
                            VStack(alignment: .leading, spacing: 2) {
                                Label(p.nombre, systemImage: p.ok ? "checkmark.circle.fill" : "xmark.octagon.fill").foregroundStyle(p.ok ? Color.verde : .red)
                                if !p.ok { Text(p.detalle).font(.callout).foregroundStyle(.secondary).textSelection(.enabled) }
                            }
                        }
                        Button(c.pasos.isEmpty ? "Crear el bloque de prueba y comprobar" : "Comprobar de nuevo") { Task { await motor.comprobar() } }
                            .disabled(!motor.ct.instalado || motor.probandoEmergencia)
                    }
                    seccion("2. Salida de emergencia", c.emergencia && c.candado) {
                        Text("Pone el candado de prueba y te deja un guion que lo abre sin esta app, en alrededor de un minuto. En una sesión real tarda unos \(minutos(motor.cfg.EmergenciaMin)).").foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                        if motor.probandoEmergencia {
                            Text("Hacé doble clic en «Abrir candado de prueba.command» y esperá a que diga «Listo».")
                            HStack {
                                Button("Mostrar en el Finder") { NSWorkspace.shared.selectFile(motor.rutaPrueba.appendingPathComponent("Abrir candado de prueba.command").path, inFileViewerRootedAtPath: "") }
                                Button("Ya terminó") { Task { await motor.verificarPruebaEmergencia() } }
                                Button("Cancelar") { Task { await motor.cancelarPruebaEmergencia() } }
                            }
                        } else {
                            Button("Probar la salida de emergencia") { Task { await motor.empezarPruebaEmergencia() } }.disabled(!c.candado)
                        }
                    }
                    seccion("3. Para mirar vos", Comprobacion.manuales.allSatisfy { c.manual.contains($0.id) }) {
                        ForEach(Comprobacion.manuales, id: \.id) { m in
                            Toggle(isOn: Binding(get: { c.manual.contains(m.id) }, set: { motor.marcarManual(m.id, $0) })) {
                                Text(m.texto).fixedSize(horizontal: false, vertical: true)
                            }.toggleStyle(.checkbox)
                        }
                        Text("La última se ve recién en una sesión: usá los 3 minutos de gracia.").font(.callout).foregroundStyle(.secondary)
                    }
                }.frame(maxWidth: .infinity, alignment: .leading)
            }
            if motor.ocupado { HStack { ProgressView().controlSize(.small); Text("Hablando con Cold Turkey…").foregroundStyle(.secondary) } }
            if !motor.aviso.isEmpty { Text(motor.aviso).foregroundStyle(.red).textSelection(.enabled).fixedSize(horizontal: false, vertical: true) }
            Button(motor.listo ? "Listo, ir a la sesión" : "Faltan los pasos 1 y 2", action: volver).buttonStyle(Grande()).disabled(!motor.listo || motor.probandoEmergencia)
        }.padding(24).disabled(motor.ocupado)
    }

    private func seccion<V: View>(_ t: String, _ ok: Bool, @ViewBuilder _ v: () -> V) -> some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack { Text(t).font(.headline); if ok { Image(systemName: "checkmark.seal.fill").foregroundStyle(Color.verde).accessibilityLabel("Hecho") } }
            v()
        }
    }
}
