import Foundation
import NetDeckCore
import struct UWP.FontWeight
import WinUI

// Ajustes → Resaltado como el del Mac (`HighlightRuleList`, `HighlightRuleEditor`, `HighlightColorsSection`): la lista
// de reglas, el editor de una regla y los colores con nombre. Lo que deciden (guardar, ordenar, validar, la muestra)
// es del núcleo (`HighlightStore.swift`); aquí sólo se pinta.
// no verificado en Windows

/// La muestra del resaltado en un `TextBlock` (`HighlightSample.spans`): Ajustes, el asistente y el editor de reglas.
/// Un `Run` no tiene fondo: el de cada trozo va en un `TextHighlighter` (no verificado en Windows), en las posiciones
/// que da `HighlightSample.backgrounds` sobre el texto que arma el propio bloque.
enum MuestraResaltado {
    static func pintar(_ bloque: TextBlock, _ texto: String, con h: Highlighter?, paleta: [String: RGB]) {
        bloque.inlines.clear()
        bloque.textHighlighters.clear()
        let trozos = HighlightSample.spans(texto, with: h, palette: paleta)
        for trozo in trozos {
            let run = Run()
            run.text = trozo.text
            if let c = trozo.foreground { run.foreground = EstiloMac.pincel(c) }
            if trozo.bold { run.fontWeight = FontWeight(weight: 700) }
            if trozo.italic { run.fontStyle = .init(rawValue: 2) }
            if trozo.underline { run.textDecorations = .init(rawValue: 1) }
            bloque.inlines.append(run)
        }
        for fondo in HighlightSample.backgrounds(trozos, in: bloque.text) {
            let marca = TextHighlighter()
            marca.background = EstiloMac.pincel(fondo.color)
            marca.ranges.append(WinUI.TextRange(startIndex: Int32(fondo.start), length: Int32(fondo.length)))
            bloque.textHighlighters.append(marca)
        }
    }

    /// (Segoe: «Más» y «Quitar»; aquí y no en `Glifo`, que tocan otros cambios)
    static let glifoMas = "\u{E712}"
    static let glifoQuitar = "\u{E738}"
}

// MARK: - Ajustes → Resaltado: colores con nombre y lista de reglas

extension PanelAjustes {
    /// ↶ de un color a medida («Volver al color del tema»).
    func botonDeshacer(_ accion: @escaping () -> Void) -> Button {
        let b = Button()
        estilo.plano(b)
        b.content = EstiloMac.icono(Self.glifoDeshacer, tamano: 11, color: estilo.acento2)
        b.padding = Thickness(left: 4, top: 2, right: 4, bottom: 2)
        ToolTipService.setToolTip(b, L("Volver al color del tema"))
        AutomationProperties.setName(b, L("Volver al color del tema"))
        b.click.addHandler { _, _ in accion() }
        return b
    }

