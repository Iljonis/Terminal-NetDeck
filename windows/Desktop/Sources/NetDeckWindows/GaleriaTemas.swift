import NetDeckCore
import class UWP.UISettings
import struct WindowsFoundation.Point
import WinUI

// `ThemeGallery.swift` del Mac: las tarjetas de los temas por grupos y la app en pequeño con uno. Ajustes → Temas y el
// asistente. // no verificado en Windows

extension AjustesTerminal {
    /// La letra de la interfaz que pide `tema`, sin contar la elegida en Ajustes → Fuentes.
    static func letra(de tema: Theme) -> FontFamily { Arranque.familia(AjustesTerminal().fuenteInterfazActual(tema: tema)) }
}

extension EstiloMac {
    /// `LazyVGrid`: columnas iguales que llenan el ancho.
    static func cuadricula(_ piezas: [FrameworkElement], columnas: Int, hueco: (x: Double, y: Double)) -> Grid {
        let g = Grid()
        g.columnSpacing = hueco.x
        g.rowSpacing = hueco.y
        for _ in 0..<columnas {
            let c = ColumnDefinition()
            c.width = GridLength(value: 1, gridUnitType: .star)
            g.columnDefinitions.append(c)
        }
        for (i, pieza) in piezas.enumerated() {
            if i % columnas == 0 {
                let r = RowDefinition()
                r.height = GridLength(value: 1, gridUnitType: .auto)
                g.rowDefinitions.append(r)
            }
            Grid.setColumn(pieza, Int32(i % columnas))
            Grid.setRow(pieza, Int32(i / columnas))
            g.children.append(pieza)
        }
        return g
    }
}

/// `ThemeCard`: en pequeño, cómo se ve un tema (prompt y salida) con sus colores. Hay que guardarla: sus eventos la miran
/// como `weak`.
@MainActor
final class TarjetaTema {
    var vista: Grid { halo.vista }
    let boton = Button()
    var activa: Bool { didSet { if activa != oldValue { pintar() } } }

    private static let fuenteSistema = FontFamily("Segoe UI Variable, Segoe UI")
    private static let conMovimiento = UISettings().animationsEnabled

    private let e: EstiloMac
    private let halo: Halo
    private let borde = Border(), abajo = Border()
    private let nombre, pie, marca: TextBlock
    private let escala = CompositeTransform()
    private var encima = false

