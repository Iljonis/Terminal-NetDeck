import Foundation
import NetDeckCore
import struct UWP.FontWeight
import WinUI

/// El editor de botones de órdenes, como `ButtonEditor` del Mac (`Buttons.swift`): arriba dónde va la barra y si va por
/// grupos; a la izquierda la lista por categorías (cada una con su menú «…»; los botones y las categorías se ordenan
/// arrastrando o con ↑ ↓) y a la derecha el formulario del elegido. Se trabaja sobre una copia de botones.txt: nada se
/// escribe hasta «Guardar» (Ctrl+S), y «Recargar» la descarta. El autor, el 09-12: «los botones no son como en el mac
/// revisa esa parte y todo lo que hacen» y «tanto botones del editor y categorias como en la barra no se pueden mover».
final class PanelBotones {
    /// Las teclas que se pueden elegir, como en el Mac: ninguna, y F1…F12 solas o con Mayús, Alt o Ctrl.
    static let teclas = [""] + (1...12).flatMap { n in ["", "S-", "M-", "C-"].map { "\($0)F\(n)" } }
    /// Los modos del desplegable: las dos de contraseña son uno (el origen se elige debajo).
    static let modos = CommandButton.Mode.allCases.filter { $0 != .clave }
    static let posiciones = ["arriba", "abajo", "oculta"]

    let view = ScrollViewer()
    /// Arrastrar filas y categorías de la lista (lo sondea la ventana, como el de la barra).
    let arrastre = ArrastreOrden(horizontal: false)

    var onUse: ((CommandButton) -> Void)?
    /// Escribe botones.txt; devuelve el error que enseñar, o nil.
    var onGuardar: ((ButtonFile) -> String?)?
    /// Lee botones.txt otra vez (nil si no se puede: el error ya lo ha dicho la ventana).
    var onRecargar: (() -> ButtonFile?)?
    /// Barra arriba, abajo u oculta; por grupos o no (son Ajustes: se aplican y guardan al momento, como en el Mac).
    var onPosicion: ((String) -> Void)?
    var onPorGrupos: ((Bool) -> Void)?
    var onImportar: (() -> URL?)?
    var onExportar: (() -> URL?)?
    /// Abrir el Llavero: con un nombre, para guardar una contraseña nueva con él; sin él, para gestionarlas.
    var onLlavero: ((String?) -> Void)?
    /// El selector de color (con el actual); al elegir, el nuevo (nil = cancelado) y se vuelve a este panel.
    var onElegirColor: ((RGB, @escaping (RGB?) -> Void) -> Void)?

    private var file = ButtonFile()
    private var guardado = ButtonFile()
    private var elegido: CommandButton.ID?
    private var credenciales: [String] = []
    private var sesiones: [(nombre: String, visible: String)] = []
    /// Botón que espera una contraseña nueva del Llavero (al volver, si se guardó, el botón pasa a usarla).
    private var claveEsperada: (id: CommandButton.ID, nombre: String, login: Bool)?
    private var cargando = false
    private var elementosLista: [(vista: FrameworkElement, clave: AnyHashable)] = []

    private let posicion = ComboBox()
    private let porGrupos = CheckBox()
    private let ruta = TextBlock()
    private let filas = StackPanel()
    private let formulario = StackPanel()
    private let vacioFormulario = TextBlock()
    private let zonaFormulario = ScrollViewer()
    private let pregunta = StackPanel()
    private let problemas = TextBlock()
    private let repetidos = TextBlock()
    private let quitarRepetidos = Button()
    private let mensaje = TextBlock()
    private let ejemplos = Button()
    private let exportar = Button()
    private let guardar = Button()
    private let quitar = Button()
    private let duplicar = Button()
    private let subir = Button()
    private let bajar = Button()
    private let nuevo = Button()
    private let nuevaCategoria = Button()
    private let importar = Button()
    private let recargar = Button()

    static func nombreTecla(_ k: String) -> String {
        guard !k.isEmpty else { return L("(ninguna)") }
        return k.replacingOccurrences(of: "C-", with: L("Ctrl+"))
            .replacingOccurrences(of: "M-", with: L("Alt+"))
            .replacingOccurrences(of: "S-", with: L("Mayús+"))
    }

