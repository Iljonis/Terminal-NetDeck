import Foundation
import NetDeckCore
import WinSDK
import WinUI

/// El editor de botones del Mac (`ButtonEditor`, en Ajustes → Botones): arriba, dónde va la barra; a la izquierda, los
/// botones por categorías; a la derecha, el elegido. Lo que se edita y lo que se puede hacer con ello está en `ButtonDraft`
/// (núcleo): aquí sólo se pinta. Además del Mac, botones y categorías se ordenan arrastrando (el autor, el 09-12: «no se
/// pueden mover»). // no verificado en Windows
@MainActor
final class EditorBotones {
    let draft = ButtonDraft()
    let vista = Grid()
    let arrastre = ArrastreOrden(horizontal: false)
    /// El de la barra desde el que se abre Ajustes («Editar…»).
    var alAbrir: CommandButton?

    private unowned let app: NetDeckWindows
    private lazy var pintor = Pintor { [weak self] in self?.pintar() }
    // (se hacen de nuevo cada vez que se abre, con el tema de entonces)
    private var filas = FilasDeLista()
    private var lista = ScrollViewer(), derecha = ScrollViewer()
    private var f = Formulario(), orden = Formulario(margen: 0)
    private var deLaElegida: [Button] = []
    private var guardarlos = Button()
    private var donde: Segmentos?

    /// De qué botón es el formulario, y lo que obliga a hacer de nuevo la parte de su orden; lo demás se repinta.
    private struct Forma: Equatable { var boton: CommandButton.ID? }
    private struct Orden: Equatable {
        var boton: CommandButton.ID
        var modo: CommandButton.Mode
        var conocida, sinNombres: Bool
    }
    private var forma: Forma?
    private var suOrden: Orden?

    init(_ app: NetDeckWindows) {
        self.app = app
        vista.visibility = .collapsed
        arrastre.elementos = { [weak self] in self?.vista.visibility == .visible ? self?.filas.arrastrables ?? [] : [] }
        arrastre.zona = { [weak self] in self?.lista }
        arrastre.alSoltar = { [weak self] desde, sobre in self?.soltar(desde.base, sobre.base) }
    }

    func mostrar() {
        draft.load(host, choosing: alAbrir)
        alAbrir = nil
        montar()
    }

    func salir() async -> Bool { await draft.leave(host) }

    /// Ctrl+S.
    func guardar() { if draft.dirty { draft.save(host) } }

    // MARK: - armazón

    /// Todos los controles de nuevo, con el tema de ahora; lo que se está editando sigue igual.
    func montar() {
        let e = EstiloMac.actual
        (forma, suOrden, filas) = (nil, nil, FilasDeLista())
        filas.panel.margin = Thickness(left: 10, top: 0, right: 10, bottom: 8)
        filas.panel.spacing = 0
        lista = HojaConLista.conScroll(filas.panel)
        derecha = HojaConLista.conScroll(StackPanel())
        let izquierda = HojaConLista.enColumna([(lista, true), (herramientas(e), false)])
        izquierda.width = 270
        let raya = Border()
        raya.width = 1
        raya.background = e.panel
        let medio = PiezasExplorador.enFila([(.auto, [izquierda]), (.auto, [raya]), (.star, [derecha])])
        let separador = Border()
        separador.height = 1
        separador.background = e.panel
        vista.children.clear()
        vista.children.append(HojaConLista.enColumna([(cabecera(e), false), (medio, true), (separador, false), (pie(e), false)]))
        pintor.ya()
    }

    private func cabecera(_ e: EstiloMac) -> Grid {
        let donde = Segmentos(e, [("arriba", L("Arriba")), ("abajo", L("Abajo")), ("oculta", L("Oculta"))], app.settings.posicionBotones,
                                id: "Ajustes_PosicionBotones") { [weak self] in
            let nueva = $0
            self?.app.cambiarAjustes { $0.posicionBotones = nueva }
        }
        self.donde = donde
        let porGrupos = e.interruptor(app.settings.botonesPorGrupos) { [weak self] si in
            self?.app.cambiarAjustes { $0.botonesPorGrupos = si }
        }
        let g = PiezasExplorador.enFila([(.auto, [e.enLinea([e.parrafo(L("Barra")), donde.vista], separacion: 12)]),
                                         (.auto, [e.fila(L("Por grupos (☰)"), porGrupos, id: "Ajustes_BotonesPorGrupos")]),
                                         (.star, [e.ruta(AppPaths.shown(ButtonFile.defaultURL.path))])])
        g.columnSpacing = 12
        g.margin = Thickness(left: 14, top: 14, right: 14, bottom: 14)
        for parte in g.children { (parte as? FrameworkElement)?.verticalAlignment = .center }
        return g
    }

