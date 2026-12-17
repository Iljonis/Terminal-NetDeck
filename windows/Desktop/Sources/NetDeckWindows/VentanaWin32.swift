import Foundation
import NetDeckCore
import WinSDK

/// Lo que de las ventanas sólo se sabe por Win32. Cada ventana principal es una copia de la app («Nueva ventana»
/// arranca otra), así que se preguntan unas por otras al sistema.
enum VentanaWin32 {
    /// Si hay a la vista otra ventana principal de Terminal NetDeck de otro proceso.
    static func hayOtraVentana() -> Bool { buscar(propia: false) != nil }

    /// La ventana principal de este proceso.
    static func principal() -> HWND? { buscar(propia: true) }

    private static func buscar(propia: Bool) -> HWND? {
        let yo = GetCurrentProcessId()
        return "WinUIDesktopWin32WindowClass".withCString(encodedAs: UTF16.self) { clase in
            "Terminal NetDeck".withCString(encodedAs: UTF16.self) { titulo -> HWND? in
                var actual: HWND?
                while let ventana = FindWindowExW(nil, actual, clase, titulo) {
                    var proceso: DWORD = 0
                    _ = GetWindowThreadProcessId(ventana, &proceso)
                    if (proceso == yo) == propia, propia || IsWindowVisible(ventana) != false { return ventana }
                    actual = ventana
                }
                return nil
            }
        }
    }

    // MARK: - quién tiene cada ventana guardada (abiertas.json)

    private static func conNombre<T>(_ id: String, _ cuerpo: (UnsafePointer<WCHAR>) -> T) -> T {
        "Local\\TerminalNetDeck-ventana-\(id)".withCString(encodedAs: UTF16.self, cuerpo)
    }

    /// Marca que la copia `id` sigue abierta: un mutex con nombre, que dura mientras no se suelte o acabe el proceso.
    static func marcar(_ id: String) -> HANDLE? { conNombre(id) { CreateMutexW(nil, false, $0) } }

    static func soltar(_ marca: HANDLE) { _ = CloseHandle(marca) }

    static func sigueAbierta(_ id: String) -> Bool {
        // (SYNCHRONIZE: basta para saber si existe)
        guard let marca = conNombre(id, { OpenMutexW(DWORD(0x0010_0000), false, $0) }) else { return false }
        soltar(marca)
        return true
    }

    // MARK: - posición

    /// El marco normal de la ventana (aunque esté maximizada o minimizada) y si está maximizada, en píxeles.
    static func posicion(_ ventana: HWND) -> SavedPlacement? {
        var r = RECT()
        let maximizada = IsZoomed(ventana) != false
        if maximizada || IsIconic(ventana) != false {
            var datos = WINDOWPLACEMENT()
            datos.length = UINT(MemoryLayout<WINDOWPLACEMENT>.size)
            guard GetWindowPlacement(ventana, &datos) != false else { return nil }
            r = datos.rcNormalPosition
        } else {
            guard GetWindowRect(ventana, &r) != false else { return nil }
        }
        return SavedPlacement(frame: rectangulo(r), maximized: maximizada)
    }

    static func maximizar(_ ventana: HWND) { _ = ShowWindow(ventana, SW_MAXIMIZE) }

    /// La zona útil (sin la barra de tareas) de cada pantalla.
    static func pantallas() -> [CGRect] {
        final class Lista { var zonas: [CGRect] = [] }
        let lista = Lista()
        let contexto = LPARAM(Int(bitPattern: Unmanaged.passUnretained(lista).toOpaque()))
        _ = EnumDisplayMonitors(nil, nil, { monitor, _, _, datos in
            var info = MONITORINFO()
            info.cbSize = DWORD(MemoryLayout<MONITORINFO>.size)
            if GetMonitorInfoW(monitor, &info) != false, let puntero = UnsafeMutableRawPointer(bitPattern: Int(datos)) {
                Unmanaged<Lista>.fromOpaque(puntero).takeUnretainedValue().zonas.append(VentanaWin32.rectangulo(info.rcWork))
            }
            return true
        }, contexto)
        return withExtendedLifetime(lista) { lista.zonas }
    }

    private static func rectangulo(_ r: RECT) -> CGRect {
        CGRect(x: Int(r.left), y: Int(r.top), width: Int(r.right - r.left), height: Int(r.bottom - r.top))
    }
}
