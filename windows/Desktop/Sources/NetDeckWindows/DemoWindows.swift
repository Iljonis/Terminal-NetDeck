import Foundation
import NetDeckCore
import WinUI

/// La demo de Windows, como las capturas del Mac: con `NETDECK_DESKTOP_DEMO=1`, la misma `NETDECK_SNAPSHOT_ACTION` deja
/// la app en la pantalla de cada caso (`windows/scripts/verificar-demo.ps1`). Fuera de la demo no hace nada.
extension NetDeckWindows {
    func accionDeDemo() {
        guard isDemo, let accion = ProcessInfo.processInfo.environment["NETDECK_SNAPSHOT_ACTION"], !accion.isEmpty else { return }
        Task { @MainActor [weak self] in
            try? await Task.sleep(for: .milliseconds(2000))       // (la ventana con su tamaño y la terminal local, abierta)
            self?.ejecutarDemo(accion)
        }
    }

    @MainActor private func ejecutarDemo(_ accion: String) {
        let partes = accion.split(separator: ":", maxSplits: 1).map(String.init)
        let resto = partes.count > 1 ? partes[1] : ""
        switch partes[0] {
        case "settings": ajustesDeDemo(resto)
        case "setup": showAsistente(markSeen: false)
        case "terminal": muestraDeDemo(sufijo: "")
        case "pestañas": pestanasDeDemo(Int(resto) ?? 0)
        case "explorador":                                    // (como el Mac: dos SFTP, cada uno en su pestaña)
            for (nombre, equipo) in [("ficheros-01", "192.0.2.30"), ("copias-02", "198.51.100.40")] {
                openSFTP(rutaDeDemo(nombre, equipo, .sftp))
            }
            if resto == "vista" { dividirEn(.side2) }          // («explorador:vista»: los dos, en una vista partida)
        case "explorador-enviar": enviarDeDemo()
        case "panel-sftp":
            guard let tab = open(rutaDeDemo("core-01", "192.0.2.10", .ssh)) else { return }
            alternarLateralSFTP(tab)
            muestraDeDemo(sufijo: "")
        case "macros": showMacros()
        case "tuneles": showTuneles()
        case "espacios":
            open(.local())
            dividirEn(.side2)
            showWorkspaces()
        case "password-selector": selectorDeDemo()
        case "nuevo": break                                   // (el menú «+» lo pulsa el banco)
        case "sesion-nueva": newSession(kind: .telnet)
        case "pegar":
            // (a un equipo, para que salgan el aviso y «Pegado seguro…», como en el Mac)
            guard let tab = open(rutaDeDemo("core-01", "192.0.2.10", .ssh)) else { return }
            pegar("interface GigabitEthernet0/0/1\n description enlace a core-01\n"
                  + " ip address 192.0.2.1 255.255.255.0\n no shutdown\nreload\n", en: tab)
        case "buscar-registros":
            showBuscarRegistros()
            buscarRegistros.buscarTexto(resto.isEmpty ? "192.0.2.1" : resto)
        case "credencial-bloqueada":
            llavero.cuentasDeDemo(["AD", "Red principal"])
            ledgerClaves.markFailed(.named("AD"))
            showLlavero(cuenta: "AD")
        default: estado = "demo: acción desconocida \(accion)"
        }
    }

    /// El panel de contraseña sin red ni almacén real: el mismo caso que `password-selector` del Mac.
    @MainActor private func selectorDeDemo() {
        guard let tab = open(rutaDeDemo("bastion", "192.0.2.10", .ssh)) else { return }
        Task { @MainActor [weak self, weak tab] in
            try? await Task.sleep(for: .milliseconds(1500))       // (ConPTY limpia la pantalla al arrancar)
            guard let self, let tab else { return }
            let ref = CredentialRef.named("AD")
            let control = ContrasenasTerminal(io: EntradaMacro(tab: tab, promptRule: nil), ledger: CredentialLedger(),
                                              modo: .suggest, store: MemoryCredentialStore([ref: "ejemplo"]))
            control.automatizacion.candidates = { _ in [.init(ref: ref, owners: ["tu.usuario"], origin: .defaultCredential)] }
            clavesTerminal[ObjectIdentifier(tab)] = control
            _ = tab.mostrarMuestra(Data("bastion# ssh tu.usuario@192.0.2.11\r\n".utf8))
            control.automatizacion.beginCommand("ssh tu.usuario@192.0.2.11", after: control.io.cursorRow)
            tab.terminal.feed(byteArray: Array("tu.usuario@192.0.2.11's password: ".utf8))
            tab.avisoClave = await control.automatizacion.observe(control.io, gate: control.gate)?.notice
            render()
        }
    }

