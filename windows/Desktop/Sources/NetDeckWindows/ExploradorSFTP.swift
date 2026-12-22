import Foundation
import NetDeckCore
import WinSDK
import WinUI
import struct UWP.Color
import struct UWP.FontWeight

/// Explorador SFTP/FTP como el del Mac (`RemoteBrowserView`): barra de iconos, ruta con migas, cabecera de columnas,
/// filas de 24 y pie. En el área principal, o `compacto` al lado del terminal ssh (menos columnas y botones, y
/// «Ocultar»). Qué filas salen, en qué orden y con qué icono lo decide `RemoteListing`; atrás y adelante,
/// `RemoteHistory` (del núcleo, los mismos que en el Mac). Usa `RemoteFileSystem` y `Transfer` de NetDeckCore.
/// `@unchecked Sendable`: los controles solo se tocan en el hilo de WinUI (todo lo que llega de las tareas pasa por
/// `deliver` y `enqueue`); el resto del estado se cambia desde ese mismo hilo.
/// `local`: el panel izquierdo del explorador de dos paneles (`ExploradorDoble`), las carpetas de este equipo con
/// `LocalFileSystem` del núcleo (borrar lleva a la papelera; ni editar ni subir/descargar: lo hacen las flechas).
/// no verificado en Windows
final class ExploradorSFTP: @unchecked Sendable {
    let view = ScrollViewer()
    var onClose: (() -> Void)?
    /// Ejecuta una accion en el hilo de WinUI (lo pone la ventana).
    var enqueue: (@escaping () -> Void) -> Void = { $0() }

    // Lo que usa `ExploradorDoble` (el explorador de dos paneles):
    /// Copiar al otro panel (doble clic en un archivo y su menú).
    var alTransferir: (([RemoteEntry]) -> Void)?
    /// Se ha abierto otra carpeta (el panel local la recuerda).
    var alNavegar: ((String) -> Void)?
    /// Ha cambiado lo elegido (las flechas del medio se encienden o se apagan).
    var alCambiar: (() -> Void)?
    /// El botón «Panel local» de la barra del servidor (nil: no sale).
    var alternarLocal: (() -> Void)?
    var localVisible = false { didSet { pintarBarra() } }
    /// Con el otro panel al lado: sin permisos ni propietario, y sin subir ni descargar en la barra.
    var estrecho = false { didSet { if estrecho != oldValue { pintar() } } }
    let local: Bool

    /// Lo que se está arrastrando desde una fila (de qué explorador y qué).
    nonisolated(unsafe) static var arrastre: (origen: ObjectIdentifier, entries: [RemoteEntry])?
    /// Los exploradores que hay (sin retenerlos): a cuáles enviar y de cuál sale un arrastre.
    private struct Debil { weak var valor: ExploradorSFTP? }
    nonisolated(unsafe) private static var registro: [Debil] = []
    static var abiertos: [ExploradorSFTP] { registro.compactMap(\.valor) }

    /// `pideClave`: FTP sin una contraseña guardada que valga (con el motivo, si la guardada no ha valido).
    private enum Estado { case conectando, conectado, pideClave(String?), fallo(String) }
    private let compacto: Bool
    private var estado = Estado.conectando { didSet { alCambiarEstado?() } }
    /// Ha cambiado la conexión (el punto de la pestaña SFTP/FTP, como el del Mac, es el de su explorador).
    var alCambiarEstado: (() -> Void)?
    /// El punto de la pestaña: conectada, conectando, pide la contraseña o sin conexión.
    var punto: TabStatus {
        switch estado {
        case .conectado: fs == nil ? .failed : .connected
        case .conectando: .connecting
        case .pideClave: .needsPassword
        case .fallo: .failed
        }
    }
    /// «Vista gráfica / Consola» de la pestaña (lo pone la ventana), tras «Panel local», como en el Mac.
    let huecoModo = Border()
    /// Con la barra mínima no cabe `huecoModo`: «Consola sftp» va en «⋯» (nil: FTP o el lateral, sin consola).
    var abrirConsola: (() -> Void)?
    /// Los iconos y las rayas de la barra, en su orden, y lo que mide `huecoModo` (la letra cambia con el tema).
    private var piezasBarra: [FrameworkElement] = []
    private var rayasBarra: [FrameworkElement] = []
    private var anchoModo = 0.0
    private(set) var etiqueta = ""
    private var esFTP = false
    /// Volver a conectar con lo mismo («Reintentar»).
    private var reconectar: (() -> Void)?
    private var entradas: [RemoteEntry] = []
    private var listado = RemoteListing()
    private var historia = RemoteHistory()
    private var home = "/"
    /// Lo elegido (Ctrl suma, Mayús un rango; la regla, `RemoteSelection` del núcleo): sobre ello actúan la barra y el menú.
    private var seleccion = RemoteSelection()
    /// Árbol: carpetas desplegadas, lo leído de cada una y las que se están leyendo (como el Mac).
    private var desplegadas: Set<String> = []
    private var hijos: [String: [RemoteEntry]] = [:]
    private var cargando: Set<String> = []
    /// FTP: a qué se entra, con qué usuario, dónde se guarda la que se escriba y qué guardadas se pueden probar.
    struct AccesoFTP {
        let route: ConnectionRoute
        let user: String
        let guardarEn: CredentialRef
        var candidatas: [CredentialCandidate]
    }
    private var accesoFTP: AccesoFTP?
    /// Para confirmar en el ledger la contraseña guardada que ha entrado (lo pone la ventana).
    var ledger: CredentialLedger?
    private let tarjetaClave = TarjetaClaveFTP()
    // copias (las de todas las pestañas, como el Mac)
    private let cola = ColaTransferencias.compartida
    private let transferencias = PanelTransferencias()
    var verTransferencias = true
    private let etiquetaCopias = Button()
    private var mensaje: (texto: String, error: Bool)?

    private let raiz = Grid()
    // barra de iconos
    private let barra = Border()
    private let atras = Button(), adelante = Button(), arriba = Button(), inicio = Button(), actualizar = Button()
    private let nuevaCarpeta = Button(), subir = Button(), descargar = Button(), renombrar = Button(), editar = Button()
    private let borrar = Button(), ojo = Button(), mas = Button(), ocultar = Button()
    private let panelLocal = Button(), enExplorador = Button()
    private let enviarA = Button()
    private var glifoPanelLocal: TextBlock?
    private var glifoOjo: TextBlock?
    private let filtro = TextBox()
    // ruta
    private let barraRuta = Border()
    private let migas = StackPanel()
    private let migasVisor = ScrollViewer()
    private let rutaBox = TextBox()
    private let escribirRuta = Button(), copiarRuta = Button()
    private let iconoRuta = TextBlock()
    // lista
    private let cabecera = Border()
    private let listaVisor = ScrollViewer()
    private let list = StackPanel()
    private var filas: [String: PiezasExplorador.Fila] = [:]
    // conectando / sin conexión
    private let estadoPanel = StackPanel()
    // pie
    private let pie = Border()
    private let statusText = TextBlock()
    private let etiquetaPie = TextBlock()

    private let editor = PanelTexto(idPrefix: "SFTP_Editar")
    private var edicion: (file: RemoteEditFile, original: String, crlf: Bool)?
    private var guardandoEdicion = false
    // Barra de accion (renombrar, carpeta nueva y borrar): sin ContentDialog, como el resto de la interfaz.
    private let actionBar = StackPanel()
    private let actionCaption = TextBlock()
    private let actionBox = TextBox()
    private let actionConfirm = Button()
    private var pendingAction: PendingAction?

    private enum PendingAction {
        case rename(RemoteEntry)
        case move([RemoteEntry])
        case newFolder
        case delete([RemoteEntry])
        case replaceUpload([URL])
    }
    private var nombresActuales: Set<String> = []
    /// La pregunta de los nombres repetidos al copiar a otro explorador (con dos paneles, una común para los dos).
    var conflictos: BarraConflicto
    private let md5 = PanelMD5()
    /// Se están moviendo cosas en el servidor (no se empieza otro movimiento hasta acabar).
    var moviendo = false
    var editando: Bool { edicion != nil }
    /// El ancho del explorador, para quitar columnas antes de aplastar el nombre. Hasta medirlo, el de una ventana
    /// normal, como el Mac.
    private var ancho = 900.0
    /// Las columnas con las que están pintadas las filas.
    private var columnasPintadas: PiezasExplorador.Columnas?
    private var fs: (any RemoteFileSystem)?
    private var current = "/"
    private var generation = 0
    private var task: Task<Void, Never>?

