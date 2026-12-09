import Foundation
import NetDeckCore
import WinSDK
import struct UWP.FontWeight
import struct WindowsFoundation.Size
import WinUI

/// Una superficie de texto para un terminal, con su propia caché de colores.
final class VistaTerminal {
    let surface = Border()
    let screen = TextBlock()
    let filtro = FiltroTerminal()
    private let fondos = Canvas()
    private let cursorLayer = Canvas()
    private let contenidoTerminal = Grid()
    private let seleccion = SeleccionTerminal()
    var alActivar: (() -> Void)?
    private let caret = Border()
    /// El carácter bajo el cursor, en el color del fondo, para que se siga leyendo dentro del bloque (como en macOS).
    private let caretTexto = TextBlock()
    private let rec = Button()
    private var logVisible: URL?
    /// El ● de REC y lo que lo hace parpadear mientras se graba.
    private var puntoRec: Grid?
    private var parpadeo: Task<Void, Never>?
    var estiloRegistro = EstiloMac(tema: nil) { didSet { vestirRegistro() } }
    var abrirRegistro: ((URL) -> Void)?
    var mostrarRegistro: ((URL) -> Void)?
    var pararRegistro: (() -> Void)?
    private let barraHistorial = Canvas()
    private let indicadorHistorial = Border()
    private var agarreHistorial: Double?
    private var posicionIndicador = 0.0
    private var ruedaPendiente = 0
    private weak var tab: PestanaTerminal?
    var alDesplazar: (() -> Void)?
    var copiarAlSeleccionar: Bool {
        get { seleccion.copiarAlSeleccionar }
        set { seleccion.copiarAlSeleccionar = newValue }
    }
    var tieneSeleccion: Bool { seleccion.tieneSeleccion }
    private var cellWidth = 8.25
    private var cellHeight = 19.0
    private var fuenteActual = ""
    private var tamanoActual = 0.0
    private var interlineadoActual = 0.0
    var columnas: Int { max(2, Int((surface.actualWidth - 22) / cellWidth)) }
    var filas: Int { max(2, Int((surface.actualHeight - 16) / cellHeight)) }
    private var pintado: [[SegmentoColor]]?
    private var plano: String?

