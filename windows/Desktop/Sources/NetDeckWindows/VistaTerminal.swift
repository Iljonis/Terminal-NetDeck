import Foundation
import NetDeckCore
import WinSDK
import struct WindowsFoundation.Point
import WinUI

/// Una superficie de texto para un terminal, con su propia caché de colores.
final class VistaTerminal {
    let surface = Border()
    let screen = TextBlock()
    let filtro = FiltroTerminal()
    private let letra = LetraTerminal()
    private let fondos = Canvas()
    private let rayas = Canvas()
    private let cursorLayer = Canvas()
    private let contenidoTerminal = Grid()
    private let seleccion = SeleccionTerminal()
    var alActivar: (() -> Void)?
    private let caret = Border()
    /// El carácter bajo el cursor, en el color del fondo, para que se siga leyendo dentro del bloque (como en macOS).
    private let caretTexto = TextBlock()
    private let parpadeo: Parpadeo
    /// «● REC» en la esquina: sólo en las pestañas sueltas en su propia ventana (`registroEnLaVista`). En la ventana
    /// principal va en la barra de estado, para no tapar el texto del terminal.
    let marcaRegistro = MarcaRegistro()
    var registroEnLaVista = false {
        didSet { marcaRegistro.boton.visibility = registroEnLaVista && marcaRegistro.archivo != nil ? .visible : .collapsed }
    }
    var estiloRegistro = EstiloMac(tema: nil) { didSet { marcaRegistro.estilo = estiloRegistro } }
    var abrirRegistro: ((URL) -> Void)? {
        get { marcaRegistro.abrir }
        set { marcaRegistro.abrir = newValue }
    }
    var mostrarRegistro: ((URL) -> Void)? {
        get { marcaRegistro.mostrar }
        set { marcaRegistro.mostrar = newValue }
    }
    var pararRegistro: (() -> Void)? {
        get { marcaRegistro.parar }
        set { marcaRegistro.parar = newValue }
    }
    private let barraHistorial = Canvas()
    private let indicadorHistorial = Border()
    private var agarreHistorial: Double?
    private var posicionIndicador = 0.0
    private var ruedaPendiente = 0
    private weak var tab: PestanaTerminal?
    var alDesplazar: (() -> Void)?
    /// Clic derecho sobre el terminal, con el punto dentro de `surface`; devuelve si lo ha usado (menú o pegar).
    var alClicDerecho: ((Point) -> Bool)?
    /// Las flechas de la rueda en el búfer alterno, por el mismo camino que las teclas (macros y MultiExec).
    var alTeclear: ((String) -> Void)?
    var copiarAlSeleccionar: Bool {
        get { seleccion.copiarAlSeleccionar }
        set { seleccion.copiarAlSeleccionar = newValue }
    }
    var separadores: String {
        get { seleccion.separadores }
        set { seleccion.separadores = newValue }
    }
    var tieneSeleccion: Bool { seleccion.tieneSeleccion }
    private(set) var cellWidth = 8.25
    private(set) var cellHeight = 19.0
    private var fuenteActual = ""
    private var tamanoActual = 0.0
    private var interlineadoActual = 0.0
    var columnas: Int { max(2, Int((surface.actualWidth - 22) / cellWidth)) }
    var filas: Int { max(2, Int((surface.actualHeight - 16) / cellHeight)) }
    private var escala = 1.0
    private var pintado: [[SegmentoColor]]?
    private var plano: String?

    /// El nombre de `surface`: `EstiloMac.cambiarFuente` no entra en ella (el terminal lleva su propia letra).
    static let nombreSuperficie = "NetDeckSuperficieTerminal"