    init(compacto: Bool = false, local: Bool = false) {
        self.compacto = compacto
        self.local = local
        conflictos = BarraConflicto(prefijo: "SFTP_Conflicto", apilada: compacto)
        for alto in [GridUnitType.auto, .auto, .auto, .auto, .star, .auto, .auto] {
            let fila = RowDefinition()
            fila.height = GridLength(value: 1, gridUnitType: alto)
            raiz.rowDefinitions.append(fila)
        }
        montarBarra()
        montarRuta()
        montarAccion()

        listaVisor.content = list
        listaVisor.verticalScrollBarVisibility = .auto
        listaVisor.horizontalScrollBarVisibility = .disabled
        rehacerMenus()
        // (soltar en el fondo de la lista: a la carpeta abierta, también desde el Explorador de Windows)
        aceptarSueltas(en: listaVisor, carpeta: { [weak self] in self?.current ?? "/" }, externos: true)
        estadoPanel.spacing = 14
        estadoPanel.horizontalAlignment = .center
        estadoPanel.verticalAlignment = .center
        estadoPanel.margin = Thickness(left: 16, top: 24, right: 16, bottom: 24)
        editor.onConfirm = { [weak self] in self?.saveEdit($0) }
        editor.onCancel = { [weak self] in self?.closeEditor() }

        pie.height = 24
        pie.padding = Thickness(left: 10, top: 0, right: 10, bottom: 0)
        pie.borderThickness = Thickness(left: 0, top: 1, right: 0, bottom: 0)
        for t in [statusText, etiquetaPie] {
            t.fontSize = 10.5
            t.fontWeight = FontWeight(weight: 500)
            t.verticalAlignment = .center
            t.textTrimming = .characterEllipsis
        }
        statusText.isTextSelectionEnabled = true
        etiquetaPie.margin = Thickness(left: 12, top: 0, right: 0, bottom: 0)
        AutomationProperties.setAutomationId(statusText, "SFTP_Estado")
        // («⇅ TRANSFERENCIAS activas/todas», como la etiqueta del Mac: enseña u oculta el panel de copias)
        etiquetaCopias.minHeight = 0
        etiquetaCopias.padding = Thickness(left: 7, top: 1, right: 7, bottom: 1)
        etiquetaCopias.margin = Thickness(left: 12, top: 0, right: 0, bottom: 0)
        etiquetaCopias.verticalAlignment = .center
        etiquetaCopias.borderThickness = Thickness(left: 1, top: 1, right: 1, bottom: 1)
        etiquetaCopias.cornerRadius = EstiloMac.radio(4)
        AutomationProperties.setAutomationId(etiquetaCopias, "SFTP_EtiquetaTransferencias")
        etiquetaCopias.click.addHandler { [weak self] _, _ in
            guard let self else { return }
            verTransferencias.toggle()
            pintarCopias(estructura: false)
        }
        pie.child = PiezasExplorador.enFila([(.star, [statusText]), (.auto, [etiquetaCopias]), (.auto, [etiquetaPie])])
        tarjetaClave.onConnect = { [weak self] clave, guardar in self?.entrarFTP(tecleada: clave, guardar: guardar) }
        cola.observar(self) { [weak self] estructura in self?.pintarCopias(estructura: estructura) }

        // (la barra de acción y la pregunta de los repetidos comparten fila, una debajo de otra)
        let preguntas = StackPanel()
        preguntas.children.append(actionBar)
        preguntas.children.append(conflictos.view)
        for (fila, elemento) in [(0, barra as FrameworkElement), (1, barraRuta), (2, cabecera), (3, preguntas),
                                 (4, listaVisor), (4, editor.view), (4, estadoPanel), (5, pie), (6, transferencias.view)] {
            Grid.setRow(elemento, Int32(fila))
            raiz.children.append(elemento)
        }
        Grid.setRowSpan(md5.view, 7)                        // (la tarjeta del MD5, encima de todo)
        raiz.children.append(md5.view)
        raiz.sizeChanged.addHandler { [weak self] _, _ in
            guard let self, raiz.actualWidth > 0 else { return }
            ancho = raiz.actualWidth
            ajustarBarra()
            guard conectado, columnas != columnasPintadas else { return }
            pintarCabecera()
            pintarLista()
        }
        view.content = raiz
        // (la lista lleva su propio desplazamiento: la barra, la ruta, la cabecera y el pie se quedan quietos)
        view.verticalScrollBarVisibility = .disabled
        view.horizontalScrollBarVisibility = .disabled
        view.visibility = .collapsed
        aplicarEstilo()
        Self.registro = Self.registro.filter { $0.valor != nil } + [Debil(valor: self)]
    }

    /// Los colores del tema elegido (al crearlo y al cambiar de tema).
    func aplicarEstilo() {
        let e = EstiloMac.actual
        barra.background = e.barra
        barra.borderBrush = e.panel
        barraRuta.background = e.panel(alfa: 0.35)
        cabecera.background = EstiloMac.pincel(e.tema.bar, alfa: 0.8)
        cabecera.borderBrush = e.acento2
        pie.background = e.barra
        pie.borderBrush = e.panel
        etiquetaPie.foreground = e.apagado
        actionCaption.foreground = e.texto
        listaVisor.background = e.transparente              // (transparente pero se le puede soltar en el hueco)
        conflictos.aplicarEstilo()
        md5.aplicarEstilo()
        transferencias.aplicarEstilo()
        pintarCopias(estructura: false)
        typealias Icono = PiezasExplorador.Icono
        let iconos = [
            Icono(boton: atras, glifo: Glifo.atras, ayuda: L("Atrás"), id: "SFTP_Atras"),
            Icono(boton: adelante, glifo: Glifo.adelante, ayuda: L("Adelante"), id: "SFTP_Adelante"),
            Icono(boton: arriba, glifo: Glifo.arriba, ayuda: L("Carpeta de arriba"), id: "SFTP_Arriba"),
            Icono(boton: inicio, glifo: Glifo.inicio, ayuda: L("Tu carpeta de inicio"), id: "SFTP_Inicio"),
            Icono(boton: actualizar, glifo: Glifo.recargar, ayuda: L("Actualizar"), id: "SFTP_Actualizar"),
            Icono(boton: nuevaCarpeta, glifo: Glifo.nuevaCarpeta, ayuda: L("Nueva carpeta"), id: "SFTP_NuevaCarpeta"),
            Icono(boton: subir, glifo: Glifo.subir, ayuda: L("Subir archivo"), id: "SFTP_Subir"),
            Icono(boton: descargar, glifo: Glifo.descargar, ayuda: L("Descargar"), id: "SFTP_Descargar"),
            Icono(boton: enviarA, glifo: "\u{E8AB}", ayuda: L("Enviar a…"), id: "SFTP_EnviarA"),
            Icono(boton: renombrar, glifo: Glifo.renombrar, ayuda: L("Renombrar"), id: "SFTP_Renombrar"),
            Icono(boton: editar, glifo: Glifo.editar, ayuda: L("Editar archivo remoto"), id: "SFTP_Editar"),
            Icono(boton: borrar, glifo: Glifo.borrar, ayuda: L("Borrar"), id: "SFTP_Borrar", tinte: e.mal),
            Icono(boton: mas, glifo: Glifo.masOpciones, ayuda: L("Más"), id: "SFTP_Mas"),
            Icono(boton: ocultar, glifo: Glifo.barraLateral, ayuda: L("Ocultar el explorador SFTP"), id: "SFTP_Ocultar"),
            Icono(boton: escribirRuta, glifo: Glifo.cursorTexto, ayuda: L("Escribir la ruta"), id: "SFTP_EscribirRuta"),
            Icono(boton: copiarRuta, glifo: Glifo.copiar, ayuda: L("Copiar la ruta"), id: "SFTP_CopiarRuta"),
            Icono(boton: enExplorador, glifo: Glifo.carpetaAbierta, ayuda: L("Mostrar en el Explorador"), id: "Local_EnExplorador")
        ]
        for i in iconos { e.vestirIcono(i.boton, i.glifo, ayuda: i.ayuda, id: i.id, tinte: i.tinte) }
        glifoOjo = e.vestirIcono(ojo, Glifo.ver, ayuda: L("Mostrar los archivos ocultos (.algo)"), id: "SFTP_Ocultos")
        glifoPanelLocal = e.vestirIcono(panelLocal, Glifo.barraLateral, ayuda: L("Panel local: las carpetas de este equipo al lado"),
                                        id: "SFTP_PanelLocal")
        if local { e.vestirIcono(borrar, Glifo.papelera, ayuda: L("Llevar a la papelera"), id: "SFTP_Borrar", tinte: e.mal) }
        pintar()
    }

    // MARK: - montaje

