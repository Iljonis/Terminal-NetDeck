import Foundation
import NetDeckCore
import WinUI

/// «TRANSFERENCIAS» al pie de un explorador (`TransferPanel` del Mac): las copias de todas las pestañas, con su barra, cómo va
/// cada una y cancelar. El progreso se cambia en las filas que ya hay, sin rehacerlas. Sólo con controles de
/// Microsoft.UI.Xaml básicos (con ProgressBar, la app se cerraba al arrancar). // no verificado en Windows
@MainActor
final class PanelTransferencias {
    let view = Border()
    private let cola: TransferCenter
    private let lista = StackPanel()
    private let visor = ScrollViewer()
    private let brillo = Border()
    private let hueco = Border()
    private var md5: CheckBox?
    private var filas: [UUID: Fila] = [:]
    private var orden: [UUID] = []
    private lazy var pintor = Pintor { [weak self] in self?.pintar() }

    /// Lo que cambia en una fila con el progreso.
    private struct Fila {
        let icono: TextBlock
        let detalle: TextBlock
        let progreso = PiezasExplorador.Progreso()
        let cancelar: Button
        let raiz: Grid
    }

    init(_ cola: TransferCenter) {
        self.cola = cola
        lista.spacing = 2
        lista.padding = Thickness(left: 8, top: 0, right: 8, bottom: 6)
        visor.content = lista
        visor.maxHeight = 130
        visor.verticalScrollBarVisibility = .auto
        visor.horizontalScrollBarVisibility = .disabled
        let pila = StackPanel(), todo = Grid()
        pila.children.append(hueco)
        pila.children.append(visor)
        todo.children.append(pila)
        todo.children.append(brillo)
        view.child = todo
        view.borderThickness = Thickness(left: 0, top: 1, right: 0, bottom: 0)
        AutomationProperties.setAutomationId(view, "SFTP_Transferencias")
    }

    func aplicarEstilo() {
        let e = EstiloMac.actual
        view.background = e.barra
        view.borderBrush = EstiloMac.pincel(e.tema.accent2, alfa: 0.35)
        e.lineaNeon(brillo, color: e.acento2.color)
        hueco.child = cabecera(e)
        orden = []
        lista.children.clear()
        pintor.ya()
    }

    private func cabecera(_ e: EstiloMac) -> Grid {
        let titulo = EstiloMac.letra(L("TRANSFERENCIAS"), tamano: 10, peso: 800, color: e.acento)
        titulo.characterSpacing = e.espaciado(10)
        let nota = EstiloMac.letra(L("servidor ↔ servidor en memoria · sin pasar por el disco de este equipo"), tamano: 10, color: e.apagado)
        nota.margin = Thickness(left: 8, top: 0, right: 0, bottom: 0)
        let comprobar = e.casilla(L("Comprobar MD5"), ColaTransferencias.verificar, id: "SFTP_ComprobarMD5") { ColaTransferencias.verificar = $0 }
        let textoMD5 = EstiloMac.letra(L("Comprobar MD5"), tamano: 10.5, color: e.texto)
        let textoQuitar = EstiloMac.letra(L("Quitar las acabadas"), tamano: 10.5, peso: 600, color: e.acento2)
        // (la casilla: 8 de margen, 20 del cuadro, 7 hasta su letra y 2 porque, al medirla, WinUI redondea hacia abajo en cada
        //  nivel: sin ellos, al 225 % acababa en «…» con sitio de sobra; el botón: 8 de margen y 6 a cada lado)
        let anchos = [0: EstiloMac.ancho(titulo), 2: EstiloMac.ancho(textoMD5) + 37, 3: EstiloMac.ancho(textoQuitar) + 20]
        comprobar.content = textoMD5
        comprobar.minHeight = 0
        comprobar.margin = Thickness(left: 8, top: 0, right: 0, bottom: 0)
        comprobar.padding = Thickness(left: 7, top: 0, right: 0, bottom: 0)
        comprobar.verticalContentAlignment = .center                              // (a la altura de los textos de al lado)
        ToolTipService.setToolTip(comprobar, L("Al acabar cada archivo se vuelve a leer del destino y su MD5 tiene que ser el de lo leído del origen; si no, no se guarda. Con destino remoto tarda más (se lee dos veces)."))
        md5 = comprobar
        let quitar = Button()
        e.plano(quitar)
        quitar.content = textoQuitar
        quitar.minHeight = 0
        quitar.padding = Thickness(left: 6, top: 0, right: 6, bottom: 0)
        quitar.margin = Thickness(left: 8, top: 0, right: 0, bottom: 0)
        quitar.verticalAlignment = .center
        EstiloMac.conservarColores(quitar, encima: e.acento(alfa: 0.12), pulsado: e.acento(alfa: 0.2))
        AutomationProperties.setAutomationId(quitar, "SFTP_QuitarAcabadas")
        AutomationProperties.setName(quitar, L("Quitar las acabadas"))
        quitar.click.addHandler { [weak self] _, _ in self?.cola.clearFinished() }
        let g = PiezasExplorador.enFila([(.star, [titulo]), (.star, [nota]), (.star, [comprobar]), (.star, [quitar])])
        PiezasExplorador.repartir(g, anchos, hueco: 1)
        g.height = 24
        g.padding = Thickness(left: 10, top: 0, right: 10, bottom: 0)
        return g
    }

