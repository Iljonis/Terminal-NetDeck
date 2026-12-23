import Foundation
import NetDeckCore
import WinSDK
import WinUI

/// La ventana, vista por sus exploradores (`RemoteBrowser`, núcleo): cómo se lanza ssh, dónde se pregunta y con qué se edita. Lo
/// demás (Llavero, usuarios, avisos) es lo mismo que usan las contraseñas del terminal. // no verificado en Windows
@MainActor
extension NetDeckWindows: RemoteBrowserHost {
    var transfers: TransferCenter { ColaTransferencias.compartida }
    /// (en la demo no se mira el Llavero: es el de verdad)
    var sessionAutoPassword: Bool { settings.contrasenaAutomatica && !isDemo }
    var credentialsRenaming: Bool { credenciales.renaming }
    func credentialsChanged() { credenciales.refresh() }

    func sftpLaunch(_ route: ConnectionRoute) throws -> SFTPLaunch? {
        let demo = isDemo ? ProcessInfo.processInfo.environment : [:]
        let config = isDemo ? try configDemoSSH().path : sessions.source?.path
        // (demo: el servidor de prueba y la carpeta de ejemplo, como en las capturas del Mac)
        let dePrueba = demo["NETDECK_SFTP_SERVER"].map { ($0, demo["NETDECK_SFTP_DIR"].map { ["-d", $0] } ?? []) }
        guard let orden = dePrueba ?? route.sftpSubsystemCommand(sharing: nil, configFile: config) else { return nil }
        let (entorno, sesion) = entornoSinPestana(route, config: config)
        return SFTPLaunch(executable: orden.0, arguments: orden.1, environment: entorno, askpass: sesion)
    }

    /// En la ventana en la que se ve: la de la pestaña, si está suelta.
    func ask(_ question: RemoteQuestion, from browser: RemoteBrowser) async -> (button: Int, text: String) {
        let suelta = ventanasPestana.values.first {
            guard let doble = $0.session.explorador?.explorador else { return false }
            return doble.remoto.browser === browser || doble.local.browser === browser
        }
        let r = await (suelta?.pregunta ?? .principal).run(question.title, question.message, botones: question.buttons,
                                                          destructivo: question.destructive,
                                                          campo: question.field.map { ($0.placeholder, $0.value) }, id: "SFTP_Pregunta")
        return (r.boton, r.texto)
    }

    /// Con la app que abra los .txt, sea cual sea la extensión (un .bat o un .ps1 se ejecutarían); si no hay, el Bloc de notas.
    func openInEditor(_ file: URL, failed: @escaping @MainActor @Sendable (String) -> Void) {
        let ruta = ArchivosExplorador.ruta(file)
        if Self.abrir(ruta, comoTexto: true) || Self.abrir("notepad.exe", con: "\"\(ruta)\"") { return }
        failed(L("No se puede abrir «\(file.lastPathComponent)» en un editor de texto"))
    }

    private static func abrir(_ archivo: String, con parametros: String = "", comoTexto: Bool = false) -> Bool {
        let textos = ["open", archivo, parametros, ".txt"].map { Array($0.utf16) + [0] }
        return textos[0].withUnsafeBufferPointer { verbo in
            textos[1].withUnsafeBufferPointer { archivo in
                textos[2].withUnsafeBufferPointer { parametros in
                    textos[3].withUnsafeBufferPointer { clase in
                        var info = SHELLEXECUTEINFOW()
                        info.cbSize = DWORD(MemoryLayout<SHELLEXECUTEINFOW>.size)
                        info.fMask = 0x400 | (comoTexto ? 1 : 0)          // SEE_MASK_FLAG_NO_UI | SEE_MASK_CLASSNAME
                        info.lpVerb = verbo.baseAddress
                        info.lpFile = archivo.baseAddress
                        info.lpParameters = parametros.baseAddress
                        info.lpClass = clase.baseAddress
                        info.nShow = Int32(SW_SHOWNORMAL)
                        return ShellExecuteExW(&info)
                    }
                }
            }
        }
    }

    func refreshBrowsers(showing dirs: Set<String>, of fs: any RemoteFileSystem, except: RemoteBrowser?) {
        ExploradorSFTP.refrescar(dirs, de: fs, menos: except)
    }

    /// «Panel local»: en todas las pestañas a la vez, y se recuerda.
    func alternarPanelLocal() {
        let visible = !ajustesSFTP.local.visible
        try? ajustesSFTP.setLocal(visible: visible)
        for tab in todas { tab.explorador?.explorador.mostrarLocal(visible) }
    }
}

extension NetDeckWindows {
    /// Las pestañas con explorador lateral y cómo está (`LateralSFTP`).
    var panelesSFTP: [ObjectIdentifier: SFTPPanelLayout] { MainActor.assumeIsolated { lateralSFTP.paneles } }

    func prepararLateralSFTP(_ tab: PestanaTerminal) { MainActor.assumeIsolated { lateralSFTP.mostrar(tab) } }

    func cerrarLateralSFTP(_ tab: PestanaTerminal) { MainActor.assumeIsolated { lateralSFTP.cerrar(tab) } }

    func mostrarLateralSFTP() {
        MainActor.assumeIsolated { lateralSFTP.pintarAhora() }
        actualizarIconosActivos()
    }

    /// Mostrar u ocultar el explorador SFTP al lado del terminal ssh (Ctrl+Mayús+B).
    func alternarLateralSFTP(_ tab: PestanaTerminal) {
        if selected !== tab { select(tab) }
        MainActor.assumeIsolated { lateralSFTP.alternar(tab) }
        mostrarLateralSFTP()
    }

    /// Abre el explorador SFTP (ssh con el subsistema sftp) en una pestaña, como el Mac.
    func openSFTP(_ route: ConnectionRoute) { open(route) }

    /// El explorador de una pestaña SFTP/FTP recién abierta, ya conectando.
    func prepararPestanaExplorador(_ tab: PestanaTerminal) {
        MainActor.assumeIsolated {
            let pestana = PestanaExplorador(tab.route, app: self) { [weak self, weak tab] consola in
                if let tab { self?.ponerConsola(consola, en: tab) }
            }
            // (el punto de la pestaña y el de su panel siguen a la conexión del explorador)
            pestana.explorador.remoto.alCambiarEstado = { [weak tab] in tab?.alCambiarEstado?() }
            tab.explorador = pestana
            pestana.explorador.remoto.browser.connect()
        }
    }

    func reconectarExplorador(_ tab: PestanaTerminal) {
        MainActor.assumeIsolated { tab.explorador?.explorador.remoto.browser.reconnect() }
    }
}
