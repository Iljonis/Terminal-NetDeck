import Foundation
import NetDeckCore
import WinSDK
import WinUI

/// El gestor de sesiones del Mac (`SessionEditor`): a la izquierda, las sesiones por grupos; a la derecha, la elegida o la
/// importación. Lo que se edita y lo que se puede hacer con ello está en `SessionDraft` (núcleo): aquí sólo se pinta. Hay
/// dos: la hoja (Ctrl+Mayús+E) y el de Ajustes (`embebido`: llena la sección y no lleva «Cerrar»).
/// // no verificado en Windows
@MainActor
final class GestorSesiones {
    let draft = SessionDraft()
    unowned let app: NetDeckWindows
    let arrastre = ArrastreOrden(horizontal: false)
    var view: ScrollViewer { hoja.view }

    private let embebido: Bool
    private let hoja = HojaConLista()
    private lazy var pintor = Pintor { [weak self] in self?.pintarTodo() }
    private var filtro = ""
    /// Hay una acción en curso: los clics seguidos no la repiten.
    private var ocupado = false
    var masOpciones = false
    /// Los puertos COM de ahora (se buscan al abrir y con ↻).
    var puertos: [String] = []
    var f = Formulario()

    // (se hacen de nuevo cada vez que se abre, con el tema de entonces)
    private var buscar: CampoBuscar?
    private var deLaElegida: [Button] = []
    private var derecha = ScrollViewer()
    private var importador: ImportadorSesiones?
    private var neones: [BotonNeon] = []
    private var conectar, soloGuardar, guardarYConectar: BotonNeon?

    /// Lo que obliga a hacer de nuevo la parte de la derecha; lo demás se repinta.
    private struct Forma: Equatable {
        var importando = false
        var sesion: Foundation.UUID?
        var tipo: SessionProfile.Transport?
        var todo = false
    }
    private var forma: Forma?

    init(_ app: NetDeckWindows, embebido: Bool = false) {
        self.app = app
        self.embebido = embebido
        arrastre.elementos = { [weak self] in self?.hoja.arrastrables ?? [] }
        arrastre.zona = { [weak self] in self?.hoja.lista }
        arrastre.alSoltar = { [weak self] desde, sobre in
            if let desde = desde.base as? Foundation.UUID, let sobre = sobre.base as? Foundation.UUID { self?.draft.drop(desde, onto: sobre) }
        }
    }

    // MARK: - lo que llama la ventana

    /// Lee las sesiones y se pinta; false si el archivo no se puede leer (el motivo ya está en el aviso).
    func mostrar(_ foco: SessionDraft.Focus? = nil) -> Bool {
        guard let archivo = app.archivoEditable() else { return false }
        puertos = SerialLine.devices()
        filtro = ""
        masOpciones = false
        draft.load(archivo, focus: foco)
        montar()
        return true
    }

    /// Lo que no es del borrador (Ajustes, contraseñas, favoritas) ha cambiado.
    func repintar() { if view.visibility == .visible { pintor.ya() } }

    /// Ctrl+S: en la hoja, guardar y conectar; en Ajustes, sólo guardar: se sigue editando.
    func atajoGuardar() {
        guard (embebido ? soloGuardar : guardarYConectar)?.encendido == true else { return }
        una { [weak self] in self?.guardar(conectando: self?.embebido == false) }
    }

    func cerrar() {
        Task { @MainActor [weak self] in if await self?.salir() == true { self?.app.showPanel(nil) } }
    }

    /// Antes de cerrar la hoja o de salir de la sección de Ajustes: con cambios, guardar, descartar o quedarse.
    func salir() async -> Bool {
        await draft.leave(host) {
            await Pregunta.principal.run(L("Hay cambios sin guardar"), botones: [L("Guardar"), L("Descartar"), L("Cancelar")],
                                         id: "Sesiones_Pregunta").boton
        }
    }

    // MARK: - armazón

