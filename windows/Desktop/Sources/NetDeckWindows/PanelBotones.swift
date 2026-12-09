import Foundation
import NetDeckCore
import struct UWP.FontWeight
import WinUI

/// El editor de botones de órdenes, con la distribución del Mac (`ButtonEditor` en `Buttons.swift`): a la izquierda la
/// lista agrupada por categorías (elegir uno lo abre en el formulario) y a la derecha el formulario del botón elegido.
/// El autor, el 09-12: «no es sencillo usarlos, es más fácil como en el Mac la distribución» y la tecla «deberia de salir
/// un popup para poder elegir o un desplegable». Cada «Guardar» escribe botones.txt al momento (lo hace `NetDeckWindows`).
final class PanelBotones {
    /// Lo que se pide sobre una categoría (el grupo de los botones), como el menú de categoría del Mac (`Buttons.swift`). Lo
    /// hace `NetDeckWindows` con las operaciones de `ButtonFile` del núcleo y guarda botones.txt.
    enum AccionCategoria {
        case nueva
        case renombrar(String)
        case mover(String, Int)
        case borrar(String)
    }

    static let modos: [CommandButton.Mode] = [.run, .type, .pass, .clave, .login, .session]
    /// Las teclas que se pueden elegir, como en el Mac: ninguna, y F1…F12 solas o con Mayús, Alt o Ctrl.
    static let teclas = [""] + (1...12).flatMap { n in ["", "S-", "M-", "C-"].map { "\($0)F\(n)" } }

    let view = ScrollViewer()
    var onUse: ((CommandButton) -> Void)?
    var onSave: ((CommandButton, CommandButton.ID?) -> Void)?
    var onCategoria: ((AccionCategoria) -> Void)?
    var onQuitarRepetidos: (() -> Void)?
    /// Sólo con la lista vacía: escribe los botones de muestra (`ButtonFile.samples`).
    var onEjemplos: (() -> Void)?
    var onClose: (() -> Void)?

    private let filas = StackPanel()
    private let vacio = TextBlock()
    private let ejemplos = Button()
    private let aplicar = Button()
    private let tituloFormulario = TextBlock()
    private let grupo = TextBox()
    private let nombre = TextBox()
    private let orden = TextBox()
    private let tecla = ComboBox()
    private let teclaRepetida = TextBlock()
    private let modo = ComboBox()
    private let ayudaModo = TextBlock()
    private let categorias = ComboBox()
    private let renombrarCategoria = Button()
    private let subirCategoria = Button()
    private let bajarCategoria = Button()
    private let borrarCategoria = Button()
    private let avisoRepetidos = TextBlock()
    private let quitarRepetidos = Button()
    private var botones: [CommandButton] = []
    private var repetidos: Set<CommandButton.ID> = []
    private var grupos: [String] = []
    private var teclasMostradas: [String] = PanelBotones.teclas
    private var original: CommandButton?

    private static func editorTitle(_ mode: CommandButton.Mode) -> String {
        switch mode {
        case .pass:  return L("Contraseña (Llavero)")
        case .clave: return L("Contraseña (literal)")
        default:     return mode.title
        }
    }

    /// «S-F5» → «Mayús+F5»; «M-» es Alt en Windows (Opción en el Mac).
    static func nombreTecla(_ k: String) -> String {
        guard !k.isEmpty else { return L("(ninguna)") }
        return k.replacingOccurrences(of: "C-", with: L("Ctrl+"))
            .replacingOccurrences(of: "M-", with: L("Alt+"))
            .replacingOccurrences(of: "S-", with: L("Mayús+"))
    }

