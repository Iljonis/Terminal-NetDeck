import AppKit
import NetDeckCore
import SwiftUI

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
                if model.core.credentials.loading { ProgressView().controlSize(.small) }
                if let error = model.core.credentials.error {
                    HStack {
                        Text(error).font(.caption).foregroundStyle(.orange)
                        Button(L("Recargar")) { model.core.credentials.refresh() }
                    }
                }
                if filtered.isEmpty, !model.core.credentials.loading {
                    Text(model.keychainAccounts.isEmpty ? L("Todavía no has guardado ninguna. Pulsa «Nueva…».") : L("Sin coincidencias"))
                        .font(.caption).foregroundStyle(.secondary)
                }
                let usage = CredentialUsage(model)
                ForEach(filtered.filter { $0.service == .named }, id: \.self) { ref in row(ref, usage) }
                let old = filtered.filter { $0.service == .device }
                if !old.isEmpty {
                    DisclosureGroup(L("De usuario y equipo (\(String(old.count)))")) {
                        ForEach(old, id: \.self) { ref in row(ref, usage) }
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
        .disabled(model.core.credentials.editing)
        .sheet(item: $edition) { item in
            CredentialEditorSheet(.init(ref: item.ref, namedOnly: item.ref == nil)) { target, result in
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

    private var named: [String] { model.core.credentials.names }
    private var filtered: [CredentialRef] {
        model.keychainAccounts.filter { query.isEmpty || $0.account.localizedCaseInsensitiveContains(query) }
    }
    private func edit(_ ref: CredentialRef) { edition = Edition(ref: ref) }

    private func row(_ ref: CredentialRef, _ usage: CredentialUsage) -> some View {
        HStack {
            Image(systemName: ref.service == .named ? "key.fill" : "server.rack")
            VStack(alignment: .leading, spacing: 2) {
                Text(ref.account).lineLimit(1).truncationMode(.middle)
                Text(usage.detail(ref)).font(t.ui(10.5)).foregroundStyle(.secondary).lineLimit(2)
            }
            Spacer()
            if model.ledger.isBlocked(ref) {
                Button(L("Desbloquear")) { model.unlockCredential(ref) }
            } else if case .probing = model.ledger.state(of: ref) {
                Button(L("Restablecer pendiente")) { model.core.credentials.releasePending(ref) }
                    .help(L("Úsalo sólo si el login pendiente ya terminó. No cambia la contraseña guardada."))
            }
            Button(L("Cambiar…")) { edit(ref) }.help(L("Cambiar el nombre o la contraseña"))
            Button(role: .destructive) { delete(ref) } label: { Image(systemName: "trash") }.buttonStyle(.borderless)
        }
    }

    private func delete(_ ref: CredentialRef) {
        Task {
            guard await ThemedAlert.confirm(L("¿Borrar «\(ref.account)» del Llavero?"), message: CredentialUsage(model).deletion(ref),
                                            ok: L("Borrar"), destructive: true) else { return }
            do { try await model.core.credentials.delete(ref, in: model) } catch { message = error.localizedDescription }
        }
    }
}

/// Editar la identidad no exige volver a escribir el secreto; cambiarlo sigue siendo una decisión explícita.
struct CredentialEditorSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.theme) private var t
    @Environment(\.dismiss) private var dismiss
    @Stored private var form: CredentialForm
    var done: (CredentialRef, String) -> Void
    @Stored private var error = ""
    @Stored private var busy = false

    init(_ form: CredentialForm, done: @escaping (CredentialRef, String) -> Void) {
        _form = Stored(initialValue: form)
        self.done = done
    }

    var body: some View {
        VStack(spacing: 0) {
            Form {
                Section {
                    if form.ref == nil, !form.namedOnly {
                        ThemedPicker(L("Tipo"), selection: $form.service) { o in
                            o.append((CredentialRef.Service.named, L("Para varios equipos")))
                            o.append((CredentialRef.Service.device, L("Sólo para un equipo")))
                        }
                    }
                    if form.service == .named {
                        if form.askUser {
                            LabeledContent(L("Usuario")) { TextField("", text: $form.usualUser, prompt: Text(L("tu.usuario"))) }
                        }
                        LabeledContent(form.nameTitle) { TextField("", text: $form.name, prompt: Text(form.namePrompt)) }
                    } else {
                        LabeledContent(L("Usuario")) { TextField("", text: $form.user) }
                        LabeledContent(L("Equipo")) { TextField("", text: $form.host, prompt: Text("core-01")) }
                    }
                } header: { Text(form.title) } footer: { Text(form.note).font(.caption) }
                Section {
                    SecureField(form.passwordTitle, text: $form.password)
                    SecureField(L("Escríbela otra vez"), text: $form.repeated)
                } footer: { Text(form.passwordNote).font(.caption) }
                if let missing = form.missing { Text(missing).font(.caption).foregroundStyle(.orange) }
                if !error.isEmpty { Text(error).font(.caption).foregroundStyle(.red) }
            }
            .formStyle(.themed)
            Divider().overlay(SwiftUI.Color(t.panel))
            HStack {
                Spacer()
                Button(L("Cancelar")) { dismiss() }.keyboardShortcut(.cancelAction)
                Button(busy ? L("Guardando…") : L("Guardar")) { save() }
                    .keyboardShortcut(.defaultAction).disabled(form.state != .ready)
            }.padding(12)
        }
        .frame(width: 540, height: 460)
        .background(SwiftUI.Color(t.background.opaque))
        .foregroundStyle(SwiftUI.Color(t.text))
        .tint(SwiftUI.Color(t.accent))
        .themedControls()
        .disabled(busy)
        .interactiveDismissDisabled(busy)
        .onAppear { form.fill(from: model.settings.credentialUsers, known: model.keychainAccounts) }
    }

    private func save() {
        let saving = form
        busy = true; error = ""
        form.password = ""; form.repeated = ""
        Task {
            defer { busy = false }
            do {
                let message = try await model.core.credentials.save(saving, in: model)
                done(saving.target, message)
                dismiss()
            } catch { self.error = error.localizedDescription }
        }
    }
}
