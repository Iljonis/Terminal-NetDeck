import Foundation
import NetDeckCore
import class WindowsFoundation.Uri
import WinUI

/// Asistente de la primera vez, a ventana entera (como el del Mac): la lista de pasos a la izquierda y el paso a la
/// derecha. Bienvenida, tema, fuentes, contrasenas, registro, resaltado, primera sesion (opcional) y «todo listo».
/// Cada eleccion se aplica y se guarda al momento por `onChange`.
/// Sin `ContentDialog` (swift-winui 0.1.1 no tiene un camino sencillo): un solo panel que se reconstruye por paso.
final class AsistenteInicio {
    /// Capa opaca que tapa todo lo de debajo de la barra de titulo (la ventana la pone y la quita).
    let view = Grid()
    /// Crea la sesion; true si se guardo (si no, la ventana ya ha dicho por que en la barra de estado).
    var onCreateSession: ((EditableSession) -> Bool)?
    var onDone: (() -> Void)?
    /// Los ajustes de ahora, y a donde mandar los nuevos (la ventana los guarda y los aplica).
    var settings: () -> AjustesTerminal = { AjustesTerminal() }
    var onChange: ((AjustesTerminal) -> Void)?
    var estilo: () -> EstiloMac = { EstiloMac(tema: nil) }
    var reglasDeVistaPrevia: (() -> HighlightConfig)?
    /// «Elegir carpeta…» del paso de los registros (el mismo diálogo que Ajustes → Registro).
    var elegirCarpeta: (() -> URL?)?

    private enum Paso: Int, CaseIterable {
        case bienvenida, como, tema, fuentes, contrasenas, registro, resaltado, sesion, listo

        var titulo: String {
            switch self {
            case .bienvenida: L("Bienvenida")
            case .como: L("Cómo funciona")
            case .tema: L("Tema")
            case .fuentes: L("Fuentes")
            case .contrasenas: L("Contraseñas")
            case .registro: L("Registro de las sesiones")
            case .resaltado: L("Resaltado")
            case .sesion: L("Tu primer equipo")
            case .listo: L("Listo")
            }
        }
    }

    private var paso = Paso.bienvenida
    private let indicador = TextBlock()
    private let contenido = StackPanel()
    private let desplazamiento = ScrollViewer()
    private let navegacion = StackPanel()
    private let salida = StackPanel()
    private let lateral = Grid()
    private let lateralBorde = Border()
    private let lista = StackPanel()
    private let version = TextBlock()
    private var principal: Button?
    private var primero: Button?
    private var name = TextBox()
    private var host = TextBox()
    private var user = TextBox()
    private var port = TextBox()
    private var message = TextBlock()
    private var valores = ["", "", "", ""]
    private var botonesTema: [(id: String, boton: Button, nombre: TextBlock, titulo: String)] = []
    private var muestraResaltado: TextBlock?
    private var fondoMuestra: Border?

    init() {
        // Como un asistente de instalación: los pasos a la izquierda, lo de cada paso en medio (con su propio
        // desplazamiento, para los largos como el de temas) y los botones fijos abajo, siempre a la vista.
        columnas(view, [GridLength(value: 230, gridUnitType: .pixel), GridLength(value: 1, gridUnitType: .star)])

        filas(lateral, [GridLength(value: 1, gridUnitType: .star), GridLength(value: 1, gridUnitType: .auto)])
        lista.orientation = .vertical
        lista.spacing = 4
        version.text = "v" + UpdateChecker.currentVersion
        version.fontSize = 10
        version.opacity = 0.6
        Grid.setRow(version, Int32(1))
        lateral.children.append(lista)
        lateral.children.append(version)
        lateralBorde.padding = Thickness(left: 14, top: 20, right: 14, bottom: 14)
        lateralBorde.borderThickness = Thickness(left: 0, top: 0, right: 1, bottom: 0)
        lateralBorde.child = lateral
        view.children.append(lateralBorde)

        let derecha = Grid()
        filas(derecha, [GridLength(value: 1, gridUnitType: .auto), GridLength(value: 1, gridUnitType: .star),
                        GridLength(value: 1, gridUnitType: .auto)])
        indicador.fontSize = 11
        indicador.opacity = 0.7
        indicador.margin = Thickness(left: 28, top: 20, right: 28, bottom: 8)
        AutomationProperties.setAutomationId(indicador, "Asistente_Paso")
        contenido.orientation = .vertical
        contenido.maxWidth = 640
        contenido.horizontalAlignment = .left
        contenido.margin = Thickness(left: 28, top: 0, right: 28, bottom: 12)
        desplazamiento.content = contenido
        desplazamiento.verticalScrollBarVisibility = .auto
        desplazamiento.horizontalScrollBarVisibility = .disabled

        let pie = Grid()
        columnas(pie, [GridLength(value: 1, gridUnitType: .star), GridLength(value: 1, gridUnitType: .auto)])
        salida.orientation = .horizontal
        navegacion.orientation = .horizontal
        navegacion.spacing = 8
        Grid.setColumn(navegacion, Int32(1))
        pie.children.append(salida)
        pie.children.append(navegacion)
        pie.margin = Thickness(left: 28, top: 10, right: 28, bottom: 18)

        Grid.setRow(desplazamiento, Int32(1))
        Grid.setRow(pie, Int32(2))
        for hijo in [indicador, desplazamiento, pie] as [FrameworkElement] { derecha.children.append(hijo) }
        Grid.setColumn(derecha, Int32(1))
        view.children.append(derecha)
        // (el tabulador no sale del asistente a lo que hay tapado)
        view.tabFocusNavigation = .cycle
        view.visibility = .collapsed
    }

