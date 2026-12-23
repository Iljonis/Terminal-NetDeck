import Foundation
import NetDeckCore
import UWP
import WinAppSDK
import WinSDK
import WinUI

// Los menús de la ventana, con las opciones, los textos y el orden de los del Mac: la barra de menús (`NetDeckCommands`),
// los iconos (`TopBar`), la pestaña (`SessionTabMenu`), la lista de sesiones (`Sidebar`) y los botones (`Buttons`).
extension NetDeckWindows {
    typealias Opcion = MenuTema.Entrada

    /// Con un panel o el asistente delante, como `modalOpen` del Mac: se apaga lo que cambia de panel o toca pestañas.
    var modal: Bool { hayEmergente || hayAsistente || MainActor.assumeIsolated { credenciales.renaming } }

    /// Un menú de la ventana. Al cerrarse, el teclado vuelve al terminal: WinUI se lo da al botón.
    func menu(ancho: Double = 210, hacia lado: FlyoutPlacementMode = .bottomEdgeAlignedLeft, amplio: Bool = false,
              _ opciones: @escaping (NetDeckWindows) -> [Opcion]) -> Flyout {
        let menu = MenuTema.alAbrir(ancho: ancho, hacia: lado, amplio: amplio) { [weak self] in self.map(opciones) ?? [] }
        menu.closed.addHandler { [weak self] _, _ in self?.volverAlTerminal() }
        return menu
    }

    func volverAlTerminal() {
        guard !modal, let selected, selected.barraBuscar?.tieneTeclado != true else { return }
        focusTerminal()
    }

    /// El hueco de la ✓ en los menús que la llevan: puesta o vacío, para que los textos queden en línea.
    private func marca(_ si: Bool) -> String { si ? Glifo.hecho : "" }

    func cambiarAjustes(_ cambio: (inout AjustesTerminal) -> Void) {
        var nuevos = settings
        cambio(&nuevos)
        saveAjustes(nuevos)
    }

    // MARK: - barra de menús

    func prepararBarraMenus() {
        let menus: [(String, String, (NetDeckWindows) -> [Opcion])] = [
            ("Terminal NetDeck", "App", { $0.opcionesApp() }),
            (L("Archivo"), "Archivo", { $0.opcionesArchivo() }),
            (L("Edición"), "Edicion", { $0.opcionesEdicion() }),
            (L("Visualización"), "Visualizacion", { $0.opcionesVisualizacion() }),
            (L("Terminal"), "Terminal", { $0.opcionesTerminal() }),
            (L("Herramientas"), "Herramientas", { $0.opcionesHerramientas() }),
            (L("Ventana"), "Ventana", { $0.opcionesVentana() }),
            (L("Ayuda"), "Ayuda", { $0.opcionesAyuda() }),
        ]
        barraMenus.preparar(estilo, menus.map { titulo, id, opciones in
            (titulo, "Menu_" + id, { [weak self] in self.map(opciones) ?? [] })
        })
    }

    private func opcionesApp() -> [Opcion] {
        [.orden(L("Acerca de Terminal NetDeck"), activa: !modal) { self.showAcercaDe() },
         .separador,
         .orden(L("Ajustes…"), tecla: "Ctrl+,", activa: !modal) { self.showAjustes() },
         .orden(L("Asistente de instalación…"), activa: !modal) { self.showAsistente(markSeen: true) },
         .orden(L("Buscar actualizaciones…"), activa: !modal) { self.checkUpdates() },
         .separador,
         .orden(L("Salir"), tecla: "Alt+F4") { self.pedirCierre() }]
    }

    private func opcionesArchivo() -> [Opcion] {
        let inicio = MainActor.assumeIsolated { sessions.profile(named: settings.sesionInicio) }
        return [
            .orden(L("Nueva ventana"), tecla: "Ctrl+Mayús+N") { self.nuevaVentana() },
            .orden(L("Nueva terminal local"), tecla: "Ctrl+Mayús+T", activa: !modal) { self.open(.local()) },
            .orden(L("Conectar / Salto…"), tecla: "Ctrl+Mayús+K", activa: !modal) { self.showHojaConexion() },
            .orden(L("Abrir la sesión de inicio"), tecla: "Ctrl+Alt+K", activa: !modal && inicio != nil) {
                inicio.map { _ = self.openProfile($0) }
            },
            .orden(L("Sesiones…"), tecla: "Ctrl+Mayús+E", activa: !modal) { self.showGestorSesiones() },
            .separador,
            .orden(L("Cerrar pestaña"), tecla: "Ctrl+Mayús+W", activa: !modal && selected != nil) { self.closeSelected() },
            .orden(L("Cerrar ventana"), tecla: "Alt+F4") { self.pedirCierre() },
        ]
    }

