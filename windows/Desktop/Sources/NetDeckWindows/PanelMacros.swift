import Foundation
import NetDeckCore
import WinUI

/// Editor de macros, como la hoja del Mac (`Macros.swift`): la lista a la izquierda (+, Duplicar, Borrar…, ● Grabar) y
/// los pasos de la elegida a la derecha, uno por fila (tipo, orden o regex, segundos, ↑ ↓ −), con la ayuda corta y el
/// problema en vivo. Lo que no es pintar (paso nuevo, segundos, duplicar, validar, guardar) es de `MacroLibrary` y
/// `MacroStep` en el núcleo; guardar, borrar, grabar y reproducir los hace la ventana. El borrador se conserva al cerrar
/// y volver a abrir (p. ej. tras reproducirlo sin guardar). // no verificado en Windows
final class PanelMacros {
    let view = ScrollViewer()
    /// (la macro tal como está, aunque no esté guardada; true = en MultiExec)
    var onPlay: ((Macro, Bool) -> Void)?
    var onSave: ((Macro) -> Void)?
    var onRecord: (() -> Void)?
    var onDelete: ((Macro) -> Void)?
    var onClose: (() -> Void)?
    /// Con cambios sin guardar, antes de cambiar de macro o grabar: la ventana pregunta y, si se descartan, sigue.
    var onDiscard: ((String, @escaping () -> Void) -> Void)?
    /// La pestaña de «Reproducir aquí» (nil: ninguna ssh/telnet) y si MultiExec está encendido.
    var activeTab: () -> String? = { nil }
    var multiExecOn: () -> Bool = { false }

    private var library = MacroLibrary()
    private var draft = Macro(name: "macro")
    /// Lo guardado de la elegida (nil: nueva, sin guardar).
    private var baseline: Macro?
    /// El usuario la ha cambiado (o viene de grabar o duplicar): se conserva al volver a abrir el panel.
    private var tocado = false
    private var cargado = false
    private var filas: [FilaPasoMacro] = []

    private let lateral = Border()
    private let cabecera = StackPanel()
    private let lista = StackPanel()
    private let accionesLista = StackPanel()
    private let name = TextBox()
    private let confirmar = CheckBox()
    private let pasos = StackPanel()
    private let anadir = StackPanel()
    private let ayuda = StackPanel()
    private let problema = TextBlock()
    private let nota = TextBlock()
    private let destino = TextBlock()
    private let guardar = Button()
    private let reproducir = Button()
    private let enMulti = Button()
    private var borrar: Button?
    private let cerrar = Button()

    private var dirty: Bool { baseline != draft }

