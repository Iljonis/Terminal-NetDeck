import Foundation

/// Una contraseña guardada con la que entran varias sesiones: la comparten a propósito («AD», la del grupo) o coinciden en
/// «usuario@equipo», que no distingue el puerto ni los saltos. Cambiarla desde una nunca se la cambia a las demás sin
/// preguntar, y la que no coincide puede quedarse con la suya. La misma regla en la pestaña (`Askpass`), en FTP, en Sesiones y en
/// la que se teclea (`CredentialCenter.form`).
struct SharedPassword {
    let ref: CredentialRef
    /// Las demás que entran con ella (`SessionManager.others`), como se ven.
    let others: [String]

    private var names: String { CredentialUsage.some(others) }
    var question: String { L("«\(ref.account)» también es la de \(names): ¿cambiarla en todas?") }
    func question(orOnlyIn session: String) -> String {
        L("«\(ref.account)» también es la de \(names): ¿cambiarla en todas? (No: sólo en «\(session)»)")
    }
    /// Antes de cambiarla en el formulario de una sesión.
    var warning: String { L("«\(ref.account)» también es la de \(names): se cambia en todas. Para que ésta tenga la suya, usa «Nueva…».") }

    /// ¿Puede tener la suya? Las de un ssh_config ajeno no: sólo se escribe en el archivo de la app.
    static func canOwn(_ session: String, in file: URL) -> Bool {
        (try? SessionFile(contentsOf: file))?.sessions.contains { $0.name == session } ?? false
    }

    /// `session` se queda con su propia contraseña («usuario@sesión», sin pisar ninguna) y la que compartía no se toca. O se
    /// guarda y se le asigna, o nada.
    func give(_ password: String, user: String, to session: String, store: CredentialStore, in url: URL) throws -> CredentialRef {
        let file = try SessionFile(contentsOf: url)
        // (mientras se preguntaba, otra pestaña de la misma sesión ha podido darle ya la suya: en ésa, si no la usa nadie más.
        // En otra cualquiera no: puede ser también de un botón, de una lista o de una sesión ajena)
        if let now = file.sessions.first(where: { $0.name == session }).flatMap(file.namedCredential), !now.fromGroup,
           now.name.hasPrefix("\(user)@\(session)") {
            let mine = CredentialRef.named(now.name), used = file.usage(ofNamed: now.name)
            if !mine.isSameEntry(as: ref), used.sessions.count == 1, used.groups.isEmpty {
                try store.save(password, for: mine)
                return mine
            }
        }
        let taken = Set(try store.accounts(in: .named).map { $0.lowercased() })
        let own = CredentialRef.named(EditableSession.unique("\(user)@\(session)", taken: taken))
        try store.create(password, for: own)
        do { try Self.assign(own.account, to: session, in: url) } catch {
            try? store.delete(own)
            throw error
        }
        return own
    }

    /// Pone «# @clave `name`» en `session` y no toca nada más del archivo: puede estar escrito a mano. Si otro lo cambia mientras,
    /// no se pisa.
    static func assign(_ name: String, to session: String, in file: URL) throws {
        do {
            // (escribir encima de un enlace lo cambiaría por un archivo suelto)
            let url = file.resolvingSymlinksInPath()
            guard let text = try SafeFile.read(url), let new = SessionFile.assigning(name, to: session, in: text) else {
                throw KeychainError(message: "ya no está en el archivo")
            }
            try SafeFile.backup(url)
            guard try CredentialRenamer.matches(text, at: url) else { throw KeychainError(message: "el archivo ha cambiado mientras tanto") }
            try SafeFile.write(new, to: url)
        } catch {
            ErrorLog.error("sesiones", "«\(session)» no se ha podido quedar con su contraseña: \(error.localizedDescription)")
            throw KeychainError(message: failure(session))
        }
    }

    /// (el motivo, en los registros)
    static func failure(_ session: String) -> String { L("no se ha podido dar a «\(session)» su propia contraseña") }
}

extension SharedPassword {
    /// nil si guardar `typed` no se la cambia a `others`: aún no está guardada o es la misma.
    init?(_ ref: CredentialRef, others: [String], stored: CredentialRead, typed: String) {
        guard stored != .missing, stored != .found(typed) else { return nil }
        self.init(ref: ref, others: others)
    }
}

extension CredentialRef {
    /// ¿La misma entrada? El Administrador de credenciales de Windows no distingue mayúsculas; el Llavero, sí.
    func isSameEntry(as other: Self, windows: Bool = LocalFileSystem.isWindows) -> Bool {
        windows ? service == other.service && account.caseInsensitiveCompare(other.account) == .orderedSame : self == other
    }
}

extension SessionManager {
    /// Las demás sesiones que entran con `ref`: guardar otra encima se la cambiaría también a ellas. No cuenta la que la pide
    /// (`stage`) ni las que son el mismo acceso (usuario, equipo, puerto y saltos): ahí la contraseña es la misma. Si no se sabe
    /// cuál la pide, cuentan todas.
    func others(using ref: CredentialRef, than stage: Stage?) -> [String] {
        profiles.filter { p in
            guard p.name != stage?.profile?.name, p.transport.isNetwork, p.entry.isSameEntry(as: ref) else { return false }
            guard let stage else { return true }
            let login = p.stage.endpoint, asking = stage.endpoint
            return login.user != asking.user || login.host.caseInsensitiveCompare(asking.host) != .orderedSame
                || login.port != asking.port ?? 22 || p.proxyJump != stage.jumps
        }.map(\.displayName)
    }

    /// Las lee otra vez si el archivo de la app ha cambiado: el askpass, que es otro proceso, escribe en él (`SharedPassword.give`).
    func reloadIfChanged() {
        if let source, ownFileRead != ownFileDate { load(from: source) }
    }
    var ownFileDate: Date? {
        (try? FileManager.default.attributesOfItem(atPath: ownFile.resolvingSymlinksInPath().path))?[.modificationDate] as? Date
    }
}

extension SessionProfile {
    /// La contraseña con la que entra: la con nombre, suya o de su grupo, o la de su usuario@equipo.
    var entry: CredentialRef {
        namedCredential.flatMap { $0 == "-" ? nil : .named($0) } ?? .device(effectiveUser, endpoint.host)
    }
    /// Con el usuario y el puerto de verdad, aunque la sesión no los diga.
    var stage: SessionManager.Stage {
        .init(endpoint: Endpoint(user: effectiveUser, host: endpoint.host, port: port ?? Int(EditableSession.defaultPort(transport))),
              profile: self, jumps: proxyJump)
    }
}