    init(id: String) {
        parpadeo = Parpadeo(screen)
        AutomationProperties.setAutomationId(screen, id)
        surface.name = Self.nombreSuperficie
        let layers = Grid()
        fondos.isHitTestVisible = false
        rayas.isHitTestVisible = false
        cursorLayer.isHitTestVisible = false
        caretTexto.isHitTestVisible = false
        caret.child = caretTexto
        cursorLayer.children.append(caret)
        contenidoTerminal.margin = Thickness(left: 10, top: 8, right: 12, bottom: 8)
        contenidoTerminal.children.append(fondos)
        contenidoTerminal.children.append(seleccion.capa)
        contenidoTerminal.children.append(screen)
        contenidoTerminal.children.append(rayas)
        contenidoTerminal.children.append(cursorLayer)
        layers.children.append(contenidoTerminal)
        layers.children.append(filtro.view)
        configurarBarra()
        layers.children.append(barraHistorial)
        surface.pointerWheelChanged.addHandler { [weak self] _, args in
            guard let self, let tab, let args else { return }
            if seleccion.informarRueda(args) { return }
            let destino = WheelRoute.resolve(shift: GetKeyState(Int32(VK_SHIFT)) < 0,
                                             alternateBuffer: tab.terminal.isCurrentBufferAlternate,
                                             alternateScroll: tab.terminal.alternateScrollMode)
            guard destino == .arrows || (destino == .scrollback && tab.historialMaximo > 0),
                  let punto = try? args.getCurrentPoint(surface) else { return }
            args.handled = true
            ruedaPendiente += Int(punto.properties.mouseWheelDelta)
            let pasos = ruedaPendiente / 120
            guard pasos != 0 else { return }
            ruedaPendiente %= 120
            guard destino == .arrows else { return desplazar(tab.historialFila - pasos * 3) }
            let flechas = WheelRoute.keys(up: pasos > 0, applicationCursor: tab.terminal.applicationCursor, lines: abs(pasos) * 3)
            if let alTeclear { alTeclear(flechas) } else { tab.teclear(Array(flechas.utf8)) }
        }
        seleccion.alPulsar = { [weak self] in self?.alActivar?() }
        seleccion.alAutodesplazar = { [weak self] paso in
            guard let self, let tab = self.tab, tab.historialMaximo > 0 else { return }
            self.desplazar(tab.historialFila + paso)
        }
        seleccion.alClicDerecho = { [weak self] punto in self?.alClicDerecho?(punto) ?? false }
        seleccion.colorTema = { [weak self] in self?.estiloRegistro.tema.selection }
        seleccion.conectar(surface: surface, contenido: contenidoTerminal)
        let rec = marcaRegistro.boton
        rec.horizontalAlignment = .right
        rec.verticalAlignment = .top
        rec.margin = Thickness(left: 0, top: 5, right: 20, bottom: 0)
        layers.children.append(rec)
        surface.child = layers
        surface.isTabStop = true
    }

    func aplicarFuente(_ familia: String, tamano: Double, interlineado: Double) {
        guard (familia, tamano, interlineado) != (fuenteActual, tamanoActual, interlineadoActual) else { return }
        (fuenteActual, tamanoActual, interlineadoActual) = (familia, tamano, interlineado)
        // macOS trae estas familias cerradas de serie; en Windows se conservan como opción del tema pero se dibujan
        // con la Cascadia Mono redistribuible incluida en el instalador.
        // Si falta la elegida, también Cascadia Mono (sin ella, WinUI caía en Segoe UI, que no es monoespaciada; Ajustes
        // avisa como el Mac: «no está instalada: se usa Cascadia Mono»).
        let familiaWindows = ["Menlo", "Monaco", "SF Mono"].contains(familia) ? "Cascadia Mono" : familia
        let alto = (tamano * 19 / 15 * interlineado).rounded()
        letra.cambiar(familiaWindows == "Cascadia Mono" ? familiaWindows : familiaWindows + ", Cascadia Mono", tamano: tamano, alto: alto)
        cellSize(width: letra.celda, height: alto)
        invalidate()                                              // (dos letras pueden medir lo mismo)
        for texto in [screen, caretTexto] { letra.vestir(texto) }
    }

    func aplicarSeleccion(_ color: RGB?) {
        seleccion.color = color
    }

    func cellSize(width: Double, height: Double) {
        if width != cellWidth || height != cellHeight {
            invalidate()
            seleccion.limpiar()
        }
        cellWidth = width
        cellHeight = height
        seleccion.anchoCelda = width
        seleccion.altoCelda = height
    }

    func invalidate() {
        pintado = nil
        plano = nil
    }

    private func vaciar() {
        fondos.children.clear()
        rayas.children.clear()
        parpadeo.pantalla = []
    }

    /// Al píxel entero de la pantalla: así dos fondos seguidos casan sin dejar una raya entre ellos.
    private func pixel(_ valor: Double) -> Double { (valor * escala).rounded() / escala }