    /// Qué tono es cada color con nombre («green», «red»…) con el tema actual: su muestra, su nombre escrito en ese
    /// color sobre el fondo del terminal (con borde si no se lee) y el hueco que piden las reglas («f.green»).
    func apartadoColoresResaltado(_ f: StackPanel, tema: Theme, paleta: [String: RGB]) {
        let mios = settings.coloresResaltado[tema.id] ?? [:]
        let fondo = tema.solid.background
        let reglas = libroResaltado?()?.config.enabledRules(disabled: settings.reglasApagadas) ?? []
        var filas: [FrameworkElement] = []
        var linea: [FrameworkElement] = []
        for n in HighlightStyle.colorNames {
            let c = paleta[n] ?? tema.text
            let legible = c.contraste(fondo) >= 3
            let muestra = Button()
            vestir(muestra)
            muestra.background = EstiloMac.pincel(c.opaque)
            muestra.width = 30
            muestra.height = 22
            ToolTipService.setToolTip(muestra, L("Elegir el color de «f.\(n)»"))
            AutomationProperties.setName(muestra, L("«f.\(n)»: \(c.nombre)"))
            muestra.click.addHandler { [weak self] _, _ in
                self?.onTemaElegirColor?(c) { nuevo in
                    guard let nuevo else { return }
                    self?.cambiar { $0.coloresResaltado[tema.id, default: [:]][n] = nuevo.description }
                }
            }
            let nombre = EstiloMac.letra(c.nombre, tamano: 12.5, peso: 700, color: EstiloMac.pincel(legible ? c : tema.text))
            nombre.fontFamily = FontFamily("Cascadia Mono, Consolas")
            let caja = Border()
            caja.child = nombre
            caja.background = EstiloMac.pincel(fondo)
            caja.padding = Thickness(left: 6, top: 2, right: 6, bottom: 2)
            caja.cornerRadius = EstiloMac.radio(4)
            if !legible {
                caja.borderBrush = EstiloMac.pincel(tema.dim)
                caja.borderThickness = Thickness(left: 1, top: 1, right: 1, bottom: 1)
            }
            let textos = StackPanel()
            textos.orientation = .vertical
            textos.spacing = 1
            textos.children.append(caja)
            let hueco = EstiloMac.letra("f.\(n)", tamano: 10.5, color: estilo.apagado)
            hueco.margin = Thickness(left: 6, top: 0, right: 0, bottom: 0)
            textos.children.append(hueco)
            let usos = HighlightStyle.uses(of: n, in: reglas)
            let uso = EstiloMac.letra(usos.isEmpty ? L("Ninguna regla lo usa") : usos, tamano: 10.5, color: estilo.apagado)
            uso.textWrapping = .wrap
            uso.maxLines = 2
            uso.textTrimming = .characterEllipsis
            uso.maxWidth = 150
            uso.margin = Thickness(left: 6, top: 0, right: 0, bottom: 0)
            ToolTipService.setToolTip(uso, usos)
            textos.children.append(uso)
            var partes: [FrameworkElement] = [muestra, textos]
            if mios[n] != nil {
                partes.append(botonDeshacer { [weak self] in
                    self?.cambiar {
                        var m = $0.coloresResaltado[tema.id] ?? [:]
                        m[n] = nil
                        $0.coloresResaltado[tema.id] = m.isEmpty ? nil : m
                    }
                })
            }
            let celda = enLinea(partes, separacion: 6)
            celda.width = 200
            linea.append(celda)
            if linea.count == 3 { filas.append(enLinea(linea, separacion: 6)); linea = [] }
        }
        if !linea.isEmpty { filas.append(enLinea(linea, separacion: 6)) }
        let restablecer = boton(L("Volver a los del tema"), id: "Resaltado_Restablecer") { [weak self] in
            self?.cambiar { $0.coloresResaltado[tema.id] = nil }
        }
        restablecer.isEnabled = !mios.isEmpty
        filas.append(restablecer)
        apartado(L("Colores del resaltado (tema «\(tema.name)»)"), filas,
                 pie: L("Sólo cambian el texto que colorea el resaltado en el terminal, y sólo con este tema: la interfaz y los demás temas siguen igual. Las reglas piden el hueco («f.green»): aquí eliges su color, el nombre de al lado dice el que se ve y debajo sale qué reglas lo usan."),
                 en: f)
    }