    /// Las del terminal: en un campo de texto, las de siempre de Windows.
    private func opcionesEdicion() -> [Opcion] {
        let vista = vistas[panelActivo], hay = !modal && selected != nil
        return [
            .orden(L("Copiar"), tecla: "Ctrl+Mayús+C", activa: hay && vista.tieneSeleccion) { _ = vista.copiarSeleccion() },
            .orden(L("Pegar"), tecla: "Ctrl+Mayús+V", activa: hay) { self.safePaste() },
            .orden(L("Seleccionar todo"), activa: hay) { vista.seleccionarTodo() },
            .separador,
            .orden(L("Buscar en la salida…"), tecla: "Ctrl+Mayús+F", activa: hay) { self.showTerminalSearch() },
        ]
    }

    private func opcionesVisualizacion() -> [Opcion] {
        let hay = !modal && selected != nil
        var filtro: [Opcion] = [
            .orden(L("Filtro encima del terminal"), marca(settings.filtroActivo), tecla: "Ctrl+Alt+F") {
                self.cambiarAjustes { $0.filtroActivo.toggle() }
            },
        ]
        if contrasteActivo { filtro.append(.nota(L("Ahora apagado por el contraste alto de Windows"))) }
        filtro.append(.separador)
        // (elegir uno lo enciende, como `setScreenFilter` del Mac)
        for (id, nombre) in [(ScreenFilter.automatic, L("Automático (el del tema)"))] + ScreenFilter.allCases.map({ ($0.rawValue, $0.name) }) {
            filtro.append(.orden(nombre, marca(settings.filtro == id)) {
                self.cambiarAjustes { $0.filtro = id; $0.filtroActivo = true }
            })
        }
        return [
            .orden(L("Letra más grande"), "", tecla: "Ctrl++", activa: hay) { self.zoomLetra(1) },
            .orden(L("Letra más pequeña"), "", tecla: "Ctrl+-", activa: hay) { self.zoomLetra(-1) },
            .orden(L("Tamaño de letra normal"), "", tecla: "Ctrl+0", activa: hay) { self.zoomLetra(nil) },
            .separador,
            .submenu(L("Filtro de pantalla"), "", activa: !modal, con: filtro),
            .separador,
            .orden(L("Pantalla completa"), marca(pantallaCompleta), tecla: L("Alt+Intro")) { self.alternarPantallaCompleta() },
        ]
    }

    private func opcionesTerminal() -> [Opcion] {
        let tab = selected, hay = !modal && tab != nil, varias = !modal && terminals.count > 1
        return [
            .orden(L("MultiExec"), marca(multiActivo), tecla: "Ctrl+Mayús+M", activa: !modal) { self.multiExec() },
            .orden(L("Resaltado"), marca(settings.resaltado), tecla: "Ctrl+Mayús+H") {
                self.cambiarAjustes { $0.resaltado.toggle() }
            },
            .separador,
            .orden(L("Reconectar"), "", tecla: "Ctrl+Mayús+R", activa: hay) { tab.map(self.reconectar) },
            .orden(L("Enviar BREAK (consola serie)"), "", activa: hay && tab?.route.transport == .serial && tab?.closed == false) {
                tab?.enviarBreak()
            },
            .orden(L("Clonar pestaña"), "", tecla: "Ctrl+Mayús+D", activa: hay) { tab.map(self.clonar) },
            .orden(L("Mover la pestaña a una ventana nueva"), "", activa: varias) { tab.map(self.detach) },
            .orden(L("Mostrar/ocultar el explorador SFTP"), "", tecla: "Ctrl+Mayús+B",
                   activa: hay && tab.map { SFTPPanel.offers($0.route) } == true) { if let tab { self.alternarLateralSFTP(tab) } },
            .separador,
            .orden(L("Pestaña siguiente"), "", tecla: "Ctrl+Tab", activa: varias) { self.cycleTab(1) },
            .orden(L("Pestaña anterior"), "", tecla: "Ctrl+Mayús+Tab", activa: varias) { self.cycleTab(-1) },
            .submenu(L("Ir a la pestaña"), "", activa: hay, con: (1...9).map { n in
                .orden(n == 9 ? L("Última pestaña") : L("Pestaña \(String(n))"), tecla: "Ctrl+\(n)",
                       activa: TabShortcut.index(n, count: terminals.count) != nil) { self.irAPestana(n) }
            }),
            .orden(L("Mostrar/ocultar sesiones"), marca(settings.listaSesiones), tecla: "Ctrl+Mayús+S") { self.alternarLateral() },
            .separador,
            .orden(L("Cancelar lo automático (Esc)"), "", tecla: "Ctrl+.") { self.cortarTodo() },
            .orden(L("Recargar ssh_config"), "", tecla: "Ctrl+Alt+Mayús+R", activa: !modal) { self.recargarSesiones() },
        ]
    }

