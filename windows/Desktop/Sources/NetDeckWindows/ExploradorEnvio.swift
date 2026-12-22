import Foundation
import NetDeckCore
import WinUI

// Copiar de un explorador a otro (las flechas, el arrastre y «Enviar a…»), como `AppModel.send` del Mac. Las reglas
// (qué choca, con qué nombre va cada uno, la misma carpeta) son de `RemoteSend` (núcleo); la copia, de la cola.

/// La pregunta de los nombres repetidos: «Sustituir», «Mantener los dos», «Saltar» o «Cancelar». Sin ContentDialog,
/// como el resto de la interfaz.
/// no verificado en Windows
final class BarraConflicto {
    let view = StackPanel()
    private let texto = TextBlock()
    private var alElegir: ((ConflictChoice) -> Void)?

    /// `prefijo`: el de los identificadores de sus botones. `apilada`: en el panel estrecho no cabe en una línea.
    init(prefijo: String, apilada: Bool = false) {
        view.orientation = apilada ? .vertical : .horizontal
        view.spacing = apilada ? 4 : 8
        view.padding = Thickness(left: 10, top: 6, right: 10, bottom: 6)
        view.visibility = .collapsed
        texto.textWrapping = .wrap
        texto.maxWidth = 520
        texto.verticalAlignment = .center
        view.children.append(texto)
        let opciones: [(String, String, ConflictChoice?)] = [
            (L("Sustituir"), "Sustituir", .replace), (L("Mantener los dos"), "MantenerLosDos", .keepBoth),
            (L("Saltar"), "Saltar", .skip), (L("Cancelar"), "CancelarCopia", nil)
        ]
        for (titulo, id, eleccion) in opciones {
            let b = Button()
            b.content = titulo
            AutomationProperties.setAutomationId(b, "\(prefijo)_\(id)")
            b.click.addHandler { [weak self] _, _ in
                guard let self else { return }
                let accion = alElegir
                ocultar()
                if let eleccion { accion?(eleccion) }
            }
            view.children.append(b)
        }
    }

    func preguntar(_ pregunta: String, _ elegir: @escaping (ConflictChoice) -> Void) {
        texto.text = pregunta
        alElegir = elegir
        view.visibility = .visible
    }

    func ocultar() {
        alElegir = nil
        view.visibility = .collapsed
    }

    func aplicarEstilo() {
        let e = EstiloMac.actual
        view.background = e.panel(alfa: 0.6)
        texto.foreground = e.texto
    }
}

extension ExploradorSFTP {
    /// De `origen` a `destino`, a la carpeta `carpeta` (si no, la que tenga abierta), en memoria. Si algo ya existe
    /// allí, se pregunta una vez, en la barra de este explorador (en el que se ha hecho el gesto).
    func copiar(_ entries: [RemoteEntry], de origen: ExploradorSFTP, a destino: ExploradorSFTP, carpeta: String? = nil) {
        guard origen !== destino, !entries.isEmpty, let src = origen.sistema, let dst = destino.sistema else { return }
        let dir = carpeta ?? destino.carpeta
        if destino.local, dir == "/" {                             // («Este equipo»: las unidades, no una carpeta)
            avisar("✗ " + L("Elige una carpeta"), error: true)
            return
        }
        if RemoteSend.ontoItself(entries, into: dir, sameServer: src.isSameServer(as: dst)) {
            avisar(L("✗ Es la misma carpeta del mismo servidor: elige otra de destino"), error: true)
            return
        }
        let conocido = destino.nombres(en: dir)
        Task { [weak self, weak origen, weak destino] in
            do {
                // (soltado en una carpeta que no se ha leído: se lee ahora, para saber qué hay)
                let hay = try await RemoteSend.existing(in: dir, of: dst, known: conocido)
                self?.enqueue {
                    guard let self, let origen, let destino, origen.sistema === src, destino.sistema === dst else { return }
                    self.preguntarYCopiar(entries, de: origen, a: destino, carpeta: dir, hay: hay)
                }
            } catch {
                let motivo = error.localizedDescription
                self?.enqueue { self?.avisar("✗ \(motivo)", error: true) }
            }
        }
    }