    private func herramientas(_ e: EstiloMac) -> Grid {
        deLaElegida = [
            e.botonSuelto(Glifo.quitar, L("Borrar"), id: "Botones_Borrar") { [draft] in draft.remove() },
            e.botonSuelto(Glifo.duplicar, L("Duplicar"), id: "Botones_Duplicar") { [draft] in draft.duplicate() },
            e.botonSuelto(Glifo.arriba, L("Subir"), id: "Botones_Subir") { [draft] in draft.move(-1) },
            e.botonSuelto(Glifo.abajo, L("Bajar"), id: "Botones_Bajar") { [draft] in draft.move(1) },
        ]
        let nuevo = e.botonSuelto(Glifo.mas, L("Nuevo botón"), id: "Botones_Nuevo") { [weak self] in if let self { draft.add(host) } }
        let categoria = e.botonSuelto(Glifo.nuevaCarpeta, L("Nueva categoría"), id: "Botones_NuevaCategoria") { [weak self] in
            if let self { draft.addGroup(host) }
        }
        let g = PiezasExplorador.enFila([(.star, [e.enLinea([nuevo] + deLaElegida, separacion: 4)]), (.auto, [categoria])])
        g.margin = Thickness(left: 8, top: 8, right: 8, bottom: 8)
        return g
    }

    private func pie(_ e: EstiloMac) -> Grid {
        func texto(_ color: SolidColorBrush) -> TextBlock {
            let t = EstiloMac.letra("", tamano: 10, color: color)
            t.maxWidth = 260
            t.verticalAlignment = .center
            return t
        }
        let problema = texto(e.aviso), repetidos = texto(e.aviso), mensaje = texto(e.texto)
        AutomationProperties.setAutomationId(mensaje, "Botones_Estado")
        let quitar = e.boton(L("Quitar los repetidos"), id: "Botones_QuitarRepetidos") { [draft] in draft.removeRepeats() }
        ToolTipService.setToolTip(quitar, L("Quita los botones iguales a otro de su categoría (mismo nombre, modo y orden). Los que sólo se llaman igual se quedan."))
        let ejemplos = e.boton(L("Empezar con los de ejemplo"), id: "Botones_Ejemplos") { [draft] in draft.useSamples() }
        ToolTipService.setToolTip(ejemplos, L("Unos botones de muestra (show interfaces de Cisco, Juniper y Huawei, ping…) para editarlos a tu gusto"))
        let importar = e.boton(L("Importar…"), id: "Botones_Importar") { [weak self] in self?.importar() }
        ToolTipService.setToolTip(importar, L("Añade los botones de un botones.txt (p. ej. el de un compañero); no se guardan hasta pulsar «Guardar»"))
        let exportar = e.boton(L("Exportar…"), id: "Botones_Exportar") { [weak self] in self?.exportar() }
        ToolTipService.setToolTip(exportar, L("Guarda estos botones en un .txt para pasárselos a otro (las contraseñas no van: sólo su nombre en el Llavero)"))
        let recargar = e.boton(L("Recargar"), id: "Botones_Recargar") { [weak self] in if let self { draft.reload(host) } }
        guardarlos = e.boton(L("Guardar"), id: "Botones_Guardar") { [weak self] in self?.guardar() }
        let avisos = e.enLinea([problema, repetidos, quitar, mensaje])
        pintarPie = { [weak self] in
            guard let self else { return }
            for (t, dicho) in [(problema, draft.file.problems.first), (repetidos, draft.file.repeatsSummary)] {
                EstiloMac.poner(dicho.map { "⚠︎ \($0)" } ?? "", en: t)
                t.visibility = dicho == nil ? .collapsed : .visible
                ToolTipService.setToolTip(t, dicho ?? "")
            }
            quitar.visibility = draft.file.repeats.contains { $0.kind == .identical } ? .visible : .collapsed
            mensaje.text = draft.message
            ToolTipService.setToolTip(mensaje, draft.message)
            ejemplos.visibility = draft.file.buttons.isEmpty ? .visible : .collapsed
            exportar.isEnabled = !draft.file.buttons.isEmpty
            guardarlos.isEnabled = draft.dirty
        }
        let g = PiezasExplorador.enFila([(.star, [avisos]), (.auto, [e.enLinea([ejemplos, importar, exportar, recargar, guardarlos])])])
        g.margin = Thickness(left: 12, top: 12, right: 12, bottom: 12)
        g.columnSpacing = 8
        return g
    }
    private var pintarPie: () -> Void = {}