    private func opcionesHerramientas() -> [Opcion] {
        let graba = auto { $0.recording } != nil
        return [
         .orden(L("Listas de equipos…"), tecla: "Ctrl+Mayús+L", activa: !modal) { self.mostrarListas() },
         .orden(L("Pegado seguro…"), activa: !modal) { self.pegadoSeguro() },
         .orden(L("Macros…"), tecla: "Ctrl+Alt+M", activa: !modal) { self.showMacros() },
         .orden(L("Túneles SSH…"), tecla: "Ctrl+Alt+T", activa: !modal) { self.showTuneles() },
         .orden(L("Espacios de trabajo…"), tecla: "Ctrl+Alt+E", activa: !modal) { self.showWorkspaces() },
         .orden(graba ? L("Parar la grabación") : L("Grabar macro"), activa: !modal && (graba || selected != nil)) {
             self.auto { $0.toggleRecording() }
         },
         .orden(L("Buscar en todos los registros…"), tecla: "Ctrl+Alt+Mayús+F", activa: !modal) { self.showBuscarRegistros() }]
    }

    private func opcionesVentana() -> [Opcion] {
        let principal = VentanaWin32.principal(), maxima = principal.map { IsZoomed($0) } ?? false
        var opciones: [Opcion] = [
            .orden(L("Minimizar"), "") { principal.map { _ = ShowWindow($0, SW_MINIMIZE) } },
            .orden(maxima ? L("Restaurar") : L("Maximizar"), "", activa: !pantallaCompleta) {
                principal.map { _ = ShowWindow($0, maxima ? SW_RESTORE : SW_MAXIMIZE) }
            },
            .separador,
            .orden(selected.map(titulo) ?? "Terminal NetDeck", Glifo.hecho) {},
        ]
        for suelta in ventanasPestana.values {
            opciones.append(.orden(titulo(suelta.session), "") { try? suelta.window.activate() })
        }
        return opciones
    }

    private func opcionesAyuda() -> [Opcion] {
        [.orden(L("Abrir el registro de depuración")) { DebugLog.flush(); self.abrirRegistro(DebugLog.file) },
         .orden(L("Abrir el registro de errores")) { ErrorLog.flush(); self.abrirRegistro(ErrorLog.file) },
         .orden(L("Carpeta de registros")) { self.abrirRuta(AppPaths.ensure(DebugLog.directory)) }]
    }

    /// Uno que aún no existe se crea vacío: que se abra igual.
    private func abrirRegistro(_ archivo: URL) {
        AppPaths.ensure(archivo.deletingLastPathComponent())
        if !FileManager.default.fileExists(atPath: archivo.path) { ErrorLog.append("", to: archivo) }
        abrirRuta(archivo)
    }

    /// Lo mismo que la ✕ de la ventana: pregunta si hay conexiones abiertas.
    func pedirCierre() {
        if let principal = VentanaWin32.principal() { _ = PostMessageW(principal, UINT(WM_CLOSE), 0, 0) }
    }

    private var pantallaCompleta: Bool { window?.appWindow?.presenter?.kind == .fullScreen }