    private func filas(_ rejilla: Grid, _ altos: [GridLength]) {
        for alto in altos {
            let fila = RowDefinition()
            fila.height = alto
            rejilla.rowDefinitions.append(fila)
        }
    }

    private func columnas(_ rejilla: Grid, _ anchos: [GridLength]) {
        for ancho in anchos {
            let columna = ColumnDefinition()
            columna.width = ancho
            rejilla.columnDefinitions.append(columna)
        }
    }

    /// Vuelve a la primera pantalla.
    func start() {
        valores = ["", "", "", ""]
        paso = .bienvenida
        go(.bienvenida)
    }

    /// Los colores del tema de ahora, sin rehacer el paso (quien acaba de elegir algo sigue donde estaba).
    func vestir() {
        let e = estilo()
        view.background = e.fondo
        lateralBorde.background = e.barra
        lateralBorde.borderBrush = e.acento(alfa: 0.5)
        construirLista()
        construirPie()
    }

    /// El foco, en el botón principal: Intro avanza y el teclado no se queda en lo que hay debajo.
    func enfocar() {
        _ = try? (principal ?? primero)?.focus(.programmatic)
    }

    // MARK: - Navegacion

    private func go(_ nuevo: Paso) {
        if paso == .sesion { valores = [name.text, host.text, user.text, port.text] }
        // (otro paso empieza arriba; rehacer el mismo, al elegir una opción, conserva por dónde ibas)
        if paso != nuevo { _ = try? desplazamiento.changeView(nil, 0, nil, true) }
        paso = nuevo
        indicador.text = "\(nuevo.rawValue + 1)/\(Paso.allCases.count) · \(nuevo.titulo)"
        contenido.children.clear()
        botonesTema = []
        muestraResaltado = nil
        fondoMuestra = nil
        switch nuevo {
        case .bienvenida: buildWelcome()
        case .como: buildComo()
        case .tema: buildTema()
        case .fuentes: buildFuentes()
        case .contrasenas: buildContrasenas()
        case .registro: buildRegistro()
        case .resaltado: buildResaltado()
        case .sesion: buildFirst()
        case .listo: buildReady()
        }
        vestir()
        enfocar()
    }

    private func construirLista() {
        let e = estilo()
        lista.children.clear()
        primero = nil
        if let logo = logo(40) { lista.children.append(logo) }
        for otro in Paso.allCases {
            let actual = otro == paso
            let boton = Button()
            let texto = EstiloMac.letra((otro.rawValue < paso.rawValue ? "\u{2713} " : "") + otro.titulo, tamano: 13,
                                        peso: actual ? 700 : 400, color: actual ? e.texto : e.apagado)
            texto.textWrapping = .wrap
            boton.content = texto
            boton.horizontalAlignment = .stretch
            boton.horizontalContentAlignment = .left
            let fondo = actual ? e.panel(alfa: 0.8) : e.transparente
            boton.background = fondo
            boton.borderThickness = Thickness(left: 0, top: 0, right: 0, bottom: 0)
            EstiloMac.conservarColores(boton, encima: e.acento(alfa: 0.18), pulsado: e.acento(alfa: 0.3), borde: fondo)
            boton.cornerRadius = EstiloMac.radio(6)
            boton.padding = Thickness(left: 10, top: 6, right: 10, bottom: 6)
            AutomationProperties.setAutomationId(boton, "Asistente_Lista_\(otro.rawValue)")
            AutomationProperties.setName(boton, otro.titulo)
            boton.click.addHandler { [weak self] _, _ in self?.go(otro) }
            lista.children.append(boton)
        }
    }

