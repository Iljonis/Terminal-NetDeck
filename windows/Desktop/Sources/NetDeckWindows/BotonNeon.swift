import NetDeckCore
import WinUI

/// El `NeonButton` del Mac: icono y título, borde del color y, con un tema que brilla, halo al pasar el ratón o activo.
/// Quien lo pinta lo tiene que guardar: sus manejadores lo miran como `weak`.
final class BotonNeon {
    let boton = Button()
    private let halo: Halo
    private let estilo: EstiloMac
    private let tinte: RGB
    private let glifo: String
    private(set) var titulo: String
    private var encima = false
    var activo = false { didSet { if activo != oldValue { pintar() } } }
    var encendido = true { didSet { boton.isEnabled = encendido; halo.vista.opacity = encendido ? 1 : 0.45 } }
    /// Su halo lo lleva él: `BrilloControles` no se lo pone otra vez.
    static let marca = "NetDeck.neon"
    var vista: Grid { halo.vista }

    init(_ titulo: String, glifo: String, tinte: RGB, estilo: EstiloMac, id: String, accion: (() -> Void)? = nil) {
        (self.titulo, self.glifo, self.tinte, self.estilo) = (titulo, glifo, tinte, estilo)
        halo = Halo(envolviendo: boton)
        boton.height = estilo.tema.style == .glass ? 28 : 26
        let relleno = estilo.tema.style == .glass ? 12.0 : 10
        boton.name = Self.marca
        boton.padding = Thickness(left: relleno, top: 0, right: relleno, bottom: 0)
        boton.borderThickness = Thickness(left: 1, top: 1, right: 1, bottom: 1)
        boton.cornerRadius = EstiloMac.radio(radio)
        // (el teclado se queda donde estaba, como los `.focusable(false)` del Mac)
        boton.allowFocusOnInteraction = false
        AutomationProperties.setAutomationId(boton, id)
        if let accion { boton.click.addHandler { _, _ in accion() } }
        boton.pointerEntered.addHandler { [weak self] _, _ in self?.encima = true; self?.pintar() }
        boton.pointerExited.addHandler { [weak self] _, _ in self?.encima = false; self?.pintar() }
        pintar()
    }

    func rotular(_ nuevo: String) {
        titulo = nuevo
        pintar()
    }

    private var radio: Double { estilo.tema.style == .glass ? 14 : (estilo.tema.style == .fluent ? 4 : 6) }

    private func pintar() {
        let e = estilo, neon = e.tema.style == .neon
        let color = EstiloMac.pincel(tinte)
        let letra = activo ? EstiloMac.pincel(tinte.readable) : (encima && neon ? color : e.texto)
        // (el texto, en una columna `star`: si el botón se queda sin sitio acaba en «…», como el `NeonLabel` del Mac)
        let fila = PiezasExplorador.enFila([(.auto, [EstiloMac.icono(glifo, tamano: 11, color: letra)]),
                                            (.star, [EstiloMac.letra(titulo, tamano: 11.5, peso: 600, color: letra)])])
        fila.columnSpacing = 6                  // (y no un margen: con él, WinUI redondea y al 250 % quitaba letras con sitio de sobra)
        boton.content = fila
        let fondo = activo ? color : e.panel(alfa: neon ? 0.55 : 0.75)
        boton.background = fondo
        let borde = neon ? EstiloMac.pincel(tinte, alfa: encima || activo ? 0.95 : 0.3) : e.linea
        boton.borderBrush = borde
        EstiloMac.conservarColores(boton, encima: activo ? color : e.panel(alfa: e.tema.style == .fluent ? 1 : 0.9), pulsado: e.acento(alfa: 0.3), borde: borde)
        AutomationProperties.setName(boton, titulo)
        e.halo(para: halo, color: color.color, opacidad: 0.55, radio: 6, esquinas: radio, encendido: encima || activo)
    }
}
