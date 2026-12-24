#if os(Windows)
import WinSDK
#endif
import Foundation

/// El ssh que ha llamado al askpass. Al cancelar se cierra: para él cancelar es una contraseña vacía, y se la mandaría al
/// equipo hasta tres veces por método (cada una, un intento fallido de tu cuenta).
struct CallingSSH {
    #if os(Windows)
    /// Con lo que acaba el ssh cerrado aquí: lo de una señal. `ConPTYProcess.exitCode` no lo enseña, como en el Mac.
    static let exitCode: Int32 = 143
    private let handle: HANDLE?

    /// Al empezar: mientras se tenga abierto su HANDLE, Windows no le da su PID a otro proceso (otra conexión).
    init(pid: pid_t = _windowsGetppid()) {
        let access: DWORD = 0x1001           // PROCESS_QUERY_LIMITED_INFORMATION | PROCESS_TERMINATE
        handle = pid > 0 ? OpenProcess(access, false, DWORD(pid)) : nil
    }

    // no verificado en Windows (sólo se compila allí).
    private func close() -> Bool {
        guard let handle else { return false }
        var path = [WCHAR](repeating: 0, count: 1024)
        var size = DWORD(path.count)
        guard QueryFullProcessImageNameW(handle, 0, &path, &size),
              String(decoding: path.prefix(Int(size)), as: UTF16.self).lowercased().hasSuffix("\\ssh.exe") else { return false }
        return TerminateProcess(handle, UINT(Self.exitCode))
    }
    #else
    private let pid: () -> pid_t

    /// (se mira al cerrar: si su ssh ya no está, el padre es launchd)
    init(pid: @autoclosure @escaping () -> pid_t = getppid()) { self.pid = pid }

    private func close() -> Bool {
        let pid = pid()
        var path = [UInt8](repeating: 0, count: 4096)
        let size = proc_pidpath(pid, &path, UInt32(path.count))
        guard size > 0, String(bytes: path.prefix(Int(size)), encoding: .utf8)?.hasSuffix("/ssh") == true else { return false }
        return kill(pid, SIGTERM) == 0
    }
    #endif

    /// false: no lo ha llamado un ssh (alguien lo lanza a mano) o ya no está.
    @discardableResult
    func hangUp() -> Bool {
        DebugLog.log("askpass", "cancelada: se cierra su ssh")
        DebugLog.flush()                     // (al cerrarse ssh, el askpass puede acabar antes de escribirlo)
        let closed = close()
        if !closed { DebugLog.log("askpass", "no se ha cerrado: no es un ssh o ya no está") }
        return closed
    }
}
