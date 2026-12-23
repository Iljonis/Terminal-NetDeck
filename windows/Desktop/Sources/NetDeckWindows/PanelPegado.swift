import Foundation
import NetDeckCore
import struct UWP.FontWeight
import WinUI

/// Las dos hojas del pegado del Mac, en la misma tarjeta: revisar antes de pegar (`PasteReviewSheet`) y el pegado seguro,
/// línea a línea (`PasteSheet`). Lo que hacen es de `TabAutomation`. // no verificado en Windows
final class PanelPegado {
    let view = ScrollViewer()
    var alPegar: ((PendingPaste) -> Void)?
    /// El texto, si se confirman las peligrosas y si va a todas las pestañas.
    var alEnviar: ((String, Bool, Bool) -> Void)?
    var alCerrar: (() -> Void)?

    private let form = StackPanel()
    private let caja = TextBox()
    private let confirmo = CheckBox()
    private let aTodas = CheckBox()
    private var enviar = Button()
    private var botones: [BotonNeon] = []
    /// Lo que hace Intro (nada con órdenes peligrosas ni al editar: ahí es un salto de línea).
    private var intro: (() -> Void)?

    init() {
        form.spacing = 10
        form.margin = Thickness(left: 8, top: 8, right: 8, bottom: 8)
        view.content = form
        view.verticalScrollBarVisibility = .auto
        view.horizontalScrollBarVisibility = .disabled
        view.visibility = .collapsed
        view.keyDown.addHandler { [weak self] _, args in
            guard let self, let args, args.key == .enter, let intro else { return }
            args.handled = true
            intro()
        }
        caja.acceptsReturn = true
        caja.fontFamily = EstiloMac.fuenteMono
        caja.fontSize = 13
        caja.height = 220
        caja.textChanged.addHandler { [weak self] _, _ in self?.contar() }
        AutomationProperties.setAutomationId(caja, "PegarSeguro_Editar")
        AutomationProperties.setName(caja, L("Texto que se va a pegar"))
        confirmo.click.addHandler { [weak self] _, _ in self?.contar() }
        AutomationProperties.setAutomationId(confirmo, "PegarSeguro_Confirmo")
        AutomationProperties.setAutomationId(aTodas, "PegarSeguro_Todas")
    }

    // MARK: - revisar antes de pegar

    func revisar(_ p: PendingPaste) {
        let e = EstiloMac.actual, peligrosas = p.review.dangerous.count
        let titulo = EstiloMac.letra(p.review.count == 1 ? L("¿Pegar 1 línea?") : L("¿Pegar \(String(p.review.count)) líneas?"),
                                     tamano: 14, peso: 700, color: e.texto)
        let destino = EstiloMac.letra(p.tabs > 1 ? L("En \(String(p.tabs)) pestañas a la vez (MultiExec)") : L("En «\(p.tabTitle)»"),
                                      tamano: 12, color: p.tabs > 1 ? e.aviso : e.apagado)
        destino.horizontalAlignment = .right
        let cabecera = PiezasExplorador.enFila([
            (.auto, [EstiloMac.icono(peligrosas == 0 ? Glifo.pegar : Glifo.aviso, color: peligrosas == 0 ? e.acento : e.aviso)]),
            (.auto, [titulo]), (.star, [destino]),
        ])
        cabecera.columnSpacing = 8
        var filas: [FrameworkElement] = [cabecera, texto(p.review, e)]
        func aviso(_ s: String) {
            let t = e.parrafo(s)
            t.fontWeight = FontWeight(weight: 700)
            t.foreground = e.aviso
            filas.append(t)
        }
        if peligrosas > 0 { aviso(L("⚠ Lleva \(String(peligrosas)) orden(es) peligrosa(s): revísalas antes de pegar")) }
        if p.moved { aviso(L("⚠ Ahora va a \(String(p.tabs)) pestaña(s): no se ha pegado. Revísalo y vuelve a pulsar «Pegar».")) }
        filas.append(e.parrafo(L("Se pega entero y de golpe, como siempre. «Pegado seguro…» lo envía línea a línea esperando al equipo."),
                               tamano: 11, apagado: true))

        let pegar = { [weak self] in _ = self?.alPegar?(p) }
        intro = peligrosas == 0 ? pegar : nil
        let seguro = BotonNeon(L("Pegado seguro…"), glifo: Glifo.lista, tinte: e.tema.dim, estilo: e, id: "PegarSeguro_Extra") { [weak self] in
            self?.seguro(p.text, aTodas: p.tabs > 1)
        }
        ToolTipService.setToolTip(seguro.boton, L("Una a una, esperando al equipo. Se para si da error, si pagina o con Esc."))
        let cancelar = BotonNeon(L("Cancelar"), glifo: Glifo.cerrar, tinte: e.tema.dim, estilo: e, id: "PegarSeguro_Cancelar") { [weak self] in
            self?.alCerrar?()
        }
        let aceptar = BotonNeon(L("Pegar"), glifo: peligrosas > 0 ? Glifo.aviso : Glifo.hecho,
                                tinte: peligrosas > 0 ? e.tema.bad : e.tema.accent, estilo: e, id: "PegarSeguro_Enviar", accion: pegar)
        aceptar.activo = peligrosas == 0
        botones = [seguro, cancelar, aceptar]
        filas.append(e.pie([seguro.vista], [cancelar.vista, aceptar.vista]))
        poner(filas, ancho: 604)
    }

