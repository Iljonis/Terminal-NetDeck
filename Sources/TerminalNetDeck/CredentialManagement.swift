import NetDeckCore

/// Lo que esta app pone para cambiar el Llavero (`CredentialCenter`): sus ajustes, sus ventanas y sus conexiones.
extension AppModel: CredentialHost {
    var credentialUsers: CredentialUsers {
        get { settings.credentialUsers }
        set { settings.credentialUsers = newValue }
    }
    var defaultCredentialName: String {
        get { settings.defaultCredentialName }
        set { settings.defaultCredentialName = newValue }
    }

    var renameBlocker: RenameBlocker? {
        guard sharedEditorElsewhere == nil, sheet == nil, settingsLeave == nil else { return .editors }
        let browsers = core.allBrowsers.map(\.1)
        if transfers.active > 0 || browsers.contains(where: { $0.isFTP && $0.state == .connected }) { return .transfers }
        let entering = core.allTabs.contains {
            if let browser = $0.browser { return browser.state == .connecting }
            return $0.route.usesPasswords && !$0.loggedIn && !$0.exited
        }
        let connecting = browsers.contains { $0.state == .connecting } || tunnelRunner.states.values.contains(.starting)
        return entering || connecting ? .login : nil
    }

    func cancelPasswordContexts() { core.allTabs.forEach { $0.cancelPasswordContext() } }
    func reloadReferences() { reloadSessions(); reloadButtons() }
}
