import Foundation

/// «Enviar a…», arrastrar de un explorador a otro y las flechas del explorador de dos paneles: las mismas reglas en el
/// Mac y en Windows. Qué hay ya en el destino, cuáles chocan y con qué nombre se copia cada uno; preguntar y copiar
/// (`TransferRun.bridge`) es cosa de cada interfaz.
public struct RemoteSend: Sendable {
    public let names: [String]
    public let existing: [String]
    /// El destino no distingue mayúsculas (el disco de este equipo).
    public let caseInsensitive: Bool

    public init(_ entries: [RemoteEntry], existing: [String], caseInsensitive: Bool) {
        names = entries.map(\.name)
        self.existing = existing
        self.caseInsensitive = caseInsensitive
    }

    /// Los que ya están en el destino (hay que preguntar antes de copiar).
    public var clashes: [String] {
        TransferNames.clashes(names, existing: existing, caseInsensitive: caseInsensitive)
    }

    /// Con qué nombre va cada uno según lo elegido; nil: no queda nada que copiar.
    public func plan(_ choice: ConflictChoice) -> [String: String?]? {
        let plan = TransferNames.plan(names, existing: existing, choice: choice, caseInsensitive: caseInsensitive)
        return plan.values.contains(where: { $0 != nil }) ? plan : nil
    }

    /// Mismo servidor y misma carpeta: «sustituir» apartaría y borraría el original. Es el aviso rápido; si se llega a
    /// la misma carpeta por otro camino (otro nombre del equipo, otro usuario, un enlace), la para `SourceGuard`.
    public static func ontoItself(_ entries: [RemoteEntry], into dir: String, sameServer: Bool) -> Bool {
        sameServer && entries.contains { RemotePath.parent($0.path) == dir }
    }

    /// Lo que hay en `dir`: lo que ya se sabe o, si esa carpeta no se ha leído, se lee ahora (con tope).
    public static func existing(in dir: String, of fs: any RemoteFileSystem, known: [String]?,
                                timeout: Int = RemoteOps.callTimeout) async throws -> [String] {
        if let known { return known }
        return try await RemoteOps.withTimeout(timeout) { try await fs.list(dir) }.map(\.name)
    }
}

extension RemoteFileSystem {
    /// ¿Es la misma conexión o el mismo servidor con el mismo nombre? (para volver a leer los exploradores que enseñan
    /// una carpeta que ha cambiado).
    public func isSameServer(as other: any RemoteFileSystem) -> Bool { self === other || label == other.label }
}
