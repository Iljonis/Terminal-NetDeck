import Foundation
import NetDeckCore
import WinSDK

/// Diálogos Win32 modales, con la ventana de NetDeck como propietaria.
enum SelectorArchivos {
    static func abrir(titulo: String, tipo: String, patron: String, owner: HWND) throws -> URL? {
        var dialogo = OPENFILENAMEW()
        dialogo.lStructSize = DWORD(MemoryLayout<OPENFILENAMEW>.size)
        dialogo.hwndOwner = owner
        dialogo.nFilterIndex = 1
        dialogo.Flags = DWORD(OFN_EXPLORER | OFN_FILEMUSTEXIST | OFN_PATHMUSTEXIST | OFN_NOCHANGEDIR)
        var ruta = [WCHAR](repeating: 0, count: 32768)
        let filtro = Array("\(tipo)\0\(patron)\0".utf16) + [0]
        let nombre = Array(titulo.utf16) + [0]
        let elegido = ruta.withUnsafeMutableBufferPointer { buffer in
            filtro.withUnsafeBufferPointer { filtro in
                nombre.withUnsafeBufferPointer { nombre in
                    dialogo.lpstrFile = buffer.baseAddress
                    dialogo.nMaxFile = DWORD(buffer.count)
                    dialogo.lpstrFilter = filtro.baseAddress
                    dialogo.lpstrTitle = nombre.baseAddress
                    return GetOpenFileNameW(&dialogo)
                }
            }
        }
        guard elegido else {
            let error = CommDlgExtendedError()
            if error != 0 { throw RemoteError(L("No se puede abrir el selector de archivos (Windows: \(error))")) }
            return nil
        }
        return URL(fileURLWithPath: String(decoding: ruta.prefix { $0 != 0 }, as: UTF16.self))
    }

    /// Varios archivos a la vez («Importar .tema…» del Mac). Con uno, el búfer trae su ruta; con varios, la carpeta y
    /// detrás cada nombre, separados por un 0 y con dos al final.
    // no verificado en Windows
    static func abrirVarios(titulo: String, tipo: String, patron: String, owner: HWND) throws -> [URL] {
        var dialogo = OPENFILENAMEW()
        dialogo.lStructSize = DWORD(MemoryLayout<OPENFILENAMEW>.size)
        dialogo.hwndOwner = owner
        dialogo.nFilterIndex = 1
        dialogo.Flags = DWORD(OFN_EXPLORER | OFN_FILEMUSTEXIST | OFN_PATHMUSTEXIST | OFN_NOCHANGEDIR | OFN_ALLOWMULTISELECT)
        var ruta = [WCHAR](repeating: 0, count: 65536)
        let filtro = Array("\(tipo)\0\(patron)\0".utf16) + [0]
        let nombre = Array(titulo.utf16) + [0]
        let elegido = ruta.withUnsafeMutableBufferPointer { buffer in
            filtro.withUnsafeBufferPointer { filtro in
                nombre.withUnsafeBufferPointer { nombre in
                    dialogo.lpstrFile = buffer.baseAddress
                    dialogo.nMaxFile = DWORD(buffer.count)
                    dialogo.lpstrFilter = filtro.baseAddress
                    dialogo.lpstrTitle = nombre.baseAddress
                    return GetOpenFileNameW(&dialogo)
                }
            }
        }
        guard elegido else {
            let error = CommDlgExtendedError()
            if error != 0 { throw RemoteError(L("No se puede abrir el selector de archivos (Windows: \(error))")) }
            return []
        }
        // (hasta el primer 0 doble: «carpeta\0a.tema\0b.tema\0\0» o «C:\…\a.tema\0\0»)
        var trozos: [String] = []
        var actual: [WCHAR] = []
        for c in ruta {
            if c != 0 { actual.append(c); continue }
            if actual.isEmpty { break }
            trozos.append(String(decoding: actual, as: UTF16.self))
            actual = []
        }
        guard let primero = trozos.first else { return [] }
        if trozos.count == 1 { return [URL(fileURLWithPath: primero)] }
        let carpeta = URL(fileURLWithPath: primero, isDirectory: true)
        return trozos.dropFirst().map { carpeta.appendingPathComponent($0) }
    }

