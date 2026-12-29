import NetDeckCore
import WinUI

/// Lo común de las dos hojas del Llavero: las cajas de la contraseña, lo que falta o ha fallado y un guardado que no se
/// repite. Los secretos se vacían al empezar a guardar. // no verificado en Windows
@MainActor
class HojaClave {
    let view = ScrollViewer()
    unowned let app: NetDeckWindows
    fileprivate var e = EstiloMac.actual
    fileprivate var error = ""
    fileprivate var guardando = false
    fileprivate var aceptar = Button()
    /// Las cajas de una vez anterior avisan tarde de su texto: sólo cuentan las de ahora.
    private var turno = 0
    private var secretos: [PasswordBox] = []

    init(_ app: NetDeckWindows) {
        self.app = app
        view.verticalScrollBarVisibility = .disabled
        view.verticalScrollMode = .disabled
        view.horizontalScrollBarVisibility = .disabled
        view.visibility = .collapsed
        view.keyDown.addHandler { [weak self] _, args in
            guard let args, args.key == .enter else { return }
            args.handled = true
            self?.guardar()
        }
    }

    func cancelar() {
        if guardando { return }
        for caja in secretos { caja.password = "" }             // (y con ellas, lo escrito en el formulario)
        app.mostrarSubhoja(nil)
    }

    fileprivate func guardar() {}
    fileprivate func pintar() {}

    /// Todo de nuevo, con el tema de ahora: el formulario, que se desplaza, y el pie con «Cancelar» y el que acepta.
    fileprivate func empezar() -> StackPanel {
        turno += 1
        e = EstiloMac.actual
        secretos = []
        let f = StackPanel()
        f.spacing = 18
        f.padding = Thickness(left: 18, top: 18, right: 18, bottom: 18)
        return f
    }

    fileprivate func terminar(_ f: StackPanel, id: String) {
        aceptar = e.boton(L("Guardar"), id: id + "_Guardar") { [weak self] in self?.guardar() }
        let cancelar = e.boton(L("Cancelar"), id: id + "_Cancelar") { [weak self] in self?.cancelar() }
        let pie = e.enLinea([cancelar, aceptar])
        pie.horizontalAlignment = .right
        pie.margin = Thickness(left: 12, top: 12, right: 12, bottom: 12)
        view.content = HojaConLista.enColumna([(HojaConLista.conScroll(f), true), (e.raya(), false), (pie, false)])
        pintar()
    }

    /// Lo que se hace al escribir, si la caja sigue siendo de esta vez.
    fileprivate func alEscribir(_ cambio: @escaping (String) -> Void) -> (String) -> Void {
        let este = turno
        return { [weak self] texto in
            guard let self, turno == este else { return }
            cambio(texto)
            pintar()
        }
    }

    fileprivate func secreto(_ titulo: String, _ valor: String = "", id: String, _ cambio: @escaping (String) -> Void) -> PasswordBox {
        let caja = e.secreto(titulo, valor, id: id, alEscribir(cambio))
        secretos.append(caja)
        return caja
    }

    fileprivate func aviso(_ texto: String, _ color: SolidColorBrush, id: String) -> TextBlock {
        let t = e.parrafo(texto, tamano: 10.5)
        t.foreground = color
        AutomationProperties.setAutomationId(t, id)
        return t
    }

    /// Guarda una vez: con las cajas vacías y la hoja apagada. Si falla, se dice y se queda abierta.
    fileprivate func guardar(_ accion: @escaping @MainActor () async throws -> Void) {
        (guardando, error) = (true, "")
        for caja in secretos { caja.password = "" }
        view.isEnabled = false
        pintar()
        Task { @MainActor [weak self] in
            do { try await accion() } catch { self?.error = error.localizedDescription }
            guard let self else { return }
            guardando = false
            view.isEnabled = true
            pintar()
            if !error.isEmpty { app.recuperarFocoSubhoja() }
        }
    }
}

/// Crear o editar una contraseña guardada (`CredentialEditorSheet` del Mac): cambiar su nombre no exige volver a escribirla.
/// Lo que se puede guardar y sus textos, en `CredentialForm` (núcleo).
final class HojaCredencial: HojaClave {
    private var form = CredentialForm()
    private var acabar: (CredentialRef, String) -> Void = { _, _ in }
    private var avisos = StackPanel()
    private var nombre = TextBox()

    func mostrar(_ form: CredentialForm, _ acabar: @escaping (CredentialRef, String) -> Void) {
        (self.form, self.acabar, error) = (form, acabar, "")
        self.form.fill(from: app.credentialUsers, known: app.credenciales.accounts)
        montar()
    }

