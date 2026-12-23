import NetDeckCore
import WinUI

/// «Calcular / ver MD5» (`MD5Panel` del Mac): una tarjeta encima del explorador con el MD5 de un archivo, para copiarlo o
/// compararlo con uno conocido (el de la web del fabricante, el de `verify /md5` en el equipo…). Leerlo y comparar es de
/// `RemoteBrowser` y `MD5Check` (núcleo). // no verificado en Windows
@MainActor
final class PanelMD5 {
    /// El fondo en sombra con la tarjeta en medio (un clic fuera la cierra).
    let view = Border()
    private let browser: RemoteBrowser
    private var pintado: (check: MD5Check, estado: MD5Check.State)?
    private lazy var pintor = Pintor { [weak self] in self?.pintar() }
    // (los de la tarjeta que hay en pantalla)
    private var leido: TextBlock?
    private var progreso: PiezasExplorador.Progreso?
    private var conocido: TextBox?
    private var sello: Border?
    private var veredicto: TextBlock?
    private var botones: [BotonNeon] = []

    init(_ browser: RemoteBrowser) {
        self.browser = browser
        view.visibility = .collapsed
        view.background = EstiloMac.pincel(RGB.black, alfa: 0.35)
        AutomationProperties.setAutomationId(view, "SFTP_MD5")
        view.tapped.addHandler { [weak self] _, args in
            args?.handled = true
            self?.browser.closeMD5()
        }
        view.keyDown.addHandler { [weak self] _, args in
            guard let args, args.key == .escape else { return }
            args.handled = true
            self?.browser.closeMD5()
        }
    }

    func aplicarEstilo() {
        pintado = nil
        pintor.ya()
    }

    /// La tarjeta se hace de nuevo sólo si cambia de archivo o de estado: ni lo leído ni lo que se pega la tocan.
    private func pintar() {
        view.visibility = browser.md5 == nil ? .collapsed : .visible
        guard let check = browser.md5 else {
            (pintado, view.child) = (nil, nil)
            return
        }
        if pintado?.check !== check || pintado?.estado != check.state {
            pintado = (check, check.state)
            montar(check)
        }
        let e = EstiloMac.actual
        leido?.text = L("Leyendo del servidor… \(RemoteListing.size(check.read))")
        progreso?.pintar(check.fraction ?? 0, e.acento)
        pintarVeredicto(check, e)
    }

    private func montar(_ check: MD5Check) {
        let e = EstiloMac.actual
        (leido, progreso, conocido, sello, veredicto, botones) = (nil, nil, nil, nil, nil, [])
        let titulo = EstiloMac.letra(L("MD5 de «\(check.entry.name)»"), tamano: 14, peso: 700, color: e.texto)
        let detalle = EstiloMac.letra(browser.shown(check.entry.path) + (check.entry.size.map { " · " + RemoteListing.size($0) } ?? ""), tamano: 11, color: e.apagado)
        var piezas: [FrameworkElement] = []
        switch check.state {
        case .computing:
            let t = EstiloMac.letra("", tamano: 11.5, color: e.apagado), barra = PiezasExplorador.Progreso()
            (leido, progreso) = (t, barra)
            piezas.append(pila([t, barra.vista]))
        case .done(let hash):
            piezas += [filaHash(hash, e), comparar(check, e)]
        case .failed(let motivo):
            let t = e.parrafo("✗ \(motivo)", tamano: 11.5)
            t.foreground = e.mal
            piezas.append(t)
        }
        let cerrar = BotonNeon(check.hash == nil ? L("Cancelar") : L("Cerrar"), glifo: Glifo.cerrar, tinte: e.tema.accent, estilo: e,
                               id: "SFTP_MD5_Cerrar") { [weak self] in self?.browser.closeMD5() }
        cerrar.vista.horizontalAlignment = .right
        botones.append(cerrar)
        piezas.append(cerrar.vista)
        let tarjeta = PiezasExplorador.tarjeta(Glifo.md5, color: e.acento, titulo: titulo, detalle: detalle, piezas, ancho: 480)
        tarjeta.margin = Thickness(left: 12, top: 12, right: 12, bottom: 12)
        tarjeta.tapped.addHandler { _, args in args?.handled = true }        // (un clic dentro no la cierra)
        view.child = tarjeta
        _ = try? (conocido ?? cerrar.boton as Control).focus(.programmatic)
    }

    private func pila(_ piezas: [FrameworkElement]) -> StackPanel {
        let s = StackPanel()
        s.spacing = 6
        for pieza in piezas { s.children.append(pieza) }
        return s
    }