    func alternarPantallaCompleta() {
        try? window?.appWindow?.setPresenter(pantallaCompleta ? AppWindowPresenterKind.overlapped : .fullScreen)
    }

    // MARK: - iconos de la barra

    /// En el orden y con las ayudas de `TopBar` del Mac; cuáles se ven lo decide `ToolbarLayout`, del núcleo, y el id de
    /// cada uno es su `rawValue`.
    func construirIconos() {
        let e = estilo, barra = settings.barra
        iconos.children.clear()
        iconosBarra = [:]
        pararGrabacion = nil
        func poner(_ cual: ToolbarButton, _ glifo: String, figura: IconoBarra.Figura? = nil, _ ayuda: String,
                   nombre: String? = nil, tinte: SolidColorBrush? = nil, menu: Flyout? = nil,
                   accion: ((NetDeckWindows) -> Void)? = nil) {
            guard barra.isVisible(cual) else { return }
            let boton = Button()
            let icono = e.vestirIcono(boton, glifo, figura: figura, ayuda: ayuda, id: cual.rawValue, tinte: tinte, nombre: nombre)
            boton.flyout = menu
            if let accion { boton.click.addHandler { [weak self] _, _ in if let self { accion(self) } } }
            let halo = Halo(envolviendo: boton)
            iconosBarra[cual] = (boton, icono, halo)
            iconos.children.append(halo.vista)
        }
        let nuevo = Button()
        let iconoNuevo = e.vestirIcono(nuevo, Glifo.mas, ayuda: L("Conectar, terminal local, sesión nueva o una favorita"),
                                       id: "Nuevo", nombre: L("Nuevo"))
        let menuNuevo = menu(ancho: 250, hacia: .bottomEdgeAlignedRight, amplio: true) { $0.opcionesNuevo() }
        menuNuevo.opening.addHandler { _, _ in iconoNuevo.marcar(activo: true) }
        menuNuevo.closed.addHandler { _, _ in iconoNuevo.marcar(activo: false) }
        nuevo.flyout = menuNuevo
        iconos.children.append(nuevo)
        poner(.nuevaLocal, Glifo.terminal, L("Nueva terminal local: tu consola en este equipo (Ctrl+Mayús+T)")) { $0.open(.local()) }
        poner(.pegarSeguro, Glifo.pegar, L("Pegado seguro: revisa líneas peligrosas antes de enviarlas (Ctrl+Mayús+V)")) {
            $0.pegadoSeguro()
        }
        poner(.macros, "", figura: .grabar, L("Macros: grabar lo que escribes para repetirlo"), menu: menu { $0.opcionesMacros() })
        if !barra.isVisible(.macros) {                          // (sin el botón, la grabación en curso se para desde aquí)
            let parar = e.botonIcono("", figura: .grabar, ayuda: L("Parar la grabación"), id: "Macros_PararGrabacion",
                                     tinte: e.mal) { [weak self] in self?.auto { $0.stopRecording() } }
            pararGrabacion = parar
            iconos.children.append(parar)
        }
        poner(.tuneles, Glifo.tuneles, L("Túneles: llegar a una web o servicio de dentro a través de un equipo")) { $0.showTuneles() }
        poner(.dividirTerminal, "", figura: .columnas, L("Dividir la pantalla"), menu: menu { $0.opcionesDivision() })
        poner(.llavero, Glifo.llave, L("Poner una contraseña guardada en esta pestaña"), nombre: L("Escribir una contraseña"),
              menu: menu(ancho: 250) { $0.opcionesClave() })
        poner(.multiExec, Glifo.multiExec,
              L("Escribir en varias pestañas a la vez (MultiExec, Ctrl+Mayús+M). Clic derecho en un panel para dejarlo fuera"),
              tinte: e.aviso) { $0.multiExec() }
        iconos.children.append(e.botonIcono("", figura: .parar,
                                            ayuda: L("Corta cualquier secuencia automática (Esc o Ctrl+C en el terminal, Ctrl+.)"),
                                            id: "Macros_Parar", tinte: e.mal) { [weak self] in self?.cortarTodo() })
        poner(.buscarTerminal, Glifo.buscar,
              L("Buscar en la salida de la pestaña (Ctrl+Mayús+F) o en todos los registros (Ctrl+Alt+Mayús+F)"),
              nombre: L("Buscar"), menu: menu { app in
            [.orden(L("Buscar en la salida…"), tecla: "Ctrl+Mayús+F", activa: app.selected != nil) { app.showTerminalSearch() },
             .orden(L("Buscar en todos los registros…"), tecla: "Ctrl+Alt+Mayús+F") { app.showBuscarRegistros() }]
        })
        poner(.espacios, Glifo.espacios, L("Guardar estas pestañas para abrirlas otro día")) { $0.showWorkspaces() }
        poner(.exploradorSFTP, Glifo.panelDerecho, L("Ver y copiar archivos de este equipo (Ctrl+Mayús+B)")) { app in
            if let tab = app.selected { app.alternarLateralSFTP(tab) }
        }
        poner(.mostrarSesiones, Glifo.barraLateral, L("Mostrar/ocultar sesiones (Ctrl+Mayús+S)")) { $0.alternarLateral() }
        iconos.children.append(e.botonIcono(Glifo.ajustes, ayuda: L("Ajustes (Ctrl+,)"), id: "Ajustes") { [weak self] in
            self?.showAjustes()
        })
        actualizarMultiExec()
    }

