import Foundation
import NetDeckCore
import WinUI

/// Lo que lleva una pestaña SFTP/FTP, como la del Mac (`TerminalSession.browser`): en lugar del terminal, el explorador
/// de dos paneles (`ExploradorDoble`), y «Vista gráfica / Consola» (`RemoteModeSwitch`) en la barra del explorador y
/// encima de la consola sftp (`RemoteConsoleBar`), que arranca la primera vez que se pide. FTP no tiene consola.
/// no verificado en Windows
final class PestanaExplorador {
    let explorador = ExploradorDoble()
    /// La barra fina encima de la consola sftp: el mismo selector y «sftp> put · get · ls · cd · help».
    let barraConsola = Grid()
    /// Lo elige el usuario: `true`, la consola; `false`, la vista gráfica (lo hace la ventana).
    var alElegir: (Bool) -> Void = { _ in }
    private let selectorExplorador = StackPanel()
    private let selectorBarra = StackPanel()
    private let ayuda = TextBlock()
    private let conConsola: Bool
    private var consola = false

    init(route: ConnectionRoute) {
        conConsola = SFTPPanel.offersConsole(route)
        for ancho: GridUnitType in [.auto, .star, .auto] {
            let columna = ColumnDefinition()
            columna.width = GridLength(value: 1, gridUnitType: ancho)
            barraConsola.columnDefinitions.append(columna)
        }
        Grid.setColumn(ayuda, 2)
        ayuda.verticalAlignment = .center
        ayuda.fontFamily = EstiloMac.fuenteMono
        ayuda.fontSize = 10.5
        ayuda.text = L("sftp> put · get · ls · cd · help")
        barraConsola.children.append(selectorBarra)
        barraConsola.children.append(ayuda)
        barraConsola.padding = Thickness(left: 10, top: 5, right: 10, bottom: 5)
        barraConsola.borderThickness = Thickness(left: 0, top: 0, right: 0, bottom: 1)
        explorador.remoto.huecoModo.child = selectorExplorador
        explorador.remoto.huecoModo.verticalAlignment = .center
        if conConsola { explorador.remoto.abrirConsola = { [weak self] in self?.alElegir(true) } }
        pintar()
    }

    /// La ventana dice qué se ve (al elegir, al cambiar de pestaña o de panel).
    func mostrar(consola: Bool) {
        guard consola != self.consola else { return }
        self.consola = consola
        pintar()
    }

    func aplicarEstilo() {
        explorador.aplicarEstilo()
        pintar()
    }

    /// Al sacarla a su ventana o devolverla: menús y globos de ayuda nuevos (`ExploradorDoble.cambiaDeVentana`).
    func cambiaDeVentana() {
        explorador.cambiaDeVentana()
        pintar()
    }

    /// Al cerrar la pestaña (o la app): sin avisar a la ventana, que ya la está quitando.
    func cerrar() {
        explorador.alCambiarEstado = nil
        explorador.disconnect()
    }

    /// Los dos selectores, el del explorador y el de la consola, con los colores del tema: el elegido, del acento.
    private func pintar() {
        let e = EstiloMac.actual
        for (selector, id) in [(selectorExplorador, "SFTP_Modo"), (selectorBarra, "Consola_Modo")] {
            selector.children.clear()
            selector.orientation = .horizontal
            selector.padding = Thickness(left: 2, top: 2, right: 2, bottom: 2)
            selector.cornerRadius = EstiloMac.radio(8)
            selector.background = EstiloMac.pincel(e.tema.background.opaque, alfa: 0.6)
            selector.borderBrush = EstiloMac.pincel(e.tema.accent, alfa: 0.3)
            selector.borderThickness = Thickness(left: 1, top: 1, right: 1, bottom: 1)
            selector.children.append(segmento(L("Vista gráfica"), Glifo.carpeta, elegido: !consola, activo: true,
                                              ayuda: nil, id: id + "_Grafica") { [weak self] in self?.alElegir(false) })
            selector.children.append(segmento(L("Consola"), Glifo.terminal, elegido: consola, activo: conConsola,
                                              ayuda: conConsola ? L("La consola sftp de siempre (put, get, ls…)")
                                                                : L("FTP no tiene consola: usa la vista gráfica"),
                                              id: id + "_Consola") { [weak self] in self?.alElegir(true) })
        }
        barraConsola.background = e.barra
        barraConsola.borderBrush = e.panel
        ayuda.foreground = e.apagado
    }

    private func segmento(_ titulo: String, _ glifo: String, elegido: Bool, activo: Bool, ayuda: String?, id: String,
                          _ accion: @escaping () -> Void) -> FrameworkElement {
        let e = EstiloMac.actual
        let color = elegido ? EstiloMac.pincel(e.tema.accent.readable) : e.texto
        let boton = Button()
        e.plano(boton)
        boton.horizontalAlignment = .left
        boton.height = 22
        boton.padding = Thickness(left: 10, top: 0, right: 10, bottom: 0)
        boton.background = elegido ? e.acento : e.transparente
        boton.isEnabled = activo
        let contenido = StackPanel()
        contenido.orientation = .horizontal
        contenido.spacing = 5
        let icono = EstiloMac.icono(glifo, tamano: 10, color: color)
        icono.verticalAlignment = .center
        let texto = EstiloMac.letra(titulo, tamano: 11, peso: 600, color: color)
        texto.verticalAlignment = .center
        contenido.children.append(icono)
        contenido.children.append(texto)
        boton.content = contenido
        AutomationProperties.setAutomationId(boton, id)
        AutomationProperties.setName(boton, titulo)
        if let ayuda { ToolTipService.setToolTip(boton, ayuda) }
        boton.click.addHandler { _, _ in accion() }
        // (el elegido, con el halo del acento como en el Mac)
        let halo = Halo(envolviendo: boton)
        e.halo(para: halo, color: e.acento.color, opacidad: 0.5, radio: 5, encendido: elegido)
        return halo.vista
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
        if on {
            do {
                try tab.arrancarConsola()
            } catch {
                ErrorLog.error("explorador", "«\(tab.route.title)»: no arranca la consola sftp: \(error.localizedDescription)")
                estado = "\u{2717} " + error.localizedDescription
                return
            }
        } else if pestana.explorador.punto == .sinConexion {
            conectarPestanaExplorador(tab)
        }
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
    }

    /// El punto de una pestaña, como en el Mac: con explorador (y sin la consola delante), el de su conexión.
    func colorPunto(_ tab: PestanaTerminal) -> SolidColorBrush {
        let e = estilo
        guard let pestana = tab.explorador, !tab.consola else { return tab.closed ? e.mal : e.bien }
        switch pestana.explorador.punto {
        case .conectada: return e.bien
        case .conectando, .pideClave: return e.aviso
        case .sinConexion: return e.mal
        }
    }
}
