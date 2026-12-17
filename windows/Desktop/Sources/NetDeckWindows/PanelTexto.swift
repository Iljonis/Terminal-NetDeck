import Foundation
import NetDeckCore
import struct UWP.FontWeight
import WinUI

/// Avisos y confirmaciones como el `ThemedAlert` del Mac (G2 de PENDIENTE): icono y título arriba, la explicación en
/// pequeño, el texto sólo si lo hay (de una línea para renombrar, de varias para el pegado, el MultiExec o las notas
/// de una versión) y «Cancelar» y el botón de confirmar a la derecha; el de confirmar, relleno de acento o rojo si
/// lo que hace no se deshace. Sirve también de editor (MultiExec, reglas, archivos remotos) y de revisión del pegado
/// (`PasteReviewSheet` del Mac: aviso de peligrosas, nota y un segundo botón a la izquierda). // no verificado en Windows
final class PanelTexto {
    let view = ScrollViewer()
    var onConfirm: ((String) -> Void)?
    var onCancel: (() -> Void)?
    /// El segundo botón, a la izquierda («Pegado seguro…»); sólo se ve si `show` le da título.
    var onExtra: (() -> Void)?

    private let form = Grid()
    private let icon = TextBlock()
    private let title = TextBlock()
    private let hint = TextBlock()
    private let box = TextBox()
    private let confirmButton = Button()
    private let cancelButton = Button()
    private let warning = TextBlock()
    private let note = TextBlock()
    private let extraButton = Button()
    private let idPrefix: String

    init(idPrefix: String) {
        self.idPrefix = idPrefix
        form.margin = Thickness(left: 14, top: 10, right: 14, bottom: 12)
        form.horizontalAlignment = .stretch
        for _ in 0..<5 {
            let fila = RowDefinition()
            fila.height = GridLength(value: 1, gridUnitType: .auto)
            form.rowDefinitions.append(fila)
        }

        // (cabecera: icono a la izquierda; título y explicación a su derecha)
        let cabecera = Grid()
        let c0 = ColumnDefinition()
        c0.width = GridLength(value: 1, gridUnitType: .auto)
        let c1 = ColumnDefinition()
        c1.width = GridLength(value: 1, gridUnitType: .star)
        cabecera.columnDefinitions.append(c0)
        cabecera.columnDefinitions.append(c1)
        icon.fontFamily = EstiloMac.fuenteIconos
        icon.fontSize = 22
        icon.verticalAlignment = .top
        icon.margin = Thickness(left: 0, top: 2, right: 12, bottom: 0)
        let textos = StackPanel()
        textos.spacing = 4
        title.fontSize = 15
        title.fontWeight = FontWeight(weight: 700)
        title.textWrapping = .wrap
        hint.fontSize = 12
        hint.textWrapping = .wrap
        textos.children.append(title)
        textos.children.append(hint)
        Grid.setColumn(icon, Int32(0))
        Grid.setColumn(textos, Int32(1))
        cabecera.children.append(icon)
        cabecera.children.append(textos)
        cabecera.margin = Thickness(left: 0, top: 0, right: 28, bottom: 0)   // (sitio para la ✕ de la tarjeta)

        box.textWrapping = .noWrap
        box.fontFamily = FontFamily("Cascadia Mono, Consolas")
        box.fontSize = 12.5
        box.margin = Thickness(left: 0, top: 12, right: 0, bottom: 0)
        AutomationProperties.setAutomationId(box, idPrefix + "_Texto")
        box.keyDown.addHandler { [weak self] _, args in
            guard let self, let args, args.key == .enter, !self.box.acceptsReturn else { return }
            args.handled = true
            self.onConfirm?(self.box.text)
        }

        for (texto, tamano) in [(warning, 12.0), (note, 11.0)] {
            texto.fontSize = tamano
            texto.textWrapping = .wrap
            texto.margin = Thickness(left: 0, top: 8, right: 0, bottom: 0)
        }
        warning.fontWeight = FontWeight(weight: 700)
        AutomationProperties.setAutomationId(warning, idPrefix + "_Aviso")

        confirmButton.click.addHandler { [weak self] _, _ in
            guard let self else { return }
            self.onConfirm?(self.box.text)
        }
        cancelButton.click.addHandler { [weak self] _, _ in self?.onCancel?() }
        extraButton.click.addHandler { [weak self] _, _ in self?.onExtra?() }
        AutomationProperties.setAutomationId(confirmButton, idPrefix + "_Enviar")
        AutomationProperties.setAutomationId(cancelButton, idPrefix + "_Cancelar")
        AutomationProperties.setAutomationId(extraButton, idPrefix + "_Extra")
        let buttons = StackPanel()
        buttons.orientation = .horizontal
        buttons.spacing = 8
        buttons.children.append(cancelButton)
        buttons.children.append(confirmButton)
        let pie = Grid()
        pie.columnSpacing = 8
        for tipo in [GridUnitType.star, .auto] {
            let c = ColumnDefinition()
            c.width = GridLength(value: 1, gridUnitType: tipo)
            pie.columnDefinitions.append(c)
        }
        pie.margin = Thickness(left: 0, top: 16, right: 0, bottom: 0)
        extraButton.horizontalAlignment = .left
        Grid.setColumn(buttons, Int32(1))
        pie.children.append(extraButton)
        pie.children.append(buttons)

        let partes: [FrameworkElement] = [cabecera, box, warning, note, pie]
        for (fila, parte) in partes.enumerated() {
            Grid.setRow(parte, Int32(fila))
            form.children.append(parte)
        }
        view.content = form
        view.verticalScrollBarVisibility = .auto
        view.horizontalScrollBarVisibility = .disabled
        view.visibility = .collapsed
    }