    /// Todos los controles de nuevo, con el tema de ahora; lo que se está editando sigue igual.
    func montar() {
        let e = EstiloMac.actual
        let buscar = CampoBuscar(L("Filtrar"), id: "Gestor_Filtrar")
        buscar.caja.text = filtro
        buscar.vestir(e)
        buscar.caja.textChanged.addHandler { [weak self] origen, _ in
            guard let self, let texto = (origen as? TextBox)?.text, texto != filtro else { return }
            filtro = texto
            pintor.ya()
        }
        self.buscar = buscar
        derecha = ScrollViewer()
        derecha.verticalScrollBarVisibility = .auto
        derecha.horizontalScrollBarVisibility = .disabled
        (forma, importador) = (nil, nil)

        let conectar = BotonNeon(L("Conectar"), glifo: Glifo.conectar, tinte: e.tema.accent2, estilo: e, id: "Editor_Conectar") { [weak self] in
            self?.una { [weak self] in if let self { draft.connect(host) } }
        }
        ToolTipService.setToolTip(conectar.boton, L("Abre la sesión tal como está, sin guardar los cambios"))
        let guardar = BotonNeon(L("Guardar"), glifo: Glifo.hecho, tinte: e.tema.accent, estilo: e, id: "Editor_Guardar") { [weak self] in
            self?.una { [weak self] in self?.guardar(conectando: false) }
        }
        ToolTipService.setToolTip(guardar.boton, L("Guarda los cambios sin abrir ninguna pestaña"))
        let ambas = BotonNeon(L("Guardar y conectar"), glifo: Glifo.conectar, tinte: e.tema.good, estilo: e,
                              id: "Editor_GuardarConectar") { [weak self] in
            self?.una { [weak self] in self?.guardar(conectando: true) }
        }
        (self.conectar, soloGuardar, guardarYConectar) = (conectar, guardar, ambas)
        let cerrar: [FrameworkElement] = embebido ? [] : [e.boton(L("Cerrar"), id: "Editor_Cancelar") { [weak self] in self?.cerrar() }]
        hoja.montar(e, titulo: L("SESIONES"), ancho: 300, filtro: buscar.view, barra: barra(e), detalle: derecha,
                    pie: cerrar + [conectar.vista, guardar.vista, ambas.vista], ruta: app.rutaSesiones, id: "Gestor_Estado")
        pintor.ya()
    }

    private func barra(_ e: EstiloMac) -> Grid {
        let nueva = e.botonIcono(Glifo.mas, ayuda: L("Nueva sesión"), id: "Gestor_Nueva") { [weak self] in
            self?.una { [weak self] in if let self { draft.add(to: draft.session?.group) } }
        }
        deLaElegida = [
            e.botonIcono(Glifo.duplicar, ayuda: L("Duplicar"), id: "Gestor_Duplicar") { [weak self] in
                self?.una { [weak self] in self?.draft.duplicate() }
            },
            e.botonIcono(Glifo.papelera, ayuda: L("Borrar"), id: "Gestor_Borrar") { [weak self] in
                self?.una { [weak self] in self?.borrar() }
            },
            e.botonIcono(Glifo.flechaArriba, ayuda: L("Subir (dentro de su grupo)"), id: "Gestor_Subir") { [weak self] in self?.draft.move(-1) },
            e.botonIcono(Glifo.flechaAbajo, ayuda: L("Bajar (dentro de su grupo)"), id: "Gestor_Bajar") { [weak self] in self?.draft.move(1) },
        ]
        let exportar = e.botonSuelto(Glifo.subir, L("Exportar (sin contraseñas)"), id: "Gestor_Exportar") {}
        exportar.flyout = MenuTema.alAbrir { [weak self] in self?.opcionesExportar() ?? [] }
        let importar = e.botonIcono(Glifo.importar, ayuda: L("SecureCRT, MobaXterm, PuTTY, electerm, CSV, un ssh_config o un JSON exportado"),
                                    id: "Gestor_Importar", tinte: e.acento2) { [weak self] in self?.draft.importing = true }
        return PiezasExplorador.enFila([(.star, [e.enLinea([nueva] + deLaElegida, separacion: 6)]),
                                        (.auto, [e.enLinea([exportar, importar], separacion: 6)])])
    }