    init() {
        let columnas = Grid()
        for (ancho, unidad) in [(220.0, GridUnitType.pixel), (1, .star)] {
            let c = ColumnDefinition()
            c.width = GridLength(value: ancho, gridUnitType: unidad)
            columnas.columnDefinitions.append(c)
        }
        let izquierda = StackPanel()
        izquierda.orientation = .vertical
        izquierda.spacing = 6
        cabecera.orientation = .horizontal
        cabecera.spacing = 8
        cabecera.margin = Thickness(left: 12, top: 14, right: 12, bottom: 4)
        lista.orientation = .vertical
        lista.spacing = 1
        lista.margin = Thickness(left: 8, top: 0, right: 8, bottom: 0)
        accionesLista.orientation = .horizontal
        accionesLista.spacing = 6
        accionesLista.margin = Thickness(left: 8, top: 6, right: 8, bottom: 8)
        for parte in [cabecera, lista, accionesLista] { izquierda.children.append(parte) }
        lateral.child = izquierda
        lateral.cornerRadius = EstiloMac.radio(8)
        Grid.setColumn(lateral, Int32(0))
        columnas.children.append(lateral)

        let editor = StackPanel()
        editor.orientation = .vertical
        editor.spacing = 10
        editor.padding = Thickness(left: 14, top: 10, right: 6, bottom: 10)
        name.header = L("Nombre")
        name.minWidth = 260
        name.textChanged.addHandler { [weak self] origen, _ in
            guard let self, let campo = origen as? TextBox, campo.text != self.draft.name else { return }
            self.draft.name = campo.text
            self.tocar()
        }
        confirmar.content = L("Confirmar antes de reproducir")
        confirmar.verticalAlignment = .bottom
        confirmar.checked.addHandler { [weak self] _, _ in self?.marcarConfirmar(true) }
        confirmar.unchecked.addHandler { [weak self] _, _ in self?.marcarConfirmar(false) }
        AutomationProperties.setAutomationId(name, "Macros_Nombre")
        AutomationProperties.setAutomationId(confirmar, "Macros_Confirmar")
        let arriba = StackPanel()
        arriba.orientation = .horizontal
        arriba.spacing = 12
        arriba.children.append(name)
        arriba.children.append(confirmar)

        pasos.orientation = .vertical
        pasos.spacing = 4
        anadir.orientation = .horizontal
        anadir.spacing = 8
        ayuda.orientation = .vertical
        ayuda.spacing = 2
        problema.textWrapping = .wrap
        problema.fontSize = 11
        nota.text = L("Se para si el equipo da error, pagina o pide una contraseña (nunca la escribe). Esc, Ctrl+C o ■ la cortan.")
        nota.textWrapping = .wrap
        nota.fontSize = 10.5
        AutomationProperties.setAutomationId(problema, "Macros_Problema")
        for parte in [arriba as FrameworkElement, pasos, anadir, ayuda, problema, nota] { editor.children.append(parte) }
        Grid.setColumn(editor, Int32(1))
        columnas.children.append(editor)

        let raiz = StackPanel()
        raiz.orientation = .vertical
        raiz.children.append(columnas)
        raiz.children.append(construirPie())
        view.content = raiz
        view.verticalScrollBarVisibility = .auto
        view.horizontalScrollBarVisibility = .disabled
        view.visibility = .collapsed
    }

    /// Cerrar, Guardar, la pestaña de «Reproducir aquí», Reproducir aquí y En MultiExec (como el pie del Mac).
    private func construirPie() -> StackPanel {
        cerrar.click.addHandler { [weak self] _, _ in self?.onClose?() }
        guardar.content = L("Guardar")
        guardar.click.addHandler { [weak self] _, _ in
            guard let self else { return }
            self.onSave?(self.draft)
        }
        reproducir.content = L("Reproducir aquí")
        reproducir.click.addHandler { [weak self] _, _ in
            guard let self else { return }
            self.onPlay?(self.draft, false)
        }
        enMulti.content = L("En MultiExec")
        ToolTipService.setToolTip(enMulti, L("En todas las pestañas de MultiExec que no se están autenticando"))
        enMulti.click.addHandler { [weak self] _, _ in
            guard let self else { return }
            self.onPlay?(self.draft, true)
        }
        destino.fontSize = 10.5
        destino.maxWidth = 180
        destino.textTrimming = .characterEllipsis
        destino.verticalAlignment = .center
        AutomationProperties.setAutomationId(cerrar, "Macros_Cerrar")
        AutomationProperties.setAutomationId(guardar, "Macros_Guardar")
        AutomationProperties.setAutomationId(reproducir, "Macros_Reproducir")
        AutomationProperties.setAutomationId(enMulti, "Macros_MultiExec")
        let pie = StackPanel()
        pie.orientation = .horizontal
        pie.spacing = 10
        pie.horizontalAlignment = .right
        pie.margin = Thickness(left: 8, top: 10, right: 8, bottom: 4)
        for parte in [cerrar as FrameworkElement, guardar, destino, reproducir, enMulti] { pie.children.append(parte) }
        return pie
    }

    // MARK: - lo que llama la ventana

    /// Al abrir el panel: lo que quedó a medias (sin guardar) sigue ahí; si no, la que estaba elegida o la primera.
    func show(_ library: MacroLibrary) {
        self.library = library
        if cargado, tocado {
            pintar()
        } else {
            elegir(library.macro(baseline?.id)?.id ?? library.macros.first?.id)
        }
    }

    /// Tras guardar o borrar: la biblioteca nueva con `id` elegida (nil: una nueva).
    func show(_ library: MacroLibrary, selected id: Macro.ID?) {
        self.library = library
        elegir(id)
    }

    /// Lo recién grabado, como borrador nuevo (sin guardar) con un nombre libre.
    func recorded(_ lines: [String]) {
        baseline = nil
        draft = library.recordedMacro(lines)
        tocado = true
        pintar()
    }