    func render(_ tab: PestanaTerminal?, palette: PaletaTerminal?, cursorActive: Bool, brush: (RGB) -> SolidColorBrush) {
        if self.tab !== tab {
            self.tab = tab
            seleccion.tab = tab
            ruedaPendiente = 0
            seleccion.limpiar()
            ponerBarra(tab?.barraBuscar)
            invalidate()
        }
        let escalaNueva = surface.xamlRoot?.rasterizationScale ?? 1
        if escalaNueva != escala {                                // (la ventana ha pasado a otra pantalla)
            escala = escalaNueva
            invalidate()
        }
        defer { parpadeo.seguir() }
        actualizarBarra()
        seleccion.seguirDesplazamiento()
        marcaRegistro.marcar(tab?.archivoRegistro)
        if !registroEnLaVista { marcaRegistro.boton.visibility = .collapsed }
        if let tab, !tab.closed, !tab.viendoHistorial, tab.cursorVisible, let palette {
            pintarCursor(tab, palette: palette, activo: cursorActive, brush: brush)
        } else {
            caret.visibility = .collapsed
            parpadeo.cursor = nil
        }
        guard let tab, let palette else {
            let texto = tab?.screen ?? ""
            guard texto != plano else { return }
            pintado = nil
            plano = texto
            vaciar()
            screen.text = texto
            return
        }
        let lines = tab.coloredLines(palette, encaje: letra.encaje)
        guard lines != pintado else { return }
        pintado = lines
        plano = nil
        screen.text = ""
        vaciar()
        for (index, line) in lines.enumerated() {
            var columna = 0
            for segment in line {
                if let fondo = segment.fondo {
                    let background = Border()
                    let x = pixel(Double(columna) * cellWidth), y = pixel(Double(index) * cellHeight)
                    background.width = pixel(Double(columna + segment.columnas) * cellWidth) - x
                    background.height = pixel(Double(index + 1) * cellHeight) - y
                    background.background = brush(fondo)
                    Canvas.setLeft(background, x)
                    Canvas.setTop(background, y)
                    fondos.children.append(background)
                }
                let run = letra.run(segment)
                if let color = segment.color { run.foreground = brush(color) }
                screen.inlines.append(run)
                let raya = segment.subrayado.map {
                    letra.raya($0, fila: index, columna: columna, columnas: segment.columnas, escala: escala)
                }
                if let raya {
                    raya.stroke = brush(segment.colorRaya ?? segment.color ?? palette.texto)
                    rayas.children.append(raya)
                }
                if segment.parpadea {
                    let color = brush(segment.color ?? palette.texto), nada = estiloRegistro.transparente
                    parpadeo.pantalla.append { visible in
                        run.foreground = visible ? color : nada
                        raya?.opacity = visible ? 1 : 0
                    }
                }
                columna += segment.columnas
            }
            if index < lines.count - 1 {
                let newline = Run()
                newline.text = "\n"
                screen.inlines.append(newline)
            }
        }
    }

    /// Cursor de bloque como en macOS: relleno con el carácter invertido en el panel activo y sólo el contorno en los
    /// demás paneles de una división (antes era una raya de 2 px pegada a la letra, difícil de ver y de leer).
    private func pintarCursor(_ tab: PestanaTerminal, palette: PaletaTerminal, activo: Bool,
                              brush: (RGB) -> SolidColorBrush) {
        let punto = tab.terminal.getCursorLocation()
        let celda = tab.celdaCursor(palette)
        let columna = min(max(0, punto.x), tab.terminal.cols - 1)
        Canvas.setLeft(caret, Double(columna) * cellWidth)
        Canvas.setTop(caret, Double(punto.y) * cellHeight)
        caret.width = Double(min(max(1, celda?.columnas ?? 1), tab.terminal.cols - columna)) * cellWidth
        caret.height = cellHeight
        caretTexto.inlines.clear()
        parpadeo.cursor = nil
        if activo {
            caret.background = brush(palette.cursor)
            caret.borderThickness = Thickness(left: 0, top: 0, right: 0, bottom: 0)
            if var celda {
                celda.strike = false                              // (dentro del bloque el Mac pinta la letra sin rayas)
                celda.encaje = letra.encaje(celda)
                let run = letra.run(celda), color = brush(palette.fondo), nada = estiloRegistro.transparente
                run.foreground = color
                caretTexto.inlines.append(run)
                if celda.parpadea { parpadeo.cursor = { run.foreground = $0 ? color : nada } }
            }
        } else {
            caret.background = nil
            caret.borderBrush = brush(palette.cursor)
            caret.borderThickness = Thickness(left: 1, top: 1, right: 1, bottom: 1)
        }
        caret.visibility = .visible
    }

    private func configurarBarra() {
        barraHistorial.width = 11
        barraHistorial.horizontalAlignment = .right
        barraHistorial.margin = Thickness(left: 0, top: 3, right: 2, bottom: 3)
        barraHistorial.background = estiloRegistro.transparente
        barraHistorial.visibility = .collapsed
        indicadorHistorial.width = 6
        indicadorHistorial.cornerRadius = EstiloMac.radio(3)
        indicadorHistorial.isHitTestVisible = false
        Canvas.setLeft(indicadorHistorial, 3)
        barraHistorial.children.append(indicadorHistorial)
        AutomationProperties.setName(barraHistorial, L("Historial"))
        barraHistorial.sizeChanged.addHandler { [weak self] _, _ in self?.actualizarBarra() }
        barraHistorial.pointerPressed.addHandler { [weak self] _, args in
            guard let self, let args, let punto = try? args.getCurrentPoint(barraHistorial),
                  punto.properties.isLeftButtonPressed else { return }
            args.handled = true
            let y = Double(punto.position.y)
            let alto = indicadorHistorial.height
            agarreHistorial = (posicionIndicador...(posicionIndicador + alto)).contains(y) ? y - posicionIndicador : alto / 2
            _ = try? barraHistorial.capturePointer(args.pointer)
            moverBarra(y)
        }
        barraHistorial.pointerMoved.addHandler { [weak self] _, args in
            guard let self, agarreHistorial != nil, let args,
                  let punto = try? args.getCurrentPoint(barraHistorial) else { return }
            args.handled = true
            moverBarra(Double(punto.position.y))
        }
        barraHistorial.pointerReleased.addHandler { [weak self] _, args in
            guard let self, let args, agarreHistorial != nil else { return }
            agarreHistorial = nil
            args.handled = true
            try? barraHistorial.releasePointerCapture(args.pointer)
        }
        barraHistorial.pointerCaptureLost.addHandler { [weak self] _, _ in self?.agarreHistorial = nil }
    }

