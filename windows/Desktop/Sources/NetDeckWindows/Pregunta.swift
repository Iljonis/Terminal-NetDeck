import NetDeckCore
import struct UWP.Color
import WinUI

extension EditorAsk {
    /// Lo que preguntan los editores comunes (`ListDraft`, `ButtonDraft`), con el aviso de la app.
    static func pregunta(_ id: String) -> EditorAsk {
        EditorAsk { q in
            let r = await Pregunta.principal.run(q.title, q.message, botones: q.buttons, destructivo: q.destructive,
                                                 campo: q.field.map { (indicacion: "", valor: $0) }, id: id)
            return (r.boton, r.texto)
        }
    }
}

/// `ThemedAlert` del Mac: una tarjeta encima de la ventana, que se queda con el teclado hasta que se contesta. Intro y Esc
/// pulsan lo que dice `AlertKeys` (nunca el destructivo). Cada ventana lleva la suya. // no verificado en Windows
final class Pregunta {
    typealias Respuesta = (boton: Int, texto: String)

    /// La de la ventana principal: la que usan los paneles (`ThemedAlert.run` sin `over`).
    static let principal = Pregunta()

    var abierta: Bool { contestar != nil }
    /// Contestada y sin otra detrás: el teclado vuelve a donde estaba.
    var alCerrar: (() -> Void)?

    private let view = Grid()
    private let tarjeta = Border()
    private let filo = Border()
    private let interior = ScrollViewer()
    private let form = StackPanel()
    private let caja = TextBox()
    private var botones: [BotonNeon] = []
    private var teclas: (enter: Int?, escape: Int?) = (nil, nil)
    private var sinContestar = 0
    private var contestar: ((Respuesta) -> Void)?
    private var enCola: [CheckedContinuation<Void, Never>] = []
    private var foco: RetenFoco?

    init() {
        view.background = SolidColorBrush(Color(a: 90, r: 0, g: 0, b: 0))
        view.visibility = .collapsed
        interior.verticalScrollBarVisibility = .auto
        interior.horizontalScrollBarVisibility = .disabled
        interior.isTabStop = true
        interior.useSystemFocusVisuals = false
        interior.content = form
        form.spacing = 12
        form.margin = Thickness(left: 18, top: 26, right: 18, bottom: 18)
        caja.fontSize = 12.5
        caja.minHeight = 0
        caja.height = 28
        caja.padding = Thickness(left: 8, top: 4, right: 8, bottom: 4)
        filo.height = 2
        filo.verticalAlignment = .top
        filo.isHitTestVisible = false
        let capas = Grid()
        capas.children.append(interior)
        capas.children.append(filo)
        tarjeta.child = capas
        tarjeta.borderThickness = Thickness(left: 1, top: 1, right: 1, bottom: 1)
        tarjeta.cornerRadius = EstiloMac.radio(12)
        tarjeta.verticalAlignment = .center
        view.children.append(tarjeta)
        // (un poco por encima del centro, como en el Mac)
        view.sizeChanged.addHandler { [weak self] _, _ in
            guard let self else { return }
            tarjeta.margin = Thickness(left: 20, top: 20, right: 20, bottom: max(20, view.actualHeight / 3))
        }
        view.previewKeyDown.addHandler { [weak self] _, args in
            guard let self, let args, args.key == .escape else { return }
            args.handled = true
            if let i = teclas.escape { cerrar(i) }
        }
        // (en un botón, Intro lo pulsa el propio botón: aquí sólo llega si el teclado está en el aviso o en su campo)
        view.keyDown.addHandler { [weak self] _, args in
            guard let self, let args, args.key == .enter else { return }
            args.handled = true
            if let i = teclas.enter { cerrar(i) }
        }
    }

    /// La pone sobre `ventana` (su rejilla, de `filas`), encima de todo.
    func montar(en ventana: Grid, filas: Int) {
        Grid.setRowSpan(view, Int32(filas))
        ventana.children.append(view)
        foco = RetenFoco(view, en: ventana, mientras: { [weak self] in self?.abierta == true },
                         enfocar: { [weak self] in self?.enfocar() ?? true })
    }

    /// Espera a que se conteste. `botones`: el primero es el de aceptar, a la derecha del todo. `id`: el de sus controles.
    @MainActor @discardableResult
    func run(_ titulo: String, _ mensaje: String = "", botones: [String], destructivo: Int? = nil,
             campo: (indicacion: String, valor: String)? = nil, id: String) async -> Respuesta {
        while abierta { await withCheckedContinuation { enCola.append($0) } }          // (de una en una)
        return await withCheckedContinuation { seguir in
            contestar = { seguir.resume(returning: $0) }
            pintar(titulo, mensaje, botones, destructivo, campo, id)
        }
    }

