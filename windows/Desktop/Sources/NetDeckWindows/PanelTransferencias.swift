import Foundation
import NetDeckCore
import WinUI
import struct UWP.FontWeight

/// «TRANSFERENCIAS» al pie de un explorador, como el `TransferPanel` del Mac: cabecera con «Comprobar MD5» y «Quitar las
/// acabadas», y una fila por copia (icono, nombre, origen → destino, barra fina de 4 px, cómo va y cancelar). La lista
/// es la de `ColaTransferencias` (todas las pestañas); el progreso se cambia en las filas que ya hay, sin rehacerlas.
/// Sólo con controles de Microsoft.UI.Xaml básicos (nada de ProgressBar ni de Microsoft.UI.Xaml.Controls.dll: con el
/// runtime incluido, la app se cerraba al arrancar).
/// no verificado en Windows
final class PanelTransferencias {
    let view = Border()
    private let cola: ColaTransferencias
    private let lista = StackPanel()
    private let visor = ScrollViewer()
    private let titulo = TextBlock()
    private let md5 = CheckBox()
    private let quitar = Button()
    private var filas: [UUID: Fila] = [:]
    private var orden: [UUID] = []

    /// Lo que cambia en una fila con el progreso.
    private struct Fila {
        let icono: TextBlock
        let detalle: TextBlock
        let lleno: ColumnDefinition
        let vacio: ColumnDefinition
        let relleno: Border
        let cancelar: Button
        let raiz: Grid
    }

    // (Segoe Fluent Icons: dos flechas, visto bueno y parar)
    private static let glifoCopia = "\u{E8AB}"
    private static let glifoHecha = "\u{E73E}"

    init(cola: ColaTransferencias = .compartida) {
        self.cola = cola
        titulo.text = L("TRANSFERENCIAS")
        titulo.fontSize = 10
        titulo.fontWeight = FontWeight(weight: 800)
        titulo.characterSpacing = 100
        titulo.verticalAlignment = .center
        md5.content = L("Comprobar MD5")
        md5.fontSize = 10.5
        md5.minWidth = 0
        md5.verticalAlignment = .center
        ToolTipService.setToolTip(md5, L("Al acabar cada archivo se vuelve a leer del destino y su MD5 tiene que ser el de lo leído del origen; si no, no se guarda. Con destino remoto tarda más (se lee dos veces)."))
        AutomationProperties.setAutomationId(md5, "SFTP_ComprobarMD5")
        md5.checked.addHandler { [weak self] _, _ in self?.cola.verificar = true }
        md5.unchecked.addHandler { [weak self] _, _ in self?.cola.verificar = false }
        quitar.content = L("Quitar las acabadas")
        quitar.fontSize = 10.5
        quitar.fontWeight = FontWeight(weight: 600)
        quitar.minHeight = 0
        quitar.padding = Thickness(left: 6, top: 0, right: 6, bottom: 0)
        quitar.verticalAlignment = .center
        AutomationProperties.setAutomationId(quitar, "SFTP_QuitarAcabadas")
        quitar.click.addHandler { [weak self] _, _ in self?.cola.quitarAcabadas() }
        md5.margin = Thickness(left: 0, top: 0, right: 10, bottom: 0)
        let cabecera = PiezasExplorador.enFila([(.auto, [titulo]), (.star, []), (.auto, [md5]), (.auto, [quitar])])
        cabecera.height = 24
        cabecera.padding = Thickness(left: 10, top: 0, right: 10, bottom: 0)

        lista.spacing = 2
        lista.padding = Thickness(left: 8, top: 0, right: 8, bottom: 6)
        visor.content = lista
        visor.maxHeight = 130
        visor.verticalScrollBarVisibility = .auto
        visor.horizontalScrollBarVisibility = .disabled
        let pila = StackPanel()
        pila.children.append(cabecera)
        pila.children.append(visor)
        view.child = pila
        view.borderThickness = Thickness(left: 0, top: 1, right: 0, bottom: 0)
        AutomationProperties.setAutomationId(view, "SFTP_Transferencias")
        aplicarEstilo()
    }

    func aplicarEstilo() {
        let e = EstiloMac.actual
        view.background = e.barra
        view.borderBrush = e.acento2
        titulo.foreground = e.acento
        md5.foreground = e.texto
        e.plano(quitar)
        quitar.horizontalAlignment = .right
        quitar.foreground = e.acento2
        EstiloMac.conservarColores(quitar, encima: e.acento(alfa: 0.12), pulsado: e.acento(alfa: 0.2))
        pintar(estructura: true)
    }

