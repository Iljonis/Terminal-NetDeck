import Testing
@testable import NetDeckCore

/// Las filas como las da SwiftTerm: el texto y el ancho de cada celda (2 + 0 para un carácter ancho).
private func fila(_ s: String) -> (text: String, cellWidths: [Int]) {
    var w: [Int] = []
    for ch in s { if ch.unicodeScalars.first.map({ $0.value >= 0x3000 }) == true { w += [2, 0] } else { w.append(1) } }
    return (s, w)
}

private func palabra(_ s: String, en col: Int, cols: Int = 60, hasta separadores: String = WordSelection.defaultSeparators) -> String {
    let r = WordSelection.columns(at: col, in: fila(s), cols: cols, separators: separadores) ?? 0..<0
    let celdas = Array(s.padding(toLength: max(s.count, cols), withPad: " ", startingAt: 0))
    return String(celdas[r])
}

@Suite struct WordSelectionTests {
    private let interfaz = "GigabitEthernet0/0/0   192.0.2.11      YES NVRAM  up"

    /// Doble clic sobre una interfaz o una IP: sale entera, con sus barras y puntos.
    @Test func interfazEIP() {
        #expect(palabra(interfaz, en: 3) == "GigabitEthernet0/0/0")
        #expect(palabra(interfaz, en: 19) == "GigabitEthernet0/0/0")
        #expect(palabra(interfaz, en: 26) == "192.0.2.11")
        #expect(WordSelection.columns(at: 26, in: fila(interfaz), cols: 60) == 23..<33)
    }

    /// MAC, IPv6, usuario@equipo y rutas también van juntos.
    @Test func macIPv6YRutas() {
        #expect(palabra("mac 0011.2233.4455 dyn", en: 6) == "0011.2233.4455")
        #expect(palabra("via 2001:db8::1 eth0", en: 8) == "2001:db8::1")
        #expect(palabra("ssh tu.usuario@core-01", en: 10) == "tu.usuario@core-01")
        #expect(palabra("cd /var/log/netdeck_1", en: 9) == "/var/log/netdeck_1")
        #expect(palabra("cat ~/logs/core-01.log", en: 9) == "~/logs/core-01.log")
        #expect(palabra("cd /usr/lib/c++/v1", en: 14) == "/usr/lib/c++/v1")
        #expect(palabra("│core-01│up│", en: 3) == "core-01")
    }

    /// Los separadores se eligen: con el punto, un octeto; sin la coma, la lista entera; sin ninguno, hasta el espacio.
    @Test func separadoresElegidos() {
        #expect(palabra("via 192.0.2.11 eth0", en: 6, hasta: ".") == "192")
        #expect(palabra("vlan 10,20,30-35 up", en: 9) == "20")
        #expect(palabra("vlan 10,20,30-35 up", en: 9, hasta: ";") == "10,20,30-35")
        #expect(palabra("x [edit(a)=\"b\"] y", en: 4, hasta: "") == "[edit(a)=\"b\"]")
        #expect(palabra("xe-0/0/1.100", en: 7, hasta: "/-") == "1.100")
    }

    /// Lo que ya elige bien SwiftTerm se queda: una URL, lo que hay entre comillas o paréntesis y lo que sigue abajo.
    @Test func loQueEligeSwiftTerm() {
        func columnas(_ s: String, _ col: Int, _ elegido: String, _ separadores: String = WordSelection.defaultSeparators) -> Range<Int>? {
            WordSelection.columns(at: col, in: fila(s), cols: 40, separators: separadores, chosen: elegido)
        }
        let url = "https://192.0.2.1/x?a=1"
        #expect(columnas("ver \(url) ya", 10, url) == nil)
        #expect(columnas("ver \(url) ya", 13, url, "/.") == 12..<15)
        #expect(columnas("set \"a b\" ya", 4, "\"a b\"") == nil)
        #expect(columnas("a (b", 2, "") == 2..<3)                          // (sin pareja, SwiftTerm no elige nada)
        #expect(columnas("via 2001:db8::1 x", 6, "2001") == 4..<15)         // (él corta la IPv6 por los dos puntos)
        #expect(columnas("/var/log/uno/dos", 6, "/var/log/uno/dos/tres.log") == nil)
        #expect(columnas("/var/log/uno/dos", 6, "/var/log/uno/dos/tres.log", "/") == 5..<8)
    }

    /// Arrastrando tras el doble clic se va por palabras, y la primera no se pierde al ir hacia atrás.
    @Test func arrastrarPorPalabras() {
        func hasta(_ otra: WordSelection.Span) -> [Int] {
            let s = WordSelection.extend(((3, 10), (3, 17)), to: otra)
            return [s.from.row, s.from.col, s.to.row, s.to.col]
        }
        #expect(hasta(((3, 20), (3, 25))) == [3, 10, 3, 25])
        #expect(hasta(((2, 0), (2, 4))) == [3, 17, 2, 0])
        #expect(hasta(((3, 10), (3, 17))) == [3, 10, 3, 17])
    }

    /// El punto o los dos puntos que cierran una frase no entran, salvo que se haga clic en ellos.
    @Test func signosDeCierre() {
        #expect(palabra("Neighbor 203.0.113.5.", en: 12) == "203.0.113.5")
        #expect(palabra("Interface Te0/1:", en: 11) == "Te0/1")
        #expect(palabra("Neighbor 203.0.113.5.", en: 20) == "203.0.113.5.")
    }

    /// Un signo suelto sale solo; un hueco, con todos los espacios seguidos; más allá del texto, el hueco hasta el final.
    @Test func signosYEspacios() {
        #expect(palabra("core-01#show run", en: 7) == "#")
        #expect(WordSelection.columns(at: 21, in: fila(interfaz), cols: 60) == 20..<23)
        #expect(WordSelection.columns(at: 58, in: fila("abc"), cols: 60) == 3..<60)
        #expect(WordSelection.columns(at: 99, in: fila("abc"), cols: 10) == 3..<10)
        #expect(WordSelection.columns(at: 0, in: fila(""), cols: 0) == nil)
    }

    /// Un carácter ancho ocupa sus dos columnas; clicar en su segunda mitad elige lo mismo.
    @Test func caracteresAnchos() {
        let f = fila("ab 東京x cd")                    // a b · 東東 京京 x · c d → columnas 0 1 2 3-4 5-6 7 8 9 10
        #expect(WordSelection.columns(at: 4, in: f, cols: 12) == 3..<8)
        #expect(WordSelection.columns(at: 6, in: f, cols: 12) == 3..<8)
        #expect(WordSelection.columns(at: 9, in: f, cols: 12) == 9..<11)
    }

    /// Clic, doble y triple seguidos; luego vuelve a 1. Lejos en el tiempo o en otra celda, empieza de nuevo.
    @Test func cuentaDeClics() {
        var c = ClickCounter()
        #expect(c.click(at: 10.0, row: 2, col: 5, interval: 0.5) == 1)
        #expect(c.click(at: 10.2, row: 2, col: 5, interval: 0.5) == 2)
        #expect(c.click(at: 10.4, row: 2, col: 6, interval: 0.5) == 3)
        #expect(c.click(at: 10.5, row: 2, col: 6, interval: 0.5) == 1)
        #expect(c.click(at: 11.5, row: 2, col: 6, interval: 0.5) == 1)
        #expect(c.click(at: 11.6, row: 3, col: 6, interval: 0.5) == 1)
        #expect(c.click(at: 11.7, row: 3, col: 9, interval: 0.5) == 1)
        #expect(c.click(at: 11.6, row: 3, col: 9, interval: 0.5) == 1)
    }
}