    private func pintar() {
        // (el ajuste es el mismo en todos los paneles)
        if md5?.isChecked != ColaTransferencias.verificar { md5?.isChecked = ColaTransferencias.verificar }
        let ids = cola.jobs.map(\.id)
        if ids != orden {
            lista.children.clear()
            filas = [:]
            orden = ids
            for t in cola.jobs {
                let f = fila(t)
                filas[t.id] = f
                lista.children.append(f.raiz)
            }
        }
        for t in cola.jobs { if let f = filas[t.id] { actualizar(f, t) } }
    }

    private func fila(_ t: TransferJob) -> Fila {
        let e = EstiloMac.actual
        let icono = EstiloMac.icono(Glifo.enviar, tamano: 12)
        icono.width = 16
        icono.verticalAlignment = .center
        let nombre = PiezasExplorador.texto(t.title, mono: 11.5, peso: 600, color: e.texto)
        let textoRuta = EstiloMac.letra("\(t.from) → \(t.to)", tamano: 10, color: e.apagado)
        let anchos = [0: EstiloMac.ancho(nombre), 1: EstiloMac.ancho(textoRuta) + 8]
        let ruta = e.recortado(textoRuta, porElCentro: true)
        ruta.margin = Thickness(left: 8, top: 0, right: 0, bottom: 0)
        let arriba = PiezasExplorador.enFila([(.star, [nombre]), (.star, [ruta])])
        PiezasExplorador.repartir(arriba, anchos)
        let detalle = PiezasExplorador.texto("", mono: 10.5, color: e.acento)
        detalle.textAlignment = .right
        let cancelar = e.botonIcono(Glifo.cerrar, ayuda: L("Cancelar"), id: "SFTP_CancelarCopia", tinte: e.mal) { t.cancel() }
        cancelar.margin = Thickness(left: 10, top: 0, right: 0, bottom: 0)
        let centro = StackPanel()
        centro.spacing = 3
        centro.margin = Thickness(left: 10, top: 0, right: 10, bottom: 0)
        centro.children.append(arriba)
        let raiz = PiezasExplorador.enFila([(.auto, [icono]), (.star, [centro]), (.star, [detalle]), (.auto, [cancelar])])
        raiz.columnDefinitions[2]?.maxWidth = 170               // (como mucho: en un panel estrecho tapaba la ✕)
        raiz.padding = Thickness(left: 0, top: 3, right: 0, bottom: 3)
        AutomationProperties.setName(raiz, t.title)
        let f = Fila(icono: icono, detalle: detalle, cancelar: cancelar, raiz: raiz)
        centro.children.append(f.progreso.vista)
        return f
    }

    private func actualizar(_ f: Fila, _ t: TransferJob) {
        let e = EstiloMac.actual
        let (color, glifo): (SolidColorBrush, String) = switch t.state {
        case .queued, .running: (e.acento, Glifo.enviar)
        case .done: (e.bien, Glifo.completo)
        case .failed: (e.mal, Glifo.error)
        case .cancelled: (e.apagado, Glifo.parar)
        }
        f.icono.text = glifo
        f.icono.foreground = color
        f.detalle.foreground = color
        f.detalle.text = t.status.detail()
        f.progreso.pintar(t.status.bar, color)
        f.cancelar.visibility = t.finished ? .collapsed : .visible
        ToolTipService.setToolTip(f.raiz, t.state.failure)              // (el motivo entero de un fallo)
    }
}
