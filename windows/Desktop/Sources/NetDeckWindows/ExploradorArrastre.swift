import Foundation
import NetDeckCore
import WinUI
import WindowsFoundation
import class UWP.StandardDataFormats

// Arrastrar y soltar del explorador, como el del Mac: archivos y carpetas del Explorador de Windows se suben a la
// carpeta abierta; filas del propio explorador soltadas en una carpeta se mueven (rename en el servidor, nada se copia)
// y las de otro explorador se copian.

/// Lo que haría soltar aquí lo que se está arrastrando.
private enum Suelta {
    case subir
    case mover([RemoteEntry])
    case copiar([RemoteEntry], ExploradorSFTP)
}

@MainActor
extension ExploradorSFTP {
    /// Una fila se puede coger (con lo elegido, si está entre ello).
    func arrastrable(_ vista: UIElement, _ entry: RemoteEntry) {
        vista.canDrag = true
        vista.dragStarting.addHandler { [weak self] _, args in
            guard let self else { return }
            Self.arrastre = (ObjectIdentifier(self), objetivos(entry))
            try? args?.data.setText(entry.name)
        }
        // (se suelte donde se suelte, se olvida: lo siguiente puede venir de fuera)
        vista.dropCompleted.addHandler { _, _ in Self.arrastre = nil }
    }

    /// `vista` admite soltar en la carpeta `dir` (la abierta, la de una fila o la de una miga). `externos`: también
    /// archivos del Explorador de Windows (sólo el fondo de la lista; en una fila suben hasta él y van a la carpeta
    /// abierta, como el Mac). `resaltar`: qué pasaría al soltar, mientras hay encima algo que se puede (nil: ya no).
    func aceptarSueltas(en vista: UIElement, carpeta dir: @escaping () -> String, externos: Bool = false,
                        resaltar: ((String?) -> Void)? = nil) {
        vista.allowDrop = true
        vista.dragOver.addHandler { [weak self] _, args in
            guard let self, let args, externos || !Self.traeArchivos(args) else { return }
            args.handled = true                                  // (aunque no se pueda: que no decida lo de debajo)
            guard let que = suelta(args, en: dir()) else {
                resaltar?(nil)
                return
            }
            let carpeta = browser.shown(dir())
            let aviso = switch que {
            case .subir: L("Suelta para subir a \(carpeta)")
            case .mover: L("Suelta para mover a \(carpeta)")
            case .copiar: L("Suelta para copiar a \(carpeta)")
            }
            if case .mover = que { args.acceptedOperation = .move } else { args.acceptedOperation = .copy }
            args.dragUIOverride?.caption = aviso
            resaltar?(aviso)
        }
        if let resaltar { vista.dragLeave.addHandler { _, _ in resaltar(nil) } }
        vista.drop.addHandler { [weak self] _, args in
            guard let self, let args, externos || !Self.traeArchivos(args), let que = suelta(args, en: dir()) else { return }
            args.handled = true
            resaltar?(nil)
            switch que {
            case .subir:
                recibirArchivos(args)
            case .mover(let lista):
                Self.arrastre = nil
                browser.move(lista, to: dir())
            case .copiar(let lista, let origen):
                Self.arrastre = nil
                origen.browser.send(lista, to: browser, dir: dir(), asking: browser)
            }
        }
    }

    private static func traeArchivos(_ args: DragEventArgs) -> Bool {
        (try? args.dataView?.contains(StandardDataFormats.storageItems)) == true
    }

    /// nil: aquí no se puede soltar eso.
    private func suelta(_ args: DragEventArgs, en dir: String) -> Suelta? {
        guard sistema != nil else { return nil }
        if Self.traeArchivos(args) { return local ? nil : .subir }        // (el panel local no recibe de fuera, como el Mac)
        guard let a = Self.arrastre, let origen = Self.abiertos.first(where: { ObjectIdentifier($0) == a.origen }),
              origen.sistema != nil else { return nil }
        guard origen === self else { return .copiar(a.entries, origen) }
        let lista = a.entries.filter { RemoteOps.moveProblem($0, to: dir) != .sameFolder }
        guard !lista.isEmpty, !lista.contains(where: { RemoteOps.moveProblem($0, to: dir) == .intoItself }) else { return nil }
        return .mover(lista)
    }

    /// Los archivos y carpetas soltados desde el Explorador de Windows. La lista la da Windows más tarde: el
    /// aplazamiento mantiene vivo lo soltado hasta leerla.
    private func recibirArchivos(_ args: DragEventArgs) {
        guard let vista = args.dataView, let aplazado = try? args.getDeferral() else { return }
        guard let pendiente = try? vista.getStorageItemsAsync() else {
            try? aplazado.complete()
            browser.message = L("No se puede leer lo que has soltado")
            return
        }
        Task { [weak self] in
            var urls: [URL] = []
            if let items = try? await pendiente.get() {
                for i in 0..<items.size {
                    if let ruta = items.getAt(i)?.path, !ruta.isEmpty { urls.append(URL(fileURLWithPath: ruta)) }
                }
            }
            try? aplazado.complete()
            // (lo que no es un archivo de verdad, como lo de un móvil, no tiene ruta)
            if urls.isEmpty { self?.browser.message = L("No se puede leer lo que has soltado") } else { self?.browser.upload(urls) }
        }
    }
}
