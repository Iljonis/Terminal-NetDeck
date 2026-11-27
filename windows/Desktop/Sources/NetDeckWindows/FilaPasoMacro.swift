import Foundation
import NetDeckCore
import WinUI

/// Una fila del editor de macros (`PanelMacros`), como `stepRow` del Mac: número, tipo, orden o regex, «máx.»/«dura»
/// N s y ↑ ↓ −. Cada cambio va al borrador por `cambiar` con el id del paso (`estructura`: hay que volver a pintar las
/// filas). // no verificado en Windows
final class FilaPasoMacro {
    typealias Cambio = (_ id: UUID, _ estructura: Bool, _ cambio: (inout Macro, Int) -> Void) -> Void

    let id: UUID
    let borde = Border()
    private var kind: MacroStep.Kind
    private let texto = TextBox()
    private let segundos = StackPanel()
    private let etiqueta: TextBlock
    private let valor = TextBox()
    private let cambiar: Cambio

    init(_ i: Int, _ paso: MacroStep, de total: Int, _ e: EstiloMac, cambiar: @escaping Cambio) {
        id = paso.id
        kind = paso.kind
        self.cambiar = cambiar
        etiqueta = EstiloMac.letra("", tamano: 10, color: e.apagado)
        let g = Grid()
        for (ancho, unidad) in [(26.0, GridUnitType.pixel), (1, .auto), (1, .star), (1, .auto), (1, .auto)] {
            let c = ColumnDefinition()
            c.width = GridLength(value: ancho, gridUnitType: unidad)
            g.columnDefinitions.append(c)
        }
        let numero = EstiloMac.letra("\(i + 1)", tamano: 10, peso: 700, color: e.apagado)
        numero.horizontalAlignment = .right
        numero.margin = Thickness(left: 0, top: 0, right: 8, bottom: 8)
        let controles = [numero as FrameworkElement, tipo(i), campoTexto(i, paso), campoSegundos(i, paso, e), mover(i, total, e)]
        for (columna, control) in controles.enumerated() {
            control.verticalAlignment = .bottom
            Grid.setColumn(control, Int32(columna))
            g.children.append(control)
        }
        borde.child = g
        borde.cornerRadius = EstiloMac.radio(6)
        borde.padding = Thickness(left: 6, top: 3, right: 6, bottom: 3)
        ajustar()
    }

    /// El fondo: rojo si el paso no vale, como en el Mac.
    func marcar(malo: Bool, _ e: EstiloMac) {
        borde.background = EstiloMac.pincel(malo ? e.tema.bad : e.tema.panel, alfa: 0.25)
    }

    /// Otro tipo: el paso nuevo de ese tipo, con el mismo id y, si lo usa, el mismo texto.
    private func tipo(_ i: Int) -> ComboBox {
        let c = ComboBox()
        for k in MacroStep.Kind.allCases { c.items.append(k.title) }
        c.selectedIndex = Int32(MacroStep.Kind.allCases.firstIndex(of: kind) ?? 0)
        c.minWidth = 150
        if i == 0 { c.header = L("Tipo") }                   // (como la cabecera de una tabla)
        AutomationProperties.setName(c, L("Tipo"))
        AutomationProperties.setAutomationId(c, "Macros_Paso\(i + 1)_Tipo")
        c.selectionChanged.addHandler { [weak self] origen, _ in
            guard let self, let c = origen as? ComboBox, MacroStep.Kind.allCases.indices.contains(Int(c.selectedIndex)) else { return }
            let k = MacroStep.Kind.allCases[Int(c.selectedIndex)]
            guard k != self.kind else { return }
            var nuevo = MacroStep.blank(k)
            nuevo.id = self.id
            if k == .send || k == .text { nuevo.text = self.texto.text }
            self.kind = k
            self.ajustar()
            self.texto.text = nuevo.text
            self.valor.text = nuevo.secondsText
            self.cambiar(self.id, false) { m, i in m.steps[i] = nuevo }
        }
        return c
    }

    private func campoTexto(_ i: Int, _ paso: MacroStep) -> TextBox {
        texto.text = paso.text
        texto.fontFamily = FontFamily("Consolas")
        texto.margin = Thickness(left: 8, top: 0, right: 0, bottom: 0)
        AutomationProperties.setAutomationId(texto, "Macros_Paso\(i + 1)_Texto")
        texto.textChanged.addHandler { [weak self] origen, _ in
            guard let self, let campo = origen as? TextBox else { return }
            self.cambiar(self.id, false) { m, i in m.steps[i].text = campo.text }
        }
        return texto
    }

    /// (con coma o punto; lo que no es un número queda fuera de rango y el paso muestra su problema)
    private func campoSegundos(_ i: Int, _ paso: MacroStep, _ e: EstiloMac) -> StackPanel {
        valor.text = paso.secondsText
        valor.width = 56
        AutomationProperties.setAutomationId(valor, "Macros_Paso\(i + 1)_Segundos")
        valor.textChanged.addHandler { [weak self] origen, _ in
            guard let self, let campo = origen as? TextBox else { return }
            self.cambiar(self.id, false) { m, i in m.steps[i].seconds = MacroStep.parseSeconds(campo.text) ?? -1 }
        }
        segundos.orientation = .horizontal
        segundos.spacing = 4
        segundos.margin = Thickness(left: 8, top: 0, right: 0, bottom: 0)
        segundos.children.append(etiqueta)
        segundos.children.append(valor)
        segundos.children.append(EstiloMac.letra("s", tamano: 10, color: e.apagado))
        return segundos
    }

    private func mover(_ i: Int, _ total: Int, _ e: EstiloMac) -> StackPanel {
        let p = StackPanel()
        p.orientation = .horizontal
        p.spacing = 4
        p.margin = Thickness(left: 8, top: 0, right: 0, bottom: 0)
        let subir = e.botonIcono(Glifo.flechaArriba, ayuda: L("Subir"), id: "Macros_Paso\(i + 1)_Subir") { [weak self] in
            guard let self else { return }
            self.cambiar(self.id, true) { m, i in m.moveStep(i, by: -1) }
        }
        let bajar = e.botonIcono(Glifo.flechaAbajo, ayuda: L("Bajar"), id: "Macros_Paso\(i + 1)_Bajar") { [weak self] in
            guard let self else { return }
            self.cambiar(self.id, true) { m, i in m.moveStep(i, by: 1) }
        }
        let quitar = e.botonIcono(Glifo.quitar, ayuda: L("Quitar"), id: "Macros_Paso\(i + 1)_Quitar") { [weak self] in
            guard let self else { return }
            self.cambiar(self.id, true) { m, i in m.steps.remove(at: i) }
        }
        subir.isEnabled = i > 0
        bajar.isEnabled = i < total - 1
        for b in [subir, bajar, quitar] { p.children.append(b) }
        return p
    }

    /// Qué campos lleva cada tipo: texto en enviar y esperar texto; segundos en todos menos enviar.
    private func ajustar() {
        texto.visibility = kind == .send || kind == .text ? .visible : .collapsed
        texto.placeholderText = kind == .send ? L("orden, p. ej. show ip interface brief") : L("regex, p. ej. ^\\[OK\\]")
        segundos.visibility = kind == .send ? .collapsed : .visible
        etiqueta.text = kind == .pause ? L("dura") : L("máx.")
    }
}
