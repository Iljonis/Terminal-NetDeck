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
    /// Han soltado aquí filas arrastradas desde otro explorador.
    var alSoltar: (([RemoteEntry], ExploradorSFTP) -> Void)?
    /// Se ha abierto otra carpeta (el panel local la recuerda).
    var alNavegar: ((String) -> Void)?
    /// Ha cambiado lo elegido o la conexión (las flechas del medio se encienden o se apagan).
    var alCambiar: (() -> Void)?
    /// El botón «Panel local» de la barra del servidor (nil: no sale).
    var alternarLocal: (() -> Void)?
    var localVisible = false { didSet { pintarBarra() } }
    /// Con el otro panel al lado: nombre, tamaño y fecha (sin permisos ni propietario), y sin subir ni descargar.
    var estrecho = false { didSet { if estrecho != oldValue { pintar() } } }
    let local: Bool

    /// Lo que se está arrastrando de una fila a otro explorador (de quién y qué).
    nonisolated(unsafe) private static var arrastre: (origen: ObjectIdentifier, entries: [RemoteEntry])?

    private enum Estado { case conectando, conectado, fallo(String) }
    private let compacto: Bool
    private var estado = Estado.conectando
    private var etiqueta = ""
    private var esFTP = false
    /// Volver a conectar con lo mismo («Reintentar»).
    private var reconectar: (() -> Void)?
    private var entradas: [RemoteEntry] = []
    private var listado = RemoteListing()
    private var historia = RemoteHistory()
    private var home = "/"
    /// La fila elegida (su ruta): sobre ella actúan los botones de la barra.
    private var seleccion: String?
    private var mensaje: (texto: String, error: Bool)?

    private let raiz = Grid()
    // barra de iconos
    private let barra = Border()
    private let atras = Button(), adelante = Button(), arriba = Button(), inicio = Button(), actualizar = Button()
    private let nuevaCarpeta = Button(), subir = Button(), descargar = Button(), renombrar = Button(), editar = Button()
    private let borrar = Button(), ojo = Button(), mas = Button(), ocultar = Button()
    private let panelLocal = Button(), enExplorador = Button()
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
        case move(RemoteEntry)
        case newFolder
        case delete(RemoteEntry)
        case replaceUpload(URL)
    }
    private var nombresActuales: Set<String> = []
    private var fs: (any RemoteFileSystem)?
    private var current = "/"
    private var generation = 0
    private var task: Task<Void, Never>?

    init(compacto: Bool = false, local: Bool = false) {
        self.compacto = compacto
        self.local = local
        for alto in [GridUnitType.auto, .auto, .auto, .auto, .star, .auto] {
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
        listaVisor.contextFlyout = menuCarpeta()
        listaVisor.allowDrop = true
        listaVisor.dragOver.addHandler { [weak self] _, args in
            guard let self, let args, let a = Self.arrastre, a.origen != ObjectIdentifier(self), conectado else { return }
            args.acceptedOperation = .copy
        }
        listaVisor.drop.addHandler { [weak self] _, _ in
            guard let self, let a = Self.arrastre, a.origen != ObjectIdentifier(self), conectado,
                  let otro = ExploradorSFTP.vivos[a.origen]?.valor else { return }
            Self.arrastre = nil
            alSoltar?(a.entries, otro)
        }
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
        statusText.isTextSelectionEnabled = true            // (el MD5 se copia de aquí)
        etiquetaPie.margin = Thickness(left: 12, top: 0, right: 0, bottom: 0)
        AutomationProperties.setAutomationId(statusText, "SFTP_Estado")
        pie.child = PiezasExplorador.enFila([(.star, [statusText]), (.auto, [etiquetaPie])])

        for (fila, elemento) in [(0, barra as FrameworkElement), (1, barraRuta), (2, cabecera), (3, actionBar),
                                 (4, listaVisor), (4, editor.view), (4, estadoPanel), (5, pie)] {
            Grid.setRow(elemento, Int32(fila))
            raiz.children.append(elemento)
        }
        view.content = raiz
        // (la lista lleva su propio desplazamiento: la barra, la ruta, la cabecera y el pie se quedan quietos)
        view.verticalScrollBarVisibility = .disabled
        view.horizontalScrollBarVisibility = .disabled
        view.visibility = .collapsed
        aplicarEstilo()
    }

    /// En la tarjeta del área principal, del alto de la ventana (como los Ajustes): hasta 720.
    func ajustarAlto(_ disponible: Double) { if !compacto { raiz.height = max(320, min(720, disponible)) } }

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
        let orden: [FrameworkElement] = compacto
            ? [atras, arriba, inicio, actualizar, subir, descargar, editar, borrar, mas]
            : local
            ? [atras, adelante, arriba, inicio, actualizar, PiezasExplorador.separador(), nuevaCarpeta, renombrar, borrar, enExplorador]
            : [panelLocal, atras, adelante, arriba, inicio, actualizar, PiezasExplorador.separador(), nuevaCarpeta, subir, descargar,
               renombrar, editar, borrar]
        for b in orden { izquierda.children.append(b) }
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
            // (la ✕ de la tarjeta queda encima de la esquina derecha, que es la del servidor)
            derecha.margin = Thickness(left: 8, top: 0, right: local ? 0 : 34, bottom: 0)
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
        descargar.click.addHandler { [weak self] _, _ in
            if let e = self?.elegida, !e.isDirectory { self?.download(e) }
        }
        renombrar.click.addHandler { [weak self] _, _ in if let e = self?.elegida { self?.beginRename(e) } }
        editar.click.addHandler { [weak self] _, _ in if let e = self?.elegida { self?.beginEdit(e) } }
        borrar.click.addHandler { [weak self] _, _ in if let e = self?.elegida { self?.beginDelete(e) } }
        ojo.click.addHandler { [weak self] _, _ in self?.alternarOcultos() }
        panelLocal.click.addHandler { [weak self] _, _ in self?.alternarLocal?() }
        enExplorador.click.addHandler { [weak self] _, _ in self?.mostrarEnExplorador(self?.elegida) }
        ocultar.click.addHandler { [weak self] _, _ in self?.cerrarLateral() }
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

    func connect(label: String, executable: String, arguments: [String], environment: [String: String]) {
        connect(label: label, ftp: false) {
            try await SFTPFileSystem.connect(label: label, executable: executable, arguments: arguments,
                                             environment: environment)
        }
    }

    func connectFTP(route: ConnectionRoute, user: String, password: String) {
        connect(label: route.title, ftp: true) {
            try await FTPFileSystem.connect(label: route.title, host: route.target.host, port: route.target.port,
                                            user: user, password: password)
        }
    }

    /// El panel local: las carpetas de este equipo, empezando en `inicio` (la última usada con esa conexión) o en
    /// Descargas.
    func conectarLocal(inicio: String?) {
        connect(label: LocalFileSystem.thisComputer, ftp: false) { LocalFileSystem(start: inicio) }
    }

    private func connect(label: String, ftp: Bool, open: @escaping @Sendable () async throws -> any RemoteFileSystem) {
        disconnect()
        let gen = generation
        etiqueta = label
        esFTP = ftp
        reconectar = { [weak self] in self?.connect(label: label, ftp: ftp, open: open) }
        entradas = []
        nombresActuales = []
        seleccion = nil
        historia = RemoteHistory()
        mensaje = nil
        estado = .conectando
        pintar()
        task = Task { [weak self] in
            var connection: (any RemoteFileSystem)?
            do {
                let fs = try await open()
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
                }
            } catch {
                await connection?.close()
                self?.deliver(gen) { me in
                    me.estado = .fallo(error.localizedDescription)
                    me.pintar()
                }
            }
        }
    }

    func disconnect() {
        if let edicion, !guardandoEdicion { RemoteEdit.discard(edicion.file) }
        edicion = nil
        guardandoEdicion = false
        cancelAction()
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

    /// Ya conectado (o conectando) a ese servidor: al volver a abrir el explorador se reutiliza, sin reconectar ni pedir
    /// otra vez la contraseña (como el panel del Mac al ocultarlo y mostrarlo).
    func sigueCon(_ label: String, ftp: Bool) -> Bool {
        guard etiqueta == label, esFTP == ftp else { return false }
        if case .conectando = estado { return true }
        return conectado
    }

    /// `registrar`: cuenta para «Atrás» (no al ir atrás o adelante, ni al actualizar).
    private func navigate(_ path: String, registrar: Bool = true) {
        guard edicion == nil, let fs else { return }
        let gen = generation
        setStatus(L("Leyendo\u{2026}"))
        task = Task { [weak self] in
            do {
                let entries = try await fs.list(path)
                self?.deliver(gen) { me in
                    if registrar { me.historia.visit(from: me.current, to: path) }
                    me.show(path: path, entries: entries)
                }
            } catch {
                self?.deliver(gen) { $0.setError(L("No se puede leer la carpeta: \(error.localizedDescription)")) }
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

    private func show(path: String, entries: [RemoteEntry]) {
        if path != current {
            seleccion = nil
            alNavegar?(path)
        }
        current = path
        entradas = entries
        nombresActuales = Set(entries.map(\.name))
        if let s = seleccion, !entries.contains(where: { $0.path == s }) { seleccion = nil }
        mensaje = nil
        escribirLaRuta(false)
        pintar()
    }

    private var elegida: RemoteEntry? { seleccion.flatMap { s in entradas.first { $0.path == s } } }

    private func elegir(_ entry: RemoteEntry) {
        let anterior = seleccion
        seleccion = entry.path
        for path in [anterior, seleccion].compactMap({ $0 }) { pintarFila(path) }
        pintarBarra()
        alCambiar?()
    }

    // MARK: - para el explorador de dos paneles

    /// La conexión, si está lista.
    var sistema: (any RemoteFileSystem)? { conectado ? fs : nil }
    var carpeta: String { current }
    var elegidas: [RemoteEntry] { elegida.map { [$0] } ?? [] }
    var nombres: [String] { entradas.map(\.name) }

    /// Vuelve a leer la carpeta abierta (tras una copia) sin tocar «Atrás».
    func refrescar() { if conectado, edicion == nil { navigate(current, registrar: false) } }

    /// Un aviso en el pie (en rojo si es un error).
    func avisar(_ texto: String, error: Bool = false) { if error { setError(texto) } else { setStatus(texto) } }

    /// «Mostrar en el Explorador» del panel local: lo elegido o, sin nada elegido, la carpeta abierta.
    private func mostrarEnExplorador(_ entry: RemoteEntry?) {
        guard local, let ruta = LocalFileSystem.native(entry?.path ?? current, windows: true) else { return }
        ArchivosExplorador.mostrarEnExplorador(URL(fileURLWithPath: ruta))
    }

    /// Para encontrar el explorador del que sale un arrastre (sin retenerlo).
    private final class Debil { weak var valor: ExploradorSFTP?; init(_ v: ExploradorSFTP) { valor = v } }
    nonisolated(unsafe) private static var vivos: [ObjectIdentifier: Debil] = [:]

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
        let e = elegida
        let renombra = fs?.renameDoesNotOverwrite == true
        atras.isEnabled = libre && !historia.back.isEmpty
        adelante.isEnabled = libre && !historia.forward.isEmpty
        arriba.isEnabled = libre && current != "/"
        inicio.isEnabled = libre
        actualizar.isEnabled = edicion == nil
        ToolTipService.setToolTip(actualizar, conectado ? L("Actualizar") : L("Reconectar"))
        nuevaCarpeta.isEnabled = libre
        enExplorador.isEnabled = libre
        panelLocal.visibility = alternarLocal == nil ? .collapsed : .visible
        if let glifoPanelLocal { EstiloMac.actual.marcarIcono(panelLocal, glifo: glifoPanelLocal, activo: localVisible) }
        ToolTipService.setToolTip(panelLocal, localVisible ? L("Ocultar el panel local") : L("Panel local: las carpetas de este equipo al lado"))
        for b in [subir, descargar] { b.visibility = estrecho ? .collapsed : .visible }   // (las flechas del medio)
        subir.isEnabled = libre
        descargar.isEnabled = libre && e.map { !$0.isDirectory } == true
        renombrar.isEnabled = libre && e != nil && renombra
        editar.isEnabled = libre && e.map { $0.kind == .file && ArchivosExplorador.localName($0.name) != nil } == true && renombra
            && !local
        borrar.isEnabled = libre && e != nil
        mas.isEnabled = libre
        filtro.isEnabled = conectado
        if let glifoOjo { EstiloMac.actual.marcarIcono(ojo, glifo: glifoOjo, activo: listado.showHidden) }
        if compacto { mas.flyout = menuMas(renombrar: renombrar.isEnabled) }
    }

    /// «⋯» del lateral: lo que no cabe en la barra (como el Mac).
    private func menuMas(renombrar puede: Bool) -> MenuFlyout {
        let item = PiezasExplorador.item
        let menu = MenuFlyout()
        menu.items.append(item(L("Nueva carpeta…")) { [weak self] in self?.beginNewFolder() })
        let renombrarItem = item(L("Renombrar…")) { [weak self] in
            if let e = self?.elegida { self?.beginRename(e) }
        }
        renombrarItem.isEnabled = puede
        menu.items.append(renombrarItem)
        menu.items.append(item(listado.showHidden ? L("Esconder los ocultos") : L("Mostrar los ocultos")) { [weak self] in
            self?.alternarOcultos()
        })
        return menu
    }

    private func pintarRuta() {
        let e = EstiloMac.actual
        iconoRuta.text = local ? Glifo.equipo : esFTP ? Glifo.disco : Glifo.candado
        iconoRuta.foreground = local ? e.acento2 : esFTP ? e.aviso : e.bien
        ToolTipService.setToolTip(iconoRuta, local ? etiqueta : esFTP ? L("FTP: sin cifrar") : L("SFTP: cifrado (ssh)"))
        migas.children.clear()
        for miga in PiezasExplorador.migas(current, alElegir: { [weak self] in self?.navigate($0) }) { migas.children.append(miga) }
    }

    private var columnas: PiezasExplorador.Columnas { compacto ? .compactas : estrecho ? .estrechas : .todas }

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
        list.children.clear()
        filas = [:]
        let visibles = listado.rows(entradas)
        for (i, entry) in visibles.enumerated() { list.children.append(row(for: entry, impar: i % 2 == 1)) }
        if visibles.isEmpty { list.children.append(PiezasExplorador.vacio(filtro: listado.filter.trimmingCharacters(in: .whitespaces))) }
        pintarPie()
    }

    private func row(for entry: RemoteEntry, impar: Bool) -> FrameworkElement {
        let (grid, nombre) = PiezasExplorador.celdas(entry, columnas)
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
                download(entry)
            }
        }
        if alSoltar != nil {                                // (a otro panel: se copia)
            border.canDrag = true
            border.dragStarting.addHandler { [weak self] _, args in
                guard let self else { return }
                Self.vivos[ObjectIdentifier(self)] = Debil(self)
                Self.arrastre = (ObjectIdentifier(self), [entry])
                try? args?.data.setText(entry.name)
            }
        }
        border.pointerEntered.addHandler { [weak self] _, _ in self?.pintarFila(entry.path, encima: true) }
        border.pointerExited.addHandler { [weak self] _, _ in self?.pintarFila(entry.path) }
        filas[entry.path] = PiezasExplorador.Fila(borde: border, nombre: nombre, entry: entry, impar: impar)
        pintarFila(entry.path)
        return border
    }

    private func pintarFila(_ path: String, encima: Bool = false) {
        guard let fila = filas[path] else { return }
        PiezasExplorador.pintar(fila, elegida: path == seleccion, encima: encima)
    }

    /// El menú de una fila, en el orden del Mac (lo que FTP no puede hacer sin pisar, fuera).
    private func menuFila(_ entry: RemoteEntry) -> MenuFlyout {
        let item = PiezasExplorador.item
        let menu = MenuFlyout()
        let renombra = fs?.renameDoesNotOverwrite == true
        if entry.isDirectory {
            menu.items.append(item(L("Abrir")) { [weak self] in self?.navigate(entry.path) })
        } else if !local {
            menu.items.append(item(L("Descargar")) { [weak self] in self?.download(entry) })
        }
        if let alTransferir {
            menu.items.append(item(local ? L("Subir al servidor") : L("Bajar al panel local")) { alTransferir([entry]) })
        }
        if local {
            menu.items.append(item(L("Mostrar en el Explorador")) { [weak self] in self?.mostrarEnExplorador(entry) })
        }
        menu.items.append(MenuFlyoutSeparator())
        if renombra {
            menu.items.append(item(L("Renombrar…")) { [weak self] in self?.beginRename(entry) })
            menu.items.append(item(L("Mover a…")) { [weak self] in self?.beginMove(entry) })
        }
        menu.items.append(item(L("Copiar la ruta")) { _ = VistaTerminal.escribirPortapapeles(entry.path) })
        if entry.kind == .file {
            menu.items.append(item(L("Calcular / ver MD5…")) { [weak self] in self?.digest(entry) })
            if renombra, !local, ArchivosExplorador.localName(entry.name) != nil {
                menu.items.append(item(L("Editar…")) { [weak self] in self?.beginEdit(entry) })
            }
        }
        menu.items.append(MenuFlyoutSeparator())
        menu.items.append(item(local ? L("Llevar a la papelera") : L("Borrar…")) { [weak self] in self?.beginDelete(entry) })
        return menu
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

    /// El pie: el aviso (en rojo si es un error) o «N elementos · tamaño»; a la derecha, la conexión.
    private func pintarPie() {
        let e = EstiloMac.actual
        if let mensaje {
            statusText.text = mensaje.texto
            statusText.foreground = mensaje.error ? e.mal : e.texto
        } else if conectado {
            let visibles = listado.rows(entradas)
            statusText.text = L("\(visibles.count) elementos · \(ArchivosExplorador.human(RemoteListing.bytes(visibles)))")
            statusText.foreground = e.apagado
        } else {
            statusText.text = ""
        }
        etiquetaPie.text = compacto ? "" : etiqueta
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

    private func beginMove(_ entry: RemoteEntry) {
        pendingAction = .move(entry)
        actionCaption.text = L("Carpeta de destino para «\(entry.name)»")
        actionBox.text = current
        actionBox.visibility = .visible
        actionConfirm.content = L("Mover")
        showActionBar()
    }

    private func digest(_ entry: RemoteEntry) {
        guard let fs else { return }
        let gen = generation
        setStatus(L("Calculando MD5…"))
        task = Task { [weak self] in
            do {
                let sum = try await TransferDigest.of(try await fs.openRead(entry.path))
                self?.deliver(gen) { $0.setStatus(L("MD5 de «\(entry.name)»") + ": " + sum) }
            } catch {
                self?.deliver(gen) { $0.setError(error.localizedDescription) }
            }
        }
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

    private func beginDelete(_ entry: RemoteEntry) {
        pendingAction = .delete(entry)
        actionCaption.text = local ? L("¿Llevar «\(entry.name)» a la papelera?")
            : L("\u{00BF}Borrar \u{00AB}\(entry.name)\u{00BB}?")
            + (entry.kind == .directory ? " " + L("Se borrar\u{00E1} todo su contenido.") : "")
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
        if case .replaceUpload(let url) = action {
            cancelAction()
            startUpload(url, fs: fs)
            return
        }
        let typed = actionBox.text.trimmingCharacters(in: .whitespacesAndNewlines)
        switch action {
        case .rename(let entry):
            guard RemotePath.isValidName(typed), typed != entry.name else {
                setError(typed == entry.name ? L("Es el mismo nombre") : L("Nombre no v\u{00E1}lido: \u{00AB}\(typed)\u{00BB}"))
                return
            }
        case .move(let entry):
            guard fs.renameDoesNotOverwrite, typed.hasPrefix("/"),
                  typed.split(separator: "/").allSatisfy({ RemotePath.isValidName(String($0)) }),
                  RemotePath.join(typed, entry.name) != entry.path else {
                setError(L("Escribe una carpeta absoluta distinta de la de origen"))
                return
            }
        case .newFolder:
            guard RemotePath.isValidName(typed) else {
                setError(L("Nombre no v\u{00E1}lido: \u{00AB}\(typed)\u{00BB}"))
                return
            }
        case .delete, .replaceUpload:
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
                case .move(let entry):
                    failed = L("No se puede mover «\(entry.name)»")
                    guard try await fs.lookup(typed) == .directory else {
                        throw RemoteError(L("La carpeta de destino no existe"))
                    }
                    let destino = RemotePath.join(typed, entry.name)
                    guard try await fs.lookup(destino) == nil else {
                        throw RemoteError(L("Ya existe «\(entry.name)» en esta carpeta"))
                    }
                    try await fs.rename(entry.path, to: destino)
                    done = L("«\(entry.name)» movido a «\(typed)»")
                case .newFolder:
                    failed = L("No se puede crear la carpeta \u{00AB}\(typed)\u{00BB}")
                    if try await fs.lookup(target) != nil { throw RemoteError(L("Ya existe \u{00AB}\(typed)\u{00BB} en esta carpeta")) }
                    try await fs.makeDirectory(target)
                    done = L("Carpeta \u{00AB}\(typed)\u{00BB} creada")
                case .delete(let entry):
                    failed = L("No se puede borrar \u{00AB}\(entry.name)\u{00BB}")
                    // (la regla del núcleo, la del Mac: carpetas con todo lo de dentro; en este equipo, a la papelera)
                    try await RemoteOps.removeRecursively(fs, entry, timeout: RemoteOps.callTimeout)
                    done = fs.movesToTrash ? L("«\(entry.name)» llevado a la papelera") : L("\u{00AB}\(entry.name)\u{00BB} borrado")
                case .replaceUpload:
                    return
                }
                let entries = try await fs.list(folder)
                self.deliver(gen) { me in
                    me.show(path: folder, entries: entries)
                    me.setStatus(done)
                }
            } catch {
                let reason = error.localizedDescription
                self.deliver(gen) { $0.setError(failed + ": " + reason) }
            }
        }
    }

    /// «Subir»: como en el Mac, lo elegido se sube ya (preguntando si existe).
    private func pickUploadFile() {
        guard edicion == nil, conectado, let hwnd = GetActiveWindow() else { return }
        guard let url = try? SelectorArchivos.abrir(titulo: L("Elegir archivo para subir"),
                                                     tipo: L("Todos los archivos"),
                                                     patron: "*.*", owner: hwnd) else { return }
        upload(url)
    }

    // MARK: - descargar y subir

    private func download(_ entry: RemoteEntry) {
        guard let fs else { return }
        guard let local = ArchivosExplorador.localName(entry.name) else {
            setError(L("Nombre no v\u{00E1}lido: \u{00AB}\(entry.name)\u{00BB}"))
            return
        }
        let gen = generation
        let destination = ArchivosExplorador.uniqueURL(ArchivosExplorador.downloads.appendingPathComponent(local))
        setStatus(L("Descargando \u{00AB}\(entry.name)\u{00BB}\u{2026}"))
        task = Task { [weak self] in
            let owner = self          // (`self` de [weak self] es una variable: no se puede capturar en el closure de progreso)
            var reader: (any RemoteReader)?
            do {
                try FileManager.default.createDirectory(at: ArchivosExplorador.downloads, withIntermediateDirectories: true)
                let total = entry.size ?? 0
                let source = try await fs.openRead(entry.path)
                reader = source
                let writer = try LocalFileWriter(url: destination)
                try await Transfer.copy(from: source, to: writer) { sent in
                    owner?.deliver(gen) { $0.setStatus(ArchivosExplorador.progress(L("Descargando \u{00AB}\(entry.name)\u{00BB}"), sent, total)) }
                }
                await source.close()
                self?.deliver(gen) { $0.setStatus(L("Descargado en \(destination.lastPathComponent)") + " \u{00B7} " + ArchivosExplorador.downloads.lastPathComponent) }
            } catch {
                await reader?.close()
                self?.deliver(gen) { $0.setError(L("No se puede descargar \u{00AB}\(entry.name)\u{00BB}: \(error.localizedDescription)")) }
            }
        }
    }

    /// Como en el Mac: con cualquier protocolo y, si ya existe, preguntando antes de sustituirlo.
    private func upload(_ url: URL) {
        guard edicion == nil, let fs else { return }
        let name = url.lastPathComponent
        guard RemotePath.isValidName(name) else {
            setError(L("Nombre no v\u{00E1}lido: \u{00AB}\(name)\u{00BB}"))
            return
        }
        guard nombresActuales.contains(name) else {
            startUpload(url, fs: fs)
            return
        }
        pendingAction = .replaceUpload(url)
        actionCaption.text = L("Ya existe en \(current): \(name)") + " " + L("Se sustituirá lo que haya en el servidor.")
        actionBox.visibility = .collapsed
        actionConfirm.content = L("Sustituir")
        showActionBar()
    }

    private func startUpload(_ url: URL, fs: any RemoteFileSystem) {
        let name = url.lastPathComponent
        let gen = generation
        let folder = current
        let remote = RemotePath.join(folder, name)
        let total = ((try? FileManager.default.attributesOfItem(atPath: url.path))?[.size] as? NSNumber)?.int64Value ?? 0
        setStatus(L("Subiendo \u{00AB}\(name)\u{00BB}\u{2026}"))
        task = Task { [weak self] in
            let owner = self
            var reader: LocalFileReader?
            do {
                let source = try LocalFileReader(url: url)
                reader = source
                let writer = try await AtomicRemoteWriter.open(fs, remote, verify: false)
                try await Transfer.copy(from: source, to: writer) { sent in
                    owner?.deliver(gen) { $0.setStatus(ArchivosExplorador.progress(L("Subiendo \u{00AB}\(name)\u{00BB}"), sent, total)) }
                }
                await source.close()
                let entries = try await fs.list(folder)
                self?.deliver(gen) { me in
                    me.show(path: folder, entries: entries)
                    me.setStatus(L("Subido \u{00AB}\(name)\u{00BB}"))
                }
            } catch {
                await reader?.close()
                self?.deliver(gen) { $0.setError(L("No se puede subir \u{00AB}\(name)\u{00BB}: \(error.localizedDescription)")) }
            }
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
