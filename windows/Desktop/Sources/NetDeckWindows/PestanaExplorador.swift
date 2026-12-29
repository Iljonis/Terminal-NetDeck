import Foundation
import NetDeckCore
import WinUI

/// «Vista gráfica / Consola» (`RemoteModeSwitch` del Mac): arriba del explorador y de la consola sftp de la pestaña. FTP no
/// tiene consola. // no verificado en Windows
@MainActor
final class SelectorModo {
    let vista = StackPanel()
    /// Lo elige el usuario: `true`, la consola; `false`, la vista gráfica (lo hace la ventana).
    var alElegir: (Bool) -> Void = { _ in }
    var consola = false { didSet { if consola != oldValue { pintar() } } }
    /// Sólo los iconos (sus nombres, en la ayuda): cuando no cabe con letras.
    var soloIconos = false { didSet { if soloIconos != oldValue { pintar() } } }
    private let id: String
    private let conConsola: Bool

    init(id: String, conConsola: Bool) {
        (self.id, self.conConsola) = (id, conConsola)
        vista.orientation = .horizontal
        vista.padding = Thickness(left: 2, top: 2, right: 2, bottom: 2)
        vista.borderThickness = Thickness(left: 1, top: 1, right: 1, bottom: 1)
        vista.verticalAlignment = .center
        vista.horizontalAlignment = .left
        pintar()
    }

    /// Lo que ocupa: de cada lado, 10 de margen, el icono de 10 y, con letras, 5 de hueco y el nombre; más los bordes.
    func ancho(soloIconos: Bool) -> Double {
        [L("Vista gráfica"), L("Consola")].reduce(6) {
            $0 + 32 + (soloIconos ? 0 : 5 + EstiloMac.ancho(de: $1, tamano: 11, peso: 600))
        }
    }

    /// El elegido, del acento y con su halo.
    func pintar() {
        let e = EstiloMac.actual
        vista.children.clear()
        vista.cornerRadius = EstiloMac.radio(e.esquinas(6) + 2)
        vista.background = EstiloMac.pincel(e.tema.background.opaque, alfa: 0.6)
        vista.borderBrush = EstiloMac.pincel(e.tema.accent, alfa: 0.3)
        vista.children.append(segmento(L("Vista gráfica"), Glifo.carpeta, elegido: !consola, activo: true,
                                       ayuda: soloIconos ? L("Vista gráfica") : nil, id: id + "_Grafica") { [weak self] in self?.alElegir(false) })
        vista.children.append(segmento(L("Consola"), Glifo.terminal, elegido: consola, activo: conConsola,
                                       ayuda: conConsola ? L("La consola sftp de siempre (put, get, ls…)")
                                                         : L("FTP no tiene consola: usa la vista gráfica"),
                                       id: id + "_Consola") { [weak self] in self?.alElegir(true) })
    }

    private func segmento(_ titulo: String, _ glifo: String, elegido: Bool, activo: Bool, ayuda: String?, id: String,
                          _ accion: @escaping () -> Void) -> FrameworkElement {
        let e = EstiloMac.actual
        let color = elegido ? EstiloMac.pincel(e.tema.accent.readable) : e.texto
        let boton = Button()
        e.plano(boton, fijo: elegido ? e.acento : nil)
        boton.horizontalAlignment = .left
        boton.height = 22
        boton.minWidth = 0
        boton.minHeight = 0
        boton.cornerRadius = EstiloMac.radio(e.esquinas(6))
        boton.padding = Thickness(left: 10, top: 0, right: 10, bottom: 0)
        boton.isEnabled = activo
        let icono = EstiloMac.icono(glifo, tamano: 10, color: color)
        icono.width = 12
        icono.verticalAlignment = .center
        boton.content = e.enLinea([icono] + (soloIconos ? [] : [EstiloMac.letra(titulo, tamano: 11, peso: 600, color: color)]), separacion: 5)
        AutomationProperties.setAutomationId(boton, id)
        AutomationProperties.setName(boton, titulo)
        if let ayuda { ToolTipService.setToolTip(boton, ayuda) }
        boton.click.addHandler { _, _ in accion() }
        let halo = Halo(envolviendo: boton)
        e.halo(para: halo, color: e.acento.color, opacidad: 0.5, radio: 5, encendido: elegido)
        return halo.vista
    }
}