    private func montarBarra() {
        let izquierda = StackPanel()
        izquierda.orientation = .horizontal
        izquierda.spacing = compacto ? 3 : 6
        // (el orden del Mac; el lateral, como allí, con lo de cada día a la vista y el resto en «⋯»)
        rayasBarra = [PiezasExplorador.separador(), PiezasExplorador.separador()]
        piezasBarra = compacto
            ? [atras, arriba, inicio, actualizar, subir, descargar, editar, borrar, mas]
            : local
            ? [atras, adelante, arriba, inicio, actualizar, rayasBarra[0], nuevaCarpeta, renombrar, borrar, enExplorador, mas]
            : [panelLocal, huecoModo, rayasBarra[0], atras, adelante, arriba, inicio, actualizar,
               rayasBarra[1], nuevaCarpeta, subir, descargar, enviarA, renombrar, editar, borrar, mas]
        huecoModo.sizeChanged.addHandler { [weak self] _, _ in
            guard let self, huecoModo.actualWidth > 0, huecoModo.actualWidth != anchoModo else { return }
            anchoModo = huecoModo.actualWidth
            ajustarBarra()
        }
        for b in piezasBarra { izquierda.children.append(b) }
        let derecha = StackPanel()
        derecha.orientation = .horizontal
        derecha.spacing = 6
        if compacto {
            derecha.children.append(ocultar)
        } else {
            filtro.placeholderText = L("Filtrar")
            filtro.width = local ? 150 : 200
            filtro.verticalAlignment = .center
            AutomationProperties.setAutomationId(filtro, "SFTP_Filtro")
            AutomationProperties.setName(filtro, L("Filtrar"))
            filtro.textChanged.addHandler { [weak self] _, _ in
                guard let self else { return }
                listado.filter = filtro.text
                pintarLista()
            }
            derecha.children.append(filtro)
            derecha.children.append(ojo)
            derecha.margin = Thickness(left: 8, top: 0, right: 0, bottom: 0)
        }
        barra.child = PiezasExplorador.enFila([(.auto, [izquierda]), (.star, []), (.auto, [derecha])])
        barra.padding = compacto ? Thickness(left: 6, top: 6, right: 6, bottom: 6) : Thickness(left: 10, top: 6, right: 10, bottom: 6)
        barra.borderThickness = Thickness(left: 0, top: 0, right: 0, bottom: 1)

        atras.click.addHandler { [weak self] _, _ in self?.irPorHistoria(adelante: false) }
        adelante.click.addHandler { [weak self] _, _ in self?.irPorHistoria(adelante: true) }
        arriba.click.addHandler { [weak self] _, _ in if let self { navigate(RemotePath.parent(current)) } }
        inicio.click.addHandler { [weak self] _, _ in if let self { navigate(home) } }
        actualizar.click.addHandler { [weak self] _, _ in self?.refrescarOReconectar() }
        nuevaCarpeta.click.addHandler { [weak self] _, _ in self?.beginNewFolder() }
        subir.click.addHandler { [weak self] _, _ in self?.pickUploadFile() }
        descargar.click.addHandler { [weak self] _, _ in if let self { download(elegidas) } }
        renombrar.click.addHandler { [weak self] _, _ in if let e = self?.elegida { self?.beginRename(e) } }
        editar.click.addHandler { [weak self] _, _ in if let e = self?.elegida { self?.beginEdit(e) } }
        borrar.click.addHandler { [weak self] _, _ in if let self { beginDelete(elegidas) } }
        ojo.click.addHandler { [weak self] _, _ in self?.alternarOcultos() }
        panelLocal.click.addHandler { [weak self] _, _ in self?.alternarLocal?() }
        enExplorador.click.addHandler { [weak self] _, _ in self?.mostrarEnExplorador(self?.elegida) }
        ocultar.click.addHandler { [weak self] _, _ in self?.cerrarLateral() }
    }

    /// Los menús que no se rehacen al pintar (los de las filas y «⋯» sí): al crearlo y al cambiar de ventana.
    func rehacerMenus() {
        listaVisor.contextFlyout = menuCarpeta()
        enviarA.flyout = Self.menuAlAbrir { [weak self] menu in
            for i in self?.opcionesEnviar({ [weak self] in self?.elegidas ?? [] }) ?? [] { menu.items.append(i) }
        }
    }

    /// «Ocultar» del lateral: cierra la conexión y el panel.
    private func cerrarLateral() {
        disconnect()
        onClose?()
    }

    private func montarRuta() {
        iconoRuta.fontFamily = EstiloMac.fuenteIconos
        iconoRuta.fontSize = 10
        iconoRuta.verticalAlignment = .center
        iconoRuta.margin = Thickness(left: 0, top: 0, right: 6, bottom: 0)
        migas.orientation = .horizontal
        migas.spacing = 1
        migas.verticalAlignment = .center
        migasVisor.content = migas
        migasVisor.horizontalScrollBarVisibility = .auto
        migasVisor.verticalScrollBarVisibility = .disabled
        rutaBox.fontFamily = EstiloMac.fuenteMono
        rutaBox.fontSize = 12
        rutaBox.verticalAlignment = .center
        rutaBox.visibility = .collapsed
        AutomationProperties.setAutomationId(rutaBox, "SFTP_Ruta")
        rutaBox.keyDown.addHandler { [weak self] _, args in
            guard let self, let args else { return }
            switch args.key.rawValue {
            case 13:                                    // Intro: ir a la carpeta escrita
                args.handled = true
                let destino = rutaBox.text.trimmingCharacters(in: .whitespaces)
                escribirLaRuta(false)
                if destino.hasPrefix("/") { navigate(destino) }
            case 27:                                    // Esc: dejarlo como estaba
                args.handled = true
                escribirLaRuta(false)
            default: break
            }
        }
        escribirRuta.click.addHandler { [weak self] _, _ in self?.escribirLaRuta(true) }
        copiarRuta.click.addHandler { [weak self] _, _ in
            guard let self else { return }
            VistaTerminal.escribirPortapapeles(current)
        }
        escribirRuta.margin = Thickness(left: 4, top: 0, right: 0, bottom: 0)
        copiarRuta.margin = Thickness(left: 4, top: 0, right: 0, bottom: 0)
        barraRuta.child = PiezasExplorador.enFila([(.auto, [iconoRuta]), (.star, [migasVisor, rutaBox]),
                                                   (.auto, [escribirRuta]), (.auto, [copiarRuta])])
        barraRuta.height = 32
        barraRuta.padding = Thickness(left: 10, top: 0, right: 10, bottom: 0)
    }

    private func montarAccion() {
        actionBar.orientation = compacto ? .vertical : .horizontal     // (en el lateral no cabe en una línea)
        actionBar.spacing = 8
        actionBar.padding = Thickness(left: 10, top: 6, right: 10, bottom: 6)
        actionBar.visibility = .collapsed
        actionBox.minWidth = compacto ? 160 : 260
        actionBox.keyDown.addHandler { [weak self] _, args in
            guard let args, args.key.rawValue == 13 else { return }
            args.handled = true
            self?.confirmAction()
        }
        actionConfirm.click.addHandler { [weak self] _, _ in self?.confirmAction() }
        let actionCancel = Button()
        actionCancel.content = L("Cancelar")
        actionCancel.click.addHandler { [weak self] _, _ in self?.cancelAction() }
        AutomationProperties.setAutomationId(actionBox, "SFTP_Accion_Texto")
        AutomationProperties.setAutomationId(actionConfirm, "SFTP_Accion_Confirmar")
        AutomationProperties.setAutomationId(actionCancel, "SFTP_Accion_Cancelar")
        actionCaption.textWrapping = .wrap
        actionCaption.maxWidth = 360
        actionCaption.verticalAlignment = .center
        for item in [actionCaption as FrameworkElement, actionBox, actionConfirm, actionCancel] { actionBar.children.append(item) }
    }

    // MARK: - conexion

    /// `sesion`: la del askpass que va en `env` (una por conexión: por eso `reintento` la rehace); al entrar o fallar se
    /// saldan las contraseñas que haya dado y se dice si ha guardado alguna, como en el Mac.
    func connect(label: String, executable: String, arguments: [String],
                 entorno: (env: [String: String], sesion: Foundation.UUID?), reintento: @escaping () -> Void) {
        accesoFTP = nil
        let ledger = ledger, (env, sesion) = entorno
        connect(label: label, ftp: false, reintento: reintento, alFallar: { error in
            guard let sesion, let ledger else { return nil }
            Askpass.settleAfterExit(session: sesion, ledger: ledger) {
                Askpass.rejection(in: [String(describing: error), error.localizedDescription])
            }
            return Askpass.savedMessage(session: sesion)
        }, open: {
            let fs = try await SFTPFileSystem.connect(label: label, executable: executable, arguments: arguments,
                                                      environment: env)
            guard let sesion, let ledger else { return (fs, nil) }
            Askpass.takeGiven(session: sesion).forEach(ledger.confirmDirect)
            return (fs, Askpass.savedMessage(session: sesion))
        })
    }

    /// FTP como el Mac: primero la contraseña guardada que valga (`FTPLogin`, si la automática está encendida); si no
    /// hay o la rechaza el servidor, la tarjeta de la contraseña aquí dentro. `guardable`: se ofrece guardarla (no en la
    /// demo: el Llavero de Windows es el de verdad).
    func connectFTP(_ acceso: AccesoFTP, automatica: Bool, guardable: Bool) {
        var acceso = acceso
        if !automatica { acceso.candidatas = [] }
        accesoFTP = acceso
        ofrecerGuardar = guardable
        entrarFTP(tecleada: nil, guardar: false)
    }

