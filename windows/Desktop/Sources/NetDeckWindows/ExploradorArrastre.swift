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
    /// abierta, como el Mac). `resaltar`: mientras hay algo encima que se puede soltar.
    func aceptarSueltas(en vista: UIElement, carpeta dir: @escaping () -> String, externos: Bool = false,
                        resaltar: ((Bool) -> Void)? = nil) {
        vista.allowDrop = true
        vista.dragOver.addHandler { [weak self] _, args in
            guard let self, let args, externos || !Self.traeArchivos(args) else { return }
            args.handled = true                                  // (aunque no se pueda: que no decida lo de debajo)
            guard let que = suelta(args, en: dir()) else {
                resaltar?(false)
                return
            }
            switch que {
            case .subir:
                args.acceptedOperation = .copy
                args.dragUIOverride?.caption = L("Suelta para subir a \(dir())")
            case .mover:
                args.acceptedOperation = .move
                args.dragUIOverride?.caption = L("Suelta para mover a \(dir())")
            case .copiar:
                args.acceptedOperation = .copy
                args.dragUIOverride?.caption = L("Suelta para copiar a \(dir())")
            }
            resaltar?(true)
        }
        if let resaltar { vista.dragLeave.addHandler { _, _ in resaltar(false) } }
        vista.drop.addHandler { [weak self] _, args in
            guard let self, let args, externos || !Self.traeArchivos(args), let que = suelta(args, en: dir()) else { return }
            args.handled = true
            resaltar?(false)
            switch que {
            case .subir:
                recibirArchivos(args)
            case .mover(let lista):
                Self.arrastre = nil
                mover(lista, a: dir())
            case .copiar(let lista, let origen):
                Self.arrastre = nil
                copiar(lista, de: origen, a: self, carpeta: dir())
            }
        }
    }

    private static func traeArchivos(_ args: DragEventArgs) -> Bool {
        (try? args.dataView?.contains(StandardDataFormats.storageItems)) == true
    }

    /// nil: aquí no se puede soltar eso.
    private func suelta(_ args: DragEventArgs, en dir: String) -> Suelta? {
        guard sistema != nil, !editando else { return nil }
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
            avisar(L("No se puede leer lo que has soltado"), error: true)
            return
        }
        Task { [weak self] in
            var rutas: [String] = []
            if let items = try? await pendiente.get() {
                for i in 0..<items.size {
                    if let ruta = items.getAt(i)?.path, !ruta.isEmpty { rutas.append(ruta) }
                }
            }
            let urls = rutas.map { URL(fileURLWithPath: $0) }
            self?.enqueue {
                try? aplazado.complete()
                // (lo que no es un archivo de verdad, como lo de un móvil, no tiene ruta)
                if urls.isEmpty { self?.avisar(L("No se puede leer lo que has soltado"), error: true) } else { self?.upload(urls) }
            }
        }
    }

    // MARK: - mover en el mismo servidor

    /// Arrastrar a una carpeta o «Mover a…»: `rename` en el servidor (`RemoteOps.move`, como el Mac), nada se copia. Al
    /// acabar se vuelven a leer éste y los otros exploradores del mismo servidor que enseñen el origen o el destino.
    func mover(_ lista: [RemoteEntry], a destino: String) {
        guard let fs = sistema, !moviendo, !lista.isEmpty else { return }
        guard let dir = RemoteOps.cleanDirectory(destino) else {
            avisar(L("✗ Carpeta de destino no válida"), error: true)
            return
        }
        let movibles = lista.filter { RemoteOps.moveProblem($0, to: dir) != .sameFolder }
        guard !movibles.isEmpty else { return }
        moviendo = true
        avisar(movibles.count == 1 ? L("Moviendo «\(movibles[0].name)»…") : L("Moviendo \(movibles.count) elementos…"))
        let desde = Set(movibles.map { RemotePath.parent($0.path) })
        let titulo = etiqueta
        Task { [weak self] in
            var fallo: String?
            var movidos: [String] = []
            do {
                movidos = try await RemoteOps.move(fs, movibles, to: dir)
                DebugLog.log("explorador", "«\(titulo)» mueve \(movidos.count) a \(dir)")
            } catch {
                fallo = "✗ \(error.localizedDescription)"
                ErrorLog.error("explorador", "«\(titulo)»: no se ha podido mover a \(dir): \(error.localizedDescription)")
            }
            let aviso = fallo, nuevos = movidos
            self?.enqueue {
                guard let self else { return }
                self.moviendo = false
                guard self.sistema === fs else { return }
                self.releer(elegir: nuevos, aviso: aviso)
                for otro in Self.abiertos where otro !== self && otro.ensena(desde.union([dir]), de: fs) { otro.refrescar() }
            }
        }
    }
}
