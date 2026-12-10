import Foundation
import NetDeckCore
import WinUI

/// La marca «● REC» de una pestaña que se está grabando: el punto del Mac (8 px con su halo) que parpadea cada segundo,
/// el archivo en la ayuda y un menú con «Abrir el registro», «Mostrar en el Explorador» y «Parar el registro».
/// En la ventana principal va en la barra de estado (antes iba encima del texto del terminal y tapaba lo de detrás);
/// en una pestaña suelta en su propia ventana, que no tiene barra de estado, en la esquina de la vista.
final class MarcaRegistro {
    let boton = Button()
    var abrir: ((URL) -> Void)?
    var mostrar: ((URL) -> Void)?
    var parar: (() -> Void)?
    var estilo = EstiloMac(tema: nil) { didSet { vestir() } }
    private(set) var archivo: URL?
    private var punto: Grid?
    private var parpadeo: Task<Void, Never>?

    init() {
        boton.padding = Thickness(left: 8, top: 1, right: 8, bottom: 1)
        boton.minHeight = 18
        boton.cornerRadius = EstiloMac.radio(12)
        boton.visibility = .collapsed
        AutomationProperties.setAutomationId(boton, "MarcaRegistro")
        vestir()
    }

    private func vestir() {
        let contenido = StackPanel()
        contenido.orientation = .horizontal
        contenido.spacing = 5
        let punto = estilo.punto(estilo.mal.color, diametro: 8, opacidad: 1, radio: 4)
        self.punto = punto
        contenido.children.append(punto)
        contenido.children.append(EstiloMac.letra(L("REC"), tamano: 11, peso: 700, color: estilo.mal))
        boton.content = contenido
        boton.background = estilo.fondo
        boton.borderBrush = estilo.mal
        boton.borderThickness = Thickness(left: 2, top: 2, right: 2, bottom: 2)
    }

    /// Enseña la marca si `archivo` no es nil (y su menú para ese archivo); la quita si es nil.
    func marcar(_ archivo: URL?) {
        guard archivo != self.archivo else { return }
        self.archivo = archivo
        boton.visibility = archivo == nil ? .collapsed : .visible
        parpadear(archivo != nil)
        guard let archivo else { boton.flyout = nil; return }
        ToolTipService.setToolTip(boton, L("Grabando en \(AppPaths.tilde(archivo.path))"))
        AutomationProperties.setName(boton, L("Grabando en \(AppPaths.tilde(archivo.path))"))
        let opciones = MenuFlyout()
        let acciones: [(String, () -> Void)] = [
            (L("Abrir el registro"), { [weak self] in self?.abrir?(archivo) }),
            (L("Mostrar en el Explorador"), { [weak self] in self?.mostrar?(archivo) }),
            (L("Parar el registro"), { [weak self] in self?.parar?() }),
        ]
        for (titulo, accion) in acciones {
            let opcion = MenuFlyoutItem()
            opcion.text = titulo
            opcion.click.addHandler { _, _ in accion() }
            opciones.items.append(opcion)
        }
        boton.flyout = opciones
    }

    /// El ● como el del Mac (`TimelineView` de 1 s): entero en los segundos pares y al 35 % en los impares.
    private func parpadear(_ encendido: Bool) {
        parpadeo?.cancel()
        parpadeo = nil
        punto?.opacity = 1
        guard encendido else { return }
        parpadeo = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 1_000_000_000)
                guard let self, !Task.isCancelled else { return }
                _ = try? self.boton.dispatcherQueue?.tryEnqueue { [weak self] in
                    guard let self, self.archivo != nil else { return }
                    self.punto?.opacity = Int(Date().timeIntervalSince1970) % 2 == 0 ? 1 : 0.35
                }
            }
        }
    }
}
