import Foundation
import NetDeckCore
import WinUI

/// El asistente de instalación (`SetupView` del Mac): los pasos a la izquierda, el paso a la derecha y los botones abajo.
/// Va como en un Mac con la app ya en su sitio: de copiarla se encarga el instalador de Windows. Lo elegido se ve al
/// momento y se guarda con «Instalar»; «Omitir» lo deja todo como estaba. // no verificado en Windows
@MainActor
final class AsistenteInicio {
    unowned let app: NetDeckWindows
    /// Capa opaca que tapa todo lo de debajo de la barra de título (la ventana la pone y la quita).
    let view = Grid()

    private var paso = SetupStep.welcome
    /// Lo elegido, sin guardar todavía; el tema, aparte (en `AjustesTerminal` puede ser el claro o el oscuro del automático).
    private var elegido = AjustesTerminal()
    private var activo = ""
    private var registro: [String] = []
    private var terminado: Bool { !registro.isEmpty }
    private var marcarVisto = false
    private var alTerminar: ((NetDeckWindows) -> Void)?

    private let carril = Grid(), pasos = StackPanel(), version = TextBlock()
    private let rayaCarril = Border(), rayaPie = Border()
    private let titulo = TextBlock(), subtitulo = TextBlock()
    private let hoja = ScrollViewer(), pagina = StackPanel()
    private let pie = Grid()
    // (sus manejadores los miran como `weak`)
    private var botones: [BotonNeon] = []
    private var modosClave: Segmentos?
    /// Las tarjetas del paso «Temas», las mismas mientras se está en él (la que se pulsa no se rehace).
    private var temario: (previa: VistaTema, neon: [(id: String, tarjeta: TarjetaTema)], rejilla: Grid, todos: GaleriaTemas)?

    init(_ app: NetDeckWindows) {
        self.app = app
        // carril | raya | paso
        for ancho in [GridLength(value: 230, gridUnitType: .pixel), GridLength(value: 1, gridUnitType: .pixel),
                      GridLength(value: 1, gridUnitType: .star)] {
            let c = ColumnDefinition()
            c.width = ancho
            view.columnDefinitions.append(c)
        }
        filas(carril, [.star, .auto])
        carril.padding = Thickness(left: 14, top: 0, right: 14, bottom: 0)
        pasos.spacing = 4
        version.fontSize = 9.5
        version.margin = Thickness(left: 0, top: 0, right: 0, bottom: 16)
        Grid.setRow(version, 1)
        carril.children.append(pasos)
        carril.children.append(version)

        let derecha = Grid()
        filas(derecha, [.auto, .star, .auto, .auto])
        let cabecera = StackPanel()
        cabecera.spacing = 4
        cabecera.padding = Thickness(left: 28, top: 36, right: 28, bottom: 14)
        subtitulo.textWrapping = .wrap
        cabecera.children.append(titulo)
        cabecera.children.append(subtitulo)
        AutomationProperties.setAutomationId(titulo, "Asistente_Paso")
        pagina.padding = Thickness(left: 28, top: 0, right: 28, bottom: 20)
        hoja.content = pagina
        hoja.verticalScrollBarVisibility = .auto
        hoja.horizontalScrollBarVisibility = .disabled
        pie.height = 64
        pie.padding = Thickness(left: 28, top: 0, right: 28, bottom: 0)
        for (i, parte) in ([cabecera, hoja, rayaPie, pie] as [FrameworkElement]).enumerated() {
            Grid.setRow(parte, Int32(i))
            derecha.children.append(parte)
        }
        for (i, parte) in ([carril, rayaCarril, derecha] as [FrameworkElement]).enumerated() {
            Grid.setColumn(parte, Int32(i))
            view.children.append(parte)
        }
        // (el tabulador no sale del asistente a lo que hay tapado)
        view.tabFocusNavigation = .cycle
        view.visibility = .collapsed
    }

    private func filas(_ g: Grid, _ altos: [GridUnitType]) {
        for alto in altos {
            let fila = RowDefinition()
            fila.height = GridLength(value: 1, gridUnitType: alto)
            g.rowDefinitions.append(fila)
        }
    }

    func empezar(en paso: SetupStep, marcarVisto: Bool, alTerminar: ((NetDeckWindows) -> Void)?) {
        (self.paso, self.marcarVisto, self.alTerminar) = (paso, marcarVisto, alTerminar)
        elegido = app.settings
        activo = elegido.idTemaActual
        (registro, temario) = ([], nil)
        vestir()
        enfocar()
    }

