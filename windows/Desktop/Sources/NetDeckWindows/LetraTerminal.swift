import CWinRT
import Foundation
import NetDeckCore
import class UWP.UISettings
import struct UWP.FontWeight
import WinAppSDK
import WindowsFoundation
import WinSDK
import WinUI

/// La letra del terminal, colocada como en el Mac: con la negrita de su familia, sin ligaduras y cada signo justo en sus
/// celdas. WinUI deja correr el texto de la línea: lo que no mida su celda desplaza todo lo que va detrás.
final class LetraTerminal {
    private(set) var celda = 8.25
    private var tamano = 15.0
    private var alto = 19.0
    private var normal = FontFamily("Cascadia Mono")
    /// La negrita de las letras y de los signos de texto. Vacía: la letra no la trae; Windows la fabricaría, más ancha, y el
    /// Mac la deja en la normal.
    private var negritas: [CellText.Glyph: FontFamily] = [:]
    /// Las de los signos que no van como una letra más: solo, WinUI saca «⚠» en color, «⚠️» como texto si la letra lo trae y
    /// los emoji en negrita, más gordos.
    private var signos: [CellText.Glyph: FontFamily] = [:]
    private var base = 0.0
    private var subrayado = (position: -0.1, thickness: 0.05)
    private let medidor = TextBlock()
    /// Lo ya medido de cada signo, en letra normal y en negrita.
    private var encajes: [[String: SegmentoColor.Encaje]] = [[:], [:]]

    /// `lista`: la familia elegida y, detrás, sus reservas.
    func cambiar(_ lista: String, tamano: Double, alto: Double) {
        (self.tamano, self.alto) = (tamano, alto)
        normal = Arranque.familia(lista)
        let elegida = lista.split(separator: ",").first.map(String.init) ?? lista
        signos = [.symbol: Arranque.familia(lista + ", Segoe UI Symbol"), .emoji: Arranque.familia(elegida + ", Segoe UI Emoji"),
                  .color: Arranque.familia("Segoe UI Emoji")]
        encajes = [[:], [:]]
        vestir(medidor)
        let medida = avance(SegmentoColor(texto: "M", columnas: 1))
        celda = medida > 0 ? medida : 8.25 * tamano / 15
        base = medidor.baselineOffset
        negritas = [.letter: Arranque.familia(lista, negrita: true),
                    .symbol: Arranque.familia(lista + ", Segoe UI Symbol", negrita: true)]
        if fabricada(SegmentoColor(texto: "M", columnas: 1, bold: true)) { negritas = [:] }
        // (de una letra que no va con la app no se sabe el archivo: lo que pide casi cualquiera)
        subrayado = Arranque.indiceFuentes[elegida.lowercased()].flatMap { try? Data(contentsOf: $0) }
            .flatMap(FontFileNames.underline) ?? (-0.1, 0.05)
    }

    func vestir(_ texto: TextBlock) {
        texto.fontFamily = normal
        texto.fontSize = tamano
        // Con el modo por defecto (MaxHeight) `lineHeight` es sólo un mínimo y cada fila podía medir más que la
        // celda: el texto se iba separando del cursor hacia abajo. Así cada fila mide exactamente `alto`.
        texto.lineHeight = alto
        texto.lineStackingStrategy = .blockLineHeight
        Tipografia.sinLigaduras(texto)
    }

    /// El texto de un segmento, sin color ni subrayado: el de la pantalla y el de debajo del cursor.
    func run(_ s: SegmentoColor) -> Run {
        let run = Run()
        // (espacio duro: el tachado llega al final aunque la línea acabe en espacios, como en el Mac)
        run.text = s.strike ? s.texto.replacingOccurrences(of: " ", with: "\u{A0}") : s.texto
        if s.bold, !s.encaje.fina, let negrita = negritas[s.encaje.glifo] {
            run.fontFamily = negrita
            run.fontWeight = FontWeight(weight: 700)
        } else if let familia = signos[s.encaje.glifo] {
            run.fontFamily = familia
        }
        if s.italic { run.fontStyle = .init(rawValue: 2) }
        if s.strike { run.textDecorations = .init(rawValue: 2) }
        if s.encaje.medida.scale != 1 { run.fontSize = tamano * s.encaje.medida.scale }
        if s.encaje.medida.gap > 0 { run.characterSpacing = Int32((s.encaje.medida.gap / tamano * 1000).rounded()) }
        return run
    }

    /// Cómo entra el signo de una celda en ella, medido una vez.
    func encaje(_ s: SegmentoColor) -> SegmentoColor.Encaje {
        guard s.texto.utf8.count > 1, let signo = s.texto.first else { return .init() }   // (el ASCII lo trae la letra)
        let peso = s.bold ? 1 : 0
        if let sabido = encajes[peso][s.texto] { return sabido }
        var prueba = s
        prueba.encaje = .init(glifo: CellText.glyph(signo))
        prueba.encaje.fina = prueba.encaje.glifo == .symbol && fabricada(prueba)
        prueba.encaje.medida = CellText.fit(signo, advance: avance(prueba), slot: Double(s.columnas) * celda)
        encajes[peso][s.texto] = prueba.encaje
        return prueba.encaje
    }

    /// Si la negrita de un signo la fabrica Windows, porque no viene en la letra: sale más ancha que sin ella.
    private func fabricada(_ s: SegmentoColor) -> Bool {
        var normal = s
        normal.bold = false
        return abs(avance(s) - avance(normal)) > 0.05
    }

