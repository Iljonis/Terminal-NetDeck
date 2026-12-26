import Foundation

/// El logo de una sesión: un dibujo propio, de una tinta y en una rejilla de 16×16, el mismo en Mac y en Windows. Se elige en
/// Sesiones y se guarda como «# @logo router»; sin elegir ninguno, lo pone la conexión (`automatic`).
public enum SessionLogo: String, CaseIterable, Identifiable, Sendable {
    // (en el orden del selector; el valor es lo que se guarda en el archivo de sesiones: no se cambia)
    case router, `switch`, switchL3 = "switch-l3", chasis, olt, cpe, wifi, radio, cortafuegos, vpn, bastion, salto
    case servidor, virtual, datos, nas, archivos, terminal, portatil, consola, puerto, monitor
    case nube, internet, telefono, camara, energia, laboratorio, sede

    public var id: String { rawValue }

    /// El de la conexión, para la sesión que no tiene uno elegido.
    public static func automatic(_ kind: SessionProfile.Transport, jump: Bool) -> SessionLogo {
        switch kind {
        case .ssh: jump ? .salto : .terminal
        case .telnet: .puerto
        case .sftp: .archivos
        case .ftp: .nas
        case .serial: .consola
        case .local: .portatil
        }
    }

    public var name: String {
        switch self {
        case .router: L("Router")
        case .switch: L("Switch")
        case .switchL3: L("Switch de capa 3")
        case .chasis: L("Chasis de core")
        case .olt: L("OLT o fibra")
        case .cpe: L("Router de cliente")
        case .wifi: L("Punto de acceso wifi")
        case .radio: L("Radio, 4G o 5G")
        case .cortafuegos: L("Cortafuegos")
        case .vpn: L("VPN")
        case .bastion: L("Bastión")
        case .salto: L("Salto")
        case .servidor: L("Servidor")
        case .virtual: L("Máquina virtual")
        case .datos: L("Base de datos")
        case .nas: L("Almacenamiento")
        case .archivos: L("Archivos")
        case .terminal: L("Terminal")
        case .portatil: L("Portátil")
        case .consola: L("Consola serie")
        case .puerto: L("Puerto de red")
        case .monitor: L("Monitorización")
        case .nube: L("Nube")
        case .internet: L("Internet")
        case .telefono: L("Teléfono IP")
        case .camara: L("Cámara")
        case .energia: L("SAI o PDU")
        case .laboratorio: L("Laboratorio")
        case .sede: L("Sede")
        }
    }

    /// Un paso del dibujo, en la rejilla de 16×16 (la y crece hacia abajo).
    public enum Step: Equatable, Sendable {
        case move(CGPoint), line(CGPoint), curve(CGPoint, CGPoint, CGPoint), close
    }

    /// El dibujo, para que cada app lo pase a lo suyo. Se rellena con la regla «nonzero»: los huecos van en sentido contrario.
    public var steps: [Step] { Self.drawings[self] ?? [] }

    private static let drawings = Dictionary(uniqueKeysWithValues: allCases.map { ($0, parse($0.path)) })

    static func parse(_ path: String) -> [Step] {
        let marks = path.indices.filter { path[$0].isLetter } + [path.endIndex]
        return zip(marks, marks.dropFirst()).compactMap { mark, next in
            let n = path[path.index(after: mark)..<next].split(separator: " ").compactMap { Double($0) }
            let p = stride(from: 0, to: n.count - 1, by: 2).map { CGPoint(x: n[$0], y: n[$0 + 1]) }
            return switch (path[mark], p.count) {
            case ("M", 1): .move(p[0])
            case ("L", 1): .line(p[0])
            case ("C", 3): .curve(p[0], p[1], p[2])
            case ("Z", 0): .close
            default: nil
            }
        }
    }