    /// Todo otra vez con los colores de ahora: al cambiar de paso, de tema o de lo que enseña el paso.
    func vestir() {
        let e = EstiloMac.actual
        view.background = e.fondo
        carril.background = e.barra
        version.text = UpdateCheck.currentVersion == "0" ? "dev" : "v" + UpdateCheck.currentVersion
        version.fontFamily = EstiloMac.fuenteInterfaz
        version.foreground = e.apagado
        rayaCarril.child = e.raya(vertical: true)
        rayaPie.child = e.raya()
        for (t, texto, tamano, color) in [(titulo, paso.title.uppercased(), 20.0, e.acento),
                                          (subtitulo, paso.subtitle(finished: terminado), 11.5, e.apagado)] {
            t.text = texto
            t.fontSize = tamano
            t.fontFamily = EstiloMac.fuenteInterfaz
            t.foreground = color
        }
        titulo.fontWeight = .init(weight: 800)
        titulo.characterSpacing = e.espaciado(20, 3)
        pintarCarril(e)
        pintarPie(e)
        pintarPagina(e)
    }

    /// El foco, en el botón principal: Intro avanza y el teclado no se queda en lo que hay debajo.
    func enfocar() { _ = try? botones.last?.boton.focus(.programmatic) }

    private func ir(_ nuevo: SetupStep?) {
        guard let nuevo else { return }
        if nuevo != paso { _ = try? hoja.changeView(nil, 0, nil, true) }
        paso = nuevo
        vestir()
        enfocar()
    }

    // MARK: - carril y pie

    private func pintarCarril(_ e: EstiloMac) {
        pasos.children.clear()
        let marca = e.marca()
        marca.margin = Thickness(left: 0, top: 44, right: 0, bottom: 22)
        pasos.children.append(marca)
        for s in SetupStep.allCases {
            let actual = s == paso, hecho = s.rawValue < paso.rawValue
            let icono = EstiloMac.icono(hecho ? Glifo.completo : s.glifo, tamano: 13, color: actual ? e.acento : hecho ? e.bien : e.apagado)
            icono.width = 18
            icono.textAlignment = .center
            let b = Button()
            b.content = e.enLinea([icono, EstiloMac.letra(s.title, tamano: 12.5, peso: actual ? 700 : 400, color: actual ? e.texto : e.apagado)],
                                  separacion: 10)
            let fondo = actual ? e.panel(alfa: 0.8) : e.transparente
            e.plano(b, fijo: fondo)
            b.horizontalContentAlignment = .left
            b.padding = Thickness(left: 10, top: 7, right: 10, bottom: 7)
            AutomationProperties.setAutomationId(b, "Asistente_Lista_\(s.rawValue)")
            AutomationProperties.setName(b, s.title)
            AutomationProperties.setItemStatus(b, actual ? L("elegido") : "")
            b.click.addHandler { [weak self] _, _ in self?.ir(s) }
            let (vista, barra) = e.conBarra(b)
            barra.visibility = actual ? .visible : .collapsed
            pasos.children.append(vista)
        }
    }

    private func pintarPie(_ e: EstiloMac) {
        pie.children.clear()
        botones = []
        func neon(_ titulo: String, _ glifo: String, id: String, tinte: RGB? = nil, principal: Bool = true, _ accion: @escaping () -> Void) {
            let b = BotonNeon(titulo, glifo: glifo, tinte: tinte ?? e.tema.accent, estilo: e, id: id, accion: accion)
            b.activo = principal
            botones.append(b)
        }
        if paso == .welcome {
            let omitir = Button(), letra = EstiloMac.letra(L("Omitir"), tamano: 11, color: e.apagado)
            omitir.content = letra
            e.plano(omitir, fijo: e.transparente)
            omitir.horizontalAlignment = .left
            omitir.verticalAlignment = .center
            omitir.padding = Thickness(left: 0, top: 4, right: 0, bottom: 4)
            AutomationProperties.setAutomationId(omitir, "Asistente_OmitirTodo")
            AutomationProperties.setName(omitir, L("Omitir"))
            omitir.click.addHandler { [weak self] _, _ in self?.cerrar() }
            pie.children.append(omitir)
        } else if !terminado {
            neon(L("Atrás"), Glifo.atras, id: "Asistente_Atras", principal: false) { [weak self] in
                if let self { ir(SetupStep(rawValue: paso.rawValue - 1)) }
            }
        }
        if paso != .install {
            neon(L("Siguiente"), Glifo.flechaDerecha, id: "Asistente_Siguiente") { [weak self] in
                if let self { ir(SetupStep(rawValue: paso.rawValue + 1)) }
            }
        } else if terminado {
            neon(L("Empezar"), Glifo.reproducir, id: "Asistente_Empezar", tinte: e.tema.good) { [weak self] in self?.cerrar() }
        } else {
            neon(L("Instalar"), Glifo.descargar, id: "Asistente_Instalar") { [weak self] in self?.guardar() }
        }
        let derecha = e.enLinea(botones.map(\.vista))
        derecha.horizontalAlignment = .right
        pie.children.append(derecha)
    }