    // MARK: - borrador

    private func elegir(_ id: Macro.ID?) {
        cargado = true
        tocado = false
        if let m = library.macro(id) {
            draft = m
            baseline = m
        } else {
            draft = library.blankMacro()
            baseline = nil
        }
        pintar()
    }

    /// Con cambios sin guardar, se pregunta antes (la ventana) de seguir.
    private func dejar(_ seguir: @escaping () -> Void) {
        // (una nueva que no se ha tocado no pregunta)
        if dirty, tocado, let onDiscard { onDiscard(draft.name, seguir) } else { seguir() }
    }

    private func marcarConfirmar(_ valor: Bool) {
        guard draft.confirm != valor else { return }
        draft.confirm = valor
        tocar()
    }

    private func tocar() {
        tocado = true
        refrescar()
    }

    /// Cambia el paso `id` (si sigue ahí); `estructura`: se vuelven a pintar las filas (añadir, quitar, mover).
    private func cambiarPaso(_ id: UUID, estructura: Bool = false, _ cambio: (inout Macro, Int) -> Void) {
        guard let i = draft.steps.firstIndex(where: { $0.id == id }) else { return }
        let antes = draft
        cambio(&draft, i)
        guard draft != antes || estructura else { return }
        if estructura { pintarPasos() }
        tocar()
    }

    // MARK: - pintar

    private func pintar() {
        name.text = draft.name
        confirmar.isChecked = draft.confirm
        pintarAcciones()
        pintarPasos()
        refrescar()
    }

    /// Lo que cambia con cada tecla: la lista, «● sin guardar», el fondo de los pasos, el problema y los botones.
    private func refrescar() {
        let e = EstiloMac.actual
        pintarLista(e)
        for f in filas { f.marcar(malo: draft.steps.first { $0.id == f.id }?.problem != nil, e) }
        let p = library.problem(saving: draft)
        if let p {
            problema.text = "✗ " + p
            problema.foreground = e.mal
            problema.visibility = .visible
        } else if !draft.dangerousLines.isEmpty {
            problema.text = L("⚠ Lleva órdenes peligrosas: se confirman antes de reproducirla (\(draft.dangerousLines.prefix(3).joined(separator: " · ")))")
            problema.foreground = e.aviso
            problema.visibility = .visible
        } else {
            problema.visibility = .collapsed
        }
        nota.foreground = e.apagado
        let pestaña = activeTab()
        destino.text = pestaña.map { L("En «\($0)»") } ?? ""
        destino.foreground = e.apagado
        e.rotular(cerrar, L("Cerrar"), glifo: Glifo.cerrar)
        e.rotular(guardar, L("Guardar"), glifo: Glifo.hecho, papel: dirty ? .principal : .normal)
        e.rotular(reproducir, L("Reproducir aquí"), glifo: Glifo.reproducir)
        e.rotular(enMulti, L("En MultiExec"), glifo: Glifo.multiExec)
        guardar.isEnabled = dirty
        reproducir.isEnabled = p == nil && pestaña != nil
        enMulti.isEnabled = p == nil && multiExecOn()
        borrar?.isEnabled = baseline != nil
    }

    private func pintarLista(_ e: EstiloMac) {
        lateral.background = e.barra
        cabecera.children.clear()
        cabecera.children.append(EstiloMac.letra(L("MACROS"), tamano: 13, peso: 800, color: e.acento))
        cabecera.children.append(EstiloMac.letra("\(library.macros.count)", tamano: 10, color: e.apagado))
        if dirty { cabecera.children.append(EstiloMac.letra(L("● sin guardar"), tamano: 10, peso: 700, color: e.aviso)) }
        lista.children.clear()
        for m in library.macros {
            let fila = filaLista(m.name, detalle: L("\(m.lines.count) órdenes"), elegida: baseline?.id == m.id, e) { [weak self] in
                guard let self, self.baseline?.id != m.id else { return }
                self.dejar { [weak self] in self?.elegir(m.id) }
            }
            lista.children.append(fila)
        }
        if baseline == nil {
            lista.children.append(filaLista(draft.name, detalle: L("(nueva, sin guardar)"), elegida: true, e) {})
        }
    }

