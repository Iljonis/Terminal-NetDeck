import Foundation
import NetDeckCore
import WinSDK

/// Sin pestaña (túneles, explorador SFTP): el askpass pregunta en una ventana, como `DialogAskpass` en el Mac.
final class VentanaAskpass: AskpassUI {
    private var notas: [String] = []
    /// (sin pestaña: lo dice la app al conectar, `Askpass.savedMessage`)
    var reportsSaved: Bool { true }

    /// Se enseña con la siguiente pregunta; lo dicho al final no: ssh espera a que termine el askpass.
    func say(_ s: String) {
        let limpio = Askpass.plain(s)
        if !limpio.isEmpty { notas.append(limpio) }
    }

    func read(secret: Bool) -> String? { preguntar(notas.popLast() ?? "", casilla: secret ? .oculta : .visible) }

    /// El botón por defecto (Intro) es el que diga `d`; Esc, siempre «No».
    func yesNo(_ question: String, default d: Bool) -> Bool? { preguntar(question, casilla: nil, porDefecto: d) != nil }

    private enum Casilla: UInt32 { case visible = 0, oculta = 0x20 }         // (0x20: ES_PASSWORD)

    /// nil: «Cancelar», «No», Esc o la ✕. El texto puede venir del servidor (un código, su aviso): se recorta para que los
    /// botones no se salgan de la pantalla.
    private func preguntar(_ pregunta: String, casilla: Casilla?, porDefecto: Bool = true) -> String? {
        let texto = String((notas + [pregunta]).joined(separator: "\n\n").prefix(1500))
        notas = []
        // Medidas en unidades de diálogo (un carácter medio = 4×8), que Windows ajusta a la letra y a la escala.
        let ancho: WORD = 260, margen: WORD = 10
        let lineas = texto.components(separatedBy: .newlines).reduce(0) { $0 + max(1, ($1.count + 49) / 50) }
        let altoTexto = WORD(min(lineas, 30) * 8 + 2)
        let yBotones = margen + altoTexto + (casilla == nil ? 8 : 32)
        var plantilla = Plantilla(controles: casilla == nil ? 3 : 4, ancho: ancho, alto: yBotones + 14 + margen)
        plantilla.control(.texto, 0x80, id: 0xFFFF, texto, [margen, margen, ancho - 2 * margen, altoTexto])     // (SS_NOPREFIX)
        if let casilla {                                                          // WS_BORDER | WS_TABSTOP | ES_AUTOHSCROLL
            plantilla.control(.casilla, 0x0081_0080 | casilla.rawValue, id: idCasilla, "",
                              [margen, margen + altoTexto + 6, ancho - 2 * margen, 14])
        }
        let (si, no) = casilla == nil ? (L("Sí"), L("No")) : (L("Aceptar"), L("Cancelar"))
        plantilla.control(.boton, 0x0001_0000 | (porDefecto ? 1 : 0), id: idSi, si, [ancho - margen - 126, yBotones, 60, 14])
        plantilla.control(.boton, 0x0001_0000 | (porDefecto ? 0 : 1), id: idNo, no, [ancho - margen - 60, yBotones, 60, 14])
        escrito = ""
        let foco = casilla != nil ? idCasilla : porDefecto ? idSi : idNo
        let boton = plantilla.palabras.withUnsafeBytes {
            DialogBoxIndirectParamW(GetModuleHandleW(nil), $0.baseAddress?.assumingMemoryBound(to: DLGTEMPLATE.self), nil,
                                    procedimiento, LPARAM(foco))
        }
        if boton <= 0 { ErrorLog.warning("askpass", "no se ha podido abrir la ventana de la pregunta (\(GetLastError()))") }
        // (ASFW_ANY: la siguiente pregunta de ssh, p. ej. la contraseña tras la huella, la abre otro proceso y sale también delante)
        _ = AllowSetForegroundWindow(DWORD.max)
        return boton == INT_PTR(idSi) ? escrito : nil
    }
}

private let idSi: WORD = 1, idNo: WORD = 2, idCasilla: WORD = 100              // (IDOK e IDCANCEL: Intro y Esc)
private var escrito = ""

private let procedimiento: DLGPROC = { ventana, mensaje, w, l in
    switch mensaje {
    case UINT(WM_INITDIALOG):
        _ = SetFocus(GetDlgItem(ventana, Int32(truncatingIfNeeded: l)))
        // (el 1 de NetDeckAskpass.rc)
        let logo = LoadIconW(GetModuleHandleW(nil), UnsafePointer<WCHAR>(bitPattern: 1))
        _ = SendMessageW(ventana, UINT(WM_SETICON), WPARAM(ICON_SMALL), LPARAM(Int(bitPattern: logo)))
        return 0
    case UINT(WM_COMMAND):
        let boton = WORD(truncatingIfNeeded: w)
        guard boton == idSi || boton == idNo else { return 0 }
        var letras = [WCHAR](repeating: 0, count: 2048)
        let n = GetDlgItemTextW(ventana, Int32(idCasilla), &letras, Int32(letras.count))
        escrito = String(decoding: letras.prefix(Int(n)), as: UTF16.self)
        _ = EndDialog(ventana, INT_PTR(boton))
        return 1
    default:
        return 0
    }
}

/// Un cuadro de diálogo de Win32 en memoria (DLGTEMPLATE y sus DLGITEMTEMPLATE).
private struct Plantilla {
    enum Clase: WORD { case boton = 0x80, casilla = 0x81, texto = 0x82 }
    private(set) var palabras: [WORD] = []

    /// Centrado y por encima de todo (WS_EX_TOPMOST y DS_SETFOREGROUND): lo abre un nieto de la app.
    init(controles: WORD, ancho: WORD, alto: WORD) {
        doble(0x90C8_0A48)       // WS_POPUP | WS_VISIBLE | WS_CAPTION | WS_SYSMENU | DS_CENTER | DS_SETFOREGROUND | DS_SHELLFONT
        doble(0x8)
        palabras += [controles, 0, 0, ancho, alto, 0, 0]
        cadena("Terminal NetDeck")
        palabras.append(9)
        cadena("Segoe UI")
    }

    /// `marco`: x, y, ancho y alto.
    mutating func control(_ clase: Clase, _ estilo: UInt32, id: WORD, _ texto: String, _ marco: [WORD]) {
        if palabras.count % 2 != 0 { palabras.append(0) }                       // (cada control empieza en un múltiplo de 4)
        doble(0x5000_0000 | estilo)                                             // WS_CHILD | WS_VISIBLE
        doble(0)
        palabras += marco + [id, 0xFFFF, clase.rawValue]
        cadena(texto)
        palabras.append(0)
    }

    private mutating func doble(_ v: UInt32) { palabras += [WORD(v & 0xFFFF), WORD(v >> 16)] }
    private mutating func cadena(_ s: String) { palabras += Array(s.utf16) + [0] }
}
