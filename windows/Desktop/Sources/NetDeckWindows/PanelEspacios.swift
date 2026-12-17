import NetDeckCore
import WinUI

/// Espacios de trabajo, como la hoja `WorkspaceSheet` del Mac: título de acento, la explicación, la lista en una caja,
/// el nombre con «Guardar disposición actual» y los botones abajo a la derecha. // no verificado en Windows
final class PanelEspacios {
    let view = ScrollViewer()
    var onOpen: ((Workspace) -> Void)?
    var onSave: ((String) -> Void)?
    var onClose: (() -> Void)?

    private var nombre = TextBox()
    private var biblioteca = WorkspaceLibrary()
    private var elegido: Workspace.ID?

    init() {
        view.verticalScrollBarVisibility = .auto
        view.horizontalScrollBarVisibility = .disabled
        view.visibility = .collapsed
    }

    func show(_ lib: WorkspaceLibrary, selected: Workspace.ID? = nil) {
        biblioteca = lib
        elegido = selected ?? lib.workspaces.first?.id
        let escrito = selected == nil ? nombre.text : ""
        nombre = TextBox()
        nombre.text = escrito
        construir()
    }

    private func construir() {
        let e = EstiloMac.actual
        let form = StackPanel()
        form.spacing = 12
        form.width = 640
        form.margin = Thickness(left: 14, top: 8, right: 14, bottom: 12)
        form.children.append(e.cabecera(L("Espacios de trabajo"), tamano: 19))
        form.children.append(e.parrafo(
            L("Guarda las pestañas, su orden, la selección y la distribución. Al abrir un espacio, MultiExec queda apagado."),
            apagado: true))

        let filas = StackPanel()
        filas.spacing = 1
        filas.padding = Thickness(left: 4, top: 4, right: 4, bottom: 4)
        AutomationProperties.setAutomationId(filas, "Espacios_Lista")
        if biblioteca.workspaces.isEmpty {
            let vacio = e.parrafo(
                L("Aún no hay espacios: abre las pestañas que quieras, ponle un nombre y pulsa «Guardar disposición actual»."),
                apagado: true)
            vacio.margin = Thickness(left: 24, top: 40, right: 24, bottom: 40)
            vacio.textAlignment = .center
            filas.children.append(vacio)
        }
        for espacio in biblioteca.workspaces { filas.children.append(fila(espacio, e)) }
        let lista = ScrollViewer()
        lista.content = filas
        lista.verticalScrollBarVisibility = .auto
        lista.height = 220
        let caja = Border()
        caja.child = lista
        caja.background = e.panel(alfa: 0.5)
        caja.cornerRadius = EstiloMac.radio(6)
        form.children.append(caja)

        nombre.placeholderText = L("Nombre del espacio")
        nombre.width = 300
        AutomationProperties.setAutomationId(nombre, "Espacios_Nombre")
        AutomationProperties.setName(nombre, L("Nombre del espacio"))
        let guardar = e.boton(L("Guardar disposición actual"), id: "Espacios_Guardar", glifo: Glifo.hecho) { [weak self] in
            guard let self else { return }
            self.onSave?(self.nombre.text)
        }
        form.children.append(e.enLinea([nombre, guardar]))

        let cerrar = e.boton(L("Cerrar"), id: "Espacios_Cerrar", glifo: Glifo.cerrar) { [weak self] in self?.onClose?() }
        let abrir = e.boton(L("Abrir"), id: "Espacios_Abrir", papel: .principal) { [weak self] in
            guard let self, let w = self.biblioteca.workspaces.first(where: { $0.id == self.elegido }) else { return }
            self.onOpen?(w)
        }
        abrir.isEnabled = !biblioteca.workspaces.isEmpty
        form.children.append(e.pie([], [abrir, cerrar]))
        view.content = form
    }

    private func fila(_ w: Workspace, _ e: EstiloMac) -> Button {
        let on = w.id == elegido
        let tinta = on ? e.sobrePestana : e.texto
        let g = Grid()
        for tipo in [GridUnitType.star, .auto] {
            let c = ColumnDefinition()
            c.width = GridLength(value: 1, gridUnitType: tipo)
            g.columnDefinitions.append(c)
        }
        let cuantas = EstiloMac.letra(L("\(w.tabs.count) pestañas"), tamano: 11, color: on ? tinta : e.apagado)
        Grid.setColumn(cuantas, Int32(1))
        g.children.append(EstiloMac.letra(w.name, tamano: 12, peso: 600, color: tinta))
        g.children.append(cuantas)
        let b = Button()
        e.plano(b)
        b.content = g
        b.padding = Thickness(left: 9, top: 6, right: 9, bottom: 6)
        if on { b.background = e.pestana }
        AutomationProperties.setName(b, w.name)
        let id = w.id
        b.click.addHandler { [weak self] _, _ in
            guard let self, self.elegido != id else { return }
            self.elegido = id
            self.nombre = TextBox()                   // (la anterior sigue en el árbol que se tira)
            self.nombre.text = w.name
            self.construir()
        }
        return b
    }

}
