import Foundation

// Lo que hace el editor de túneles que no es pintar (lo usan la hoja del Mac y el panel de Windows): el túnel nuevo,
// duplicar, comprobar antes de guardar, elegir entre sesión guardada o equipo y los textos de tipo, estado y resumen.

extension Tunnel.Kind {
    public var title: String {
        switch self {
        case .local: L("Local (-L)")
        case .remote: L("Remoto (-R)")
        case .dynamic: L("SOCKS (-D)")
        }
    }

    /// Qué hace cada tipo, en una línea. «Este Mac» en Windows es «este equipo».
    public var help: String {
        #if os(Windows)
        switch self {
        case .local: L("-L: lo que llega a la escucha de este equipo sale desde el servidor hacia el destino.")
        case .remote: L("-R: lo que llega a la escucha del servidor viene a este equipo y sale hacia el destino.")
        case .dynamic: L("-D: proxy SOCKS en este equipo; las conexiones salen desde el servidor.")
        }
        #else
        switch self {
        case .local: L("-L: lo que llega a la escucha de este Mac sale desde el servidor hacia el destino.")
        case .remote: L("-R: lo que llega a la escucha del servidor viene a este Mac y sale hacia el destino.")
        case .dynamic: L("-D: proxy SOCKS en este Mac; las conexiones salen desde el servidor.")
        }
        #endif
    }

    /// La etiqueta de «dónde escucha».
    public var listenLabel: String {
        if self == .remote { return L("Escucha en el servidor") }
        #if os(Windows)
        return L("Escucha en este equipo")
        #else
        return L("Escucha en este Mac")
        #endif
    }

    /// La etiqueta de «adónde lleva».
    public var targetLabel: String {
        if self != .remote { return L("Destino (desde el servidor)") }
        #if os(Windows)
        return L("Destino (desde este equipo)")
        #else
        return L("Destino (desde este Mac)")
        #endif
    }
}

extension TunnelState {
    public var text: String {
        switch self {
        case .stopped: L("detenido")
        case .starting: L("iniciando…")
        case .active: L("activo")
        case .failed(let why): L("error: \(why)")
        }
    }
}

extension Tunnel {
    /// «L 127.0.0.1:8080 → 192.0.2.10:80 · core-01»
    public var summary: String {
        let via = session.trimmingCharacters(in: .whitespaces).isEmpty ? server : session
        let forward = kind == .dynamic ? "SOCKS \(listen):\(listenPort)"
            : "\(kind.flag.dropFirst()) \(listen):\(listenPort) → \(targetHost):\(targetPort)"
        return "\(forward) · \(via)"
    }

    /// Por una sesión guardada o por un equipo escrito (con sus saltos): lo del otro camino se borra.
    public mutating func chooseBySession(_ on: Bool) {
        if on {
            server = ""
            jump = ""
        } else {
            session = ""
        }
    }
}

extension TunnelLibrary {
    /// El túnel que se enseña al pulsar «Nuevo».
    public func blankTunnel(sessionNames: [String]) -> Tunnel {
        Tunnel(name: uniqueName(L("túnel")), session: sessionNames.first ?? "", targetHost: "192.0.2.10")
    }

    /// Una copia sin guardar, con otro id y un nombre libre.
    public func duplicate(_ tunnel: Tunnel) -> Tunnel {
        var copy = tunnel
        copy.id = UUID()
        copy.name = uniqueName(copy.name)
        return copy
    }

    /// Por qué no se puede guardar `draft` en esta lista, o nil.
    public func problem(saving draft: Tunnel) -> String? {
        if let p = draft.problem { return p }
        let name = draft.name.trimmingCharacters(in: .whitespaces).lowercased()
        if tunnels.contains(where: { $0.id != draft.id && $0.name.lowercased() == name }) {
            return L("ya hay un túnel con ese nombre")
        }
        return nil
    }

    /// La lista con `draft` puesto (en su sitio si ya estaba; al final si es nuevo), con el nombre sin espacios sobrantes.
    public func saving(_ draft: Tunnel) -> TunnelLibrary {
        var library = self
        var tunnel = draft
        tunnel.name = tunnel.name.trimmingCharacters(in: .whitespaces)
        if let i = library.tunnels.firstIndex(where: { $0.id == tunnel.id }) {
            library.tunnels[i] = tunnel
        } else {
            library.tunnels.append(tunnel)
        }
        return library
    }
}
