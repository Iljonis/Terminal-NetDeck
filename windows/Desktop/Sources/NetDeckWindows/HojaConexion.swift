import Foundation
import NetDeckCore
import WinUI

/// Conexión rápida o acceso directo de salto, como la del Mac: «equipo» (alias o usuario@equipo[:puerto]) por «salto»
/// (una sesión, opcional).
final class HojaConexion {
    let view = ScrollViewer()
    var onClose: (() -> Void)?
    /// equipo, salto ("" = directo), usuario (nil = el del equipo o el de la sesión), protocolo.
    var onConectar: ((String, String, String?, SessionProfile.Transport) -> Void)?

    // (se rehacen en cada `show`, con el tema de entonces)
    private var hostBox = TextBox()
    private var saltoCombo = ComboBox()
    private var usuarioBox = TextBox()
    private var protocoloCaja = StackPanel()
    private var protocolo = SessionProfile.Transport.ssh
    private var conectarBtn = Button()
    private var saltos: [String] = []
    private var enfocar = false

    private static let protocolos: [SessionProfile.Transport] = [.ssh, .telnet]

    init() {
        view.verticalScrollBarVisibility = .auto
        view.horizontalScrollBarVisibility = .disabled
        view.visibility = .collapsed
        // El TextBox no acepta el foco hasta tener tamaño (se hace visible en la misma pasada).
        view.layoutUpdated.addHandler { [weak self] _, _ in
            guard let self, enfocar, view.visibility == .visible, hostBox.actualWidth > 0 else { return }
            if (try? hostBox.focus(.keyboard)) == true { enfocar = false }
        }
    }

    /// El formulario de la hoja del Mac: una tarjeta con la etiqueta a la izquierda y «Cancelar»/«Conectar» abajo.
    private func construir() {
        let e = EstiloMac.actual
        hostBox = TextBox()
        saltoCombo = ComboBox()
        usuarioBox = TextBox()
        protocoloCaja = StackPanel()
        conectarBtn = Button()

        hostBox.placeholderText = L("192.0.2.5 · admin@core-01 · core-01:2222")
        hostBox.width = 340
        AutomationProperties.setAutomationId(hostBox, "Hoja_Host")
        hostBox.textChanged.addHandler { [weak self] _, _ in self?.actualizarConectar() }
        saltoCombo.width = 340
        AutomationProperties.setAutomationId(saltoCombo, "Hoja_Salto")
        usuarioBox.placeholderText = L("(el del equipo o el de la sesión)")
        usuarioBox.width = 340
        AutomationProperties.setAutomationId(usuarioBox, "Hoja_Usuario")
        for campo in [hostBox, usuarioBox] {
            campo.keyDown.addHandler { [weak self] _, args in
                guard let args, args.key.rawValue == 13 else { return }
                args.handled = true
                self?.conectar()
            }
        }
        dibujarProtocolo()

        e.rotular(conectarBtn, L("Conectar"), glifo: Glifo.conectar, papel: .principal)
        AutomationProperties.setAutomationId(conectarBtn, "Hoja_Conectar")
        conectarBtn.click.addHandler { [weak self] _, _ in self?.conectar() }
        let cancelar = e.boton(L("Cancelar"), id: "Hoja_Cancelar") { [weak self] in self?.onClose?() }

        let form = StackPanel()
        form.spacing = 12
        form.width = 520
        form.margin = Thickness(left: 14, top: 8, right: 14, bottom: 12)
        form.children.append(e.cabecera(L("Conexión rápida"), tamano: 15))
        e.apartado(nil, [e.fila(L("Equipo"), hostBox), e.fila(L("Salto"), saltoCombo), e.fila(L("Usuario"), usuarioBox),
                         e.fila(L("Protocolo"), protocoloCaja)], en: form)
        form.children.append(e.pie([], [cancelar, conectarBtn]))
        view.content = form
    }

    private func dibujarProtocolo() {
        protocoloCaja.children.clear()
        protocoloCaja.children.append(EstiloMac.actual.segmentos(
            Self.protocolos.map { ($0.rawValue, $0.rawValue) }, protocolo.rawValue, id: "Hoja_Transporte") { [weak self] v in
            guard let self, let p = SessionProfile.Transport(rawValue: v) else { return }
            self.protocolo = p
            self.dibujarProtocolo()
        })
    }

    /// `sesiones`: los nombres para «Salto», además de «Directo».
    func show(sesiones: [String]) {
        protocolo = .ssh
        construir()
        saltos = [""] + sesiones
        saltoCombo.items.clear()
        saltoCombo.items.append(L("Directo"))
        for s in sesiones { saltoCombo.items.append(s) }
        saltoCombo.selectedIndex = 0
        actualizarConectar()
        enfocar = true
        view.visibility = .visible
    }

    private func actualizarConectar() {
        conectarBtn.isEnabled = Endpoint(parsing: hostBox.text.trimmingCharacters(in: .whitespaces)) != nil
    }

    private func conectar() {
        let equipo = hostBox.text.trimmingCharacters(in: .whitespaces)
        guard Endpoint(parsing: equipo) != nil else { return }
        let usuario = usuarioBox.text.trimmingCharacters(in: .whitespaces)
        let i = Int(saltoCombo.selectedIndex)
        let salto = saltos.indices.contains(i) ? saltos[i] : ""
        onConectar?(equipo, salto, usuario.isEmpty ? nil : usuario, protocolo)
    }
}
