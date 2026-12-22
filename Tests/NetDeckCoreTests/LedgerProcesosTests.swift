import Foundation
import Testing
@testable import NetDeckCore

extension CredentialLedger {
    /// `reserveProbe` sin el token, para lo que no confirma ni cancela esa reserva.
    func beginProbe(_ ref: CredentialRef) -> Probe { reserveProbe(ref).result }
}

@Suite struct LedgerProcesosTests {
    @Test func unaAutenticacionVivaNoCaducaConElPlazoDeLaInterfaz() throws {
        let clock = Clock(), storage = MemoryLedgerStorage(), ref = CredentialRef.named("AD")
        let first = CredentialLedger(storage: storage, now: { clock.now }, processID: 111, processAlive: { _ in true })
        let second = CredentialLedger(storage: storage, now: { clock.now }, processID: 222, processAlive: { _ in true })
        let token = try #require(first.reserveProbe(ref).token)
        for delay in [8.1, 90.0, 119.0] {                    // (hasta el tope de `reservationLimit`)
            clock.now = Date(timeIntervalSince1970: delay)
            #expect(second.beginProbe(ref) == .wait)
        }
        first.confirm(ref, reservation: token)
        #expect(second.beginProbe(ref) == .go)
    }

    /// Un login anidado cuyo final no se reconoce (un «# @prompt» propio) no deja la contraseña pendiente horas en las
    /// demás pestañas mientras la app sigue abierta; su resultado tardío tampoco pisa la reserva siguiente.
    @Test func unaReservaPropiaCaducaAlTopeAunqueSuPropietarioSigaVivo() throws {
        let clock = Clock(), storage = MemoryLedgerStorage(), ref = CredentialRef.named("AD")
        let first = CredentialLedger(storage: storage, now: { clock.now }, processID: 111, processAlive: { _ in true })
        let second = CredentialLedger(storage: storage, now: { clock.now }, processID: 222, processAlive: { _ in true })
        let old = try #require(first.reserveProbe(ref).token)
        clock.now = Date(timeIntervalSince1970: 119)
        #expect(second.beginProbe(ref) == .wait)
        clock.now = Date(timeIntervalSince1970: 121)
        let fresh = try #require(second.reserveProbe(ref).token)
        first.markFailed(ref, reservation: old)
        first.confirm(ref, reservation: old)
        if case .probing(_, let owner, let token) = second.state(of: ref) { #expect(owner == 222 && token == fresh) }
        else { Issue.record("la respuesta de la reserva caducada pisó la nueva") }
    }

    @Test func unProcesoMuertoLiberaLaReservaSinEsperarUnReloj() {
        let storage = MemoryLedgerStorage(), ref = CredentialRef.named("AD")
        let first = CredentialLedger(storage: storage, processID: 111, processAlive: { _ in true })
        #expect(first.beginProbe(ref) == .go)
        let second = CredentialLedger(storage: storage, processID: 222, processAlive: { $0 == 222 })
        #expect(second.beginProbe(ref) == .go)
        #expect(second.beginProbe(ref) == .wait)
        second.markFailed(ref)
        #expect(first.isBlocked(ref))
    }

    /// Las marcas «probando» de la versión anterior no llevan PID (owner 0): caducan a los `probeWindow` s, como
    /// entonces. Sin plazo, una que quedara al actualizar dejaba «otra autenticación sigue pendiente» para siempre.
    @Test func unaMarcaAntiguaSinPropietarioCaducaComoAntes() {
        let clock = Clock(), storage = MemoryLedgerStorage(), ref = CredentialRef.named("AD")
        storage.write(ref, .probing(since: Date(timeIntervalSince1970: 0), owner: 0))
        let ledger = CredentialLedger(storage: storage, now: { clock.now }, processAlive: { _ in false })
        clock.now = Date(timeIntervalSince1970: 7)
        #expect(ledger.beginProbe(ref) == .wait)              // (aún podría estar entrando)
        clock.now = Date(timeIntervalSince1970: 8.5)
        #expect(ledger.beginProbe(ref) == .go)
    }

    /// Lo mismo leída del disco tal como la escribía la versión anterior («probando\t<hora>», sin PID ni reserva).
    @Test func laMarcaDelFormatoAnteriorSeLeeSinPropietario() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let ref = CredentialRef.named("AD"), storage = DirectoryLedgerStorage(dir)
        storage.write(ref, .probing(since: Date(timeIntervalSince1970: 0), owner: 0))
        let file = try #require(FileManager.default.contentsOfDirectory(atPath: dir.path).first { !$0.hasPrefix(".") })
        try "probando\t0.0".write(to: dir.appendingPathComponent(file), atomically: true, encoding: .utf8)
        #expect(storage.read(ref) == .probing(since: Date(timeIntervalSince1970: 0), owner: 0, reservation: nil))
        #expect(CredentialLedger(storage: storage, now: { Date(timeIntervalSince1970: 9) }).beginProbe(ref) == .go)
    }