    /// «Reglas (N)»: encender o apagar cada una, editarla, duplicar, subir, bajar y borrar; «Nueva regla…»,
    /// «Restaurar las de serie…» y, si una versión nueva trae reglas que no tienes, «Añadir las nuevas de serie».
    func apartadoReglas(_ f: StackPanel) {
        guard let libro = libroResaltado?() else { return }
        let reglas = libro.config.rules
        let faltan = libro.missingBundled
        var acciones: [FrameworkElement] = []
        if !faltan.isEmpty {
            let anadir = boton(L("Añadir las nuevas de serie (\(faltan.count))"), id: "Resaltado_AnadirDeSerie") { [weak self] in
                self?.anadirReglasDeSerie(faltan)
            }
            ToolTipService.setToolTip(anadir, L("Reglas que trae la app y no están en las tuyas; las tuyas no cambian"))
            acciones.append(anadir)
        }
        acciones.append(boton(L("Nueva regla…"), id: "Resaltado_NuevaRegla") { [weak self] in self?.onEditarRegla?(nil, nil) })
        acciones.append(boton(L("Restaurar las de serie…"), id: "Resaltado_Restaurar") { [weak self] in self?.restaurarReglas() })
        var filas: [FrameworkElement] = [enLinea(acciones, separacion: 6)]
        if !mensajeResaltado.isEmpty {
            let mensaje = nota(mensajeResaltado)
            if mensajeResaltado.hasPrefix("✗") { mensaje.foreground = estilo.mal }
            filas.append(mensaje)
        }
        for (i, r) in reglas.enumerated() {
            filas.append(filaRegla(i, r, total: reglas.count, encendida: !libro.disabled.contains(r.description)))
        }
        apartado(L("Reglas (\(reglas.count))"), filas,
                 pie: L("Van por orden: la primera que encaja colorea. Al cambiar algo se guardan en tu archivo personalizado."), en: f)
    }

    /// Guarda `reglas` en lugar de las de ahora (`HighlightRuleBook.saving`) y dice cómo ha ido.
    func guardarReglas(_ reglas: [HighlightRule], renamed: [String: String] = [:], ok: String) {
        guard let libro = libroResaltado?() else { return }
        do {
            if let error = onGuardarReglas?(try libro.saving(reglas, renamed: renamed)) {
                mensajeResaltado = "✗ \(error)"
            } else {
                mensajeResaltado = ok
            }
        } catch {
            mensajeResaltado = "✗ " + error.localizedDescription
        }
        construirSeccion()
    }

    private func anadirReglasDeSerie(_ faltan: [HighlightRule]) {
        guard let libro = libroResaltado?() else { return }
        do {
            if let error = onGuardarReglas?(try libro.addingMissingBundled()) {
                mensajeResaltado = "✗ \(error)"
            } else {
                mensajeResaltado = L("✓ Añadidas: \(faltan.map(\.description).joined(separator: " · "))")
            }
        } catch {
            mensajeResaltado = "✗ " + error.localizedDescription
        }
        construirSeccion()
    }

    private func restaurarReglas() {
        onConfirmar?(L("¿Volver a las reglas de serie?"),
                     L("Tus reglas personalizadas se sustituyen (queda copia en resaltado.yml.anterior) y se encienden todas."),
                     L("Restaurar")) { [weak self] in
            guard let self else { return }
            if let error = onRestaurarReglas?() { mensajeResaltado = "✗ \(error)" } else {
                mensajeResaltado = L("✓ Reglas de serie restauradas")
            }
        }
    }

