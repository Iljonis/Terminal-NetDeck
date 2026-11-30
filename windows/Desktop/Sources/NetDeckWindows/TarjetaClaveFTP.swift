import Foundation
import NetDeckCore
import WinUI
import struct UWP.FontWeight

/// FTP: la contraseña dentro del explorador, como `FTPPasswordPrompt` del Mac (no había una guardada que valiera o la
/// contraseña automática está apagada). Tarjeta de 440 con el fondo de la barra y el borde de acento al 40 %: llave en
/// `aviso`, «Contraseña de usuario@equipo», el aviso de que FTP no va cifrado, el motivo (si la guardada no ha valido),
/// el campo, «Guardarla en el Llavero como «…»» y «Conectar». La contraseña no se guarda aquí: se entrega y se borra.
/// no verificado en Windows
final class TarjetaClaveFTP {
    let view = Border()
    /// La contraseña escrita y si se guarda en el Llavero.
    var onConnect: ((String, Bool) -> Void)?

    private let titulo = TextBlock()
    private let aviso = TextBlock()
    private let motivo = TextBlock()
    private let clave = PasswordBox()
    private let guardar = CheckBox()
    private var conectar = Button()
    private let llave = TextBlock()

    init() {
        let pila = StackPanel()
        pila.spacing = 12
        titulo.fontSize = 14
        titulo.fontWeight = FontWeight(weight: 700)
        titulo.textWrapping = .wrap
        aviso.text = L("FTP no va cifrado: la contraseña viaja tal cual por la red.")
        aviso.fontSize = 11
        aviso.textWrapping = .wrap
        let textos = StackPanel()
        textos.spacing = 3
        textos.children.append(titulo)
        textos.children.append(aviso)
        llave.fontFamily = EstiloMac.fuenteIconos
        llave.fontSize = 20
        llave.text = Glifo.llave
        llave.verticalAlignment = .center
        llave.margin = Thickness(left: 0, top: 0, right: 10, bottom: 0)
        pila.children.append(PiezasExplorador.enFila([(.auto, [llave]), (.star, [textos])]))
        motivo.fontSize = 11.5
        motivo.textWrapping = .wrap
        pila.children.append(motivo)
        clave.placeholderText = L("Contraseña")
        clave.fontFamily = EstiloMac.fuenteMono
        clave.fontSize = 13
        clave.minHeight = 30
        AutomationProperties.setAutomationId(clave, "FTP_Contraseña")
        AutomationProperties.setName(clave, L("Contraseña"))
        clave.keyDown.addHandler { [weak self] _, args in
            guard let args, args.key.rawValue == 13 else { return }        // (Intro: conectar)
            args.handled = true
            self?.entregar()
        }
        clave.passwordChanged.addHandler { [weak self] _, _ in
            guard let self else { return }
            conectar.isEnabled = !clave.password.isEmpty
        }
        pila.children.append(clave)
        guardar.fontSize = 11.5
        AutomationProperties.setAutomationId(guardar, "FTP_Guardar")
        pila.children.append(guardar)
        conectar = PiezasExplorador.botonTexto(L("Conectar"), Glifo.conectar, id: "FTP_Conectar", principal: true) { [weak self] in
            self?.entregar()
        }
        conectar.horizontalAlignment = .right
        conectar.isEnabled = false
        pila.children.append(conectar)
        view.child = pila
        view.width = 440
        view.padding = Thickness(left: 20, top: 20, right: 20, bottom: 20)
        view.borderThickness = Thickness(left: 1, top: 1, right: 1, bottom: 1)
        view.horizontalAlignment = .center
        view.verticalAlignment = .center
        AutomationProperties.setAutomationId(view, "FTP_Tarjeta")
    }

    /// `cuenta`: «usuario@equipo»; `guardarComo`: el nombre en el Llavero; `motivo`: por qué se pide (en rojo);
    /// `guardable`: se ofrece guardarla.
    func show(cuenta: String, guardarComo: String, motivo texto: String?, guardable: Bool) {
        let e = EstiloMac.actual
        view.background = e.barra
        view.borderBrush = e.acento(alfa: 0.4)
        view.cornerRadius = EstiloMac.radio(8)
        llave.foreground = e.aviso
        titulo.text = L("Contraseña de \(cuenta)")
        titulo.foreground = e.texto
        aviso.foreground = e.aviso
        motivo.text = texto ?? ""
        motivo.foreground = e.mal
        motivo.visibility = texto == nil ? .collapsed : .visible
        guardar.content = L("Guardarla en el Llavero como «\(guardarComo)»")
        guardar.visibility = guardable ? .visible : .collapsed
        if !guardable { guardar.isChecked = false }
        guardar.foreground = e.texto
        clave.password = ""
        conectar.isEnabled = false
    }

    /// Con la tarjeta ya en pantalla: el cursor, en el campo.
    func enfocar() { _ = try? clave.focus(.programmatic) }

    private func entregar() {
        let secreto = clave.password
        guard !secreto.isEmpty else { return }
        clave.password = ""
        onConnect?(secreto, guardar.isChecked == true)
    }
}