    private func construirPie() {
        salida.children.clear()
        navegacion.children.clear()
        principal = nil
        // (sin ✕ ni Esc: «Omitir» está en todos los pasos menos en el último)
        if paso != .listo {
            let omitir = button(L("Omitir"), id: "Asistente_OmitirTodo") { [weak self] in self?.onDone?() }
            salida.children.append(omitir)
            primero = omitir
        }
        if paso != .bienvenida, paso != .listo, let anterior = Paso(rawValue: paso.rawValue - 1) { atras(anterior) }
        switch paso {
        case .sesion:
            avance(L("Crear sesi\u{00F3}n"), id: "Asistente_Crear") { [weak self] in self?.create() }
        case .listo:
            avance(L("Empezar"), id: "Asistente_Empezar") { [weak self] in self?.onDone?() }
        default:
            guard let destino = Paso(rawValue: paso.rawValue + 1) else { return }
            avance(L("Siguiente") + " \u{2192}", id: "Asistente_Siguiente") { [weak self] in self?.go(destino) }
        }
    }

    private func atras(_ destino: Paso) {
        navegacion.children.append(button("\u{2190} " + L("Atrás"), id: "Asistente_Atras") { [weak self] in self?.go(destino) })
    }

    private func avance(_ titulo: String, id: String, _ accion: @escaping () -> Void) {
        let boton = button(titulo, id: id, principal: true, accion)
        principal = boton
        navegacion.children.append(boton)
    }

    // MARK: - Piezas

    private func heading(_ text: String) -> TextBlock {
        let title = TextBlock()
        title.text = text
        title.fontSize = 22
        title.margin = Thickness(left: 0, top: 0, right: 0, bottom: 8)
        return title
    }

    private func paragraph(_ text: String) -> TextBlock {
        let block = TextBlock()
        block.text = text
        block.textWrapping = .wrap
        block.margin = Thickness(left: 0, top: 0, right: 0, bottom: 12)
        return block
    }

    private func small(_ text: String) -> TextBlock {
        let block = TextBlock()
        block.text = text
        block.textWrapping = .wrap
        block.fontSize = 11
        block.opacity = 0.7
        block.margin = Thickness(left: 0, top: 2, right: 0, bottom: 8)
        return block
    }

    private func sectionTitle(_ text: String) -> TextBlock {
        let block = TextBlock()
        block.text = text.uppercased()
        block.fontSize = 11
        block.opacity = 0.7
        block.margin = Thickness(left: 0, top: 10, right: 0, bottom: 4)
        return block
    }

    /// Boton con el estilo del tema: el principal relleno con el color de la pestana, el resto con borde de acento.
    private func button(_ title: String, id: String, principal: Bool = false, _ action: @escaping () -> Void) -> Button {
        let e = estilo()
        let button = Button()
        button.content = EstiloMac.letra(title, tamano: 12, peso: principal ? 700 : 500, color: principal ? e.sobrePestana : e.texto)
        let borde = e.acento(alfa: principal ? 1 : 0.6)
        button.background = principal ? e.pestana : e.panel(alfa: 0.6)
        button.name = principal ? BrilloControles.principal : ""
        button.borderBrush = borde
        button.borderThickness = Thickness(left: 1, top: 1, right: 1, bottom: 1)
        // (con el raton encima o pulsado, la plantilla de WinUI pone su gris: se sustituye por los colores del tema)
        EstiloMac.conservarColores(button, encima: principal ? e.pestana : e.acento(alfa: 0.18),
                                   pulsado: principal ? e.pestana : e.acento(alfa: 0.3), borde: borde)
        button.cornerRadius = EstiloMac.radio(5)
        button.minHeight = 28
        button.padding = Thickness(left: 14, top: 3, right: 14, bottom: 3)
        button.click.addHandler { _, _ in action() }
        AutomationProperties.setAutomationId(button, id)
        AutomationProperties.setName(button, title)
        return button
    }

