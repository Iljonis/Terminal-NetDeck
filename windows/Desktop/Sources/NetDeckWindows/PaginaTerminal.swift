import NetDeckCore
import WinUI

/// Ajustes → Terminal (`TerminalSettings` y `ScreenFilterSection` del Mac). // no verificado en Windows
final class PaginaTerminal: PaginaAjustes {
    override func rellenar() {
        historial()
        raton()
        filtro()
        pegar()
    }

    private func historial() {
        let lineas = f.desplegable(L("Líneas guardadas por pestaña"), id: "Ajustes_Historial", { [app] in
            let ahora = app.settings.scrollback, todas = TerminalHistory.options
            return ((todas.contains(ahora) ? [] : [ahora]) + todas).map { ($0, TerminalHistory.label($0)) }
        }, enlace(\.scrollback))
        f.apartado(L("Historial"), [
            f.e.fila(L("Líneas guardadas por pestaña"), lineas),
            f.nota(L("Las que puedes volver a ver subiendo con la rueda o la barra. Se aplica también a las pestañas abiertas: si bajas el número, se pierden las más antiguas que no quepan.")),
            f.nota(f.e.aviso) { [app] in
                let lineas = app.settings.scrollback
                return TerminalHistory.mayBeSlow(lineas) ? "⚠ " + TerminalHistory.warning(lineas) : nil
            },
        ])
    }

    private func raton() {
        let e = f.e
        let separadores = f.campo(enlace(\.separadores), L("sólo los espacios"), id: "Ajustes_Separadores")
        separadores.fontFamily = EstiloMac.fuenteMono
        let deSerie = e.botonSuelto(Glifo.deshacer, L("Volver a los de serie"), id: "Ajustes_SeparadoresDeSerie") { [app] in
            app.cambiarAjustes { $0.separadores = WordSelection.defaultSeparators }
        }
        f.alPintar { [app] in
            deSerie.visibility = app.settings.separadores == WordSelection.defaultSeparators ? .collapsed : .visible
        }
        f.apartado(L("Ratón"), [
            interruptor(L("Copiar al seleccionar"), id: "Ajustes_CopiarSeleccion", \.copiarAlSeleccionar),
            interruptor(L("Pegar con clic derecho"), id: "Ajustes_PegarClicDerecho", \.pegarClicDerecho),
            f.nota(L("Como en PuTTY o SecureCRT. El clic derecho pega igual que Ctrl+Mayús+V.")),
            e.fila(L("Separadores de palabra"), campo: separadores, detras: [deSerie]),
            f.nota(L("Un doble clic elige hasta un espacio o uno de estos signos. Con los de serie, una IP, una interfaz, una MAC o una ruta salen enteras; añade el punto o la barra si las quieres por partes.")),
            f.nota(L("Selección rectangular: mantén Alt y arrastra para elegir sólo unas columnas (p. ej. las IP de un «show ip interface brief»); Ctrl+C la copia.")),
        ])
    }

    private func filtro() {
        let e = f.e
        let cual = f.desplegable(L("Filtro"), id: "Ajustes_Filtro", { [weak self] in
            let suyo = self?.tema.screenFilter ?? .none
            return [(ScreenFilter.automatic, L("Automático: el del tema (\(suyo.name))"))] + ScreenFilter.allCases.map { ($0.rawValue, $0.name) }
        }, enlace(\.filtro))
        let intensidad = f.deslizador(L("Intensidad"), ScreenFilter.intensityRange, paso: 0.05, id: "Ajustes_Intensidad", enlace(\.intensidad)) {
            L("\(String(Int(($0 * 100).rounded()))) %")
        }
        f.alPintar { [app] in
            cual.isEnabled = app.settings.filtroActivo
            intensidad.control.isEnabled = app.settings.filtroActivo
        }
        f.apartado(L("Filtro de pantalla"), [
            interruptor(L("Filtro encima del terminal (Ctrl+Alt+F)"), id: "Ajustes_FiltroActivo", \.filtroActivo),
            e.fila(L("Filtro"), cual),
            intensidad.fila,
            f.nota { [app] in app.contrasteActivo ? L("Ahora apagado por el contraste alto de Windows") : nil },
            f.nota(L("Líneas de barrido, rejilla de píxeles o resplandor encima del texto, como en una pantalla antigua. «Automático» usa el del tema. Es un dibujo fijo: no gasta mientras sale texto y no toca el ratón ni la selección.")),
        ])
    }

    private func pegar() {
        let lineas = f.desplegable(L("Si tiene más de"), id: "Ajustes_UmbralPegado", { [app] in
            let ahora = app.settings.umbralPegado, todas = PasteReview.thresholds
            return ((todas.contains(ahora) ? [] : [ahora]) + todas).map { ($0, $0 == 1 ? L("1 línea") : L("\(String($0)) líneas")) }
        }, enlace(\.umbralPegado))
        f.alPintar { [app] in lineas.isEnabled = app.settings.revisarPegado }
        f.apartado(L("Pegar"), [
            interruptor(L("Revisar antes de pegar"), id: "Ajustes_RevisarPegado", \.revisarPegado),
            f.e.fila(L("Si tiene más de"), lineas),
            f.nota(L("Con Ctrl+Mayús+V, «Pegar» o el clic derecho, sale una ventana con el texto si pasa de ese número de líneas o lleva órdenes peligrosas (reload, clear ip bgp…). Sólo pregunta: al aceptar se pega entero y de golpe. Apagado, nunca sale, ni con órdenes peligrosas.")),
        ])
    }
}
