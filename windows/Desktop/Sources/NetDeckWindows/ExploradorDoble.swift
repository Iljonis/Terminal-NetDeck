import Foundation
import NetDeckCore
import WinUI

/// El explorador SFTP/FTP de una pestaña SFTP/FTP, con dos paneles, como el del Mac (`TwoPaneBrowser`) y FileZilla: a la izquierda
/// las carpetas de este equipo (`ExploradorSFTP` en modo `local`, sobre `LocalFileSystem`) y a la derecha el servidor;
/// en medio, → sube lo elegido a la izquierda y ← baja lo elegido a la derecha. También se copia arrastrando una fila
/// de un panel al otro y con doble clic en un archivo. Si algo ya existe en el destino, una barra pregunta una vez:
/// sustituir, mantener los dos («nombre 2») o saltar (`TransferNames`). La copia va a la cola de todas las pestañas
/// (`ColaTransferencias`, que se ve en «TRANSFERENCIAS» del panel del servidor) y la hace `TransferRun.bridge` (núcleo,
/// la misma que el Mac): carpetas enteras, sin medio archivo en el destino y sin tocar el origen. El panel local se oculta
/// con «Panel local» de la barra del servidor y se recuerda (`SFTPPanelStore`, como el Mac). El borde entre los dos
/// paneles se arrastra (`PaneSplit`, del núcleo, reparte el ancho sin dejar a ninguno por debajo de su mínimo) y un
/// doble clic lo vuelve a poner a mitad y mitad.
/// `@unchecked Sendable`: como `ExploradorSFTP`, los controles sólo se tocan en el hilo de WinUI (`enqueue`).
/// no verificado en Windows
final class ExploradorDoble: @unchecked Sendable {
    /// Como el de `ExploradorSFTP` (lo que espera `showPanel`), sin desplazamiento propio: cada lista lleva el suyo.
    let view = ScrollViewer()
    private let raiz = Grid()
    let remoto = ExploradorSFTP()
    let local = ExploradorSFTP(local: true)
    var onClose: (() -> Void)? {
        get { remoto.onClose }
        set { remoto.onClose = newValue }
    }
    /// Ejecuta una acción en el hilo de WinUI (lo pone la ventana).
    var enqueue: (@escaping () -> Void) -> Void = { $0() } {
        didSet {
            remoto.enqueue = enqueue
            local.enqueue = enqueue
        }
    }
    // Lo recordado (lo conecta la ventana con su `SFTPPanelStore`, el mismo que el del lateral).
    var carpetaRecordada: (String) -> String? = { _ in nil }
    var recordarCarpeta: (String, String) -> Void = { _, _ in }
    var panelLocalVisible: () -> Bool = { true }
    var recordarPanelLocal: (Bool) -> Void = { _ in }

    /// La conexión del servidor (su `SFTPPanel.key`): con ella se recuerda la carpeta local.
    private var clave = ""
    private let contenido = Grid()
    private let columnaLocal = ColumnDefinition(), columnaAsa = ColumnDefinition(), columnaFlechas = ColumnDefinition()
    private let columnaRemoto = ColumnDefinition()
    private let flechas = StackPanel()
    // el borde que se arrastra entre los dos paneles (6 de ancho, con la raya de 2 en medio)
    private let asa = Border()
    private let rayaAsa = Border()
    /// La parte del ancho que se lleva el panel local (`PaneSplit`).
    private var fraccion = PaneSplit.fallback
    private var arrastrando = false
    private var conRaton = false
    private let subir = Button(), bajar = Button()
    // la pregunta de los nombres repetidos: una, a todo lo ancho, para los dos paneles
    private let conflicto = BarraConflicto(prefijo: "Doble")