    // MARK: - guardar y cerrar

    /// El `run` del Mac sin copiar la app ni instalar fuentes (las de los temas van con ella).
    private func guardar() {
        var nuevos = app.settings
        nuevos.contrasenaAutomatica = elegido.contrasenaAutomatica
        nuevos.modoClaveEquipo = elegido.modoClaveEquipo
        nuevos.resaltado = elegido.resaltado
        nuevos.fuente = elegido.fuente
        nuevos.fuenteInterfaz = elegido.fuenteInterfaz
        // (sin cambiar de tema, quien sigue el claro/oscuro de Windows lo conserva)
        if activo != nuevos.idTemaActual { (nuevos.temaAuto, nuevos.temaTerminal) = (false, activo) }
        app.saveAjustes(nuevos)
        visto()
        registro = [L("✓ Ajustes guardados · tema «\(tema.name)»")]
        vestir()
        enfocar()
    }

    private func visto() {
        guard marcarVisto else { return }
        AppDefaults.shared.set(true, forKey: "ndAsistenteVisto")
        AppDefaults.shared.synchronize()
    }

    private func cerrar() {
        visto()
        // (un tema que sólo se estaba viendo: la ventana vuelve al suyo)
        if activo != app.settings.idTemaActual { app.saveAjustes(app.settings) }
        app.cerrarAsistente(alTerminar)
        alTerminar = nil
    }

    // MARK: - páginas

    /// El tema con el que se ve el asistente (cambia al elegir).
    private var tema: Theme { elegido.temaPersonalizado(activo) ?? EstiloMac.actual.tema }

    private func pintarPagina(_ e: EstiloMac) {
        pagina.children.clear()
        if paso != .themes { temario = nil }
        let piezas: [FrameworkElement]
        switch paso {
        case .welcome: (pagina.spacing, piezas) = (22, bienvenida(e))
        case .howto: (pagina.spacing, piezas) = (18, comoFunciona(e))
        case .place: (pagina.spacing, piezas) = (14, [aviso(e, .init(title: L("Ya instalada"), detail: Self.carpeta), e.tema.good)])
        case .themes: (pagina.spacing, piezas) = (16, temas(e))
        case .fonts: (pagina.spacing, piezas) = (16, fuentes(e))
        case .passwords: (pagina.spacing, piezas) = (14, contrasenas(e))
        case .highlight: (pagina.spacing, piezas) = (14, resaltado(e))
        case .install: (pagina.spacing, piezas) = (10, instalar(e))
        }
        for p in piezas { pagina.children.append(p) }
    }

    private static var carpeta: String {
        AppPaths.shown(URL(fileURLWithPath: CommandLine.arguments.first ?? "").deletingLastPathComponent().path)
    }

    private func bienvenida(_ e: EstiloMac) -> [FrameworkElement] {
        let rotulo = e.rotulo(L("NETDECK"), celda: 13)
        rotulo.horizontalAlignment = .left
        rotulo.margin = Thickness(left: 0, top: 10, right: 0, bottom: 0)
        let hay = SetupStep.found(configured: FileManager.default.fileExists(atPath: AppPaths.netdeck.path),
                                  sessions: app.sessions.profiles.count, theme: (app.settings.temaPersonalizado() ?? tema).name,
                                  source: app.sessions.source.map { AppPaths.shown($0.path) } ?? "")
        return [rotulo, columna(SetupStep.intro.map { e.parrafo($0, tamano: 13) }, separacion: 9)]
            + hay.map { aviso(e, $0, e.tema.good) }
    }