    init() {
        let raiz = Grid()
        for alto in [GridUnitType.auto, .auto, .star, .auto] {
            let fila = RowDefinition()
            fila.height = GridLength(value: 1, gridUnitType: alto)
            raiz.rowDefinitions.append(fila)
        }
        raiz.margin = Thickness(left: 6, top: 0, right: 6, bottom: 4)

        // ── Arriba: la barra (arriba, abajo, oculta), por grupos y dónde está el archivo
        let arriba = Grid()
        arriba.columnSpacing = 14
        for tipo in [GridUnitType.auto, .auto, .star] {
            let c = ColumnDefinition()
            c.width = GridLength(value: 1, gridUnitType: tipo)
            arriba.columnDefinitions.append(c)
        }
        arriba.margin = Thickness(left: 0, top: 0, right: 30, bottom: 12)   // (sitio para la ✕ de la tarjeta)
        let etiquetaBarra = StackPanel()
        etiquetaBarra.orientation = .horizontal
        etiquetaBarra.spacing = 8
        let textoBarra = TextBlock()
        textoBarra.text = L("Barra")
        textoBarra.verticalAlignment = .center
        for p in [L("Arriba"), L("Abajo"), L("Oculta")] { posicion.items.append(p) }
        posicion.minWidth = 130
        AutomationProperties.setAutomationId(posicion, "Botones_Posicion")
        AutomationProperties.setName(posicion, L("Barra"))
        posicion.selectionChanged.addHandler { [weak self] _, _ in
            guard let self, !self.cargando, Self.posiciones.indices.contains(Int(self.posicion.selectedIndex)) else { return }
            self.onPosicion?(Self.posiciones[Int(self.posicion.selectedIndex)])
        }
        etiquetaBarra.children.append(textoBarra)
        etiquetaBarra.children.append(posicion)
        porGrupos.content = L("Por grupos (☰)")
        AutomationProperties.setAutomationId(porGrupos, "Botones_PorGrupos")
        porGrupos.click.addHandler { [weak self] _, _ in
            guard let self, !self.cargando else { return }
            self.onPorGrupos?(self.porGrupos.isChecked == true)
        }
        ruta.fontFamily = EstiloMac.fuenteMono
        ruta.fontSize = 11
        ruta.opacity = 0.7
        ruta.textTrimming = .characterEllipsis
        ruta.horizontalAlignment = .right
        ruta.verticalAlignment = .center
        ruta.margin = Thickness(left: 8, top: 0, right: 34, bottom: 0)   // (sitio para la ✕ de la tarjeta)
        Grid.setColumn(porGrupos, 1)
        Grid.setColumn(ruta, 2)
        for v in [etiquetaBarra as FrameworkElement, porGrupos, ruta] { arriba.children.append(v) }

        // ── En medio: la lista (270) y el formulario
        let medio = Grid()
        for (ancho, tipo) in [(270.0, GridUnitType.pixel), (1, .pixel), (1, .star)] {
            let c = ColumnDefinition()
            c.width = GridLength(value: ancho, gridUnitType: tipo)
            medio.columnDefinitions.append(c)
        }
        medio.minHeight = 380
        let izquierda = Grid()
        for alto in [GridUnitType.star, .auto] {
            let f = RowDefinition()
            f.height = GridLength(value: 1, gridUnitType: alto)
            izquierda.rowDefinitions.append(f)
        }
        let deslizaLista = ScrollViewer()
        deslizaLista.content = filas
        deslizaLista.verticalScrollBarVisibility = .auto
        filas.spacing = 1
        filas.padding = Thickness(left: 0, top: 0, right: 8, bottom: 0)
        AutomationProperties.setAutomationId(filas, "Botones_Lista")
        let herramientas = StackPanel()
        herramientas.orientation = .horizontal
        herramientas.spacing = 4
        herramientas.margin = Thickness(left: 0, top: 6, right: 8, bottom: 0)
        let iconos: [(Button, String, String, String, () -> Void)] = [
            (nuevo, Glifo.mas, L("Nuevo botón"), "Botones_Nuevo", { [weak self] in self?.anadir() }),
            (quitar, Glifo.quitar, L("Borrar"), "Botones_Borrar", { [weak self] in self?.borrarElegido() }),
            (duplicar, Glifo.duplicar, L("Duplicar"), "Botones_Duplicar", { [weak self] in self?.duplicarElegido() }),
            (subir, Glifo.flechaArriba, L("Subir"), "Botones_Subir", { [weak self] in self?.moverElegido(-1) }),
            (bajar, Glifo.flechaAbajo, L("Bajar"), "Botones_Bajar", { [weak self] in self?.moverElegido(1) }),
        ]
        for (b, glifo, ayuda, id, accion) in iconos {
            b.content = EstiloMac.icono(glifo, tamano: 13, color: nil)
            ToolTipService.setToolTip(b, ayuda)
            AutomationProperties.setName(b, ayuda)
            AutomationProperties.setAutomationId(b, id)
            b.minWidth = 32
            b.click.addHandler { _, _ in accion() }
            herramientas.children.append(b)
        }
        nuevaCategoria.content = EstiloMac.icono(Glifo.nuevaCarpeta, tamano: 13, color: nil)
        ToolTipService.setToolTip(nuevaCategoria, L("Nueva categoría"))
        AutomationProperties.setName(nuevaCategoria, L("Nueva categoría"))
        AutomationProperties.setAutomationId(nuevaCategoria, "Botones_NuevaCategoria")
        nuevaCategoria.margin = Thickness(left: 12, top: 0, right: 0, bottom: 0)
        nuevaCategoria.click.addHandler { [weak self] _, _ in self?.anadirCategoria() }
        herramientas.children.append(nuevaCategoria)
        Grid.setRow(herramientas, 1)
        izquierda.children.append(deslizaLista)
        izquierda.children.append(herramientas)
        let divisor = Border()
        divisor.opacity = 0.35
        divisor.background = EstiloMac.actual.linea
        Grid.setColumn(divisor, 1)
        formulario.spacing = 10
        formulario.maxWidth = 620
        formulario.horizontalAlignment = .left
        formulario.margin = Thickness(left: 18, top: 0, right: 12, bottom: 8)
        vacioFormulario.text = L("Elige un botón o crea uno")
        vacioFormulario.opacity = 0.7
        vacioFormulario.horizontalAlignment = .center
        vacioFormulario.verticalAlignment = .center
        let derecha = Grid()
        zonaFormulario.content = formulario
        zonaFormulario.verticalScrollBarVisibility = .auto
        derecha.children.append(zonaFormulario)
        derecha.children.append(vacioFormulario)
        Grid.setColumn(derecha, 2)
        medio.children.append(izquierda)
        medio.children.append(divisor)
        medio.children.append(derecha)

        // ── La pregunta en línea (nombre de una categoría, confirmar un borrado, importar)
        pregunta.spacing = 8
        pregunta.margin = Thickness(left: 0, top: 8, right: 0, bottom: 0)
        pregunta.visibility = .collapsed

        // ── Abajo: avisos, mensaje y las acciones del archivo
        let abajo = Grid()
        abajo.columnSpacing = 8
        abajo.margin = Thickness(left: 0, top: 10, right: 0, bottom: 0)
        for tipo in [GridUnitType.star, .auto] {
            let c = ColumnDefinition()
            c.width = GridLength(value: 1, gridUnitType: tipo)
            abajo.columnDefinitions.append(c)
        }
        let avisos = StackPanel()
        avisos.orientation = .horizontal
        avisos.spacing = 8
        for t in [problemas, repetidos, mensaje] {
            t.fontSize = 12
            t.textTrimming = .characterEllipsis
            t.verticalAlignment = .center
        }
        quitarRepetidos.content = L("Quitar los repetidos")
        ToolTipService.setToolTip(quitarRepetidos,
            L("Quita los botones iguales a otro de su categoría (mismo nombre, modo y orden). Los que sólo se llaman igual se quedan."))
        AutomationProperties.setAutomationId(quitarRepetidos, "Botones_QuitarRepetidos")
        quitarRepetidos.click.addHandler { [weak self] _, _ in
            guard let self else { return }
            let n = self.file.removeIdenticalRepeats()
            if !self.file.buttons.contains(where: { $0.id == self.elegido }) { self.elegido = self.file.buttons.first?.id }
            self.mensaje.text = L("\(n) quitados · pulsa «Guardar»")
            self.pintar()
        }
        for v in [problemas as FrameworkElement, repetidos, quitarRepetidos, mensaje] { avisos.children.append(v) }
        let acciones = StackPanel()
        acciones.orientation = .horizontal
        acciones.spacing = 8
        ejemplos.content = L("Empezar con los de ejemplo")
        ToolTipService.setToolTip(ejemplos, L("Unos botones de muestra (Cisco, Juniper, Huawei, Linux, ping…) para editarlos a tu gusto"))
        AutomationProperties.setAutomationId(ejemplos, "Botones_Ejemplos")
        ejemplos.click.addHandler { [weak self] _, _ in
            guard let self else { return }
            // (instalación nueva: no se guardan hasta pulsar «Guardar»)
            self.file = ButtonFile.samples
            self.elegido = self.file.buttons.first?.id
            self.pintar()
        }
        importar.content = L("Importar…")
        ToolTipService.setToolTip(importar, L("Añade los botones de un botones.txt (p. ej. el de un compañero); no se guardan hasta pulsar «Guardar»"))
        importar.click.addHandler { [weak self] _, _ in self?.importarArchivo() }
        exportar.content = L("Exportar…")
        ToolTipService.setToolTip(exportar, L("Guarda estos botones en un .txt para pasárselos a otro (las contraseñas no van: sólo su nombre en el Llavero)"))
        exportar.click.addHandler { [weak self] _, _ in self?.exportarArchivo() }
        recargar.content = L("Recargar")
        recargar.click.addHandler { [weak self] _, _ in
            guard let self, let leido = self.onRecargar?() else { return }
            self.cargar(leido, elegir: nil)
        }
        guardar.content = L("Guardar")
        AutomationProperties.setAutomationId(guardar, "Botones_Guardar")
        guardar.click.addHandler { [weak self] _, _ in self?.guardarArchivo() }
        // (Ctrl+S: pendiente de enganchar con el atajo de la ventana)
        for (b, id) in [(importar, "Botones_Importar"), (exportar, "Botones_Exportar"), (recargar, "Botones_Recargar")] {
            AutomationProperties.setAutomationId(b, id)
        }
        for b in [ejemplos, importar, exportar, recargar, guardar] { acciones.children.append(b) }
        Grid.setColumn(acciones, 1)
        abajo.children.append(avisos)
        abajo.children.append(acciones)

        // (arriba la barra; la pregunta en línea encima de la lista; el pie abajo)
        Grid.setRow(pregunta, 1)
        Grid.setRow(medio, 2)
        Grid.setRow(abajo, 3)
        for v in [arriba as FrameworkElement, pregunta, medio, abajo] { raiz.children.append(v) }
        view.content = raiz
        view.verticalScrollBarVisibility = .auto
        view.visibility = .collapsed
        arrastre.elementos = { [weak self] in self?.elementosLista ?? [] }
        arrastre.alSoltar = { [weak self] desde, sobre in self?.soltar(desde, sobre) }
    }

