import AppKit
import NetDeckCore
import UniformTypeIdentifiers

/// Lo que esta app pone para sus exploradores (`RemoteBrowser`, del núcleo): la orden de ssh, sus avisos y su editor.
extension AppModel: RemoteBrowserHost {
    var sessionAutoPassword: Bool { settings.sessionAutoPassword }
    var credentialsRenaming: Bool { core.credentials.renaming }
    func credentialsChanged() { core.credentials.refresh() }

    func sftpLaunch(_ route: ConnectionRoute) throws -> SFTPLaunch? {
        // (desarrollo y capturas: NETDECK_SFTP_SERVER habla SFTP directamente, sin ssh ni red)
        let dev = ProcessInfo.processInfo.environment["NETDECK_SNAPSHOT"] != nil
            ? ProcessInfo.processInfo.environment["NETDECK_SFTP_SERVER"] : nil
        guard let cmd = dev.map({ ($0, [String]()) })
            ?? route.sftpSubsystemCommand(sharing: AppSettings.jumpSharing, configFile: AppSettings.sshConfigFile) else { return nil }
        var env = TerminalEnvironment.prepare(ProcessInfo.processInfo.environment, forSSH: true,
                                              sendLocale: UserDefaults.standard.bool(forKey: AppSettings.sendLocaleKey))
        env[Askpass.flag] = nil
        let sid = UUID()
        env.merge(Askpass.environment(executable: Bundle.main.executablePath ?? CommandLine.arguments[0],
                                      configPath: settings.sshConfigURL.path, session: sid,
                                      manual: !settings.sessionAutoPassword, profile: route.sessionName, route: route)) { $1 }
        return SFTPLaunch(executable: cmd.0, arguments: cmd.1, environment: env, askpass: sid)
    }

    func ask(_ q: RemoteQuestion, from browser: RemoteBrowser) async -> (button: Int, text: String) {
        let r = await ThemedAlert.run(q.title, message: q.message, buttons: q.buttons, destructive: q.destructive,
                                      field: q.field.map { ($0.placeholder, $0.value, false) })
        return (r.button, r.text)
    }

    func openInEditor(_ file: URL, failed: @escaping @MainActor @Sendable (String) -> Void) {
        let editor = NSWorkspace.shared.urlForApplication(toOpen: UTType.plainText)
            ?? URL(fileURLWithPath: "/System/Applications/TextEdit.app")
        NSWorkspace.shared.open([file], withApplicationAt: editor, configuration: NSWorkspace.OpenConfiguration()) { _, error in
            guard let why = error?.localizedDescription else { return }
            Task { @MainActor in failed(why) }
        }
    }
}

extension RemoteBrowser {
    var model: AppModel? { host as? AppModel }

    convenience init(route: ConnectionRoute, model: AppModel) { self.init(route: route, host: model) }
    convenience init(localStart start: String?, model: AppModel) { self.init(localStart: start, host: model) }
}