    private func comoFunciona(_ e: EstiloMac) -> [FrameworkElement] {
        zip([Self.anadir, Self.clic, Glifo.llave], SetupStep.basics).map { glifo, nota in
            let icono = EstiloMac.icono(glifo, tamano: 20, color: e.acento2)
            icono.width = 26
            icono.textAlignment = .center
            icono.verticalAlignment = .top
            icono.margin = Thickness(left: 0, top: 0, right: 12, bottom: 0)
            return PiezasExplorador.enFila([(.auto, [icono]), (.star, [textos(e, nota, 14, 13, separacion: 3)])])
        }
    }

    private func temas(_ e: EstiloMac) -> [FrameworkElement] {
        let t = temario ?? nuevoTemario()
        temario = t
        for (id, tarjeta) in t.neon {
            tarjeta.activa = id == activo
            tarjeta.ponerLetra()
        }
        t.previa.vista.height = 230
        t.previa.pintar(tema)
        t.todos.enseñar(TemasTerminal.biblioteca().all(), colores: elegido.coloresTema, activo: activo)
        guard !t.neon.isEmpty else { return [t.previa.vista, t.todos.vista] }
        // (de serie va Liquid Glass; los de neón de NetDeck, aparte, para elegirlos de un clic)
        (t.rejilla.parent as? StackPanel)?.children.clear()
        return [t.previa.vista,
                columna([apartado(e, L("¿PREFIERES NEÓN?"), e.tema.accent),
                         e.parrafo(L("De serie va Liquid Glass. Estos son los de neón de NetDeck: clic para usar uno."), tamano: 11, apagado: true),
                         t.rejilla], separacion: 8),
                t.todos.vista]
    }

    private func nuevoTemario() -> (previa: VistaTema, neon: [(id: String, tarjeta: TarjetaTema)], rejilla: Grid, todos: GaleriaTemas) {
        let previa = VistaTema(app)
        let elegir = { [weak self] (id: String) in
            guard let self, id != activo else { return }
            activo = id
            app.probarMarco(tema)                          // (vuelve a vestir el asistente)
            enfocar()
        }
        let mirar = { [weak self] (id: String?) in
            if let self { previa.pintar(elegido.temaPersonalizado(id ?? activo) ?? tema) }
        }
        let neon = Theme.neonSuggestions(in: TemasTerminal.disponibles()).map { t -> (id: String, tarjeta: TarjetaTema) in
            let tarjeta = TarjetaTema(t, activa: t.id == activo, encima: { mirar($0 ? t.id : nil) }, elegir: { elegir(t.id) })
            AutomationProperties.setAutomationId(tarjeta.boton, "Asistente_Neon_\(t.id)")
            return (t.id, tarjeta)
        }
        return (previa, neon, EstiloMac.cuadricula(neon.map(\.tarjeta.vista), columnas: 3, hueco: (12, 12)),
                GaleriaTemas(encima: mirar, elegir: elegir))
    }

