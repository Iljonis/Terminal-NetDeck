import Foundation
import NetDeckCore
import WinUI

/// Ajustes → General (`GeneralSettings` del Mac). // no verificado en Windows
final class PaginaGeneral: PaginaAjustes {
    override func rellenar() {
        let e = f.e
        f.apartado(L("Barra superior"), ToolbarLayout.catalog.map { boton in
            e.fila(boton.title, f.interruptor(Enlace(
                leer: { [app] in app.settings.barra.isVisible(boton) },
                escribir: { [app] si in app.cambiarAjustes { $0.barra.setVisible(boton, si) } })), id: "Barra_\(boton.rawValue)")
        }, pie: L("El botón «+», Ajustes y los controles de acciones activas siempre permanecen visibles."))

        let idioma = f.segmentos(Idioma.allCases.map { ($0, $0.nombre) }, id: "Ajustes_Idioma", Enlace(
            leer: { Idioma.actual },
            escribir: { [app] elegido in
                Idioma.actual = elegido
                AppDefaults.shared.set(elegido.rawValue, forKey: Idioma.clave)
                AppDefaults.shared.synchronize()
                app.ajustes.refrescar()
            }))
        f.apartado(L("Idioma"), [
            e.fila(L("Idioma de la interfaz"), idioma),
            f.nota(L("El idioma se aplica del todo al volver a abrir la app.")),
        ])
        sesiones()
        f.apartado(L("Actualizaciones"), [
            interruptor(L("Buscar versiones nuevas automáticamente (una vez al día)"), id: "Ajustes_BuscarActualizaciones", \.buscarActualizaciones),
            e.fila(f.nota(L("Versión \(UpdateChecker.currentVersion)")),
                   e.boton(L("Buscar ahora"), id: "Ajustes_Actualizaciones") { [app] in app.checkUpdates() }, nombre: L("Buscar ahora")),
        ])
        f.apartado(L("Conexiones"), [
            interruptor(L("Enviar el idioma de Windows a los servidores (LANG, LC_*)"), id: "Ajustes_EnviarIdioma", \.enviarIdioma),
            f.nota(L("Desactivado, los servidores usan su propio idioma y no salen avisos como «setlocale: LC_CTYPE». Se aplica a las conexiones nuevas.")),
        ])
        f.apartado(L("Ventana"), [
            interruptor(L("Mostrar la lista de sesiones"), id: "Ajustes_ListaSesiones", \.listaSesiones),
            interruptor(L("Efecto CRT en la portada (rejilla y líneas de barrido)"), id: "Ajustes_EfectoCRT", \.efectoCRT),
        ])
    }

    private func sesiones() {
        let e = f.e
        // (siempre el ~/.ssh/config: elegir otro, como en el Mac, no está en Windows → docs/agentes/paridad.md)
        f.apartado(L("Sesiones"), [
            f.ruta("ssh_config", con: [
                e.boton(L("Mostrar en el Explorador"), id: "Ajustes_MostrarSesiones") { [app] in app.mostrarArchivoSesiones() },
                e.boton(L("Recargar"), id: "Ajustes_RecargarSesiones") { [weak self] in
                    self?.app.recargarSesiones()
                    self?.pintar()
                },
            ]) { [app] in app.rutaSesiones },
            f.nota { [app] in L("\(app.sessions.profiles.count) sesiones · anotaciones: # @grupo, # @clave, # @clave-grupo, # @desc, # @telnet") },
        ])
        let inicio = f.desplegable(L("Sesión de inicio"), id: "Ajustes_SesionInicio", { [app] in
            let suya = app.settings.sesionInicio, todas = app.sessions.profiles
            let falta = suya.isEmpty || todas.contains { $0.name == suya } ? [] : [(suya, L("\(suya) (ya no existe)"))]
            return [("", L("(ninguna)"))] + falta + todas.map { ($0.name, $0.displayName) }
        }, enlace(\.sesionInicio))
        f.apartado(L("Al arrancar"), [
            e.fila(L("Sesión de inicio"), inicio),
            interruptor(L("Abrir una terminal local al arrancar si no hay otras pestañas"), id: "Ajustes_TerminalLocalInicio", \.terminalLocalInicio),
            f.nota(L("La sesión de inicio también se marca con clic derecho en la lista y se abre con Ctrl+Alt+K; la terminal local, con Ctrl+Mayús+T.")),
        ])
    }
}