    private func aplicar(_ cambio: (inout AjustesTerminal) -> Void) {
        var ajustes = settings()
        cambio(&ajustes)
        onChange?(ajustes)
    }

    /// Etiqueta a la izquierda y el interruptor a la derecha.
    private func interruptor(_ etiqueta: String, _ valor: Bool, id: String,
                             _ cambio: @escaping (inout AjustesTerminal, Bool) -> Void,
                             despues: (() -> Void)? = nil) -> Grid {
        let fila = Grid()
        let c0 = ColumnDefinition()
        c0.width = GridLength(value: 1, gridUnitType: .star)
        let c1 = ColumnDefinition()
        c1.width = GridLength(value: 1, gridUnitType: .auto)
        fila.columnDefinitions.append(c0)
        fila.columnDefinitions.append(c1)
        let texto = TextBlock()
        texto.text = etiqueta
        texto.textWrapping = .wrap
        texto.verticalAlignment = .center
        let interruptor = ToggleSwitch()
        interruptor.isOn = valor
        interruptor.onContent = ""
        interruptor.offContent = ""
        interruptor.minWidth = 0
        AutomationProperties.setAutomationId(interruptor, id)
        AutomationProperties.setName(interruptor, etiqueta)
        interruptor.toggled.addHandler { [weak self] origen, _ in
            guard let interruptor = origen as? ToggleSwitch else { return }
            let encendido = interruptor.isOn
            self?.aplicar { cambio(&$0, encendido) }
            despues?()
        }
        Grid.setColumn(texto, Int32(0))
        Grid.setColumn(interruptor, Int32(1))
        fila.children.append(texto)
        fila.children.append(interruptor)
        fila.margin = Thickness(left: 0, top: 4, right: 0, bottom: 4)
        return fila
    }

    private func selector(_ opciones: [(valor: String, texto: String)], _ actual: String, id: String,
                          _ elegir: @escaping (String) -> Void) -> ComboBox {
        let combo = ComboBox()
        combo.minWidth = 260
        for opcion in opciones { combo.items.append(opcion.texto) }
        combo.selectedIndex = Int32(opciones.firstIndex { $0.valor == actual } ?? 0)
        AutomationProperties.setAutomationId(combo, id)
        combo.selectionChanged.addHandler { origen, _ in
            guard let combo = origen as? ComboBox, opciones.indices.contains(Int(combo.selectedIndex)) else { return }
            elegir(opciones[Int(combo.selectedIndex)].valor)
        }
        return combo
    }

    /// Botones de una sola eleccion, juntos; al elegir se reconstruye el paso para marcar el nuevo.
    private func segmentos(_ opciones: [(valor: String, texto: String)], _ actual: String, id: String,
                           _ elegir: @escaping (String) -> Void) -> StackPanel {
        let e = estilo()
        let fila = StackPanel()
        fila.orientation = .horizontal
        fila.spacing = 2
        for opcion in opciones {
            let boton = Button()
            let elegido = opcion.valor == actual
            boton.content = EstiloMac.letra(opcion.texto, tamano: 12, peso: elegido ? 600 : 400,
                                            color: elegido ? e.sobrePestana : e.texto)
            boton.background = elegido ? e.pestana : e.panel(alfa: 0.6)
            boton.borderThickness = Thickness(left: 0, top: 0, right: 0, bottom: 0)
            boton.cornerRadius = EstiloMac.radio(5)
            boton.padding = Thickness(left: 12, top: 4, right: 12, bottom: 4)
            AutomationProperties.setAutomationId(boton, "\(id)_\(opcion.valor)")
            AutomationProperties.setName(boton, opcion.texto)
            boton.click.addHandler { [weak self] _, _ in
                guard let self else { return }
                elegir(opcion.valor)
                self.go(self.paso)
            }
            fila.children.append(boton)
        }
        return fila
    }

    // MARK: - Pasos

    /// El logo de NetDeck (Assets junto al .exe); nil si no esta (p. ej. una compilacion suelta).
    private func logo(_ lado: Double) -> Image? {
        let archivo = URL(fileURLWithPath: CommandLine.arguments.first ?? "")
            .deletingLastPathComponent().appendingPathComponent("Assets/Square150x150Logo.png")
        guard FileManager.default.fileExists(atPath: archivo.path) else { return nil }
        let imagen = Image()
        imagen.source = BitmapImage(Uri("file:///" + archivo.path.replacingOccurrences(of: "\\", with: "/")))
        imagen.width = lado
        imagen.height = lado
        imagen.horizontalAlignment = .left
        imagen.margin = Thickness(left: 0, top: 0, right: 0, bottom: 10)
        AutomationProperties.setName(imagen, "NetDeck")
        return imagen
    }