    private func pintar() {
        let elegido = draft.button
        filas.listar(partes())
        for b in deLaElegida { EstiloMac.activar(b, elegido != nil) }
        if forma != Forma(boton: elegido?.id) {
            (forma, suOrden) = (Forma(boton: elegido?.id), nil)
            derecha.content = elegido.map(formulario) ?? vacio()
        }
        if let elegido { pintarOrden(elegido) }
        f.pintar()
        pintarPie()
    }

    // MARK: - lista

    private func partes() -> [FilasDeLista.Parte] {
        let repetidos = draft.file.repeatedIDs
        return draft.file.groups.flatMap { grupo -> [FilasDeLista.Parte] in
            [.otra(clave: "\n\(grupo)", dato: Categoria(nombre: grupo)) { [weak self] in self?.cabecera(de: grupo) ?? Grid() }]
                + draft.file.buttons.filter { $0.group == grupo }.map { fila($0, repetido: repetidos.contains($0.id)) }
        }
    }

    /// Lo que se arrastra cuando no es un botón.
    private struct Categoria: Hashable { let nombre: String }

    private func cabecera(de grupo: String) -> Border {
        let e = EstiloMac.actual
        let menu = e.botonSuelto(Glifo.masOpciones, L("Categoría: renombrar, ordenar, borrar…"), id: "Botones_Categoria_\(grupo)", tamano: 12) {}
        menu.flyout = MenuTema.alAbrir { [weak self] in self?.opciones(de: grupo) ?? [] }
        let nombre = EstiloMac.letra(grupo, tamano: 11, peso: 700, color: e.texto)
        nombre.verticalAlignment = .center
        let caja = Border()
        caja.child = PiezasExplorador.enFila([(.star, [nombre]), (.auto, [menu])])
        caja.background = e.transparente                    // (para que el arrastre y el clic derecho la encuentren entera)
        caja.padding = Thickness(left: 7, top: 12, right: 0, bottom: 2)
        caja.margin = Thickness(left: 0, top: 0, right: 0, bottom: 6)
        caja.borderBrush = EstiloMac.pincel(e.tema.text, alfa: 0.12)
        caja.borderThickness = Thickness(left: 0, top: 0, right: 0, bottom: 1)
        caja.contextFlyout = MenuTema.alAbrir { [weak self] in self?.opciones(de: grupo) ?? [] }
        return caja
    }

    private func fila(_ b: CommandButton, repetido: Bool) -> FilasDeLista.Parte {
        let id = b.id
        return .fila(clave: "\(id)\(repetido)\(b.hotkey ?? "")\(b.mode)", dato: id, b.name, elegida: id == draft.selected) { [weak self] in
            let e = EstiloMac.actual
            let aviso = EstiloMac.icono(Glifo.aviso, tamano: 10, color: e.aviso)
            ToolTipService.setToolTip(aviso, L("Repite a otro botón de su categoría"))
            let tecla = EstiloMac.letra(b.hotkey.map(CommandButton.keyName) ?? "", tamano: 10, color: e.apagado)
            tecla.fontFamily = EstiloMac.fuenteMono
            let fila = FilasDeLista.Fila(junto: repetido ? aviso : nil,
                                         detras: e.enLinea([tecla, EstiloMac.letra(b.mode.rawValue, tamano: 10, color: e.apagado)]),
                                         deSistema: true, id: "Boton_\(b.group)_\(b.name)") { [weak self] in
                if let self, !arrastre.acabaDeArrastrar { draft.selected = id }
            }
            fila.boton.contextFlyout = MenuTema.alAbrir { [weak self] in self?.opciones(de: id) ?? [] }
            return fila
        }
    }

