import NetDeckCore
import WinUI

/// FTP: la contraseña dentro del explorador (`FTPPasswordPrompt` del Mac): no había una guardada que valiera o la contraseña
/// automática está apagada. No se guarda aquí: se entrega y se borra. // no verificado en Windows
@MainActor
final class TarjetaClaveFTP {
    private(set) var view: FrameworkElement = Border()
    private let browser: RemoteBrowser
    private let clave = EstiloMac.actual.secreto(L("Contraseña"), id: "FTP_Contraseña") { _ in }
    private var guardar = false
    private var conectar: BotonNeon?

    /// `motivo`: por qué se pide, si la guardada no ha valido. `guardable`: se ofrece guardarla (no en la demo: el Llavero de
    /// Windows es el de verdad).
    init(_ browser: RemoteBrowser, motivo: String?, guardable: Bool) {
        self.browser = browser
        let e = EstiloMac.actual
        let titulo = e.parrafo(L("Contraseña de \(browser.user)@\(browser.route.target.host)"), tamano: 14)
        titulo.fontWeight.weight = 700
        let aviso = e.parrafo(L("FTP no va cifrado: la contraseña viaja tal cual por la red."), tamano: 11)
        aviso.foreground = e.aviso
        clave.passwordChanged.addHandler { [weak self] _, _ in
            if let self { conectar?.encendido = !clave.password.isEmpty }
        }
        clave.fontFamily = EstiloMac.fuenteMono
        clave.fontSize = 13
        clave.height = 30
        clave.padding = Thickness(left: 8, top: 5, right: 8, bottom: 4)
        clave.background = EstiloMac.pincel(e.tema.background.opaque)
        clave.borderBrush = e.acento(alfa: 0.3)
        var piezas: [FrameworkElement] = []
        if let motivo {
            let t = e.parrafo(motivo, tamano: 11.5)
            t.foreground = e.mal
            piezas.append(t)
        }
        piezas.append(clave)
        if guardable {
            piezas.append(e.casilla(L("Guardarla en el Llavero como «\(browser.saveTarget.account)»"), false, id: "FTP_Guardar") { [weak self] in
                self?.guardar = $0
            })
        }
        let boton = BotonNeon(L("Conectar"), glifo: Glifo.conectar, tinte: e.tema.accent, estilo: e, id: "FTP_Conectar") { [weak self] in
            self?.entregar()
        }
        boton.activo = true
        boton.encendido = false
        boton.vista.horizontalAlignment = .right
        piezas.append(boton.vista)
        conectar = boton
        clave.keyDown.addHandler { [weak self] _, args in
            guard let args, args.key == .enter else { return }
            args.handled = true
            self?.entregar()
        }
        view = PiezasExplorador.tarjeta(Glifo.llave, color: e.aviso, titulo: titulo, detalle: aviso, piezas, ancho: 440)
        AutomationProperties.setAutomationId(view, "FTP_Tarjeta")
    }

    /// Con la tarjeta ya en pantalla: el cursor, en el campo.
    func enfocar() { _ = try? clave.focus(.programmatic) }

    private func entregar() {
        let secreto = clave.password
        guard !secreto.isEmpty else { return }
        clave.password = ""
        browser.connectFTP(password: secreto, save: guardar ? browser.saveTarget : nil)
    }
}