    private func pintarTodo() {
        let s = draft.session
        hoja.contar(draft.file.sessions.count, sinGuardar: draft.dirty)
        hoja.listar(partes())
        for b in deLaElegida { EstiloMac.activar(b, s != nil) }
        pintarDerecha(s)
        let problemas = draft.file.problems(), guardando = draft.gate.saving
        hoja.decir(problemas.first ?? draft.message, problema: !problemas.isEmpty)
        conectar?.encendido = !guardando && s.map { EditableSession.isValidName($0.name) } == true
        soloGuardar?.encendido = !guardando && problemas.isEmpty && draft.dirty
        soloGuardar?.activo = draft.dirty
        guardarYConectar?.encendido = !guardando && problemas.isEmpty && s != nil
    }

    // MARK: - lista

    private func partes() -> [HojaConLista.Parte] {
        draft.file.groups.flatMap { grupo -> [HojaConLista.Parte] in
            let suyas = draft.matching(filtro, in: grupo)
            guard !suyas.isEmpty else { return [] }
            let clave = draft.file.groupCredentials[grupo] ?? ""
            return [.otra(clave: "\(grupo)\n\(clave)") { [weak self] in self?.cabecera(grupo, clave) ?? Grid() }] + suyas.map(fila)
        }
    }

    private func cabecera(_ grupo: String, _ clave: String) -> Grid {
        let e = EstiloMac.actual
        let nombre = EstiloMac.letra(grupo.uppercased(), tamano: 10, peso: 700, color: e.acento2)
        nombre.characterSpacing = e.espaciado(10, 2)
        nombre.maxWidth = 190
        let llave = EstiloMac.icono(clave.isEmpty ? "" : Glifo.llave, tamano: 8, color: e.aviso)
        ToolTipService.setToolTip(llave, L("Contraseña del grupo: \(clave)"))
        llave.visibility = clave.isEmpty ? .collapsed : .visible
        let raya = Border()
        raya.height = 1
        raya.background = EstiloMac.pincel(e.tema.accent2, alfa: 0.25)
        raya.margin = Thickness(left: 6, top: 0, right: 0, bottom: 0)
        let menu = e.botonSuelto(Glifo.masOpciones, L("Grupo «\(grupo)»"), id: "Gestor_Grupo_\(grupo)", color: e.apagado) {}
        menu.flyout = MenuTema.alAbrir { [weak self] in self?.opcionesGrupo(grupo) ?? [] }
        let g = PiezasExplorador.enFila([(.auto, [e.enLinea([nombre, llave], separacion: 6)]), (.star, [raya]), (.auto, [menu])])
        g.margin = Thickness(left: 6, top: 8, right: 0, bottom: 0)
        return g
    }

    private func opcionesGrupo(_ grupo: String) -> [MenuTema.Entrada] {
        let clave = draft.file.groupCredentials[grupo] ?? ""
        func poner(_ nombre: String, _ texto: String) -> MenuTema.Entrada {
            .opcion(texto, elegida: nombre == clave) { [weak self] in
                self?.draft.file.setGroupCredential(nombre.isEmpty ? nil : nombre, for: grupo)
            }
        }
        return [
            .orden(L("Nueva sesión en «\(grupo)»")) { [weak self] in self?.draft.add(to: grupo) },
            .orden(L("Renombrar grupo…")) { [weak self] in self?.renombrar(grupo) },
            .orden(L("Exportar el grupo (JSON)…")) { [weak self] in self?.exportar([grupo], csv: false) },
            .orden(L("Exportar el grupo (CSV)…")) { [weak self] in self?.exportar([grupo], csv: true) },
            .submenu(L("Contraseña del grupo"),
                     con: [poner("", L("(ninguna)"))] + SessionDraft.namedAccounts(app.credenciales.accounts).map { poner($0, $0) }),
            .separador,
            .orden(L("Quitar el grupo (sus sesiones pasan a General)")) { [weak self] in self?.draft.file.removeGroup(grupo) },
        ]
    }