    private func buildWelcome() {
        if let logo = logo(96) { contenido.children.append(logo) }
        contenido.children.append(heading(L("Bienvenido a Terminal NetDeck")))
        contenido.children.append(paragraph(L("Esta app sirve para entrar en tus equipos de red y servidores. Los guardas una vez y después entras con un clic, sin escribir la IP ni el usuario.")))
        contenido.children.append(paragraph(L("Ahora eliges cómo se ve y cómo se guardan las contraseñas. Si no sabes qué poner, pulsa «Siguiente»: lo que viene marcado funciona.")))
    }

    /// Las tres cosas del primer día, antes de elegir nada.
    private func buildComo() {
        contenido.children.append(heading(L("Cómo funciona")))
        let pasos = [(L("1. Añade un equipo"), L("Pulsa «+» y escribe su IP y tu usuario.")),
                     (L("2. Conecta"), L("Haz clic en su nombre, a la izquierda.")),
                     (L("3. Guarda la contraseña"), L("La primera vez la escribes; si la guardas, la app la pone por ti."))]
        for (titulo, explicacion) in pasos {
            let nombre = paragraph(titulo)
            nombre.fontSize = 16
            nombre.margin = Thickness(left: 0, top: 6, right: 0, bottom: 2)
            contenido.children.append(nombre)
            contenido.children.append(paragraph(explicacion))
        }
    }

    private func buildTema() {
        contenido.children.append(heading(L("Tema")))
        contenido.children.append(paragraph(L("Haz clic en uno para usarlo: toda la app lo adopta al momento. Puedes cambiarlo cuando quieras en Ajustes.")))
        let actual = settings().idTemaActual
        let temas = TemasTerminal.disponibles()
        var grupos: [String] = []
        for tema in temas where !grupos.contains(tema.group) { grupos.append(tema.group) }
        for grupo in grupos {
            contenido.children.append(sectionTitle(grupo))
            for tema in temas where tema.group == grupo {
                let (boton, nombre) = filaTema(tema, elegido: tema.id == actual)
                botonesTema.append((tema.id, boton, nombre, tema.name))
                contenido.children.append(boton)
            }
        }
    }

    private func filaTema(_ tema: Theme, elegido: Bool) -> (Button, TextBlock) {
        let e = estilo()
        let boton = Button()
        let fila = StackPanel()
        fila.orientation = .horizontal
        fila.spacing = 10
        let muestras = StackPanel()
        muestras.orientation = .horizontal
        muestras.spacing = 2
        muestras.verticalAlignment = .center
        for color in [tema.bar, tema.panel, tema.accent, tema.accent2, tema.good, tema.bad] {
            let muestra = Border()
            muestra.width = 14
            muestra.height = 14
            muestra.cornerRadius = EstiloMac.radio(3)
            muestra.background = EstiloMac.pincel(color)
            muestras.children.append(muestra)
        }
        let textos = StackPanel()
        textos.orientation = .vertical
        let nombre = EstiloMac.letra(tema.name + (elegido ? "  \u{2713}" : ""), tamano: 13, peso: 600, color: e.texto)
        textos.children.append(nombre)
        if !tema.summary.isEmpty {
            let resumen = EstiloMac.letra(tema.summary, tamano: 11, color: e.apagado)
            resumen.textWrapping = .wrap
            textos.children.append(resumen)
        }
        fila.children.append(muestras)
        fila.children.append(textos)
        boton.content = fila
        boton.horizontalAlignment = .stretch
        boton.horizontalContentAlignment = .left
        boton.background = e.panel(alfa: 0.6)
        boton.cornerRadius = EstiloMac.radio(8)
        boton.padding = Thickness(left: 10, top: 6, right: 10, bottom: 6)
        boton.margin = Thickness(left: 0, top: 0, right: 0, bottom: 3)
        boton.borderBrush = e.acento
        boton.borderThickness = elegido ? Thickness(left: 2, top: 2, right: 2, bottom: 2)
                                        : Thickness(left: 0, top: 0, right: 0, bottom: 0)
        AutomationProperties.setAutomationId(boton, "Asistente_Tema_\(tema.id)")
        AutomationProperties.setName(boton, tema.name)
        boton.click.addHandler { [weak self] _, _ in
            guard let self else { return }
            self.aplicar { $0.temaAuto = false; $0.temaTerminal = tema.id }
            self.marcarTema(tema.id)
        }
        return (boton, nombre)
    }