    /// Abre el editor con botones.txt tal como está (`elegir`: el botón que queda elegido; si no, el primero).
    func show(_ archivo: ButtonFile, select: CommandButton? = nil, posicion barra: String, porGrupos grupos: Bool,
              credenciales nombres: [String], sesiones lista: [(nombre: String, visible: String)]) {
        credenciales = nombres
        sesiones = lista
        cargando = true
        posicion.selectedIndex = Int32(Self.posiciones.firstIndex(of: barra) ?? 0)
        porGrupos.isChecked = grupos
        cargando = false
        ruta.text = AppPaths.shown(ButtonFile.defaultURL.path)
        ToolTipService.setToolTip(ruta, ruta.text)
        mensaje.text = ""
        ocultarPregunta()
        vestirBotones(EstiloMac.actual)
        cargar(archivo, elegir: select)
    }

    /// Con el tema de ahora: los iconos de debajo de la lista y las acciones del archivo, como en el Mac.
    private func vestirBotones(_ e: EstiloMac) {
        let iconos: [(Button, String, String, String)] = [
            (nuevo, Glifo.mas, L("Nuevo botón"), "Botones_Nuevo"),
            (quitar, Glifo.quitar, L("Borrar"), "Botones_Borrar"),
            (duplicar, Glifo.duplicar, L("Duplicar"), "Botones_Duplicar"),
            (subir, Glifo.flechaArriba, L("Subir"), "Botones_Subir"),
            (bajar, Glifo.flechaAbajo, L("Bajar"), "Botones_Bajar"),
            (nuevaCategoria, Glifo.nuevaCarpeta, L("Nueva categoría"), "Botones_NuevaCategoria"),
        ]
        for (b, glifo, ayuda, id) in iconos { _ = e.vestirIcono(b, glifo, ayuda: ayuda, id: id) }
        nuevaCategoria.margin = Thickness(left: 12, top: 0, right: 0, bottom: 0)
        e.rotular(ejemplos, L("Empezar con los de ejemplo"))
        e.rotular(importar, L("Importar…"), glifo: Glifo.importar)
        e.rotular(exportar, L("Exportar…"))
        e.rotular(recargar, L("Recargar"), glifo: Glifo.recargar)
        e.rotular(quitarRepetidos, L("Quitar los repetidos"))
    }

    /// Al volver del Llavero: los nombres de las contraseñas (y, si se guardó la que esperaba un botón, se la pone).
    func actualizarCredenciales(_ nombres: [String]) {
        credenciales = nombres
        if let espera = claveEsperada, nombres.contains(espera.nombre),
           let i = file.buttons.firstIndex(where: { $0.id == espera.id }) {
            if espera.login {
                let usuario = CommandButton.loginParts(file.buttons[i].command)?.user ?? ""
                file.buttons[i].command = "\(usuario) / \(espera.nombre)"
            } else {
                file.buttons[i].mode = .pass
                file.buttons[i].command = espera.nombre
            }
            mensaje.text = L("✓ Contraseña «\(espera.nombre)» guardada en el Llavero") + " · " + L("pulsa «Guardar»")
        }
        claveEsperada = nil
        pintar()
    }

    private func cargar(_ archivo: ButtonFile, elegir: CommandButton?) {
        file = archivo
        guardado = archivo
        elegido = elegir.flatMap { e in file.buttons.first { $0 == e }?.id } ?? file.buttons.first?.id
        pintar()
    }

    // MARK: - pintar

    private var indiceElegido: Int? { file.buttons.firstIndex { $0.id == elegido } }

    private func pintar() {
        pintarLista()
        pintarFormulario()
        pintarPie()
    }

    private func pintarPie() {
        let e = EstiloMac.actual
        problemas.text = file.problems.first.map { "⚠ " + $0 } ?? ""
        problemas.foreground = e.aviso
        problemas.visibility = file.problems.isEmpty ? .collapsed : .visible
        let resumen = file.repeatsSummary
        repetidos.text = resumen.map { "⚠ " + $0 } ?? ""
        repetidos.foreground = e.aviso
        repetidos.visibility = resumen == nil ? .collapsed : .visible
        if let resumen { ToolTipService.setToolTip(repetidos, resumen) }
        quitarRepetidos.visibility = file.repeats.contains { $0.kind == .identical } ? .visible : .collapsed
        mensaje.foreground = mensaje.text.hasPrefix("\u{2717}") ? e.mal : e.texto
        ejemplos.visibility = file.buttons.isEmpty ? .visible : .collapsed
        exportar.isEnabled = !file.buttons.isEmpty
        let cambiado = file.render() != guardado.render()
        e.rotular(guardar, L("Guardar"), glifo: Glifo.hecho, papel: cambiado ? .principal : .normal)
        guardar.isEnabled = cambiado
        let hay = indiceElegido != nil
        for b in [quitar, duplicar, subir, bajar] { b.isEnabled = hay }
    }