    private func fila(_ s: EditableSession) -> HojaConLista.Parte {
        let alArrancar = app.settings.sesionInicio == s.name, favorita = app.favoritas.contains(s.name)
        let glifo = s.kind.glifo(conSalto: !s.jump.isEmpty)
        return .fila(clave: "\(s.id)\(glifo)\(alArrancar)\(favorita)", dato: s.id, s.displayName, s.endpoint(here: L("Este equipo")),
                     elegida: s.id == draft.selected) { [weak self] in
            let e = EstiloMac.actual
            var marcas: [TextBlock] = []
            if alArrancar {
                let encendido = EstiloMac.icono(Glifo.encendido, tamano: 9, color: e.aviso)
                ToolTipService.setToolTip(encendido, L("Se abre al arrancar (Ctrl+Alt+K)"))
                marcas.append(encendido)
            }
            if favorita { marcas.append(EstiloMac.icono(Glifo.estrella, tamano: 9, color: e.aviso)) }
            let id = s.id
            let fila = HojaConLista.Fila(glifo, detras: e.enLinea(marcas), conColor: marcas, id: "Gestor_Sesion_\(s.name)") { [weak self] in
                if let self, !arrastre.acabaDeArrastrar { draft.choose(id) }
            }
            fila.boton.contextFlyout = MenuTema.alAbrir { [weak self] in self?.opcionesSesion(id) ?? [] }
            return fila
        }
    }

    private func opcionesSesion(_ id: Foundation.UUID) -> [MenuTema.Entrada] {
        func orden(_ titulo: String, _ accion: @escaping (GestorSesiones) -> Void) -> MenuTema.Entrada {
            .orden(titulo) { [weak self] in
                self?.draft.selected = id
                if let self { accion(self) }
            }
        }
        return [orden(L("Subir")) { $0.draft.move(-1) }, orden(L("Bajar")) { $0.draft.move(1) }, .separador,
                orden(L("Duplicar")) { $0.draft.duplicate() }, orden(L("Borrar")) { $0.borrar() }]
    }

    private func opcionesExportar() -> [MenuTema.Entrada] {
        let grupos = draft.file.groups
        return [.orden(L("Todas (JSON)…")) { [weak self] in self?.exportar(nil, csv: false) },
                .orden(L("Todas (CSV)…")) { [weak self] in self?.exportar(nil, csv: true) }]
            + (grupos.isEmpty ? [] : [.separador])
            + grupos.map { g in .orden(L("Grupo «\(g)» (JSON)…")) { [weak self] in self?.exportar([g], csv: false) } }
    }

    // MARK: - a la derecha

    private func pintarDerecha(_ s: EditableSession?) {
        let nueva = Forma(importando: draft.importing, sesion: s?.id, tipo: s?.kind, todo: masOpciones || s?.hasAdvanced == true)
        if nueva != forma {
            // (con la misma sesión, donde estaba; con otra, desde arriba)
            let alto = nueva.sesion == forma?.sesion && nueva.importando == forma?.importando ? derecha.verticalOffset : 0
            // (y el foco, en el mismo control: al quitarlo de la pantalla saltaba a «Cerrar»)
            let conFoco = nueva.sesion == forma?.sesion ? Self.control(en: derecha) { $0.focusState != .unfocused } : nil
            let foco = conFoco.map { (id: AutomationProperties.getAutomationId($0), como: $0.focusState) }
            forma = nueva
            (importador, neones) = (nil, [])
            // (la importación lleva su propia lista: se queda con el alto de la hoja)
            derecha.verticalScrollBarVisibility = nueva.importando ? .disabled : .auto
            if nueva.importando {
                let importador = ImportadorSesiones(draft)
                self.importador = importador
                derecha.content = importador.vista
            } else {
                derecha.content = s.map(formulario) ?? vacio()
            }
            if let foco, !foco.id.isEmpty {
                try? derecha.updateLayout()
                _ = try? Self.control(en: derecha) { AutomationProperties.getAutomationId($0) == foco.id }?.focus(foco.como)
            }
            _ = try? derecha.changeView(nil, alto, nil, true)
        }
        if s != nil { f.pintar() }
    }