    /// `etiqueta`: lo que dice bajo el nombre; si no, su letra.
    init(_ tema: Theme, activa: Bool, etiqueta: String? = nil, encima: @escaping (Bool) -> Void = { _ in },
         elegir: @escaping () -> Void) {
        e = EstiloMac(tema: tema)
        halo = Halo(envolviendo: boton)
        self.activa = activa
        let e = e, sobre = e.sobrePestana
        nombre = EstiloMac.letra(tema.name, tamano: 12, peso: 700, color: sobre)
        pie = EstiloMac.letra(etiqueta ?? tema.fonts.first ?? "", tamano: 9.5, color: EstiloMac.pincel(e.tema.onTab, alfa: 0.7))
        marca = EstiloMac.icono(Glifo.completo, tamano: 13, color: sobre)

        let lineas = StackPanel()
        lineas.spacing = 2
        for linea in Theme.cardSample {
            let t = TextBlock()
            t.fontFamily = EstiloMac.fuenteMono
            t.fontSize = 10
            t.fontWeight = .init(weight: 500)
            for (texto, color) in linea {
                let trozo = Run()
                trozo.text = texto
                trozo.foreground = EstiloMac.pincel(e.tema[keyPath: color])
                t.inlines.append(trozo)
            }
            lineas.children.append(t)
        }
        // (en neón, el fondo y el borde los pinta el halo con el chaflán; en los demás, cada mitad con sus esquinas)
        let neon = e.tema.style == .neon, r = e.esquinas(0)
        let arriba = Border()
        arriba.padding = Thickness(left: 10, top: 10, right: 10, bottom: 10)
        arriba.child = lineas
        if !neon { arriba.background = e.fondo }
        arriba.cornerRadius = CornerRadius(topLeft: r, topRight: r, bottomRight: 0, bottomLeft: 0)
        let textos = StackPanel()
        textos.spacing = 1
        textos.children.append(nombre)
        textos.children.append(pie)
        abajo.child = PiezasExplorador.enFila([(.star, [textos]), (.auto, [marca])])
        abajo.background = e.pestana
        abajo.padding = Thickness(left: 10, top: 7, right: 10, bottom: 7)
        abajo.cornerRadius = CornerRadius(topLeft: 0, topRight: 0, bottomRight: r, bottomLeft: r)
        borde.isHitTestVisible = false
        borde.cornerRadius = EstiloMac.radio(r)
        let mitades = StackPanel(), contenido = Grid()
        mitades.children.append(arriba)
        mitades.children.append(abajo)
        contenido.children.append(mitades)
        contenido.children.append(borde)

        e.plano(boton, fijo: e.transparente)
        boton.name = BotonNeon.marca                             // (su halo es el suyo, no el de los botones)
        boton.padding = Thickness(left: 0, top: 0, right: 0, bottom: 0)
        boton.cornerRadius = EstiloMac.radio(r)
        boton.content = contenido
        ToolTipService.setToolTip(boton, tema.summary.isEmpty ? tema.name : tema.summary)
        AutomationProperties.setName(boton, tema.name)
        AutomationProperties.setAutomationId(boton, "Tema_\(tema.id)")
        vista.renderTransformOrigin = Point(x: 0.5, y: 0.5)
        vista.renderTransform = escala
        if neon { halo.chaflan(12, relleno: e.fondo) }
        boton.click.addHandler { _, _ in elegir() }
        boton.pointerEntered.addHandler { [weak self] _, _ in
            self?.señalar(true)
            encima(true)
        }
        boton.pointerExited.addHandler { [weak self] _, _ in
            self?.señalar(false)
            encima(false)
        }
        ponerLetra()
        pintar()
    }

    /// La letra de su tema: al cambiar la de la interfaz, `EstiloMac.cambiarFuente` se lleva por delante la que coincida.
    func ponerLetra() {
        nombre.fontFamily = AjustesTerminal.letra(de: e.tema)
        pie.fontFamily = Self.fuenteSistema
    }

    private func señalar(_ si: Bool) {
        encima = si
        pintar()
    }

    private func pintar() {
        let trazo = e.acento(alfa: activa ? 1 : (encima ? 0.7 : 0.15)), grosor = activa ? 2.0 : 1
        if e.tema.style == .neon {
            halo.trazo = trazo
            halo.grosor = grosor
            // (el trazo va centrado en la orilla, detrás: la mitad de abajo no lo tapa)
            abajo.margin = Thickness(left: grosor / 2, top: 0, right: grosor / 2, bottom: grosor / 2)
        } else {
            borde.borderBrush = trazo
            borde.borderThickness = Thickness(left: grosor, top: grosor, right: grosor, bottom: grosor)
        }
        marca.visibility = activa ? .visible : .collapsed
        AutomationProperties.setItemStatus(boton, activa ? L("elegido") : "")
        e.halo(para: halo, color: e.acento.color, opacidad: activa ? 0.6 : 0.35, radio: 10, esquinas: e.esquinas(0),
               encendido: activa || encima)
        let tamano = encima && Self.conMovimiento ? 1.02 : 1
        escala.scaleX = tamano
        escala.scaleY = tamano
    }
}

/// `ThemeGallery`: todos los temas por grupos. Pasar por encima = vista previa; clic = usarlo.
@MainActor
final class GaleriaTemas {
    let vista = StackPanel()
    var activo = "" { didSet { for f in fichas { f.tarjeta.activa = f.dato.tema.id == activo } } }

    private struct Dato: Equatable {
        let tema: Theme
        let etiqueta: String?
        let importado: Bool
    }

    private let encima: (String?) -> Void
    private let elegir: (String) -> Void
    private let quitar: ((String) -> Void)?
    private var fichas: [(hueco: Border, dato: Dato, tarjeta: TarjetaTema)] = []
    private var cabeceras: [(titulo: TextBlock, raya: Border, cuenta: TextBlock)] = []