    init() {
        let raiz = Grid()
        raiz.columnSpacing = 18
        raiz.margin = Thickness(left: 8, top: 4, right: 8, bottom: 8)
        for (ancho, tipo) in [(300.0, GridUnitType.pixel), (1, .star)] {
            let columna = ColumnDefinition()
            columna.width = GridLength(value: ancho, gridUnitType: tipo)
            raiz.columnDefinitions.append(columna)
        }
        raiz.maxWidth = 980
        raiz.horizontalAlignment = .left

        // ── Izquierda: la lista, como la del Mac (por categorías, con su tecla a la derecha)
        let izquierda = StackPanel()
        izquierda.spacing = 8
        let titulo = TextBlock()
        titulo.text = L("Botones de órdenes")
        titulo.fontSize = 20
        filas.spacing = 1
        AutomationProperties.setAutomationId(filas, "Botones_Lista")
        vacio.text = L("Todavía no hay botones. Crea uno con «Nuevo» o empieza con los de ejemplo y edítalos a tu gusto.")
        vacio.textWrapping = .wrap
        vacio.opacity = 0.75
        ejemplos.content = L("Empezar con los de ejemplo")
        ToolTipService.setToolTip(ejemplos, L("Unos botones de muestra (Cisco, Juniper, Huawei, Linux, ping…) para editarlos a tu gusto"))
        AutomationProperties.setAutomationId(ejemplos, "Botones_Ejemplos")
        ejemplos.click.addHandler { [weak self] _, _ in self?.onEjemplos?() }
        let nuevo = Button()
        nuevo.content = L("Nuevo")
        AutomationProperties.setAutomationId(nuevo, "Botones_Nuevo")
        nuevo.click.addHandler { [weak self] _, _ in
            guard let self else { return }
            self.draft(nil)
            self.grupo.text = self.categoriaElegida() ?? ""
            self.pintarFilas()
        }
        let filaNuevo = StackPanel()
        filaNuevo.orientation = .horizontal
        filaNuevo.spacing = 8
        filaNuevo.children.append(nuevo)
        filaNuevo.children.append(ejemplos)

        // Botones repetidos en su categoría (la regla es la del núcleo, ButtonFile.repeats; la misma que en el Mac)
        avisoRepetidos.textWrapping = .wrap
        avisoRepetidos.visibility = .collapsed
        quitarRepetidos.content = L("Quitar los repetidos")
        quitarRepetidos.visibility = .collapsed
        ToolTipService.setToolTip(quitarRepetidos,
            L("Quita los botones iguales a otro de su categoría (mismo nombre, modo y orden). Los que sólo se llaman igual se quedan."))
        AutomationProperties.setAutomationId(quitarRepetidos, "Botones_QuitarRepetidos")
        quitarRepetidos.click.addHandler { [weak self] _, _ in self?.onQuitarRepetidos?() }

        // Categorías: crear, renombrar, ordenar y borrar (mover un botón a otra es cambiar su «Categoría» y guardar)
        categorias.header = L("Categoría")
        categorias.horizontalAlignment = .stretch
        let nuevaCategoria = Button()
        nuevaCategoria.content = L("Nueva categoría")
        renombrarCategoria.content = L("Renombrar…")
        subirCategoria.content = "\u{2191}"
        bajarCategoria.content = "\u{2193}"
        ToolTipService.setToolTip(subirCategoria, L("Subir la categoría"))
        ToolTipService.setToolTip(bajarCategoria, L("Bajar la categoría"))
        AutomationProperties.setName(subirCategoria, L("Subir la categoría"))
        AutomationProperties.setName(bajarCategoria, L("Bajar la categoría"))
        borrarCategoria.content = L("Borrar con sus botones…")
        AutomationProperties.setAutomationId(categorias, "Botones_Categorias")
        AutomationProperties.setAutomationId(nuevaCategoria, "Botones_NuevaCategoria")
        categorias.selectionChanged.addHandler { [weak self] _, _ in self?.updateCategoriaButtons() }
        nuevaCategoria.click.addHandler { [weak self] _, _ in self?.onCategoria?(.nueva) }
        renombrarCategoria.click.addHandler { [weak self] _, _ in
            guard let self, let g = self.categoriaElegida() else { return }
            self.onCategoria?(.renombrar(g))
        }
        subirCategoria.click.addHandler { [weak self] _, _ in
            guard let self, let g = self.categoriaElegida() else { return }
            self.onCategoria?(.mover(g, -1))
        }
        bajarCategoria.click.addHandler { [weak self] _, _ in
            guard let self, let g = self.categoriaElegida() else { return }
            self.onCategoria?(.mover(g, 1))
        }
        borrarCategoria.click.addHandler { [weak self] _, _ in
            guard let self, let g = self.categoriaElegida() else { return }
            self.onCategoria?(.borrar(g))
        }
        let filaCategorias = StackPanel()
        filaCategorias.orientation = .horizontal
        filaCategorias.spacing = 6
        for control in [nuevaCategoria, renombrarCategoria, subirCategoria, bajarCategoria] {
            filaCategorias.children.append(control)
        }
        for control in [titulo as FrameworkElement, filaNuevo, vacio, filas, avisoRepetidos, quitarRepetidos,
                        categorias, filaCategorias, borrarCategoria] {
            izquierda.children.append(control)
        }

        // ── Derecha: el formulario del botón elegido
        let form = StackPanel()
        form.spacing = 10
        form.maxWidth = 620
        form.horizontalAlignment = .stretch
        tituloFormulario.fontSize = 16
        tituloFormulario.fontWeight = FontWeight(weight: 600)
        grupo.header = L("Categoría")
        nombre.header = L("Nombre")
        modo.header = L("Modo")
        for m in Self.modos { modo.items.append(Self.editorTitle(m)) }
        modo.selectedIndex = 0
        modo.minWidth = 260
        tecla.header = L("Tecla rápida")
        tecla.minWidth = 260
        AutomationProperties.setAutomationId(tecla, "Botones_Tecla")
        teclaRepetida.foreground = EstiloMac.actual.aviso
        teclaRepetida.visibility = .collapsed
        ayudaModo.textWrapping = .wrap
        ayudaModo.opacity = 0.75
        ayudaModo.fontSize = 12
        pintarTeclas(nil)
        updateOrdenHeader()
        modo.selectionChanged.addHandler { [weak self] _, _ in self?.updateOrdenHeader() }
        tecla.selectionChanged.addHandler { [weak self] _, _ in self?.avisarTeclaRepetida() }

        aplicar.content = L("Probar en la pestaña activa")
        let guardar = Button()
        guardar.content = L("Guardar")
        let cerrar = Button()
        cerrar.content = L("Cerrar")
        AutomationProperties.setAutomationId(aplicar, "Botones_Usar")
        AutomationProperties.setAutomationId(guardar, "Botones_Guardar")
        aplicar.click.addHandler { [weak self] _, _ in
            guard let self, let button = self.original else { return }
            self.onUse?(button)
        }
        guardar.click.addHandler { [weak self] _, _ in
            guard let self else { return }
            let idx = Int(self.modo.selectedIndex)
            guard Self.modos.indices.contains(idx) else { return }
            let g = self.grupo.text.trimmingCharacters(in: .whitespaces)
            let n = self.nombre.text.trimmingCharacters(in: .whitespaces)
            let o = self.orden.text.trimmingCharacters(in: .whitespaces)
            let h = self.teclaElegida()
            self.onSave?(CommandButton(group: g, mode: Self.modos[idx], name: n, command: o,
                                       hotkey: h.isEmpty ? nil : h), self.original?.id)
        }
        cerrar.click.addHandler { [weak self] _, _ in self?.onClose?() }
        let acciones = StackPanel()
        acciones.orientation = .horizontal
        acciones.spacing = 8
        acciones.margin = Thickness(left: 0, top: 6, right: 0, bottom: 0)
        for control in [guardar, aplicar, cerrar] { acciones.children.append(control) }
        for control in [tituloFormulario as FrameworkElement, grupo, nombre, modo, orden, ayudaModo, tecla, teclaRepetida,
                        acciones] {
            form.children.append(control)
        }

        Grid.setColumn(izquierda, 0)
        Grid.setColumn(form, 1)
        raiz.children.append(izquierda)
        raiz.children.append(form)
        view.content = raiz
        view.verticalScrollBarVisibility = .auto
        view.visibility = .collapsed
        draft(nil)
    }

