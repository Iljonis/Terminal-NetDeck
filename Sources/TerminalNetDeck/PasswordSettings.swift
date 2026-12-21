import AppKit
import NetDeckCore
import SwiftUI

extension CredentialRef {
    var menuTitle: String { service == .named ? L("\(account) (con nombre)") : L("\(account) (equipo)") }
}

/// Catálogo del Llavero: los nombres y asociaciones se editan sin sacar los secretos de macOS.
struct PasswordSettings: View {
    private struct Edition: Identifiable {
        let id = UUID()
        let ref: CredentialRef?
    }
    @Environment(\.theme) private var t
    @Environment(AppModel.self) private var model
    @Stored private var query = ""
    @Stored private var message = ""
    @Stored private var edition: Edition?
    /// La recién creada, mientras no haya predeterminada: un clic y ya se usa en los equipos.
    @Stored private var offered: String?

    var body: some View {
        @Bindable var s = model.settings
        Form {
            Section {
                HStack {
                    SearchField(text: $query, prompt: L("Buscar"))
                    Button(L("Nueva…")) { edition = Edition(ref: nil) }
                }
                if model.core.keychainLoading { ProgressView().controlSize(.small) }
                if let error = model.core.keychainError {
                    HStack {
                        Text(error).font(.caption).foregroundStyle(.orange)
                        Button(L("Recargar")) { model.core.refreshKeychain() }
                    }
                }
                if filtered.isEmpty, !model.core.keychainLoading {
                    Text(model.keychainAccounts.isEmpty ? L("Todavía no has guardado ninguna. Pulsa «Nueva…».") : L("Sin coincidencias"))
                        .font(.caption).foregroundStyle(.secondary)
                }
                ForEach(filtered.filter { $0.service == .named }, id: \.self) { ref in row(ref) }
                let old = filtered.filter { $0.service == .device }
                if !old.isEmpty {
                    DisclosureGroup(L("De usuario y equipo (\(String(old.count)))")) {
                        ForEach(old, id: \.self) { ref in row(ref) }
                    }
                }
                if !message.isEmpty { Text(message).font(t.ui(11)) }
                if let offered, s.defaultCredentialName.isEmpty {
                    Button(L("Usar como predeterminada")) {
                        s.defaultCredentialName = offered
                        if let d = s.defaultCredential {
                            message = L("Se usará en los equipos que pidan el usuario «\(d.user)» y no tengan contraseña propia.")
                        }
                        self.offered = nil
                    }
                }
            } header: { Text(L("Contraseñas")) } footer: {
                Text(L("Guarda aquí cada usuario con su contraseña y elígelo en los equipos que lo usen. Si la contraseña cambia, la cambias sólo aquí.")).font(t.ui(11))
            }
            Section {
                Toggle(L("Poner mi contraseña guardada al conectar"), isOn: $s.sessionAutoPassword)
                Toggle(L("Ofrecer guardar la que escribo yo"), isOn: $s.offerSaveTyped)
                ThemedPicker(L("Cuando un equipo pide contraseña"), selection: $s.devicePasswordMode) { o in
                    o.append((PasswordAutomation.Mode.autoType, L("Ponerla sola")))
                    o.append((PasswordAutomation.Mode.suggest, L("Preguntarme antes (sale un botón)")))
                    o.append((PasswordAutomation.Mode.off, L("No hacer nada")))
                }
            } header: { Text(L("Al conectar")) } footer: {
                Text(L("Sólo la del mismo usuario que piden. Si escribes tú la de una sesión y entra, te pregunta si la guardas (no la de un ssh que lanzas desde ella). Los códigos de un solo uso, siempre a mano."))
                    .font(t.ui(11))
            }
            Section {
                HStack {
                    ThemedPicker(L("Contraseña para los equipos que no tengan una propia"), selection: $s.defaultCredentialName) { o in
                        o.append(("", L("Ninguna (preguntarme)")))
                        if !s.defaultCredentialName.isEmpty, !named.contains(s.defaultCredentialName) {
                            o.append((s.defaultCredentialName, L("\(s.defaultCredentialName) (no está en el Llavero)")))
                        }
                        for name in named { o.append((name, "🔑 \(name)")) }
                    }
                    Button(L("Nueva…")) { edition = Edition(ref: nil) }
                }
                if !s.defaultCredentialName.isEmpty {
                    if let d = s.defaultCredential {
                        Text(L("Se pone sola en los equipos que pidan el usuario «\(d.user)».")).font(.caption)
                    } else {
                        Text(L("Para que se ponga sola, escribe su usuario en «Editar credencial…».")).font(.caption)
                            .foregroundStyle(.orange)
                    }
                    Button(L("Editar credencial…")) { edit(.named(s.defaultCredentialName)) }
                        .disabled(!model.hasCredential(.named(s.defaultCredentialName)))
                }
            } header: { Text(L("Por defecto")) } footer: {
                Text(L("Sólo se usa cuando el equipo pide ese mismo usuario. Si has elegido otra en una sesión, manda la de la sesión.")).font(t.ui(11))
            }
        }
        .formStyle(.themed)
        .disabled(model.core.editingCredential)
        .sheet(item: $edition) { item in
            CredentialEditorSheet(ref: item.ref, namedOnly: item.ref == nil) { target, result in
                message = result
                offered = item.ref == nil && target.service == .named ? target.account : nil
            }
        }
        .onChange(of: s.sessionAutoPassword) { model.applyPasswordModes() }
        .onChange(of: s.devicePasswordMode) { model.applyPasswordModes() }
        .onAppear {
            if ProcessInfo.processInfo.environment["NETDECK_SNAPSHOT"] != nil,
               ProcessInfo.processInfo.environment["NETDECK_SNAPSHOT_ACTION"] == "settings:credencial" { edit(.named("AD")) }
        }
    }