    private func opciones(de grupo: String) -> [MenuTema.Entrada] {
        let grupos = draft.file.groups, otros = grupos.filter { $0 != grupo }
        return [
            .orden(L("Renombrar…")) { [weak self] in if let self { draft.renameGroup(grupo, host) } },
            .orden(L("Subir la categoría"), activa: grupos.first != grupo) { [draft] in draft.file.moveGroup(grupo, by: -1) },
            .orden(L("Bajar la categoría"), activa: grupos.last != grupo) { [draft] in draft.file.moveGroup(grupo, by: 1) },
            .orden(L("Nuevo botón aquí")) { [weak self] in if let self { draft.add(in: grupo, host) } },
            .separador,
            .submenu(L("Borrar y pasar sus botones a…"), activa: !otros.isEmpty, con: otros.map { otra in
                .orden(otra) { [weak self] in if let self { draft.removeGroup(grupo, movingTo: otra, host) } }
            }),
            .orden(L("Borrar con sus botones…"), peligro: true) { [weak self] in if let self { draft.removeGroup(grupo, host) } },
        ]
    }

    private func opciones(de id: CommandButton.ID) -> [MenuTema.Entrada] {
        let suyo = draft.file.buttons.first { $0.id == id }?.group
        let otras = draft.file.groups.filter { $0 != suyo }.map { grupo -> MenuTema.Entrada in
            .orden(grupo) { [draft] in draft.file.moveButton(id, toGroup: grupo) }
        }
        return [
            .orden(L("Duplicar")) { [draft] in draft.duplicate(id) },
            .submenu(L("Mover a la categoría"), con: otras + [.separador, .orden(L("Nueva categoría…")) { [weak self] in
                if let self { draft.addGroup(moving: id, host) }
            }]),
            .orden(L("Borrar"), peligro: true) { [draft] in draft.remove(id) },
        ]
    }

    /// Un botón sobre otro ocupa su sitio (y pasa a su categoría); sobre una categoría, va al final de ella; una categoría,
    /// al puesto de aquella sobre la que se suelta (o la de ese botón).
    private func soltar(_ desde: Any, _ sobre: Any) {
        let boton = sobre as? CommandButton.ID
        guard let grupo = (sobre as? Categoria)?.nombre ?? draft.file.buttons.first(where: { $0.id == boton })?.group else { return }
        if let categoria = desde as? Categoria {
            draft.file.moveGroup(categoria.nombre, onto: grupo)
        } else if let id = desde as? CommandButton.ID {
            if let boton { draft.file.moveButton(id, onto: boton) } else { draft.file.moveButton(id, toGroup: grupo) }
        }
    }

    // MARK: - el elegido

    private func vacio() -> TextBlock {
        let t = EstiloMac.actual.parrafo(L("Elige un botón o crea uno"), tamano: 13, apagado: true)
        t.horizontalAlignment = .center
        t.verticalAlignment = .center
        return t
    }

    private func formulario(_ b: CommandButton) -> StackPanel {
        f = Formulario()
        let e = f.e, id = b.id
        let grupo = Enlace(leer: enlace(b, \.group).leer, escribir: { [draft] in draft.file.moveButton(id, toGroup: $0) })
        let probar = e.boton(L("Probar en la pestaña activa"), id: "Botones_Usar") { [weak self] in
            if let self, let b = draft.button { app.automatismos.run(b) }
        }
        probar.horizontalAlignment = .right
        f.alPintar { [app] in probar.isEnabled = app.selected != nil }
        let hueco = StackPanel()
        huecoOrden = hueco
        let cajas = f.apartado([], [
            e.fila(L("Categoría"), f.desplegable(L("Categoría"), id: "Botones_Categoria", { [draft] in draft.file.groups.map { ($0, $0) } }, grupo)),
            e.fila(L("Nombre"), campo: f.campo(enlace(b, \.typedName), L("Nombre"), id: "Botones_Nombre")),
            e.fila(L("Modo"), f.segmentos(CommandButton.modeOptions, id: "Botones_Modo", enlace(b, \.formMode))),
            hueco,
            e.fila(L("Tecla rápida"), f.desplegable(L("Tecla rápida"), id: "Botones_Tecla", { [draft] in draft.button?.hotkeyOptions ?? [] },
                                                    enlace(b, \.hotkeyText))),
            f.nota(e.aviso) { [draft] in draft.hotkeyNote },
            e.fila(L("Color"), color(b)),
            f.nota { [draft] in draft.button?.help },
            probar,
        ])
        // (las filas de la orden ya llevan su caja)
        cajas[3].padding = Thickness(left: 0, top: 0, right: 0, bottom: 0)
        return f.vista
    }
    private var huecoOrden = StackPanel()

