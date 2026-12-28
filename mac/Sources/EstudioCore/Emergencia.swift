import CryptoKit
import Foundation
import JavaScriptCore
import Security

/// El candado no vence solo. Esta copia permite abrirlo sin Estudio. Para que no sirva de atajo, la clave va cifrada con
/// 3^(2^T) mod N (Rivest, Shamir y Wagner, 1996): quien conoce los factores de N lo calcula al instante; sin ellos hay
/// que elevar al cuadrado T veces, una por una. La cuenta la hace JavaScript, que viene con todas las Mac (osascript).
public enum Emergencia {
    static let tanda = 1000

    // Compartido por la medición y el guion: tiene que ser el mismo código para que el tiempo calculado valga.
    static let cuenta = "function tanda(x, n, k) { for (let i = 0; i < k; i++) x = x * x % n; return x; }"

    /// N, y φ(N) en hexadecimal. Los primos no salen de esta función.
    static func modulo() throws -> (n: String, phi: String) {
        var e: Unmanaged<CFError>?
        let at = [kSecAttrKeyType: kSecAttrKeyTypeRSA, kSecAttrKeySizeInBits: 2048, kSecAttrIsPermanent: false] as [CFString: Any]
        guard let k = SecKeyCreateRandomKey(at as CFDictionary, &e), let d = SecKeyCopyExternalRepresentation(k, &e) as Data?
        else { throw Falla("No pude preparar la salida de emergencia: \(e?.takeRetainedValue().localizedDescription ?? "sin detalle")") }
        // PKCS#1: SEQUENCE { versión, n, e, d, p, q, … }
        let b = [UInt8](d)
        var i = 0
        func largo() throws -> Int {
            i += 1   // etiqueta
            guard i < b.count else { throw Falla("Clave RSA con un formato inesperado.") }
            var l = Int(b[i]); i += 1
            if l >= 0x80 { let c = l & 0x7f; guard c <= 4, i + c <= b.count else { throw Falla("Clave RSA con un formato inesperado.") }
                l = 0; for _ in 0..<c { l = l << 8 | Int(b[i]); i += 1 } }
            return l
        }
        _ = try largo()
        var enteros: [String] = []
        for _ in 0..<6 {
            let l = try largo()
            guard i + l <= b.count else { throw Falla("Clave RSA con un formato inesperado.") }
            enteros.append(b[i..<i + l].map { String(format: "%02x", $0) }.joined()); i += l
        }
        let r = try js("const p = 0x\(enteros[4])n, q = 0x\(enteros[5])n; if (p * q !== 0x\(enteros[1])n) throw 'mal'; (p*q).toString(16) + ' ' + ((p-1n)*(q-1n)).toString(16)")
            .split(separator: " ").map(String.init)
        guard r.count == 2 else { throw Falla("Clave RSA con un formato inesperado.") }
        return (r[0], r[1])
    }

    static func js(_ t: String) throws -> String {
        guard let c = JSContext() else { throw Falla("No pude abrir JavaScriptCore.") }
        let v = c.evaluateScript(t)
        if let x = c.exception { throw Falla("Falló la cuenta de emergencia: \(x)") }
        return v?.toString() ?? ""
    }

    static let modpow = "function modpow(b, e, m) { let r = 1n; b %= m; while (e > 0n) { if (e & 1n) r = r * b % m; b = b * b % m; e >>= 1n; } return r; }"

    /// 3^(2^T) mod N por el camino corto.
    static func atajo(n: String, phi: String, pasos: Int) throws -> String {
        try js("\(modpow) modpow(3n, modpow(2n, \(pasos)n, 0x\(phi)n), 0x\(n)n).toString(16)")
    }

    /// Cuántos pasos entran en esos minutos en esta Mac. Mide con osascript, igual que el guion, y usa la mediana.
    static func pasos(minutos: Double, n: String) throws -> Int {
        let p = Process(), salida = Pipe()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
        p.arguments = ["-l", "JavaScript", "-e", """
        \(cuenta)
        function run() {
          const n = 0x\(n)n; let x = 3n;
          for (const t = Date.now(); Date.now() - t < 700;) x = tanda(x, n, \(tanda));
          const m = [];
          for (let i = 0; i < 25; i++) { const t = Date.now(); let k = 0; while (Date.now() - t < 80) { x = tanda(x, n, \(tanda)); k++; } m.push(k * \(tanda) * 1000 / (Date.now() - t)); }
          m.sort((a, b) => a - b); return Math.round(m[12]);
        }
        """]
        p.standardOutput = salida; p.standardError = FileHandle.nullDevice
        p.qualityOfService = .userInitiated
        try p.run()
        let d = salida.fileHandleForReading.readDataToEndOfFile()
        p.waitUntilExit()
        guard let v = Double(String(decoding: d, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)), v > 0
        else { throw Falla("No pude medir la velocidad de esta Mac para la salida de emergencia.") }
        return max(1, Int((min(minutos, 600) * 60 * v / Double(tanda)).rounded(.up))) * tanda
    }

    static func hex<S: Sequence>(_ b: S) -> String where S.Element == UInt8 { b.map { String(format: "%02x", $0) }.joined() }

