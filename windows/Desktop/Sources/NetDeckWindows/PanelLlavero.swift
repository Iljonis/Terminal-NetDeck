import Foundation
import NetDeckCore
import WinUI

/// Ajustes → Contraseñas → Gestionar, como `PasswordSettings`/`CredentialEditorSheet` del Mac: las credenciales del
/// Llavero de Windows (con nombre y de usuario y equipo), dónde se usan, renombrar (y sus asignaciones), cambiar la
/// contraseña repitiéndola, desbloquear tras un fallo y borrar.
final class PanelLlavero {
    let view = ScrollViewer()
    var onClose: (() -> Void)?
    var enqueue: (@escaping () -> Void) -> Void = { $0() }
    /// Los nombres de las credenciales con nombre (para los selectores de sesiones, botones y listas).
    var onNombres: (([String]) -> Void)?
    /// «Se usa en: …» de una credencial, o nil si no la usa nada.
    var usoDe: ((CredentialRef) -> String?)?
    /// Tras renombrar: actualizar la predeterminada y recargar sesiones y botones.
    var onRenombrada: ((CredentialRef, CredentialRef) -> Void)?
    /// La credencial predeterminada de Ajustes (vacía: ninguna) y hacer que lo sea una; devuelve con qué usuario.
    var predeterminada: (() -> String)?
    /// Devuelve el usuario con el que se escribirá («» si la contraseña no tiene uno).
    var onUsarPorDefecto: ((String) -> String)?
    /// Si el formulario pide el usuario habitual de una contraseña con nombre. Los botones y las listas no tienen usuario:
    /// ahí, no (`askUser: false` del Mac).
    var pedirUsuario = true
    /// El usuario habitual de una contraseña con nombre (nil: no tiene).
    var usuarioHabitual: ((String) -> String?)?
    /// Tras guardar: el usuario escrito, el que tenía al abrir, el nombre de antes (nil: era nueva) y el de ahora.
    var onUsuarioGuardado: ((String, String, String?, String) -> Void)?
    /// Tras borrar una con nombre: quitarle el usuario y, si era la predeterminada, dejar de usarla.
    var onBorrada: ((CredentialRef) -> Void)?
    /// La sigue usando una sesión (o un ssh_config que no se pudo leer): no se borra la entrada anterior.
    var sigueEnUso: ((CredentialRef) -> Bool)?
    var onEstado: ((String) -> Void)?
    var ledger: CredentialLedger?
    var demo = false
    private var demoCuentas: Set<CredentialRef> = []
    private var turno = 0
    private var ocupado = false

    // (se rehacen en cada `reload`, con el tema de entonces)
    private var lista = ComboBox()
    private var nueva = Button()
    private var tipo = ComboBox()
    private var nombre = TextBox()
    private var nombreEtiqueta = TextBlock()
    /// El usuario habitual de una con nombre y el que tenía al abrirla.
    private var habitual = TextBox()
    private var habitualOriginal = ""
    private var usuario = TextBox()
    private var equipo = TextBox()
    private var clave = PasswordBox()
    private var repetir = PasswordBox()
    private var claveEtiqueta = TextBlock()
    /// Las filas de tipo, nombre, usuario y equipo: se enseña la que toque.
    private var filasDatos: [Border] = []
    private var aviso = TextBlock()
    private var falta = TextBlock()
    private var porDefecto = Button()
    private var pie = TextBlock()
    private var usoTexto = TextBlock()
    private var guardar = Button()
    private var desbloquear = Button()
    private var restablecer = Button()
    private var borrar = Button()
    private var cuentas: [CredentialRef] = []
    private var origen: CredentialRef?
    private var pendienteBorrar: CredentialRef?

    init() {
        view.verticalScrollBarVisibility = .auto
        view.horizontalScrollBarVisibility = .disabled
        view.visibility = .collapsed
    }