    private func fuentes(_ e: EstiloMac) -> [FrameworkElement] {
        let hay = AjustesTerminal.instalada
        let familias = AjustesTerminal.fuentes.filter(hay)
        let recomendadas = tema.recommendedFonts(in: TemasTerminal.disponibles())
        func opciones(_ primeras: FormOptions<String>, _ nombres: [String], _ actual: String) -> FormOptions<String> {
            let faltan = actual.isEmpty || actual == "system" || nombres.contains(actual) ? [] : [actual]
            return primeras + (nombres + faltan).map { ($0, hay($0) ? $0 : L("\($0) (no instalada)")) }
        }
        func selector(_ nombre: String, id: String, _ opciones: FormOptions<String>, _ actual: String,
                      _ poner: @escaping (AsistenteInicio, String) -> Void) -> StackPanel {
            let boton = e.desplegable(opciones, actual, nombre: nombre, id: id) { [weak self] v in
                guard let self else { return }
                poner(self, v)
                vestir()
            }
            boton.horizontalAlignment = .left
            return columna([rotulo(e, nombre)] + [boton], separacion: 6)
        }
        let terminal = selector(L("Terminal"), id: "Asistente_FuenteTerminal",
                                opciones([("", L("Automática (la del tema)"))], familias + recomendadas.filter { !familias.contains($0) }, elegido.fuente),
                                elegido.fuente) { $0.elegido.fuente = $1 }
        let interfaz = selector(L("Interfaz"), id: "Asistente_FuenteInterfaz",
                                opciones([("", L("La del tema")), ("system", L("Monoespaciada del sistema"))], familias, elegido.fuenteInterfaz),
                                elegido.fuenteInterfaz) { $0.elegido.fuenteInterfaz = $1 }
        let dos = PiezasExplorador.enFila([(.star, [terminal]), (.star, [interfaz])])
        dos.columnSpacing = 14
        var piezas: [FrameworkElement] = [dos]
        if let falta = tema.missingTerminalFont(elegido.fuente, isInstalled: hay) {
            let nota = e.parrafo(falta.note, tamano: 11.5)
            nota.margin = Thickness(left: 8, top: 0, right: 0, bottom: 0)
            piezas.append(PiezasExplorador.enFila([(.auto, [EstiloMac.icono(Glifo.aviso, tamano: 13, color: e.acento)]), (.star, [nota])]))
        }
        piezas.append(apartado(e, L("RECOMENDADAS POR TUS TEMAS"), e.tema.accent2))
        return piezas + recomendadas.map { f in
            let esta = hay(f)
            let nombre = EstiloMac.letra(f, tamano: esta ? 14 : 13, color: e.texto)
            if esta { nombre.fontFamily = Arranque.familia(f) }
            nombre.margin = Thickness(left: 8, top: 0, right: 8, bottom: 0)
            let fila = PiezasExplorador.enFila([
                (.auto, [EstiloMac.icono(esta ? Glifo.completo : Self.casillaVacia, tamano: 14, color: esta ? e.bien : e.acento)]),
                (.star, [nombre]),
                (.auto, [EstiloMac.letra(esta ? L("instalada") : L("no instalada"), tamano: 10.5, color: e.apagado)]),
            ])
            return caja(e, fila, margen: 10, esquinas: 7)
        }
    }

    private func contrasenas(_ e: EstiloMac) -> [FrameworkElement] {
        let titulo = e.parrafo(L("Cuando ya estás en un equipo y saltas a otro escribiendo «ssh» o «telnet»"), tamano: 11.5)
        titulo.fontWeight = .init(weight: 700)
        titulo.foreground = e.acento2
        let modos: FormOptions<PasswordAutomation.Mode> = [(.autoType, L("Ponerla sola")), (.suggest, L("Preguntarme antes (sale un botón)")),
                                                          (.off, L("No hacer nada"))]
        let elegir = Segmentos(e, modos.map { ($0.value.rawValue, $0.label) }, elegido.modoClaveEquipo.rawValue, id: "Asistente_ModoClave") { [weak self] v in
            if let modo = PasswordAutomation.Mode(rawValue: v) { self?.elegido.modoClaveEquipo = modo }
        }
        modosClave = elegir
        let nota = e.parrafo(L("La app nunca pone la contraseña de un usuario distinto del que te piden."), tamano: 11, apagado: true)
        return [interruptor(e, SetupStep.autoPassword, elegido.contrasenaAutomatica, id: "Asistente_ContrasenaAutomatica") { $0.elegido.contrasenaAutomatica = $1 },
                caja(e, columna([titulo, elegir.vista, nota], separacion: 8))]
    }

    private func resaltado(_ e: EstiloMac) -> [FrameworkElement] {
        let marco = Border(), ajustes = app.settings, cfg = app.configResaltado(para: tema)
        marco.borderBrush = e.panel
        marco.borderThickness = Thickness(left: 1, top: 1, right: 1, bottom: 1)
        marco.cornerRadius = EstiloMac.radio(6)
        let pintar = { (si: Bool) in
            marco.child = MuestraResaltado.vista(HighlightSample.text, ajustes: ajustes, estilo: e, esquinas: 5,
                                                 con: si ? Highlighter(rules: cfg.rules, palette: cfg.palette) : nil, paleta: cfg.palette)
        }
        pintar(elegido.resaltado)
        return [interruptor(e, SetupStep.highlightOutput, elegido.resaltado, id: "Asistente_Resaltado") {
            $0.elegido.resaltado = $1
            pintar($1)
        }, marco]
    }

    private func instalar(_ e: EstiloMac) -> [FrameworkElement] {
        guard !terminado else {
            return registro.map { e.parrafo($0, tamano: 12) }.map { $0.foreground = e.bien; return $0 }
        }
        return SetupStep.summary(place: nil, theme: tema.name, newFonts: [], sessionAuto: elegido.contrasenaAutomatica,
                                 deviceMode: elegido.modoClaveEquipo, highlight: elegido.resaltado).map { nota in
            let clave = rotulo(e, nota.title)
            clave.width = 130
            clave.verticalAlignment = .top
            return PiezasExplorador.enFila([(.auto, [clave]), (.star, [e.parrafo(nota.detail, tamano: 12.5)])])
        }
    }