    private func montar() {
        let f = empezar()
        var filas: [FrameworkElement] = []
        if form.ref == nil, !form.namedOnly {
            let tipos: Desplegable.Opciones = [(CredentialRef.Service.named.rawValue, L("Para varios equipos")),
                                               (CredentialRef.Service.device.rawValue, L("Sólo para un equipo"))]
            filas.append(e.fila(L("Tipo"), e.desplegable(tipos, form.service.rawValue, nombre: L("Tipo"), id: "Llavero_Tipo") { [weak self] in
                self?.form.service = CredentialRef.Service(rawValue: $0) ?? .named
                self?.montar()
            }))
        }
        @discardableResult
        func campo(_ titulo: String, _ valor: String, _ indicacion: String = "", id: String, _ cambio: @escaping (String) -> Void) -> TextBox {
            let caja = e.campo(valor, indicacion: indicacion, id: id, alEscribir(cambio))
            filas.append(e.fila(titulo, campo: caja, ancho: .infinity))
            return caja
        }
        if form.service == .named {
            if form.askUser {
                campo(L("Usuario"), form.usualUser, L("tu.usuario"), id: "Llavero_Usuario") { [weak self] in self?.form.usualUser = $0 }
            }
            nombre = campo(form.nameTitle, form.name, form.namePrompt, id: "Llavero_Nombre") { [weak self] in self?.form.name = $0 }
        } else {
            campo(L("Usuario"), form.user, id: "Llavero_Usuario") { [weak self] in self?.form.user = $0 }
            campo(L("Equipo"), form.host, "core-01", id: "Llavero_Equipo") { [weak self] in self?.form.host = $0 }
        }
        e.apartado(form.title, filas, pie: form.note, en: f)
        e.apartado(nil, [
            secreto(form.passwordTitle, form.password, id: "Llavero_Clave") { [weak self] in self?.form.password = $0 },
            secreto(L("Escríbela otra vez"), form.repeated, id: "Llavero_ClaveOtraVez") { [weak self] in self?.form.repeated = $0 },
        ], pie: form.passwordNote, en: f)
        avisos = StackPanel()
        f.children.append(avisos)
        terminar(f, id: "Llavero")
    }

    override fileprivate func pintar() {
        nombre.placeholderText = form.namePrompt
        avisos.children.clear()
        let filas = [form.missing.map { aviso($0, e.aviso, id: "Llavero_Falta") },
                     error.isEmpty ? nil : aviso(error, e.mal, id: "Llavero_Error")].compactMap { $0 }
        avisos.visibility = filas.isEmpty ? .collapsed : .visible
        if !filas.isEmpty { e.apartado(nil, filas, en: avisos) }
        aceptar.content = EstiloMac.contenido(guardando ? L("Guardando…") : L("Guardar"))
        aceptar.isEnabled = form.state == .ready
    }

    override fileprivate func guardar() {
        guard !guardando, form.state == .ready else { return }
        let nueva = form
        (form.password, form.repeated) = ("", "")
        guardar { [weak self] in
            guard let self else { return }
            let mensaje = try await app.credenciales.save(nueva, in: app)
            app.mostrarSubhoja(nil)
            acabar(nueva.target, mensaje)
        }
    }
}

/// Cambiar sólo la contraseña de una guardada (`PasswordChangeSheet` del Mac). Dos veces, para no equivocarse.
final class HojaCambioClave: HojaClave {
    private var ref = CredentialRef.named("")
    private var acabar: (String) -> Void = { _ in }
    private var primera = "", segunda = ""
    private var distintas = TextBlock(), fallo = TextBlock()
    private var cajas: [Border] = []

    func mostrar(_ ref: CredentialRef, aviso compartida: String?, _ acabar: @escaping (String) -> Void) {
        (self.ref, self.acabar, primera, segunda, error) = (ref, acabar, "", "", "")
        let f = empezar()
        distintas = aviso(L("No coinciden"), e.aviso, id: "CambioClave_Distintas")
        fallo = aviso("", e.mal, id: "CambioClave_Error")
        var filas: [FrameworkElement] = [
            secreto(L("Contraseña nueva"), id: "CambioClave_Primera") { [weak self] in self?.primera = $0 },
            secreto(L("Escríbela otra vez"), id: "CambioClave_Segunda") { [weak self] in self?.segunda = $0 },
            distintas, fallo,
        ]
        if let compartida { filas.insert(aviso(compartida, e.aviso, id: "CambioClave_Compartida"), at: 0) }
        cajas = Array(e.apartado(existe ? L("Cambiar «\(ref.account)»") : L("Guardar «\(ref.account)»"), filas,
                                 pie: L("Se guarda sólo en el Llavero y se olvida su bloqueo por fallo."), en: f).suffix(4))
        terminar(f, id: "CambioClave")
    }

    private var existe: Bool { app.credenciales.contains(ref) }

    override fileprivate func pintar() {
        fallo.text = error
        guard cajas.count == 4 else { return }
        cajas[2].visibility = segunda.isEmpty || primera == segunda ? .collapsed : .visible
        cajas[3].visibility = error.isEmpty ? .collapsed : .visible
        aceptar.content = EstiloMac.contenido(existe ? L("Sustituir") : L("Guardar"))
        aceptar.isEnabled = !guardando && !primera.isEmpty && primera == segunda
    }

    override fileprivate func guardar() {
        guard !guardando, !primera.isEmpty, primera == segunda else { return }
        let clave = primera
        (primera, segunda) = ("", "")
        guardar { [weak self] in
            guard let self else { return }
            let mensaje = try await app.credenciales.replace(ref, with: clave)
            app.mostrarSubhoja(nil)
            acabar(mensaje)
        }
    }
}