    /// El formulario, como la hoja de credenciales del Mac: tarjetas con la etiqueta a la izquierda y, abajo, lo
    /// destructivo a un lado y «Cerrar»/«Guardar» al otro.
    private func construir() {
        let e = EstiloMac.actual
        lista = ComboBox()
        nueva = Button()
        tipo = ComboBox()
        nombre = TextBox()
        nombreEtiqueta = e.parrafo(L("Nombre"))
        habitual = TextBox()
        usuario = TextBox()
        equipo = TextBox()
        clave = PasswordBox()
        repetir = PasswordBox()
        claveEtiqueta = e.parrafo(L("Contraseña"))
        aviso = e.parrafo("")
        falta = e.parrafo("", apagado: true)
        porDefecto = Button()
        pie = e.parrafo("", tamano: 10.5, apagado: true)
        usoTexto = e.parrafo("", tamano: 11, apagado: true)
        guardar = Button()
        desbloquear = Button()
        restablecer = Button()
        borrar = Button()

        lista.minWidth = 250
        e.rotular(nueva, L("Nueva…"), glifo: Glifo.mas)
        tipo.minWidth = 300
        tipo.items.append(L("Para varios equipos"))
        tipo.items.append(L("Sólo para un equipo"))
        tipo.selectedIndex = 0
        nombre.placeholderText = L("Por ejemplo: Red principal")
        equipo.placeholderText = "core-01"
        habitual.placeholderText = L("tu.usuario")
        for campo in [nombre, habitual, usuario, equipo] { campo.width = 300 }
        clave.width = 300
        repetir.width = 300
        e.rotular(porDefecto, L("Usar como predeterminada"))
        porDefecto.visibility = .collapsed
        e.rotular(guardar, L("Guardar"), glifo: Glifo.hecho, papel: .principal)
        e.rotular(desbloquear, L("Desbloquear"), glifo: Glifo.candado)
        e.rotular(restablecer, L("Restablecer pendiente"))
        ToolTipService.setToolTip(restablecer, L("Úsalo sólo si el login pendiente ya terminó. No cambia la contraseña guardada."))
        e.rotular(borrar, L("Borrar"), glifo: Glifo.papelera)
        let recargar = Button()
        e.rotular(recargar, L("Recargar lista"), glifo: Glifo.recargar)
        let cerrar = Button()
        e.rotular(cerrar, L("Cerrar"), glifo: Glifo.cerrar)

        AutomationProperties.setAutomationId(lista, "Llavero_Lista")
        AutomationProperties.setName(lista, L("Credencial"))
        AutomationProperties.setAutomationId(nombre, "Llavero_Nombre")
        AutomationProperties.setAutomationId(habitual, "Llavero_Usuario")
        AutomationProperties.setAutomationId(guardar, "Llavero_Guardar")
        AutomationProperties.setAutomationId(borrar, "Llavero_Borrar")
        AutomationProperties.setAutomationId(desbloquear, "Llavero_Desbloquear")
        AutomationProperties.setAutomationId(falta, "Llavero_Falta")
        AutomationProperties.setAutomationId(porDefecto, "Llavero_Predeterminada")
        porDefecto.click.addHandler { [weak self] _, _ in self?.usarPorDefecto() }

        lista.selectionChanged.addHandler { [weak self] _, _ in self?.cargarElegida() }
        nueva.click.addHandler { [weak self] _, _ in self?.empezarNueva() }
        tipo.selectionChanged.addHandler { [weak self] _, _ in self?.actualizarCampos() }
        for caja in [nombre, habitual, usuario, equipo] { caja.textChanged.addHandler { [weak self] _, _ in self?.validar() } }
        for caja in [clave, repetir] { caja.passwordChanged.addHandler { [weak self] _, _ in self?.validar() } }
        guardar.click.addHandler { [weak self] _, _ in self?.guardarCredencial() }
        desbloquear.click.addHandler { [weak self] _, _ in self?.desbloquearElegida() }
        restablecer.click.addHandler { [weak self] _, _ in
            guard let self, let ref = origen else { return }
            ledger?.reset(ref)
            cargarElegida()
        }
        borrar.click.addHandler { [weak self] _, _ in self?.borrarElegida() }
        recargar.click.addHandler { [weak self] _, _ in self?.reload(cuenta: self?.origen) }
        cerrar.click.addHandler { [weak self] _, _ in self?.onClose?() }

        let form = StackPanel()
        form.spacing = 12
        form.width = 580
        form.margin = Thickness(left: 8, top: 4, right: 8, bottom: 8)
        form.children.append(e.cabecera(L("Contraseñas guardadas")))
        e.apartado(nil, [e.fila(L("Credencial"), e.enLinea([lista, nueva]))], en: form)
        filasDatos = e.apartado(nil, [e.fila(L("Tipo"), tipo), e.fila(L("Usuario"), habitual),
                                      e.fila(nombreEtiqueta, nombre, nombre: L("Nombre")),
                                      e.fila(L("Usuario"), usuario), e.fila(L("Equipo"), equipo)], en: form)
        form.children.append(pie)
        e.apartado(nil, [e.fila(claveEtiqueta, clave, nombre: L("Contraseña")),
                         e.fila(L("Escríbela otra vez"), repetir)], en: form)
        for t in [aviso, usoTexto] { form.children.append(t) }
        porDefecto.horizontalAlignment = .left
        form.children.append(porDefecto)
        form.children.append(falta)
        form.children.append(e.pie([borrar, desbloquear, restablecer, recargar], [cerrar, guardar]))
        view.content = form
    }