    /// Marca el tema elegido sin reconstruir la lista (no pierde la posicion de desplazamiento).
    private func marcarTema(_ id: String) {
        let e = estilo()
        for (otro, boton, nombre, titulo) in botonesTema {
            boton.borderBrush = e.acento
            boton.borderThickness = otro == id ? Thickness(left: 2, top: 2, right: 2, bottom: 2)
                                                : Thickness(left: 0, top: 0, right: 0, bottom: 0)
            nombre.text = titulo + (otro == id ? "  \u{2713}" : "")
        }
    }

    private func buildFuentes() {
        let ajustes = settings()
        contenido.children.append(heading(L("Fuentes")))
        contenido.children.append(paragraph(L("La del terminal y la de la interfaz. Se pueden cambiar cuando quieras en Ajustes \u{2192} Fuentes.")))
        let terminales = AjustesTerminal.fuentes
        var opcionesTerminal = terminales.map { (valor: $0, texto: $0) }
        if !terminales.contains(ajustes.fuente) { opcionesTerminal.insert((ajustes.fuente, ajustes.fuente), at: 0) }
        contenido.children.append(sectionTitle(L("Terminal")))
        contenido.children.append(selector(opcionesTerminal, ajustes.fuente, id: "Asistente_FuenteTerminal") { [weak self] fuente in
            self?.aplicar { $0.fuente = fuente }
        })
        var opcionesInterfaz: [(valor: String, texto: String)] = [
            ("", L("La del tema")), ("system", L("Monoespaciada del sistema")),
        ]
        for nombre in ["Segoe UI Variable", "Segoe UI", "Arial", "Tahoma", "Verdana"] + terminales
        where !opcionesInterfaz.contains(where: { $0.valor == nombre }) {
            opcionesInterfaz.append((nombre, nombre))
        }
        contenido.children.append(sectionTitle(L("Interfaz")))
        contenido.children.append(selector(opcionesInterfaz, ajustes.fuenteInterfaz, id: "Asistente_FuenteInterfaz") { [weak self] fuente in
            self?.aplicar { $0.fuenteInterfaz = fuente }
        })
        let recomendadas = fuentesRecomendadas(para: ajustes.idTemaActual)
        if !recomendadas.isEmpty {
            contenido.children.append(sectionTitle(L("Recomendadas por tus temas")))
            for nombre in recomendadas {
                let boton = button(nombre + (nombre == ajustes.fuente ? "  \u{2713}" : ""), id: "Asistente_Recomendada_\(nombre)") { [weak self] in
                    guard let self else { return }
                    self.aplicar { $0.fuente = nombre }
                    self.go(.fuentes)
                }
                boton.margin = Thickness(left: 0, top: 0, right: 0, bottom: 3)
                contenido.children.append(boton)
            }
        }
    }

    /// La fuente oficial del tema y la de los de su grupo (8 como mucho): lo mismo que recomienda el asistente del Mac.
    private func fuentesRecomendadas(para id: String) -> [String] {
        var lista: [String] = []
        if let tema = TemasTerminal.tema(id: id) {
            if let fuente = tema.fonts.first { lista.append(fuente) }
            for hermano in TemasTerminal.disponibles() where hermano.group == tema.group {
                if let fuente = hermano.fonts.first, !lista.contains(fuente) { lista.append(fuente) }
            }
        }
        return Array(lista.prefix(8))
    }