    /// Una regla: interruptor, descripción y expresión, ✎ y ⋯ (duplicar, subir, bajar, borrar).
    private func filaRegla(_ i: Int, _ r: HighlightRule, total: Int, encendida: Bool) -> Grid {
        let g = Grid()
        for tipo in [GridUnitType.auto, .star, .auto] {
            let c = ColumnDefinition()
            c.width = GridLength(value: 1, gridUnitType: tipo)
            g.columnDefinitions.append(c)
        }
        let interruptor = ToggleSwitch()
        interruptor.isOn = encendida
        interruptor.onContent = ""
        interruptor.offContent = ""
        interruptor.minWidth = 0
        interruptor.verticalAlignment = .center
        AutomationProperties.setName(interruptor, r.description)
        AutomationProperties.setAutomationId(interruptor, "Regla_\(i)")
        let nombre = r.description
        interruptor.toggled.addHandler { [weak self] origen, _ in
            guard let s = origen as? ToggleSwitch else { return }
            let on = s.isOn
            self?.cambiar { if on { $0.reglasApagadas.remove(nombre) } else { $0.reglasApagadas.insert(nombre) } }
        }
        let textos = StackPanel()
        textos.orientation = .vertical
        textos.spacing = 1
        textos.verticalAlignment = .center
        textos.margin = Thickness(left: 4, top: 0, right: 8, bottom: 0)
        textos.children.append(EstiloMac.letra(r.description, tamano: 12, color: estilo.texto))
        let expresion = EstiloMac.letra(r.source, tamano: 10.5, color: estilo.apagado)
        expresion.fontFamily = FontFamily("Cascadia Mono, Consolas")
        expresion.textTrimming = .characterEllipsis
        textos.children.append(expresion)

        let editar = Button()
        estilo.plano(editar)
        editar.content = EstiloMac.icono(Glifo.editar, tamano: 12, color: estilo.acento2)
        ToolTipService.setToolTip(editar, L("Editar la regla"))
        AutomationProperties.setName(editar, L("Editar la regla"))
        editar.click.addHandler { [weak self] _, _ in self?.onEditarRegla?(i, r) }
        let mas = Button()
        estilo.plano(mas)
        mas.content = EstiloMac.icono(MuestraResaltado.glifoMas, tamano: 12, color: estilo.acento2)
        AutomationProperties.setName(mas, r.description)
        let menu = MenuFlyout()
        func opcion(_ titulo: String, activa: Bool = true, _ accion: @escaping () -> Void) {
            let item = MenuFlyoutItem()
            item.text = titulo
            item.isEnabled = activa
            item.click.addHandler { _, _ in accion() }
            menu.items.append(item)
        }
        opcion(L("Duplicar")) { [weak self] in
            guard let self, let (lista, copia) = libroResaltado?()?.config.rules.duplicating(at: i) else { return }
            guardarReglas(lista, ok: L("✓ Duplicada: «\(copia.description)»"))
        }
        opcion(L("Subir"), activa: i > 0) { [weak self] in self?.moverRegla(i, -1) }
        opcion(L("Bajar"), activa: i < total - 1) { [weak self] in self?.moverRegla(i, 1) }
        menu.items.append(MenuFlyoutSeparator())
        opcion(L("Borrar…")) { [weak self] in
            self?.onConfirmar?(L("¿Borrar la regla «\(nombre)»?"), L("Queda una copia del archivo anterior (resaltado.yml.anterior)."),
                               L("Borrar")) { [weak self] in
                // (con lo que haya ahora: si mientras se preguntaba cambió la lista, no se borra otra)
                guard let self, let (resto, borrada) = libroResaltado?()?.config.rules.removing(at: i, named: nombre) else { return }
                guardarReglas(resto, ok: L("✓ Borrada «\(borrada.description)»"))
            }
        }
        mas.flyout = menu
        let botones = enLinea([editar, mas], separacion: 2)
        Grid.setColumn(interruptor, Int32(0))
        Grid.setColumn(textos, Int32(1))
        Grid.setColumn(botones, Int32(2))
        g.children.append(interruptor)
        g.children.append(textos)
        g.children.append(botones)
        return g
    }

    private func moverRegla(_ i: Int, _ paso: Int) {
        guard let lista = libroResaltado?()?.config.rules.moving(at: i, by: paso) else { return }
        guardarReglas(lista, ok: "")
    }
}

// MARK: - el editor de una regla

/// Editar (o crear) una regla, como `HighlightRuleEditor` del Mac: descripción, expresión (se comprueba mientras se
/// escribe), exclusiva, colores por grupo y una vista previa con un texto de muestra que se puede cambiar.
final class PanelReglaResaltado {
    let view = ScrollViewer()
    var onSave: ((HighlightRule) -> Void)?
    var onCancel: (() -> Void)?
    /// El selector de color de NetDeck (vuelve a este panel al cerrarse).
    var onElegirColor: ((RGB, @escaping (RGB?) -> Void) -> Void)?