    /// Demo: credenciales de ejemplo, sin tocar el Administrador de credenciales.
    func cuentasDeDemo(_ nombres: [String]) {
        demoCuentas = Set(nombres.map { CredentialRef.named($0) })
    }

    /// `cuenta`: el nombre de una credencial con nombre que elegir; `nueva`: empezar una con nombre.
    func mostrar(cuenta: String?, nueva: Bool) {
        reload(cuenta: cuenta.map { CredentialRef.named($0) }, nueva: nueva)
    }

    func reload(cuenta: CredentialRef? = nil, nueva: Bool = false, mensaje: String? = nil) {
        construir()
        pendienteBorrar = nil
        turno += 1
        let pedido = turno
        if demo {
            cargar(Array(demoCuentas), cuenta: cuenta, nueva: nueva, mensaje: mensaje)
            return
        }
        Task { [weak self] in
            do {
                let todas = try await KeychainStore().accountsInBackground().filter { $0.account != "-" }
                self?.enqueue { [weak self] in
                    guard let self, self.turno == pedido else { return }
                    self.cargar(todas, cuenta: cuenta, nueva: nueva, mensaje: mensaje)
                }
            } catch {
                let motivo = error.localizedDescription
                self?.enqueue { [weak self] in
                    guard let self, self.turno == pedido else { return }
                    self.aviso.text = motivo
                }
            }
        }
    }

    private func cargar(_ todas: [CredentialRef], cuenta: CredentialRef?, nueva: Bool, mensaje: String?) {
        // (primero las de nombre, como en el Mac; luego las de usuario y equipo)
        cuentas = todas.sorted {
            ($0.service == .named ? 0 : 1, $0.account.lowercased()) < ($1.service == .named ? 0 : 1, $1.account.lowercased())
        }
        lista.items.clear()
        for ref in cuentas { lista.items.append(ref.service == .named ? ref.account : L("\(ref.account) (equipo)")) }
        if nueva || cuentas.isEmpty {
            empezarNueva()
        } else {
            lista.selectedIndex = Int32(cuenta.flatMap { cuentas.firstIndex(of: $0) } ?? 0)
            cargarElegida()
        }
        if let mensaje { aviso.text = mensaje }
        onNombres?(cuentas.filter { $0.service == .named }.map(\.account))
    }

    private func empezarNueva() {
        origen = nil
        lista.selectedIndex = -1
        tipo.selectedIndex = 0
        for caja in [nombre, habitual, usuario, equipo] { caja.text = "" }
        habitualOriginal = ""
        limpiarClaves()
        usoTexto.text = ""
        aviso.text = ""
        porDefecto.visibility = .collapsed
        actualizarCampos()
    }

    private func cargarElegida() {
        let i = Int(lista.selectedIndex)
        guard cuentas.indices.contains(i) else { return }
        let ref = cuentas[i]
        origen = ref
        pendienteBorrar = nil
        tipo.selectedIndex = ref.service == .named ? 0 : 1
        nombre.text = ref.service == .named ? ref.account : ""
        habitual.text = ref.service == .named && pedirUsuario ? usuarioHabitual?(ref.account) ?? "" : ""
        habitualOriginal = habitual.text
        if ref.service == .device, let at = ref.account.lastIndex(of: "@") {
            usuario.text = String(ref.account[..<at])
            equipo.text = String(ref.account[ref.account.index(after: at)...])
        } else {
            usuario.text = ""
            equipo.text = ref.service == .device ? ref.account : ""
        }
        limpiarClaves()
        aviso.text = ""
        let uso = usoDe?(ref)
        // (bajo el nombre: su usuario habitual y dónde se usa, como en el Mac)
        usoTexto.text = [habitualOriginal.isEmpty ? nil : habitualOriginal,
                         uso ?? L("Todavía no se usa: elígela al editar una sesión, o hazla la predeterminada.")]
            .compactMap { $0 }.joined(separator: " · ")
        // (recién creada y sin predeterminada: un clic y ya se escribe en los equipos)
        porDefecto.visibility = uso == nil && ref.service == .named && predeterminada?().isEmpty == true ? .visible : .collapsed
        actualizarCampos()
    }

