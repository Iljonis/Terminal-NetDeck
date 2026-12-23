import Foundation
import NetDeckCore
import WinUI

/// Conexión rápida, la hoja `ConnectSheet` del Mac (440 de ancho): «equipo» (alias o usuario@equipo[:puerto]) por «salto»
/// (una sesión, opcional). // no verificado en Windows
final class HojaConexion {
    let view = ScrollViewer()
    var onClose: (() -> Void)?
    /// equipo, salto ("" = directo), usuario (nil = el del equipo o el de la sesión), protocolo.
    var onConectar: ((String, String, String?, SessionProfile.Transport) -> Void)?

    // (se rehacen en cada `show`, con el tema de entonces)
    private var equipo = TextBox()
    private var usuario = TextBox()
    private var conectar = Button()
    private var salto = ""
    private var protocolo = SessionProfile.Transport.ssh
    private var protocolos: Segmentos?

    init() {
        view.verticalScrollBarVisibility = .auto
        view.horizontalScrollBarVisibility = .disabled
    }

    /// `sesiones`: el nombre de cada una para «Salto» y cómo se enseña, además de «Directo».
    func show(sesiones: FormOptions<String>) {
        let e = EstiloMac.actual
        (salto, protocolo) = ("", .ssh)
        equipo = e.campo("", indicacion: L("192.0.2.5 · admin@core-01 · core-01:2222"), id: "Hoja_Host") { [weak self] _ in self?.revisar() }
        usuario = e.campo("", indicacion: L("(el del equipo o el de la sesión)"), id: "Hoja_Usuario")
        for campo in [equipo, usuario] {
            campo.keyDown.addHandler { [weak self] _, args in
                guard let args, args.key.rawValue == 13 else { return }
                args.handled = true
                self?.aceptar()
            }
        }
        let saltos = e.desplegable([("", L("Directo"))] + sesiones, "", nombre: L("Salto"), id: "Hoja_Salto") { [weak self] in self?.salto = $0 }
        let protocolos = Segmentos(e, [SessionProfile.Transport.ssh, .telnet].map { ($0.rawValue, $0.rawValue) }, protocolo.rawValue,
                                     id: "Hoja_Transporte") { [weak self] in
            if let elegido = SessionProfile.Transport(rawValue: $0) { self?.protocolo = elegido }
        }
        conectar = e.boton(L("Conectar"), id: "Hoja_Conectar") { [weak self] in self?.aceptar() }
        let cancelar = e.boton(L("Cancelar"), id: "Hoja_Cancelar") { [weak self] in self?.onClose?() }

        let form = StackPanel()
        form.spacing = 18
        form.padding = Thickness(left: 18, top: 18, right: 18, bottom: 18)
        e.apartado(nil, [e.fila(L("Equipo"), campo: equipo), e.fila(L("Salto"), saltos), e.fila(L("Usuario"), campo: usuario),
                         e.fila(L("Protocolo"), protocolos.vista)], en: form)
        self.protocolos = protocolos
        form.children.append(e.pie([], [cancelar, conectar]))
        view.content = form
        revisar()
    }

    private var destino: String { equipo.text.trimmingCharacters(in: .whitespaces) }

    private func revisar() { conectar.isEnabled = Endpoint(parsing: destino) != nil }

    private func aceptar() {
        guard Endpoint(parsing: destino) != nil else { return }
        let suyo = usuario.text.trimmingCharacters(in: .whitespaces)
        onConectar?(destino, salto, suyo.isEmpty ? nil : suyo, protocolo)
    }
}
