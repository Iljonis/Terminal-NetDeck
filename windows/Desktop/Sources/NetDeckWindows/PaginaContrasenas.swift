import Foundation
import NetDeckCore
import WinUI

/// Ajustes → Contraseñas (`PasswordSettings` del Mac): las guardadas, qué se hace al conectar y la de los equipos que no
/// tienen una propia. // no verificado en Windows
final class PaginaContrasenas: PaginaAjustes {
    private var filtro = ""
    private var mensaje = ""
    /// La recién creada, mientras no haya predeterminada: un clic y ya se usa en los equipos.
    private var ofrecida: String?
    /// «De usuario y equipo», desplegadas.
    private var conEquipos = false
    private var buscar: CampoBuscar?
    private lazy var pintor = Pintor { [weak self] in self?.f.pintar() }

    override func pintar() { pintor.ya() }

    override func rellenar() {
        guardadas()
        f.apartado(L("Al conectar"), [
            interruptor(L("Poner mi contraseña guardada al conectar"), id: "Contrasenas_Automatica", \.contrasenaAutomatica),
            interruptor(L("Ofrecer guardar la que escribo yo"), id: "Contrasenas_OfrecerGuardar", \.ofrecerGuardar),
            f.e.fila(L("Cuando un equipo pide contraseña"), f.desplegable(L("Cuando un equipo pide contraseña"), id: "Contrasenas_Modo", {
                [(.autoType, L("Ponerla sola")), (.suggest, L("Preguntarme antes (sale un botón)")), (.off, L("No hacer nada"))]
            }, enlace(\.modoClaveEquipo))),
        ], pie: L("Sólo la del mismo usuario que piden. Si escribes tú la de una sesión y entra, te pregunta si la guardas (no la de un ssh que lanzas desde ella). Los códigos de un solo uso, siempre a mano."))
        porDefecto()
        f.alPintar { [weak self] in if let self { vista.isEnabled = !app.credenciales.editing } }
    }

    // MARK: - las guardadas

    private struct Fila: Equatable {
        var ref: CredentialRef
        var detalle: String
        var bloqueada, pendiente: Bool
    }

    private struct Guardadas: Equatable {
        var error, vacia: String?
        var conNombre: [Fila] = []
        var deEquipo: [Fila] = []
        var desplegadas = false
        var mensaje = ""
        var ofrecida: String?
    }

    private func guardadas() {
        let e = f.e, buscar = CampoBuscar(L("Buscar"), id: "Contrasenas_Buscar")
        buscar.caja.text = filtro
        buscar.vestir(e)
        buscar.caja.textChanged.addHandler { [weak self] origen, _ in
            guard let self, let texto = (origen as? TextBox)?.text, texto != filtro else { return }
            filtro = texto
            pintar()
        }
        self.buscar = buscar
        let nueva = e.boton(L("Nueva…"), id: "Contrasenas_Nueva") { [weak self] in self?.editar(nil) }
        let arriba = PiezasExplorador.enFila([(.star, [buscar.view]), (.auto, [nueva])])
        arriba.columnSpacing = 8
        let lista = f.lista({ [weak self] in self?.datos() ?? .init() }, { [weak self] in self?.filas($0) ?? [] })
        f.apartado(L("Contraseñas"), [arriba], lista: lista,
                   pie: L("Guarda aquí cada usuario con su contraseña y elígelo en los equipos que lo usen. Si la contraseña cambia, la cambias sólo aquí."))
    }

