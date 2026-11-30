import Foundation
import NetDeckCore
import WinUI

/// El explorador SFTP/FTP de la tarjeta con dos paneles, como el del Mac (`TwoPaneBrowser`) y FileZilla: a la izquierda
/// las carpetas de este equipo (`ExploradorSFTP` en modo `local`, sobre `LocalFileSystem`) y a la derecha el servidor;
/// en medio, → sube lo elegido a la izquierda y ← baja lo elegido a la derecha. También se copia arrastrando una fila
/// de un panel al otro y con doble clic en un archivo. Si algo ya existe en el destino, una barra pregunta una vez:
/// sustituir, mantener los dos («nombre 2») o saltar (`TransferNames`). La copia la hace `TransferRunner` (núcleo, la
/// misma que el Mac): carpetas enteras, sin medio archivo en el destino y sin tocar el origen. El panel local se oculta
/// con «Panel local» de la barra del servidor y se recuerda (`SFTPPanelStore`, como el Mac).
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
    private let columnaLocal = ColumnDefinition()
    private let flechas = StackPanel()
    private let subir = Button(), bajar = Button()
    // la pregunta de los nombres repetidos
    private let conflicto = StackPanel()
    private let textoConflicto = TextBlock()
    private var alElegir: ((ConflictChoice) -> Void)?
    // las copias en marcha
    private let copias = StackPanel()

    /// Una copia en marcha: su línea («Copiando «x» 40 % (…)») y «Cancelar».
    private final class Copia: @unchecked Sendable {
        let titulo: String
        var fila: Grid?
        let texto = TextBlock()
        let cancelar = Button()
        var total: Int64 = 0
        var tarea: Task<Void, Never>?
        init(titulo: String) { self.titulo = titulo }
    }

    init() {
        for alto in [GridUnitType.auto, .star, .auto] {
            let fila = RowDefinition()
            fila.height = GridLength(value: 1, gridUnitType: alto)
            raiz.rowDefinitions.append(fila)
        }
        columnaLocal.width = GridLength(value: 1, gridUnitType: .star)
        contenido.columnDefinitions.append(columnaLocal)
        for ancho in [GridUnitType.auto, .star] {
            let c = ColumnDefinition()
            c.width = GridLength(value: 1, gridUnitType: ancho)
            contenido.columnDefinitions.append(c)
        }
        for (columna, pieza) in [(0, local.view as FrameworkElement), (1, flechas), (2, remoto.view)] {
            Grid.setColumn(pieza, Int32(columna))
            contenido.children.append(pieza)
        }
        montarFlechas()
        montarConflicto()
        copias.spacing = 2
        for (fila, pieza) in [(0, conflicto as FrameworkElement), (1, contenido), (2, copias)] {
            Grid.setRow(pieza, Int32(fila))
            raiz.children.append(pieza)
        }
        view.content = raiz
        view.verticalScrollBarVisibility = .disabled
        view.horizontalScrollBarVisibility = .disabled
        view.visibility = .collapsed                   // (lo enseña la ventana con `showPanel`, como los demás paneles)
        remoto.view.visibility = .visible               // (los dos nacen plegados; el local, hasta `prepararLocal`)
        columnaLocal.width = GridLength(value: 0, gridUnitType: .pixel)
        flechas.visibility = .collapsed
        local.estrecho = true
        local.alTransferir = { [weak self] in self?.copiar($0, de: self?.local, a: self?.remoto) }
        remoto.alTransferir = { [weak self] in self?.copiar($0, de: self?.remoto, a: self?.local) }
        local.alSoltar = { [weak self] entries, origen in self?.copiar(entries, de: origen, a: self?.local) }
        remoto.alSoltar = { [weak self] entries, origen in self?.copiar(entries, de: origen, a: self?.remoto) }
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

    func sigueCon(_ label: String, ftp: Bool) -> Bool { remoto.sigueCon(label, ftp: ftp) }

    func disconnect() {
        for copia in copiasEnMarcha { copia.tarea?.cancel() }
        remoto.disconnect()
        local.disconnect()
    }

    /// En la tarjeta del área principal, del alto de la ventana (como los Ajustes): hasta 720.
    func ajustarAlto(_ disponible: Double) { raiz.height = max(320, min(720, disponible)) }

    func aplicarEstilo() {
        let e = EstiloMac.actual
        remoto.aplicarEstilo()
        local.aplicarEstilo()
        flechas.background = e.barra
        e.vestirIcono(subir, Glifo.adelante, ayuda: L("Subir lo elegido al servidor"), id: "Doble_Subir")
        e.vestirIcono(bajar, Glifo.atras, ayuda: L("Bajar lo elegido a este equipo"), id: "Doble_Bajar")
        conflicto.background = e.panel(alfa: 0.6)
        textoConflicto.foreground = e.texto
        for copia in copiasEnMarcha { copia.texto.foreground = e.texto }
    }

    // MARK: - montaje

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

    private func montarConflicto() {
        conflicto.orientation = .horizontal
        conflicto.spacing = 8
        conflicto.padding = Thickness(left: 10, top: 6, right: 10, bottom: 6)
        conflicto.visibility = .collapsed
        textoConflicto.textWrapping = .wrap
        textoConflicto.maxWidth = 520
        textoConflicto.verticalAlignment = .center
        conflicto.children.append(textoConflicto)
        let opciones: [(String, String, ConflictChoice?)] = [
            (L("Sustituir"), "Doble_Sustituir", .replace), (L("Mantener los dos"), "Doble_MantenerLosDos", .keepBoth),
            (L("Saltar"), "Doble_Saltar", .skip), (L("Cancelar"), "Doble_CancelarCopia", nil)
        ]
        for (titulo, id, eleccion) in opciones {
            let b = Button()
            b.content = titulo
            AutomationProperties.setAutomationId(b, id)
            b.click.addHandler { [weak self] _, _ in
                guard let self else { return }
                let accion = alElegir
                alElegir = nil
                conflicto.visibility = .collapsed
                if let eleccion { accion?(eleccion) }
            }
            conflicto.children.append(b)
        }
    }

    private func mostrarLocal(_ visible: Bool, reconectar: Bool = false) {
        columnaLocal.width = visible ? GridLength(value: 1, gridUnitType: .star) : GridLength(value: 0, gridUnitType: .pixel)
        local.view.visibility = visible ? .visible : .collapsed
        flechas.visibility = visible ? .visible : .collapsed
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

    private var copiasEnMarcha: [Copia] = []

    /// De un panel al otro (o desde otro explorador soltado aquí), a la carpeta abierta del destino.
    private func copiar(_ entries: [RemoteEntry], de origen: ExploradorSFTP?, a destino: ExploradorSFTP?) {
        guard let origen, let destino, origen !== destino, !entries.isEmpty,
              let src = origen.sistema, let dst = destino.sistema else { return }
        let dir = destino.carpeta
        let nombres = entries.map(\.name)
        let hay = destino.nombres
        let mayusculas = destino.local                  // (el disco de Windows no distingue mayúsculas)
        let empezar: (ConflictChoice) -> Void = { [weak self] eleccion in
            let plan = TransferNames.plan(nombres, existing: hay, choice: eleccion, caseInsensitive: mayusculas)
            guard plan.values.contains(where: { $0 != nil }) else {
                destino.avisar(L("Nada que copiar: ya estaba todo en \(dir)"))
                return
            }
            self?.lanzar(entries, de: src, a: dst, dir: dir, plan: plan, destino: destino)
        }
        let choque = TransferNames.clashes(nombres, existing: hay, caseInsensitive: mayusculas)
        guard !choque.isEmpty else { return empezar(.replace) }
        textoConflicto.text = L("Ya existe en \(dir): \(choque.prefix(3).joined(separator: ", "))") + " · "
            + L("Sustituir, copiar con otro nombre («nombre 2») o saltar los que ya están.")
        alElegir = empezar
        conflicto.visibility = .visible
    }

    private func lanzar(_ entries: [RemoteEntry], de src: any RemoteFileSystem, a dst: any RemoteFileSystem, dir: String,
                        plan: [String: String?], destino: ExploradorSFTP) {
        let copia = Copia(titulo: entries.count == 1 ? entries[0].name : L("\(entries.count) elementos"))
        montarFila(copia)
        let enqueue = enqueue
        let accion = L("Copiando «\(copia.titulo)»")
        let events = TransferEvents(
            total: { n in enqueue { copia.total = n } },
            progress: { n in enqueue { copia.texto.text = ArchivosExplorador.progress(accion, n, copia.total) } })
        copia.tarea = Task { [weak self] in
            var fallo: String?
            do {
                try await TransferRunner.copy(entries, from: src, to: dst, dir: dir, names: plan, verify: false, events: events)
            } catch {
                fallo = Task.isCancelled ? L("Cancelada") : error.localizedDescription
            }
            enqueue {
                guard let self else { return }
                self.quitarFila(copia)
                if let fallo {
                    destino.avisar("✗ \(copia.titulo): \(fallo)", error: true)
                } else {
                    destino.refrescar()
                    destino.avisar(L("Copiado «\(copia.titulo)» en \(dir)"))
                }
            }
        }
    }

    private func montarFila(_ copia: Copia) {
        let e = EstiloMac.actual
        copia.texto.text = L("Copiando «\(copia.titulo)»") + "\u{2026}"
        copia.texto.fontSize = 11
        copia.texto.foreground = e.texto
        copia.texto.verticalAlignment = .center
        copia.texto.textTrimming = .characterEllipsis
        copia.cancelar.content = L("Cancelar")
        copia.cancelar.click.addHandler { _, _ in copia.tarea?.cancel() }
        let fila = PiezasExplorador.enFila([(.star, [copia.texto]), (.auto, [copia.cancelar])])
        fila.margin = Thickness(left: 10, top: 2, right: 10, bottom: 2)
        copia.fila = fila
        copiasEnMarcha.append(copia)
        copias.children.append(fila)
    }

    /// (como el resto de la interfaz de Windows: se vacía y se vuelve a llenar, sin buscar la pieza en la lista)
    private func quitarFila(_ copia: Copia) {
        copiasEnMarcha.removeAll { $0 === copia }
        copias.children.clear()
        for c in copiasEnMarcha { if let fila = c.fila { copias.children.append(fila) } }
    }
}