    /// Como en un SVG, sólo con M, L, C y Z en mayúsculas (coordenadas absolutas).
    var path: String {
        switch self {
        case .router: "M8 0.5C12.14 0.5 15.5 3.86 15.5 8C15.5 12.14 12.14 15.5 8 15.5C3.86 15.5 0.5 12.14 0.5 8C0.5 3.86 3.86 0.5 8 0.5ZM6.7 7.2L4.1 7.2L4.1 5.9L1.6 8L4.1 10.1L4.1 8.8L6.7 8.8ZM9.3 8.8L11.9 8.8L11.9 10.1L14.4 8L11.9 5.9L11.9 7.2L9.3 7.2ZM7.2 1.6L7.2 4.1L5.9 4.1L8 6.6L10.1 4.1L8.8 4.1L8.8 1.6ZM8.8 14.4L8.8 11.9L10.1 11.9L8 9.4L5.9 11.9L7.2 11.9L7.2 14.4Z"
        case .switch: "M0.6 2.8L13 2.8L15.4 5.2L15.4 13.2L0.6 13.2ZM3 6.9L10.3 6.9L10.3 8.05L12.8 6.1L10.3 4.15L10.3 5.3L3 5.3ZM13 9.1L5.7 9.1L5.7 7.95L3.2 9.9L5.7 11.85L5.7 10.7L13 10.7Z"
        case .switchL3: "M0.9 0.9L12.5 0.9L15.1 3.5L15.1 15.1L0.9 15.1ZM6.9 7.2L4.8 7.2L4.8 5.9L2.3 8L4.8 10.1L4.8 8.8L6.9 8.8ZM9.1 8.8L11.2 8.8L11.2 10.1L13.7 8L11.2 5.9L11.2 7.2L9.1 7.2ZM8.8 6.9L8.8 4.8L10.1 4.8L8 2.3L5.9 4.8L7.2 4.8L7.2 6.9ZM7.2 9.1L7.2 11.2L5.9 11.2L8 13.7L10.1 11.2L8.8 11.2L8.8 9.1Z"
        case .chasis: "M1.4 0.8L12 0.8L14.6 3.4L14.6 15.2L1.4 15.2ZM3.6 10.4L5 10.4L5 3.8L3.6 3.8ZM6.03 10.4L7.43 10.4L7.43 3.8L6.03 3.8ZM8.46 10.4L9.86 10.4L9.86 3.8L8.46 3.8ZM10.9 10.4L12.3 10.4L12.3 3.8L10.9 3.8ZM3.6 13.3L12.3 13.3L12.3 11.9L3.6 11.9Z"
        case .olt: "M0.6 5.4L4.2 5.4L5.8 7L5.8 10.6L0.6 10.6ZM5.8 7.25L11 7.25L11 8.75L5.8 8.75ZM7.6 2L9.1 2L9.1 14L7.6 14ZM9.1 2L11 2L11 3.5L9.1 3.5ZM9.1 12.5L11 12.5L11 14L9.1 14ZM11 0.7L15.4 0.7L15.4 4.8L11 4.8ZM11 5.95L15.4 5.95L15.4 10.05L11 10.05ZM11 11.2L15.4 11.2L15.4 15.3L11 15.3Z"
        case .cpe: "M0.7 8.2L13.1 8.2L15.3 10.4L15.3 14.6L0.7 14.6ZM1.9 1.4L3.7 1.4L5.1 8.2L3.3 8.2ZM12.7 8.2L10.9 8.2L12.3 1.4L14.1 1.4ZM3.1 12.3L4.8 12.3L4.8 10.6L3.1 10.6ZM6 12.3L7.7 12.3L7.7 10.6L6 10.6ZM8.9 12.3L10.6 12.3L10.6 10.6L8.9 10.6Z"
        case .wifi: "M8 11C8.99 11 9.8 11.81 9.8 12.8C9.8 13.79 8.99 14.6 8 14.6C7.01 14.6 6.2 13.79 6.2 12.8C6.2 11.81 7.01 11 8 11ZM3.9 8.7C6.16 6.43 9.84 6.43 12.1 8.7L10.76 10.04C9.23 8.52 6.77 8.52 5.24 10.04ZM1.07 5.87C4.9 2.04 11.1 2.04 14.93 5.87L13.59 7.21C10.5 4.13 5.5 4.13 2.41 7.21Z"
        case .radio: "M8 3.2C8.99 3.2 9.8 4.01 9.8 5C9.8 5.99 8.99 6.8 8 6.8C7.01 6.8 6.2 5.99 6.2 5C6.2 4.01 7.01 3.2 8 3.2ZM8.79 6.32L4.99 15.62L3.41 14.98L7.21 5.68ZM8.79 5.68L12.59 14.98L11.01 15.62L7.21 6.32ZM5.6 11.2L10.4 11.2L10.4 12.7L5.6 12.7ZM11.78 2.04C13.14 3.78 13.14 6.22 11.78 7.96L10.6 7.03C11.53 5.84 11.53 4.16 10.6 2.97ZM13.99 0.32C16.14 3.07 16.14 6.93 13.99 9.68L12.81 8.76C14.53 6.55 14.53 3.45 12.81 1.24ZM4.22 7.96C2.86 6.22 2.86 3.78 4.22 2.04L5.4 2.97C4.47 4.16 4.47 5.84 5.4 7.03ZM2.01 9.68C-0.14 6.93 -0.14 3.07 2.01 0.32L3.19 1.24C1.47 3.45 1.47 6.55 3.19 8.76Z"
        case .cortafuegos: "M0.8 1.8L6.9 1.8L6.9 5.2L0.8 5.2ZM8 1.8L13.2 1.8L15.2 3.8L15.2 5.2L8 5.2ZM0.8 6.3L3.9 6.3L3.9 9.7L0.8 9.7ZM5 6.3L11 6.3L11 9.7L5 9.7ZM12.1 6.3L15.2 6.3L15.2 9.7L12.1 9.7ZM0.8 10.8L6.9 10.8L6.9 14.2L0.8 14.2ZM8 10.8L15.2 10.8L15.2 14.2L8 14.2Z"
        case .vpn: "M2 6.8L11.8 6.8L14 9L14 15.2L2 15.2ZM3.6 5.2C3.6 2.77 5.57 0.8 8 0.8L8 2.7C6.62 2.7 5.5 3.82 5.5 5.2ZM8 0.8C10.43 0.8 12.4 2.77 12.4 5.2L10.5 5.2C10.5 3.82 9.38 2.7 8 2.7ZM3.6 5.2L5.5 5.2L5.5 6.8L3.6 6.8ZM10.5 5.2L12.4 5.2L12.4 6.8L10.5 6.8ZM7.15 12.8L8.85 12.8L8.85 9.2L7.15 9.2Z"
        case .bastion: "M2 1L4.8 1L4.8 3.1L6.6 3.1L6.6 1L9.4 1L9.4 3.1L11.2 3.1L11.2 1L14 1L14 6L12 7.6L12 12.2L14 13.2L14 15.2L9.4 15.2L9.4 11L8 9.6L6.6 11L6.6 15.2L2 15.2L2 13.2L4 12.2L4 7.6L2 6Z"
        case .salto: "M8 0.3L15.7 8L8 15.7L0.3 8ZM6.9 11.4L6.9 8.8L8.3 8.8L8.3 11L12 7.8L8.3 4.6L8.3 6.8L5 6.8L5 11.4Z"
        case .servidor: "M1.1 1L13.1 1L14.9 2.8L14.9 5L1.1 5ZM1.1 6L14.9 6L14.9 10L1.1 10ZM1.1 11L14.9 11L14.9 15L1.1 15ZM3.1 3.7L8 3.7L8 2.3L3.1 2.3ZM3.1 8.7L8 8.7L8 7.3L3.1 7.3ZM3.1 13.7L8 13.7L8 12.3L3.1 12.3ZM11 3.7L12.6 3.7L12.6 2.3L11 2.3ZM11 8.7L12.6 8.7L12.6 7.3L11 7.3ZM11 13.7L12.6 13.7L12.6 12.3L11 12.3Z"
        case .virtual: "M8 0.6L14.4 4L8 7.4L1.6 4ZM1.1 5.2L7.4 8.5L7.4 15.5L1.1 12.2ZM14.9 12.2L8.6 15.5L8.6 8.5L14.9 5.2Z"
        case .datos: "M8 0.8C11.42 0.8 14.2 1.87 14.2 3.2C14.2 4.53 11.42 5.6 8 5.6C4.58 5.6 1.8 4.53 1.8 3.2C1.8 1.87 4.58 0.8 8 0.8ZM1.8 4.7C1.8 5.92 4.58 6.9 8 6.9C11.42 6.9 14.2 5.92 14.2 4.7L14.2 7.7C14.2 8.92 11.42 9.9 8 9.9C4.58 9.9 1.8 8.92 1.8 7.7ZM1.8 9.1C1.8 10.32 4.58 11.3 8 11.3C11.42 11.3 14.2 10.32 14.2 9.1L14.2 12.6C14.2 13.82 11.42 14.8 8 14.8C4.58 14.8 1.8 13.82 1.8 12.6Z"
        case .nas: "M0.6 1.8L13 1.8L15.4 4.2L15.4 9.4L0.6 9.4ZM3 6.8L7.4 6.8L7.4 5.4L3 5.4ZM11 6.8L12.6 6.8L12.6 5.4L11 5.4ZM7.2 9.4L8.8 9.4L8.8 12.2L7.2 12.2ZM1.6 12.2L14.4 12.2L14.4 14L1.6 14Z"
        case .archivos: "M0.6 2.2L6.1 2.2L7.9 4.2L15.4 4.2L15.4 13.8L0.6 13.8ZM6.4 12L6.4 8.6L7.55 8.6L5.6 6.1L3.65 8.6L4.8 8.6L4.8 12ZM9.6 6.1L9.6 9.5L8.45 9.5L10.4 12L12.35 9.5L11.2 9.5L11.2 6.1Z"
        case .terminal: "M0.6 1.9L12.8 1.9L15.4 4.5L15.4 14.1L0.6 14.1ZM2.56 5.64L4.93 8L2.56 10.36L3.84 11.64L7.47 8L3.84 4.36ZM7.6 11.4L12.4 11.4L12.4 9.7L7.6 9.7Z"
        case .portatil: "M2 1.9L11.8 1.9L14 4.1L14 10.7L2 10.7ZM3.9 5.3L8.6 5.3L8.6 3.9L3.9 3.9ZM0.4 12L15.6 12L15.6 14L0.4 14Z"
        case .consola: "M1.8 3.6L14.2 3.6L15.4 4.8L13.6 11.2L12.2 12.4L3.8 12.4L2.4 11.2L0.6 4.8ZM4.1 5.65C3.58 5.65 3.15 6.08 3.15 6.6C3.15 7.12 3.58 7.55 4.1 7.55C4.62 7.55 5.05 7.12 5.05 6.6C5.05 6.08 4.62 5.65 4.1 5.65ZM6.7 5.65C6.18 5.65 5.75 6.08 5.75 6.6C5.75 7.12 6.18 7.55 6.7 7.55C7.22 7.55 7.65 7.12 7.65 6.6C7.65 6.08 7.22 5.65 6.7 5.65ZM9.3 5.65C8.78 5.65 8.35 6.08 8.35 6.6C8.35 7.12 8.78 7.55 9.3 7.55C9.82 7.55 10.25 7.12 10.25 6.6C10.25 6.08 9.82 5.65 9.3 5.65ZM11.9 5.65C11.38 5.65 10.95 6.08 10.95 6.6C10.95 7.12 11.38 7.55 11.9 7.55C12.42 7.55 12.85 7.12 12.85 6.6C12.85 6.08 12.42 5.65 11.9 5.65ZM5.4 8.65C4.88 8.65 4.45 9.08 4.45 9.6C4.45 10.12 4.88 10.55 5.4 10.55C5.92 10.55 6.35 10.12 6.35 9.6C6.35 9.08 5.92 8.65 5.4 8.65ZM8 8.65C7.48 8.65 7.05 9.08 7.05 9.6C7.05 10.12 7.48 10.55 8 10.55C8.52 10.55 8.95 10.12 8.95 9.6C8.95 9.08 8.52 8.65 8 8.65ZM10.6 8.65C10.08 8.65 9.65 9.08 9.65 9.6C9.65 10.12 10.08 10.55 10.6 10.55C11.12 10.55 11.55 10.12 11.55 9.6C11.55 9.08 11.12 8.65 10.6 8.65Z"
        case .puerto: "M1.8 4.6L4.8 4.6L4.8 1.2L11.2 1.2L11.2 4.6L14.2 4.6L14.2 14.8L1.8 14.8ZM4.2 14.8L5.6 14.8L5.6 9.6L4.2 9.6ZM7.3 14.8L8.7 14.8L8.7 9.6L7.3 9.6ZM10.4 14.8L11.8 14.8L11.8 9.6L10.4 9.6Z"
        case .monitor: "M0.6 1.6L12.8 1.6L15.4 4.2L15.4 12L0.6 12ZM4.6 13.1L11.4 13.1L11.4 14.7L4.6 14.7ZM2.4 7.92L5.23 7.92L6.35 5.83L8.85 11.22L10.63 7.92L13.6 7.92L13.6 6.48L9.77 6.48L8.95 7.98L6.45 2.57L4.37 6.48L2.4 6.48Z"
        case .nube: "M4.5 6.1C6.6 6.1 8.3 7.8 8.3 9.9C8.3 12 6.6 13.7 4.5 13.7C2.4 13.7 0.7 12 0.7 9.9C0.7 7.8 2.4 6.1 4.5 6.1ZM8.6 2.4C11.14 2.4 13.2 4.46 13.2 7C13.2 9.54 11.14 11.6 8.6 11.6C6.06 11.6 4 9.54 4 7C4 4.46 6.06 2.4 8.6 2.4ZM12.1 6.9C13.98 6.9 15.5 8.42 15.5 10.3C15.5 12.18 13.98 13.7 12.1 13.7C10.22 13.7 8.7 12.18 8.7 10.3C8.7 8.42 10.22 6.9 12.1 6.9ZM4.5 9L12.1 9L12.1 13.7L4.5 13.7Z"
        case .internet: "M8 0.5C12.14 0.5 15.5 3.86 15.5 8C15.5 12.14 12.14 15.5 8 15.5C3.86 15.5 0.5 12.14 0.5 8C0.5 3.86 3.86 0.5 8 0.5ZM8 2.1C4.74 2.1 2.1 4.74 2.1 8C2.1 11.26 4.74 13.9 8 13.9C11.26 13.9 13.9 11.26 13.9 8C13.9 4.74 11.26 2.1 8 2.1ZM8 1C10.15 1 11.9 4.13 11.9 8C11.9 11.87 10.15 15 8 15C5.85 15 4.1 11.87 4.1 8C4.1 4.13 5.85 1 8 1ZM8 2C6.67 2 5.6 4.69 5.6 8C5.6 11.31 6.67 14 8 14C9.33 14 10.4 11.31 10.4 8C10.4 4.69 9.33 2 8 2ZM1.2 7.2L14.8 7.2L14.8 8.8L1.2 8.8Z"
        case .telefono: "M2.7 1.4L13.3 1.4L15.4 3.5L15.4 6.8L11.3 6.8L11.3 4.7L4.7 4.7L4.7 6.8L0.6 6.8L0.6 3.5ZM5.8 5.9L10.2 5.9L10.2 8L12.8 8L14.8 14.8L1.2 14.8L3.2 8L5.8 8ZM8 9.4C6.95 9.4 6.1 10.25 6.1 11.3C6.1 12.35 6.95 13.2 8 13.2C9.05 13.2 9.9 12.35 9.9 11.3C9.9 10.25 9.05 9.4 8 9.4Z"
        case .camara: "M0.6 3.6L8.4 3.6L10.4 5.6L10.4 12.4L0.6 12.4ZM11.5 7L15.4 4.4L15.4 11.6L11.5 9ZM5.3 6.2C4.25 6.2 3.4 7.05 3.4 8.1C3.4 9.15 4.25 10 5.3 10C6.35 10 7.2 9.15 7.2 8.1C7.2 7.05 6.35 6.2 5.3 6.2Z"
        case .energia: "M8.8 6.5L13.6 6.5L6 15.5L7 9.3L2.4 9.3L9.8 0.5Z"
        case .laboratorio: "M4.9 0.8L11.1 0.8L11.1 2.5L10.1 2.5L10.1 6L14.7 13.4L13.6 15.2L2.4 15.2L1.3 13.4L5.9 6L5.9 2.5L4.9 2.5ZM7.4 6.4L5.4 9.7L10.6 9.7L8.6 6.4L8.6 2.5L7.4 2.5Z"
        case .sede: "M1.4 0.8L7.8 0.8L10 3L10 15.2L1.4 15.2ZM11 6L14.8 6L14.8 15.2L11 15.2ZM3.3 5.3L4.8 5.3L4.8 3.8L3.3 3.8ZM3.3 8.3L4.8 8.3L4.8 6.8L3.3 6.8ZM3.3 11.3L4.8 11.3L4.8 9.8L3.3 9.8ZM6.4 5.3L7.9 5.3L7.9 3.8L6.4 3.8ZM6.4 8.3L7.9 8.3L7.9 6.8L6.4 6.8ZM6.4 11.3L7.9 11.3L7.9 9.8L6.4 9.8ZM12.15 9.5L13.65 9.5L13.65 8L12.15 8ZM12.15 12.5L13.65 12.5L13.65 11L12.15 11Z"
        }
    }
}
