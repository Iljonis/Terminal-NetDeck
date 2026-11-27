import Foundation
import NetDeckCore
import WinUI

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
    let view = ScrollViewer()
    var onUse: ((CommandButton) -> Void)?
    var onSave: ((CommandButton, CommandButton.ID?) -> Void)?
    var onCategoria: ((AccionCategoria) -> Void)?
    var onQuitarRepetidos: (() -> Void)?
    var onClose: (() -> Void)?

    private let lista = ComboBox()
    private let aplicar = Button()
    private let editar = Button()
    private let grupo = TextBox()
    private let nombre = TextBox()
    private let orden = TextBox()
    private let hotkey = TextBox()
    private let modo = ComboBox()
    private let categorias = ComboBox()
    private let renombrarCategoria = Button()
    private let subirCategoria = Button()
    private let bajarCategoria = Button()
    private let borrarCategoria = Button()
    private let avisoRepetidos = TextBlock()
    private let quitarRepetidos = Button()
    private var botones: [CommandButton] = []
    private var grupos: [String] = []
    private var original: CommandButton?

    private static func editorTitle(_ mode: CommandButton.Mode) -> String {
        switch mode {
        case .pass:  return L("Contraseña (Llavero)")
        case .clave: return L("Contraseña (literal)")
        default:     return mode.title
        }
    }

    init() {
        let form = StackPanel()
        form.spacing = 8
        form.maxWidth = 680
        form.horizontalAlignment = .left
        form.margin = Thickness(left: 8, top: 4, right: 8, bottom: 8)

        let titulo = TextBlock()
        titulo.text = L("Botones de órdenes")
        titulo.fontSize = 20
        lista.minWidth = 300
        grupo.header = L("Categoría")
        nombre.header = L("Nombre")
        orden.minWidth = 420
        hotkey.header = L("Atajo (F5, S-F5, M-F5, C-F5)")
        hotkey.minWidth = 300
        for m in Self.modos { modo.items.append(Self.editorTitle(m)) }
        modo.selectedIndex = 0
        updateOrdenHeader()
        aplicar.content = L("Usar botón")
        editar.content = L("Editar")
        let nuevo = Button()
        nuevo.content = L("Nuevo")
        let guardar = Button()
        guardar.content = L("Guardar")
        let cerrar = Button()
        cerrar.content = L("Cerrar")
        AutomationProperties.setAutomationId(lista, "Botones_Lista")
        AutomationProperties.setAutomationId(aplicar, "Botones_Usar")
        AutomationProperties.setAutomationId(guardar, "Botones_Guardar")
        aplicar.click.addHandler { [weak self] _, _ in
            guard let self, let button = self.selected() else { return }
            self.onUse?(button)
        }
        editar.click.addHandler { [weak self] _, _ in
            guard let self, let button = self.selected() else { return }
            self.draft(button)
        }
        nuevo.click.addHandler { [weak self] _, _ in self?.draft(nil) }
        modo.selectionChanged.addHandler { [weak self] _, _ in self?.updateOrdenHeader() }
        guardar.click.addHandler { [weak self] _, _ in
            guard let self else { return }
            let idx = Int(self.modo.selectedIndex)
            guard Self.modos.indices.contains(idx) else { return }
            let g = self.grupo.text.trimmingCharacters(in: .whitespaces)
            let n = self.nombre.text.trimmingCharacters(in: .whitespaces)
            let o = self.orden.text.trimmingCharacters(in: .whitespaces)
            let h = self.hotkey.text.trimmingCharacters(in: .whitespaces)
            self.onSave?(CommandButton(group: g, mode: Self.modos[idx], name: n, command: o,
                                       hotkey: h.isEmpty ? nil : h), self.original?.id)
        }
        cerrar.click.addHandler { [weak self] _, _ in self?.onClose?() }
        let fila = StackPanel()
        fila.orientation = .horizontal
        fila.spacing = 8
        for control in [aplicar, editar, nuevo] { fila.children.append(control) }

        // Categorías: crear, renombrar, ordenar y borrar (mover un botón a otra es cambiar su «Categoría» y guardar)
        categorias.header = L("Categoría")
        categorias.minWidth = 300
        let nuevaCategoria = Button()
        nuevaCategoria.content = L("Nueva categoría")
        renombrarCategoria.content = L("Renombrar…")
        subirCategoria.content = L("Subir la categoría")
        bajarCategoria.content = L("Bajar la categoría")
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
        filaCategorias.spacing = 8
        for control in [nuevaCategoria, renombrarCategoria, subirCategoria, bajarCategoria, borrarCategoria] {
            filaCategorias.children.append(control)
        }

        // Botones repetidos en su categoría (la regla es la del núcleo, ButtonFile.repeats; la misma que en el Mac)
        avisoRepetidos.textWrapping = .wrap
        avisoRepetidos.visibility = .collapsed
        quitarRepetidos.content = L("Quitar los repetidos")
        quitarRepetidos.visibility = .collapsed
        ToolTipService.setToolTip(quitarRepetidos,
            L("Quita los botones iguales a otro de su categoría (mismo nombre, modo y orden). Los que sólo se llaman igual se quedan."))
        AutomationProperties.setAutomationId(quitarRepetidos, "Botones_QuitarRepetidos")
        quitarRepetidos.click.addHandler { [weak self] _, _ in self?.onQuitarRepetidos?() }

        for control in [titulo as FrameworkElement, lista, fila, avisoRepetidos, quitarRepetidos, categorias, filaCategorias, grupo,
                        nombre, modo, orden, hotkey, guardar, cerrar] {
            form.children.append(control)
        }
        view.content = form
        view.verticalScrollBarVisibility = .auto
        view.visibility = .collapsed
    }

    /// `categoria`: la que queda elegida en el desplegable de categorías (si no, la del botón elegido o la que ya lo estaba).
    func show(_ file: ButtonFile, select: CommandButton? = nil, categoria: String? = nil) {
        let antes = categoriaElegida()
        botones = file.buttons.filter { Self.modos.contains($0.mode) }
        let repetidos = file.repeatedIDs
        lista.items.clear()
        for button in botones { lista.items.append((repetidos.contains(button.id) ? "⚠ " : "") + button.group + " · " + button.name) }
        let aviso = file.repeatsSummary
        avisoRepetidos.text = aviso.map { "⚠ " + $0 } ?? ""
        avisoRepetidos.foreground = EstiloMac.actual.aviso
        avisoRepetidos.visibility = aviso == nil ? .collapsed : .visible
        quitarRepetidos.visibility = file.repeats.contains { $0.kind == .identical } ? .visible : .collapsed
        aplicar.isEnabled = !botones.isEmpty
        editar.isEnabled = aplicar.isEnabled
        lista.selectedIndex = botones.isEmpty ? -1 : Int32(botones.firstIndex { $0 == select } ?? 0)
        grupos = file.groups
        categorias.items.clear()
        for g in grupos { categorias.items.append(g) }
        let elegida = [categoria, select?.group, antes].compactMap { $0 }.first { grupos.contains($0) }
        categorias.selectedIndex = grupos.isEmpty ? -1 : Int32(elegida.flatMap { grupos.firstIndex(of: $0) } ?? 0)
        updateCategoriaButtons()
        if let select { draft(select) }
    }

    /// Un botón nuevo en blanco ya en la categoría `g` (una categoría nueva existe cuando se guarda su primer botón).
    func nuevoEn(_ g: String) {
        draft(nil)
        grupo.text = g
    }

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

    private func selected() -> CommandButton? {
        let index = Int(lista.selectedIndex)
        return botones.indices.contains(index) ? botones[index] : nil
    }

    private func updateOrdenHeader() {
        let idx = Int(modo.selectedIndex)
        guard Self.modos.indices.contains(idx) else { return }
        switch Self.modos[idx] {
        case .run:     orden.header = L("Orden (varias con « ;; »)")
        case .type:    orden.header = L("Texto a escribir")
        case .pass:    orden.header = L("Nombre de la contraseña del Llavero")
        case .clave:   orden.header = L("Contraseña del botón")
        case .login:   orden.header = L("usuario / nombre-de-la-contraseña")
        case .session: orden.header = L("Sesión del ssh_config")
        }
    }

    private func draft(_ button: CommandButton?) {
        original = button
        grupo.text = button?.group ?? ""
        nombre.text = button?.name ?? ""
        orden.text = button?.command ?? ""
        hotkey.text = button?.hotkey ?? ""
        modo.selectedIndex = Int32(button.flatMap { Self.modos.firstIndex(of: $0.mode) } ?? 0)
        updateOrdenHeader()
    }
}
