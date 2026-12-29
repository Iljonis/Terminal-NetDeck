import Foundation

/// El formulario de una credencial del Llavero, nueva o guardada. Cambiar su identidad no exige volver a escribir la
/// contraseña; cambiar la contraseña sigue siendo una decisión explícita.
public struct CredentialForm: Sendable {
    /// La que se edita (nil: una nueva).
    public let ref: CredentialRef?
    /// Sólo con nombre: no se pregunta el tipo (la piden una sesión, un botón o una lista).
    public let namedOnly: Bool
    /// Si pide el usuario habitual (no en los botones ni las listas, que no tienen usuario).
    public let askUser: Bool
    /// La sesión para la que se crea: distingue la suya si ya hay otra con ese usuario.
    public let session: String
    /// Los nombres que ya hay (`fill`).
    private var taken: Set<String> = []
    public var service: CredentialRef.Service
    public var name: String
    /// Los de una propia de un equipo.
    public var user = "", host = ""
    /// El habitual de una con nombre, y el que tenía al abrir.
    public var usualUser: String
    public private(set) var originalUser = ""
    public var password: String, repeated: String

    /// `name` y `password`: para guardar lo que estaba escrito a la vista (p. ej. en un botón) o se acaba de teclear.
    public init(ref: CredentialRef? = nil, namedOnly: Bool = false, name: String = "", password: String = "",
                usualUser: String = "", askUser: Bool = true, session: String = "") {
        self.ref = ref
        self.session = session
        self.namedOnly = namedOnly
        self.askUser = askUser
        self.usualUser = usualUser
        self.password = password
        repeated = password
        service = ref?.service ?? .named
        self.name = ref?.service == .named ? ref?.account ?? "" : name
        if let ref, ref.service == .device {
            // (la última @ separa el equipo: el usuario puede ser un UPN)
            let at = ref.account.lastIndex(of: "@")
            user = at.map { String(ref.account[..<$0]) } ?? ""
            host = at.map { String(ref.account[ref.account.index(after: $0)...]) } ?? ref.account
        }
    }

    /// El usuario habitual que ya tenía, o los nombres que ya hay (`known`: las guardadas) para no proponer ninguno.
    public mutating func fill(from users: CredentialUsers, known: [CredentialRef] = []) {
        taken = Set(known.filter { $0.service == .named }.map { $0.account.lowercased() })
        if ref == nil { name = free(name) }
        guard askUser, service == .named, let ref, let stored = users.user(of: ref.account) else { return }
        usualUser = stored
        originalUser = stored
    }

    /// «root»; si ya es el nombre de otra, «root@core-02».
    private func free(_ name: String) -> String {
        guard taken.contains(name.trimmed.lowercased()) else { return name }
        return EditableSession.unique(session.isEmpty ? name.trimmed : "\(name.trimmed)@\(session)", taken: taken)
    }

    /// Lo que se guardaría: una nueva sin nombre se llama como su usuario, si no lo tiene ya otra.
    public var target: CredentialRef {
        service == .named ? .named(name.trimmed.isEmpty && ref == nil ? free(usualUser.trimmed) : name.trimmed)
            : .device(user.trimmed, host.trimmed)
    }
    public var state: CredentialValidation.FormState {
        CredentialValidation.formState(original: ref, target: target, password: password, repeated: repeated,
                                       user: askUser && service == .named ? usualUser : nil, originalUser: originalUser)
    }
    /// Lo que falta para poder guardar (un botón apagado sin explicación parece un fallo).
    public var missing: String? { if case .missing(let reason) = state { reason } else { nil } }

    // MARK: - textos

    /// «Guardar» pide usuario y nombre; con el usuario basta.
    private var nameIsOptional: Bool { ref == nil && askUser }
    public var title: String { ref == nil ? L("Nueva credencial") : L("Editar credencial") }
    public var nameTitle: String { nameIsOptional ? L("Nombre (opcional)") : L("Nombre") }
    public var namePrompt: String {
        guard nameIsOptional else { return "" }
        let user = usualUser.trimmed, proposed = free(user)
        return proposed == user ? L("Si lo dejas vacío, se usa el usuario") : L("Si lo dejas vacío, se usa «\(proposed)»")
    }
    public var note: String {
        service == .named
            ? L("El usuario es el habitual: si la eliges en un equipo con otro usuario, vale también para él.")
            : L("La cuenta propia corresponde a ese usuario y equipo. Para contraseñas distintas según el servicio, usa credenciales con nombre.")
    }
    public var passwordTitle: String { ref == nil ? L("Contraseña") : L("Contraseña nueva (opcional)") }
    public var passwordNote: String {
        if ref != nil {
            return L("Deja ambos campos vacíos para conservar la contraseña. Renombrar conserva también su bloqueo por fallo.")
        }
        return LocalFileSystem.isWindows ? L("Se guarda únicamente en el Administrador de credenciales de Windows.")
            : L("Se guarda únicamente en el Llavero de macOS.")
    }
}

/// Lo que se cuenta de cada credencial en la lista: su usuario habitual y dónde se usa.
@MainActor
public struct CredentialUsage {
    private let file: SessionFile, buttons: ButtonFile, users: CredentialUsers, byDefault: String

    public init(_ host: any CredentialHost) {
        (file, buttons, users, byDefault) = (host.sessionFile, host.buttons, host.credentialUsers, host.defaultCredentialName)
    }

    public func detail(_ ref: CredentialRef) -> String {
        let user = ref.service == .named ? users.user(of: ref.account) : nil
        let use = places(ref) ?? L("Todavía no se usa: elígela al editar una sesión, o hazla la predeterminada.")
        return [user, use].compactMap { $0 }.joined(separator: " · ")
    }

    /// Lo que se avisa antes de borrarla.
    public func deletion(_ ref: CredentialRef) -> String {
        [places(ref), L("Las asignaciones que la usen quedarán sin contraseña guardada."), L("No se puede deshacer.")]
            .compactMap { $0 }.joined(separator: "\n")
    }

    private func places(_ ref: CredentialRef) -> String? {
        var parts: [String] = []
        if ref.service == .named {
            let use = file.usage(ofNamed: ref.account)
            if !use.sessions.isEmpty { parts.append(L("sesiones: \(Self.some(use.sessions))")) }
            if !use.groups.isEmpty { parts.append(L("grupos: \(use.groups.joined(separator: ", "))")) }
            let names = buttons.buttons.filter {
                ($0.mode == .pass && $0.command == ref.account)
                    || ($0.mode == .login && CommandButton.loginParts($0.command)?.credential == ref.account)
            }.map(\.name)
            if !names.isEmpty { parts.append(L("botones: \(Self.some(names))")) }
            if byDefault == ref.account { parts.append(L("por defecto")) }
        } else {
            let names = file.sessions.filter {
                CredentialRef.device($0.user.isEmpty ? AppPaths.userName : $0.user, $0.host.isEmpty ? $0.name : $0.host).isSameEntry(as: ref)
            }.map(\.name)
            if !names.isEmpty { parts.append(L("sesiones: \(Self.some(names))")) }
        }
        return parts.isEmpty ? nil : L("Se usa en: ") + parts.joined(separator: " · ")
    }

    nonisolated static func some(_ names: [String]) -> String {
        names.prefix(6).joined(separator: ", ") + (names.count > 6 ? "…" : "")
    }
}
