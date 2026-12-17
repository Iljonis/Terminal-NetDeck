import WinSDK

/// Lo que de las ventanas sólo se sabe por Win32.
enum VentanaWin32 {
    /// Si hay a la vista otra ventana principal de Terminal NetDeck de otro proceso («Nueva ventana» arranca otra
    /// copia de la app).
    static func hayOtraVentana() -> Bool {
        let propio = GetCurrentProcessId()
        return "WinUIDesktopWin32WindowClass".withCString(encodedAs: UTF16.self) { clase in
            "Terminal NetDeck".withCString(encodedAs: UTF16.self) { titulo in
                var actual: HWND?
                while let ventana = FindWindowExW(nil, actual, clase, titulo) {
                    var proceso: DWORD = 0
                    _ = GetWindowThreadProcessId(ventana, &proceso)
                    if proceso != propio, IsWindowVisible(ventana) != false { return true }
                    actual = ventana
                }
                return false
            }
        }
    }
}