    init() {
        for alto in [GridUnitType.auto, .star] {
            let fila = RowDefinition()
            fila.height = GridLength(value: 1, gridUnitType: alto)
            raiz.rowDefinitions.append(fila)
        }
        columnaAsa.width = GridLength(value: 6, gridUnitType: .pixel)
        columnaFlechas.width = GridLength(value: 1, gridUnitType: .auto)
        for c in [columnaLocal, columnaAsa, columnaFlechas, columnaRemoto] { contenido.columnDefinitions.append(c) }
        aplicarFraccion()
        for (columna, pieza) in [(0, local.view as FrameworkElement), (1, asa), (2, flechas), (3, remoto.view)] {
            Grid.setColumn(pieza, Int32(columna))
            contenido.children.append(pieza)
        }
        montarAsa()
        montarFlechas()
        remoto.conflictos = conflicto
        local.conflictos = conflicto
        for (fila, pieza) in [(0, conflicto.view as FrameworkElement), (1, contenido)] {
            Grid.setRow(pieza, Int32(fila))
            raiz.children.append(pieza)
        }
        view.content = raiz
        view.verticalScrollBarVisibility = .disabled
        view.horizontalScrollBarVisibility = .disabled
        remoto.view.visibility = .visible               // (los dos nacen plegados; el local, hasta `prepararLocal`)
        mostrarColumnas(false)
        local.estrecho = true
        local.alTransferir = { [weak self] in self?.copiar($0, de: self?.local, a: self?.remoto) }
        remoto.alTransferir = { [weak self] in self?.copiar($0, de: self?.remoto, a: self?.local) }
        local.alCambiar = { [weak self] in self?.pintarFlechas() }
        remoto.alCambiar = { [weak self] in self?.pintarFlechas() }
        local.alNavegar = { [weak self] carpeta in
            guard let self, !clave.isEmpty else { return }
            recordarCarpeta(carpeta, clave)
        }
        remoto.alternarLocal = { [weak self] in
            guard let self else { return }
            let visible = !panelLocalVisible()
            recordarPanelLocal(visible)
            mostrarLocal(visible)
        }
        aplicarEstilo()
    }

    // MARK: - lo que usa la ventana

    /// Antes de conectar el servidor: el panel local, en la última carpeta usada con esa conexión (si se ve).
    func prepararLocal(clave nueva: String) {
        let otra = nueva != clave
        clave = nueva
        mostrarLocal(panelLocalVisible(), reconectar: otra)
    }

    func disconnect() {
        remoto.disconnect()
        local.disconnect()
    }

    /// El punto de la pestaña y cuándo cambia: los del servidor.
    var punto: ExploradorSFTP.Punto { remoto.punto }
    var alCambiarEstado: (() -> Void)? {
        get { remoto.alCambiarEstado }
        set { remoto.alCambiarEstado = newValue }
    }

    /// Al pasar a otra ventana (la pestaña sale a la suya o vuelve): WinUI ata cada menú y globo de ayuda a la primera
    /// ventana en que se abre y, abierto en otra, cierra la app. Se hacen de nuevo.
    func cambiaDeVentana() {
        remoto.rehacerMenus()
        local.rehacerMenus()
        aplicarEstilo()
        pintarFlechas()
    }

    func aplicarEstilo() {
        let e = EstiloMac.actual
        remoto.aplicarEstilo()
        local.aplicarEstilo()
        flechas.background = e.barra
        pintarAsa()
        ToolTipService.setToolTip(asa, L("Arrastra para cambiar el ancho de los paneles (doble clic: mitad y mitad)"))
        e.vestirIcono(subir, Glifo.adelante, ayuda: L("Subir lo elegido al servidor"), id: "Doble_Subir")
        e.vestirIcono(bajar, Glifo.atras, ayuda: L("Bajar lo elegido a este equipo"), id: "Doble_Bajar")
        conflicto.aplicarEstilo()
    }

    // MARK: - montaje