    /// `NewMenu` del Mac: conectar, sesión nueva, las favoritas y los grupos, cada uno con sus sesiones al lado.
    private func opcionesNuevo() -> [Opcion] {
        let (grupos, favoritas, inicio) = MainActor.assumeIsolated {
            (sessions.groups, ordenFavoritas.compactMap(sessions.profile(named:)), sessions.profile(named: settings.sesionInicio))
        }
        let arbol = grupos.map { (name: $0.name, items: $0.profiles) }, carpetas = GroupTree.folders(arbol)
        var opciones: [Opcion] = [
            .orden(L("Conectar / Salto…"), Glifo.conectar, tecla: "Ctrl+Mayús+K") { self.showHojaConexion() },
            .orden(L("Terminal local"), Glifo.terminal, tecla: "Ctrl+Mayús+T") { self.open(.local()) },
            .separador,
            .orden(L("Nueva sesión…"), Glifo.nuevaSesion) { self.newSession(kind: .ssh) },
            .orden(L("Nueva sesión SFTP…"), Glifo.carpeta) { self.newSession(kind: .sftp) },
            .orden(L("Nueva sesión serie…"), Glifo.serie) { self.newSession(kind: .serial) },
            .orden(L("Listas de equipos…"), Glifo.lista, tecla: "Ctrl+Mayús+L") { self.mostrarListas() },
        ]
        let sola = favoritas.contains { $0.name == inicio?.name } ? nil : inicio
        if !favoritas.isEmpty || sola != nil {
            opciones += [.separador, .titulo(L("Favoritas"))]
            if let sola { opciones.append(.orden(sola.name, Glifo.encendido, tecla: L("al arrancar"), tinte: estilo.aviso) { self.openProfile(sola) }) }
            opciones += favoritas.map { p in
                .orden(p.name, p.name == inicio?.name ? Glifo.encendido : Glifo.estrella, tecla: Self.destino(p), tinte: estilo.aviso) {
                    self.openProfile(p)
                }
            }
        }
        guard !carpetas.isEmpty else { return opciones }
        return opciones + [.separador, .titulo(L("Grupos")), .lista(carpetas.map { carpeta in
            let suyas = GroupTree.items(under: carpeta.path, in: arbol), nombre = L(nombre: carpeta.name)
            let ayuda = L("Abrir las \(suyas.count) (si son varias, en la vista dividida)")
            let abrir = { self.abrirGrupo(carpeta.path, perfiles: suyas) }
            return .carpeta(nombre, cuantas: carpeta.count, sangria: carpeta.depth, ayuda: ayuda, con: {
                [.titulo(nombre), .orden(L("Abrir todas"), Glifo.espacios, tecla: String(suyas.count), ayuda: ayuda, abrir), .separador,
                 .lista(suyas.map { p in
                     let favorita = self.favoritas.contains(p.name)
                     return .orden(p.displayName, favorita ? Glifo.estrella : self.iconoTransporte(p).0, tecla: Self.destino(p),
                                   tinte: favorita ? self.estilo.aviso : nil) { self.openProfile(p) }
                 }, maximo: 12.5)]
            }, abrir)
        }, maximo: 9.5)]
    }