    /// Su color en la barra: la muestra (abre el selector), el nombre del que lleva y «Usar el del modo» si tiene uno propio.
    private func color(_ b: CommandButton) -> StackPanel {
        let e = f.e, id = b.id, linea = e.enLinea([])
        var pintado: (RGB, Bool)?
        f.alPintar { [weak self] in
            guard let self, let b = draft.button, b.id == id else { return }
            let suyo = b.tint(in: e.tema), propio = b.color != nil
            if let pintado, pintado == (suyo, propio) { return }
            pintado = (suyo, propio)
            linea.children.clear()
            let muestra = e.muestra(suyo, ayuda: L("Color del botón"), ancho: 44) { [weak self] in
                self?.app.elegirColor(suyo) { [weak self] nuevo in if let nuevo { self?.draft.edit(id) { $0.color = nuevo } } }
            }
            AutomationProperties.setAutomationId(muestra, "Botones_Color")
            let quitar = e.boton(L("Usar el del modo"), id: "Botones_ColorDelModo") { [draft] in draft.edit(id) { $0.color = nil } }
            for x in [muestra, f.nota(b.colorNote(in: e.tema))] + (propio ? [quitar] : []) as [FrameworkElement] {
                x.verticalAlignment = .center
                linea.children.append(x)
            }
        }
        return linea
    }

    // MARK: - lo que hace

    private func pintarOrden(_ b: CommandButton) {
        let nombres = app.credenciales.names, usaClave = b.mode == .pass || b.mode == .login
        let conocida = !usaClave || b.credential.isEmpty || app.credenciales.mayContain(.named(b.credential))
        let nueva = Orden(boton: b.id, modo: b.mode, conocida: conocida, sinNombres: nombres.isEmpty)
        if nueva != suOrden {
            suOrden = nueva
            orden = Formulario(margen: 0)
            huecoOrden.children.clear()
            for (i, fila) in comando(b, nueva).enumerated() { huecoOrden.children.append(orden.e.caja(fila, raya: i > 0)) }
        }
        orden.pintar()
    }

    /// Texto libre para órdenes y textos; para contraseña, login y sesión se elige de una lista (las contraseñas con nombre,
    /// tus sesiones), sin tener que acordarse del nombre exacto.
    private func comando(_ b: CommandButton, _ que: Orden) -> [FrameworkElement] {
        let e = orden.e, id = b.id
        switch b.mode {
        case .run, .type:
            let caja = orden.campo(enlace(b, \.command), b.prompt, id: "Botones_Orden")
            caja.textWrapping = .wrap
            caja.fontFamily = EstiloMac.fuenteMono
            caja.minHeight = 42                             // (de dos a seis líneas)
            caja.maxHeight = 110
            AutomationProperties.setName(caja, b.prompt)
            return [caja]
        case .pass, .clave:
            let origen = e.fila(L("Origen"), orden.segmentos(CommandButton.originOptions, id: "Botones_Origen", enlace(b, \.origin)))
            guard b.mode == .clave else { return [origen] + delLlavero(L("Contraseña del Llavero"), b, que) }
            let guardarla = e.boton(L("Guardarla en el Llavero…"), id: "Botones_AlLlavero") { [weak self] in self?.alLlavero(id) }
            orden.alPintar { [draft] in guardarla.isEnabled = draft.button?.command.isEmpty == false }
            let nota = orden.nota(L("Queda en botones.txt y en sus copias de seguridad (sólo tu usuario puede leerlas); no va al exportar."))
            return [origen, e.fila(b.prompt, campo: orden.secreto(id: "Botones_ClaveEscrita", enlace(b, \.written))),
                    orden.nota(nota, con: guardarla)]
        case .login:
            return [e.fila(b.prompt, campo: orden.campo(enlace(b, \.loginUser), b.prompt, id: "Botones_Usuario"))]
                + delLlavero(L("Su contraseña del Llavero"), b, que)
        case .session:
            let sesiones = { [app, draft] in draft.button?.sessionOptions(app.sessions.profiles) ?? [] }
            return [e.fila(b.prompt, orden.desplegable(b.prompt, id: "Botones_Sesion", sesiones, enlace(b, \.command)))]
        }
    }