    @Test func unaCancelacionAntiguaNoLiberaLaReservaNueva() throws {
        let ledger = CredentialLedger(), ref = CredentialRef.named("AD")
        let old = try #require(ledger.reserveProbe(ref).token)
        ledger.reset(ref)                                     // (se cambia la contraseña / elección explícita)
        let fresh = try #require(ledger.reserveProbe(ref).token)
        ledger.release(ref, reservation: old)
        #expect(ledger.beginProbe(ref) == .wait)
        ledger.release(ref, reservation: fresh)
        #expect(ledger.state(of: ref) == nil)
    }

    @Test func unaRespuestaAntiguaNoResuelveLaReservaNueva() throws {
        for failed in [false, true] {
            let ledger = CredentialLedger(), ref = CredentialRef.named("AD")
            let old = try #require(ledger.reserveProbe(ref).token)
            ledger.reset(ref)
            let fresh = try #require(ledger.reserveProbe(ref).token)
            if failed { ledger.markFailed(ref, reservation: old) }
            else { ledger.confirm(ref, reservation: old) }
            #expect(ledger.beginProbe(ref) == .wait)
            ledger.confirm(ref, reservation: fresh)
            #expect(ledger.beginProbe(ref) == .go)
        }
    }

    @Test func unLoginInicialNoResuelveLaReservaDeUnEquipo() throws {
        let ledger = CredentialLedger(), ref = CredentialRef.named("AD")
        let token = try #require(ledger.reserveProbe(ref).token)
        ledger.confirmDirect(ref)
        #expect(ledger.beginProbe(ref) == .wait)
        ledger.markFailed(ref, reservation: token)
        ledger.confirmDirect(ref)
        #expect(ledger.isBlocked(ref))
    }

    /// La hora del último «restablecer» se comparte en disco con el askpass (otro proceso) y sobrevive a una reserva
    /// nueva: el rechazo tardío de un intento de antes no bloquea la recién guardada; el de uno de después, sí.
    @Test func unRechazoDeAntesDeRestablecerNoBloqueaLaNueva() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let ref = CredentialRef.named("AD")
        let app = CredentialLedger(storage: DirectoryLedgerStorage(dir), now: { Date(timeIntervalSince1970: 1000) })
        let askpass = CredentialLedger(storage: DirectoryLedgerStorage(dir), now: { Date(timeIntervalSince1970: 1010) })
        app.markFailed(ref)
        app.reset(ref)                                        // (guardada otra vez en Ajustes o en otra pestaña)
        #expect(app.beginProbe(ref) == .go)
        #expect(askpass.wasReset(ref, after: Date(timeIntervalSince1970: 995)))
        #expect(askpass.beginProbe(ref) == .wait && !askpass.isBlocked(ref))
        #expect(!askpass.wasReset(ref, after: Date(timeIntervalSince1970: 1005)))
        askpass.markFailed(ref)
        #expect(app.isBlocked(ref))
        // (al lado de la marca, sólo la hora: ningún secreto ni nombre)
        let files = try FileManager.default.contentsOfDirectory(atPath: dir.path).filter { $0.hasSuffix(".restablecida") }
        #expect(files.count == 1)
        let text = try String(contentsOf: dir.appendingPathComponent(files[0]), encoding: .utf8)
        #expect(TimeInterval(text) == 1000)
    }

    @Test func elPropietarioSeComparteEntreProcesosEnDisco() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let ref = CredentialRef.named("AD")
        let first = CredentialLedger(storage: DirectoryLedgerStorage(dir), processID: 111, processAlive: { _ in true })
        let second = CredentialLedger(storage: DirectoryLedgerStorage(dir), processID: 222, processAlive: { _ in true })
        #expect(first.beginProbe(ref) == .go)
        #expect(second.beginProbe(ref) == .wait)
        if case .probing(_, let owner, _) = second.state(of: ref) { #expect(owner == 111) }
        else { Issue.record("No se conservó el propietario de la reserva") }
        first.release(ref)
        #expect(second.beginProbe(ref) == .go)
    }
}

