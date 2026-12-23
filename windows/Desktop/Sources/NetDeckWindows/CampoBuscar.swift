import NetDeckCore
import WinUI

/// `SearchField` del Mac: la lupa, el campo de 30 de alto y, con el foco, el borde y el halo en acento.
/// // no verificado en Windows
final class CampoBuscar {
    let caja = TextBox()
    var view: Grid { halo.vista }
    private let lupa = EstiloMac.icono(Glifo.buscar, tamano: 12)
    private lazy var halo = Halo(envolviendo: caja)
    private var estilo = EstiloMac.actual
    private var conFoco = false

    init(_ indicacion: String, id: String) {
        caja.placeholderText = indicacion
        caja.fontSize = 12
        caja.minHeight = 0
        caja.height = 30
        caja.padding = Thickness(left: 28, top: 6, right: 6, bottom: 5)
        caja.cornerRadius = EstiloMac.radio(7)
        AutomationProperties.setAutomationId(caja, id)
        AutomationProperties.setName(caja, indicacion)
        lupa.margin = Thickness(left: 9, top: 0, right: 0, bottom: 0)
        lupa.horizontalAlignment = .left
        lupa.isHitTestVisible = false
        halo.vista.children.append(lupa)
        caja.gotFocus.addHandler { [weak self] _, _ in self?.enfocar(true) }
        caja.lostFocus.addHandler { [weak self] _, _ in self?.enfocar(false) }
    }

    func vestir(_ e: EstiloMac) {
        estilo = e
        e.vestirCampo(caja, fondo: e.panel(alfa: 0.6), borde: 0.15)
        enfocar(conFoco)
    }

    private func enfocar(_ si: Bool) {
        conFoco = si
        lupa.foreground = si ? estilo.acento : estilo.apagado
        estilo.halo(para: halo, color: estilo.acento.color, opacidad: 0.35, radio: 5, esquinas: 7, encendido: si)
    }
}