    private func preguntarYCopiar(_ entries: [RemoteEntry], de origen: ExploradorSFTP, a destino: ExploradorSFTP,
                                  carpeta dir: String, hay: [String]) {
        guard let src = origen.sistema, let dst = destino.sistema else { return }
        // (el disco de Windows no distingue mayúsculas)
        let envio = RemoteSend(entries, existing: hay, caseInsensitive: destino.local)
        let empezar: (ConflictChoice) -> Void = { [weak self, weak origen, weak destino] eleccion in
            // (mientras se preguntaba, alguno pudo desconectarse)
            guard let self, let origen, let destino, origen.sistema === src, destino.sistema === dst else { return }
            guard let plan = envio.plan(eleccion) else {
                avisar(L("Nada que copiar: ya estaba todo en \(dir)"))
                return
            }
            origen.verTransferencias = true
            destino.verTransferencias = true
            avisar(L("Copiando de «\(origen.etiqueta)» a «\(destino.etiqueta)»…"))
            // (al acabar, bien, mal o cancelada, el destino vuelve a leer su carpeta: se ve lo copiado)
            ColaTransferencias.compartida.copiar(entries, de: src, a: dst, carpeta: dir, nombres: plan) { [weak destino] in
                destino?.refrescar()
            }
        }
        let choque = envio.clashes
        guard !choque.isEmpty else { return empezar(.replace) }
        conflictos.preguntar(L("Ya existe en \(dir): \(choque.prefix(3).joined(separator: ", "))") + " · "
            + L("Sustituir, copiar con otro nombre («nombre 2») o saltar los que ya están."), empezar)
    }

    // MARK: - «Enviar a…»

    /// Los otros exploradores conectados (SFTP o FTP), no los paneles locales.
    private var otros: [ExploradorSFTP] { Self.abiertos.filter { $0 !== self && !$0.local && $0.sistema != nil } }

    /// Las opciones de «Enviar a otro servidor», como el Mac: una por explorador, a la carpeta en la que esté.
    /// `entries` se mira al pulsar.
    func opcionesEnviar(_ entries: @escaping () -> [RemoteEntry]) -> [MenuFlyoutItem] {
        let cabecera = MenuFlyoutItem()
        cabecera.text = L("Enviar a otro servidor")
        cabecera.isEnabled = false
        var out = [cabecera]
        for otro in otros {
            out.append(PiezasExplorador.item("\(otro.etiqueta) → \(otro.carpeta)") { [weak self, weak otro] in
                guard let self, let otro else { return }
                copiar(entries(), de: self, a: otro)
            })
        }
        if out.count == 1 {
            let ninguno = MenuFlyoutItem()
            ninguno.text = L("Abre otra pestaña SFTP o FTP y conéctala")
            ninguno.isEnabled = false
            out.append(ninguno)
        }
        return out
    }

    /// Un menú que se rellena cada vez que se abre: los exploradores a los que enviar pueden haber cambiado desde que
    /// se pintó la fila o la barra.
    /// El menú que se rellena es el `sender` del evento: el objeto Swift de `menu` no lo guarda nadie (WinUI sólo guarda
    /// el suyo), así que con `[weak menu]` el evento lo encontraba vacío y el menú de la barra se quedaba con lo del
    /// primer momento («Abre otra pestaña…» aunque ya hubiera otra).
    static func menuAlAbrir(_ rellenar: @escaping (MenuFlyout) -> Void) -> MenuFlyout {
        let menu = MenuFlyout()
        rellenar(menu)
        menu.opening.addHandler { sender, _ in
            guard let menu = sender as? MenuFlyout else { return }
            menu.items.clear()
            rellenar(menu)
        }
        return menu
    }
}
