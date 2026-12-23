import Foundation
import NetDeckCore
import WinSDK
import WinUI

/// Ajustes → Registro (`LogSettings` del Mac). // no verificado en Windows
final class PaginaRegistro: PaginaAjustes {
    private struct Grabacion: Equatable {
        var pestana: ObjectIdentifier
        var titulo: String
        var archivo: URL
    }

    override func rellenar() {
        let e = f.e, deSerie = SessionLogger.defaultDirectory.path
        let elegir = e.boton(L("Elegir carpeta…"), id: "Registro_Elegir") { [app] in
            guard let owner = GetActiveWindow(),
                  let nueva = SelectorArchivos.carpeta(titulo: L("Elegir carpeta…"), owner: owner, inicial: app.settings.urlRegistro)
            else { return }
            app.cambiarAjustes { $0.carpetaRegistros = nueva.path }
        }
        let abrir = e.boton(L("Abrir"), id: "Registro_AbrirCarpeta") { [app] in app.abrirRuta(AppPaths.ensure(app.settings.urlRegistro)) }
        let restaurar = e.boton(L("Volver a la predeterminada (~/Documents/netdeck-logs)"), id: "Registro_Restaurar") { [app] in
            app.cambiarAjustes { $0.carpetaRegistros = deSerie }
        }
        restaurar.horizontalAlignment = .left
        f.alPintar { [app] in restaurar.isEnabled = app.settings.carpetaRegistros != deSerie }
        f.apartado(L("Registro de las sesiones"), [
            interruptor(L("Grabar todas las sesiones a un archivo"), id: "Registro_Auto", \.grabarSesiones),
            f.ruta(con: [elegir, abrir]) { [app] in AppPaths.shown(app.settings.urlRegistro.path) },
            restaurar,
        ], pie: L("Texto limpio: sin colores y con los paginadores borrados, en CARPETA/AAAA-MM-DD/sesión_HH-MM-SS.log. ")
            + L("Mientras graba sale ● REC en la esquina; clic derecho en una pestaña para grabar o parar sólo esa."))

        f.apartado(L("Ahora"), lista: f.lista({ [app] in
            app.todas.compactMap { tab in
                tab.archivoRegistro.map { Grabacion(pestana: ObjectIdentifier(tab), titulo: app.titulo(tab), archivo: $0) }
            }
        }, { [weak self] in self?.filas($0) ?? [] }))

        let depuracion = e.boton(L("Abrir"), id: "Registro_AbrirDepuracion") { [app] in
            DebugLog.flush()
            app.abrirRuta(DebugLog.file)
        }
        f.apartado(L("Depuración"), [
            interruptor(L("Registro de depuración"), id: "Registro_Depuracion", \.depuracion),
            f.ruta(tamano: 10.5, con: [depuracion]) { AppPaths.shown(DebugLog.file.path) },
        ], pie: L("Qué hace la app (pestañas, saltos, MultiExec, decisiones de contraseña…), nunca contraseñas."))
    }

    private func filas(_ grabando: [Grabacion]) -> [FrameworkElement] {
        let e = f.e
        guard !grabando.isEmpty else { return [e.parrafo(L("Ninguna pestaña grabando"), apagado: true)] }
        return grabando.map { g in
            let titulo = e.parrafo("● \(g.titulo)")
            titulo.foreground = EstiloMac.pincel(e.tema.bad)
            return e.fila(titulo, e.enLinea([
                e.boton(L("Abrir"), id: "Registro_Abrir") { [app] in app.abrirRuta(g.archivo) },
                e.boton(L("Parar"), id: "Registro_Parar") { [weak self] in
                    guard let self, let tab = app.todas.first(where: { ObjectIdentifier($0) == g.pestana }) else { return }
                    app.alternarRegistro(tab)
                    pintar()
                },
            ]), nombre: g.titulo)
        }
    }
}
