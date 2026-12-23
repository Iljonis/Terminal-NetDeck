import NetDeckCore
import WinSDK
import WinUI

/// La barra de menús del Mac (Archivo, Edición, Visualización…), dentro de la ventana, que en Windows no hay otra arriba
/// de la pantalla. Con un menú abierto, pasar por otro título (o ← y →) abre ése, como en cualquier barra de menús.
/// // no verificado en Windows
final class BarraMenus {
    typealias Menu = (titulo: String, id: String, entradas: () -> [MenuTema.Entrada])

    let view = StackPanel()
    /// Cuando se cierran todos: el teclado vuelve al terminal.
    var alCerrar: (() -> Void)?
    private var titulos: [(boton: Button, menu: Flyout)] = []
    private var abierto: Int?
    /// El último que se ha cerrado: pulsar su título otra vez lo deja cerrado, no lo vuelve a abrir.
    private var cerrado: (indice: Int, cuando: UInt64)?

    init() {
        view.orientation = .horizontal
        view.verticalAlignment = .center
    }

    func preparar(_ estilo: EstiloMac, _ menus: [Menu]) {
        abierto = nil
        titulos = []
        view.children.clear()
        for (i, menu) in menus.enumerated() {
            let boton = Button()
            // (el primero, con el nombre de la app en negrita, como el del Mac)
            let texto = EstiloMac.letra(menu.titulo, tamano: 12, peso: i == 0 ? 700 : 400, color: estilo.texto)
            boton.content = texto
            estilo.plano(boton)
            boton.height = 24
            boton.minHeight = 0
            boton.padding = Thickness(left: 9, top: 0, right: 9, bottom: 0)
            AutomationProperties.setName(boton, menu.titulo)
            AutomationProperties.setAutomationId(boton, menu.id)
            AutomationProperties.setAutomationControlType(boton, .menuItem)
            let flyout = MenuTema.alAbrir(ancho: 260, alLado: { [weak self] in self?.abrir(i + $0) }, menu.entradas)
            flyout.overlayInputPassThroughElement = view            // (los títulos siguen notando el ratón)
            func pintar(_ si: Bool) {
                boton.background = si ? estilo.acento(alfa: 0.14) : estilo.transparente
                texto.foreground = si ? estilo.acento : estilo.texto
            }
            flyout.opening.addHandler { _, _ in pintar(true) }
            flyout.closed.addHandler { [weak self] _, _ in
                pintar(false)
                guard let self, abierto == i else { return }        // (si se ha pasado a otro, sigue abierta la barra)
                abierto = nil
                cerrado = (i, GetTickCount64())
                alCerrar?()
            }
            boton.click.addHandler { [weak self] _, _ in
                guard let self, cerrado.map({ $0.indice == i && GetTickCount64() - $0.cuando < 250 }) != true else { return }
                abrir(i)
            }
            boton.pointerEntered.addHandler { [weak self] _, _ in
                if let self, let abierto, abierto != i { abrir(i) }
            }
            view.children.append(boton)
            titulos.append((boton, flyout))
        }
    }

    /// El de la posición `i`; pasado el último, el primero.
    func abrir(_ i: Int) {
        guard !titulos.isEmpty else { return }
        let n = (i + titulos.count) % titulos.count
        abierto = n
        try? titulos[n].menu.showAt(titulos[n].boton)
    }
}