    /// El borde arrastrable: pulsar y mover lo lleva (la regla, `PaneSplit`); doble clic, mitad y mitad.
    private func montarAsa() {
        asa.background = EstiloMac.actual.transparente             // (transparente pero con clic)
        rayaAsa.width = 2
        rayaAsa.horizontalAlignment = .center
        asa.child = rayaAsa
        AutomationProperties.setAutomationId(asa, "Doble_Separador")
        asa.pointerEntered.addHandler { [weak self] _, _ in
            self?.conRaton = true
            self?.pintarAsa()
        }
        asa.pointerExited.addHandler { [weak self] _, _ in
            self?.conRaton = false
            self?.pintarAsa()
        }
        asa.pointerPressed.addHandler { [weak self] _, args in
            guard let self, let args, let punto = try? args.getCurrentPoint(contenido),
                  punto.properties.isLeftButtonPressed else { return }
            arrastrando = true
            _ = try? asa.capturePointer(args.pointer)
            pintarAsa()
            args.handled = true
        }
        asa.pointerMoved.addHandler { [weak self] _, args in
            guard let self, arrastrando, let args, let punto = try? args.getCurrentPoint(contenido) else { return }
            let usable = contenido.actualWidth - columnaAsa.width.value - flechas.actualWidth
            fraccion = PaneSplit.fraction(at: Double(punto.position.x), usable: usable)
            aplicarFraccion()
            args.handled = true
        }
        asa.pointerReleased.addHandler { [weak self] _, args in
            guard let self, arrastrando, let args else { return }
            arrastrando = false
            try? asa.releasePointerCapture(args.pointer)
            pintarAsa()
            args.handled = true
        }
        asa.pointerCaptureLost.addHandler { [weak self] _, _ in
            self?.arrastrando = false
            self?.pintarAsa()
        }
        asa.doubleTapped.addHandler { [weak self] _, args in
            guard let self else { return }
            fraccion = PaneSplit.fallback
            aplicarFraccion()
            args?.handled = true
        }
    }

    /// La raya: del panel; en `acento` al pasar el ratón o al arrastrar.
    private func pintarAsa() {
        let e = EstiloMac.actual
        rayaAsa.background = conRaton || arrastrando ? e.acento : e.panel
    }

    /// Los dos paneles se reparten el ancho por `fraccion` (en estrellas: al cambiar la ventana siguen la proporción).
    private func aplicarFraccion() {
        columnaLocal.width = GridLength(value: fraccion * 1000, gridUnitType: .star)
        columnaRemoto.width = GridLength(value: (1 - fraccion) * 1000, gridUnitType: .star)
    }

    /// Con el panel local a la vista, sus dos columnas y el borde; sin él, el del servidor ocupa todo.
    private func mostrarColumnas(_ visible: Bool) {
        if visible {
            aplicarFraccion()
            columnaAsa.width = GridLength(value: 6, gridUnitType: .pixel)
        } else {
            columnaLocal.width = GridLength(value: 0, gridUnitType: .pixel)
            columnaAsa.width = GridLength(value: 0, gridUnitType: .pixel)
            columnaRemoto.width = GridLength(value: 1, gridUnitType: .star)
        }
        asa.visibility = visible ? .visible : .collapsed
        flechas.visibility = visible ? .visible : .collapsed
    }

    private func montarFlechas() {
        flechas.orientation = .vertical
        flechas.spacing = 10
        flechas.verticalAlignment = .stretch
        flechas.padding = Thickness(left: 4, top: 0, right: 4, bottom: 0)
        let hueco = Border()
        hueco.height = 140
        for pieza in [hueco as FrameworkElement, subir, bajar] { flechas.children.append(pieza) }
        subir.click.addHandler { [weak self] _, _ in
            guard let self else { return }
            copiar(local.elegidas, de: local, a: remoto)
        }
        bajar.click.addHandler { [weak self] _, _ in
            guard let self else { return }
            copiar(remoto.elegidas, de: remoto, a: local)
        }
    }

    private func mostrarLocal(_ visible: Bool, reconectar: Bool = false) {
        mostrarColumnas(visible)
        local.view.visibility = visible ? .visible : .collapsed
        remoto.localVisible = visible
        remoto.estrecho = visible
        if visible, reconectar || local.sistema == nil {
            local.conectarLocal(inicio: clave.isEmpty ? nil : carpetaRecordada(clave))
        }
        pintarFlechas()
    }

    private func pintarFlechas() {
        let listos = local.sistema != nil && remoto.sistema != nil
        subir.isEnabled = listos && !local.elegidas.isEmpty
        bajar.isEnabled = listos && !remoto.elegidas.isEmpty
        ToolTipService.setToolTip(subir, L("Subir lo elegido al servidor (a \(remoto.carpeta))"))
        ToolTipService.setToolTip(bajar, L("Bajar lo elegido a este equipo (a \(local.carpeta))"))
    }

    // MARK: - copiar

    /// De un panel al otro, a la carpeta abierta del destino (arrastrando se ocupa cada panel).
    private func copiar(_ entries: [RemoteEntry], de origen: ExploradorSFTP?, a destino: ExploradorSFTP?) {
        guard let origen, let destino else { return }
        destino.copiar(entries, de: origen, a: destino)
    }
}