    private func pintarLista() {
        let e = EstiloMac.actual
        filas.children.clear()
        elementosLista = []
        let marcados = file.repeatedIDs
        let grupos = file.groups
        for g in grupos {
            let cabecera = Grid()
            for tipo in [GridUnitType.star, .auto] {
                let c = ColumnDefinition()
                c.width = GridLength(value: 1, gridUnitType: tipo)
                cabecera.columnDefinitions.append(c)
            }
            cabecera.margin = Thickness(left: 0, top: filas.children.size == 0 ? 0 : 10, right: 0, bottom: 2)
            cabecera.background = e.transparente      // (para que el arrastre y el clic derecho la encuentren entera)
            let nombre = EstiloMac.letra(g.uppercased(), tamano: 10.5, peso: 700, color: e.apagado)
            nombre.characterSpacing = 80
            nombre.margin = Thickness(left: 6, top: 0, right: 0, bottom: 0)
            let menu = Button()
            menu.content = EstiloMac.icono(Glifo.masOpciones, tamano: 12, color: e.apagado)
            menu.background = e.transparente
            menu.borderThickness = Thickness(left: 0, top: 0, right: 0, bottom: 0)
            menu.padding = Thickness(left: 6, top: 2, right: 6, bottom: 2)
            ToolTipService.setToolTip(menu, L("Categoría: renombrar, ordenar, borrar…"))
            AutomationProperties.setName(menu, L("Categoría: renombrar, ordenar, borrar…") + " " + g)
            menu.flyout = menuCategoria(g)
            cabecera.contextFlyout = menuCategoria(g)
            Grid.setColumn(menu, 1)
            cabecera.children.append(nombre)
            cabecera.children.append(menu)
            filas.children.append(cabecera)
            elementosLista.append((cabecera, AnyHashable("g:" + g)))
            for b in file.buttons where b.group == g {
                let fila = filaBoton(b, marcado: marcados.contains(b.id), estilo: e)
                filas.children.append(fila)
                elementosLista.append((fila, AnyHashable(b.id)))
            }
        }
    }

    private func filaBoton(_ b: CommandButton, marcado: Bool, estilo e: EstiloMac) -> Button {
        let contenido = Grid()
        contenido.columnSpacing = 6
        for tipo in [GridUnitType.auto, .star, .auto, .auto] {
            let c = ColumnDefinition()
            c.width = GridLength(value: 1, gridUnitType: tipo)
            contenido.columnDefinitions.append(c)
        }
        let nombre = EstiloMac.letra(b.name, tamano: 13, peso: b.id == elegido ? 600 : 400, color: e.texto)
        contenido.children.append(nombre)
        if marcado {
            let aviso = EstiloMac.icono(Glifo.aviso, tamano: 10, color: e.aviso)
            ToolTipService.setToolTip(aviso, L("Repite a otro botón de su categoría"))
            Grid.setColumn(aviso, 1)
            aviso.horizontalAlignment = .left
            contenido.children.append(aviso)
        }
        if let k = b.hotkey {
            let t = EstiloMac.letra(Self.nombreTecla(k), tamano: 10.5, color: e.apagado)
            t.fontFamily = EstiloMac.fuenteMono
            Grid.setColumn(t, 2)
            contenido.children.append(t)
        }
        let modo = EstiloMac.letra(b.mode.rawValue, tamano: 10.5, color: e.apagado)
        Grid.setColumn(modo, 3)
        contenido.children.append(modo)
        let fila = Button()
        fila.content = contenido
        fila.horizontalAlignment = .stretch
        fila.horizontalContentAlignment = .stretch
        fila.padding = Thickness(left: 8, top: 4, right: 8, bottom: 4)
        fila.cornerRadius = EstiloMac.radio(6)
        fila.borderThickness = Thickness(left: 0, top: 0, right: 0, bottom: 0)
        fila.background = b.id == elegido ? e.acento(alfa: 0.22) : e.transparente
        AutomationProperties.setName(fila, b.group + " · " + b.name)
        let id = b.id
        fila.click.addHandler { [weak self] _, _ in
            guard let self, !self.arrastre.acabaDeArrastrar else { return }
            self.elegido = id
            self.pintar()
        }
        fila.contextFlyout = menuFila(b)
        return fila
    }

    // MARK: - menús (los del Mac: categoría y botón)

    private func item(_ texto: String, activo: Bool = true, _ accion: @escaping () -> Void) -> MenuFlyoutItem {
        let i = MenuFlyoutItem()
        i.text = texto
        i.isEnabled = activo
        i.click.addHandler { _, _ in accion() }
        return i
    }

    private func menuCategoria(_ g: String) -> MenuFlyout {
        let gs = file.groups
        let menu = MenuFlyout()
        menu.items.append(item(L("Renombrar…")) { [weak self] in self?.renombrarCategoria(g) })
        menu.items.append(item(L("Subir la categoría"), activo: gs.first != g) { [weak self] in self?.cambiar { $0.moveGroup(g, by: -1) } })
        menu.items.append(item(L("Bajar la categoría"), activo: gs.last != g) { [weak self] in self?.cambiar { $0.moveGroup(g, by: 1) } })
        menu.items.append(item(L("Nuevo botón aquí")) { [weak self] in self?.anadir(en: g) })
        menu.items.append(MenuFlyoutSeparator())
        let pasar = MenuFlyoutSubItem()
        pasar.text = L("Borrar y pasar sus botones a…")
        for o in gs where o != g {
            pasar.items.append(item(o) { [weak self] in self?.cambiar { $0.removeGroup(g, movingTo: o); return true } })
        }
        pasar.isEnabled = gs.count > 1
        menu.items.append(pasar)
        menu.items.append(item(L("Borrar con sus botones…")) { [weak self] in self?.borrarCategoria(g) })
        return menu
    }

    private func menuFila(_ b: CommandButton) -> MenuFlyout {
        let id = b.id
        let menu = MenuFlyout()
        menu.items.append(item(L("Duplicar")) { [weak self] in
            guard let self else { return }
            self.elegido = self.file.duplicateButton(id, suffix: L(" (copia)")) ?? self.elegido
            self.pintar()
        })
        let mover = MenuFlyoutSubItem()
        mover.text = L("Mover a la categoría")
        for o in file.groups where o != b.group {
            mover.items.append(item(o) { [weak self] in self?.cambiar { $0.moveButton(id, toGroup: o) } })
        }
        mover.items.append(MenuFlyoutSeparator())
        mover.items.append(item(L("Nueva categoría…")) { [weak self] in
            self?.preguntar(L("Nombre de la categoría nueva"), valor: "", aceptar: L("Mover")) { n in
                guard let self else { return }
                guard ButtonFile.validGroup(n) else { self.mensaje.text = L("Nombre no válido (sin «::» ni «#» delante)"); self.pintarPie(); return }
                self.cambiar { $0.moveButton(id, toGroup: n) }
            }
        })
        menu.items.append(mover)
        menu.items.append(item(L("Borrar")) { [weak self] in
            guard let self else { return }
            self.elegido = id
            self.borrarElegido()
        })
        return menu
    }

    // MARK: - el formulario del botón elegido