/// Lo que lleva una pestaña SFTP/FTP, como la del Mac (`TerminalSession.browser`): en lugar del terminal, el explorador
/// de dos paneles (`ExploradorDoble`), y «Vista gráfica / Consola» en la barra del explorador y encima de la consola sftp
/// (`RemoteConsoleBar`), que arranca la primera vez que se pide. // no verificado en Windows
@MainActor
final class PestanaExplorador {
    let explorador: ExploradorDoble
    /// La barra fina encima de la consola sftp: el mismo selector y «sftp> put · get · ls · cd · help».
    let barraConsola = Grid()
    private let selectores: [SelectorModo]
    private let ayuda = TextBlock()
    private let brillo = Border(), raya = Border()

    init(_ route: ConnectionRoute, app: NetDeckWindows, alElegir: @escaping (Bool) -> Void) {
        let conConsola = SFTPPanel.offersConsole(route)
        selectores = ["SFTP_Modo", "Consola_Modo"].map { SelectorModo(id: $0, conConsola: conConsola) }
        explorador = ExploradorDoble(route, app: app)
        for selector in selectores { selector.alElegir = alElegir }
        explorador.remoto.selector = selectores[0]
        ayuda.verticalAlignment = .center
        ayuda.fontFamily = EstiloMac.fuenteMono
        ayuda.fontSize = 10.5
        ayuda.text = L("sftp> put · get · ls · cd · help")
        // (en un panel estrecho, en dos o tres líneas, como en el Mac)
        ayuda.horizontalAlignment = .right
        ayuda.margin = Thickness(left: 8, top: 0, right: 0, bottom: 0)
        ayuda.textWrapping = .wrap
        ayuda.maxLines = 3
        ayuda.textTrimming = .characterEllipsis
        raya.child = PiezasExplorador.enFila([(.auto, [selectores[1].vista]), (.star, [ayuda])])
        raya.padding = Thickness(left: 10, top: 5, right: 10, bottom: 5)
        raya.borderThickness = Thickness(left: 0, top: 0, right: 0, bottom: 1)
        barraConsola.children.append(raya)
        barraConsola.children.append(brillo)
        vestirConsola()
    }

    /// La ventana dice qué se ve (al elegir, al cambiar de pestaña o de panel).
    nonisolated func mostrar(consola: Bool) { MainActor.assumeIsolated { selectores.forEach { $0.consola = consola } } }

    /// Al cambiar de tema y al sacarla a su ventana o devolverla (menús y globos de ayuda nuevos).
    nonisolated func aplicarEstilo() {
        MainActor.assumeIsolated {
            explorador.aplicarEstilo()
            vestirConsola()
        }
    }

    /// Al cerrar la pestaña (o la app): sin avisar a la ventana, que ya la está quitando.
    nonisolated func cerrar() {
        MainActor.assumeIsolated {
            explorador.remoto.alCambiarEstado = nil
            for lado in [explorador.remoto, explorador.local] { lado.browser.shutdown() }
        }
    }

    private func vestirConsola() {
        let e = EstiloMac.actual
        selectores[1].pintar()
        raya.background = e.barra
        e.separador(raya, banda: brillo, orilla: .abajo)
        ayuda.foreground = e.apagado
    }
}

/// Dónde se ve el explorador de cada panel del área de terminales (uno por panel de la vista dividida): la barra de la
/// consola encima del terminal y el explorador en su lugar, como en el Mac.
final class HuecosExplorador {
    private var barras: [Border] = []
    private var vistas: [Border] = []
    /// Lo puesto en cada panel (para no sacar y volver a meter lo mismo: WinUI lo recargaría).
    private var puestos: [(barra: ObjectIdentifier?, vista: ObjectIdentifier?)] = []

