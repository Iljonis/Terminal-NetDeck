import Foundation

/// «Unable to negotiate with 192.0.2.10 port 22: no matching key exchange method found. Their offer: …»: ssh no se
/// entiende con un equipo viejo. Si lo que ofrece el equipo lo arregla «Equipo antiguo» (`SessionFile.legacyOptions`),
/// la app lo propone en un aviso en vez de dejar al usuario con el error.
public enum LegacySSH {
    public struct Refusal: Equatable, Sendable {
        /// «key exchange method», «host key type», «cipher» o «MAC».
        public var kind: String
        /// Lo que ofrece el equipo, tal cual («diffie-hellman-group-exchange-sha1,diffie-hellman-group1-sha1»).
        public var offer: String
        /// Si activar «Equipo antiguo» deja conectar (algo de lo ofrecido está entre lo que añade).
        public var fixable: Bool
    }

    /// Los algoritmos que añade «Equipo antiguo», de `SessionFile.legacyOptions` («KexAlgorithms +a,b» → a, b).
    public static let legacyAlgorithms: Set<String> = Set(SessionFile.legacyOptions.flatMap { opcion -> [String] in
        guard let mas = opcion.firstIndex(of: "+") else { return [] }
        return opcion[opcion.index(after: mas)...].split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces).lowercased() }
    })

    // swiftlint:disable:next force_try
    private static let pattern = try! NSRegularExpression(
        pattern: #"Unable to negotiate with \S+ port \d+: no matching (key exchange method|host key type|cipher|MAC) found\. Their offer: ([A-Za-z0-9@.,+_-]+)"#)

    /// El primer rechazo de algoritmos que haya en `text` (la salida de ssh), o nil.
    public static func refusal(in text: String) -> Refusal? {
        let rango = NSRange(text.startIndex..., in: text)
        guard let m = pattern.firstMatch(in: text, range: rango),
              let tipo = Range(m.range(at: 1), in: text), let oferta = Range(m.range(at: 2), in: text) else { return nil }
        let ofrecido = String(text[oferta])
        let arregla = ofrecido.split(separator: ",").contains { legacyAlgorithms.contains($0.lowercased()) }
        return Refusal(kind: String(text[tipo]), offer: ofrecido, fixable: arregla)
    }
}