    private static func destino(_ p: SessionProfile) -> String { p.user.map { "\($0)@\(p.endpoint.host)" } ?? p.endpoint.host }

    /// Los iconos con estado, encendidos como en el Mac: rellenos de su color y, los que cuentan algo, con su número.
    func actualizarIconosActivos() {
        let tuneles = MainActor.assumeIsolated { tunnelManager?.activeCount ?? 0 }
        for (cual, (_, icono, halo)) in iconosBarra {
            var numero: Int?
            let activo: Bool
            switch cual {
            case .macros: activo = auto { $0.recording != nil || $0.macroRunning }
            case .tuneles: activo = tuneles > 0; numero = activo ? tuneles : nil
            case .dividirTerminal: activo = panelDividido || vistaGuardada != nil
            case .multiExec: activo = multiActivo; numero = activo ? destinosMulti : nil
            case .exploradorSFTP: activo = selected.map { panelesSFTP[ObjectIdentifier($0)]?.visible == true } ?? false
            case .mostrarSesiones: activo = settings.listaSesiones
            default: continue
            }
            icono.marcar(activo: activo, numero: numero, halo: halo)
        }
        iconosBarra[.exploradorSFTP]?.boton.isEnabled = !panelDividido && selected.map { SFTPPanel.offers($0.route) } == true
        pararGrabacion?.visibility = auto { $0.recording } == nil ? .collapsed : .visible
    }

    /// `MacroMenu` del Mac: grabar, parar y reproducir sin abrir la ventana de macros.
    private func opcionesMacros() -> [Opcion] {
        let (graba, enMacro) = auto { ($0.recording != nil, $0.macroRunning) }
        var opciones: [Opcion] = [
            graba ? .orden(L("■ Parar la grabación")) { self.auto { $0.stopRecording() } }
                : .orden(selected.map { L("● Grabar macro en «\($0.title)»") } ?? L("● Grabar macro"), activa: selected != nil) {
                    self.auto { $0.toggleRecording() }
                },
        ]
        if enMacro { opciones.append(.orden(L("■ Parar la macro (Esc)")) { self.cortarTodo() }) }
        let guardadas = MainActor.assumeIsolated { macros.macros }
        if !guardadas.isEmpty {
            opciones += [.separador, .titulo(multiActivo ? L("Reproducir en MultiExec (\(String(destinosMulti)))")
                                                : L("Reproducir en «\(selected?.title ?? "—")»"))]
            opciones += guardadas.map { macro in
                .orden(macro.name, Glifo.reproducir, activa: !enMacro && (multiActivo ? destinosMulti > 0 : selected != nil)) {
                    self.reproducir(macro, todas: self.multiActivo)
                }
            }
        }
        return opciones + [.separador, .orden(L("Macros…")) { self.showMacros() }]
    }

    private func opcionesDivision() -> [Opcion] {
        DisposicionTerminal.allCases.map { modo in .orden(modo.titulo) { self.dividirEn(modo) } }
            + [.separador, .orden(L("Volver a pestañas sueltas"), activa: panelDividido || vistaGuardada != nil) { self.soltarVista() }]
    }

    /// El menú 🔑: escribir a mano una contraseña guardada en la pestaña, la pidan ya o no.
    private func opcionesClave() -> [Opcion] {
        var opciones: [Opcion] = []
        if let tab = selected {
            let cuentas = MainActor.assumeIsolated { credenciales.accounts }
            opciones.append(.titulo(L("Escribir en «\(titulo(tab))»")))
            opciones += cuentas.map { ref in .orden(ref.menuTitle, Glifo.llave) { self.auto { $0.typePassword(ref, in: tab) } } }
            opciones += [
                .submenu(L("Escribir sin esperar a que la pida"), con: cuentas.map { ref in
                    .submenu(ref.menuTitle, con: [
                        .orden(L("Sin Intro")) { self.auto { $0.typePasswordAnyway(ref, in: tab, pressReturn: false) } },
                        .orden(L("Con Intro")) { self.auto { $0.typePasswordAnyway(ref, in: tab, pressReturn: true) } },
                    ])
                }),
                .separador,
            ]
        }
        return opciones + [.orden(L("Contraseñas y Llavero…")) { self.showAjustes("contrasenas") }]
    }

