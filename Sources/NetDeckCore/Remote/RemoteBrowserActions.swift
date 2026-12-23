import Foundation

/// Lo que pregunta un explorador antes de tocar nada: cada app lo enseña con su aviso y devuelve el botón y lo escrito.
public struct RemoteQuestion: Sendable {
    public let title, message: String
    /// El primero es el de aceptar; el último, «Cancelar».
    public let buttons: [String]
    /// El botón que no se puede deshacer (en rojo; ni Intro ni Esc lo pulsan).
    public let destructive: Int?
    /// El campo de texto, si lo lleva: su indicación y lo que trae escrito.
    public let field: (placeholder: String, value: String)?

    init(_ title: String, _ message: String = "", buttons: [String], destructive: Int? = nil,
         field: (placeholder: String, value: String)? = nil) {
        self.title = title
        self.message = message
        self.buttons = buttons
        self.destructive = destructive
        self.field = field
    }
}

/// Lo que se escribe en la pantalla de un explorador, igual en las dos apps.
extension RemoteBrowser {
    /// Una ruta de este explorador como se lee (`RemoteFileSystem.shown`).
    public func shown(_ path: String) -> String { local?.shown(path) ?? path }

    /// La misma, entera y para usarla fuera de la app o escribir otra: en este equipo, la de su sistema («C:\Datos»).
    public func systemPath(_ path: String) -> String {
        isLocal ? LocalFileSystem.native(path, windows: LocalFileSystem.isWindows) ?? path : path
    }

    /// Una ruta escrita a mano (nil: no es una ruta entera).
    public func typedPath(_ text: String) -> String? {
        LocalFileSystem.typed(text, windows: isLocal && LocalFileSystem.isWindows)
    }

    /// El pie: «12 elementos · 3,4 MB» y «2 elegidos».
    public static func countText(_ list: [RemoteEntry]) -> String {
        let size = RemoteListing.size(RemoteListing.bytes(list))
        return list.count == 1 ? L("1 elemento · \(size)") : L("\(list.count) elementos · \(size)")
    }

    public static func selectedText(_ n: Int) -> String { n == 1 ? L("1 elegido") : L("\(n) elegidos") }
}

/// Las acciones que preguntan: carpeta nueva, renombrar, mover, borrar, subir y copiar a otro explorador.
extension RemoteBrowser {
    /// Lo escrito, sin los espacios de los lados; nil si se cancela.
    private func askText(_ title: String, _ message: String = "", ok: String, field: (placeholder: String, value: String)) async -> String? {
        guard let r = await host?.ask(RemoteQuestion(title, message, buttons: [ok, L("Cancelar")], field: field), from: self),
              r.button == 0 else { return nil }
        return r.text.trimmingCharacters(in: .whitespaces)
    }

    private func confirm(_ title: String, _ message: String, ok: String, destructive: Bool) async -> Bool {
        await host?.ask(RemoteQuestion(title, message, buttons: [ok, L("Cancelar")], destructive: destructive ? 0 : nil),
                        from: self).button == 0
    }

    public func askNewFolder() {
        Task {
            guard let name = await askText(L("Nueva carpeta en \(shown(path))"), ok: L("Crear"), field: (L("Nombre"), "")) else { return }
            makeFolder(name)
        }
    }

    public func askRename(_ e: RemoteEntry) {
        Task {
            guard let name = await askText(L("Renombrar «\(e.name)»"), ok: L("Renombrar"), field: (L("Nombre"), e.name)) else { return }
            rename(e, to: name)
        }
    }

    /// «Mover a…»: la carpeta de destino en este mismo servidor (empieza en la de ahora); se mueve con `rename`.
    public func askMove(_ list: [RemoteEntry]) {
        guard !list.isEmpty, !asking else { return }
        asking = true
        let title = list.count == 1 ? L("Mover «\(list[0].name)» a…") : L("Mover \(list.count) elementos a…")
        Task {
            defer { asking = false }
            guard let dir = await askText(title, L("Carpeta de destino en este servidor (ruta completa). Se mueve sin copiar: no se sustituye nada que ya exista."),
                                          ok: L("Mover"), field: (L("Carpeta"), systemPath(path))) else { return }
            move(list, to: typedPath(dir) ?? dir)
        }
    }