    private func pintarFormulario() {
        formulario.children.clear()
        guard let i = indiceElegido else {
            zonaFormulario.visibility = .collapsed
            vacioFormulario.visibility = .visible
            return
        }
        zonaFormulario.visibility = .visible
        vacioFormulario.visibility = .collapsed
        let e = EstiloMac.actual
        let b = file.buttons[i]
        let id = b.id

        let categoria = ComboBox()
        categoria.header = L("Categoría")
        categoria.minWidth = 260
        let grupos = file.groups
        for g in grupos { categoria.items.append(g) }
        categoria.selectedIndex = Int32(grupos.firstIndex(of: b.group) ?? -1)
        AutomationProperties.setAutomationId(categoria, "Botones_Categoria")
        categoria.selectionChanged.addHandler { [weak self, weak categoria] _, _ in
            guard let categoria else { return }
            guard let self, grupos.indices.contains(Int(categoria.selectedIndex)) else { return }
            let g = grupos[Int(categoria.selectedIndex)]
            guard g != self.file.buttons.first(where: { $0.id == id })?.group else { return }
            self.cambiar { $0.moveButton(id, toGroup: g) }
        }
        formulario.children.append(categoria)

        let nombre = TextBox()
        nombre.header = L("Nombre")
        nombre.placeholderText = L("Nombre")
        nombre.text = b.name
        nombre.maxWidth = 380
        nombre.horizontalAlignment = .left
        nombre.minWidth = 260
        AutomationProperties.setAutomationId(nombre, "Botones_Nombre")
        nombre.textChanged.addHandler { [weak self, weak nombre] _, _ in
            guard let nombre else { return }
            self?.editar(id, repintarLista: true) { $0.name = nombre.text.filter { !$0.isNewline } }
        }
        formulario.children.append(nombre)

        let modo = ComboBox()
        modo.header = L("Modo")
        modo.minWidth = 260
        for m in Self.modos { modo.items.append(m.title) }
        modo.selectedIndex = Int32(Self.modos.firstIndex(of: b.mode == .clave ? .pass : b.mode) ?? 0)
        AutomationProperties.setAutomationId(modo, "Botones_Modo")
        modo.selectionChanged.addHandler { [weak self, weak modo] _, _ in
            guard let modo else { return }
            guard let self, let j = self.indiceElegido, Self.modos.indices.contains(Int(modo.selectedIndex)) else { return }
            let m = Self.modos[Int(modo.selectedIndex)]
            let actual = self.file.buttons[j].mode
            guard !(m == .pass && actual.isPassword), m != actual else { return }
            if actual == .clave { self.file.buttons[j].command = "" }
            self.file.buttons[j].mode = m
            self.pintar()
        }
        formulario.children.append(modo)

        campoOrden(b, estilo: e)

        let tecla = ComboBox()
        tecla.header = L("Tecla rápida")
        tecla.minWidth = 260
        var teclas = Self.teclas
        if let k = b.hotkey, !teclas.contains(k) { teclas.append(k) }   // (una escrita a mano en botones.txt no se pierde)
        for k in teclas { tecla.items.append(Self.nombreTecla(k)) }
        tecla.selectedIndex = Int32(teclas.firstIndex(of: b.hotkey ?? "") ?? 0)
        AutomationProperties.setAutomationId(tecla, "Botones_Tecla")
        tecla.selectionChanged.addHandler { [weak self, weak tecla] _, _ in
            guard let tecla else { return }
            guard teclas.indices.contains(Int(tecla.selectedIndex)) else { return }
            let k = teclas[Int(tecla.selectedIndex)]
            self?.editar(id, repintarLista: true, repintarFormulario: true) { $0.hotkey = k.isEmpty ? nil : k }
        }
        formulario.children.append(tecla)
        if let k = b.hotkey, file.buttons.filter({ $0.hotkey == k }).count > 1 {
            formulario.children.append(nota(L("La tecla \(k) la usa otro botón"), color: e.aviso))
        }
        campoColor(b, estilo: e)
        formulario.children.append(nota(ayuda(b.mode), color: e.apagado))

        let probar = Button()
        e.rotular(probar, L("Probar en la pestaña activa"), glifo: Glifo.reproducir)
        probar.horizontalAlignment = .right
        AutomationProperties.setAutomationId(probar, "Botones_Usar")
        probar.click.addHandler { [weak self] _, _ in
            guard let self, let j = self.indiceElegido else { return }
            self.onUse?(self.file.buttons[j])
        }
        formulario.children.append(probar)
    }

    /// Su color en la barra (`colorRow` del Mac): la muestra abre el selector; «Usar el del modo» quita el propio.
    // no verificado en Windows
    private func campoColor(_ b: CommandButton, estilo e: EstiloMac) {
        let id = b.id
        let c = b.tint(in: e.tema)
        let muestra = Button()
        muestra.background = EstiloMac.pincel(c)
        muestra.width = 30
        muestra.height = 22
        ToolTipService.setToolTip(muestra, L("Color del botón"))
        AutomationProperties.setName(muestra, L("Color del botón"))
        AutomationProperties.setAutomationId(muestra, "Botones_Color")
        muestra.click.addHandler { [weak self] _, _ in
            self?.onElegirColor?(c) { nuevo in
                guard let nuevo else { return }
                self?.editar(id, repintarLista: true, repintarFormulario: true) { $0.color = nuevo.opaque }
            }
        }
        var partes: [FrameworkElement] = [
            EstiloMac.letra(L("Color"), tamano: 12, color: e.texto), muestra,
            EstiloMac.letra(b.color == nil ? L("\(c.nombre) (el del modo)") : c.nombre, tamano: 11, color: e.apagado),
        ]
        if b.color != nil {
            let quitar = Button()
            quitar.content = L("Usar el del modo")
            quitar.click.addHandler { [weak self] _, _ in
                self?.editar(id, repintarLista: true, repintarFormulario: true) { $0.color = nil }
            }
            partes.append(quitar)
        }
        let fila = StackPanel()
        fila.orientation = .horizontal
        fila.spacing = 8
        for p in partes {
            p.verticalAlignment = .center
            fila.children.append(p)
        }
        formulario.children.append(fila)
    }