    /// Los dos huecos de un panel nuevo: la barra en la fila `fila` y el explorador en la siguiente, encima del terminal.
    func anadir(a contenido: Grid, fila: Int32) {
        let barra = Border(), vista = Border()
        Grid.setRow(barra, fila)
        Grid.setRow(vista, fila + 1)
        barra.visibility = .collapsed
        vista.visibility = .collapsed
        contenido.children.append(barra)
        contenido.children.append(vista)
        barras.append(barra)
        vistas.append(vista)
        puestos.append((nil, nil))
    }

    /// Qué va en cada panel: de cada uno, la pestaña de explorador que se ve (o ninguna) y si enseña la consola.
    func colocar(_ paneles: [(pestana: PestanaExplorador?, consola: Bool)]) {
        var quiero: [(barra: PestanaExplorador?, vista: PestanaExplorador?)] = []
        for i in barras.indices {
            let pestana = i < paneles.count ? paneles[i].pestana : nil
            let consola = i < paneles.count && paneles[i].consola
            quiero.append((consola ? pestana : nil, consola ? nil : pestana))
        }
        // (primero se sacan: una pestaña puede pasar de un panel a otro, y un control sólo puede estar en un sitio)
        for i in barras.indices {
            if puestos[i].barra != quiero[i].barra.map(ObjectIdentifier.init) { barras[i].child = nil }
            if puestos[i].vista != quiero[i].vista.map(ObjectIdentifier.init) { vistas[i].child = nil }
        }
        for i in barras.indices {
            let barra = quiero[i].barra, vista = quiero[i].vista
            if puestos[i].barra != barra.map(ObjectIdentifier.init) { barras[i].child = barra?.barraConsola }
            if puestos[i].vista != vista.map(ObjectIdentifier.init) { vistas[i].child = vista?.explorador.view }
            puestos[i] = (barra.map(ObjectIdentifier.init), vista.map(ObjectIdentifier.init))
            barras[i].visibility = barra == nil ? .collapsed : .visible
            vistas[i].visibility = vista == nil ? .collapsed : .visible
        }
    }
}

extension NetDeckWindows {
    /// Pone en cada panel lo que toca: el terminal o, en una pestaña SFTP/FTP, su explorador (o su consola con la barra
    /// «Vista gráfica / Consola» encima). Va tras rehacer las cabeceras de los paneles.
    func mostrarExploradores() {
        var paneles: [(pestana: PestanaExplorador?, consola: Bool)] = []
        for index in vistas.indices {
            let tab = terminalesVisibles.indices.contains(index) ? terminalesVisibles[index] : nil
            let pestana = tab?.explorador
            let consola = tab?.consola == true
            pestana?.mostrar(consola: consola)
            paneles.append((pestana, consola))
            if pestana != nil, !consola { vistas[index].surface.visibility = .collapsed }
        }
        huecosExplorador.colocar(paneles)
        // (después: una pestaña que se acaba de sacar a su ventana ya ha dejado su panel)
        for separada in ventanasPestana.values {
            guard let pestana = separada.session.explorador else { continue }
            let consola = separada.session.consola
            pestana.mostrar(consola: consola)
            separada.vista.surface.visibility = consola ? .visible : .collapsed
            separada.huecos.colocar([(pestana, consola)])
        }
    }

    /// «Vista gráfica / Consola» de una pestaña SFTP (`AppModel.setConsole` del Mac): la consola arranca la primera vez;
    /// volver a la vista gráfica reconecta el explorador si se había caído.
    func ponerConsola(_ on: Bool, en tab: PestanaTerminal) {
        guard let pestana = tab.explorador, !on || SFTPPanel.offersConsole(tab.route) else { return }
        if !on, pestana.explorador.punto == .failed { reconectarExplorador(tab) }
        tab.consola = on
        construirPestanas()
        actualizarCabecerasDivision()
        if on, let index = terminalesVisibles.firstIndex(where: { $0 === tab }) {
            resize(index)
            focusTerminal()
        } else if on, let separada = ventanasPestana[ObjectIdentifier(tab)] {
            resizeDetached(separada)
            _ = try? separada.vista.surface.focus(.programmatic)
        }
        if on, !tab.iniciada { tab.conectar() }                  // (ya con su tamaño)
    }
}