    /// `editable`: el texto se puede cambiar (MultiExec, renombrar); si no, es sólo para leer (pegado, notas). Sin texto
    /// y sin poder escribir, no hay caja: es un aviso. `destructivo`: el botón de confirmar va en rojo (borrar, órdenes
    /// peligrosas). `unaLinea`: caja de una línea donde Intro confirma (renombrar). `aviso` y `nota`: bajo el texto (en
    /// el color de aviso y apagada). `extra`: el título del segundo botón, a la izquierda.
    func show(title: String, hint: String, text: String, editable: Bool, confirmTitle: String? = nil,
              destructivo: Bool = false, unaLinea: Bool = false, icono: String? = nil, aviso: String? = nil,
              nota: String? = nil, extra: String? = nil) {
        let e = EstiloMac.actual
        self.title.text = title
        self.title.foreground = e.texto
        self.hint.text = hint
        self.hint.foreground = e.apagado
        self.hint.visibility = hint.isEmpty ? .collapsed : .visible
        icon.text = icono ?? (destructivo ? Glifo.aviso : Glifo.terminal)
        icon.foreground = destructivo ? e.aviso : e.acento
        for (bloque, texto, color) in [(warning, aviso, e.aviso), (note, nota, e.apagado)] {
            bloque.text = texto ?? ""
            bloque.foreground = color
            bloque.visibility = texto == nil ? .collapsed : .visible
        }
        // (`acceptsReturn` ANTES del texto: sin él, WinUI corta en el primer salto de línea y el pegado sólo enseñaba
        // la primera)
        box.acceptsReturn = !unaLinea
        box.text = text
        box.isReadOnly = !editable
        box.minHeight = unaLinea ? 0 : 180
        box.maxHeight = unaLinea ? 40 : 420
        box.visibility = text.isEmpty && !editable ? .collapsed : .visible
        // (aviso: del ancho de lo que dice, entre 380 y 480; con texto de varias líneas, 720 fijos para que una línea
        // larga no ensanche la tarjeta)
        let corto = box.visibility == .collapsed || unaLinea
        form.maxWidth = corto ? 480 : 720
        form.minWidth = 380
        form.width = corto ? Double.nan : 720

        e.rotular(cancelButton, L("Cancelar"), glifo: Glifo.cerrar)
        e.rotular(confirmButton, confirmTitle ?? L("Enviar"), glifo: destructivo ? Glifo.aviso : Glifo.hecho,
                  papel: destructivo ? .destructivo : .principal)
        e.rotular(extraButton, extra ?? "", glifo: Glifo.lista)
        extraButton.visibility = extra == nil ? .collapsed : .visible
        for b in [extraButton, cancelButton, confirmButton] {
            b.minWidth = 92
            b.minHeight = 28
        }
        // (pendiente: llevar el foco a la caja al abrir; pedirlo aquí o en la vuelta siguiente no basta, algo lo recoge
        // después; hoy hay que hacer clic en ella, como antes)
    }
}