    /// Lo que hace el botón: texto para órdenes y textos; para contraseña, login y sesión se elige de una lista (las
    /// contraseñas con nombre del Llavero, tus sesiones), sin tener que acordarse del nombre exacto.
    private func campoOrden(_ b: CommandButton, estilo e: EstiloMac) {
        let id = b.id
        switch b.mode {
        case .pass, .clave:
            let origen = ComboBox()
            origen.header = L("Origen")
            origen.minWidth = 260
            origen.items.append(L("Del Llavero"))
            origen.items.append(L("Escrita en el botón"))
            origen.selectedIndex = b.mode == .pass ? 0 : 1
            origen.selectionChanged.addHandler { [weak self, weak origen] _, _ in
            guard let origen else { return }
                let m: CommandButton.Mode = origen.selectedIndex == 0 ? .pass : .clave
                self?.editar(id, repintarFormulario: true) { boton in
                    guard boton.mode != m else { return }
                    boton.command = ""
                    boton.mode = m
                }
            }
            formulario.children.append(origen)
            if b.mode == .pass {
                selectorClave(L("Contraseña del Llavero"), actual: b.command, boton: b, login: false,
                              dejarEnBoton: { [weak self] in
                                  self?.editar(id, repintarFormulario: true) { $0.mode = .clave }
                              }) { [weak self] nombre in
                    self?.editar(id) { $0.command = nombre }
                }
            } else {
                // (una línea: un salto de línea pegado rompería botones.txt)
                let clave = PasswordBox()
                clave.header = L("Contraseña")
                clave.password = b.command
                clave.maxWidth = 380
                clave.horizontalAlignment = .left
                clave.minWidth = 260
                clave.passwordChanged.addHandler { [weak self, weak clave] _, _ in
            guard let clave else { return }
                    self?.editar(id) { $0.command = clave.password.filter { !$0.isNewline } }
                }
                formulario.children.append(clave)
                formulario.children.append(nota(L("Queda en botones.txt y en sus copias de seguridad (sólo tu usuario puede leerlas); no va al exportar."),
                                                color: e.apagado))
                let llevar = Button()
                e.rotular(llevar, L("Guardarla en el Llavero…"))
                llevar.isEnabled = !b.command.isEmpty
                llevar.click.addHandler { [weak self] _, _ in
                    guard let self, let j = self.indiceElegido else { return }
                    self.pedirClaveNueva(self.file.buttons[j], login: false)
                }
                formulario.children.append(llevar)
            }
        case .login:
            let partes = CommandButton.loginParts(b.command)
            let usuario = TextBox()
            usuario.header = L("Usuario")
            usuario.placeholderText = L("Usuario")
            usuario.text = partes?.user ?? b.command.trimmingCharacters(in: .whitespaces)
            usuario.maxWidth = 380
            usuario.minWidth = 260
            usuario.horizontalAlignment = .left
            usuario.textChanged.addHandler { [weak self, weak usuario] _, _ in
            guard let usuario else { return }
                self?.editar(id) { boton in
                    let clave = CommandButton.loginParts(boton.command)?.credential ?? ""
                    boton.command = "\(usuario.text.trimmingCharacters(in: .whitespaces)) / \(clave)"
                }
            }
            formulario.children.append(usuario)
            selectorClave(L("Su contraseña del Llavero"), actual: partes?.credential ?? "", boton: b, login: true,
                          dejarEnBoton: nil) { [weak self] nombre in
                self?.editar(id) { boton in
                    let u = CommandButton.loginParts(boton.command)?.user ?? boton.command.trimmingCharacters(in: .whitespaces)
                    boton.command = "\(u) / \(nombre)"
                }
            }
        case .session:
            let sesion = ComboBox()
            sesion.header = L("Sesión")
            sesion.minWidth = 260
            var nombres = [""] + sesiones.map(\.nombre)
            sesion.items.append(L("(elige una)"))
            for s in sesiones { sesion.items.append(s.visible) }
            if !b.command.isEmpty, !nombres.contains(b.command) {
                nombres.append(b.command)
                sesion.items.append(L("\(b.command) (no está en tus sesiones)"))
            }
            sesion.selectedIndex = Int32(nombres.firstIndex(of: b.command) ?? 0)
            sesion.selectionChanged.addHandler { [weak self, weak sesion] _, _ in
            guard let sesion else { return }
                guard nombres.indices.contains(Int(sesion.selectedIndex)) else { return }
                let n = nombres[Int(sesion.selectedIndex)]
                self?.editar(id) { $0.command = n }
            }
            formulario.children.append(sesion)
        case .run, .type:
            let orden = TextBox()
            orden.header = b.mode == .run ? L("Orden (varias con « ;; »)") : L("Texto a escribir")
            orden.text = b.command
            orden.fontFamily = EstiloMac.fuenteMono
            orden.textWrapping = .wrap
            orden.minHeight = 56
            orden.maxHeight = 140
            orden.minWidth = 380
            AutomationProperties.setAutomationId(orden, "Botones_Orden")
            orden.textChanged.addHandler { [weak self, weak orden] _, _ in
            guard let orden else { return }
                self?.editar(id) { $0.command = orden.text.filter { !$0.isNewline } }
            }
            formulario.children.append(orden)
        }
    }

    /// Las contraseñas con nombre del Llavero (las que usan los botones). Lo que no es una de ellas no se enseña (puede
    /// ser la contraseña escrita a la vista) y se ofrece guardarlo en el Llavero con el nombre del botón.
    private func selectorClave(_ titulo: String, actual: String, boton b: CommandButton, login: Bool,
                               dejarEnBoton: (() -> Void)?, elegir: @escaping (String) -> Void) {
        let e = EstiloMac.actual
        let desconocida = !actual.isEmpty && !credenciales.contains(actual)
        var nombres = [""] + credenciales
        let lista = ComboBox()
        lista.header = titulo
        lista.minWidth = 260
        lista.items.append(L("(elige una)"))
        for n in credenciales { lista.items.append(n) }
        if desconocida {
            nombres.append(actual)
            lista.items.append(L("•••• (no está en el Llavero)"))
        }
        lista.selectedIndex = Int32(nombres.firstIndex(of: actual) ?? 0)
        AutomationProperties.setAutomationId(lista, "Botones_Clave")
        lista.selectionChanged.addHandler { [weak lista] _, _ in
            guard let lista else { return }
            guard nombres.indices.contains(Int(lista.selectedIndex)) else { return }
            elegir(nombres[Int(lista.selectedIndex)])
        }
        let nueva = Button()
        e.rotular(nueva, L("Nueva…"), glifo: Glifo.mas)
        ToolTipService.setToolTip(nueva, L("Guardar una contraseña nueva en el Llavero y usarla en este botón"))
        nueva.click.addHandler { [weak self] _, _ in self?.pedirClaveNueva(b, login: login) }
        let gestionar = Button()
        e.rotular(gestionar, L("Gestionar…"))
        ToolTipService.setToolTip(gestionar, L("Guardar o cambiar contraseñas del Llavero (Ajustes → Contraseñas)"))
        gestionar.click.addHandler { [weak self] _, _ in self?.onLlavero?(nil) }
        let fila = StackPanel()
        fila.orientation = .horizontal
        fila.spacing = 8
        nueva.verticalAlignment = .bottom
        gestionar.verticalAlignment = .bottom
        for v in [lista as FrameworkElement, nueva, gestionar] { fila.children.append(v) }
        formulario.children.append(fila)
        if desconocida {
            formulario.children.append(nota(L("Aquí hay un texto que no es una contraseña del Llavero. Si es la contraseña, guárdala en el Llavero: así no queda escrita en botones.txt."),
                                            color: e.aviso))
            let acciones = StackPanel()
            acciones.orientation = .horizontal
            acciones.spacing = 8
            let llevar = Button()
            e.rotular(llevar, L("Guardarla en el Llavero…"))
            llevar.click.addHandler { [weak self] _, _ in self?.pedirClaveNueva(b, login: login) }
            acciones.children.append(llevar)
            if let dejarEnBoton {
                let dejar = Button()
                e.rotular(dejar, L("Dejarla escrita en el botón"))
                dejar.click.addHandler { _, _ in dejarEnBoton() }
                acciones.children.append(dejar)
            }
            formulario.children.append(acciones)
        } else if credenciales.isEmpty {
            formulario.children.append(nota(L("No hay contraseñas con nombre en el Llavero: guárdala primero en Ajustes → Contraseñas."),
                                            color: e.aviso))
        }
    }