    /// `estructura`: han entrado o salido copias (se rehace la lista); si no, sólo cambia lo de cada fila.
    func pintar(estructura: Bool) {
        md5.isChecked = cola.verificar
        let ids = cola.trabajos.map(\.id)
        if estructura || ids != orden {
            lista.children.clear()
            filas = [:]
            orden = ids
            for t in cola.trabajos {
                let f = fila(t)
                filas[t.id] = f
                lista.children.append(f.raiz)
            }
        }
        for t in cola.trabajos { if let f = filas[t.id] { actualizar(f, t) } }
    }

    private func fila(_ t: TrabajoTransferencia) -> Fila {
        let e = EstiloMac.actual
        let icono = EstiloMac.icono(Self.glifoCopia, tamano: 12)
        icono.width = 16
        icono.verticalAlignment = .center
        let nombre = PiezasExplorador.texto(t.titulo, mono: 11.5, peso: 600, color: e.texto)
        let ruta = EstiloMac.letra("\(t.desde) → \(t.hacia)", tamano: 10, color: e.apagado)
        ruta.textTrimming = .characterEllipsis
        ruta.margin = Thickness(left: 8, top: 0, right: 0, bottom: 0)
        let arriba = PiezasExplorador.enFila([(.auto, [nombre]), (.star, [ruta])])

        // (la barra del Mac, `NeonProgress`: 4 px, el fondo del panel al 70 % y lo hecho del color del estado; dos
        //  columnas proporcionales, sin medir el ancho)
        let barra = Grid()
        barra.height = 4
        barra.margin = Thickness(left: 0, top: 3, right: 0, bottom: 0)
        let lleno = ColumnDefinition(), vacio = ColumnDefinition()
        barra.columnDefinitions.append(lleno)
        barra.columnDefinitions.append(vacio)
        let pista = Border()
        pista.cornerRadius = EstiloMac.radio(2)
        pista.background = e.panel(alfa: 0.7)
        Grid.setColumnSpan(pista, 2)
        let relleno = Border()
        relleno.cornerRadius = EstiloMac.radio(2)
        barra.children.append(pista)
        barra.children.append(relleno)

        let centro = StackPanel()
        centro.children.append(arriba)
        centro.children.append(barra)
        centro.margin = Thickness(left: 10, top: 0, right: 10, bottom: 0)
        let detalle = PiezasExplorador.texto("", mono: 10.5, color: e.acento)
        detalle.width = 170
        detalle.textAlignment = .right
        detalle.textTrimming = .characterEllipsis
        detalle.verticalAlignment = .center
        let cancelar = e.botonIcono(Glifo.cerrar, ayuda: L("Cancelar"), id: "SFTP_CancelarCopia", tinte: e.mal) { t.cancelar() }
        cancelar.margin = Thickness(left: 6, top: 0, right: 0, bottom: 0)
        let raiz = PiezasExplorador.enFila([(.auto, [icono]), (.star, [centro]), (.auto, [detalle]), (.auto, [cancelar])])
        raiz.padding = Thickness(left: 0, top: 3, right: 0, bottom: 3)
        AutomationProperties.setName(raiz, t.titulo)
        return Fila(icono: icono, detalle: detalle, lleno: lleno, vacio: vacio, relleno: relleno, cancelar: cancelar, raiz: raiz)
    }

    private func actualizar(_ f: Fila, _ t: TrabajoTransferencia) {
        let e = EstiloMac.actual
        let s = t.status
        let color: SolidColorBrush
        switch s.state {
        case .queued, .running:
            color = e.acento
            f.icono.text = Self.glifoCopia
        case .done:
            color = e.bien
            f.icono.text = Self.glifoHecha
        case .failed:
            color = e.mal
            f.icono.text = Glifo.error
        case .cancelled:
            color = e.apagado
            f.icono.text = Glifo.parar
        }
        f.icono.foreground = color
        f.detalle.foreground = color
        f.detalle.text = s.detail(bytes: ArchivosExplorador.human)
        f.relleno.background = color
        let parte = min(1, max(0, s.bar))
        f.lleno.width = GridLength(value: parte, gridUnitType: .star)
        f.vacio.width = GridLength(value: 1 - parte, gridUnitType: .star)
        f.cancelar.visibility = s.finished ? .collapsed : .visible
        ToolTipService.setToolTip(f.raiz, s.state.failure)              // (el motivo entero de un fallo)
    }
}