    private var ofrecerGuardar = true

    /// Lo que pide la tarjeta: no hay contraseña (o no ha valido) y hay que escribirla.
    private struct PideClave: Error { let motivo: String? }

    /// Entrar por FTP con la que se escribe o, sin ella, con la guardada; un rechazo de una guardada no la bloquea (es
    /// de la sesión): te la pide a ti.
    private func entrarFTP(tecleada: String?, guardar: Bool) {
        guard let acceso = accesoFTP else { return }
        let route = acceso.route, user = acceso.user, candidatas = acceso.candidatas, ledger = ledger
        let guardarEn: CredentialRef? = guardar && ofrecerGuardar ? acceso.guardarEn : nil
        let reintento: () -> Void = { [weak self] in self?.entrarFTP(tecleada: nil, guardar: false) }
        connect(label: route.title, ftp: true, reintento: reintento, open: {
            var ref: CredentialRef?
            var clave = tecleada
            if clave == nil, !candidatas.isEmpty,
               let hallada = await FTPLogin.saved(candidatas, user: user, host: route.target.host, store: KeychainStore(),
                                                  policy: CredentialPolicy()) {
                (ref, clave) = (hallada.ref, hallada.password)
            }
            guard let clave else { throw PideClave(motivo: nil) }
            let fs: FTPFileSystem
            do {
                fs = try await FTPFileSystem.connect(label: route.title, host: route.target.host, port: route.target.port,
                                                     user: user, password: clave)
            } catch is FTPLoginError {
                // (530: esa no vale; se te pide a ti, sin bloquearla)
                throw PideClave(motivo: ref.map { L("«\($0.account)» no ha valido: escríbela tú") } ?? L("Usuario o contraseña no válidos"))
            }
            if let ref { ledger?.confirmDirect(ref) }
            guard let guardarEn else { return (fs, nil) }
            do {
                try await KeychainStore().saveInBackground(clave, for: guardarEn)
                ledger?.reset(guardarEn)
                ledger?.confirmDirect(guardarEn)
                return (fs, L("🔑 «\(guardarEn.account)» guardada en el Llavero"))
            } catch {
                return (fs, "✗ \(error.localizedDescription)")
            }
        })
    }

    /// `open`: la conexión y, si lo hay, un aviso para el pie (lo guardado en el Llavero). `reintento`: «Reintentar» y
    /// «Actualizar» sin conexión (por defecto, lo mismo otra vez).
    /// El panel local: las carpetas de este equipo, empezando en `inicio` (la última usada con esa conexión) o en
    /// Descargas.
    func conectarLocal(inicio: String?) {
        connect(label: LocalFileSystem.thisComputer, ftp: false) { (LocalFileSystem(start: inicio), nil) }
    }

    /// `alFallar`: el aviso para el pie si no se entra.
    private func connect(label: String, ftp: Bool, reintento: (() -> Void)? = nil,
                         alFallar: (@Sendable (Error) -> String?)? = nil,
                         open: @escaping @Sendable () async throws -> (any RemoteFileSystem, String?)) {
        disconnect()
        let gen = generation
        etiqueta = label
        esFTP = ftp
        reconectar = reintento ?? { [weak self] in self?.connect(label: label, ftp: ftp, open: open) }
        entradas = []
        nombresActuales = []
        seleccion.clear()
        desplegadas = []
        hijos = [:]
        historia = RemoteHistory()
        mensaje = nil
        estado = .conectando
        pintar()
        task = Task { [weak self] in
            var connection: (any RemoteFileSystem)?
            do {
                let (fs, nota) = try await open()
                connection = fs
                let home = try await fs.home()
                let first = (fs as? LocalFileSystem)?.start ?? home
                let entries = try await fs.list(first)
                guard let self else { await fs.close(); return }
                self.deliver(gen, orElse: { Task { await fs.close() } }) { me in
                    me.fs = fs
                    me.home = home
                    me.estado = .conectado
                    me.show(path: first, entries: entries)
                    if let nota, nota.hasPrefix("✗") { me.setError(nota) } else if let nota { me.setStatus(nota) }
                }
            } catch let pide as PideClave {
                self?.deliver(gen) { me in
                    me.estado = .pideClave(pide.motivo)
                    me.pintar()
                }
            } catch {
                await connection?.close()
                let nota = alFallar?(error)
                self?.deliver(gen) { me in
                    me.estado = .fallo(error.localizedDescription)
                    me.pintar()
                    if let nota { me.setStatus(nota) }
                }
            }
        }
    }

    func disconnect() {
        if let edicion, !guardandoEdicion { RemoteEdit.discard(edicion.file) }
        edicion = nil
        guardandoEdicion = false
        cancelAction()
        conflictos.ocultar()
        md5.ocultar()
        moviendo = false
        generation += 1
        task?.cancel()
        task = nil
        if let fs { Task { await fs.close() } }
        fs = nil
        pintar()
    }

    /// «Cancelar» mientras conecta: como en el Mac, queda en «No se ha podido conectar» con «Reintentar».
    private func cancelarConexion() {
        guard case .conectando = estado else { return }
        disconnect()
        estado = .fallo(L("Conexión cancelada"))
        pintar()
    }

    /// Lleva `body` al hilo de WinUI si esta conexion sigue siendo la vigente; si no, `orElse`.
    private func deliver(_ gen: Int, orElse: @escaping () -> Void = {}, _ body: @escaping (ExploradorSFTP) -> Void) {
        enqueue { [weak self] in
            guard let self, self.generation == gen else { orElse(); return }
            body(self)
        }
    }

    // MARK: - navegar

    private var conectado: Bool {
        if case .conectado = estado, fs != nil { return true }
        return false
    }

    /// `registrar`: cuenta para «Atrás» (no al ir atrás o adelante, ni al actualizar).
    /// En la misma carpeta (actualizar), vuelve a leer también lo desplegado que siga ahí, como el Mac.
    /// `despues`: con la carpeta ya pintada (o sin poder leerla: `false`), para dejar el aviso de lo que se acaba de hacer.
    private func navigate(_ path: String, registrar: Bool = true, despues: ((ExploradorSFTP, Bool) -> Void)? = nil) {
        guard edicion == nil, let fs else { return }
        let gen = generation
        let abiertas = path == current ? desplegadas.sorted() : []
        setStatus(L("Leyendo\u{2026}"))
        task = Task { [weak self] in
            do {
                let entries = try await fs.list(path)
                var leidas: [String: [RemoteEntry]] = [:]
                var vistas = Set(entries.map(\.path))
                for p in abiertas where vistas.contains(p) {          // (en orden: los padres antes que sus hijas)
                    guard let lista = try? await fs.list(p) else { continue }
                    leidas[p] = lista
                    vistas.formUnion(lista.map(\.path))
                }
                let hijas = leidas
                self?.deliver(gen) { me in
                    if registrar { me.historia.visit(from: me.current, to: path) }
                    me.show(path: path, entries: entries, hijos: hijas)
                    despues?(me, true)
                }
            } catch {
                self?.deliver(gen) { me in
                    me.setError(L("No se puede leer la carpeta: \(error.localizedDescription)"))
                    despues?(me, false)
                }
            }
        }
    }

    private func irPorHistoria(adelante: Bool) {
        guard edicion == nil, fs != nil,
              let p = adelante ? historia.goForward(from: current) : historia.goBack(from: current) else { return }
        navigate(p, registrar: false)
    }

    private func refrescarOReconectar() {
        if conectado { navigate(current, registrar: false) } else { reconectar?() }
    }

    private func alternarOcultos() {
        listado.showHidden.toggle()
        pintarBarra()
        pintarLista()
    }

    /// `hijos`: lo vuelto a leer de las carpetas desplegadas (las que no estén, se pliegan).
    private func show(path: String, entries: [RemoteEntry], hijos leidos: [String: [RemoteEntry]] = [:]) {
        if path != current {
            seleccion.clear()
            alNavegar?(path)
        }
        current = path
        entradas = entries
        hijos = leidos
        desplegadas = Set(leidos.keys)
        nombresActuales = Set(entries.map(\.name))
        seleccion.keep(Set(filasArbol.map(\.entry.path)))
        mensaje = nil
        escribirLaRuta(false)
        pintar()
    }

    /// Las filas que se ven: el árbol con lo desplegado, ordenado y filtrado (`RemoteListing.tree`, del núcleo).
    private var filasArbol: [(entry: RemoteEntry, depth: Int)] {
        listado.tree(entradas, expanded: desplegadas, children: hijos)
    }

    /// Lo elegido, en el orden de la lista (también para las flechas del explorador de dos paneles).
    var elegidas: [RemoteEntry] { seleccion.entries(in: filasArbol.map(\.entry)) }