    private func filaLista(_ titulo: String, detalle: String, elegida: Bool, _ e: EstiloMac,
                           accion: @escaping () -> Void) -> Button {
        let fila = StackPanel()
        fila.orientation = .horizontal
        fila.spacing = 8
        let icono = EstiloMac.icono(Glifo.grabar, tamano: 10, color: elegida ? e.sobrePestana : e.acento2)
        icono.width = 16
        let textos = StackPanel()
        textos.orientation = .vertical
        textos.children.append(EstiloMac.letra(titulo, tamano: 12, peso: 600, color: elegida ? e.sobrePestana : e.texto))
        textos.children.append(EstiloMac.letra(detalle, tamano: 9.5, color: elegida ? e.sobrePestana : e.apagado))
        fila.children.append(icono)
        fila.children.append(textos)
        let b = Button()
        e.plano(b)
        b.content = fila
        b.padding = Thickness(left: 7, top: 5, right: 7, bottom: 5)
        if elegida { b.background = e.pestana }
        AutomationProperties.setName(b, titulo)
        AutomationProperties.setAutomationId(b, "Macro_\(titulo)")
        b.click.addHandler { _, _ in accion() }
        return b
    }

    /// +, Duplicar, Borrar… y ● Grabar (con el tema de ahora).
    private func pintarAcciones() {
        let e = EstiloMac.actual
        accionesLista.children.clear()
        let nueva = e.botonIcono(Glifo.mas, ayuda: L("Nueva"), id: "Macros_Nueva") { [weak self] in
            self?.dejar { [weak self] in self?.elegir(nil) }
        }
        let duplicar = e.botonIcono(Glifo.duplicar, ayuda: L("Duplicar"), id: "Macros_Duplicar") { [weak self] in
            self?.dejar { [weak self] in
                guard let self else { return }
                self.draft = self.library.duplicate(self.draft)
                self.baseline = nil
                self.tocado = true
                self.pintar()
            }
        }
        let borrar = e.botonIcono(Glifo.papelera, ayuda: L("Borrar…"), id: "Macros_Borrar") { [weak self] in
            guard let self, let m = self.baseline else { return }
            self.onDelete?(m)
        }
        self.borrar = borrar
        let grabar = e.botonIcono(Glifo.grabar, ayuda: L("Grabar una macro en la pestaña activa"), id: "Macros_Grabar",
                                  tinte: e.mal) { [weak self] in
            self?.dejar { [weak self] in self?.onRecord?() }
        }
        for b in [nueva, duplicar, borrar, grabar] { accionesLista.children.append(b) }

        anadir.children.clear()
        anadir.children.append(EstiloMac.letra(L("Añadir:"), tamano: 11, color: e.apagado))
        for k in MacroStep.Kind.allCases {
            let b = Button()
            e.rotular(b, k.title)
            ToolTipService.setToolTip(b, k.help)
            AutomationProperties.setAutomationId(b, "Macros_Anadir_\(k.rawValue)")
            b.click.addHandler { [weak self] _, _ in
                guard let self else { return }
                self.draft.steps.append(.blank(k))
                self.pintarPasos()
                self.tocar()
            }
            anadir.children.append(b)
        }
        ayuda.children.clear()
        for linea in Macro.editorHelp {
            let t = TextBlock()
            t.text = linea
            t.fontSize = 10.5
            t.textWrapping = .wrap
            t.foreground = e.apagado
            ayuda.children.append(t)
        }
    }

    private func pintarPasos() {
        let e = EstiloMac.actual
        pasos.children.clear()
        filas = []
        if draft.steps.isEmpty {
            let vacio = EstiloMac.letra(L("Sin pasos: añade uno abajo o graba una macro (●)"), tamano: 11, color: e.apagado)
            vacio.margin = Thickness(left: 8, top: 8, right: 8, bottom: 8)
            pasos.children.append(vacio)
            return
        }
        for (i, paso) in draft.steps.enumerated() {
            let f = FilaPasoMacro(i, paso, de: draft.steps.count, e) { [weak self] id, estructura, cambio in
                self?.cambiarPaso(id, estructura: estructura, cambio)
            }
            filas.append(f)
            pasos.children.append(f.borde)
        }
    }
}