    /// `categoria`: la que queda elegida en el desplegable de categorías (si no, la del botón elegido o la que ya lo estaba).
    func show(_ file: ButtonFile, select: CommandButton? = nil, categoria: String? = nil) {
        let antes = categoriaElegida()
        let anterior = original
        botones = file.buttons.filter { Self.modos.contains($0.mode) }
        repetidos = file.repeatedIDs
        let aviso = file.repeatsSummary
        avisoRepetidos.text = aviso.map { "⚠ " + $0 } ?? ""
        avisoRepetidos.foreground = EstiloMac.actual.aviso
        avisoRepetidos.visibility = aviso == nil ? .collapsed : .visible
        quitarRepetidos.visibility = file.repeats.contains { $0.kind == .identical } ? .visible : .collapsed
        vacio.visibility = botones.isEmpty ? .visible : .collapsed
        ejemplos.visibility = botones.isEmpty ? .visible : .collapsed
        grupos = file.groups
        categorias.items.clear()
        for g in grupos { categorias.items.append(g) }
        let elegida = [categoria, select?.group, antes].compactMap { $0 }.first { grupos.contains($0) }
        categorias.selectedIndex = grupos.isEmpty ? -1 : Int32(elegida.flatMap { grupos.firstIndex(of: $0) } ?? 0)
        updateCategoriaButtons()
        // (elegido: el que se pide, el que ya estaba abierto si sigue, o el primero, como la lista del Mac)
        let abrir = select.flatMap { s in botones.first { $0 == s } }
            ?? anterior.flatMap { a in botones.first { $0 == a } }
            ?? botones.first
        draft(abrir)
        pintarFilas()
    }