    private func limpiarClaves() {
        clave.password = ""
        repetir.password = ""
    }

    private var destino: CredentialRef {
        // (una nueva sin nombre se llama como su usuario)
        let escrito = nombre.text.trimmingCharacters(in: .whitespacesAndNewlines)
        let nuevaConUsuario = origen == nil && pedirUsuario
        return tipo.selectedIndex == 0
            ? .named(escrito.isEmpty && nuevaConUsuario ? habitual.text.trimmingCharacters(in: .whitespacesAndNewlines) : escrito)
            : .device(usuario.text.trimmingCharacters(in: .whitespacesAndNewlines),
                      equipo.text.trimmingCharacters(in: .whitespacesAndNewlines))
    }

    private func actualizarCampos() {
        let conNombre = tipo.selectedIndex == 0
        // (tipo, usuario habitual, nombre, usuario y equipo; el tipo no se cambia al editar)
        let nuevaConUsuario = origen == nil && pedirUsuario
        for (fila, visible) in zip(filasDatos, [origen == nil, conNombre && pedirUsuario, conNombre, !conNombre, !conNombre]) {
            fila.visibility = visible ? .visible : .collapsed
        }
        nombreEtiqueta.text = nuevaConUsuario ? L("Nombre (opcional)") : L("Nombre")
        nombre.placeholderText = nuevaConUsuario ? L("Si lo dejas vacío, se usa el usuario") : L("Por ejemplo: Red principal")
        claveEtiqueta.text = origen == nil ? L("Contraseña") : L("Contraseña nueva (opcional)")
        var nota = conNombre
            ? (pedirUsuario
                ? L("El usuario es el habitual: si la eliges en un equipo con otro usuario, vale también para él.")
                : L("Al renombrarla se actualizan sus asignaciones en sesiones, grupos, botones, listas y la predeterminada."))
            : L("La cuenta propia corresponde a ese usuario y equipo. Para contraseñas distintas según el servicio, usa credenciales con nombre.")
        if origen != nil {
            nota += " " + L("Deja ambos campos vacíos para conservar la contraseña. Renombrar conserva también su bloqueo por fallo.")
        }
        pie.text = nota
        let bloqueada = origen.map { ledger?.isBlocked($0) ?? false } ?? false
        var probando = false
        if let ref = origen, case .probing = ledger?.state(of: ref) { probando = true }
        desbloquear.visibility = bloqueada ? .visible : .collapsed
        restablecer.visibility = !bloqueada && probando ? .visible : .collapsed
        borrar.isEnabled = origen != nil
        validar()
    }

    private func validar() {
        let estado = CredentialValidation.formState(original: origen, target: destino, password: clave.password,
                                                    repeated: repetir.password,
                                                    user: pedirUsuario && tipo.selectedIndex == 0 ? habitual.text : nil,
                                                    originalUser: habitualOriginal)
        if case .missing(let motivo) = estado { falta.text = motivo } else { falta.text = "" }
        falta.visibility = falta.text.isEmpty ? .collapsed : .visible
        guardar.isEnabled = estado == .ready && !ocupado
    }

    private func usarPorDefecto() {
        guard let ref = origen, ref.service == .named, let usuario = onUsarPorDefecto?(ref.account) else { return }
        porDefecto.visibility = .collapsed
        usoTexto.text = usoDe?(ref) ?? ""
        if !usuario.isEmpty {
            aviso.text = L("Se usará en los equipos que pidan el usuario «\(usuario)» y no tengan contraseña propia.")
        }
    }

    // MARK: - acciones (como `guardarCredencial` del Mac)