    init(id: String) {
        AutomationProperties.setAutomationId(screen, id)
        let layers = Grid()
        fondos.isHitTestVisible = false
        cursorLayer.isHitTestVisible = false
        caretTexto.isHitTestVisible = false
        caret.child = caretTexto
        cursorLayer.children.append(caret)
        contenidoTerminal.margin = Thickness(left: 10, top: 8, right: 12, bottom: 8)
        contenidoTerminal.children.append(fondos)
        contenidoTerminal.children.append(seleccion.capa)
        contenidoTerminal.children.append(screen)
        contenidoTerminal.children.append(cursorLayer)
        layers.children.append(contenidoTerminal)
        layers.children.append(filtro.view)
        configurarBarra()
        layers.children.append(barraHistorial)
        surface.pointerWheelChanged.addHandler { [weak self] _, args in
            guard let self, let tab, tab.historialMaximo > 0, let args,
                  let punto = try? args.getCurrentPoint(surface) else { return }
            args.handled = true
            ruedaPendiente += Int(punto.properties.mouseWheelDelta)
            let pasos = ruedaPendiente / 120
            guard pasos != 0 else { return }
            ruedaPendiente %= 120
            desplazar(tab.historialFila - pasos * 3)
        }
        seleccion.alPulsar = { [weak self] in self?.alActivar?() }
        seleccion.colorTema = { [weak self] in self?.estiloRegistro.tema.selection }
        seleccion.conectar(surface: surface, contenido: contenidoTerminal)
        rec.horizontalAlignment = .right
        rec.verticalAlignment = .top
        rec.margin = Thickness(left: 0, top: 5, right: 20, bottom: 0)
        rec.padding = Thickness(left: 8, top: 1, right: 8, bottom: 1)
        rec.minHeight = 18
        rec.cornerRadius = EstiloMac.radio(12)
        rec.visibility = .collapsed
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
        let fuente = FontFamily(familiaWindows == "Cascadia Mono" ? familiaWindows : familiaWindows + ", Cascadia Mono")
        // El ancho de celda sale de una tira larga: WinUI redondea `desiredSize` al píxel y, medido con pocas letras,
        // ese redondeo se acumulaba columna a columna y el cursor, la selección y los fondos acababan desplazados.
        let muestra = 256
        let medidor = TextBlock()
        medidor.fontFamily = fuente
        medidor.fontSize = tamano
        medidor.text = String(repeating: "M", count: muestra)
        try? medidor.measure(Size(width: 100_000, height: 1000))
        let medida = Double(medidor.desiredSize.width) / Double(muestra)
        let alto = (tamano * 19 / 15 * interlineado).rounded()
        cellSize(width: medida > 0 ? medida : 8.25 * tamano / 15, height: alto)
        // Con el modo por defecto (MaxHeight) `lineHeight` es sólo un mínimo y cada fila podía medir más que la
        // celda: el texto se iba separando del cursor hacia abajo. Así cada fila mide exactamente `alto`.
        for texto in [screen, caretTexto] {
            texto.fontFamily = fuente
            texto.fontSize = tamano
            texto.lineHeight = alto
            texto.lineStackingStrategy = .blockLineHeight
        }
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

    func render(_ tab: PestanaTerminal?, palette: PaletaTerminal?, cursorActive: Bool, brush: (RGB) -> SolidColorBrush) {
        if self.tab !== tab {
            self.tab = tab
            seleccion.tab = tab
            ruedaPendiente = 0
            seleccion.limpiar()
            invalidate()
        }
        actualizarBarra()
        marcarRegistro(tab?.archivoRegistro)
        if let tab, !tab.closed, !tab.viendoHistorial, tab.cursorVisible, let palette {
            pintarCursor(tab, palette: palette, activo: cursorActive, brush: brush)
        } else {
            caret.visibility = .collapsed
        }
        guard let tab, let palette else {
            let texto = tab?.screen ?? ""
            guard texto != plano else { return }
            pintado = nil
            plano = texto
            fondos.children.clear()
            screen.text = texto
            return
        }
        let lines = tab.coloredLines(palette)
        guard lines != pintado else { return }
        pintado = lines
        plano = nil
        screen.text = ""
        fondos.children.clear()
        for (index, line) in lines.enumerated() {
            var columna = 0
            for segment in line {
                if let fondo = segment.fondo {
                    let background = Border()
                    background.width = Double(segment.columnas) * cellWidth
                    background.height = cellHeight
                    background.background = brush(fondo)
                    Canvas.setLeft(background, Double(columna) * cellWidth)
                    Canvas.setTop(background, Double(index) * cellHeight)
                    fondos.children.append(background)
                }
                columna += segment.columnas
                let run = Run()
                run.text = segment.texto
                if segment.bold { run.fontWeight = FontWeight(weight: 700) }
                if segment.italic { run.fontStyle = .init(rawValue: 2) }
                if segment.underline { run.textDecorations = .init(rawValue: 1) }
                if let color = segment.color { run.foreground = brush(color) }
                screen.inlines.append(run)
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
        let celda = tab.celdaCursor()
        let columna = min(max(0, punto.x), tab.terminal.cols - 1)
        Canvas.setLeft(caret, Double(columna) * cellWidth)
        Canvas.setTop(caret, Double(punto.y) * cellHeight)
        caret.width = Double(min(celda.columnas, tab.terminal.cols - columna)) * cellWidth
        caret.height = cellHeight
        if activo {
            caret.background = brush(palette.cursor)
            caret.borderThickness = Thickness(left: 0, top: 0, right: 0, bottom: 0)
            caretTexto.text = celda.texto
            caretTexto.foreground = brush(palette.fondo)
        } else {
            caret.background = nil
            caret.borderBrush = brush(palette.cursor)
            caret.borderThickness = Thickness(left: 1, top: 1, right: 1, bottom: 1)
            caretTexto.text = ""
        }
        caret.visibility = .visible
    }

    private func vestirRegistro() {
        indicadorHistorial.background = estiloRegistro.apagado
        // (el punto del Mac, de 8 y con su halo: el color de error entero, radio 4; parpadea con `parpadear`)
        let contenido = StackPanel()
        contenido.orientation = .horizontal
        contenido.spacing = 5
        let punto = estiloRegistro.punto(estiloRegistro.mal.color, diametro: 8, opacidad: 1, radio: 4)
        puntoRec = punto
        contenido.children.append(punto)
        contenido.children.append(EstiloMac.letra(L("REC"), tamano: 11, peso: 700, color: estiloRegistro.mal))
        rec.content = contenido
        rec.background = estiloRegistro.fondo
        rec.borderBrush = estiloRegistro.mal
        rec.borderThickness = Thickness(left: 2, top: 2, right: 2, bottom: 2)
    }

    private func marcarRegistro(_ archivo: URL?) {
        guard archivo != logVisible else { return }
        logVisible = archivo
        rec.visibility = archivo == nil ? .collapsed : .visible
        parpadear(archivo != nil)
        guard let archivo else { rec.flyout = nil; return }
        ToolTipService.setToolTip(rec, L("Grabando en \(AppPaths.tilde(archivo.path))"))
        let opciones = MenuFlyout()
        let acciones: [(String, () -> Void)] = [
            (L("Abrir el registro"), { [weak self] in self?.abrirRegistro?(archivo) }),
            (L("Mostrar en el Explorador"), { [weak self] in self?.mostrarRegistro?(archivo) }),
            (L("Parar el registro"), { [weak self] in self?.pararRegistro?() }),
        ]
        for (titulo, accion) in acciones {
            let opcion = MenuFlyoutItem()
            opcion.text = titulo
            opcion.click.addHandler { _, _ in accion() }
            opciones.items.append(opcion)
        }
        rec.flyout = opciones
    }

    /// El ● de REC como el del Mac (`TimelineView` de 1 s): entero en los segundos pares y al 35 % en los impares.
    private func parpadear(_ encendido: Bool) {
        parpadeo?.cancel()
        parpadeo = nil
        puntoRec?.opacity = 1
        guard encendido else { return }
        parpadeo = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 1_000_000_000)
                guard let self, !Task.isCancelled else { return }
                _ = try? self.rec.dispatcherQueue?.tryEnqueue { [weak self] in
                    guard let self, self.logVisible != nil else { return }
                    self.puntoRec?.opacity = Int(Date().timeIntervalSince1970) % 2 == 0 ? 1 : 0.35
                }
            }
        }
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

    private func desplazar(_ fila: Int) {
        seleccion.limpiar()
        tab?.irAlHistorial(fila)
        alDesplazar?()
    }

    @discardableResult
    func copiarSeleccion() -> Bool { seleccion.copiar() }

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