    /// Un botón nuevo en blanco ya en la categoría `g` (una categoría nueva existe cuando se guarda su primer botón).
    func nuevoEn(_ g: String) {
        draft(nil)
        grupo.text = g
        pintarFilas()
    }

    // MARK: - la lista

    private func pintarFilas() {
        let e = EstiloMac.actual
        filas.children.clear()
        var grupoActual: String?
        for button in botones {
            if button.group != grupoActual {
                grupoActual = button.group
                let cabecera = EstiloMac.letra(button.group.uppercased(), tamano: 10.5, peso: 600, color: e.apagado)
                cabecera.characterSpacing = 80
                cabecera.margin = Thickness(left: 6, top: filas.children.size == 0 ? 0 : 10, right: 0, bottom: 2)
                filas.children.append(cabecera)
            }
            filas.children.append(fila(button, elegido: button == original, estilo: e))
        }
    }

    private func fila(_ button: CommandButton, elegido: Bool, estilo e: EstiloMac) -> Button {
        let contenido = Grid()
        for tipo in [GridUnitType.star, .auto] {
            let columna = ColumnDefinition()
            columna.width = GridLength(value: 1, gridUnitType: tipo)
            contenido.columnDefinitions.append(columna)
        }
        let nombre = EstiloMac.letra((repetidos.contains(button.id) ? "⚠ " : "") + button.name, tamano: 13,
                                     peso: elegido ? 600 : 400, color: e.texto)
        nombre.textTrimming = .characterEllipsis
        contenido.children.append(nombre)
        if let k = button.hotkey {
            let t = EstiloMac.letra(Self.nombreTecla(k), tamano: 11, color: e.apagado)
            t.fontFamily = EstiloMac.fuenteMono
            t.margin = Thickness(left: 8, top: 0, right: 0, bottom: 0)
            Grid.setColumn(t, 1)
            contenido.children.append(t)
        }
        let boton = Button()
        boton.content = contenido
        boton.horizontalAlignment = .stretch
        boton.horizontalContentAlignment = .stretch
        boton.padding = Thickness(left: 8, top: 4, right: 8, bottom: 4)
        boton.cornerRadius = EstiloMac.radio(6)
        boton.borderThickness = Thickness(left: 0, top: 0, right: 0, bottom: 0)
        boton.background = elegido ? e.acento(alfa: 0.22) : e.transparente
        AutomationProperties.setName(boton, button.group + " · " + button.name)
        boton.click.addHandler { [weak self] _, _ in
            guard let self else { return }
            self.draft(button)
            if let i = self.grupos.firstIndex(of: button.group) { self.categorias.selectedIndex = Int32(i) }
            self.pintarFilas()
        }
        return boton
    }