    /// Una sola elegida (renombrar y editar).
    private var elegida: RemoteEntry? {
        let todas = elegidas
        return todas.count == 1 ? todas[0] : nil
    }

    /// Sobre qué actúa el menú de una fila: lo elegido si la fila está entre ello; si no, sólo esa.
    func objetivos(_ entry: RemoteEntry) -> [RemoteEntry] {
        seleccion.contains(entry.path) ? elegidas : [entry]
    }

    /// Clic: elige; Ctrl suma o quita; Mayús, desde la última pulsada (como el Explorador de Windows y el Finder).
    private func elegir(_ entry: RemoteEntry) {
        let antes = seleccion.paths
        seleccion.click(entry.path, rows: filasArbol.map(\.entry.path), adding: GetKeyState(Int32(VK_CONTROL)) < 0,
                        extending: GetKeyState(Int32(VK_SHIFT)) < 0)
        for path in antes.symmetricDifference(seleccion.paths).union([entry.path]) { pintarFila(path) }
        pintarBarra()
        pintarPie()
        alCambiar?()
    }

    // MARK: - para el explorador de dos paneles

    /// La conexión, si está lista.
    var sistema: (any RemoteFileSystem)? { conectado ? fs : nil }
    var carpeta: String { current }
    /// Los nombres que hay en `dir`, si ya está leída (la abierta o una desplegada).
    func nombres(en dir: String) -> [String]? { dir == current ? entradas.map(\.name) : hijos[dir]?.map(\.name) }

    /// ¿Se ve aquí alguna de esas carpetas de ese mismo servidor (la abierta o una desplegada)?
    func ensena(_ carpetas: Set<String>, de otro: any RemoteFileSystem) -> Bool {
        guard let fs = sistema, fs.isSameServer(as: otro) else { return false }
        return carpetas.contains(current) || !carpetas.isDisjoint(with: desplegadas)
    }

    /// Tras mover: se vuelve a leer, con lo movido elegido (si se ve) y el aviso de lo que haya fallado.
    func releer(elegir rutas: [String], aviso: String?) {
        guard conectado, edicion == nil else { return }
        if !rutas.isEmpty { seleccion = RemoteSelection(Set(rutas)) }
        navigate(current, registrar: false) { me, leida in
            if let aviso { me.setError(aviso) } else if !leida { me.setError(L("no se ha podido volver a leer la carpeta")) }
        }
    }

    /// Vuelve a leer la carpeta abierta (tras una copia) sin tocar «Atrás».
    func refrescar() { if conectado, edicion == nil { navigate(current, registrar: false) } }

    /// Un aviso en el pie (en rojo si es un error).
    func avisar(_ texto: String, error: Bool = false) { if error { setError(texto) } else { setStatus(texto) } }

    /// «Mostrar en el Explorador» del panel local: lo elegido o, sin nada elegido, la carpeta abierta.
    private func mostrarEnExplorador(_ entry: RemoteEntry?) {
        guard local, let ruta = LocalFileSystem.native(entry?.path ?? current, windows: true) else { return }
        ArchivosExplorador.mostrarEnExplorador(URL(fileURLWithPath: ruta))
    }

    /// ▸ de una carpeta: la lee y la despliega debajo (o la pliega).
    private func alternar(_ entry: RemoteEntry) {
        guard let fs, entry.isDirectory else { return }
        if desplegadas.contains(entry.path) {
            desplegadas.remove(entry.path)
            pintarLista()
            return
        }
        guard !cargando.contains(entry.path) else { return }
        cargando.insert(entry.path)
        pintarLista()
        let gen = generation
        Task { [weak self] in
            do {
                let lista = try await fs.list(entry.path)
                self?.deliver(gen) { me in
                    me.cargando.remove(entry.path)
                    me.hijos[entry.path] = lista
                    me.desplegadas.insert(entry.path)
                    me.pintarLista()
                }
            } catch {
                self?.deliver(gen) { me in
                    me.cargando.remove(entry.path)
                    me.pintarLista()
                    me.setError("✗ \(entry.name): \(error.localizedDescription)")
                }
            }
        }
    }

    /// «Escribir la ruta»: el campo en lugar de las migas (Intro va, Esc lo deja como estaba).
    private func escribirLaRuta(_ si: Bool) {
        guard !si || conectado else { return }
        if si { rutaBox.text = current }
        rutaBox.visibility = si ? .visible : .collapsed
        for pieza in [migasVisor as FrameworkElement, escribirRuta, copiarRuta] { pieza.visibility = si ? .collapsed : .visible }
        if si { _ = try? rutaBox.focus(.programmatic) }
    }

    // MARK: - pintar

    /// Todo lo que depende del estado: qué se ve, la barra, la ruta, la cabecera, la lista y el pie.
    private func pintar() {
        let ok = conectado
        barraRuta.visibility = ok ? .visible : .collapsed
        cabecera.visibility = ok ? .visible : .collapsed
        estadoPanel.visibility = ok ? .collapsed : .visible
        editor.view.visibility = ok && edicion != nil ? .visible : .collapsed
        listaVisor.visibility = ok && edicion == nil ? .visible : .collapsed
        if ok {
            pintarRuta()
            pintarCabecera()
            pintarLista()
        } else {
            pintarEstado()
        }
        pintarBarra()
        pintarPie()
    }

    private func pintarBarra() {
        let libre = conectado && edicion == nil
        let e = elegida, hay = !seleccion.isEmpty
        let renombra = fs?.renameDoesNotOverwrite == true
        atras.isEnabled = libre && !historia.back.isEmpty
        adelante.isEnabled = libre && !historia.forward.isEmpty
        arriba.isEnabled = libre && current != "/"
        inicio.isEnabled = libre
        actualizar.isEnabled = edicion == nil
        ToolTipService.setToolTip(actualizar, conectado ? L("Actualizar") : L("Reconectar"))
        nuevaCarpeta.isEnabled = libre
        enExplorador.isEnabled = libre
        if let glifoPanelLocal { EstiloMac.actual.marcarIcono(panelLocal, glifo: glifoPanelLocal, activo: localVisible) }
        ToolTipService.setToolTip(panelLocal, localVisible ? L("Ocultar el panel local") : L("Panel local: las carpetas de este equipo al lado"))
        ajustarBarra()
        subir.isEnabled = libre
        descargar.isEnabled = libre && hay
        enviarA.isEnabled = libre && hay
        renombrar.isEnabled = libre && e != nil && renombra
        editar.isEnabled = libre && e.map { $0.kind == .file && ArchivosExplorador.localName($0.name) != nil } == true && renombra
            && !local
        borrar.isEnabled = libre && hay
        mas.isEnabled = libre || abrirConsola != nil           // (la consola, también sin conexión, como en el Mac)
        filtro.isEnabled = conectado
        if let glifoOjo { EstiloMac.actual.marcarIcono(ojo, glifo: glifoOjo, activo: listado.showHidden) }
        mas.flyout = Self.menuAlAbrir { [weak self] menu in self?.rellenarMas(menu) }
    }

    /// Cuánta barra cabe, como el `ViewThatFits` del Mac: entera o sin atrás/adelante ni renombrar. Si tampoco cabe (la
    /// vista partida), la del lateral, con lo demás en «⋯»: en el Mac se corta por los lados.
    private enum Barra: CaseIterable { case entera, estrecha, minima }

    private func escondidas(en barra: Barra) -> [FrameworkElement] {
        var fuera: [FrameworkElement] = estrecho ? [subir, descargar, enviarA] : []        // (las flechas del medio)
        if alternarLocal == nil { fuera.append(panelLocal) }
        switch barra {
        case .entera: fuera.append(mas)
        case .estrecha: fuera += [mas, atras, adelante, renombrar]
        case .minima: fuera += [huecoModo, adelante, nuevaCarpeta, enviarA, renombrar] + rayasBarra
        }
        return fuera
    }

    /// Lo que ocupa: márgenes, iconos de 30, rayas de 5 y 6 entre piezas; y el filtro (110 como poco) y el ojo.
    private func necesita(_ barra: Barra) -> Double {
        let fuera = escondidas(en: barra)
        var total = barra == .minima ? 20.0 : 20.0 + 8 + 110 + 6 + 30
        for pieza in piezasBarra where !fuera.contains(where: { $0 === pieza }) {
            let raya = rayasBarra.contains { $0 === pieza }
            total += 6 + (pieza === huecoModo ? anchoModo : raya ? 5 : 30)
        }
        return total
    }

    private func ajustarBarra() {
        guard !compacto else { return }
        let barra = (local ? [Barra.entera, .minima] : Barra.allCases).first { necesita($0) <= ancho } ?? .minima
        let fuera = escondidas(en: barra)
        for pieza in piezasBarra { pieza.visibility = fuera.contains { $0 === pieza } ? .collapsed : .visible }
        filtro.visibility = barra == .minima ? .collapsed : .visible
        ojo.visibility = filtro.visibility
        filtro.width = min(local || estrecho ? 150 : 200, max(110, 110 + ancho - necesita(barra)))
        // (sin el campo a la vista, un filtro puesto escondería archivos sin decirlo)
        if barra == .minima, !filtro.text.isEmpty { filtro.text = "" }
    }