    private var named: [String] { model.keychainAccounts.filter { $0.service == .named && $0.account != "-" }.map(\.account) }
    private var filtered: [CredentialRef] {
        model.keychainAccounts.filter { query.isEmpty || $0.account.localizedCaseInsensitiveContains(query) }
    }
    private func edit(_ ref: CredentialRef) { edition = Edition(ref: ref) }

    private func row(_ ref: CredentialRef) -> some View {
        HStack {
            Image(systemName: ref.service == .named ? "key.fill" : "server.rack")
            VStack(alignment: .leading, spacing: 2) {
                Text(ref.account).lineLimit(1).truncationMode(.middle)
                Text(detail(ref)).font(t.ui(10.5)).foregroundStyle(.secondary).lineLimit(2)
            }
            Spacer()
            if model.ledger.isBlocked(ref) {
                Button(L("Desbloquear")) { model.unlockCredential(ref) }
            } else if case .probing = model.ledger.state(of: ref) {
                Button(L("Restablecer pendiente")) { model.ledger.reset(ref); model.keychainRevision += 1 }
                    .help(L("Úsalo sólo si el login pendiente ya terminó. No cambia la contraseña guardada."))
            }
            Button(L("Cambiar…")) { edit(ref) }.help(L("Cambiar el nombre o la contraseña"))
            Button(role: .destructive) { delete(ref) } label: { Image(systemName: "trash") }.buttonStyle(.borderless)
        }
    }

    /// Bajo el nombre: su usuario habitual y dónde se usa.
    private func detail(_ ref: CredentialRef) -> String {
        let user = ref.service == .named ? model.settings.credentialUsers.user(of: ref.account) : nil
        let use = usage(ref) ?? L("Todavía no se usa: elígela al editar una sesión, o hazla la predeterminada.")
        return [user, use].compactMap { $0 }.joined(separator: " · ")
    }