/// El botón «Desbloquear» de la barra de estado: qué contraseñas enseña y cuándo deja de enseñarlas.
@Suite struct DesbloquearTests {
    @Test func sóloSalenLasBloqueadasYSeVanAlDesbloquearlas() {
        let ad = CredentialRef.named("AD"), otra = CredentialRef.named("Red principal")
        let ledger = CredentialLedger()
        ledger.markFailed(ad)
        ledger.confirmDirect(otra)
        #expect(ledger.blocked(among: [ad, otra]) == [ad])
        ledger.reset(ad)
        #expect(ledger.blocked(among: [ad, otra]).isEmpty)
    }

    @Test func sinPulsarNadaSeVaAlAcabarLos15Minutos() {
        final class Reloj: @unchecked Sendable { var now = Date(timeIntervalSince1970: 0) }
        let reloj = Reloj(), ad = CredentialRef.named("AD")
        let ledger = CredentialLedger(now: { reloj.now })
        ledger.markFailed(ad)
        reloj.now = Date(timeIntervalSince1970: 14 * 60)
        #expect(ledger.blocked(among: [ad]) == [ad])
        reloj.now = Date(timeIntervalSince1970: 16 * 60)
        #expect(ledger.blocked(among: [ad]).isEmpty)
    }
}

/// «¿Guardar la que has escrito?» sólo en el login del propio equipo de la pestaña, nunca en un salto desde él.
@Suite struct OfertaGuardarTests {
    private func candidata(_ cuenta: String?) -> TypedPassword.Candidate {
        .init(secret: "ejemplo", account: cuenta, row: 0, at: Date())
    }

    @Test func elLoginDeLaSesiónSí() {
        #expect(candidata("tu.usuario@bastion").isLogin(of: Endpoint(user: "tu.usuario", host: "bastion")))
        #expect(candidata("tu.usuario@BASTION").isLogin(of: Endpoint(user: "tu.usuario", host: "bastion")))
        #expect(candidata("tu.usuario@bastion").isLogin(of: Endpoint(user: nil, host: "bastion")))
    }

    @Test func unSshLanzadoDesdeLaSesiónNo() {
        let bastion = Endpoint(user: "tu.usuario", host: "bastion")
        #expect(!candidata("tu.usuario@core-01").isLogin(of: bastion))
        #expect(!candidata("admin@192.0.2.11").isLogin(of: bastion))
        #expect(!candidata("admin@bastion").isLogin(of: bastion))
        #expect(!candidata("Tu.Usuario@bastion").isLogin(of: bastion))
        #expect(!candidata("tu.usuario@otro-bastion").isLogin(of: bastion))
        #expect(!candidata(nil).isLogin(of: bastion))
    }
}

/// Ha entrado hace poco: un rechazo no la bloquea (`CredentialLedger.confirmGrace`).
@Suite struct HaEntradoHacePocoTests {
    private final class Reloj: @unchecked Sendable { var now = Date(timeIntervalSince1970: 1000) }
    private let ad = CredentialRef.named("AD")

    @Test func valeCincoMinutosYElRechazoNoAlargaElPlazo() {
        let reloj = Reloj(), ledger = CredentialLedger(now: { reloj.now })
        #expect(!ledger.confirmedRecently(ad))
        ledger.confirmDirect(ad)
        #expect(ledger.reserveProbe(ad).result == .go)              // («probando» no borra cuándo entró)
        reloj.now = Date(timeIntervalSince1970: 1000 + 299)
        #expect(ledger.confirmedRecently(ad))
        ledger.release(ad)                                          // (lo que hace un rechazo dentro del plazo)
        reloj.now = Date(timeIntervalSince1970: 1000 + 301)
        #expect(!ledger.confirmedRecently(ad))
    }

    @Test func restablecerlaLoAnula() {
        let reloj = Reloj(), ledger = CredentialLedger(now: { reloj.now })
        ledger.confirmDirect(ad)
        ledger.reset(ad)
        #expect(!ledger.confirmedRecently(ad))
    }

    /// El askpass es otro proceso: lo que confirma tiene que verse en la app.
    @Test func seVeEntreProcesos() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        CredentialLedger(storage: DirectoryLedgerStorage(dir)).confirmDirect(ad)
        #expect(CredentialLedger(storage: DirectoryLedgerStorage(dir)).confirmedRecently(ad))
    }
}