    private func actualizarBarra() {
        let maximo = tab?.historialMaximo ?? 0
        barraHistorial.visibility = maximo > 0 ? .visible : .collapsed
        guard let tab, maximo > 0, barraHistorial.actualHeight > 0 else { return }
        let alto = barraHistorial.actualHeight
        let visibles = Double(tab.terminal.rows)
        indicadorHistorial.height = min(alto, max(18, alto * visibles / (visibles + Double(maximo))))
        posicionIndicador = (alto - indicadorHistorial.height) * Double(tab.historialFila) / Double(maximo)
        Canvas.setTop(indicadorHistorial, posicionIndicador)
    }

    private func moverBarra(_ y: Double) {
        let recorrido = barraHistorial.actualHeight - indicadorHistorial.height
        guard let tab, let agarreHistorial, recorrido > 0 else { return }
        let fraccion = min(1, max(0, (y - agarreHistorial) / recorrido))
        desplazar(Int((fraccion * Double(tab.historialMaximo)).rounded()))
    }

    /// (la selección se queda: va en filas absolutas y sigue a su texto, ver `SeleccionTerminal`)
    private func desplazar(_ fila: Int) {
        tab?.irAlHistorial(fila)
        alDesplazar?()
    }

    @discardableResult
    func copiarSeleccion() -> Bool { seleccion.copiar() }

    func seleccionarTodo() { seleccion.seleccionarTodo() }

    // MARK: - la barra de buscar

    var elegido: WordSelection.Span? { seleccion.elegido }

    /// Lo encontrado: elegido y, si no se ve, en mitad de la pantalla.
    func elegir(_ donde: WordSelection.Span?) {
        seleccion.elegido = donde
        guard let donde, let tab else { return }
        let fila = donde.from.row - tab.primeraFilaAbsoluta
        if !(0..<tab.terminal.rows).contains(fila) {
            desplazar(donde.from.row - tab.terminal.buffer.totalLinesTrimmed - tab.terminal.rows / 2)
        }
    }

    private weak var barraPuesta: BarraBuscarTerminal?

    /// Encima del terminal pero fuera de `surface`, que se queda con las teclas y el ratón de lo que lleva dentro.
    func ponerBarra(_ barra: BarraBuscarTerminal?) {
        if let barraPuesta, barraPuesta !== barra { Self.soltar(barraPuesta.view, de: surface.parent as? Grid) }
        barraPuesta = barra
        guard let barra, let panel = surface.parent as? Grid else { return }
        barra.colocada(en: self)
        guard barra.view.parent as? Grid !== panel else { return }
        Self.soltar(barra.view, de: barra.view.parent as? Grid)
        Grid.setRow(barra.view, Grid.getRow(surface))
        panel.children.append(barra.view)
    }

    private static func soltar(_ pieza: Border, de panel: Grid?) {
        var donde: UInt32 = 0
        if let panel, panel.children.indexOf(pieza, &donde) { panel.children.removeAt(donde) }
    }

    @discardableResult
    static func escribirPortapapeles(_ texto: String) -> Bool {
        guard !texto.isEmpty else { return false }
        let datos = Array(texto.utf16) + [0]
        guard OpenClipboard(GetActiveWindow()) else { return false }
        defer { CloseClipboard() }
        guard let memoria = GlobalAlloc(UINT(GMEM_MOVEABLE), SIZE_T(datos.count * MemoryLayout<WCHAR>.stride)) else { return false }
        guard let puntero = GlobalLock(memoria) else {
            _ = GlobalFree(memoria)
            return false
        }
        datos.withUnsafeBytes { bytes in
            puntero.copyMemory(from: bytes.baseAddress!, byteCount: bytes.count)
        }
        _ = GlobalUnlock(memoria)
        guard EmptyClipboard(), SetClipboardData(UINT(CF_UNICODETEXT), memoria) != nil else {
            _ = GlobalFree(memoria)
            return false
        }
        return true
    }

}