    /// «⋯» del lateral y de la barra mínima: lo que no cabe en la barra (como el Mac).
    private func rellenarMas(_ menu: MenuFlyout) {
        let item = PiezasExplorador.item
        let nueva = item(L("Nueva carpeta…")) { [weak self] in self?.beginNewFolder() }
        nueva.isEnabled = nuevaCarpeta.isEnabled
        menu.items.append(nueva)
        let renombrarItem = item(L("Renombrar…")) { [weak self] in
            if let e = self?.elegida { self?.beginRename(e) }
        }
        renombrarItem.isEnabled = renombrar.isEnabled
        menu.items.append(renombrarItem)
        menu.items.append(item(listado.showHidden ? L("Esconder los ocultos") : L("Mostrar los ocultos")) { [weak self] in
            self?.alternarOcultos()
        })
        if let abrirConsola { menu.items.append(item(L("Consola sftp"), abrirConsola)) }
        guard !local, !estrecho else { return }                 // (con dos paneles se envía desde el menú de la fila)
        menu.items.append(MenuFlyoutSeparator())
        for i in opcionesEnviar({ [weak self] in self?.elegidas ?? [] }) {
            if seleccion.isEmpty { i.isEnabled = false }
            menu.items.append(i)
        }
    }

    private func pintarRuta() {
        let e = EstiloMac.actual
        iconoRuta.text = local ? Glifo.equipo : esFTP ? Glifo.disco : Glifo.candado
        iconoRuta.foreground = local ? e.acento2 : esFTP ? e.aviso : e.bien
        ToolTipService.setToolTip(iconoRuta, local ? etiqueta : esFTP ? L("FTP: sin cifrar") : L("SFTP: cifrado (ssh)"))
        migas.children.clear()
        let piezas = PiezasExplorador.migas(current, alElegir: { [weak self] in self?.navigate($0) },
                                            preparar: { [weak self] boton, carpeta in
                                                self?.aceptarSueltas(en: boton, carpeta: { carpeta })
                                            })
        for miga in piezas { migas.children.append(miga) }
    }

    private var columnas: PiezasExplorador.Columnas {
        PiezasExplorador.Columnas(visibles: .fit(width: ancho, compact: compacto, twoPane: estrecho), compacto: compacto)
    }

    private func pintarCabecera() {
        cabecera.child = PiezasExplorador.cabecera(listado, columnas) { [weak self] clave in
            guard let self else { return }
            listado.sort(by: clave)
            pintarCabecera()
            pintarLista()
        }
        cabecera.height = 24
        cabecera.padding = Thickness(left: 10, top: 0, right: 10, bottom: 0)
        cabecera.borderThickness = Thickness(left: 0, top: 0, right: 0, bottom: 1)
    }

    private func pintarLista() {
        columnasPintadas = columnas
        list.children.clear()
        filas = [:]
        let visibles = filasArbol
        for (i, fila) in visibles.enumerated() { list.children.append(row(for: fila.entry, nivel: fila.depth, impar: i % 2 == 1)) }
        if visibles.isEmpty { list.children.append(PiezasExplorador.vacio(filtro: listado.filter.trimmingCharacters(in: .whitespaces))) }
        pintarPie()
    }

    private func row(for entry: RemoteEntry, nivel: Int, impar: Bool) -> FrameworkElement {
        let plegable = entry.isDirectory
            ? PiezasExplorador.Plegable(abierta: desplegadas.contains(entry.path), cargando: cargando.contains(entry.path),
                                        alternar: { [weak self] in self?.alternar(entry) })
            : nil
        let (grid, nombre) = PiezasExplorador.celdas(entry, columnas, nivel: nivel, plegable: plegable)
        let border = Border()
        border.child = grid
        border.height = 24
        border.padding = Thickness(left: 8, top: 0, right: 10, bottom: 0)   // (+2 de la raya de la elegida: 10, como el Mac)
        border.borderThickness = Thickness(left: 2, top: 0, right: 0, bottom: 0)
        ToolTipService.setToolTip(border, entry.path)
        AutomationProperties.setAutomationId(border, "SFTP_Fila_\(entry.name)")
        AutomationProperties.setName(border, entry.name)
        border.contextFlyout = menuFila(entry)
        border.tapped.addHandler { [weak self] _, _ in self?.elegir(entry) }
        border.doubleTapped.addHandler { [weak self] _, _ in
            guard let self else { return }
            if entry.isDirectory {
                navigate(entry.path)
            } else if let alTransferir {
                alTransferir([entry])                       // (con los dos paneles: al otro, como FileZilla)
            } else if !local {
                download([entry], preguntar: false)      // (doble clic: a Descargas, como el Mac)
            }
        }
        // (se coge la fila o lo elegido; sobre una carpeta se suelta dentro, y sobre un archivo, en su carpeta)
        arrastrable(border, entry)
        let destino = entry.isDirectory ? entry.path : RemotePath.parent(entry.path)
        var resaltar: ((Bool) -> Void)?
        if entry.isDirectory { resaltar = { [weak self] si in self?.pintarFila(entry.path, encima: si) } }
        aceptarSueltas(en: border, carpeta: { destino }, resaltar: resaltar)
        border.pointerEntered.addHandler { [weak self] _, _ in self?.pintarFila(entry.path, encima: true) }
        border.pointerExited.addHandler { [weak self] _, _ in self?.pintarFila(entry.path) }
        filas[entry.path] = PiezasExplorador.Fila(borde: border, nombre: nombre, entry: entry, impar: impar)
        pintarFila(entry.path)
        return border
    }

    private func pintarFila(_ path: String, encima: Bool = false) {
        guard let fila = filas[path] else { return }
        PiezasExplorador.pintar(fila, elegida: seleccion.contains(path), encima: encima)
    }

    /// El menú de una fila, en el orden del Mac (lo que FTP no puede hacer sin pisar, fuera).
    private func menuFila(_ entry: RemoteEntry) -> MenuFlyout {
        Self.menuAlAbrir { [weak self] menu in self?.rellenarMenuFila(menu, entry) }
    }

    private func rellenarMenuFila(_ menu: MenuFlyout, _ entry: RemoteEntry) {
        let item = PiezasExplorador.item
        let renombra = fs?.renameDoesNotOverwrite == true
        if entry.isDirectory {
            menu.items.append(item(L("Abrir")) { [weak self] in self?.navigate(entry.path) })
            menu.items.append(item(desplegadas.contains(entry.path) ? L("Plegar") : L("Desplegar aquí")) { [weak self] in
                self?.alternar(entry)
            })
        }
        // (lo elegido si la fila está entre ello, como el Mac; se decide al pulsar, no al pintar la fila)
        if let alTransferir {
            menu.items.append(item(local ? L("Subir al servidor") : L("Bajar al panel local")) { [weak self] in
                if let self { alTransferir(objetivos(entry)) }
            })
        }
        if local {
            menu.items.append(item(L("Mostrar en el Explorador")) { [weak self] in self?.mostrarEnExplorador(entry) })
        } else {
            menu.items.append(item(L("Descargar…")) { [weak self] in if let self { download(objetivos(entry)) } })
            for i in opcionesEnviar({ [weak self] in self?.objetivos(entry) ?? [] }) { menu.items.append(i) }
        }
        menu.items.append(MenuFlyoutSeparator())
        if renombra {
            menu.items.append(item(L("Renombrar…")) { [weak self] in self?.beginRename(entry) })
        }
        // (mover comprueba antes que no pise nada: vale también por FTP, como en el Mac)
        menu.items.append(item(L("Mover a…")) { [weak self] in if let self { beginMove(objetivos(entry)) } })
        menu.items.append(item(L("Copiar la ruta")) { _ = VistaTerminal.escribirPortapapeles(entry.path) })
        if entry.kind == .file {
            menu.items.append(item(L("Calcular / ver MD5…")) { [weak self] in self?.calcularMD5(entry) })
            if renombra, !local, ArchivosExplorador.localName(entry.name) != nil {
                menu.items.append(item(L("Editar…")) { [weak self] in self?.beginEdit(entry) })
            }
        }
        menu.items.append(MenuFlyoutSeparator())
        menu.items.append(item(local ? L("Llevar a la papelera") : L("Borrar…")) { [weak self] in
            if let self { beginDelete(objetivos(entry)) }
        })
    }

