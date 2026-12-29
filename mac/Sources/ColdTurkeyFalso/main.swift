// Cold Turkey simulado para las pruebas. Guarda el estado en archivos, al lado del ejecutable:
//   on-<bloque>.txt  clave del bloque activo      bloques.txt  bloques creados      log.txt  comandos recibidos
//   falla.txt: -start y -stop dan error           nada.txt: -start y -stop no hacen nada ni avisan
//   enmudece.txt: responde hasta el primer -start
//   mudo.txt: no responde nada                    tarda.txt: segundos que demora cada comando
import Foundation

let dir = URL(fileURLWithPath: CommandLine.arguments[0]).resolvingSymlinksInPath().deletingLastPathComponent()
func ruta(_ n: String) -> URL { dir.appendingPathComponent(n) }
func leer(_ n: String) -> String? { try? String(contentsOf: ruta(n), encoding: .utf8) }
func sumar(_ n: String, _ t: String) { try! ((leer(n) ?? "") + t + "\n").write(to: ruta(n), atomically: true, encoding: .utf8) }

let a = Array(CommandLine.arguments.dropFirst())
guard a.count >= 2 else { print("Error: faltan argumentos."); exit(0) }
if let t = leer("tarda.txt"), let s = Double(t.trimmingCharacters(in: .whitespacesAndNewlines)) { Thread.sleep(forTimeInterval: s) }
if leer("mudo.txt") != nil { exit(0) }

let accion = a[0], bloque = a[1]
let bloques = (leer("bloques.txt") ?? "").split(separator: "\n").map(String.init)
let on = "on-" + bloque.replacingOccurrences(of: "/", with: "_") + ".txt"
let previo = (leer("log.txt") ?? "").split(separator: "\n").map(String.init)
if accion != "-status" { sumar("log.txt", a.joined(separator: "|")) }
print("")

if accion == "-add-block" {
    if bloques.contains(bloque) { print("Error: Invalid block name. This block name is already used.") } else { sumar("bloques.txt", bloque) }
    exit(0)
}
guard bloques.contains(bloque) else { print("Error: Invalid block name. Note that block names are case-sensitive."); exit(0) }
let clave = a.count >= 4 && a[2] == "-password" ? a[3] : nil

switch accion {
case "-add":
    if previo.contains(a.joined(separator: "|")) { print("Error: This exception is invalid or was already added.") }
case "-status":
    print(leer(on) != nil ? "\u{1b}[32mEnabled\u{1b}[0m" : "Disabled")
case "-start", "-stop":
    if leer("falla.txt") != nil { print("Error: falla simulada."); break }
    if leer("nada.txt") != nil { break }
    if accion == "-start" {
        if leer(on) == nil { try! (clave ?? "").write(to: ruta(on), atomically: true, encoding: .utf8) }
        if leer("enmudece.txt") != nil { sumar("mudo.txt", "1") }
    } else if let puesta = leer(on) {
        if puesta == (clave ?? "") { try! FileManager.default.removeItem(at: ruta(on)) } else { print("Error: Invalid password provided.") }
    }
default: print("Error: comando desconocido.")
}