    init(encima: @escaping (String?) -> Void, elegir: @escaping (String) -> Void, quitar: ((String) -> Void)? = nil) {
        (self.encima, self.elegir, self.quitar) = (encima, elegir, quitar)
        vista.spacing = 14
    }

    /// Con los colores a medida de cada uno, si los tiene: se ve como queda y lo dice. Sólo se rehacen las tarjetas que
    /// cambian (la que se está pulsando sigue siendo la misma).
    func enseñar(_ temas: [(theme: Theme, source: ThemeLibrary.Source)], colores: [String: [String: String]], activo: String) {
        let grupos = ThemeLibrary.grouped(temas) { $0.theme.group }.map { grupo, suyos in
            (grupo, suyos.map { t -> Dato in
                let capa = colores[t.theme.id].map { ThemeOverrides($0) }
                return Dato(tema: ThemeOverrides.effective(t.theme, capa, solid: true),
                            etiqueta: t.source.badge(custom: capa?.isEmpty == false), importado: t.source == .imported)
            })
        }
        let datos = grupos.flatMap(\.1)
        if datos.map(\.tema.id) == fichas.map(\.dato.tema.id), datos.map(\.tema.group) == fichas.map(\.dato.tema.group) {
            for (i, dato) in datos.enumerated() where dato != fichas[i].dato {
                let tarjeta = tarjeta(dato, activo)
                fichas[i].hueco.child = tarjeta.vista
                fichas[i] = (fichas[i].hueco, dato, tarjeta)
            }
        } else {
            montar(grupos, activo)
        }
        vestir()
        self.activo = activo
    }

    private func montar(_ grupos: [(String, [Dato])], _ activo: String) {
        vista.children.clear()
        (fichas, cabeceras) = ([], [])
        for (grupo, datos) in grupos {
            let titulo = EstiloMac.letra(ThemeLibrary.groupTitle(grupo), tamano: 10, peso: 700)
            titulo.characterSpacing = 250
            let raya = Border()
            raya.height = 1
            raya.verticalAlignment = .center
            let cuenta = EstiloMac.letra("\(datos.count)", tamano: 9.5)
            cabeceras.append((titulo, raya, cuenta))
            let cabecera = PiezasExplorador.enFila([(.auto, [titulo]), (.star, [raya]), (.auto, [cuenta])])
            cabecera.columnSpacing = 8
            vista.children.append(cabecera)
            let huecos = datos.map { dato -> Border in
                let hueco = Border(), tarjeta = tarjeta(dato, activo)
                hueco.child = tarjeta.vista
                fichas.append((hueco, dato, tarjeta))
                return hueco
            }
            vista.children.append(EstiloMac.cuadricula(huecos, columnas: 3, hueco: (12, 12)))
        }
    }

    /// Los colores del tema de ahora, en lo que no es de cada tarjeta.
    private func vestir() {
        let e = EstiloMac.actual
        for c in cabeceras {
            c.titulo.foreground = e.acento2
            c.raya.background = EstiloMac.pincel(e.tema.accent2, alfa: 0.25)
            c.cuenta.foreground = e.apagado
        }
        for f in fichas { f.tarjeta.ponerLetra() }
    }

    private func tarjeta(_ dato: Dato, _ activo: String) -> TarjetaTema {
        let id = dato.tema.id, nombre = dato.tema.name
        let t = TarjetaTema(dato.tema, activa: id == activo, etiqueta: dato.etiqueta,
                            encima: { [weak self] in self?.encima($0 ? id : nil) }, elegir: { [weak self] in self?.elegir(id) })
        t.boton.contextFlyout = MenuTema.alAbrir { [weak self] in
            var entradas: [MenuTema.Entrada] = [.orden(L("Usar «\(nombre)»")) { [weak self] in self?.elegir(id) }]
            if dato.importado, let quitar = self?.quitar { entradas.append(.orden(L("Quitar (importado)")) { quitar(id) }) }
            return entradas
        }
        return t
    }
}

/// `ThemePreview`: la app en pequeño con un tema (barra, botones, pestaña y salida resaltada).
@MainActor
final class VistaTema {
    var vista: Grid { halo.vista }
    private unowned let app: NetDeckWindows
    private let caja = Border()
    private let halo: Halo