    // MARK: - piezas

    private func columna(_ piezas: [FrameworkElement], separacion: Double) -> StackPanel {
        let s = StackPanel()
        s.spacing = separacion
        for p in piezas { s.children.append(p) }
        return s
    }

    /// Un título en negrita con su explicación debajo.
    private func textos(_ e: EstiloMac, _ nota: SetupStep.Note, _ grande: Double, _ pequeno: Double, separacion: Double = 4,
                        color: SolidColorBrush? = nil, apagado: Bool = false) -> StackPanel {
        let titulo = e.parrafo(nota.title, tamano: grande)
        titulo.fontWeight = .init(weight: 700)
        if let color { titulo.foreground = color }
        return columna([titulo, e.parrafo(nota.detail, tamano: pequeno, apagado: apagado)], separacion: separacion)
    }

    /// `card`: un aviso con el borde y el fondo de su color.
    private func aviso(_ e: EstiloMac, _ nota: SetupStep.Note, _ color: RGB) -> Border {
        let b = caja(e, textos(e, nota, 12.5, 11.5, color: EstiloMac.pincel(color)))
        b.background = EstiloMac.pincel(color, alfa: 0.10)
        b.borderBrush = EstiloMac.pincel(color, alfa: 0.5)
        b.borderThickness = Thickness(left: 1, top: 1, right: 1, bottom: 1)
        return b
    }

    private func caja(_ e: EstiloMac, _ dentro: FrameworkElement, margen: Double = 14, esquinas: Double = 9) -> Border {
        let b = Border()
        b.child = dentro
        b.background = e.panel(alfa: 0.5)
        b.cornerRadius = EstiloMac.radio(esquinas)
        b.padding = Thickness(left: margen, top: margen, right: margen, bottom: margen)
        return b
    }

    /// `toggleCard`.
    private func interruptor(_ e: EstiloMac, _ nota: SetupStep.Note, _ valor: Bool, id: String,
                             _ cambiar: @escaping (AsistenteInicio, Bool) -> Void) -> Border {
        let s = e.interruptor(valor) { [weak self] v in if let self { cambiar(self, v) } }
        s.verticalAlignment = .top
        s.margin = Thickness(left: 14, top: 0, right: 0, bottom: 0)
        AutomationProperties.setAutomationId(s, id)
        AutomationProperties.setName(s, nota.title)
        return caja(e, PiezasExplorador.enFila([(.star, [textos(e, nota, 13.5, 11, apagado: true)]), (.auto, [s])]))
    }

    /// `section`: el título de un apartado y su raya hasta el final.
    private func apartado(_ e: EstiloMac, _ titulo: String, _ color: RGB) -> Grid {
        let letra = EstiloMac.letra(titulo, tamano: 10, peso: 700, color: EstiloMac.pincel(color)), raya = Border()
        letra.characterSpacing = e.espaciado(10, 2.5)
        raya.height = 1
        raya.background = EstiloMac.pincel(color, alfa: 0.25)
        raya.verticalAlignment = .center
        raya.margin = Thickness(left: 8, top: 0, right: 0, bottom: 0)
        return PiezasExplorador.enFila([(.auto, [letra]), (.star, [raya])])
    }

    private func rotulo(_ e: EstiloMac, _ texto: String) -> TextBlock {
        let t = EstiloMac.letra(texto.uppercased(), tamano: 10, peso: 700, color: e.acento2)
        t.characterSpacing = e.espaciado(10, 2)
        return t
    }

    // (de Segoe MDL2 y Fluent: Checkbox, AddTo y Click)
    private static let casillaVacia = "\u{E739}"
    private static let anadir = "\u{ECC8}"
    private static let clic = "\u{E8B0}"
}

extension SetupStep {
    /// El de Segoe que más se parece al del Mac (Color, Font, Highlight…).
    var glifo: String {
        switch self {
        case .welcome: Glifo.sugerencia
        case .howto: Glifo.desconocido
        case .place: Glifo.carpeta
        case .themes: "\u{E790}"
        case .fonts: "\u{E8D2}"
        case .passwords: Glifo.llave
        case .highlight: "\u{E7E6}"
        case .install: Glifo.descargar
        }
    }
}