    private func filaHash(_ hash: String, _ e: EstiloMac) -> FrameworkElement {
        let texto = e.parrafo(hash, tamano: 14)            // (entero y se puede seleccionar)
        texto.fontFamily = EstiloMac.fuenteMono
        texto.isTextSelectionEnabled = true
        texto.verticalAlignment = .center
        AutomationProperties.setAutomationId(texto, "SFTP_MD5_Hash")
        let caja = Border()
        caja.child = texto
        caja.padding = Thickness(left: 8, top: 0, right: 8, bottom: 0)
        caja.minHeight = 30
        caja.horizontalAlignment = .left
        caja.background = EstiloMac.pincel(e.tema.background.opaque)
        caja.cornerRadius = EstiloMac.radio(e.esquinas(5))
        // (dos botones, uno a la vista: el icono de un `BotonNeon` no cambia)
        let copiado = BotonNeon(L("Copiado"), glifo: Glifo.hecho, tinte: e.tema.accent, estilo: e, id: "SFTP_MD5_Copiado") {
            _ = VistaTerminal.escribirPortapapeles(hash)
        }
        copiado.activo = true
        copiado.vista.visibility = .collapsed
        let hecho = copiado.vista
        let copiar = BotonNeon(L("Copiar MD5"), glifo: Glifo.copiar, tinte: e.tema.accent, estilo: e, id: "SFTP_MD5_Copiar")
        let vista = copiar.vista
        copiar.boton.click.addHandler { [weak vista] _, _ in
            _ = VistaTerminal.escribirPortapapeles(hash)
            vista?.visibility = .collapsed
            hecho.visibility = .visible
        }
        botones += [copiar, copiado]
        for boton in [copiar, copiado] {
            boton.vista.margin = Thickness(left: 8, top: 0, right: 0, bottom: 0)
            boton.vista.verticalAlignment = .center
        }
        return PiezasExplorador.enFila([(.star, [caja]), (.auto, [copiar.vista, copiado.vista])])
    }

    private func comparar(_ check: MD5Check, _ e: EstiloMac) -> FrameworkElement {
        let titulo = EstiloMac.letra(L("Comparar con MD5 conocido"), tamano: 11.5, peso: 700, color: e.texto)
        let caja = e.campo(check.expected, indicacion: L("Pega el MD5 (o la línea de md5sum / verify /md5)"), id: "SFTP_MD5_Conocido") { [weak check] in
            if check?.expected != $0 { check?.expected = $0 }
        }
        caja.fontFamily = EstiloMac.fuenteMono
        caja.fontSize = 13
        caja.height = 30
        caja.padding = Thickness(left: 8, top: 5, right: 8, bottom: 4)
        AutomationProperties.setName(caja, L("Comparar con MD5 conocido"))
        let hueco = Border()
        let t = e.parrafo("", tamano: 11.5)
        AutomationProperties.setAutomationId(t, "SFTP_MD5_Veredicto")
        (conocido, sello, veredicto) = (caja, hueco, t)
        return pila([titulo, PiezasExplorador.enFila([(.star, [caja]), (.auto, [hueco])]), t])
    }

    private func pintarVeredicto(_ check: MD5Check, _ e: EstiloMac) {
        guard let conocido, let sello, let veredicto else { return }
        let vale = check.matches
        let color = vale.map { $0 ? e.tema.good : e.tema.bad } ?? e.tema.accent
        let borde = vale == nil ? 1.0 : 2
        e.vestirCampo(conocido, fondo: EstiloMac.pincel(e.tema.background.opaque), borde: 0.3)
        conocido.borderThickness = Thickness(left: borde, top: borde, right: borde, bottom: borde)
        if vale != nil {
            let pincel = EstiloMac.pincel(color, alfa: 0.9)
            conocido.borderBrush = pincel
            for estado in ["PointerOver", "Focused"] { _ = conocido.resources?.insert("TextControlBorderBrush" + estado, pincel) }
        }
        sello.child = vale.map { EstiloMac.icono($0 ? Glifo.completo : Glifo.error, tamano: 20, color: EstiloMac.pincel(color)) }
        sello.margin = Thickness(left: vale == nil ? 0 : 8, top: 0, right: 0, bottom: 0)
        veredicto.fontWeight.weight = vale == nil ? 400 : 700
        veredicto.foreground = vale == nil ? e.apagado : EstiloMac.pincel(color)
        veredicto.text = switch vale {
        case true?: L("✓ Coincide: el archivo es idéntico")
        case false?: L("✗ No coincide: el archivo no es el esperado")
        case nil: check.expected.isEmpty ? L("Pega un MD5 para comprobar el archivo")
            : L("No hay un MD5 (32 caracteres hexadecimales) en lo pegado")
        }
    }
}