    /// El texto, de sólo lectura y con sus líneas enteras; las peligrosas, en el color de aviso y con ⚠ en una columna
    /// aparte, que ni se copia ni se mueve al desplazarse a los lados (`PastedText` del Mac).
    private func texto(_ r: PasteReview, _ e: EstiloMac) -> Border {
        func bloque(_ s: String, _ letra: FontFamily, _ color: SolidColorBrush) -> TextBlock {
            let t = TextBlock()
            t.text = s
            t.fontFamily = letra
            t.fontSize = 12
            t.foreground = color
            t.lineHeight = 15
            t.lineStackingStrategy = .blockLineHeight
            t.margin = Thickness(left: 2, top: 4, right: 2, bottom: 4)
            return t
        }
        // (los caracteres de control, a la vista: «ls␈␈reboot» no es lo que parece)
        let filas = r.rows.map(PasteRules.visible), peligrosas = Set(r.dangerous)
        let contenido = bloque(filas.joined(separator: "\n"), EstiloMac.fuenteMono, e.texto)
        contenido.isTextSelectionEnabled = true
        AutomationProperties.setAutomationId(contenido, "PegarSeguro_Texto")
        if !peligrosas.isEmpty {
            let resaltado = TextHighlighter()
            resaltado.foreground = e.aviso
            resaltado.background = e.transparente
            var inicio = 0
            for (i, fila) in filas.enumerated() {
                let largo = fila.utf16.count
                if peligrosas.contains(i) { resaltado.ranges.append(TextRange(startIndex: Int32(inicio), length: Int32(largo))) }
                inicio += largo + 1
            }
            contenido.textHighlighters.append(resaltado)
            let cuales = r.dangerous.map { String($0 + 1) }.joined(separator: ", ")
            AutomationProperties.setHelpText(contenido, L("Órdenes peligrosas en las líneas \(cuales)"))
        }
        let avisos = ScrollViewer()
        avisos.content = bloque(filas.indices.map { peligrosas.contains($0) ? Glifo.aviso : "" }.joined(separator: "\n"),
                                EstiloMac.fuenteIconos, e.aviso)
        avisos.width = 18
        avisos.verticalScrollBarVisibility = .hidden
        avisos.isHitTestVisible = false
        avisos.isTabStop = false
        let lineas = ScrollViewer()
        lineas.content = contenido
        lineas.verticalScrollBarVisibility = .auto
        lineas.horizontalScrollBarVisibility = .auto
        AutomationProperties.setName(lineas, L("Texto que se va a pegar"))
        lineas.viewChanged.addHandler { origen, _ in
            guard let origen = origen as? ScrollViewer else { return }
            _ = try? avisos.changeView(nil, origen.verticalOffset, nil, true)
        }
        let caja = Border()
        caja.child = PiezasExplorador.enFila([(.auto, [avisos]), (.star, [lineas])])
        caja.height = min(360, max(120, Double(filas.count) * 15 + 16))
        caja.background = e.fondo
        caja.borderBrush = e.acento(alfa: 0.3)
        caja.borderThickness = Thickness(left: 1, top: 1, right: 1, bottom: 1)
        caja.cornerRadius = EstiloMac.radio(6)
        return caja
    }

    // MARK: - pegado seguro

    func seguro(_ texto: String, aTodas todas: Bool) {
        let e = EstiloMac.actual
        intro = nil
        e.vestirCampo(caja, fondo: e.fondo, borde: 0.3)
        confirmo.isChecked = false
        confirmo.foreground = e.mal
        aTodas.isChecked = todas
        aTodas.content = e.parrafo(L("A todas las pestañas (MultiExec)"))
        let cancelar = e.boton(L("Cancelar"), id: "PegarSeguro_Cancelar") { [weak self] in self?.alCerrar?() }
        enviar = e.boton("", id: "PegarSeguro_Enviar") { [weak self] in
            guard let self else { return }
            alEnviar?(caja.text, confirmo.isChecked == true, aTodas.isChecked == true)
        }
        caja.text = texto
        contar()
        poner([e.parrafo(L("Una a una, esperando al equipo. Se para si da error, si pagina o con Esc."), apagado: true),
               caja, confirmo, aTodas, e.pie([], [cancelar, enviar])], ancho: 544)
    }

    /// Cuántas líneas van y, si hay peligrosas, cuáles: sin confirmarlas no se envía.
    private func contar() {
        let e = EstiloMac.actual, n = PasteRules.lines(of: caja.text).count, peligrosas = PasteRules.dangerousLines(in: caja.text)
        confirmo.visibility = peligrosas.isEmpty ? .collapsed : .visible
        let pregunta = e.parrafo(L("Confirmo \(peligrosas.count) peligrosa(s): \(peligrosas.prefix(3).joined(separator: " · "))"))
        pregunta.foreground = e.mal
        confirmo.content = pregunta
        e.rotular(enviar, L("Enviar \(n) líneas"))
        enviar.isEnabled = n > 0 && (peligrosas.isEmpty || confirmo.isChecked == true)
    }

    private func poner(_ filas: [FrameworkElement], ancho: Double) {
        form.children.clear()
        filas.forEach(form.children.append)
        form.width = ancho
    }
}