    private struct Fila {
        var grupo: Int
        var estilo: HighlightStyle
    }

    private var filas: [Fila] = []
    private var regla: HighlightRule?
    private var ocupadas: Set<String> = []
    private var paleta: [String: RGB] = [:]
    private var tema = Theme.builtIn
    private var estilo = EstiloMac(tema: nil)
    private var gruposPintados = -1
    private let raiz = StackPanel()
    private let nombre = TextBox()
    private let expresion = TextBox()
    private let exclusiva = CheckBox()
    private let problemaNombre = TextBlock()
    private let estadoExpresion = TextBlock()
    private let colores = StackPanel()
    private let textoMuestra = TextBox()
    private let muestra = TextBlock()
    private let fondoMuestra = Border()
    private let cuenta = TextBlock()
    private let guardar = Button()
    private let cancelar = Button()

    init() {
        raiz.orientation = .vertical
        raiz.spacing = 8
        raiz.padding = Thickness(left: 24, top: 20, right: 24, bottom: 24)
        raiz.maxWidth = 760
        view.content = raiz
        view.horizontalScrollBarVisibility = .disabled
        view.verticalScrollBarVisibility = .auto
        view.visibility = .collapsed
        nombre.placeholderText = L("p. ej. VLAN")
        expresion.placeholderText = #"\bvlan\s?\d+\b"#
        for caja in [expresion, textoMuestra] { caja.fontFamily = FontFamily("Cascadia Mono, Consolas") }
        textoMuestra.acceptsReturn = true
        textoMuestra.textWrapping = .noWrap
        textoMuestra.height = 110
        muestra.isTextSelectionEnabled = true
        muestra.textWrapping = .noWrap
        fondoMuestra.child = muestra
        fondoMuestra.padding = Thickness(left: 10, top: 10, right: 10, bottom: 10)
        fondoMuestra.cornerRadius = EstiloMac.radio(6)
        for t in [problemaNombre, estadoExpresion, cuenta] {
            t.fontSize = 11
            t.textWrapping = .wrap
        }
        AutomationProperties.setAutomationId(nombre, "Regla_Descripcion")
        AutomationProperties.setAutomationId(expresion, "Regla_Expresion")
        AutomationProperties.setAutomationId(guardar, "Regla_Guardar")
        AutomationProperties.setAutomationId(cancelar, "Regla_Cancelar")
        for caja in [nombre, expresion, textoMuestra] {
            caja.textChanged.addHandler { [weak self] _, _ in self?.actualizar() }
        }
        exclusiva.checked.addHandler { [weak self] _, _ in self?.actualizar() }
        exclusiva.unchecked.addHandler { [weak self] _, _ in self?.actualizar() }
        cancelar.click.addHandler { [weak self] _, _ in self?.onCancel?() }
        guardar.click.addHandler { [weak self] _, _ in
            guard let self, let d = borrador(nombre: nombre.text.trimmingCharacters(in: .whitespaces)) else { return }
            onSave?(d)
        }
    }

    func show(regla: HighlightRule?, ocupadas: Set<String>, paleta: [String: RGB], tema: Theme, fuente: String, tamano: Double,
              estilo: EstiloMac) {
        (self.regla, self.ocupadas, self.paleta, self.tema, self.estilo) = (regla, ocupadas, paleta, tema, estilo)
        filas = regla?.styleRows.map { Fila(grupo: $0.group, estilo: $0.style) }
            ?? [Fila(grupo: 0, estilo: HighlightRule.newRuleStyle)]
        gruposPintados = -1
        nombre.text = regla?.description ?? ""
        expresion.text = regla?.source ?? ""
        exclusiva.isChecked = regla?.exclusive ?? false
        // (la muestra: primero las líneas que ya colorea, para verla al momento)
        textoMuestra.text = regla.map(HighlightSample.ordered(for:)) ?? HighlightSample.text
        muestra.fontFamily = Arranque.familia(fuente)
        muestra.fontSize = tamano
        muestra.foreground = EstiloMac.pincel(tema.solid.text)
        fondoMuestra.background = EstiloMac.pincel(tema.solid.background)
        construir()
        actualizar()
    }