    private func guardarCredencial() {
        let objetivo = destino, fuente = origen
        let usuarioEscrito = habitual.text, usuarioAntes = habitualOriginal, conUsuario = pedirUsuario && objetivo.service == .named
        if let problema = Self.problemaDeReferencia(objetivo) {
            aviso.text = problema
            return
        }
        let contrasena = clave.password.isEmpty ? nil : clave.password
        limpiarClaves()
        if demo {
            if let fuente { demoCuentas.remove(fuente) }
            demoCuentas.insert(objetivo)
            if conUsuario { onUsuarioGuardado?(usuarioEscrito, usuarioAntes, fuente?.account, objetivo.account) }
            reload(cuenta: objetivo, mensaje: L("Guardada ✓ (\(objetivo.account))"))
            return
        }
        ocupado = true
        aviso.text = L("Guardando…")
        let ledger = self.ledger
        let renombrada: @Sendable () -> Void = { [weak self] in
            guard let fuente else { return }
            self?.enqueue { [weak self] in self?.onRenombrada?(fuente, objetivo) }
        }
        let sigue: @Sendable (CredentialRef) async -> Bool = { [weak self] ref in
            await withCheckedContinuation { c in
                guard let self else { c.resume(returning: true); return }
                self.enqueue { [weak self] in c.resume(returning: self?.sigueEnUso?(ref) ?? true) }
            }
        }
        Task { [weak self] in
            let resultado: Result<String, Error>
            do {
                resultado = .success(try await Self.guardar(from: fuente, to: objetivo, password: contrasena,
                                                            ledger: ledger, sigueEnUso: sigue, renombrada: renombrada))
            } catch {
                resultado = .failure(error)
            }
            self?.enqueue { [weak self] in
                guard let self else { return }
                ocupado = false
                switch resultado {
                case .success(let mensaje):
                    if conUsuario { onUsuarioGuardado?(usuarioEscrito, usuarioAntes, fuente?.account, objetivo.account) }
                    reload(cuenta: objetivo, mensaje: mensaje)
                case .failure(let error):
                    aviso.text = error.localizedDescription
                    validar()
                }
            }
        }
    }

    private static func problemaDeReferencia(_ ref: CredentialRef) -> String? {
        do { try CredentialValidation.validateReference(ref); return nil } catch { return error.localizedDescription }
    }

    private static func guardar(from source: CredentialRef?, to target: CredentialRef, password: String?,
                                ledger: CredentialLedger?, sigueEnUso: @Sendable (CredentialRef) async -> Bool,
                                renombrada: @Sendable () -> Void) async throws -> String {
        try CredentialValidation.validateReference(target)
        if let password { try CredentialValidation.validate(password, for: target) }
        let store = KeychainStore()
        guard let source else {
            guard let password else { throw KeychainError(message: L("la contraseña está vacía")) }
            try await store.createInBackground(password, for: target)
            ledger?.reset(target)
            return L("Guardada ✓ (\(target.account))")
        }
        if source == target {
            if let password {
                try await store.saveInBackground(password, for: target)
                ledger?.reset(target)
            }
            return L("Guardada ✓ (\(target.account))")
        }
        if let ledger, case .probing = ledger.state(of: source) {
            throw KeychainError(message: L("Espera a que termine la autenticación pendiente antes de renombrar"))
        }
        _ = try await CredentialRenamer.renameInBackground(from: source, to: target, password: password, store: store) {
            guard ledger?.copyFailure(from: source, to: target) ?? true else {
                throw KeychainError(message: L("Espera a que termine la autenticación pendiente antes de renombrar"))
            }
        }
        if password != nil { ledger?.reset(target) }
        renombrada()
        if await sigueEnUso(source) {
            return L("Guardada como «\(target.account)». Se conserva «\(source.account)» porque todavía la usa una sesión o configuración externa.")
        }
        do { try await store.deleteInBackground(source) }
        catch { return L("Guardada como «\(target.account)»; no se pudo borrar la entrada anterior: \(error.localizedDescription)") }
        return L("Credencial renombrada: \(target.account)")
    }

    private func desbloquearElegida() {
        guard let ref = origen else { return }
        if ledger?.isBlocked(ref) == true { ledger?.reset(ref) }
        onEstado?(L("🔑 «\(ref.account)» desbloqueada: vuelve a escribirse sola"))
        cargarElegida()
    }

    private func borrarElegida() {
        guard let ref = origen else { return }
        guard pendienteBorrar == ref else {
            pendienteBorrar = ref
            aviso.text = [L("\u{00BF}Borrar \u{00AB}\(ref.account)\u{00BB} del Llavero de Windows?"),
                          usoDe?(ref), L("Las asignaciones que la usen quedarán sin contraseña guardada."),
                          L("No se puede deshacer.")].compactMap { $0 }.joined(separator: "\n")
            return
        }
        pendienteBorrar = nil
        if demo {
            demoCuentas.remove(ref)
            onBorrada?(ref)
            reload(mensaje: L("Credencial borrada"))
            return
        }
        Task { [weak self] in
            do {
                try await KeychainStore().deleteInBackground(ref)
                self?.enqueue { [weak self] in
                    self?.onBorrada?(ref)
                    self?.reload(mensaje: L("Credencial borrada"))
                }
            } catch {
                let mensaje = error.localizedDescription
                self?.enqueue { [weak self] in self?.aviso.text = mensaje }
            }
        }
    }
}