    /// «Guardar como» con un nombre propuesto («Exportar .tema…»); nil si se cancela. Si ya existe, Windows pregunta.
    // no verificado en Windows
    static func guardar(titulo: String, tipo: String, patron: String, nombre propuesto: String, owner: HWND) -> URL? {
        var dialogo = OPENFILENAMEW()
        dialogo.lStructSize = DWORD(MemoryLayout<OPENFILENAMEW>.size)
        dialogo.hwndOwner = owner
        dialogo.nFilterIndex = 1
        dialogo.Flags = DWORD(OFN_EXPLORER | OFN_PATHMUSTEXIST | OFN_OVERWRITEPROMPT | OFN_NOCHANGEDIR)
        var ruta = [WCHAR](repeating: 0, count: 32768)
        for (i, c) in propuesto.utf16.prefix(ruta.count - 1).enumerated() { ruta[i] = c }
        let filtro = Array("\(tipo)\0\(patron)\0".utf16) + [0]
        let nombre = Array(titulo.utf16) + [0]
        let defecto = Array((patron.components(separatedBy: ".").last ?? "").utf16) + [0]
        let elegido = ruta.withUnsafeMutableBufferPointer { buffer in
            filtro.withUnsafeBufferPointer { filtro in
                nombre.withUnsafeBufferPointer { nombre in
                    defecto.withUnsafeBufferPointer { ext in
                        dialogo.lpstrFile = buffer.baseAddress
                        dialogo.nMaxFile = DWORD(buffer.count)
                        dialogo.lpstrFilter = filtro.baseAddress
                        dialogo.lpstrTitle = nombre.baseAddress
                        dialogo.lpstrDefExt = ext.baseAddress
                        return GetSaveFileNameW(&dialogo)
                    }
                }
            }
        }
        guard elegido else { return nil }
        return URL(fileURLWithPath: String(decoding: ruta.prefix { $0 != 0 }, as: UTF16.self))
    }

    /// `inicial`: la carpeta que sale elegida al abrirlo.
    static func carpeta(titulo: String, owner: HWND, inicial: URL? = nil) -> URL? {
        var dialogo = BROWSEINFOW()
        dialogo.hwndOwner = owner
        dialogo.ulFlags = UINT(BIF_RETURNONLYFSDIRS | BIF_NEWDIALOGSTYLE)
        let nombre = Array(titulo.utf16) + [0]
        let elegida = inicial?.withUnsafeFileSystemRepresentation { $0.map { String(cString: $0) } }
        let desde = Array((elegida ?? "").utf16) + [0]
        if elegida != nil {
            // (al abrirse, BFFM_INITIALIZED = 1, se le manda BFFM_SETSELECTIONW = WM_USER + 103 con la ruta)
            dialogo.lpfn = { ventana, mensaje, _, datos in
                if mensaje == 1 { _ = SendMessageW(ventana, UINT(WM_USER + 103), 1, datos) }
                return 0
            }
        }
        guard let pidl = desde.withUnsafeBufferPointer({ desde in
            nombre.withUnsafeBufferPointer({ nombre in
                dialogo.lParam = LPARAM(Int(bitPattern: desde.baseAddress))
                dialogo.lpszTitle = nombre.baseAddress
                return SHBrowseForFolderW(&dialogo)
            })
        }) else { return nil }
        defer { CoTaskMemFree(pidl) }
        var ruta = [WCHAR](repeating: 0, count: 32768)
        guard SHGetPathFromIDListEx(pidl, &ruta, DWORD(ruta.count), .init(0)) else { return nil }
        return URL(fileURLWithPath: String(decoding: ruta.prefix { $0 != 0 }, as: UTF16.self), isDirectory: true)
    }

    static func color(_ actual: RGB, owner: HWND) -> RGB? {
        var dialogo = CHOOSECOLORW()
        dialogo.lStructSize = DWORD(MemoryLayout<CHOOSECOLORW>.size)
        dialogo.hwndOwner = owner
        dialogo.Flags = DWORD(CC_RGBINIT | CC_FULLOPEN)
        let c = EstiloMac.color(actual)
        dialogo.rgbResult = DWORD(c.r) | (DWORD(c.g) << 8) | (DWORD(c.b) << 16)
        var personalizados = [COLORREF](repeating: 0, count: 16)
        let elegido = personalizados.withUnsafeMutableBufferPointer { buffer in
            dialogo.lpCustColors = buffer.baseAddress
            return ChooseColorW(&dialogo)
        }
        guard elegido else { return nil }
        return RGB(Double(dialogo.rgbResult & 0xff), Double((dialogo.rgbResult >> 8) & 0xff),
                   Double((dialogo.rgbResult >> 16) & 0xff))
    }

}
