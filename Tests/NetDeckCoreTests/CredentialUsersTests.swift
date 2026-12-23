import Foundation
import Testing
@testable import NetDeckCore

@Suite struct CredentialUsersTests {
    @Test func laPredeterminadaDeAntesConservaSuUsuario() {
        var users = CredentialUsers()
        users.migrate(defaultName: "Red", defaultUser: "tu.usuario")
        #expect(users.user(of: "Red") == "tu.usuario")
        #expect(users.defaultCredential(name: "Red") == DefaultCredential(name: "Red", user: "tu.usuario"))
    }

    @Test func migrarNoPisaLoQueYaTieneUsuario() {
        var users = CredentialUsers(["Red": "admin"])
        users.migrate(defaultName: "Red", defaultUser: "tu.usuario")
        #expect(users.user(of: "Red") == "admin")
    }

    /// Quien había vaciado «Usuario exacto» la tenía apagada: sigue apagada hasta que le ponga usuario.
    @Test func laPredeterminadaApagadaSigueApagada() {
        var users = CredentialUsers()
        users.migrate(defaultName: "Red", defaultUser: "")
        #expect(users.user(of: "Red") == nil)
        #expect(users.defaultCredential(name: "Red") == nil)
        users.set("tu.usuario", for: "Red")
        #expect(users.defaultCredential(name: "Red")?.user == "tu.usuario")
    }

    /// Vaciar el usuario la apaga: no vuelve al del Mac.
    @Test func vaciarElUsuarioLaApaga() {
        var users = CredentialUsers(["Red": "admin"])
        users.set("  ", for: "Red")
        #expect(users.defaultCredential(name: "Red", systemUser: "yo") == nil)
        #expect(users.user(of: "Red") == nil)
    }

    @Test func hacerlaPredeterminadaAnotaElUsuarioDelMac() {
        var users = CredentialUsers()
        users.adopt("Red", systemUser: "yo")
        #expect(users.byName == ["Red": "yo"])
        users.adopt("Red", systemUser: "otro")                   // (no pisa lo anotado)
        #expect(users.byName == ["Red": "yo"])
        users.adopt("", systemUser: "yo")
        #expect(users.byName.count == 1)
    }

    @Test func cargarMigraUnaSolaVez() throws {
        let nombre = "CredentialUsersTests.\(UUID().uuidString)"
        let d = try #require(UserDefaults(suiteName: nombre))
        defer { d.removePersistentDomain(forName: nombre) }
        d.set("Red", forKey: "defaultCredentialName")
        d.set("tu.usuario", forKey: "defaultCredentialUser")
        #expect(CredentialUsers.load(from: d, systemUser: "yo").byName == ["Red": "tu.usuario"])
        d.set("otro", forKey: "defaultCredentialUser")           // (ya migrada: lo viejo no vuelve a mandar)
        #expect(CredentialUsers.load(from: d, systemUser: "yo").byName == ["Red": "tu.usuario"])
    }

    @Test func cargarEnUnaInstalacionNuevaNoInventaNada() throws {
        let nombre = "CredentialUsersTests.\(UUID().uuidString)"
        let d = try #require(UserDefaults(suiteName: nombre))
        defer { d.removePersistentDomain(forName: nombre) }
        #expect(CredentialUsers.load(from: d, systemUser: "yo").byName.isEmpty)
    }

    @Test func cargarConLaPredeterminadaSinUsuarioLaDejaApagada() throws {
        let nombre = "CredentialUsersTests.\(UUID().uuidString)"
        let d = try #require(UserDefaults(suiteName: nombre))
        defer { d.removePersistentDomain(forName: nombre) }
        d.set("Red", forKey: "defaultCredentialName")
        d.set("", forKey: "defaultCredentialUser")
        let users = CredentialUsers.load(from: d, systemUser: "yo")
        #expect(users.defaultCredential(name: "Red", systemUser: "yo") == nil)
    }

    @Test func sinUsuarioGuardadoLaPredeterminadaUsaElTuyo() {
        #expect(CredentialUsers().defaultCredential(name: "Red", systemUser: "yo") == DefaultCredential(name: "Red", user: "yo"))
        #expect(CredentialUsers().defaultCredential(name: "") == nil)
    }

    @Test func alElegirlaSoloSeRellenaUnUsuarioVacio() {
        let users = CredentialUsers(["Red": "tu.usuario"])
        #expect(users.prefill(for: "Red", current: "") == "tu.usuario")
        #expect(users.prefill(for: "Red", current: "  ") == "tu.usuario")
        #expect(users.prefill(for: "Red", current: "admin") == nil)     // (la misma contraseña, con otro usuario)
        #expect(users.prefill(for: "Otra", current: "") == nil)
        #expect(users.prefill(for: "-", current: "") == nil)
    }

    @Test func renombrarYBorrarSeLlevanElUsuario() {
        var users = CredentialUsers(["Red": "tu.usuario"])
        users.rename("Red", to: "CPD")
        #expect(users.byName == ["CPD": "tu.usuario"])
        users.remove("CPD")
        #expect(users.byName.isEmpty)
    }

    @Test func alGuardarElUsuarioSigueAlNombre() {
        var users = CredentialUsers(["Red": ""])
        users.saved(user: "", original: "", from: "Red", to: "CPD")
        #expect(users.byName == ["CPD": ""])                     // (apagada sigue apagada)
        users.saved(user: "admin", original: "", from: "CPD", to: "CPD")
        #expect(users.user(of: "CPD") == "admin")
        users.saved(user: "tu.usuario", original: "", from: nil, to: "Red")
        #expect(users.user(of: "Red") == "tu.usuario")
    }

    @Test func unaCredencialNuevaPideElUsuario() {
        let target = CredentialRef.named("Red")
        #expect(CredentialValidation.formState(original: nil, target: target, password: "a", repeated: "a", user: " ")
                == .missing(L("Para guardar, escribe el usuario.")))
        #expect(CredentialValidation.formState(original: nil, target: target, password: "a", repeated: "a", user: "tu.usuario")
                == .ready)
    }

    @Test func cambiarSoloElUsuarioSePuedeGuardar() {
        let ref = CredentialRef.named("Red")
        #expect(CredentialValidation.formState(original: ref, target: ref, password: "", repeated: "", user: "a", originalUser: "a")
                == .unchanged)
        #expect(CredentialValidation.formState(original: ref, target: ref, password: "", repeated: "", user: "b", originalUser: "a")
                == .ready)
        // (una de antes, sin usuario: se puede cambiar su contraseña sin ponérselo)
        #expect(CredentialValidation.formState(original: ref, target: ref, password: "x", repeated: "x", user: "")
                == .ready)
    }
}