    /// Clic derecho en el hueco de la lista: lo de la carpeta abierta.
    private func menuCarpeta() -> MenuFlyout {
        let item = PiezasExplorador.item
        let menu = MenuFlyout()
        menu.items.append(item(L("Nueva carpeta…")) { [weak self] in self?.beginNewFolder() })
        if local {
            menu.items.append(item(L("Mostrar en el Explorador")) { [weak self] in self?.mostrarEnExplorador(nil) })
        } else {
            menu.items.append(item(L("Subir aquí…")) { [weak self] in self?.pickUploadFile() })
        }
        menu.items.append(item(L("Actualizar")) { [weak self] in self?.refrescarOReconectar() })
        return menu
    }

    /// Conectando o sin conexión (como el Mac: icono, título, motivo y botones).
    private func pintarEstado() {
        estadoPanel.children.clear()
        let piezas: [FrameworkElement]
        switch estado {
        case .conectado:
            return
        case .conectando:
            piezas = PiezasExplorador.conectando(etiqueta) { [weak self] in self?.cancelarConexion() }
        case .pideClave(let motivo):
            guard let acceso = accesoFTP else { return }
            tarjetaClave.show(cuenta: "\(acceso.user)@\(acceso.route.target.host)", guardarComo: acceso.guardarEn.account,
                              motivo: motivo, guardable: ofrecerGuardar)
            estadoPanel.children.append(tarjetaClave.view)
            tarjetaClave.enfocar()
            return
        case .fallo(let motivo):
            var ocultar: (() -> Void)?                  // (sólo al lado del terminal, como el Mac)
            if compacto { ocultar = { [weak self] in self?.cerrarLateral() } }
            piezas = PiezasExplorador.fallo(motivo, reintentar: { [weak self] in self?.reconectar?() }, ocultar: ocultar)
        }
        for pieza in piezas {
            pieza.horizontalAlignment = .center
            estadoPanel.children.append(pieza)
        }
    }

    /// El pie: el aviso (en rojo si es un error) o «N elementos · tamaño» y, en `acento`, «N elegidos»; a la derecha,
    /// «⇅ TRANSFERENCIAS» (si hay copias) y la conexión.
    private func pintarPie() {
        let e = EstiloMac.actual
        statusText.inlines.clear()
        if let mensaje {
            statusText.text = mensaje.texto
            statusText.foreground = mensaje.error ? e.mal : e.texto
        } else if conectado {
            let visibles = filasArbol.map(\.entry)
            let cuenta = Run()
            cuenta.text = L("\(visibles.count) elementos · \(ArchivosExplorador.human(RemoteListing.bytes(visibles)))")
            cuenta.foreground = e.apagado
            statusText.inlines.append(cuenta)
            if !seleccion.isEmpty {
                let elegidos = Run()
                elegidos.text = "   " + L("\(seleccion.count) elegidos")
                elegidos.foreground = e.acento
                statusText.inlines.append(elegidos)
            }
        } else {
            statusText.text = ""
        }
        etiquetaPie.text = compacto ? "" : etiqueta
    }

    /// Las copias han cambiado: el panel (si se ve) y la etiqueta del pie, como el Mac.
    private func pintarCopias(estructura: Bool) {
        let e = EstiloMac.actual
        let hay = !cola.trabajos.isEmpty
        let activas = cola.activas
        let color = activas > 0 ? e.aviso : e.acento2
        let texto = EstiloMac.letra(L("⇅ TRANSFERENCIAS \(activas)/\(cola.trabajos.count)"), tamano: 9.5, peso: 700, color: color)
        texto.characterSpacing = 60
        etiquetaCopias.content = texto
        etiquetaCopias.background = e.transparente
        etiquetaCopias.borderBrush = EstiloMac.pincel(activas > 0 ? e.tema.warning : e.tema.accent2, alfa: 0.6)
        EstiloMac.conservarColores(etiquetaCopias, encima: e.acento(alfa: 0.12), pulsado: e.acento(alfa: 0.2))
        etiquetaCopias.visibility = hay && !local ? .visible : .collapsed   // (con dos paneles, sólo en el del servidor)
        let ver = hay && verTransferencias && !local
        transferencias.view.visibility = ver ? .visible : .collapsed
        if ver { transferencias.pintar(estructura: estructura) }
    }

    // MARK: - renombrar, carpeta nueva y borrar

    private func beginRename(_ entry: RemoteEntry) {
        pendingAction = .rename(entry)
        actionCaption.text = L("Nuevo nombre de \u{00AB}\(entry.name)\u{00BB}")
        actionBox.text = entry.name
        actionBox.visibility = .visible
        actionConfirm.content = L("Renombrar")
        showActionBar()
    }

    private func beginEdit(_ entry: RemoteEntry) {
        guard edicion == nil, let fs, fs.renameDoesNotOverwrite, ArchivosExplorador.localName(entry.name) != nil else { return }
        let gen = generation
        cancelAction()
        setStatus(L("Abriendo «\(entry.name)»…"))
        task = Task { [weak self] in
            var downloaded: RemoteEditFile?
            do {
                let file = try await RemoteEdit.download(fs, entry.path, into: RemoteEdit.workspace)
                downloaded = file
                let data = try Data(contentsOf: file.local)
                guard let text = String(data: data, encoding: .utf8) else {
                    throw RemoteError(L("El archivo no es texto UTF-8"))
                }
                guard let self else { RemoteEdit.discard(file); return }
                self.deliver(gen, orElse: { RemoteEdit.discard(file) }) { me in
                    if let anterior = me.edicion { RemoteEdit.discard(anterior.file) }
                    me.edicion = (file, Self.lineasLF(text), text.contains("\r\n"))
                    me.editor.show(title: L("Editar «\(file.name)»"), hint: L("Guardar compara la versión del servidor antes de subir."),
                                   text: text, editable: true, confirmTitle: L("Guardar"))
                    me.mensaje = nil
                    me.pintar()
                }
            } catch {
                if let downloaded { RemoteEdit.discard(downloaded) }
                self?.deliver(gen) { $0.setError(error.localizedDescription) }
            }
        }
    }

    private func saveEdit(_ text: String) {
        guard !guardandoEdicion, let fs, let edit = edicion else { return }
        let normalizado = Self.lineasLF(text)
        if normalizado == edit.original && (try? RemoteEdit.localDigest(edit.file)) == edit.file.syncedMD5 {
            closeEditor()
            return
        }
        var contenido = edit.crlf ? normalizado.replacingOccurrences(of: "\n", with: "\r\n") : normalizado
        if edit.original.hasPrefix("\u{feff}"), !contenido.hasPrefix("\u{feff}") { contenido = "\u{feff}" + contenido }
        guard Int64(contenido.utf8.count) <= RemoteEdit.maxSize, !contenido.contains("\0") else {
            setError(L("El texto supera el límite de edición o contiene caracteres NUL"))
            return
        }
        guardandoEdicion = true
        let gen = generation
        let archivo = edit.file
        let texto = contenido
        let folder = current
        setStatus(L("Trabajando…"))
        task = Task { [weak self] in
            do {
                try Task.checkCancellation()
                try SafeFile.write(texto, to: archivo.local)
                let result = try await RemoteEdit.upload(fs, archivo)
                let entries: [RemoteEntry]?
                if case .uploaded = result { entries = try? await fs.list(folder) } else { entries = nil }
                self?.deliver(gen) { me in
                    me.guardandoEdicion = false
                    switch result {
                    case .uploaded(let uploaded):
                        RemoteEdit.discard(uploaded)
                        me.edicion = nil
                        me.closeEditor()
                        if let entries { me.show(path: folder, entries: entries) }
                        me.setStatus(L("Subido «\(uploaded.name)»"))
                    case .unchanged:
                        me.closeEditor()
                    case .conflict:
                        me.setError(L("El archivo remoto cambió. Tu copia se conserva en \(AppPaths.tilde(archivo.local.path))."))
                    }
                }
            } catch {
                self?.deliver(gen) {
                    $0.guardandoEdicion = false
                    $0.setError(error.localizedDescription)
                }
            }
        }
    }

    private func closeEditor() {
        guard !guardandoEdicion else { return }
        if let edicion { RemoteEdit.discard(edicion.file) }
        edicion = nil
        pintar()
    }

    private static func lineasLF(_ text: String) -> String {
        text.replacingOccurrences(of: "\r\n", with: "\n").replacingOccurrences(of: "\r", with: "\n")
    }

    private func beginMove(_ list: [RemoteEntry]) {
        guard let entry = list.first, edicion == nil, !moviendo else { return }
        pendingAction = .move(list)
        actionCaption.text = list.count == 1 ? L("Carpeta de destino para «\(entry.name)»") : L("Mover \(list.count) elementos a…")
        actionBox.text = current
        actionBox.visibility = .visible
        actionConfirm.content = L("Mover")
        showActionBar()
    }

    private func calcularMD5(_ entry: RemoteEntry) {
        guard let fs else { return }
        md5.enqueue = enqueue
        md5.calcular(entry, en: fs)
    }

    private func beginNewFolder() {
        guard edicion == nil, conectado else { return }
        pendingAction = .newFolder
        actionCaption.text = L("Nombre de la carpeta nueva")
        actionBox.text = ""
        actionBox.visibility = .visible
        actionConfirm.content = L("Crear")
        showActionBar()
    }