    /// Escribe el guion y devuelve su ruta.
    @discardableResult
    public static func guardar(en dir: URL, archivo: String = "Abrir candado.command", bloque: String, clave: String, exe: String,
                               minutos: Double, datos: URL) throws -> URL {
        let letras = [UInt8](clave.utf8)
        precondition(letras.count <= 32 && letras.allSatisfy { $0 > 32 && $0 < 127 })
        let (n, phi) = try modulo()
        let t = try pasos(minutos: minutos, n: n)
        let x = try atajo(n: n, phi: phi, pasos: t)
        let m = [UInt8](SHA256.hash(data: Data(x.utf8)))
        func sh(_ s: String) -> String { "'" + s.replacingOccurrences(of: "'", with: "'\\''") + "'" }
        var g = guion
        for (k, v) in ["@CUENTA@": cuenta, "@TANDA@": "\(tanda)", "@PASOS@": "\(t)", "@N@": n,
                       "@CIFRADA@": hex(zip(letras, m).map { $0 ^ $1 }), "@CONTROL@": hex(SHA256.hash(data: Data(letras))),
                       "@DATOS@": sh(datos.path), "@EXE@": sh(exe), "@BLOQUE@": sh(bloque)] { g = g.replacingOccurrences(of: k, with: v) }
        let ruta = dir.appendingPathComponent(archivo)
        try Disco.escribir(Data(g.utf8), en: ruta, permisos: 0o700)
        return ruta
    }

    static let guion = #"""
    #!/bin/bash
    # Hace la cuenta que protege la clave y abre el candado. No usa la app Estudio.
    CT=@EXE@
    BLOQUE=@BLOQUE@
    DATOS=@DATOS@
    CIFRADA=@CIFRADA@
    CONTROL=@CONTROL@
    TMP=$(/usr/bin/mktemp -d) || exit 1
    trap '/bin/rm -rf "$TMP"' EXIT
    /usr/bin/caffeinate -i -w $$ 2>/dev/null &

    echo "Salida de emergencia de Estudio. Bloque: $BLOQUE"
    echo "Dejá esta ventana abierta. Si la cerrás, la cuenta empieza de cero."

    /usr/bin/osascript -l JavaScript > "$TMP/x" <<'JS'
    ObjC.import('Foundation');
    @CUENTA@
    function decir(t) { $.NSFileHandle.fileHandleWithStandardError.writeData($(t).dataUsingEncoding($.NSUTF8StringEncoding)); }
    function run() {
      const n = 0x@N@n, pasos = @PASOS@, inicio = Date.now();
      let x = 3n, aviso = 0;
      for (let i = @TANDA@; i <= pasos; i += @TANDA@) {
        x = tanda(x, n, @TANDA@);
        if (Date.now() - aviso > 1000) {
          aviso = Date.now();
          const seg = (aviso - inicio) / i * (pasos - i) / 1000;
          decir('\rCalculando la clave: ' + Math.floor(100 * i / pasos) + ' %. Falta ' + (seg < 90 ? Math.ceil(seg) + ' s' : 'unos ' + Math.ceil(seg / 60) + ' min') + '.      ');
        }
      }
      decir('\n');
      return x.toString(16);
    }
    JS

    sha() { /usr/bin/shasum -a 256 | /usr/bin/cut -c1-64; }
    X=$(/usr/bin/tr -d '[:space:]' < "$TMP/x")
    MASCARA=$(printf %s "$X" | sha)
    CLAVE=""
    for ((i = 0; i < ${#CIFRADA}; i += 2)); do
      CLAVE+=$(printf "\\x$(printf %02x $((16#${CIFRADA:i:2} ^ 16#${MASCARA:i:2})))" 2>/dev/null)
    done
    if [ "$(printf %s "$CLAVE" | sha)" != "$CONTROL" ]; then
      echo "La cuenta dio mal. Cerrá esta ventana y probá de nuevo."
      exit 1
    fi
    echo "Clave: $CLAVE"

    # Corre un comando con un límite de 20 segundos y deja la salida en $TMP/salida.
    limitado() {
      "$@" > "$TMP/salida" 2>/dev/null < /dev/null &
      local p=$! i
      for ((i = 0; i < 80; i++)); do kill -0 $p 2>/dev/null || break; /bin/sleep 0.25; done
      kill $p 2>/dev/null
      wait $p 2>/dev/null
    }

    while true; do
      limitado "$CT" -stop "$BLOQUE" -password "$CLAVE"
      for intento in 1 2 3 4 5; do
        limitado "$CT" -status "$BLOQUE"
        if /usr/bin/grep -q Disabled "$TMP/salida"; then break 2; fi
        /bin/sleep 0.5
      done
      echo
      echo "El candado sigue puesto, o Cold Turkey no responde."
      echo "Cerrá la ventana de Cold Turkey. También podés abrir el bloque ahí a mano, escribiendo la clave de arriba."
      read -r -p "Enter para probar de nuevo. " || exit 1
    done
    echo
    echo "Listo, el candado está abierto."
    echo "Si Estudio está abierto, volvé a «¿Algo falló?» y tocá «Ya abrí el candado»."
    echo "Si Estudio no abre, borrá sesion.json y sesion.bak.json de $DATOS."

    """#
}
