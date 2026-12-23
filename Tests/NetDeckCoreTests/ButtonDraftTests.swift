import Foundation
@testable import NetDeckCore
import Testing

/// El editor de botones de las dos apps, sin su ventana.
@MainActor @Suite struct ButtonDraftTests {
    @MainActor final class App {
        var stored: ButtonFile
        var failure: String?
        var exists = true
        var group = "Core"
        let answers = Answers()

        init(_ text: String) { stored = ButtonFile(text: text) }

        var host: ButtonDraft.Host {
            .init(load: { ButtonFile(text: self.stored.render()) }, store: { file in
                if self.failure == nil { self.stored = file }
                return self.failure
            }, exists: { self.exists }, group: { self.group }, setGroup: { self.group = $0 }, ask: answers.ask)
        }
    }

    private static let text = """
    Core :: run :: Interfaces [F5] :: show ip interface brief
    Core :: type :: Ping :: ping {{ip}}
    Acceso :: pass :: AD :: Red
    """

    private func open(_ text: String = text, choosing: CommandButton? = nil) -> (ButtonDraft, App) {
        let app = App(text), draft = ButtonDraft()
        draft.load(app.host, choosing: choosing)
        return (draft, app)
    }

    @Test func conQueSeAbre() {
        let (draft, app) = open()
        #expect(draft.button?.name == "Interfaces" && !draft.dirty && draft.message.isEmpty)
        // desde un botón de la barra: el mismo, aunque al leer el archivo su id sea otro
        #expect(open(choosing: app.stored.buttons[2]).0.button?.name == "AD")
        app.exists = false
        draft.load(app.host)
        #expect(!draft.message.isEmpty)
        // sin archivo ni botones no se habla de ejemplos hasta que se ponen; una vez guardados, tampoco
        let (empty, other) = open("")
        other.exists = false
        empty.load(other.host)
        #expect(empty.message.isEmpty)
        empty.useSamples()
        #expect(!empty.message.isEmpty && empty.dirty)
        #expect(empty.save(other.host))
        empty.useSamples()
        #expect(empty.message.isEmpty)
    }

    @Test func botones() {
        let (draft, app) = open()
        draft.add(app.host)
        #expect(draft.file.buttons.map(\.name) == ["Interfaces", "Ping", L("Nuevo"), "AD"] && draft.button?.group == "Core")
        draft.add(in: "Acceso", app.host)
        #expect(draft.file.buttons.last?.group == "Acceso" && draft.selected == draft.file.buttons.last?.id && draft.dirty)
        draft.remove()
        #expect(draft.button?.name == "AD")
        draft.duplicate(draft.file.buttons[0].id)
        #expect(draft.button?.name == "Interfaces" + L(" (copia)"))
        draft.move(1)
        #expect(draft.file.buttons.map(\.name)[..<3] == ["Interfaces", "Ping", "Interfaces" + L(" (copia)")])
        // sin botones: el primero, en la categoría de la barra o en «General»
        let (empty, other) = open("")
        other.group = ""
        empty.add(other.host)
        #expect(empty.button?.group == "General" && empty.button?.mode == .run)
    }

    @Test func guardar() async {
        let (draft, app) = open()
        // un nombre o una categoría que romperían el archivo no se guardan
        for bad in ["", "a :: b"] {
            draft.edit(draft.file.buttons[0].id) { $0.name = bad }
            #expect(!draft.save(app.host) && draft.message.hasPrefix("✗") && app.stored.buttons[0].name == "Interfaces")
        }
        draft.edit(draft.file.buttons[0].id) { $0.name = "ping ::1" }       // (una IPv6 no rompe nada)
        #expect(draft.save(app.host) && ButtonFile(text: app.stored.render()).buttons[0].name == "ping ::1")
        draft.edit(draft.file.buttons[0].id) { $0.name = "Puertos" }
        app.failure = "sin permiso"
        #expect(!draft.save(app.host) && draft.message == "✗ sin permiso" && draft.dirty)
        #expect(await draft.leave(app.host) == false)           // (cancelar: se queda)
        app.failure = nil
        app.answers.next = [(0, "")]
        #expect(await draft.leave(app.host))
        #expect(app.stored.buttons[0].name == "Puertos" && !draft.dirty)
        // recargar con cambios pregunta antes de quitarlos
        draft.edit(draft.file.buttons[0].id) { $0.name = "Otro" }
        app.answers.next = [(1, "")]
        draft.reload(app.host)
        await app.answers.settle { !draft.dirty }
        #expect(draft.file.buttons[0].name == "Puertos")
    }