    // MARK: - pestañas

    func opcionesPestana(_ tab: PestanaTerminal) -> [Opcion] {
        let id = ObjectIdentifier(tab)
        var opciones: [Opcion] = [
            .orden(L("Reconectar")) { self.reconectar(tab) },
            .orden(L("Clonar (otra pestaña igual)")) { self.clonar(tab) },
            .orden(L("Renombrar la pestaña…")) { self.renombrarPestana(tab) },
        ]
        if tab.place.customTitle != nil { opciones.append(.orden(L("Volver al nombre del equipo")) { tab.place.rename(nil) }) }
        opciones.append(.separador)
        if terminals.count > 1 {
            opciones += [.orden(L("Mover a una ventana nueva")) { self.detach(tab) }, .separador]
        }
        opciones.append(.orden(enLaVista(tab) ? L("Quitar de la vista dividida") : L("Añadir a la vista dividida")) {
            self.cambiarVistaDividida(tab)
        })
        if multiActivo || panelDividido || vistaGuardada != nil {
            opciones.append(.orden(excluidasMulti.contains(id) ? L("Incluir en MultiExec") : L("Excluir de MultiExec")) {
                self.alternarExcluida(tab)
            })
        }
        opciones += [
            .separador,
            .orden(L("Buscar en la salida…"), tecla: "Ctrl+Mayús+F") {
                self.select(tab)
                self.showTerminalSearch()
            },
            .orden(tab.archivoRegistro == nil ? L("● Grabar registro") : L("■ Parar el registro")) { self.alternarRegistro(tab) },
        ]
        if let archivo = tab.archivoRegistro { opciones.append(.orden(L("Abrir el registro")) { self.abrirRuta(archivo) }) }
        opciones.append(.separador)
        if tab.explorador != nil, SFTPPanel.offersConsole(tab.route) {
            opciones.append(.orden(tab.consola ? L("Vista gráfica") : L("Consola sftp")) {
                self.select(tab)
                self.ponerConsola(!tab.consola, en: tab)
            })
        }
        if SFTPPanel.offers(tab.route) {
            let visible = panelesSFTP[id]?.visible == true
            opciones.append(.orden(visible ? L("Ocultar el explorador SFTP") : L("Explorador SFTP al lado (Ctrl+Mayús+B)")) {
                self.select(tab)
                self.alternarLateralSFTP(tab)
            })
        }
        opciones.append(.orden(L("Cerrar"), peligro: true) { self.cerrarPestana(tab) })
        return opciones
    }

    func clonar(_ tab: PestanaTerminal) { open(tab.route, perfil: tab.perfil) }

    // MARK: - lista de sesiones

    func opcionesGrupo(_ grupo: String, _ perfiles: [SessionProfile]) -> [Opcion] {
        [.orden(L("Abrir las \(perfiles.count)")) { self.abrirGrupo(grupo, perfiles: perfiles, dividir: false) },
         .orden(L("Abrir las \(perfiles.count) en vista dividida")) { self.abrirGrupo(grupo, perfiles: perfiles) },
         .separador,
         .orden(L("Nueva sesión en «\(L(nombre: grupo))»")) { self.newSession(grupo: grupo) },
         .orden(L("Gestionar el grupo…"), activa: !perfiles.isEmpty) { self.editSession(perfiles[0]) }]
    }

    func opcionesSesion(_ perfil: SessionProfile) -> [Opcion] {
        var opciones: [Opcion] = [
            .orden(L("Conectar")) { self.openProfile(perfil) },
            .orden(L("Conectar en la vista dividida")) { self.openProfile(perfil).map(self.añadirAVista) },
            .separador,
            .orden(favoritas.contains(perfil.name) ? L("Quitar de ★ favoritas") : L("★ Favorita")) { self.alternarFavorita(perfil.name) },
            .orden(settings.sesionInicio == perfil.name ? L("No abrir al arrancar") : L("⏻ Abrir al arrancar")) {
                self.cambiarAjustes { $0.sesionInicio = $0.sesionInicio == perfil.name ? "" : perfil.name }
                self.buildSidebar()
            },
            .separador,
            .orden(L("Editar…")) { self.editSession(perfil) },
            .orden(L("Duplicar…")) { self.duplicateProfile(perfil) },
            .orden(L("Nueva sesión en este grupo…")) { self.newSession(grupo: perfil.group) },
            .orden(L("Borrar…")) { self.confirmDeleteProfile(perfil) },
        ]
        if perfil.transport == .ssh || perfil.transport == .sftp {
            opciones += [.separador, .orden(perfil.transport == .ssh ? L("Copiar orden ssh") : L("Copiar orden sftp")) {
                VistaTerminal.escribirPortapapeles("\(perfil.transport.rawValue) \(perfil.name)")
            }]
        }
        return opciones
    }