    private func construir() {
        let e = estilo
        raiz.children.clear()
        let titulo = EstiloMac.letra(regla == nil ? L("Nueva regla") : L("Editar la regla"), tamano: 20, peso: 750, color: e.texto)
        raiz.children.append(titulo)
        raiz.children.append(etiqueta(L("Descripción")))
        raiz.children.append(nombre)
        raiz.children.append(problemaNombre)
        raiz.children.append(etiqueta(L("Expresión regular")))
        raiz.children.append(expresion)
        raiz.children.append(estadoExpresion)
        exclusiva.content = EstiloMac.letra(L("Exclusiva: lo que colorea ya no lo colorea ninguna regla de después"), tamano: 12,
                                            color: e.texto)
        raiz.children.append(exclusiva)
        raiz.children.append(pie(L("Sintaxis de ChromaTerm/Python: (?i) sin distinguir mayúsculas, \\b borde de palabra, (…) grupos.")))
        raiz.children.append(seccion(L("Colores")))
        raiz.children.append(colores)
        raiz.children.append(pie(L("Grupo 0 = todo el acierto. Los colores con nombre siguen al tema (si está activado «Con los colores del tema»).")))
        raiz.children.append(seccion(L("Vista previa (sólo esta regla)")))
        raiz.children.append(textoMuestra)
        raiz.children.append(fondoMuestra)
        raiz.children.append(cuenta)
        cancelar.content = L("Cancelar")
        guardar.content = EstiloMac.letra(L("Guardar"), tamano: 12.5, peso: 600, color: EstiloMac.pincel(e.tema.accent.readable))
        guardar.background = e.acento
        for b in [guardar, cancelar] {
            b.minWidth = 92
            b.cornerRadius = EstiloMac.radio(6)
        }
        let botones = StackPanel()
        botones.orientation = .horizontal
        botones.spacing = 8
        botones.horizontalAlignment = .right
        botones.margin = Thickness(left: 0, top: 12, right: 0, bottom: 0)
        botones.children.append(cancelar)
        botones.children.append(guardar)
        raiz.children.append(botones)
    }

    private func etiqueta(_ s: String) -> TextBlock {
        let t = EstiloMac.letra(s, tamano: 12, peso: 600, color: estilo.texto)
        t.margin = Thickness(left: 0, top: 6, right: 0, bottom: 0)
        return t
    }

    private func seccion(_ s: String) -> TextBlock {
        let t = EstiloMac.letra(s, tamano: 11, peso: 700, color: estilo.acento2)
        t.margin = Thickness(left: 0, top: 12, right: 0, bottom: 0)
        return t
    }

    private func pie(_ s: String) -> TextBlock {
        let t = EstiloMac.letra(s, tamano: 10.5, color: estilo.apagado)
        t.textWrapping = .wrap
        return t
    }

    private var estilos: [Int: HighlightStyle] { HighlightRule.styles(filas.map { ($0.grupo, $0.estilo) }) }

    /// La regla tal como está escrita (nil si la expresión no vale).
    private func borrador(nombre: String) -> HighlightRule? {
        guard HighlightRule.problem(regex: expresion.text) == nil else { return nil }
        return try? HighlightRule(description: nombre, regex: expresion.text, styles: estilos, exclusive: exclusiva.isChecked == true)
    }