    /// Un solo aviso para todo lo elegido (como el Mac).
    private func beginDelete(_ list: [RemoteEntry]) {
        guard let entry = list.first, edicion == nil else { return }
        pendingAction = .delete(list)
        let carpetas = list.contains { $0.kind == .directory }
        if local {                                      // (este equipo: a la papelera, se puede recuperar)
            actionCaption.text = list.count == 1 ? L("¿Llevar «\(entry.name)» a la papelera?")
                : L("¿Llevar \(list.count) elementos a la papelera?")
        } else {
            actionCaption.text = (list.count == 1 ? L("\u{00BF}Borrar \u{00AB}\(entry.name)\u{00BB}?") : L("¿Borrar \(list.count) elementos?"))
                + (carpetas ? " " + L("Se borrar\u{00E1} todo su contenido.") : "")
        }
        actionBox.visibility = .collapsed
        actionConfirm.content = local ? L("A la papelera") : L("Borrar")
        showActionBar()
    }

    private func showActionBar() {
        setStatus("")
        actionBar.visibility = .visible
        if actionBox.visibility == .visible { _ = try? actionBox.focus(.programmatic) }
    }

    private func cancelAction() {
        pendingAction = nil
        actionBar.visibility = .collapsed
    }

    /// Hace la operacion pendiente y recarga la carpeta; si falla, el motivo va al pie.
    private func confirmAction() {
        guard let fs, let action = pendingAction else { return }
        if case .replaceUpload(let urls) = action {
            cancelAction()
            startUpload(urls, fs: fs)
            return
        }
        let typed = actionBox.text.trimmingCharacters(in: .whitespacesAndNewlines)
        if case .move(let lista) = action {
            guard let dir = RemoteOps.cleanDirectory(typed) else {
                setError(L("✗ Carpeta de destino no válida"))
                return
            }
            guard lista.contains(where: { RemoteOps.moveProblem($0, to: dir) != .sameFolder }) else {
                setError(L("Escribe una carpeta absoluta distinta de la de origen"))
                return
            }
            cancelAction()
            mover(lista, a: dir)
            return
        }
        switch action {
        case .rename(let entry):
            guard RemotePath.isValidName(typed), typed != entry.name else {
                setError(typed == entry.name ? L("Es el mismo nombre") : L("Nombre no v\u{00E1}lido: \u{00AB}\(typed)\u{00BB}"))
                return
            }
        case .newFolder:
            guard RemotePath.isValidName(typed) else {
                setError(L("Nombre no v\u{00E1}lido: \u{00AB}\(typed)\u{00BB}"))
                return
            }
        case .move, .delete, .replaceUpload:
            break
        }
        cancelAction()
        let gen = generation
        let folder = current
        let target = RemotePath.join(folder, typed)
        setStatus(L("Trabajando\u{2026}"))
        task = Task { [weak self] in
            guard let self else { return }
            var failed = ""
            var done = ""
            do {
                switch action {
                case .rename(let entry):
                    failed = L("No se puede renombrar \u{00AB}\(entry.name)\u{00BB}")
                    if try await fs.lookup(target) != nil { throw RemoteError(L("Ya existe \u{00AB}\(typed)\u{00BB} en esta carpeta")) }
                    try await fs.rename(entry.path, to: target)
                    done = L("\u{00AB}\(entry.name)\u{00BB} renombrado a \u{00AB}\(typed)\u{00BB}")
                case .newFolder:
                    failed = L("No se puede crear la carpeta \u{00AB}\(typed)\u{00BB}")
                    if try await fs.lookup(target) != nil { throw RemoteError(L("Ya existe \u{00AB}\(typed)\u{00BB} en esta carpeta")) }
                    try await fs.makeDirectory(target)
                    done = L("Carpeta \u{00AB}\(typed)\u{00BB} creada")
                case .delete(let list):
                    // (cada petición con tope, como el Mac: un servidor mudo no deja el explorador colgado; al primer
                    //  fallo se para y se dice cuál)
                    for entry in list {
                        failed = L("No se puede borrar \u{00AB}\(entry.name)\u{00BB}")
                        try await RemoteOps.removeRecursively(fs, entry, timeout: RemoteOps.callTimeout)
                    }
                    done = fs.movesToTrash ? (list.count == 1 ? L("«\(list[0].name)» llevado a la papelera")
                                                              : L("\(list.count) elementos llevados a la papelera"))
                        : list.count == 1 ? L("\u{00AB}\(list[0].name)\u{00BB} borrado") : L("\(list.count) elementos borrados")
                case .move, .replaceUpload:
                    return
                }
                // (hecho está, aunque después no se pueda volver a leer: se dice las dos cosas, sin darlo por fallido)
                self.deliver(gen) { me in
                    me.navigate(me.current, registrar: false) { me, leida in
                        me.setStatus(leida ? done : done + " · " + L("no se ha podido volver a leer la carpeta"))
                    }
                }
            } catch {
                let reason = error.localizedDescription
                ErrorLog.error("explorador", failed + ": " + reason)
                // (puede haber quedado a medias, p. ej. un borrado: se vuelve a leer lo que hay)
                self.deliver(gen) { me in
                    me.navigate(me.current, registrar: false) { me, _ in me.setError(failed + ": " + reason) }
                }
            }
        }
    }

    /// «Subir»: como en el Mac, lo elegido (uno o varios archivos, con el selector) se sube ya, preguntando si existe.
    private func pickUploadFile() {
        guard edicion == nil, conectado, let hwnd = GetActiveWindow() else { return }
        do {
            let urls = try SelectorArchivos.abrirVarios(titulo: L("Elegir archivo para subir"), tipo: L("Todos los archivos"),
                                                        patron: "*.*", owner: hwnd)
            if !urls.isEmpty { upload(urls) }
        } catch {
            ErrorLog.error("explorador", "selector de archivos: \(error.localizedDescription)")
            setError("✗ \(error.localizedDescription)")
        }
    }

    // MARK: - descargar y subir (en la cola de copias, como el Mac)

    /// Sin pisar nada; archivos y carpetas enteras. Se ve en «TRANSFERENCIAS». `preguntar`: se elige la carpeta
    /// (empezando en Descargas); si no, va a Descargas.
    private func download(_ list: [RemoteEntry], preguntar: Bool = true) {
        guard let fs, !list.isEmpty else { return }
        var carpeta = ArchivosExplorador.downloads
        if preguntar {
            guard let owner = GetActiveWindow() else { return }
            let que = list.count == 1 ? "«\(list[0].name)»" : L("\(list.count) elementos")
            guard let elegida = SelectorArchivos.carpeta(titulo: L("¿Dónde guardo \(que)?"), owner: owner, inicial: carpeta),
                  self.fs === fs else { return }        // (con el selector abierto, la conexión ha podido cambiar)
            carpeta = elegida
        }
        verTransferencias = true
        cola.bajar(list, de: fs, a: carpeta)
    }

    /// Como en el Mac: con cualquier protocolo y, si ya existe algo con ese nombre, preguntando antes de sustituirlo.
    func upload(_ urls: [URL]) {
        guard edicion == nil, let fs else { return }
        if let mal = urls.map(\.lastPathComponent).first(where: { !RemotePath.isValidName($0) }) {
            setError(L("Nombre no v\u{00E1}lido: \u{00AB}\(mal)\u{00BB}"))
            return
        }
        let choques = urls.map(\.lastPathComponent).filter(nombresActuales.contains)
        guard !choques.isEmpty else {
            startUpload(urls, fs: fs)
            return
        }
        pendingAction = .replaceUpload(urls)
        actionCaption.text = L("Ya existe en \(current): \(choques.prefix(3).joined(separator: ", "))") + " "
            + L("Se sustituirá lo que haya en el servidor.")
        actionBox.visibility = .collapsed
        actionConfirm.content = L("Sustituir")
        showActionBar()
    }

    /// Al acabar (bien, mal o cancelada), si sigue en esa carpeta de esa conexión, se vuelve a leer: se ve lo subido.
    private func startUpload(_ urls: [URL], fs: any RemoteFileSystem) {
        let gen = generation
        let folder = current
        verTransferencias = true
        cola.subir(urls, a: fs, carpeta: folder) { [weak self] in
            guard let self, generation == gen, current == folder, edicion == nil else { return }
            navigate(folder, registrar: false)
        }
    }

    // MARK: - utilidades

    /// Lo que se está haciendo o ya ha hecho (en el pie; vacío: vuelve el recuento).
    private func setStatus(_ text: String) {
        mensaje = text.isEmpty ? nil : (text, false)
        pintarPie()
    }

    /// Un fallo: en el pie, en rojo y en una línea (como el Mac).
    private func setError(_ text: String) {
        mensaje = (text, true)
        pintarPie()
    }
}