    private func buildContrasenas() {
        let ajustes = settings()
        contenido.children.append(heading(L("Contraseñas")))
        contenido.children.append(paragraph(L("Las contraseñas se guardan cifradas en este ordenador, en el Administrador de credenciales de Windows, no en un archivo de la app.")))
        contenido.children.append(interruptor(L("Poner mi contraseña guardada al conectar"), ajustes.contrasenaAutomatica,
                                              id: "Asistente_ContrasenaAutomatica") { $0.contrasenaAutomatica = $1 })
        contenido.children.append(small(L("Al abrir SSH o SFTP usa solo la contraseña asignada a esa sesión y a cada salto. Si falta, te la pide; Telnet se inicia a mano. Si no vale, te la pide a ti (no se bloquea).")))
        contenido.children.append(sectionTitle(L("Cuando ya estás en un equipo y saltas a otro escribiendo «ssh» o «telnet»")))
        let opciones: [(valor: String, texto: String)] = [
            (PasswordAutomation.Mode.autoType.rawValue, L("Ponerla sola")),
            (PasswordAutomation.Mode.suggest.rawValue, L("Preguntarme antes (sale un botón)")),
            (PasswordAutomation.Mode.off.rawValue, L("No hacer nada")),
        ]
        contenido.children.append(segmentos(opciones, ajustes.modoClaveEquipo.rawValue, id: "Asistente_ModoClave") { [weak self] valor in
            guard let modo = PasswordAutomation.Mode(rawValue: valor) else { return }
            self?.aplicar { $0.modoClaveEquipo = modo }
        })
        contenido.children.append(small(L("La app nunca pone la contraseña de un usuario distinto del que te piden.")))
    }

    /// Dónde se guardan los registros de las sesiones, y poder cambiarlo ya (lo mismo que Ajustes → Registro).
    private func buildRegistro() {
        let ajustes = settings()
        contenido.children.append(heading(L("Registro de las sesiones")))
        contenido.children.append(paragraph(L("Cada sesión puede grabarse en un archivo de texto con todo lo que sale en el terminal, para buscar después o guardar las evidencias de un cambio. Se puede cambiar cuando quieras en Ajustes → Registro.")))
        contenido.children.append(interruptor(L("Grabar todas las sesiones a un archivo"), ajustes.grabarSesiones,
                                              id: "Asistente_GrabarSesiones") { $0.grabarSesiones = $1 })
        contenido.children.append(sectionTitle(L("Carpeta de los registros")))
        let ruta = TextBlock()
        ruta.text = AppPaths.shown(ajustes.urlRegistro.path)
        ruta.textWrapping = .wrap
        ruta.isTextSelectionEnabled = true
        ruta.fontFamily = EstiloMac.fuenteMono
        ruta.margin = Thickness(left: 0, top: 0, right: 0, bottom: 6)
        AutomationProperties.setAutomationId(ruta, "Asistente_CarpetaRegistros")
        contenido.children.append(ruta)
        let botones = StackPanel()
        botones.orientation = .horizontal
        botones.spacing = 8
        botones.children.append(button(L("Elegir carpeta…"), id: "Asistente_ElegirCarpetaRegistros") { [weak self] in
            guard let self, let carpeta = self.elegirCarpeta?() else { return }
            self.aplicar { $0.carpetaRegistros = carpeta.path }
            self.go(.registro)
        })
        let porDefecto = SessionLogger.defaultDirectory.path
        if ajustes.carpetaRegistros != porDefecto {
            botones.children.append(button(L("La predeterminada"), id: "Asistente_CarpetaRegistrosPorDefecto") { [weak self] in
                self?.aplicar { $0.carpetaRegistros = porDefecto }
                self?.go(.registro)
            })
        }
        contenido.children.append(botones)
        contenido.children.append(small(L("Los registros se guardan sólo en este equipo. Si contienen configuraciones o contraseñas escritas a mano, guárdalos en una carpeta tuya, no en una compartida.")))
    }

    private func buildResaltado() {
        let ajustes = settings()
        contenido.children.append(heading(L("Resaltado")))
        contenido.children.append(paragraph(L("Colores en la salida de los equipos, como ChromaTerm: interfaces, IPs, estados, dBm, errores, prompts…")))
        contenido.children.append(interruptor(L("Resaltar la salida de los equipos"), ajustes.resaltado, id: "Asistente_Resaltado",
                                              { $0.resaltado = $1 }, despues: { [weak self] in self?.pintarMuestra() }))
        contenido.children.append(sectionTitle(L("Vista previa")))
        let muestra = TextBlock()
        muestra.isTextSelectionEnabled = true
        muestra.textWrapping = .wrap
        let fondo = Border()
        fondo.padding = Thickness(left: 12, top: 12, right: 12, bottom: 12)
        fondo.child = muestra
        muestraResaltado = muestra
        fondoMuestra = fondo
        contenido.children.append(fondo)
        pintarMuestra()
    }