    // MARK: - botones de órdenes

    func opcionesCategorias() -> [Opcion] {
        archivoBotones.groups.map { grupo in
            .orden(grupo) {
                self.grupoBotones = grupo
                self.construirBarraBotones()
            }
        }
    }

    func opcionesBoton(_ boton: CommandButton) -> [Opcion] {
        var opciones: [Opcion] = [.orden(L("Editar…")) {
            MainActor.assumeIsolated { self.editorBotones.alAbrir = boton }
            self.showAjustes("botones")
        }]
        if !boton.mode.isPassword, boton.mode != .login {
            opciones.append(.orden(L("Copiar la orden")) { VistaTerminal.escribirPortapapeles(boton.command) })
        }
        let otras = archivoBotones.groups.filter { $0 != boton.group }
        if !otras.isEmpty {
            opciones.append(.submenu(L("Mover a la categoría"), con: otras.map { grupo in
                .orden(grupo) { self.reordenarBarra { $0.moveButton(boton.id, toGroup: grupo) } }
            }))
        }
        return opciones
    }

    // MARK: - panel libre de la vista dividida

    /// `EmptyPane` del Mac: poner ahí una pestaña abierta, clonar la actual o abrir una sesión.
    func panelLibre() -> Grid {
        let e = estilo
        let vista = Grid()
        vista.background = e.panel(alfa: 0.25)
        let marco = Rectangle()
        marco.stroke = e.panel
        marco.strokeThickness = 1
        let trazos = DoubleCollection()
        trazos.append(5)
        trazos.append(4)
        marco.strokeDashArray = trazos
        vista.children.append(marco)
        let centro = StackPanel()
        centro.spacing = 12
        centro.horizontalAlignment = .center
        centro.verticalAlignment = .center
        centro.children.append(EstiloMac.icono(Glifo.nuevaSesion, tamano: 26, color: e.acento2))
        let titulo = EstiloMac.letra(L("PANEL LIBRE"), tamano: 11, peso: 700, color: e.apagado)
        titulo.characterSpacing = e.espaciado(11, 3)
        titulo.horizontalAlignment = .center
        centro.children.append(titulo)
        let botones = StackPanel()
        botones.orientation = .horizontal
        botones.spacing = 8
        botones.horizontalAlignment = .center
        func boton(_ texto: String, _ glifo: String, _ menu: Flyout) {
            let b = Button()
            e.rotular(b, texto, glifo: glifo)
            b.flyout = menu
            botones.children.append(b)
        }
        if terminals.contains(where: { !enLaVista($0) }) {
            boton(L("Pestaña abierta"), Glifo.espacios, menu { app in
                app.terminals.filter { !app.enLaVista($0) }.map { tab in .orden(app.titulo(tab)) { app.añadirAVista(tab) } }
            })
        }
        boton(L("Abrir sesión"), Glifo.conectar, menu { app in
            var opciones: [Opcion] = []
            if let actual = app.selected {
                opciones += [.orden(L("Clonar «\(app.titulo(actual))»")) {
                    app.open(actual.route, perfil: actual.perfil).map(app.añadirAVista)
                }, .separador]
            }
            for grupo in MainActor.assumeIsolated({ app.sessions.groups }) {
                opciones.append(.titulo(L(nombre: grupo.name)))
                opciones += grupo.profiles.map { perfil in
                    .orden(perfil.displayName) { app.openProfile(perfil).map(app.añadirAVista) }
                }
            }
            return opciones
        })
        centro.children.append(botones)
        vista.children.append(centro)
        return vista
    }
}
