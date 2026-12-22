import Foundation
import NetDeckCore
import struct UWP.FontWeight
import WinUI

/// Rellenar los huecos de un botón ({{interfaz}}, {{peer=192.0.2.1}}), como `ButtonFillSheet` del Mac: la orden tal como
/// quedará, un campo por hueco con lo que propone `ButtonHoles` (lo copiado, lo de la pantalla, lo usado otras veces) y
/// «Cancelar» / «Enviar». Esc o «Cancelar»: no se envía nada.
final class PanelHuecos {
    let view = ScrollViewer()
    var onEnviar: ((CommandButton, [String: String]) -> Void)?
    var onCancelar: (() -> Void)?

    private let form = StackPanel()
    private let titulo = TextBlock()
    private let vista = TextBlock()
    private let campos = StackPanel()
    private let enviar = Button()
    private let cancelar = Button()
    private var boton: CommandButton?
    private var cajas: [(nombre: String, defecto: String, caja: TextBox)] = []

    init() {
        form.spacing = 14
        form.margin = Thickness(left: 20, top: 14, right: 20, bottom: 16)
        form.width = 520
        titulo.fontSize = 15
        titulo.fontWeight = FontWeight(weight: 700)
        titulo.margin = Thickness(left: 0, top: 0, right: 28, bottom: 0)   // (sitio para la ✕ de la tarjeta)
        vista.fontFamily = EstiloMac.fuenteMono
        vista.fontSize = 13
        vista.textWrapping = .wrap
        vista.isTextSelectionEnabled = true
        campos.spacing = 8
        cancelar.click.addHandler { [weak self] _, _ in self?.onCancelar?() }
        enviar.click.addHandler { [weak self] _, _ in self?.mandar() }
        AutomationProperties.setAutomationId(enviar, "Huecos_Enviar")
        AutomationProperties.setAutomationId(cancelar, "Huecos_Cancelar")
        for b in [cancelar, enviar] {
            b.minWidth = 92
            b.minHeight = 28
            b.cornerRadius = EstiloMac.radio(6)
        }
        let acciones = StackPanel()
        acciones.orientation = .horizontal
        acciones.spacing = 8
        acciones.horizontalAlignment = .right
        acciones.children.append(cancelar)
        acciones.children.append(enviar)
        for v in [titulo as FrameworkElement, vista, campos, acciones] { form.children.append(v) }
        view.content = form
        view.verticalScrollBarVisibility = .auto
        view.visibility = .collapsed
    }

    /// `sugerencias`: lo que se propone para un hueco (por su nombre). Cada campo empieza con el valor por defecto del
    /// hueco o, si no tiene, con la primera sugerencia.
    func show(_ boton: CommandButton, multiExec: Bool, sugerencias: (String) -> [String]) {
        let e = EstiloMac.actual
        self.boton = boton
        titulo.text = boton.name
        titulo.foreground = e.texto
        vista.foreground = EstiloMac.pincel(e.tema.accent2)
        campos.children.clear()
        cajas = []
        for hueco in boton.holes {
            let propuestas = sugerencias(hueco.name)
            let fila = Grid()
            fila.columnSpacing = 8
            for (ancho, tipo) in [(110.0, GridUnitType.pixel), (1, .star), (1, .auto)] {
                let c = ColumnDefinition()
                c.width = GridLength(value: ancho, gridUnitType: tipo)
                fila.columnDefinitions.append(c)
            }
            let etiqueta = EstiloMac.letra(hueco.name, tamano: 13, color: e.texto)
            etiqueta.horizontalAlignment = .right
            let caja = TextBox()
            caja.placeholderText = hueco.value
            caja.text = hueco.value.isEmpty ? (propuestas.first ?? "") : hueco.value
            AutomationProperties.setName(caja, hueco.name)
            caja.textChanged.addHandler { [weak self] _, _ in self?.pintarVista() }
            caja.keyDown.addHandler { [weak self] _, args in
                guard let args, args.key == .enter else { return }
                args.handled = true
                self?.mandar()
            }
            let lista = Button()       // (con su menú: este WinUI no trae DropDownButton)
            lista.content = EstiloMac.icono(Glifo.lista, tamano: 12, color: e.texto)
            ToolTipService.setToolTip(lista, L("Sugerencias"))
            AutomationProperties.setName(lista, L("Sugerencias"))
            let menu = MenuFlyout()
            for p in propuestas {
                let item = MenuFlyoutItem()
                item.text = p
                item.click.addHandler { [weak caja] _, _ in caja?.text = p }
                menu.items.append(item)
            }
            lista.flyout = menu
            lista.isEnabled = !propuestas.isEmpty
            Grid.setColumn(etiqueta, 0)
            Grid.setColumn(caja, 1)
            Grid.setColumn(lista, 2)
            for v in [etiqueta as FrameworkElement, caja, lista] { fila.children.append(v) }
            campos.children.append(fila)
            cajas.append((hueco.name, hueco.value, caja))
        }
        e.rotular(cancelar, L("Cancelar"))
        e.rotular(enviar, multiExec ? L("Enviar a todas (MultiExec)") : L("Enviar"), papel: .principal)
        for b in [cancelar, enviar] { b.minWidth = 92; b.minHeight = 28 }
        pintarVista()
        if let primera = cajas.first?.caja { _ = try? primera.focus(.programmatic) }
    }

    private func valores() -> [String: String] {
        var v: [String: String] = [:]
        for c in cajas {
            let t = c.caja.text.trimmingCharacters(in: .whitespaces)
            v[c.nombre] = t.isEmpty ? c.defecto : t
        }
        return v
    }

    private func pintarVista() { vista.text = boton?.filled(valores()) ?? "" }

    private func mandar() {
        guard let boton else { return }
        let v = valores()
        for c in cajas { ButtonHoles.remember(c.nombre, v[c.nombre] ?? "") }
        onEnviar?(boton, v)
    }
}