    private func usage(_ ref: CredentialRef) -> String? {
        let file = model.sessionFile
        var parts: [String] = []
        if ref.service == .named {
            let use = file.usage(ofNamed: ref.account)
            if !use.sessions.isEmpty { parts.append(L("sesiones: \(use.sessions.prefix(6).joined(separator: ", "))\(use.sessions.count > 6 ? "…" : "")")) }
            if !use.groups.isEmpty { parts.append(L("grupos: \(use.groups.joined(separator: ", "))")) }
            let buttons = model.buttons.buttons.filter {
                ($0.mode == .pass && $0.command == ref.account)
                    || ($0.mode == .login && CommandButton.loginParts($0.command)?.credential == ref.account)
            }.map(\.name)
            if !buttons.isEmpty { parts.append(L("botones: \(buttons.prefix(6).joined(separator: ", "))\(buttons.count > 6 ? "…" : "")")) }
            if model.settings.defaultCredentialName == ref.account { parts.append(L("por defecto")) }
        } else {
            let names = file.sessions.filter {
                "\($0.user.isEmpty ? AppPaths.userName : $0.user)@\($0.host.isEmpty ? $0.name : $0.host)" == ref.account
            }.map(\.name)
            if !names.isEmpty { parts.append(L("sesiones: \(names.prefix(6).joined(separator: ", "))\(names.count > 6 ? "…" : "")")) }
        }
        return parts.isEmpty ? nil : L("Se usa en: ") + parts.joined(separator: " · ")
    }

    private func delete(_ ref: CredentialRef) {
        Task {
            let detail = [usage(ref), L("Las asignaciones que la usen quedarán sin contraseña guardada."), L("No se puede deshacer.")].compactMap { $0 }.joined(separator: "\n")
            guard await ThemedAlert.confirm(L("¿Borrar «\(ref.account)» del Llavero?"), message: detail, ok: L("Borrar"), destructive: true) else { return }
            do {
                try await model.store.deleteInBackground(ref)
                if ref.service == .named {
                    model.settings.credentialUsers.remove(ref.account)
                    if model.settings.defaultCredentialName == ref.account { model.settings.defaultCredentialName = "" }
                }
            }
            catch { message = error.localizedDescription }
            model.keychainRevision += 1
        }
    }
}