    private func pintarMuestra() {
        guard let muestra = muestraResaltado, let fondo = fondoMuestra else { return }
        let ajustes = settings()
        let cfg = reglasDeVistaPrevia?() ?? HighlightConfig()
        let tema = ajustes.temaPersonalizado() ?? estilo().tema
        muestra.fontFamily = Arranque.familia(ajustes.fuente)
        muestra.fontSize = Double(ajustes.tamano)
        muestra.foreground = EstiloMac.pincel(tema.text)
        fondo.background = EstiloMac.pincel(tema.solid.background)
        // (la misma muestra y los mismos trozos que Ajustes y el Mac: `HighlightSample`)
        MuestraResaltado.pintar(muestra, HighlightSample.text,
                                con: ajustes.resaltado ? Highlighter(rules: cfg.rules, palette: cfg.palette) : nil, paleta: cfg.palette)
    }

    private func buildFirst() {
        contenido.children.append(heading(L("Añade tu primer equipo")))
        contenido.children.append(paragraph(L("Sólo hacen falta un nombre y la IP. Si no tienes uno a mano, pulsa «Omitir».")))
        name = TextBox()
        host = TextBox()
        user = TextBox()
        port = TextBox()
        name.text = valores[0]
        host.text = valores[1]
        user.text = valores[2]
        port.text = valores[3]
        let fields: [(String, TextBox, String)] = [
            (L("Nombre para reconocerlo (por ejemplo, core-01)"), name, "Asistente_Nombre"),
            (L("IP o nombre del equipo (192.0.2.10)"), host, "Asistente_Equipo"),
            (L("Tu usuario en ese equipo (vacío: \(AppPaths.userName))"), user, "Asistente_Usuario"),
            (L("Puerto (vacío: el 22, el normal)"), port, "Asistente_Puerto"),
        ]
        for (label, box, id) in fields {
            let caption = TextBlock()
            caption.text = label
            caption.fontSize = 12
            caption.opacity = 0.7
            AutomationProperties.setAutomationId(box, id)
            let item = StackPanel()
            item.orientation = .vertical
            item.spacing = 2
            item.margin = Thickness(left: 0, top: 0, right: 0, bottom: 6)
            item.children.append(caption)
            item.children.append(box)
            contenido.children.append(item)
        }
        port.placeholderText = "22"
        message = TextBlock()
        message.textWrapping = .wrap
        message.margin = Thickness(left: 0, top: 4, right: 0, bottom: 0)
        AutomationProperties.setAutomationId(message, "Asistente_Mensaje")
        contenido.children.append(message)
    }

    private func buildReady() {
        let ajustes = settings()
        contenido.children.append(heading(L("¡Todo listo!")))
        let tema = TemasTerminal.tema(id: ajustes.idTemaActual)?.name ?? ajustes.idTemaActual
        let modo: String
        switch ajustes.modoClaveEquipo {
        case .autoType: modo = L("ponerla sola")
        case .suggest: modo = L("preguntarme antes")
        case .off: modo = L("no hacer nada")
        }
        contenido.children.append(small(L("Tema") + ": \(tema)"))
        contenido.children.append(small(L("Fuente del terminal") + ": \(ajustes.fuente)"))
        contenido.children.append(small(L("Contraseñas") + ": " + (ajustes.contrasenaAutomatica ? L("sesión automática") : L("sesión a mano"))
                                        + " · " + L("equipos") + ": \(modo)"))
        contenido.children.append(small(L("Registro de las sesiones") + ": "
                                        + (ajustes.grabarSesiones ? AppPaths.tilde(ajustes.urlRegistro.path) : L("no"))))
        contenido.children.append(small(L("Resaltado") + ": " + (ajustes.resaltado ? L("sí") : L("no"))))
        contenido.children.append(paragraph(L("Ya está. Tu equipo está a la izquierda: haz clic en él para entrar. Todo esto se cambia en Ajustes.")))
    }

    private func create() {
        let trimmed = { (box: TextBox) in box.text.trimmingCharacters(in: .whitespacesAndNewlines) }
        guard !trimmed(name).isEmpty, !trimmed(host).isEmpty else {
            message.text = L("Escribe al menos un nombre y un equipo")
            return
        }
        var session = EditableSession.new(group: "General", name: trimmed(name))
        session.host = trimmed(host)
        if !trimmed(user).isEmpty { session.user = trimmed(user) }
        if !trimmed(port).isEmpty { session.port = trimmed(port) }
        message.text = ""
        if onCreateSession?(session) == true { go(.listo) }
    }
}