    init(_ app: NetDeckWindows) {
        self.app = app
        halo = Halo(envolviendo: caja)
        caja.isHitTestVisible = false
        caja.cornerRadius = EstiloMac.radio(10)
        caja.borderThickness = Thickness(left: 1, top: 1, right: 1, bottom: 1)
    }

    func pintar(_ tema: Theme) {
        let e = EstiloMac(tema: tema), t = e.tema
        guardadas = []
        // (`letra` y `BotonNeon` toman la de la interfaz: mientras se monta, la de este tema)
        let deLaApp = EstiloMac.fuenteInterfaz
        EstiloMac.fuenteInterfaz = AjustesTerminal.letra(de: tema)
        defer { EstiloMac.fuenteInterfaz = deLaApp }

        let botones = [(L("Conectar"), Glifo.conectar, t.accent), (L("Contraseña"), Glifo.llave, t.accent),
                       (L("MultiExec"), Glifo.multiExec, t.warning)].enumerated().map { i, b -> FrameworkElement in
            let boton = BotonNeon(b.0, glifo: b.1, tinte: b.2, estilo: e, id: "Temas_Vista_\(i)")
            boton.boton.isTabStop = false
            boton.activo = i == 2
            guardadas.append(boton)
            return boton.vista
        }
        let nombre = e.marca()
        nombre.margin = Thickness(left: 0, top: 0, right: 14, bottom: 0)
        let reloj = EstiloMac.letra(t.clockText(), tamano: 11, peso: 700, color: e.acento)
        let fila = PiezasExplorador.enFila([(.star, [e.enLinea([nombre] + botones)]), (.auto, [reloj])])
        fila.margin = Thickness(left: 12, top: 0, right: 12, bottom: 0)
        let raya = Border(), luz = Border(), barra = Grid()
        raya.height = 1
        raya.verticalAlignment = .bottom
        raya.background = e.acento(alfa: 0.35)
        e.lineaNeon(luz, color: e.acento.color, orilla: .abajo)
        barra.height = 40
        barra.background = e.barra
        barra.cornerRadius = CornerRadius(topLeft: 9, topRight: 9, bottomRight: 0, bottomLeft: 0)
        for pieza in [fila, raya, luz] as [FrameworkElement] { barra.children.append(pieza) }

        let pestanas = e.enLinea([pestana("core-01", e.sobrePestana, e.pestana, e), pestana("bastion", e.acento2, e.panel(alfa: 0.6), e)],
                                 separacion: 4)
        pestanas.margin = Thickness(left: 8, top: 6, right: 8, bottom: 0)
        let base = Border(), zona = Grid()
        base.height = 2
        base.verticalAlignment = .bottom
        base.background = e.pestana
        zona.background = e.barra
        zona.children.append(pestanas)
        zona.children.append(base)

        let resaltado = app.configResaltado(para: t)
        caja.child = HojaConLista.enColumna([
            (barra, false), (zona, false),
            (MuestraResaltado.vista(HighlightSample.text, ajustes: app.settings, estilo: e, esquinas: 9,
                                    con: Highlighter(rules: resaltado.rules, palette: resaltado.palette), paleta: resaltado.palette), true),
        ])
        caja.background = e.fondo
        caja.borderBrush = e.acento(alfa: 0.5)
        e.halo(para: halo, color: e.acento.color, opacidad: 0.25, radio: 12, esquinas: 10)
    }

    private func pestana(_ texto: String, _ color: SolidColorBrush, _ fondo: SolidColorBrush, _ e: EstiloMac) -> FrameworkElement {
        let b = Border()
        b.child = EstiloMac.letra(texto, tamano: 11, peso: 600, color: color)
        b.height = 24
        b.padding = Thickness(left: 12, top: 0, right: 12, bottom: 0)
        guard let corte = e.chaflan else {
            b.background = fondo
            b.cornerRadius = EstiloMac.radio(e.esquinas())
            return b
        }
        let forma = Halo(envolviendo: b)
        forma.chaflan(corte, relleno: fondo)
        guardadas.append(forma)
        return forma.vista
    }

    /// (los botones y los chaflanes se pintan con lo que miden: hay que guardarlos hasta entonces)
    private var guardadas: [AnyObject] = []
}
