import Foundation
import NetDeckCore

/// Las copias de todos los exploradores (`TransferCenter`, del núcleo) con lo que pone Windows: el ajuste «Comprobar MD5», los
/// nombres que admite el disco y refrescar lo que se ve al acabar. // no verificado en Windows
@MainActor
enum ColaTransferencias {
    static let compartida: TransferCenter = {
        let cola = TransferCenter()
        cola.verify = { verificar }
        cola.localName = { ArchivosExplorador.localName($0) }
        cola.freeName = { ArchivosExplorador.uniqueURL($0) }
        cola.showCopied = { ExploradorSFTP.refrescar([$1], de: $0) }
        return cola
    }()

    /// «Comprobar MD5» (la misma clave que el ajuste del Mac, `verifyTransfers`).
    static var verificar: Bool {
        get { AppDefaults.shared.object(forKey: "verifyTransfers") as? Bool ?? true }
        set { AppDefaults.shared.set(newValue, forKey: "verifyTransfers") }
    }
}

extension ExploradorSFTP {
    /// Vuelve a leer los exploradores de ese servidor que enseñan alguna de esas carpetas (también los paneles locales).
    static func refrescar(_ carpetas: Set<String>, de fs: any RemoteFileSystem, menos: RemoteBrowser? = nil) {
        for b in abiertos.map(\.browser) where b !== menos && carpetas.contains(where: { b.shows($0, of: fs) }) { b.refresh() }
    }
}