    @MainActor private func ajustesDeDemo(_ parte: String) {
        if parte == "credencial" { return showLlavero(nueva: true) }
        let secciones = ["": "contrasenas", "contraseñas": "contrasenas", "terminal:pegar": "terminal"]
        estado = ""
        ajustes.show(settings, estilo: estilo, seccion: secciones[parte] ?? parte)
        showPanel(ajustes.view)
    }

    private func rutaDeDemo(_ titulo: String, _ equipo: String, _ tipo: SessionProfile.Transport) -> ConnectionRoute {
        ConnectionRoute(title: titulo, target: Endpoint(user: "tu.usuario", host: equipo), transport: tipo)
    }

    /// «Enviar a…» necesita dos servidores: uno al lado del terminal (el banco pulsa «Conectar ya») y, cuando ha
    /// entrado, se oculta (sigue conectado, sin filas repetidas en pantalla) y se abre otro en su pestaña.
    @MainActor private func enviarDeDemo() {
        guard let tab = open(rutaDeDemo("core-01", "192.0.2.10", .ssh)) else { return }
        alternarLateralSFTP(tab)
        Task { @MainActor [weak self] in
            var intentos = 0
            while !ExploradorSFTP.abiertos.contains(where: { !$0.local && $0.sistema != nil }), intentos < 60 {
                try? await Task.sleep(for: .milliseconds(500))
                intentos += 1
            }
            guard let self else { return }
            alternarLateralSFTP(tab)
            openSFTP(rutaDeDemo("ficheros-01", "192.0.2.30", .sftp))
        }
    }

    /// Muchas pestañas, cortas, largas y con salto: los mismos nombres que en el Mac.
    @MainActor private func pestanasDeDemo(_ cuantas: Int) {
        let nombres = ["core-01", "bastion", "pe-madrid-agregacion-02 ⟵ bastion", "olt-01", "sw-acceso-planta-3-rack-B",
                       "fw-01", "core-02 ⟵ bastion", "rr-01"]
        for i in 0..<max(0, min(cuantas, 40)) {
            open(rutaDeDemo(nombres[i % nombres.count] + (i < nombres.count ? "" : "-\(i)"), "192.0.2.\(i + 1)", .ssh))
        }
    }

    /// La salida de ejemplo (`salida.txt`), resaltada, en la última pestaña; junto a la captura deja lo que se ve
    /// (`.txt`) y lo que ha salido del resaltado (`.resaltado.txt`), como la demo del Mac.
    @MainActor private func muestraDeDemo(sufijo: String) {
        Task { @MainActor [weak self] in
            try? await Task.sleep(for: .milliseconds(1500))       // (la shell, ya arrancada: al arrancar limpia la pantalla)
            guard let self, let tab = terminals.last else { return }
            let muestra = (try? Data(contentsOf: AppPaths.home.appendingPathComponent("salida.txt"))) ?? Data()
            let salida = tab.mostrarMuestra(muestra)
            render()
            guard let base = ProcessInfo.processInfo.environment["NETDECK_SNAPSHOT"] else { return }
            // (ancho y alto de una celda: con ellos el banco arrastra con Alt sobre las columnas)
            if let vista = vistas.first {
                try? "\(vista.cellWidth) \(vista.cellHeight)".write(to: URL(fileURLWithPath: base + ".celda.txt"),
                                                               atomically: true, encoding: .utf8)
            }
            let texto = EntradaMacro(tab: tab, promptRule: nil).lines(from: 0).joined(separator: "\n")
            try? texto.write(to: URL(fileURLWithPath: base + sufijo + ".txt"), atomically: true, encoding: .utf8)
            try? Data(salida).write(to: URL(fileURLWithPath: base + sufijo + ".resaltado.txt"))
        }
    }
}