    /// Abre el Llavero para guardar una contraseña con el nombre del botón; al volver, si está, el botón la usa.
    private func pedirClaveNueva(_ b: CommandButton, login: Bool) {
        claveEsperada = (b.id, b.name, login)
        onLlavero?(b.name)
    }

    private func ayuda(_ m: CommandButton.Mode) -> String {
        switch m {
        case .run: return L("Escribe la orden y pulsa Intro. Varias: una a una esperando al equipo (se para si da error). Huecos: {{interfaz}}, {{vlan=100}}.")
        case .type: return L("Sólo la escribe, para que la completes tú. También admite huecos {{…}}.")
        case .pass: return L("Escribe esa contraseña del Llavero + Intro, sólo si la línea pide «Password:» (si no, no hace nada).")
        case .clave: return L("Escribe la contraseña de este botón + Intro, sólo si la línea pide «Password:» (si no, no hace nada).")
        case .login: return L("Escribe el usuario cuando pidan «Username:/login:» y luego su contraseña cuando la pidan.")
        case .session: return L("Abre una pestaña con esa sesión.")
        }
    }

    private func nota(_ texto: String, color: SolidColorBrush) -> TextBlock {
        let t = TextBlock()
        t.text = texto
        t.fontSize = 12
        t.textWrapping = .wrap
        t.foreground = color
        return t
    }

    // MARK: - cambios (en la copia; se escriben con «Guardar»)

    /// Cambia un botón por su id (el formulario puede haber cambiado de elegido) sin rehacer el formulario: así no se
    /// pierde el foco mientras se escribe.
    private func editar(_ id: CommandButton.ID, repintarLista: Bool = false, repintarFormulario: Bool = false,
                        _ cambio: (inout CommandButton) -> Void) {
        guard let i = file.buttons.firstIndex(where: { $0.id == id }) else { return }
        var b = file.buttons[i]
        cambio(&b)
        guard b.name != file.buttons[i].name || b.command != file.buttons[i].command || b.mode != file.buttons[i].mode
              || b.hotkey != file.buttons[i].hotkey || b.group != file.buttons[i].group || b.color != file.buttons[i].color
        else { return }
        file.buttons[i] = b
        if repintarLista { pintarLista() }
        if repintarFormulario { pintarFormulario() }
        pintarPie()
    }

    private func cambiar(_ cambio: (inout ButtonFile) -> Bool) {
        guard cambio(&file) else { return }
        if !file.buttons.contains(where: { $0.id == elegido }) { elegido = file.buttons.first?.id }
        pintar()
    }

    private func anadir(en grupo: String? = nil) {
        let g = grupo ?? file.buttons.first { $0.id == elegido }?.group ?? file.groups.first ?? "General"
        let b = CommandButton(group: g.isEmpty ? "General" : g, mode: .run, name: L("Nuevo"), command: "")
        let at = (file.buttons.lastIndex { $0.group == b.group }).map { $0 + 1 } ?? file.buttons.count
        file.buttons.insert(b, at: at)
        elegido = b.id
        pintar()
    }

    private func borrarElegido() {
        guard let i = indiceElegido else { return }
        file.buttons.remove(at: i)
        elegido = file.buttons.indices.contains(i) ? file.buttons[i].id : file.buttons.last?.id
        pintar()
    }

    private func duplicarElegido() {
        guard let id = elegido else { return }
        elegido = file.duplicateButton(id, suffix: L(" (copia)")) ?? elegido
        pintar()
    }

    private func moverElegido(_ paso: Int) {
        guard let id = elegido else { return }
        cambiar { $0.moveButton(id, by: paso) }
    }

    /// Arrastrar en la lista: un botón sobre otro ocupa su sitio (y pasa a su categoría); sobre una categoría, va al final
    /// de ella; una categoría sobre otra (o sobre uno de sus botones) se pone en su lugar.
    private func soltar(_ desde: AnyHashable, _ sobre: AnyHashable) {
        func grupo(_ clave: AnyHashable) -> String? {
            if let s = clave.base as? String, s.hasPrefix("g:") { return String(s.dropFirst(2)) }
            if let id = clave.base as? CommandButton.ID { return file.buttons.first { $0.id == id }?.group }
            return nil
        }
        if let id = desde.base as? CommandButton.ID {
            if let destino = sobre.base as? CommandButton.ID {
                cambiar { $0.moveButton(id, onto: destino) }
            } else if let g = grupo(sobre) {
                cambiar { $0.moveButton(id, toGroup: g) }
            }
            return
        }
        guard let origen = grupo(desde), let destino = grupo(sobre), origen != destino,
              let i = file.groups.firstIndex(of: origen), let j = file.groups.firstIndex(of: destino) else { return }
        cambiar { f in
            var movido = false
            for _ in 0..<abs(j - i) { movido = f.moveGroup(origen, by: j > i ? 1 : -1) || movido }
            return movido
        }
    }

    // MARK: - categorías

    private func anadirCategoria() {
        preguntar(L("Nombre de la categoría nueva"), valor: "", aceptar: L("Crear")) { [weak self] n in
            guard let self else { return }
            if self.file.groups.contains(n) { self.mensaje.text = L("Ya hay una categoría «\(n)»"); self.pintarPie(); return }
            guard let id = self.file.addGroup(n, buttonName: L("Nuevo")) else {
                self.mensaje.text = L("Nombre no válido (sin «::» ni «#» delante)")
                self.pintarPie()
                return
            }
            self.elegido = id
            self.pintar()
        }
    }

    private func renombrarCategoria(_ g: String) {
        preguntar(L("Renombrar la categoría «\(g)»"), valor: g, aceptar: L("Renombrar")) { [weak self] n in
            guard let self, n != g else { return }
            guard ButtonFile.validGroup(n) else { self.mensaje.text = L("Nombre no válido (sin «::» ni «#» delante)"); self.pintarPie(); return }
            let renombrar = { [weak self] in self?.cambiar { $0.renameGroup(g, to: n) } }
            guard self.file.groups.contains(n) else { renombrar(); return }
            self.confirmar(L("Ya hay una categoría «\(n)»: ¿juntarlas?"), opciones: [L("Juntar")]) { _ in renombrar() }
        }
    }