    /// Las contraseñas con nombre del Llavero. Lo que no es una de ellas no se enseña (puede ser la contraseña escrita a la
    /// vista) y se ofrece guardarlo en el Llavero con el nombre del botón.
    private func delLlavero(_ titulo: String, _ b: CommandButton, _ que: Orden) -> [FrameworkElement] {
        let e = orden.e, id = b.id
        let cual = orden.desplegable(titulo, id: "Botones_Clave", { [app, draft] in
            draft.button?.credentialOptions(app.credenciales.names, known: que.conocida) ?? []
        }, enlace(b, \.credential))
        let nueva = e.boton(L("Nueva…"), id: "Botones_ClaveNueva") { [weak self] in self?.nuevaClave(id, "") }
        ToolTipService.setToolTip(nueva, L("Guardar una contraseña nueva en el Llavero y usarla en este botón"))
        let gestionar = e.boton(L("Gestionar…"), id: "Botones_GestionarClaves") { [weak self] in self?.app.showAjustes("contrasenas") }
        ToolTipService.setToolTip(gestionar, L("Guardar o cambiar contraseñas del Llavero (Ajustes → Contraseñas)"))
        let elegirla = e.fila(titulo, e.enLinea([cual, nueva, gestionar]))
        if !que.conocida {
            let aviso = orden.nota(L("Aquí hay un texto que no es una contraseña del Llavero. Si es la contraseña, guárdala en el Llavero: así no queda escrita en botones.txt."))
            aviso.foreground = e.aviso
            let salidas = StackPanel()
            salidas.spacing = 6
            salidas.children.append(e.boton(L("Guardarla en el Llavero…"), id: "Botones_AlLlavero") { [weak self] in self?.alLlavero(id) })
            if b.mode == .pass {
                salidas.children.append(e.boton(L("Dejarla escrita en el botón"), id: "Botones_DejarEscrita") { [draft] in
                    draft.edit(id) { $0.mode = .clave }
                })
            }
            return [elegirla, orden.nota(aviso, con: salidas)]
        }
        guard que.sinNombres else { return [elegirla] }
        let aviso = orden.nota(L("No hay contraseñas con nombre en el Llavero: guárdala primero en Ajustes → Contraseñas."))
        aviso.foreground = e.aviso
        return [elegirla, aviso]
    }

    // MARK: - acciones

    private var host: ButtonDraft.Host {
        .init(load: { [app] in app.recargarBotones() }, store: { [app] in app.guardarBotones($0) },
              exists: { [app] in !app.isDemo && FileManager.default.fileExists(atPath: ButtonFile.defaultURL.path) },
              group: { [app] in app.grupoBotones ?? "" }, setGroup: { [app] in app.grupoBotones = $0 }, ask: .pregunta("Botones_Pregunta"))
    }

    /// Un dato de ese botón, aunque se elija otro; si ya no está, lo que tenía.
    private func enlace<V>(_ b: CommandButton, _ cual: WritableKeyPath<CommandButton, V>) -> Enlace<V> {
        let id = b.id
        return Enlace(leer: { [draft] in (draft.file.buttons.first { $0.id == id } ?? b)[keyPath: cual] },
                      escribir: { [draft] valor in draft.edit(id) { $0[keyPath: cual] = valor } })
    }

    /// La que está escrita en el botón, al Llavero con su nombre.
    private func alLlavero(_ id: CommandButton.ID) { nuevaClave(id, draft.file.buttons.first { $0.id == id }?.credential ?? "") }

    private func nuevaClave(_ id: CommandButton.ID, _ clave: String) {
        let nombre = draft.file.buttons.first { $0.id == id }?.name ?? ""
        app.nuevaCredencial(.init(namedOnly: true, name: nombre, password: clave, askUser: false)) { [weak self] ref, mensaje in
            self?.draft.use(ref, in: id, mensaje)
        }
    }

    private func importar() {
        guard let ventana = GetActiveWindow() else { return }
        do {
            if let url = try SelectorArchivos.abrir(titulo: L("Elige el botones.txt que quieres importar"), tipo: "botones.txt",
                                                    patron: "*.txt", owner: ventana) { draft.importFile(url, host) }
        } catch { draft.message = "✗ \(error.localizedDescription)" }
    }

    private func exportar() {
        if let ventana = GetActiveWindow(), let url = SelectorArchivos.guardar(titulo: L("Exportar…"), tipo: "botones.txt", patron: "*.txt",
                                                                               nombre: "botones.txt", owner: ventana) {
            draft.exportFile(to: url)
        }
    }
}
