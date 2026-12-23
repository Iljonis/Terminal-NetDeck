import Foundation
import NetDeckCore
import WinUI

extension AjustesTerminal {
    /// (si el registro no se ha podido leer, no se dice que falte ninguna)
    static func instalada(_ familia: String) -> Bool {
        !Arranque.fuentesInstaladas.readSystem || Arranque.fuentesInstaladas.contains(familia)
    }

    /// La letra del terminal con ese tema: la elegida o, en «Automática», la suya; si no está, la que pone `VistaTerminal`.
    func fuenteTerminal(_ tema: Theme) -> String {
        tema.terminalFamily(fuente, isInstalled: Self.instalada).used ?? "Cascadia Mono"
    }
}

/// Ajustes → Fuentes (`FontSettings` del Mac), sin «Trazo fino» ni «Instalar», que son de allí. // no verificado en Windows
@MainActor
final class PaginaFuentes: PaginaAjustes {
    /// Lo que marca un deslizador mientras se arrastra: cada paso rehace la letra de todas las pestañas (y su tamaño en el
    /// equipo), así que se aplica una vez, al parar.
    private var tamano: Double?
    private var interlineado: Double?
    private var espera: Task<Void, Never>?

    override func rellenar() {
        let e = f.e, t = tema, familias = AjustesTerminal.fuentes
        let muestra = TextBlock(), caja = Border()
        muestra.text = L("core-01(config)# interface xe-0/0/1\nadmin@core-01> show bgp summary | match Estab")
        muestra.foreground = EstiloMac.pincel(t.solid.text)
        muestra.textWrapping = .wrap
        caja.child = muestra
        caja.background = EstiloMac.pincel(t.solid.background)
        caja.padding = Thickness(left: 10, top: 10, right: 10, bottom: 10)
        f.alPintar { [weak self] in
            guard let self else { return }
            muestra.fontFamily = Arranque.familia(ajustes.fuenteTerminal(t))
            muestra.fontSize = tamano ?? Double(ajustes.tamano)
        }
        let falta = f.nota { [app] in
            t.missingTerminalFont(app.settings.fuente, isInstalled: AjustesTerminal.instalada).map { "⚠ " + $0.note }
        }
        falta.fontSize = 11.5
        falta.foreground = e.texto
        let automatico = Int(TerminalFont.size(0, themeSize: t.size))
        f.apartado(L("Terminal"), [
            e.fila(L("Fuente"), f.desplegable(L("Fuente"), id: "Ajustes_Fuente", { [app] in
                t.terminalFontOptions(app.settings.fuente, families: familias, isInstalled: AjustesTerminal.instalada)
            }, enlace(\.fuente))),
            falta,
            f.deslizador(L("Tamaño"), TerminalFont.sizes, paso: 1, id: "Ajustes_Tamano", Enlace(
                leer: { [weak self] in self.map { $0.tamano ?? Double($0.ajustes.tamano) } ?? 0 },
                escribir: { [weak self] in
                    self?.tamano = $0.rounded()
                    self?.alParar()
                })) { L("\(Int($0)) pt") }.fila,
            e.fila(L("Automático: el del tema (\(automatico) pt)"), f.interruptor(Enlace(
                leer: { [weak self] in self.map { $0.tamano == nil && $0.ajustes.tamanoAuto } ?? false },
                escribir: { [weak self] si in
                    self?.aplicar()
                    self?.app.cambiarAjustes { $0.tamanoAuto = si }
                    self?.pintar()
                })), id: "Ajustes_TamanoAuto"),
            f.deslizador(L("Interlineado"), TerminalFont.lineSpacings, paso: 0.05, id: "Ajustes_Interlineado", Enlace(
                leer: { [weak self] in self.map { $0.interlineado ?? $0.ajustes.interlineado } ?? 1 },
                escribir: { [weak self] in
                    self?.interlineado = TerminalFont.lineSpacing($0)
                    self?.alParar()
                })) { String(format: "%.2f", locale: .current, $0) }.fila,
            caja,
        ])
        f.apartado(L("Interfaz"), [
            e.fila(L("Fuente"), f.desplegable(L("Fuente"), id: "Ajustes_FuenteInterfaz", { [app] in
                t.interfaceFontOptions(app.settings.fuenteInterfaz, families: familias, isInstalled: AjustesTerminal.instalada)
            }, enlace(\.fuenteInterfaz))),
        ])
        f.apartado(L("Fuentes de los temas"), Theme.fontCatalog(TemasTerminal.disponibles()).map { recomendada($0, de: t) },
                   pie: L("Si una no está instalada, Windows usa otra parecida."))
    }

    /// Una de las que recomiendan los temas, con su letra: para el terminal o para la interfaz.
    private func recomendada(_ fuente: String, de t: Theme) -> FrameworkElement {
        let e = f.e, esta = AjustesTerminal.instalada(fuente)
        let nombre = EstiloMac.letra(esta ? fuente : L("\(fuente) (no instalada)"), tamano: 13, color: e.texto)
        if esta { nombre.fontFamily = Arranque.familia(fuente) }
        var textos: [FrameworkElement] = [nombre]
        if fuente == t.fonts.first { textos.append(EstiloMac.letra(L("oficial de \(t.name)"), tamano: 11, color: e.apagado)) }
        guard esta else { return e.enLinea(textos) }
        let botones = [("Terminal", L("Terminal"), \AjustesTerminal.fuente), ("Interfaz", L("Interfaz"), \.fuenteInterfaz)].map { id, titulo, campo in
            let b = e.boton(titulo, id: "Fuentes_\(id)_\(fuente)") { [weak self] in
                self?.app.cambiarAjustes { $0[keyPath: campo] = fuente }
                self?.pintar()
            }
            f.alPintar { [app] in b.isEnabled = app.settings[keyPath: campo] != fuente }
            return b
        }
        return PiezasExplorador.enFila([(.star, [e.enLinea(textos)]), (.auto, [e.enLinea(botones)])])
    }

    /// (al soltar un `Slider` no se entera nadie: se queda él el evento del ratón. Vale el rato que lleva quieto)
    private func alParar() {
        f.pintar()
        espera?.cancel()
        espera = Task { @MainActor in
            try? await Task.sleep(nanoseconds: 350_000_000)
            if !Task.isCancelled { self.aplicar() }
        }
    }

    private func aplicar() {
        espera?.cancel()
        let (puntos, alto) = (tamano, interlineado)
        (tamano, interlineado) = (nil, nil)
        guard puntos != nil || alto != nil else { return }
        app.cambiarAjustes {
            if let puntos { ($0.tamano, $0.tamanoAuto) = (Int(puntos), false) }
            if let alto { $0.interlineado = alto }
        }
        pintar()
    }
}
