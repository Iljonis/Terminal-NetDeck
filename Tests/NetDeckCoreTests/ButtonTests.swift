import Foundation
import Testing
@testable import NetDeckCore

@Suite struct ButtonTests {
    static let text = """
        # mis botones
        #  Formato: Grupo :: modo :: Nombre :: comando

        Juniper   :: type :: Match            :: show conf | display set | match
        Juniper   :: run  :: RX ópticos [F5]  :: show int diagnostics optics ;; show chassis alarms
        Huawei    :: run  :: Int desc [S-F6]  :: dis int desc | e {{filtro=down}} {{interfaz}} {{filtro}}
        Huawei    :: pass :: AD               :: AD ES
        Mal       :: nada :: x                :: y
        Huawei    :: run  :: Otra [F5]        :: display version
        sin formato
        """

    /// «clave»: la contraseña va en el propio botón; se lee y se guarda tal cual, pero nunca se exporta.
    @Test func claveEscritaEnElBoton() {
        let f = ButtonFile(text: "Accesos :: clave :: VM BB :: s3cr€t :: x\nAccesos :: pass :: AD :: AD ES\n")
        #expect(f.problems.isEmpty)
        #expect(f.buttons.map(\.mode) == [.clave, .pass])
        #expect(f.buttons[0].command == "s3cr€t :: x")
        #expect(f.buttons.allSatisfy { $0.mode.isPassword })
        #expect(ButtonFile(text: f.render()).buttons == f.buttons)
        let out = f.withoutSecrets
        #expect(out.buttons[0].command.isEmpty && out.buttons[1].command == "AD ES")
        #expect(!out.render().contains("s3cr"))
        #expect(ButtonFile(text: out.render()).buttons.map(\.mode) == [.clave, .pass])
    }