    /// Lo que avanza un signo. Sale de una tira larga: WinUI redondea `desiredSize` al píxel y, medido con pocas letras,
    /// ese redondeo se acumulaba columna a columna y el cursor, la selección y los fondos acababan desplazados.
    private func avance(_ s: SegmentoColor) -> Double {
        let muestra = 256
        var tira = s
        tira.texto = String(repeating: s.texto, count: muestra)
        medidor.inlines.clear()
        medidor.inlines.append(run(tira))
        try? medidor.measure(Size(width: 100_000, height: 1000))
        return Double(medidor.desiredSize.width) / Double(muestra)
    }

    /// El subrayado de un segmento que empieza en `columna`. No se deja a WinUI: sólo sabe hacer la raya sencilla, y a la
    /// altura que pida la letra de cada signo. El Mac lo pinta sin suavizar los bordes y con celdas de píxeles enteros; aquí
    /// ni se puede lo primero ni las celdas los miden, y todo va al píxel entero para que no salga borroso.
    func raya(_ estilo: UnderlineShape, fila: Int, columna: Int, columnas: Int, escala: Double) -> WinUI.Path {
        func pixel(_ valor: Double) -> Double { (valor * escala).rounded() / escala }
        let grosor = UnderlineShape.thickness(font: subrayado.thickness * tamano, scale: escala)
        // (una recta llena su fila de píxeles; la onda va entre dos, medio trazo en cada una)
        let medio = estilo == .curly ? 0 : grosor / 2
        let bordes = (columna...(columna + columnas)).map { pixel(Double($0) * celda) }
        let arriba = Double(fila) * alto + base - subrayado.position * tamano - medio
        let figuras = PathFigureCollection()
        for linea in estilo.lines(edges: bordes, thickness: grosor) {
            let puntos = linea.map { Point(x: Float(pixel($0.x)), y: Float(pixel(arriba + $0.y) + medio)) }
            let tramos = PathSegmentCollection()
            for punto in puntos.dropFirst() {
                let tramo = LineSegment()
                tramo.point = punto
                tramos.append(tramo)
            }
            let figura = PathFigure()
            figura.startPoint = puntos[0]
            figura.segments = tramos
            figuras.append(figura)
        }
        let dibujo = PathGeometry()
        dibujo.figures = figuras
        let raya = WinUI.Path()
        raya.data = dibujo
        raya.strokeThickness = grosor
        if estilo == .dotted { (raya.strokeStartLineCap, raya.strokeEndLineCap) = (.round, .round) }
        return raya
    }
}

/// Las propiedades adjuntas de `Typography`, que swift-winui no trae: se llama a su clase de WinRT a mano.
private enum Tipografia {
    private final class ITypographyStatics: WindowsFoundation.IInspectable {
        override class var IID: WindowsFoundation.IID {
            .init(Data1: 0x55FE_4535, Data2: 0x2125, Data3: 0x533A, Data4: (0xAD, 0xA8, 0x27, 0xBE, 0x2B, 0x9E, 0x11, 0x93))
        }
    }

    /// Como `TerminalFont.strict` en el Mac: «->» o «!=» son dos signos, cada uno en su celda.
    static func sinLigaduras(_ texto: TextBlock) {
        do {
            let clase: ITypographyStatics = try RoGetActivationFactory(HString("Microsoft.UI.Xaml.Documents.Typography"))
            try clase.perform(as: __x_ABI_CMicrosoft_CUI_CXaml_CDocuments_CITypographyStatics.self) { este in
                try CHECKED(este.pointee.lpVtbl.pointee.SetStandardLigatures(este, RawPointer(texto), 0))
                try CHECKED(este.pointee.lpVtbl.pointee.SetContextualLigatures(este, RawPointer(texto), 0))
                try CHECKED(este.pointee.lpVtbl.pointee.SetContextualAlternates(este, RawPointer(texto), 0))
            }
        } catch {
            ErrorLog.error("terminal", "ligaduras: \(error)")
        }
    }
}

/// El texto que parpadea (SGR 5), como en el Mac: 0,7 s a la vista y 0,7 s oculto; fijo si la app no está delante o si
/// Windows tiene las animaciones apagadas.
final class Parpadeo {
    /// Lo que enseña u oculta cada trozo de la pantalla que parpadea y, aparte, el de debajo del cursor.
    var pantalla: [(Bool) -> Void] = []
    var cursor: ((Bool) -> Void)?
    private let vista: FrameworkElement
    private var reloj: DispatcherQueueTimer?
    private var visible = true

    init(_ vista: FrameworkElement) { self.vista = vista }

    /// Después de repintar: lo nuevo sigue el paso de lo demás, y el reloj sólo anda si hay algo que parpadee.
    func seguir() {
        if pantalla.isEmpty, cursor == nil {
            _ = try? reloj?.stop()
            (reloj, visible) = (nil, true)
        } else if reloj == nil {
            reloj = try? vista.dispatcherQueue?.createTimer()
            reloj?.interval = TimeSpan(duration: 7_000_000)          // (0,7 s, en pasos de 100 ns)
            _ = reloj?.tick.addHandler { [weak self] reloj, _ in
                if let self { self.paso() } else { _ = try? reloj?.stop() }       // (la vista ya no está)
            }
            _ = try? reloj?.start()
        }
        pintar()
    }

    private func paso() {
        var proceso: DWORD = 0
        GetWindowThreadProcessId(GetForegroundWindow(), &proceso)
        visible = !visible || proceso != GetCurrentProcessId() || !UISettings().animationsEnabled
        pintar()
    }

    private func pintar() {
        pantalla.forEach { $0(visible) }
        cursor?(visible)
    }
}
