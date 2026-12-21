import NetDeckCore
import WinUI

/// El panel flotante del aviso de contraseña (`PasswordNotice` del Mac): arriba a la derecha de su terminal, con la
/// propuesta de qué escribir o por qué no se ha escrito.
final class AvisoClave {
    let view = Border()
    var alElegir: ((CredentialRef, PasswordAutomation.Offer) -> Void)?
    var alCerrar: (() -> Void)?
    private var botones: [BotonNeon] = []
    private var pintado = ""

    init() {
        view.visibility = .collapsed
        view.horizontalAlignment = .right
        view.verticalAlignment = .top
        view.margin = Thickness(left: 12, top: 12, right: 12, bottom: 12)
        view.maxWidth = 360
        view.padding = Thickness(left: 12, top: 12, right: 12, bottom: 12)
        view.cornerRadius = EstiloMac.radio(10)
        view.borderThickness = Thickness(left: 1, top: 1, right: 1, bottom: 1)
    }

    /// Sin aviso, o con una propuesta que ya no vale, no se ve.
    func pintar(_ estilo: EstiloMac, aviso: PasswordAutomation.Event?, oferta: PasswordAutomation.Offer?) {
        var propuesta: PasswordAutomation.Offer?
        if case .suggested = aviso { propuesta = oferta }
        let texto = aviso?.noticeText ?? ""
        guard !texto.isEmpty || propuesta != nil else {
            view.visibility = .collapsed
            pintado = ""
            return
        }
        view.visibility = .visible
        // (se llama a menudo: sólo se rehace si cambia, que rehacerlo bajo el ratón parpadea)
        let firma = "\(estilo.tema.name)|\(texto)|\(propuesta?.id.uuidString ?? "")"
        guard firma != pintado else { return }
        pintado = firma
        botones = []
        view.background = estilo.panel
        view.borderBrush = EstiloMac.pincel(estilo.tema.warning, alfa: 0.5)

        let fila = Grid()
        fila.columnSpacing = 10
        for tipo in [GridUnitType.auto, .star, .auto] {
            let c = ColumnDefinition()
            c.width = GridLength(value: 1, gridUnitType: tipo)
            fila.columnDefinitions.append(c)
        }
        let llave = EstiloMac.icono(Glifo.llave, tamano: 14, color: estilo.aviso)
        llave.verticalAlignment = .top
        fila.children.append(llave)

        let cuerpo = StackPanel()
        cuerpo.spacing = 10
        if let propuesta {
            let titulo = EstiloMac.letra(L("Contraseña para \(propuesta.target.host)"), tamano: 12, peso: 700, color: estilo.texto)
            titulo.textWrapping = .wrap
            cuerpo.children.append(titulo)
            for ref in propuesta.refs {
                let b = BotonNeon(L("Escribir «\(ref.account)»"), glifo: Glifo.llave, tinte: estilo.tema.good, estilo: estilo,
                                  id: "AvisoClave_Escribir") { [weak self] in self?.alElegir?(ref, propuesta) }
                b.vista.horizontalAlignment = .left
                botones.append(b)
                cuerpo.children.append(b.vista)
            }
        } else {
            let t = EstiloMac.letra(texto, tamano: 12, color: estilo.texto)
            t.textWrapping = .wrap
            cuerpo.children.append(t)
        }
        Grid.setColumn(cuerpo, 1)
        fila.children.append(cuerpo)

        let cerrar = Button()
        cerrar.content = EstiloMac.icono(Glifo.cerrar, tamano: 10, color: estilo.apagado)
        cerrar.width = 24
        cerrar.height = 24
        cerrar.padding = Thickness()
        cerrar.background = estilo.transparente
        cerrar.borderThickness = Thickness()
        cerrar.verticalAlignment = .top
        cerrar.allowFocusOnInteraction = false
        EstiloMac.conservarColores(cerrar, encima: estilo.panel(alfa: 0.6), pulsado: estilo.acento(alfa: 0.4))
        AutomationProperties.setAutomationId(cerrar, "AvisoClave_Cerrar")
        AutomationProperties.setName(cerrar, L("Cerrar"))
        ToolTipService.setToolTip(cerrar, L("Cerrar"))
        cerrar.click.addHandler { [weak self] _, _ in self?.alCerrar?() }
        Grid.setColumn(cerrar, 2)
        fila.children.append(cerrar)
        view.child = fila
    }
}