    /// Los espacios de la contraseña escrita en el botón son suyos: se guardan y se leen tal cual.
    @Test func claveConEspaciosIdaYVuelta() throws {
        var f = ButtonFile()
        f.buttons = [CommandButton(group: "Accesos", mode: .clave, name: "VM BB", command: " a b ", hotkey: "F7"),
                     CommandButton(group: "Accesos", mode: .run, name: "Versión", command: "show version")]
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: dir) }
        let url = dir.appendingPathComponent("botones.txt")
        try f.save(to: url)
        let back = try ButtonFile(contentsOf: url)
        #expect(back.problems.isEmpty)
        #expect(back.buttons.map(\.command) == [" a b ", "show version"])
        #expect(back.buttons == f.buttons)
    }

    /// Repetidos en su categoría: iguales (se pueden quitar) y con el mismo nombre (sólo se avisa).
    @Test func repetidosEnSuCategoria() {
        var f = ButtonFile()
        f.buttons = [
            CommandButton(group: "Cisco", mode: .run, name: "Versión", command: "show version"),
            CommandButton(group: "Cisco", mode: .run, name: "Versión", command: "show version"),          // igual
            CommandButton(group: "Cisco", mode: .run, name: "versión ", command: "show version detail"),  // mismo nombre
            CommandButton(group: "Juniper", mode: .run, name: "Versión", command: "show version"),        // otra categoría: no
            CommandButton(group: "Cisco", mode: .type, name: "Versión", command: "show version"),         // otro modo: nombre
            CommandButton(group: "Cisco", mode: .run, name: "Interfaces", command: "show ip int brief"),
        ]
        let ids = f.buttons.map(\.id)
        let r = f.repeats
        #expect(r.count == 2)
        #expect(r.first { $0.kind == .identical } == ButtonFile.Repeat(kind: .identical, first: ids[0], others: [ids[1]]))
        #expect(r.first { $0.kind == .sameName } == ButtonFile.Repeat(kind: .sameName, first: ids[0], others: [ids[2], ids[4]]))
        #expect(f.repeatedIDs == [ids[1], ids[2], ids[4]])
        #expect(f.repeatsSummary?.contains("«Versión» (Cisco)") == true)
        // al editar o crear desde la interfaz
        #expect(f.repeatKind(of: CommandButton(group: "Cisco", mode: .run, name: "Interfaces", command: "show ip int brief")) == .identical)
        #expect(f.repeatKind(of: f.buttons[5], editing: ids[5]) == nil)                  // él mismo no cuenta
        #expect(f.repeatKind(of: CommandButton(group: "Cisco", mode: .run, name: "INTERFACES", command: "x")) == .sameName)
        #expect(f.repeatKind(of: CommandButton(group: "Huawei", mode: .run, name: "Interfaces", command: "x")) == nil)
        // quitar sólo quita los iguales y deja el primero
        #expect(f.removeIdenticalRepeats() == 1)
        #expect(f.buttons.map(\.id) == [ids[0], ids[2], ids[3], ids[4], ids[5]])
        #expect(f.repeats.map(\.kind) == [.sameName])
        #expect(f.removeIdenticalRepeats() == 0)
        #expect(ButtonFile(text: "Cisco :: run :: A :: x\n").repeatsSummary == nil)
    }

    @Test func leeComoNetDeck() {
        let f = ButtonFile(text: Self.text)
        #expect(f.header == ["# mis botones", "#  Formato: Grupo :: modo :: Nombre :: comando"])
        #expect(f.buttons.map(\.name) == ["Match", "RX ópticos", "Int desc", "AD", "Otra"])
        #expect(f.groups == ["Juniper", "Huawei"])
        #expect(f.buttons[0].command == "show conf | display set | match")
        #expect(f.buttons[1].lines == ["show int diagnostics optics", "show chassis alarms"])
        #expect(f.button(forKey: "F5")?.name == "RX ópticos")
        #expect(f.buttons[4].hotkey == nil)                    // la F5 ya era de otro
        #expect(f.problems.count == 3)
    }

    @Test func huecos() {
        let b = ButtonFile(text: Self.text).buttons[2]
        #expect(b.holes.map(\.name) == ["filtro", "interfaz"])
        #expect(b.holes.first?.value == "down")
        #expect(b.filled(["interfaz": "GE0/0/1"]) == "dis int desc | e down GE0/0/1 down")
        // (un valor con salto de línea no manda una segunda orden)
        #expect(b.filled(["interfaz": "GE0/0/1\r\nreload\n"]) == "dis int desc | e down GE0/0/1 reload down")
    }

    @Test func escribirYLeer() {
        let f = ButtonFile(text: Self.text)
        let again = ButtonFile(text: f.render())
        #expect(again.buttons == f.buttons)
        #expect(again.header == f.header)
    }

    static let tres = ButtonFile(text: """
        A :: run :: a1 :: x
        B :: run :: b1 :: y
        A :: run :: a2 :: z
        C :: type :: c1 [F2] :: w
        """)

    @Test func categoriasEnBloques() {
        var f = Self.tres
        f.compactGroups()
        #expect(f.buttons.map(\.name) == ["a1", "a2", "b1", "c1"])
        let r1 = f.addGroup("D")
        #expect(r1 != nil)
        let r11 = f.addGroup("A")
        #expect(r11 == nil)                         // ya está
        let r12 = f.addGroup("x :: y")
        #expect(r12 == nil)                    // rompería el formato
        #expect(f.groups == ["A", "B", "C", "D"])
    }

    @Test func renombrarYJuntar() {
        var f = Self.tres
        let r2 = f.renameGroup("B", to: "Cisco")
        #expect(r2)
        #expect(f.groups == ["A", "Cisco", "C"])
        let r13 = f.renameGroup("C", to: "A")
        #expect(r13)                    // se junta con A
        #expect(f.groups == ["A", "Cisco"])
        #expect(f.buttons.map(\.name) == ["a1", "a2", "c1", "b1"])
        let r3 = f.renameGroup("A", to: "")
        #expect(!r3)
        #expect(ButtonFile(text: f.render()).buttons == f.buttons)
    }

    @Test func borrarOMoverCategoria() {
        var f = Self.tres
        f.removeGroup("A", movingTo: "C")
        #expect(f.groups == ["B", "C"])
        #expect(f.buttons.map(\.name) == ["b1", "c1", "a1", "a2"])
        f.removeGroup("C")
        #expect(f.buttons.map(\.name) == ["b1"])
    }

    @Test func ordenarCategorias() {
        var f = Self.tres
        let r4 = f.moveGroup("C", by: -1)
        #expect(r4)
        #expect(f.groups == ["A", "C", "B"])
        #expect(f.buttons.map(\.name) == ["a1", "a2", "c1", "b1"])
        let r5 = f.moveGroup("A", by: -1)
        #expect(!r5)
        let r6 = f.moveGroup("A", by: 1)
        #expect(r6)
        #expect(f.groups == ["C", "A", "B"])
    }

    @Test func botonesDentroYEntreCategorias() {
        var f = Self.tres
        let a2 = f.buttons[2].id
        let r14 = f.moveButton(a2, by: -1)
        #expect(r14)                       // salta el de B
        #expect(f.buttons.map(\.name) == ["a2", "a1", "b1", "c1"])
        let r15 = f.moveButton(a2, by: -1)
        #expect(!r15)                      // ya es el primero de A
        let r7 = f.moveButton(a2, toGroup: "C")
        #expect(r7)
        #expect(f.buttons.last?.name == "a2" && f.buttons.last?.group == "C")
        let c1 = f.buttons.first { $0.name == "c1" }!.id
        let copy = f.duplicateButton(c1)
        let i = f.buttons.firstIndex { $0.id == c1 }!
        #expect(f.buttons[i + 1].id == copy)
        #expect(f.buttons[i + 1].name == "c1 2" && f.buttons[i + 1].hotkey == nil && f.buttons[i + 1].command == "w")
    }

    @Test func arrastrarSobreOtroBoton() {
        var f = Self.tres
        f.compactGroups()                                  // a1 a2 b1 c1
        let ids = Dictionary(uniqueKeysWithValues: f.buttons.map { ($0.name, $0.id) })
        let r1 = f.moveButton(ids["a1"]!, onto: ids["a2"]!)
        #expect(r1)                                        // de antes: queda detrás
        #expect(f.buttons.map(\.name) == ["a2", "a1", "b1", "c1"])
        let r2 = f.moveButton(ids["c1"]!, onto: ids["b1"]!)
        #expect(r2)                                        // de después: delante, y pasa a B (con su tecla)
        #expect(f.buttons.map(\.name) == ["a2", "a1", "c1", "b1"])
        #expect(f.buttons[2].group == "B" && f.buttons[2].hotkey == "F2")
        #expect(f.groups == ["A", "B"])
        let r3 = f.moveButton(ids["a1"]!, onto: ids["b1"]!)
        #expect(r3)                                        // cambia de categoría sin partir el bloque de B
        #expect(f.buttons.map(\.name) == ["a2", "c1", "b1", "a1"])
        #expect(f.buttons.map(\.group) == ["A", "B", "B", "B"])
        let r4 = f.moveButton(ids["a2"]!, onto: ids["a2"]!)
        #expect(!r4)
    }

    @Test func importarDeOtro() {
        var mio = ButtonFile(text: "A :: run :: a1 [F1] :: show version\nB :: run :: b1 :: ping 192.0.2.1\n")
        let suyo = ButtonFile(text: "A :: run :: a1 [F1] :: show version\nA :: type :: a2 [F1] :: show int\nC :: run :: c1 [F2] :: show clock\n")
        let r = mio.merge(suyo)
        #expect(r.added == 2 && r.repeated == 1)
        #expect(mio.buttons.map(\.name) == ["a1", "a2", "b1", "c1"])   // cada uno al final de su categoría
        #expect(mio.buttons[1].hotkey == nil)                           // la F1 ya era mía
        #expect(mio.buttons[3].hotkey == "F2")
        #expect(mio.merge(suyo).added == 0)                             // importarlo dos veces no duplica
    }

    @Test func teclasDeFuncion() {
        func k(_ s: String) -> String? { FunctionKey.name(Array(s.utf8)) }
        #expect(k("\u{1b}OP") == "F1")
        #expect(k("\u{1b}[15~") == "F5")
        #expect(k("\u{1b}[17;2~") == "S-F6")
        #expect(k("\u{1b}[1;5Q") == "C-F2")
        #expect(k("\u{1b}[24;3~") == "M-F12")
        #expect(k("\u{1b}[A") == nil)
    }

    /// Las sugerencias de un hueco (las comparten el Mac y Windows): lo copiado sólo si encaja, lo de la pantalla con lo
    /// más reciente primero y lo usado otras veces, sin repetir.
    @Test func sugerenciasDeLosHuecos() {
        let pantalla = "core-01#show ip int brief\nGi0/0/1   192.0.2.1   up\nGi0/0/2   198.51.100.7   up\n"
        let ips = ButtonHoles.suggestions(for: "peer", clipboard: "203.0.113.9", screen: pantalla, remembered: ["192.0.2.1"])
        #expect(ips == ["203.0.113.9", "198.51.100.7", "192.0.2.1"])
        #expect(ButtonHoles.suggestions(for: "peer", clipboard: "203.0.113.9\r\nreload", screen: "", remembered: []) == [])
        let ints = ButtonHoles.suggestions(for: "interfaz", clipboard: "hola", screen: pantalla, remembered: [])
        #expect(ints == ["Gi0/0/2", "Gi0/0/1"])
        // (un nombre con «vlan»: no se busca nada en la pantalla, sólo lo copiado y lo de otras veces)
        #expect(ButtonHoles.suggestions(for: "vlan", clipboard: "100", screen: pantalla, remembered: ["200"]) == ["100", "200"])
        let suite = "netdeck-huecos-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        for v in ["a", "b", "a"] { ButtonHoles.remember("Peer", v, defaults: defaults) }
        #expect(ButtonHoles.remembered("peer", defaults: defaults) == ["a", "b"])
    }
}
