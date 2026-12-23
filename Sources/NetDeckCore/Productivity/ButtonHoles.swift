import Foundation

/// Lo que se propone al rellenar los huecos de un botón ({{interfaz}}, {{peer=192.0.2.1}}): lo copiado si encaja, lo
/// que ha salido en la pantalla (interfaces e IPs, lo más reciente primero) y lo que se usó otras veces. Lo usan la hoja
/// «Rellenar» del Mac y el panel de huecos de Windows.
public enum ButtonHoles {
    static let interface = try! NSRegularExpression(pattern: #"(?i)\b(?:(?:xe|ge|et|mge|ae|irb|lo)-\d+(?:/\d+)*(?:\.\d+)?|(?:\d+|x|xx|ten|twenty five|forty|hundred)?g(?:ig(?:abit)?)?e?(?:thernet)?\d+(?:/\d+)+(?:\.\d+)?|(?:gi|te|tw|fo|hu|xg|ge|fa|eth|xge|mge|25ge|100ge|10ge|40ge)\d+(?:/\d+)+(?:\.\d+)?|eth-trunk\d+(?:\.\d+)?|vlanif\d+|bundle-ether\d+(?:\.\d+)?|port-channel\d+|ae\d+(?:\.\d+)?)\b"#)
    static let ip = try! NSRegularExpression(pattern: #"\b(?:\d{1,3}\.){3}\d{1,3}(?:/\d{1,2})?\b"#)

    /// Como mucho 15, sin repetir. `screen`: las últimas líneas de la pestaña; `clipboard`: el portapapeles.
    public static func suggestions(for name: String, clipboard: String?, screen: String, remembered: [String]) -> [String] {
        let n = name.lowercased()
        let wantsIP = ["ip", "peer", "vecino", "neighbor", "next", "gw", "gateway", "destino", "host", "prefijo", "red"]
            .contains { n.hasPrefix($0) || n.contains("_\($0)") || n.contains("-\($0)") }
        let wantsIf = ["int", "if", "puerto", "port", "eth", "ge", "xe", "trunk"].contains { n.hasPrefix($0) }
        var regs: [NSRegularExpression] = wantsIP ? [ip] : (wantsIf ? [interface] : [interface, ip])
        if !wantsIP, !wantsIf, n.contains("vlan") { regs = [] }
        var out: [String] = []
        if let clip = clipboard?.trimmingCharacters(in: .whitespacesAndNewlines),
           !clip.isEmpty, clip.count < 60, !clip.contains(where: \.isNewline),
           regs.isEmpty || regs.contains(where: { $0.firstMatch(in: clip, range: NSRange(clip.startIndex..., in: clip)) != nil }) {
            out.append(clip)
        }
        for r in regs {
            for m in r.matches(in: screen, range: NSRange(screen.startIndex..., in: screen)).reversed() {
                if let rr = Range(m.range, in: screen) { out.append(String(screen[rr])) }
            }
        }
        out += remembered
        var seen = Set<String>()
        return out.filter { seen.insert($0).inserted }.prefix(15).map { $0 }
    }

    /// Con qué empieza cada campo: el valor por defecto del hueco o, si no tiene, la primera sugerencia.
    public static func initialValues(_ holes: [(name: String, value: String)], suggestions: (String) -> [String]) -> [String: String] {
        Dictionary(holes.map { ($0.name, $0.value.isEmpty ? suggestions($0.name).first ?? "" : $0.value) }, uniquingKeysWith: { a, _ in a })
    }

    /// Lo que se envía con lo escrito: un campo vacío es el valor por defecto.
    public static func finalValues(_ holes: [(name: String, value: String)], _ typed: [String: String]) -> [String: String] {
        Dictionary(holes.map { hole in
            let v = (typed[hole.name] ?? "").trimmingCharacters(in: .whitespaces)
            return (hole.name, v.isEmpty ? hole.value : v)
        }, uniquingKeysWith: { a, _ in a })
    }

    /// Lo usado otras veces en un hueco con ese nombre (lo último primero).
    public static func remembered(_ name: String, defaults: UserDefaults = AppDefaults.shared) -> [String] {
        defaults.stringArray(forKey: "hueco.\(name.lowercased())") ?? []
    }

    /// Guarda `value` como lo último usado en ese hueco (hasta 10).
    public static func remember(_ name: String, _ value: String, defaults: UserDefaults = AppDefaults.shared) {
        guard !value.isEmpty else { return }
        let k = "hueco.\(name.lowercased())"
        var l = defaults.stringArray(forKey: k) ?? []
        l.removeAll { $0 == value }
        l.insert(value, at: 0)
        defaults.set(Array(l.prefix(10)), forKey: k)
    }
}