    /// Borrar: se pregunta fuera del clic y se borra en una tarea con tope de tiempo (`delete`): ni el aviso ni el
    /// servidor pueden dejar la ventana colgada.
    public func askDelete(_ list: [RemoteEntry]) {
        guard !list.isEmpty, !asking else { return }          // (dos clics seguidos: un solo aviso)
        asking = true
        let one = list.count == 1
        let title, message, ok: String
        if isLocal {
            #if os(Windows)
            title = one ? L("¿Llevar «\(list[0].name)» a la papelera?") : L("¿Llevar \(list.count) elementos a la papelera?")
            message = L("Se puede recuperar desde la papelera de reciclaje.")
            ok = L("A la papelera")
            #else
            title = one ? L("¿Llevar «\(list[0].name)» a la Papelera?") : L("¿Llevar \(list.count) elementos a la Papelera?")
            message = L("Se puede recuperar desde la Papelera del Mac.")
            ok = L("A la Papelera")
            #endif
        } else {
            title = one ? L("¿Borrar «\(list[0].name)»?") : L("¿Borrar \(list.count) elementos?")
            message = list.contains { $0.kind == .directory }
                ? L("Las carpetas se borran con todo lo que llevan dentro. No se puede deshacer.")
                : L("Se borra del servidor. No se puede deshacer.")
            ok = L("Borrar")
        }
        Task {
            defer { asking = false }
            if await confirm(title, message, ok: ok, destructive: !isLocal) { delete(list) }
        }
    }

    /// Sube a la carpeta abierta; si algo ya existe allí, se pregunta antes de sustituirlo.
    public func upload(_ urls: [URL]) {
        guard let fs, state == .connected else { return }
        let dir = path
        Task {
            let there: Set<String>
            do { there = Set(try await RemoteSend.existing(in: dir, of: fs)) } catch {
                message = "✗ \(error.localizedDescription)"
                return
            }
            let clash = urls.map(\.lastPathComponent).filter(there.contains)
            if !clash.isEmpty {
                guard await confirm(L("Ya existe en \(shown(dir)): \(clash.prefix(3).joined(separator: ", "))"),
                                    L("Se sustituirá lo que haya en el servidor."), ok: L("Sustituir"), destructive: true) else { return }
            }
            guard self.fs === fs, state == .connected else { return }     // (mientras se preguntaba)
            host?.transfers.upload(urls, to: fs, dir: dir)
        }
    }

    /// Descarga en una carpeta de este equipo, sin pisar nada.
    public func download(_ list: [RemoteEntry], to folder: URL) {
        guard let fs, !list.isEmpty else { return }
        host?.transfers.download(list, from: fs, to: folder)
    }

    /// «Enviar a…», arrastrar de un explorador a otro y las flechas del explorador de dos paneles: a la carpeta `dir`
    /// del otro (si no, en la que está), en memoria. Si algo ya existe allí, se pregunta una vez: sustituir, mantener
    /// los dos («nombre 2») o saltar. `asking`: en qué explorador se pregunta (al arrastrar, donde se suelta).
    public func send(_ entries: [RemoteEntry], to other: RemoteBrowser, dir: String? = nil, asking: RemoteBrowser? = nil) {
        let asker = asking ?? self
        guard let src = fs, let dst = other.fs, let host = asker.host, !entries.isEmpty, self !== other else { return }
        let dir = dir ?? other.path
        #if os(Windows)
        if other.isLocal, dir == "/" { host.status = "✗ " + L("Elige una carpeta"); return }    // («Este equipo»: las unidades)
        #endif
        let sameServer = isLocal == other.isLocal && route.target.host == other.route.target.host
            && route.target.port == other.route.target.port && route.transport == other.route.transport
        if RemoteSend.ontoItself(entries, into: dir, sameServer: sameServer) {
            host.status = L("✗ Es la misma carpeta del mismo servidor: elige otra de destino")
            return
        }
        Task {
            let there: [String]
            do { there = try await RemoteSend.existing(in: dir, of: dst) } catch {
                host.status = "✗ \(error.localizedDescription)"
                return
            }
            let send = RemoteSend(entries, existing: there, caseInsensitive: other.isLocal)   // (este disco no distingue mayúsculas)
            guard let choice = await asker.askConflict(send.clashes, in: other.shown(dir)) else { return }
            // (mientras se preguntaba, alguno pudo desconectarse)
            guard self.fs === src, other.fs === dst else { return }
            guard let plan = send.plan(choice) else {
                host.status = L("Nada que copiar: ya estaba todo en \(other.shown(dir))")
                return
            }
            host.transfers.bridge(entries, from: src, to: dst, dir: dir, names: plan)
            host.status = L("Copiando de «\(title)» a «\(other.title)»…")
        }
    }

    /// Lo que ya existe en el destino: sustituir, mantener los dos o saltar (sin choques, sustituir sin preguntar;
    /// nil: cancelado).
    private func askConflict(_ clash: [String], in dir: String) async -> ConflictChoice? {
        guard !clash.isEmpty else { return .replace }
        let q = RemoteQuestion(L("Ya existe en \(dir): \(clash.prefix(3).joined(separator: ", "))"),
                               L("Sustituir, copiar con otro nombre («nombre 2») o saltar los que ya están."),
                               buttons: [L("Sustituir"), L("Mantener los dos"), L("Saltar"), L("Cancelar")], destructive: 0)
        let choices: [ConflictChoice] = [.replace, .keepBoth, .skip]      // (el 4.º botón, «Cancelar»: nil)
        guard let r = await host?.ask(q, from: self), choices.indices.contains(r.button) else { return nil }
        return choices[r.button]
    }
}