    private func borrarCategoria(_ g: String) {
        let n = file.buttons.filter { $0.group == g }.count
        confirmar(L("¿Borrar la categoría «\(g)» y sus \(n) botones?"), opciones: [L("Borrar")], destructiva: 0) { [weak self] _ in
            self?.cambiar { f in
                guard f.groups.contains(g) else { return false }
                f.removeGroup(g)
                return true
            }
        }
    }

    // MARK: - preguntas en línea (los diálogos del Mac, dentro del panel)

    private func ocultarPregunta() {
        pregunta.children.clear()
        pregunta.visibility = .collapsed
    }

    private func preguntar(_ titulo: String, valor: String, aceptar: String, _ seguir: @escaping (String) -> Void) {
        let e = EstiloMac.actual
        pregunta.children.clear()
        let texto = EstiloMac.letra(titulo, tamano: 13, peso: 600, color: e.texto)
        let caja = TextBox()
        caja.text = valor
        caja.width = 260
        let fila = StackPanel()
        fila.orientation = .horizontal
        fila.spacing = 8
        let hacer = { [weak self] in
            let n = caja.text.trimmingCharacters(in: .whitespaces)
            self?.ocultarPregunta()
            if !n.isEmpty { seguir(n) }
        }
        caja.keyDown.addHandler { [weak self] _, args in
            guard let args else { return }
            if args.key == .enter { args.handled = true; hacer() }
            if args.key == .escape { args.handled = true; self?.ocultarPregunta() }
        }
        let ok = Button()
        e.rotular(ok, aceptar, papel: .principal)
        ok.click.addHandler { _, _ in hacer() }
        let cancelar = Button()
        e.rotular(cancelar, L("Cancelar"))
        cancelar.click.addHandler { [weak self] _, _ in self?.ocultarPregunta() }
        for v in [caja as FrameworkElement, ok, cancelar] { fila.children.append(v) }
        pregunta.children.append(texto)
        pregunta.children.append(fila)
        pregunta.visibility = .visible
        _ = try? caja.focus(.programmatic)
        try? caja.selectAll()
    }

    /// `opciones`: los botones (el índice elegido va a `seguir`); «Cancelar» siempre al final. Lo que no se guarda hasta
    /// «Guardar» lo recuerda debajo, como el Mac.
    private func confirmar(_ titulo: String, opciones: [String], destructiva: Int? = nil, _ seguir: @escaping (Int) -> Void) {
        let e = EstiloMac.actual
        pregunta.children.clear()
        pregunta.children.append(EstiloMac.letra(titulo, tamano: 13, peso: 600, color: e.texto))
        pregunta.children.append(nota(L("No se guarda hasta que pulses «Guardar» (queda copia en botones.txt.anterior)."), color: e.apagado))
        let fila = StackPanel()
        fila.orientation = .horizontal
        fila.spacing = 8
        for (n, o) in opciones.enumerated() {
            let b = Button()
            e.rotular(b, o, papel: n == destructiva ? .destructivo : .normal)
            b.click.addHandler { [weak self] _, _ in
                self?.ocultarPregunta()
                seguir(n)
            }
            fila.children.append(b)
        }
        let cancelar = Button()
        e.rotular(cancelar, L("Cancelar"))
        cancelar.click.addHandler { [weak self] _, _ in self?.ocultarPregunta() }
        fila.children.append(cancelar)
        pregunta.children.append(fila)
        pregunta.visibility = .visible
    }

    // MARK: - archivo: guardar, importar y exportar

    private func guardarArchivo() {
        if let error = onGuardar?(file) {
            mensaje.text = "\u{2717} " + error
        } else {
            guardado = file
            mensaje.text = L("✓ Guardados")
        }
        pintarPie()
    }

    /// Un botones.txt de otro: se añaden a los tuyos (sin repetir) o los sustituyen. Queda en el editor hasta «Guardar».
    private func importarArchivo() {
        guard let u = onImportar?() else { return }
        let nombre = u.lastPathComponent
        let tamano = (try? FileManager.default.attributesOfItem(atPath: u.path)[.size] as? Int) ?? 0
        guard tamano <= 1_000_000 else {
            mensaje.text = L("✗ \(nombre) es demasiado grande para ser un botones.txt")
            pintarPie()
            return
        }
        let otro: ButtonFile
        do { otro = try ButtonFile(contentsOf: u) } catch {
            ErrorLog.error("botones", "importar \(nombre): \(error.localizedDescription)")
            mensaje.text = L("✗ No se ha podido leer \(nombre) (¿es un texto UTF-8?)")
            pintarPie()
            return
        }
        guard !otro.buttons.isEmpty else {
            mensaje.text = L("✗ \(nombre) no tiene botones (formato «Grupo :: modo :: Nombre :: comando»)")
            pintarPie()
            return
        }
        let saltadas = otro.problems.isEmpty ? "" : L(" · \(String(otro.problems.count)) líneas mal escritas se han saltado")
        let aplicar = { [weak self] (sustituir: Bool) in
            guard let self else { return }
            if sustituir || self.file.buttons.isEmpty {
                self.file.buttons = otro.buttons
                self.mensaje.text = L("✓ \(String(otro.buttons.count)) botones importados: «Guardar» para quedártelos") + saltadas
            } else {
                let r = self.file.merge(otro)
                self.mensaje.text = L("✓ \(String(r.added)) añadidos, \(String(r.repeated)) ya los tenías: «Guardar» para quedártelos") + saltadas
            }
            self.elegido = self.file.buttons.first?.id
            DebugLog.log("botones", "importados de \(nombre) (\(sustituir ? "sustituir" : "añadir"))")
            self.pintar()
        }
        guard !file.buttons.isEmpty else { aplicar(true); return }
        confirmar(L("Importar \(String(otro.buttons.count)) botones de \(nombre)") + " · "
                  + L("«Añadir» los junta con los tuyos (los repetidos no se duplican); «Sustituir» deja sólo los importados."),
                  opciones: [L("Añadir"), L("Sustituir")], destructiva: 1) { aplicar($0 == 1) }
    }

    /// Lo que hay en el editor a un .txt con el mismo formato (para pasárselo a otro), sin las contraseñas.
    private func exportarArchivo() {
        guard let u = onExportar?() else { return }
        do {
            try file.withoutSecrets.save(to: u)       // (SafeFile: copia .anterior si ya había uno y sólo para ti)
            mensaje.text = L("✓ \(String(file.buttons.count)) botones exportados a \(u.lastPathComponent)")
        } catch {
            ErrorLog.error("botones", "exportar \(u.lastPathComponent): \(error.localizedDescription)")
            mensaje.text = "\u{2717} " + error.localizedDescription
        }
        pintarPie()
    }
}