    /// Lo que cambia al escribir: avisos, grupos, vista previa y si se puede guardar.
    private func actualizar() {
        let e = estilo
        let problema = HighlightRule.problem(regex: expresion.text)
        let d = borrador(nombre: nombre.text)
        let problemaDelNombre = HighlightRule.problem(description: nombre.text, taken: ocupadas)
        problemaNombre.text = problemaDelNombre ?? ""
        problemaNombre.foreground = e.mal
        problemaNombre.visibility = problemaDelNombre == nil ? .collapsed : .visible
        if let problema {
            estadoExpresion.text = "✗ " + problema
            estadoExpresion.foreground = e.mal
        } else if let d {
            estadoExpresion.text = L("✓ Válida · \(d.groupCount) grupos")
            estadoExpresion.foreground = e.bien
        }
        let grupos = d?.groupCount ?? 0
        if grupos != gruposPintados {
            gruposPintados = grupos
            construirColores()
        }
        let h = d.map { Highlighter(rules: [$0], palette: paleta) }
        MuestraResaltado.pintar(muestra, textoMuestra.text, con: h, paleta: paleta)
        cuenta.text = h.map { L("Colorea \(HighlightSample.coloredLines(textoMuestra.text, with: $0)) líneas de la muestra") } ?? ""
        cuenta.foreground = e.apagado
        guardar.isEnabled = d != nil && problemaDelNombre == nil && !filas.isEmpty
    }

    /// Una fila por grupo con color: grupo, texto, fondo, B/I/U y quitar; y «Añadir color para un grupo».
    private func construirColores() {
        let e = estilo
        colores.children.clear()
        colores.orientation = .vertical
        colores.spacing = 6
        for (i, fila) in filas.enumerated() {
            let linea = StackPanel()
            linea.orientation = .horizontal
            linea.spacing = 8
            func poner(_ hijo: FrameworkElement) {
                hijo.verticalAlignment = .center
                linea.children.append(hijo)
            }
            let elecciones = HighlightRule.groupChoices(groupCount: max(0, gruposPintados), current: fila.grupo)
            let grupo = ComboBox()
            grupo.minWidth = 90
            for g in elecciones { grupo.items.append(g.label) }
            grupo.selectedIndex = Int32(elecciones.firstIndex { $0.group == fila.grupo } ?? 0)
            AutomationProperties.setName(grupo, L("Grupo"))
            grupo.selectionChanged.addHandler { [weak self] origen, _ in
                guard let self, let c = origen as? ComboBox, elecciones.indices.contains(Int(c.selectedIndex)),
                      filas.indices.contains(i) else { return }
                filas[i].grupo = elecciones[Int(c.selectedIndex)].group
                actualizar()
            }
            poner(EstiloMac.letra(L("Grupo"), tamano: 12, color: e.texto))
            poner(grupo)
            poner(botonColor(L("Texto"), fila.estilo.foreground) { [weak self] in self?.filas[i].estilo.foreground = $0 })
            poner(botonColor(L("Fondo"), fila.estilo.background) { [weak self] in self?.filas[i].estilo.background = $0 })
            let marcas: [(String, String, WritableKeyPath<HighlightStyle, Bool>)] = [
                ("B", L("Negrita"), \.bold), ("I", L("Cursiva"), \.italic), ("U", L("Subrayado"), \.underline),
            ]
            for (letra, ayuda, ruta) in marcas {
                let casilla = CheckBox()
                casilla.content = letra
                casilla.minWidth = 0
                casilla.isChecked = fila.estilo[keyPath: ruta]
                ToolTipService.setToolTip(casilla, ayuda)
                AutomationProperties.setName(casilla, ayuda)
                casilla.checked.addHandler { [weak self] _, _ in self?.marcar(i, ruta, true) }
                casilla.unchecked.addHandler { [weak self] _, _ in self?.marcar(i, ruta, false) }
                poner(casilla)
            }
            let quitar = Button()
            e.plano(quitar)
            quitar.content = EstiloMac.icono(MuestraResaltado.glifoQuitar, tamano: 12, color: e.mal)
            ToolTipService.setToolTip(quitar, L("Quitar este color"))
            AutomationProperties.setName(quitar, L("Quitar este color"))
            quitar.click.addHandler { [weak self] _, _ in
                guard let self, filas.indices.contains(i) else { return }
                filas.remove(at: i)
                construirColores()
                actualizar()
            }
            poner(quitar)
            colores.children.append(linea)
        }
        let anadir = Button()
        anadir.content = L("Añadir color para un grupo")
        anadir.click.addHandler { [weak self] _, _ in
            guard let self else { return }
            let siguiente = HighlightRule.nextFreeGroup(used: Set(filas.map(\.grupo)), groupCount: max(0, gruposPintados))
            filas.append(Fila(grupo: siguiente, estilo: HighlightRule.newGroupStyle))
            construirColores()
            actualizar()
        }
        colores.children.append(anadir)
    }