    private static func control(en raiz: DependencyObject, donde vale: (Control) -> Bool) -> Control? {
        if let control = raiz as? Control, vale(control) { return control }
        for i in 0..<max(0, VisualTreeHelper.getChildrenCount(raiz)) {
            if let hijo = VisualTreeHelper.getChild(raiz, i), let control = control(en: hijo, donde: vale) { return control }
        }
        return nil
    }

    private func vacio() -> StackPanel {
        let e = EstiloMac.actual
        let nueva = BotonNeon(L("Nueva sesión"), glifo: Glifo.mas, tinte: e.tema.accent, estilo: e, id: "Gestor_VacioNueva") { [weak self] in
            self?.una { [weak self] in self?.draft.add(to: nil) }
        }
        let importar = BotonNeon(L("Importar"), glifo: Glifo.importar, tinte: e.tema.accent2, estilo: e, id: "Gestor_VacioImportar") { [weak self] in
            self?.draft.importing = true
        }
        neones = [nueva, importar]
        let p = StackPanel()
        p.spacing = 14
        p.verticalAlignment = .center
        for x in [EstiloMac.icono(Glifo.servidor, tamano: 34, color: e.acento2),
                  EstiloMac.letra(L("Elige una sesión o crea una nueva"), tamano: 13, color: e.apagado),
                  e.enLinea([nueva.vista, importar.vista])] as [FrameworkElement] {
            x.horizontalAlignment = .center
            p.children.append(x)
        }
        return p
    }

    // MARK: - acciones

    var host: SessionDraft.Host {
        .init(store: { [app] in await app.guardarSesiones($0) }, sessions: { [app] in app.sessions },
              open: { [app] in _ = app.openProfile($0) }, openUnsaved: { [app] in _ = app.open($0) },
              finish: { [app] in app.showPanel(nil) })
    }

    private func guardar(conectando: Bool) {
        Task { @MainActor [weak self] in if let self { await draft.save(connect: conectando, host) } }
    }

    /// Una acción a la vez: los clics seguidos (crear, borrar, guardar, conectar…) no la repiten.
    private func una(_ accion: @escaping () -> Void) {
        guard !ocupado else { return }
        ocupado = true
        accion()
        Task { @MainActor [weak self] in
            try? await Task.sleep(for: .milliseconds(300))
            self?.ocupado = false
        }
    }

    private func borrar() {
        guard let s = draft.session else { return }
        Task { @MainActor [weak self] in
            guard await Pregunta.principal.confirmar(
                L("¿Borrar la sesión «\(s.displayName)»?"),
                L("Se quita al pulsar «Guardar» (queda una copia en ssh_config.anterior). Su contraseña del Llavero no se toca."),
                ok: L("Borrar"), destructivo: true, id: "BorrarSesion") else { return }
            self?.draft.remove(s.id)
        }
    }

    private func renombrar(_ grupo: String) {
        Task { @MainActor [weak self] in
            guard let nuevo = await Pregunta.principal.pedir(L("Renombrar el grupo «\(grupo)»"), valor: grupo, id: "RenombrarGrupo"),
                  !nuevo.isEmpty, nuevo != grupo else { return }
            self?.draft.file.renameGroup(grupo, to: nuevo)
        }
    }

    private func exportar(_ grupos: Set<String>?, csv: Bool) {
        draft.export(groups: grupos, csv: csv) { nombre in
            GetActiveWindow().flatMap {
                SelectorArchivos.guardar(titulo: L("Exportar…"), tipo: csv ? "CSV" : "JSON", patron: csv ? "*.csv" : "*.json",
                                         nombre: nombre, owner: $0)
            }
        }
    }
}

extension SessionProfile.Transport {
    /// Icono de la lista: el de su tipo (ssh con salto, con la flecha).
    func glifo(conSalto: Bool) -> String {
        switch self {
        case .ssh: conSalto ? Glifo.salto : Glifo.terminal
        case .telnet: Glifo.red
        case .sftp: Glifo.carpeta
        case .ftp: Glifo.disco
        case .serial: Glifo.serie
        case .local: Glifo.terminal
        }
    }
}