    private func datos() -> Guardadas {
        let centro = app.credenciales, uso = CredentialUsage(app), ledger = app.ledgerClaves
        let vistas = centro.accounts.filter { filtro.isEmpty || $0.account.localizedCaseInsensitiveContains(filtro) }
        func filas(_ tipo: CredentialRef.Service) -> [Fila] {
            vistas.filter { $0.service == tipo }.map { ref in
                let pendiente = if case .probing = ledger.state(of: ref) { true } else { false }
                return Fila(ref: ref, detalle: uso.detail(ref), bloqueada: centro.blocked.contains(ref), pendiente: pendiente)
            }
        }
        let vacia = !vistas.isEmpty || centro.loading ? nil
            : centro.accounts.isEmpty ? L("Todavía no has guardado ninguna. Pulsa «Nueva…».") : L("Sin coincidencias")
        return Guardadas(error: centro.error, vacia: vacia, conNombre: filas(.named), deEquipo: filas(.device), desplegadas: conEquipos,
                         mensaje: mensaje, ofrecida: ajustes.clavePorDefecto.isEmpty ? ofrecida : nil)
    }

    private func filas(_ d: Guardadas) -> [FrameworkElement] {
        let e = f.e
        var filas: [FrameworkElement] = []
        if let error = d.error {
            let aviso = f.nota(error)
            aviso.foreground = e.aviso
            filas.append(f.nota(aviso, con: e.boton(L("Recargar"), id: "Contrasenas_Recargar") { [app] in app.credenciales.refresh() }))
        }
        if let vacia = d.vacia { filas.append(f.nota(vacia)) }
        filas += d.conNombre.map(fila)
        if !d.deEquipo.isEmpty {
            filas.append(desplegar(L("De usuario y equipo (\(String(d.deEquipo.count)))"), d.desplegadas))
            if d.desplegadas { filas += d.deEquipo.map(fila) }
        }
        if !d.mensaje.isEmpty {
            let dicho = e.parrafo(d.mensaje, tamano: 11)
            AutomationProperties.setAutomationId(dicho, "Contrasenas_Mensaje")
            filas.append(dicho)
        }
        if let nombre = d.ofrecida {
            let usar = e.boton(L("Usar como predeterminada"), id: "Llavero_Predeterminada") { [weak self] in self?.predeterminada(nombre) }
            usar.horizontalAlignment = .left
            filas.append(usar)
        }
        return filas
    }

    private func fila(_ x: Fila) -> FrameworkElement {
        let e = f.e, ref = x.ref
        let icono = EstiloMac.icono(ref.service == .named ? Glifo.llave : Glifo.servidor, tamano: 13, color: e.texto)
        let detalle = e.parrafo(x.detalle, tamano: 10.5, apagado: true)
        detalle.maxLines = 2
        detalle.textTrimming = .characterEllipsis
        let textos = StackPanel()
        textos.spacing = 2
        textos.children.append(e.recortado(EstiloMac.letra(ref.account, tamano: 12, color: e.texto), porElCentro: true))
        textos.children.append(detalle)
        var botones: [FrameworkElement] = []
        if x.bloqueada {
            botones.append(e.boton(L("Desbloquear"), id: "Llavero_Desbloquear") { [app] in app.desbloquear(ref) })
        } else if x.pendiente {
            let soltar = e.boton(L("Restablecer pendiente"), id: "Contrasenas_Restablecer") { [weak self] in
                self?.app.credenciales.releasePending(ref)
                self?.pintar()
            }
            ToolTipService.setToolTip(soltar, L("Úsalo sólo si el login pendiente ya terminó. No cambia la contraseña guardada."))
            botones.append(soltar)
        }
        let cambiar = e.boton(L("Cambiar…"), id: "Contrasenas_Cambiar") { [weak self] in self?.editar(ref) }
        ToolTipService.setToolTip(cambiar, L("Cambiar el nombre o la contraseña"))
        botones += [cambiar, e.botonSuelto(Glifo.papelera, L("Borrar"), id: "Contrasenas_Borrar", color: EstiloMac.pincel(e.tema.bad)) { [weak self] in
            self?.borrar(ref)
        }]
        let g = PiezasExplorador.enFila([(.auto, [icono]), (.star, [textos]), (.auto, [e.enLinea(botones)])])
        g.columnSpacing = 8
        icono.verticalAlignment = .center
        return g
    }