/// Editar la identidad no exige volver a escribir el secreto; cambiarlo sigue siendo una decisión explícita.
struct CredentialEditorSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.theme) private var t
    @Environment(\.dismiss) private var dismiss
    let ref: CredentialRef?
    var namedOnly = false
    var done: (CredentialRef, String) -> Void = { _, _ in }
    @Stored private var service = CredentialRef.Service.named
    @Stored private var name = ""
    @Stored private var user = ""
    @Stored private var host = ""
    /// El habitual de una con nombre, y el que tenía al abrir.
    @Stored private var usualUser = ""
    /// Si pide el usuario habitual (no en los botones ni las listas, que no tienen usuario).
    private let askUser: Bool
    @Stored private var originalUser = ""
    @Stored private var first = ""
    @Stored private var second = ""
    @Stored private var error = ""
    @Stored private var busy = false

    /// `name` y `password`: para guardar en el Llavero lo que estaba escrito a la vista (p. ej. en un botón).
    init(ref: CredentialRef?, namedOnly: Bool = false, name: String = "", password: String = "", usualUser: String = "",
         askUser: Bool = true, done: @escaping (CredentialRef, String) -> Void = { _, _ in }) {
        self.ref = ref; self.namedOnly = namedOnly; self.done = done
        _service = Stored(initialValue: ref?.service ?? .named)
        _name = Stored(initialValue: ref?.service == .named ? ref?.account ?? "" : name)
        _first = Stored(initialValue: password); _second = Stored(initialValue: password)
        _usualUser = Stored(initialValue: usualUser)
        self.askUser = askUser
        var user = "", host = ""
        if let ref, ref.service == .device {
            if let at = ref.account.lastIndex(of: "@") {
                user = String(ref.account[..<at]); host = String(ref.account[ref.account.index(after: at)...])
            } else { host = ref.account }
        }
        _user = Stored(initialValue: user); _host = Stored(initialValue: host)
    }

    private var destination: CredentialRef {
        // (una nueva sin nombre se llama como su usuario)
        let typed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        return service == .named ? .named(typed.isEmpty && ref == nil ? usualUser.trimmingCharacters(in: .whitespacesAndNewlines) : typed)
            : .device(user.trimmingCharacters(in: .whitespacesAndNewlines), host.trimmingCharacters(in: .whitespacesAndNewlines))
    }
    private var state: CredentialValidation.FormState {
        CredentialValidation.formState(original: ref, target: destination, password: first, repeated: second,
                                       user: askUser && service == .named ? usualUser : nil, originalUser: originalUser)
    }

    var body: some View {
        VStack(spacing: 0) {
            Form {
                Section {
                    if ref == nil, !namedOnly {
                        ThemedPicker(L("Tipo"), selection: $service) { o in
                            o.append((CredentialRef.Service.named, L("Para varios equipos")))
                            o.append((CredentialRef.Service.device, L("Sólo para un equipo")))
                        }
                    }
                    if service == .named {
                        if askUser {
                            LabeledContent(L("Usuario")) { TextField("", text: $usualUser, prompt: Text(L("tu.usuario"))) }
                        }
                        LabeledContent(ref == nil && askUser ? L("Nombre (opcional)") : L("Nombre")) {
                            TextField("", text: $name, prompt: Text(ref == nil && askUser ? L("Si lo dejas vacío, se usa el usuario") : ""))
                        }
                    } else {
                        LabeledContent(L("Usuario")) { TextField("", text: $user) }
                        LabeledContent(L("Equipo")) { TextField("", text: $host, prompt: Text("core-01")) }
                    }
                } header: { Text(ref == nil ? L("Nueva credencial") : L("Editar credencial")) } footer: {
                    Text(service == .named
                         ? L("El usuario es el habitual: si la eliges en un equipo con otro usuario, vale también para él.")
                         : L("La cuenta propia corresponde a ese usuario y equipo. Para contraseñas distintas según el servicio, usa credenciales con nombre."))
                        .font(.caption)
                }
                Section {
                    SecureField(ref == nil ? L("Contraseña") : L("Contraseña nueva (opcional)"), text: $first)
                    SecureField(L("Escríbela otra vez"), text: $second)
                } footer: {
                    Text(ref == nil ? L("Se guarda únicamente en el Llavero de macOS.")
                         : L("Deja ambos campos vacíos para conservar la contraseña. Renombrar conserva también su bloqueo por fallo."))
                        .font(.caption)
                }
                // (un botón apagado sin explicación parece un fallo: se dice qué falta)
                if case .missing(let reason) = state { Text(reason).font(.caption).foregroundStyle(.orange) }
                if !error.isEmpty { Text(error).font(.caption).foregroundStyle(.red) }
            }
            .formStyle(.themed)
            Divider().overlay(SwiftUI.Color(t.panel))
            HStack {
                Spacer()
                Button(L("Cancelar")) { dismiss() }.keyboardShortcut(.cancelAction)
                Button(busy ? L("Guardando…") : L("Guardar")) { save() }
                    .keyboardShortcut(.defaultAction).disabled(state != .ready)
            }.padding(12)
        }
        .frame(width: 540, height: 460)
        .background(SwiftUI.Color(t.background.opaque))
        .foregroundStyle(SwiftUI.Color(t.text))
        .tint(SwiftUI.Color(t.accent))
        .themedControls()
        .disabled(busy)
        .interactiveDismissDisabled(busy)
        .onAppear {
            guard askUser, service == .named, let ref, let stored = model.settings.credentialUsers.user(of: ref.account) else { return }
            usualUser = stored
            originalUser = stored
        }
    }

    private func save() {
        let target = destination, password = first.isEmpty ? nil : first
        let typedUser = usualUser, previousUser = originalUser
        busy = true; error = ""
        first = ""; second = ""
        Task {
            defer { busy = false }
            do {
                let message = try await model.guardarCredencial(from: ref, to: target, password: password)
                if askUser, target.service == .named {
                    model.settings.credentialUsers.saved(user: typedUser, original: previousUser,
                                                         from: ref?.account, to: target.account)
                }
                done(target, message)
                dismiss()
            } catch { self.error = error.localizedDescription }
        }
    }
}