    /// Sí o no: true si se pulsa `ok`.
    @MainActor
    func confirmar(_ titulo: String, _ mensaje: String = "", ok: String, destructivo: Bool = false, id: String) async -> Bool {
        await run(titulo, mensaje, botones: [ok, L("Cancelar")], destructivo: destructivo ? 0 : nil, id: id).boton == 0
    }

    /// «Lo elegido tiene cambios sin guardar»: guardar, descartar o quedarse. true: se puede seguir.
    @MainActor
    func dejar(_ titulo: String, id: String, guardar: () -> Bool) async -> Bool {
        switch await run(titulo, botones: [L("Guardar"), L("Descartar"), L("Cancelar")], id: id).boton {
        case 0: guardar()
        case 1: true
        default: false
        }
    }

    /// Un texto, o nil si se cancela (`SessionEditor.ask` del Mac).
    @MainActor
    func pedir(_ titulo: String, valor: String, id: String) async -> String? {
        let r = await run(titulo, botones: [L("Aceptar"), L("Cancelar")], campo: ("", valor), id: id)
        return r.boton == 0 ? r.texto : nil
    }

    /// La que esté abierta se cierra sin contestar (la ventana se va o pregunta si se cierra).
    func abandonar() { if abierta { cerrar(sinContestar) } }

    private func cerrar(_ boton: Int) {
        guard let seguir = contestar else { return }
        contestar = nil
        view.visibility = .collapsed
        seguir((boton, caja.text))
        let otras = enCola
        enCola = []
        otras.forEach { $0.resume() }
        if otras.isEmpty { alCerrar?() }
    }

    private func enfocar() -> Bool {
        guard caja.visibility == .visible else { return (try? interior.focus(.programmatic)) == true }
        guard (try? caja.focus(.programmatic)) == true else { return false }
        try? caja.selectAll()
        return true
    }

    private func pintar(_ titulo: String, _ mensaje: String, _ textos: [String], _ destructivo: Int?,
                        _ campo: (indicacion: String, valor: String)?, _ id: String) {
        let e = EstiloMac.actual
        teclas = AlertKeys.shortcuts(buttons: textos.count, destructive: destructivo)
        sinContestar = AlertKeys.closed(buttons: textos.count, destructive: destructivo)

        let icono = EstiloMac.icono(destructivo == nil ? Glifo.terminal : Glifo.aviso, tamano: 22,
                                    color: destructivo == nil ? e.acento : e.aviso)
        icono.verticalAlignment = .top
        let letras = StackPanel()
        letras.spacing = 6
        let rotulo = EstiloMac.letra(titulo, tamano: 14, peso: 700, color: e.texto)
        rotulo.textWrapping = .wrap
        letras.children.append(rotulo)
        if !mensaje.isEmpty { letras.children.append(e.parrafo(mensaje, apagado: true)) }
        let cabecera = PiezasExplorador.enFila([(.auto, [icono]), (.star, [letras])])
        cabecera.columnSpacing = 12

        caja.visibility = campo == nil ? .collapsed : .visible
        caja.text = campo?.valor ?? ""
        caja.placeholderText = campo?.indicacion ?? ""
        caja.cornerRadius = EstiloMac.radio(e.tema.cornerRadius ?? 5)
        e.vestirCampo(caja, fondo: e.fondo, borde: 0.3)
        AutomationProperties.setAutomationId(caja, id + "_Texto")
        AutomationProperties.setName(caja, campo.map { $0.indicacion.isEmpty ? titulo : $0.indicacion } ?? titulo)

        botones = textos.enumerated().map { i, texto in
            let intro = i == teclas.enter
            let b = BotonNeon(texto, glifo: i == destructivo ? Glifo.aviso : (intro ? Glifo.hecho : Glifo.cerrar),
                              tinte: i == destructivo ? e.tema.bad : (intro ? e.tema.accent : e.tema.dim), estilo: e,
                              id: id + (i == 0 ? "_Enviar" : (i == textos.count - 1 ? "_Cancelar" : "_Extra")),
                              accion: { [weak self] in self?.cerrar(i) })
            b.activo = intro
            return b
        }
        let pie = e.enLinea(botones.reversed().map(\.vista))
        pie.horizontalAlignment = .right

        form.children.clear()
        for v in [cabecera as FrameworkElement, caja, pie] { form.children.append(v) }
        filo.background = e.acento(alfa: e.tema.style == .neon ? 0.8 : 0.4)
        tarjeta.background = e.barra
        tarjeta.borderBrush = e.acento(alfa: 0.5)
        tarjeta.width = 420
        view.visibility = .visible
        try? view.updateLayout()
        // (tres botones con textos largos: la tarjeta crece antes que cortarlos)
        let ancho = botones.reduce(-8) { $0 + $1.vista.actualWidth + 8 }
        if ancho > 382 { tarjeta.width = ancho + 38 }
        foco?.pedir()
    }
}
