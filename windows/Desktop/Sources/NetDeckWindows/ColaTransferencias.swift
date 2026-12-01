import Foundation
import NetDeckCore

/// Una copia (en curso o acabada): del servidor a una carpeta de Windows o de Windows al servidor. Lo que cuenta y su
/// texto, del núcleo (`TransferStatus`, el mismo que el `TransferJob` del Mac). `status` sólo se toca en el hilo de
/// WinUI.
/// no verificado en Windows
final class TrabajoTransferencia: @unchecked Sendable {
    let id = UUID()
    let titulo: String
    let desde: String
    let hacia: String
    var status = TransferStatus()
    fileprivate var tarea: Task<Void, Never>?

    init(titulo: String, desde: String, hacia: String) {
        self.titulo = titulo
        self.desde = desde
        self.hacia = hacia
    }

    func cancelar() { tarea?.cancel() }
}

/// Las copias de todos los exploradores de la ventana (abajo de cualquiera, como el `TransferCenter` del Mac). Copiar y
/// contar lo hace el núcleo (`TransferRun`); aquí se lanzan, se cancelan y se avisa a quien las pinta. Todo lo que llega
/// de las copias pasa por `enqueue` (el `DispatcherQueue` de la ventana, que pone la app): no se usa `MainActor`.
/// no verificado en Windows
final class ColaTransferencias: @unchecked Sendable {
    static let compartida = ColaTransferencias()

    /// Ejecuta una acción en el hilo de WinUI (lo pone la ventana).
    var enqueue: (@escaping () -> Void) -> Void = { $0() }
    private(set) var trabajos: [TrabajoTransferencia] = []
    /// Quién pinta la lista: `estructura` si han cambiado las copias (no sólo su progreso).
    private var avisos: [(dueno: Debil, cambio: (_ estructura: Bool) -> Void)] = []

    private final class Debil {
        weak var objeto: AnyObject?
        init(_ o: AnyObject) { objeto = o }
    }

    /// «Comprobar MD5» (la misma clave que el ajuste del Mac, `verifyTransfers`).
    var verificar: Bool {
        get { UserDefaults.standard.object(forKey: "verifyTransfers") as? Bool ?? true }
        set { UserDefaults.standard.set(newValue, forKey: "verifyTransfers") }
    }

    var activas: Int { trabajos.filter { !$0.status.finished }.count }

    func observar(_ dueno: AnyObject, _ cambio: @escaping (_ estructura: Bool) -> Void) {
        avisos.removeAll { $0.dueno.objeto == nil || $0.dueno.objeto === dueno }
        avisos.append((Debil(dueno), cambio))
    }

    func quitarAcabadas() {
        trabajos.removeAll { $0.status.finished }
        avisar(estructura: true)
    }

    /// Del servidor a una carpeta de Windows, sin pisar nada («nombre (2).ext») y con nombres que Windows admite.
    func bajar(_ entries: [RemoteEntry], de fs: any RemoteFileSystem, a carpeta: URL) {
        let trabajo = TrabajoTransferencia(titulo: entries.count == 1 ? entries[0].name : L("\(entries.count) elementos"),
                                           desde: fs.label, hacia: AppPaths.tilde(carpeta.path))
        let verificar = verificar
        lanzar(trabajo, alAcabar: nil) { informe in
            try FileManager.default.createDirectory(at: carpeta, withIntermediateDirectories: true)
            try await TransferRun.download(entries, from: fs, to: carpeta, verify: verificar,
                                           localName: { ArchivosExplorador.localName($0) },
                                           freeName: { ArchivosExplorador.uniqueURL($0) }, report: informe)
        }
    }

    /// De Windows al servidor (archivos o carpetas enteras). `alAcabar`: en el hilo de WinUI, bien, mal o cancelada (que
    /// el explorador vuelva a leer la carpeta y se vea lo subido).
    func subir(_ urls: [URL], a fs: any RemoteFileSystem, carpeta dir: String, alAcabar: @escaping () -> Void) {
        let trabajo = TrabajoTransferencia(titulo: urls.count == 1 ? urls[0].lastPathComponent : L("\(urls.count) elementos"),
                                           desde: L("Este equipo"), hacia: "\(fs.label):\(dir)")
        let verificar = verificar
        lanzar(trabajo, alAcabar: alAcabar) { informe in
            try await TransferRun.upload(urls, to: fs, dir: dir, verify: verificar, report: informe)
        }
    }

    /// Entre dos exploradores (el panel local y el servidor del explorador de dos paneles, o dos servidores), en
    /// memoria. `nombres`: con qué nombre va cada uno (`TransferNames.plan`: «nombre 2» o nil, que se salta).
    /// `alAcabar`: en el hilo de WinUI, bien, mal o cancelada (el destino vuelve a leer su carpeta).
    func copiar(_ entries: [RemoteEntry], de src: any RemoteFileSystem, a dst: any RemoteFileSystem, carpeta dir: String,
                nombres: [String: String?], alAcabar: @escaping () -> Void) {
        let trabajo = TrabajoTransferencia(titulo: entries.count == 1 ? entries[0].name : L("\(entries.count) elementos"),
                                           desde: src.label, hacia: "\(dst.label):\(dir)")
        let verificar = verificar
        lanzar(trabajo, alAcabar: alAcabar) { informe in
            try await TransferRun.bridge(entries, from: src, to: dst, dir: dir, names: nombres, verify: verificar, report: informe)
        }
    }

    private func lanzar(_ trabajo: TrabajoTransferencia, alAcabar: (() -> Void)?,
                        _ cuerpo: @escaping @Sendable (TransferReport) async throws -> Void) {
        trabajos.insert(trabajo, at: 0)
        TransferQueue.trim(&trabajos) { $0.status.finished }       // (como mucho 30: fuera las acabadas más antiguas)
        trabajo.status.state = .running
        trabajo.status.started = Date()
        DebugLog.log("transferencia", "«\(trabajo.titulo)»: \(trabajo.desde) → \(trabajo.hacia)")
        avisar(estructura: true)
        let informe = informe(de: trabajo)
        trabajo.tarea = Task { [weak self] in
            var final = TransferState.done
            do {
                try await cuerpo(informe)
            } catch {
                final = Task.isCancelled ? .cancelled : .failed(error.localizedDescription)
                if !Task.isCancelled {
                    ErrorLog.error("transferencia", "«\(trabajo.titulo)» \(trabajo.desde) → \(trabajo.hacia): \(error.localizedDescription)")
                }
            }
            let estado = final
            self?.enqueue { [weak self] in
                trabajo.status.state = estado
                if estado == .done {
                    DebugLog.log("transferencia", "«\(trabajo.titulo)» acabada (\(trabajo.status.files) archivos, \(trabajo.status.done) bytes)")
                }
                self?.avisar(estructura: false)
                alAcabar?()
            }
        }
    }

    /// Lo que cuenta la copia, llevado al hilo de WinUI.
    private func informe(de trabajo: TrabajoTransferencia) -> TransferReport {
        let enqueue = enqueue
        let avisar: @Sendable () -> Void = { [weak self] in self?.avisar(estructura: false) }
        return TransferReport(
            planned: { n in enqueue { trabajo.status.total = n; avisar() } },
            copied: { n in enqueue { trabajo.status.done = max(trabajo.status.done, n); avisar() } },
            fileDone: { n, verificado in enqueue { trabajo.status.finishedFile(upTo: n, verified: verificado); avisar() } })
    }

    private func avisar(estructura: Bool) {
        avisos.removeAll { $0.dueno.objeto == nil }
        for aviso in avisos { aviso.cambio(estructura) }
    }
}