    /// `DisclosureGroup`.
    private func desplegar(_ titulo: String, _ abiertas: Bool) -> Button {
        let e = f.e, b = Button()
        e.plano(b)
        b.content = e.enLinea([EstiloMac.icono(abiertas ? Glifo.flechaAbajo : Glifo.flechaDerecha, tamano: 9, color: e.apagado),
                               EstiloMac.letra(titulo, tamano: 12, color: e.texto)])
        b.horizontalContentAlignment = .left
        b.padding = Thickness(left: 0, top: 0, right: 0, bottom: 0)
        AutomationProperties.setName(b, titulo)
        AutomationProperties.setAutomationId(b, "Contrasenas_DeEquipos")
        b.click.addHandler { [weak self] _, _ in
            self?.conEquipos.toggle()
            self?.pintar()
        }
        return b
    }

    // MARK: - por defecto

    private func porDefecto() {
        let e = f.e, titulo = L("Contraseña para los equipos que no tengan una propia")
        let cual = f.desplegable(titulo, id: "Contrasenas_PorDefecto", { [app] in
            let nombres = app.credenciales.names, ahora = app.settings.clavePorDefecto
            let falta = ahora.isEmpty || nombres.contains(ahora) ? [] : [(ahora, L("\(ahora) (no está en el Llavero)"))]
            return [("", L("Ninguna (preguntarme)"))] + falta + nombres.map { ($0, "🔑 \($0)") }
        }, enlace(\.clavePorDefecto))
        let nueva = e.boton(L("Nueva…"), id: "Contrasenas_NuevaPorDefecto") { [weak self] in self?.editar(nil) }
        let cambiar = e.boton(L("Editar credencial…"), id: "Contrasenas_Editar") { [weak self] in
            if let self { editar(.named(ajustes.clavePorDefecto)) }
        }
        cambiar.horizontalAlignment = .left
        f.alPintar { [app] in
            let nombre = app.settings.clavePorDefecto
            cambiar.visibility = nombre.isEmpty ? .collapsed : .visible
            cambiar.isEnabled = app.credenciales.contains(.named(nombre))
        }
        f.apartado(L("Por defecto"), [
            e.fila(titulo, e.enLinea([cual, nueva])),
            f.nota { [app] in
                app.settings.credencialPorDefecto.map { L("Se pone sola en los equipos que pidan el usuario «\($0.user)».") }
            },
            f.nota(e.aviso) { [app] in
                app.settings.clavePorDefecto.isEmpty || app.settings.credencialPorDefecto != nil ? nil
                    : L("Para que se ponga sola, escribe su usuario en «Editar credencial…».")
            },
            cambiar,
        ], pie: L("Sólo se usa cuando el equipo pide ese mismo usuario. Si has elegido otra en una sesión, manda la de la sesión."))
    }

    private func predeterminada(_ nombre: String) {
        app.cambiarAjustes { $0.clavePorDefecto = nombre }
        if let d = ajustes.credencialPorDefecto {
            mensaje = L("Se usará en los equipos que pidan el usuario «\(d.user)» y no tengan contraseña propia.")
        }
        ofrecida = nil
        pintar()
    }

    // MARK: - acciones

    private func editar(_ ref: CredentialRef?) {
        app.nuevaCredencial(.init(ref: ref, namedOnly: ref == nil)) { [weak self] destino, resultado in
            self?.mensaje = resultado
            self?.ofrecida = ref == nil && destino.service == .named ? destino.account : nil
            self?.pintar()
        }
    }

    private func borrar(_ ref: CredentialRef) {
        Task { @MainActor [weak self, app] in
            guard await Pregunta.principal.confirmar(L("¿Borrar «\(ref.account)» del Llavero?"), CredentialUsage(app).deletion(ref),
                                                     ok: L("Borrar"), destructivo: true, id: "BorrarClave") else { return }
            do { try await app.credenciales.delete(ref, in: app) } catch {
                self?.mensaje = error.localizedDescription
                self?.pintar()
            }
        }
    }
}