    // MARK: - categorías

    private func categoriaElegida() -> String? {
        let index = Int(categorias.selectedIndex)
        return grupos.indices.contains(index) ? grupos[index] : nil
    }

    private func updateCategoriaButtons() {
        let g = categoriaElegida()
        renombrarCategoria.isEnabled = g != nil
        borrarCategoria.isEnabled = g != nil
        subirCategoria.isEnabled = g != nil && grupos.first != g
        bajarCategoria.isEnabled = g != nil && grupos.last != g
    }

    // MARK: - el formulario

    /// Las teclas del desplegable; si el botón trae una combinación que no está (p. ej. «C-S-F5» escrita a mano en
    /// botones.txt), se añade para no perderla al guardar.
    private func pintarTeclas(_ actual: String?) {
        teclasMostradas = Self.teclas
        if let actual, !actual.isEmpty, !teclasMostradas.contains(actual) { teclasMostradas.append(actual) }
        tecla.items.clear()
        for k in teclasMostradas { tecla.items.append(Self.nombreTecla(k)) }
        tecla.selectedIndex = Int32(teclasMostradas.firstIndex(of: actual ?? "") ?? 0)
    }

    private func teclaElegida() -> String {
        let i = Int(tecla.selectedIndex)
        return teclasMostradas.indices.contains(i) ? teclasMostradas[i] : ""
    }

    private func avisarTeclaRepetida() {
        let k = teclaElegida()
        let otro = k.isEmpty ? nil : botones.first { $0.hotkey == k && $0 != original }
        teclaRepetida.text = otro.map { L("La tecla \(Self.nombreTecla(k)) ya la usa «\($0.name)»") } ?? ""
        teclaRepetida.visibility = otro == nil ? .collapsed : .visible
    }

    private func updateOrdenHeader() {
        let idx = Int(modo.selectedIndex)
        guard Self.modos.indices.contains(idx) else { return }
        switch Self.modos[idx] {
        case .run:
            orden.header = L("Orden (varias con « ;; »)")
            ayudaModo.text = L("Escribe la orden y pulsa Intro. Huecos como {{interfaz}} te los pregunta al pulsarlo.")
        case .type:
            orden.header = L("Texto a escribir")
            ayudaModo.text = L("Sólo lo escribe, sin pulsar Intro: para terminarlo tú a mano.")
        case .pass:
            orden.header = L("Nombre de la contraseña del Llavero")
            ayudaModo.text = L("Escribe esa contraseña guardada, sin enseñarla.")
        case .clave:
            orden.header = L("Contraseña del botón")
            ayudaModo.text = L("La contraseña va escrita en botones.txt: mejor guárdala en el Llavero.")
        case .login:
            orden.header = L("usuario / nombre-de-la-contraseña")
            ayudaModo.text = L("Escribe el usuario, Intro, y la contraseña guardada.")
        case .session:
            orden.header = L("Sesión del ssh_config")
            ayudaModo.text = L("Abre esa sesión en una pestaña nueva.")
        }
    }

    private func draft(_ button: CommandButton?) {
        original = button
        tituloFormulario.text = button.map { $0.name } ?? L("Botón nuevo")
        grupo.text = button?.group ?? ""
        nombre.text = button?.name ?? ""
        orden.text = button?.command ?? ""
        pintarTeclas(button?.hotkey)
        modo.selectedIndex = Int32(button.flatMap { Self.modos.firstIndex(of: $0.mode) } ?? 0)
        aplicar.isEnabled = button != nil
        updateOrdenHeader()
        avisarTeclaRepetida()
    }
}
