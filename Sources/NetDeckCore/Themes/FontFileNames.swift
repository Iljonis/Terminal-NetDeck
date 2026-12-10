import Foundation

/// El nombre de familia de un archivo de letra (.ttf/.otf), leído de su tabla `name`. La app de Windows lo usa para
/// dibujar con las fuentes de su carpeta Fonts sin instalarlas: WinUI (DirectWrite) no ve las que se cargan en privado
/// con GDI, pero sí una `FontFamily` que apunte al archivo («…/Fonts/JetBrainsMono[wght].ttf#JetBrains Mono»).
public enum FontFileNames {
    /// Las familias del archivo: primero la tipográfica (nameID 16) y después la de siempre (nameID 1), sin repetir.
    /// Vacío si no es un TrueType/OpenType que se pueda leer.
    public static func families(in data: Data) -> [String] {
        let bytes = [UInt8](data)
        func u16(_ at: Int) -> Int? { at >= 0 && at + 2 <= bytes.count ? Int(bytes[at]) << 8 | Int(bytes[at + 1]) : nil }
        func u32(_ at: Int) -> Int? {
            guard let alto = u16(at), let bajo = u16(at + 2) else { return nil }
            return alto << 16 | bajo
        }
        guard let tablas = u16(4), tablas < 512 else { return [] }
        var nombre: (offset: Int, length: Int)?
        for i in 0..<tablas {
            let registro = 12 + i * 16
            guard registro + 16 <= bytes.count else { return [] }
            if bytes[registro..<registro + 4].elementsEqual("name".utf8), let offset = u32(registro + 8), let length = u32(registro + 12) {
                nombre = (offset, length)
                break
            }
        }
        guard let nombre, nombre.offset + nombre.length <= bytes.count,
              let cuantos = u16(nombre.offset + 2), let base = u16(nombre.offset + 4) else { return [] }
        var porId: [Int: (prioridad: Int, texto: String)] = [:]
        for i in 0..<cuantos {
            let r = nombre.offset + 6 + i * 12
            guard let plataforma = u16(r), let codificacion = u16(r + 2), let idioma = u16(r + 4), let id = u16(r + 6),
                  let largo = u16(r + 8), let desde = u16(r + 10), id == 1 || id == 16 else { continue }
            let inicio = nombre.offset + base + desde
            guard largo > 0, inicio + largo <= bytes.count else { continue }
            let trozo = Array(bytes[inicio..<inicio + largo])
            let texto: String
            let prioridad: Int
            switch (plataforma, codificacion) {
            case (3, 1), (3, 10), (0, _):
                var unidades: [UInt16] = []
                for j in stride(from: 0, to: trozo.count - 1, by: 2) { unidades.append(UInt16(trozo[j]) << 8 | UInt16(trozo[j + 1])) }
                texto = String(decoding: unidades, as: UTF16.self)
                prioridad = plataforma == 3 && idioma == 0x409 ? 3 : 2
            case (1, 0):
                texto = String(decoding: trozo.map { $0 < 0x80 ? $0 : UInt8(ascii: "?") }, as: UTF8.self)
                prioridad = 1
            default:
                continue
            }
            let limpio = texto.trimmingCharacters(in: .whitespacesAndNewlines.union(.controlCharacters))
            guard !limpio.isEmpty else { continue }
            if (porId[id]?.prioridad ?? 0) < prioridad { porId[id] = (prioridad, limpio) }
        }
        var familias: [String] = []
        for id in [16, 1] { if let t = porId[id]?.texto, !familias.contains(t) { familias.append(t) } }
        return familias
    }

    /// Familia (en minúsculas) → archivo, de los .ttf/.otf de `folder`. Si dos archivos dan la misma familia (Regular y
    /// Bold), gana el variable («[wght]») o el «Regular»; entre iguales, el primero por orden alfabético.
    public static func index(folder: URL) -> [String: URL] {
        guard let archivos = try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil) else { return [:] }
        var indice: [String: URL] = [:]
        let ordenados = archivos.filter { ["ttf", "otf"].contains($0.pathExtension.lowercased()) }
            .sorted { preferido($0) == preferido($1) ? $0.lastPathComponent < $1.lastPathComponent : preferido($0) }
        for archivo in ordenados {
            guard let datos = try? Data(contentsOf: archivo, options: .mappedIfSafe) else { continue }
            for familia in families(in: datos) where indice[familia.lowercased()] == nil {
                indice[familia.lowercased()] = archivo
            }
        }
        return indice
    }

    private static func preferido(_ archivo: URL) -> Bool {
        let n = archivo.lastPathComponent
        return n.contains("[") || n.localizedCaseInsensitiveContains("Regular")
    }
}