    private func marcar(_ i: Int, _ ruta: WritableKeyPath<HighlightStyle, Bool>, _ valor: Bool) {
        guard filas.indices.contains(i) else { return }
        filas[i].estilo[keyPath: ruta] = valor
        actualizar()
    }

    /// Los colores con nombre (el que se ve con este tema y el hueco que se guarda: «rosa  f.cyan»), «Ninguno» u otro
    /// a mano (#rrggbb) con el selector de NetDeck.
    private func botonColor(_ titulo: String, _ valor: String?, _ cambiar: @escaping (String?) -> Void) -> Button {
        let e = estilo
        let color = HighlightStyle.color(valor, palette: paleta)
        let muestra = Border()
        muestra.width = 12
        muestra.height = 12
        muestra.cornerRadius = EstiloMac.radio(2)
        muestra.background = color.map { EstiloMac.pincel($0) } ?? e.transparente
        muestra.borderBrush = e.apagado
        muestra.borderThickness = Thickness(left: 1, top: 1, right: 1, bottom: 1)
        let contenido = StackPanel()
        contenido.orientation = .horizontal
        contenido.spacing = 4
        contenido.children.append(muestra)
        let corto = EstiloMac.letra(HighlightStyle.shortName(valor, palette: paleta), tamano: 11, color: e.texto)
        corto.maxWidth = 110
        corto.textTrimming = .characterEllipsis
        contenido.children.append(corto)
        let b = Button()
        b.content = contenido
        let ayuda = valor.map { "\(titulo): \(HighlightStyle.fullName($0, palette: paleta))" } ?? titulo
        ToolTipService.setToolTip(b, ayuda)
        AutomationProperties.setName(b, ayuda)
        let elegido: (String?) -> Void = { [weak self] nuevo in
            cambiar(nuevo)
            self?.construirColores()
            self?.actualizar()
        }
        let menu = MenuFlyout()
        let ninguno = MenuFlyoutItem()
        ninguno.text = L("Ninguno")
        ninguno.click.addHandler { _, _ in elegido(nil) }
        menu.items.append(ninguno)
        menu.items.append(MenuFlyoutSeparator())
        for n in HighlightStyle.colorNames {
            let item = MenuFlyoutItem()
            item.text = "\(paleta[n]?.nombre ?? n)  f.\(n)"
            item.click.addHandler { _, _ in elegido(n) }
            menu.items.append(item)
        }
        menu.items.append(MenuFlyoutSeparator())
        let otro = MenuFlyoutItem()
        otro.text = L("\(titulo): otro color (#rrggbb)")
        otro.click.addHandler { [weak self] _, _ in
            self?.onElegirColor?(color ?? RGB(128, 128, 128)) { nuevo in
                guard let nuevo else { return }
                elegido(nuevo.description)
            }
        }
        menu.items.append(otro)
        b.flyout = menu
        return b
    }
}