    @Test func categorias() async {
        let (draft, app) = open()
        app.answers.next = [(0, " Backbone ")]
        draft.addGroup(app.host)
        await app.answers.settle { draft.file.groups.count == 3 }
        #expect(draft.file.groups == ["Core", "Acceso", "Backbone"] && draft.button?.group == "Backbone")
        // renombrar la que enseña la barra la sigue enseñando
        app.answers.next = [(0, "Troncal")]
        await app.answers.settle { false }
        draft.renameGroup("Core", app.host)
        await app.answers.settle { app.group == "Troncal" }
        #expect(draft.file.groups.first == "Troncal" && app.group == "Troncal")
        // un nombre que rompería el archivo, no
        app.answers.next = [(0, "a::b")]
        await app.answers.settle { false }
        draft.renameGroup("Acceso", app.host)
        await app.answers.settle { !draft.message.isEmpty }
        #expect(draft.file.groups.contains("Acceso") && !draft.message.isEmpty)
        // con otra que ya existe: se pregunta si juntarlas
        app.answers.next = [(0, "Troncal"), (0, "")]
        await app.answers.settle { false }
        draft.renameGroup("Acceso", app.host)
        await app.answers.settle { !draft.file.groups.contains("Acceso") }
        #expect(draft.file.buttons.filter { $0.group == "Troncal" }.count == 3)
        // soltar una categoría sobre otra: se pone en su puesto
        var three = ButtonFile(text: "A :: run :: a :: a\nB :: run :: b :: b\nC :: run :: c :: c")
        three.moveGroup("A", onto: "C")
        #expect(three.groups == ["B", "C", "A"])
        three.moveGroup("A", onto: "B")
        #expect(three.groups == ["A", "B", "C"])
        // borrar con sus botones, sólo confirmando
        await app.answers.settle { false }
        draft.removeGroup("Troncal", app.host)
        await app.answers.settle { false }
        #expect(draft.file.groups == ["Troncal", "Backbone"])
        draft.removeGroup("Troncal", movingTo: "Backbone", app.host)
        #expect(draft.file.groups == ["Backbone"] && draft.file.buttons.count == 4)
    }

    @Test func importarYExportar() async throws {
        let (draft, app) = open()
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("botones-\(UUID())")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let url = dir.appendingPathComponent("otro.txt")
        try "Core :: run :: Interfaces [F5] :: show ip interface brief\nCore :: run :: Rutas :: show ip route\n"
            .write(to: url, atomically: true, encoding: .utf8)
        // añadir: el repetido no entra
        app.answers.next = [(0, "")]
        draft.importFile(url, app.host)
        await app.answers.settle { draft.file.buttons.count == 4 }
        #expect(draft.file.buttons.count == 4 && draft.dirty && app.stored.buttons.count == 3)
        // sustituir
        app.answers.next = [(1, "")]
        await app.answers.settle { false }
        draft.importFile(url, app.host)
        await app.answers.settle { draft.file.buttons.count == 2 }
        #expect(draft.file.buttons.map(\.name) == ["Interfaces", "Rutas"] && app.answers.asked.last?.destructive == 1)
        // un archivo sin botones no toca nada
        try "hola\n".write(to: url, atomically: true, encoding: .utf8)
        draft.importFile(url, app.host)
        #expect(draft.message.hasPrefix("✗") && draft.file.buttons.count == 2)
        // exportar: la contraseña escrita en un botón no va
        draft.add(app.host)
        let secret = UUID().uuidString
        draft.edit(try #require(draft.selected)) { ($0.mode, $0.command) = (.clave, secret) }
        let out = dir.appendingPathComponent("botones.txt")
        draft.exportFile(to: out)
        #expect(try !String(contentsOf: out, encoding: .utf8).contains(secret))
    }

    @Test func laContrasenaAlLlavero() throws {
        let (draft, _) = open("Core :: clave :: AD :: escrita")
        let id = try #require(draft.selected)
        // aunque mientras tanto se haya elegido otro botón
        draft.selected = nil
        draft.use(.named("Red"), in: id, "guardada")
        #expect(draft.file.buttons[0].mode == .pass && draft.file.buttons[0].command == "Red")
        #expect(draft.message.hasPrefix("guardada · "))
    }

    @Test func elFormulario() {
        var b = CommandButton(group: "Core", mode: .clave, name: "AD", command: "escrita")
        #expect(CommandButton.modeOptions.map(\.value) == [.run, .type, .pass, .login, .session] && b.formMode == .pass)
        b.formMode = .pass                          // (ya lo es: lo escrito no se pierde)
        #expect(b.command == "escrita" && b.mode == .clave)
        b.formMode = .run                           // (al pasar a otro modo no queda a la vista)
        #expect(b.command.isEmpty && b.mode == .run)
        b.formMode = .pass
        b.origin = .clave
        b.written = "una\r\ndos"
        #expect(b.command == "unados" && b.mode == .clave)
        b.origin = .pass
        #expect(b.command.isEmpty)

        b = CommandButton(group: "Core", mode: .login, name: "Entrar", command: "")
        b.loginUser = "tu.usuario"
        b.credential = "Red"
        #expect(b.command == "tu.usuario / Red" && b.loginUser == "tu.usuario" && b.credential == "Red")
        b.loginUser = "otro"
        #expect(b.command == "otro / Red")
        // lo que no es del Llavero no se enseña
        b = CommandButton(group: "Core", mode: .pass, name: "AD", command: "a-la-vista")
        #expect(b.credentialOptions(["Red"], known: false).map(\.label).contains("a-la-vista") == false)
        #expect(b.credentialOptions(["Red"], known: false).map(\.value) == ["", "Red", "a-la-vista"])

        // una tecla escrita a mano no se pierde
        b.hotkey = "S-M-F5"
        #expect(b.hotkeyOptions.contains { $0.value == "S-M-F5" } && b.hotkeyOptions.count == 1 + 12 * 4 + 1)
        b.hotkeyText = ""
        #expect(b.hotkey == nil && b.hotkeyOptions.count == 1 + 12 * 4)
    }
}
