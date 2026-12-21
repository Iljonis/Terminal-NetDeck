import Foundation
import NetDeckCore
import struct WindowsFoundation.Point
import struct WindowsFoundation.Rect
import struct WindowsFoundation.Size
import WinUI

/// La portada del Mac (`Welcome`), sin pestañas: rótulo, conexión rápida, «Reabrir», sesiones y atajos.
final class Portada {
    let view = Grid()

    var alConectar: ((_ destino: String, _ salto: String) -> Void)?
    var alAbrir: ((SessionProfile) -> Void)?

    private let rejilla = ScrollViewer()
    private let destino = TextBox()
    private let sesionesZona = StackPanel()
    private let columna = StackPanel()
    private let caja = Border()
    private let filaRapida = Grid()
    // (los botones y halos, guardados: sus manejadores los miran como `weak`)
    private var botonSalto: BotonNeon?
    private var botonConectar: BotonNeon?
    private var botonReabrir: BotonNeon?
    private var haloCaja: Halo?
    private var halosFichas: [Halo] = []
    private var estilo = EstiloMac(tema: nil)
    private var sesiones: [SessionProfile] = []
    private var favoritas: Set<String> = []
    private var icono: ((SessionProfile) -> (String, SolidColorBrush))?
    private var salto = ""
    private var columnas = 4
    // (fijas: el envoltorio Swift de un control creado al pintar se libera enseguida y un manejador que lo guarde
    // como `weak` ya no lo encuentra; así se quedaba sin pintar la rejilla)
    private let capaCRT = Grid()
    private let atajosZona = StackPanel()
    private var crt = false

    init() {
        view.visibility = .collapsed
        for tipo in [GridUnitType.auto, .star, .auto, .auto] {
            let c = ColumnDefinition()
            c.width = GridLength(value: 1, gridUnitType: tipo)
            filaRapida.columnDefinitions.append(c)
        }
        filaRapida.columnSpacing = 10
        caja.child = filaRapida
        haloCaja = Halo(envolviendo: caja)
        destino.gotFocus.addHandler { [weak self] _, _ in self?.pintarCaja(conFoco: true) }
        destino.lostFocus.addHandler { [weak self] _, _ in self?.pintarCaja(conFoco: false) }
        AutomationProperties.setAutomationId(destino, "Portada_Destino")
        destino.textChanged.addHandler { [weak self] _, _ in
            guard let self else { return }
            botonConectar?.activo = !destino.text.isEmpty
            pintarSesiones()
        }
        destino.keyDown.addHandler { [weak self] _, args in
            guard let self, let args, args.key.rawValue == 13 else { return }
            args.handled = true
            conectar()
        }
        capaCRT.isHitTestVisible = false
        view.sizeChanged.addHandler { [weak self] _, args in
            guard let self, let args else { return }
            let ancho = Double(args.newSize.width)
            pintarCRT(ancho, Double(args.newSize.height))
            pintarAtajos(ancho)
            // (fichas de 200 como mínimo, con 12 de separación, en 900 como mucho)
            let caben = max(1, Int((min(ancho, 900) - 60 + 12) / 212))
            if caben != columnas { columnas = caben; pintarSesiones() }
        }
    }

    func enfocar() { _ = try? destino.focus(.programmatic) }

    /// Rehace la portada con el tema, las sesiones y lo que se pueda reabrir; lo escrito se conserva.
    func pintar(estilo: EstiloMac, sesiones: [SessionProfile], favoritas: Set<String>, crt: Bool,
                reabrir: (titulo: String, accion: () -> Void)?, icono: @escaping (SessionProfile) -> (String, SolidColorBrush)) {
        (self.estilo, self.sesiones, self.favoritas, self.icono) = (estilo, sesiones, favoritas, icono)
        let e = estilo, neon = e.tema.style == .neon
        // (la caja de texto y su fila son siempre las mismas, con lo escrito y el foco)
        columna.children.clear()
        view.children.clear()
        view.background = e.fondo

        // (un resplandor del acento desde arriba; sin RadialGradientBrush, que cerraba la app con el runtime incluido)
        let luz = Border()
        luz.isHitTestVisible = false
        let degradado = LinearGradientBrush()
        degradado.startPoint = Point(x: 0.5, y: 0)
        degradado.endPoint = Point(x: 0.5, y: 0.7)
        for (donde, alfa) in [(0.0, neon ? 0.16 : 0.08), (1.0, 0.0)] {
            let paso = GradientStop()
            paso.offset = donde
            paso.color = EstiloMac.pincel(e.tema.accent, alfa: alfa).color
            degradado.gradientStops.append(paso)
        }
        luz.background = degradado
        view.children.append(luz)
        self.crt = crt && neon
        view.children.append(capaCRT)
        pintarCRT(view.actualWidth, view.actualHeight)

        columna.spacing = 28
        columna.maxWidth = 900
        columna.padding = Thickness(left: 30, top: 40, right: 30, bottom: 40)
        columna.horizontalAlignment = .stretch

        let rotulo = StackPanel()
        rotulo.spacing = 14
        let nombre: FrameworkElement = neon ? banner(L("NETDECK")) : EstiloMac.letra(L("NetDeck"), tamano: 52, peso: 700, color: e.texto)
        nombre.horizontalAlignment = .center
        rotulo.children.append(nombre)
        let lema = EstiloMac.letra(neon ? L("TERMINAL NATIVO PARA INGENIEROS DE RED") : L("Terminal nativo para ingenieros de red"),
                                   tamano: neon ? 11 : 14, peso: 600, color: neon ? e.acento2 : e.apagado)
        lema.characterSpacing = neon ? 450 : 0
        lema.horizontalAlignment = .center
        rotulo.children.append(lema)
        columna.children.append(rotulo)
        conexionRapida()
        if let haloCaja { columna.children.append(haloCaja.vista) }
        botonReabrir = reabrir.map { BotonNeon($0.titulo, glifo: Glifo.recargar, tinte: e.tema.good, estilo: e,
                                               id: "Portada_Reabrir", accion: $0.accion) }
        if let botonReabrir {
            botonReabrir.vista.horizontalAlignment = .center
            columna.children.append(botonReabrir.vista)
        }
        sesionesZona.spacing = 10
        columna.children.append(sesionesZona)
        columna.children.append(atajosZona)
        pintarAtajos(view.actualWidth)
        rejilla.content = columna
        view.children.append(rejilla)
        pintarSesiones()
    }

    private func conectar() {
        let texto = destino.text
        guard !texto.trimmingCharacters(in: .whitespaces).isEmpty else { return }
        destino.text = ""
        alConectar?(texto, salto)
    }

    private func conexionRapida() {
        let e = estilo
        filaRapida.children.clear()
        let flecha = EstiloMac.icono(Glifo.flechaDerecha, tamano: 15, color: e.acento)
        destino.placeholderText = L("sesión · usuario@equipo[:puerto]")
        destino.fontSize = 16
        destino.verticalAlignment = .center
        destino.borderThickness = Thickness(left: 0, top: 0, right: 0, bottom: 0)
        for clave in ["TextControlBackground", "TextControlBackgroundPointerOver", "TextControlBackgroundFocused"] {
            _ = destino.resources.insert(clave, e.transparente)
        }
        let saltos = MenuFlyout()
        func opcion(_ titulo: String, _ valor: String) {
            let item = MenuFlyoutItem()
            item.text = titulo
            item.click.addHandler { [weak self] _, _ in
                self?.salto = valor
                self?.botonSalto?.rotular(self?.rotuloSalto ?? "")
            }
            saltos.items.append(item)
        }
        opcion(L("Directo"), "")
        saltos.items.append(MenuFlyoutSeparator())
        for p in sesiones { opcion("\u{27F5} \(p.displayName)", p.name) }
        let elegir = BotonNeon(rotuloSalto, glifo: Glifo.salto, tinte: e.tema.accent2, estilo: e, id: "Portada_Salto")
        elegir.boton.flyout = saltos
        let conectarBoton = BotonNeon(L("CONECTAR"), glifo: "\u{E751}", tinte: e.tema.accent, estilo: e,
                                      id: "Portada_Conectar") { [weak self] in self?.conectar() }
        conectarBoton.activo = !destino.text.isEmpty
        (botonSalto, botonConectar) = (elegir, conectarBoton)
        for (i, pieza) in [flecha as FrameworkElement, destino, elegir.vista, conectarBoton.vista].enumerated() {
            if i > 1 { pieza.verticalAlignment = .center }
            Grid.setColumn(pieza, Int32(i))
            filaRapida.children.append(pieza)
        }
        caja.height = 54
        caja.padding = Thickness(left: 16, top: 0, right: 16, bottom: 0)
        caja.cornerRadius = EstiloMac.radio(10)
        caja.background = e.panel(alfa: 0.75)
        caja.borderThickness = Thickness(left: 1, top: 1, right: 1, bottom: 1)
        pintarCaja(conFoco: destino.focusState != .unfocused)
    }

    /// El borde y el brillo de la caja, más fuertes con el foco (el `shadow` de `quickConnect` del Mac).
    private func pintarCaja(conFoco: Bool) {
        let e = estilo
        caja.borderBrush = e.acento(alfa: conFoco ? 0.9 : 0.35)
        // (14 aros: con un radio tan grande, los 6 de siempre se ven como franjas)
        haloCaja?.pintar(e.acento.color, aros: NeonGlow.rings(radius: e.halo(14), opacity: conFoco ? 0.45 : 0.15, count: 14),
                         esquinas: 10)
    }

    private var rotuloSalto: String { salto.isEmpty ? L("directo") : "\u{27F5} \(salto)" }

    private func pintarSesiones() {
        sesionesZona.children.clear()
        halosFichas = []
        let e = estilo
        let q = destino.text.trimmingCharacters(in: .whitespaces).lowercased()
        let coinciden = q.isEmpty ? sesiones : sesiones.filter { p in
            [p.displayName, p.name, p.endpoint.description].contains { $0.lowercased().contains(q) }
        }
        let fichas = Array(coinciden.prefix(12))
        guard !fichas.isEmpty else { return }
        let titulo = EstiloMac.letra(destino.text.isEmpty ? L("SESIONES") : L("COINCIDEN"), tamano: 10, peso: 700, color: e.apagado)
        titulo.characterSpacing = 300
        sesionesZona.children.append(titulo)
        let cuadricula = Grid()
        cuadricula.columnSpacing = 12
        cuadricula.rowSpacing = 12
        for _ in 0..<columnas {
            let c = ColumnDefinition()
            c.width = GridLength(value: 1, gridUnitType: .star)
            cuadricula.columnDefinitions.append(c)
        }
        for (i, perfil) in fichas.enumerated() {
            if i % columnas == 0 {
                let fila = RowDefinition()
                fila.height = GridLength(value: 1, gridUnitType: .auto)
                cuadricula.rowDefinitions.append(fila)
            }
            let ficha = ficha(perfil)
            Grid.setRow(ficha, Int32(i / columnas))
            Grid.setColumn(ficha, Int32(i % columnas))
            cuadricula.children.append(ficha)
        }
        sesionesZona.children.append(cuadricula)
    }

    /// Como una fila de la lista de sesiones: icono y color del tipo, ★, usuario@equipo y su carpeta.
    private func ficha(_ perfil: SessionProfile) -> FrameworkElement {
        let e = estilo
        let cabecera = StackPanel()
        cabecera.orientation = .horizontal
        cabecera.spacing = 7
        if let marca = icono?(perfil) { cabecera.children.append(EstiloMac.icono(marca.0, tamano: 12, color: marca.1)) }
        cabecera.children.append(EstiloMac.letra(perfil.displayName, tamano: 13, peso: 700, color: e.texto))
        if favoritas.contains(perfil.name) { cabecera.children.append(EstiloMac.icono(Glifo.estrella, tamano: 9, color: e.aviso)) }
        let cuerpo = StackPanel()
        cuerpo.spacing = 6
        cuerpo.children.append(cabecera)
        let donde = switch perfil.transport {
        case .serial: perfil.serial?.device ?? L("Serie")
        case .local: L("Este equipo")
        default: perfil.endpoint.description
        }
        cuerpo.children.append(EstiloMac.letra(donde, tamano: 10.5, color: e.apagado))
        if let grupo = perfil.group {
            let ruta = GroupTree.components(grupo).map { L(nombre: $0) }.joined(separator: " \u{203A} ")
            let carpeta = StackPanel()
            carpeta.orientation = .horizontal
            carpeta.spacing = 4
            carpeta.children.append(EstiloMac.icono(Glifo.carpeta, tamano: 8.5, color: e.acento))
            carpeta.children.append(EstiloMac.letra(ruta, tamano: 9.5, peso: 600, color: e.acento))
            cuerpo.children.append(carpeta)
        }
        let b = Button()
        b.content = cuerpo
        b.horizontalAlignment = .stretch
        b.verticalAlignment = .stretch
        b.horizontalContentAlignment = .left
        b.verticalContentAlignment = .top
        b.padding = Thickness(left: 12, top: 12, right: 12, bottom: 12)
        // (en neón, chaflán y brillo al pasar el ratón: el relleno y el borde los pinta el halo, detrás del botón)
        let neon = e.tema.style == .neon
        b.cornerRadius = EstiloMac.radio(neon ? 0 : 10)
        b.background = neon ? e.transparente : e.panel(alfa: 0.55)
        b.borderBrush = e.acento(alfa: 0.2)
        let grueso = neon ? 0.0 : 1.0
        b.borderThickness = Thickness(left: grueso, top: grueso, right: grueso, bottom: grueso)
        EstiloMac.conservarColores(b, encima: neon ? e.transparente : e.panel(alfa: 0.95),
                                   pulsado: e.acento(alfa: 0.3), borde: e.acento(alfa: 0.9))
        AutomationProperties.setName(b, perfil.displayName)
        AutomationProperties.setAutomationId(b, "Portada_Sesion")
        ToolTipService.setToolTip(b, perfil.summary ?? perfil.endpoint.description)
        b.click.addHandler { [weak self] _, _ in self?.alAbrir?(perfil) }
        guard neon else { return b }
        let halo = Halo(envolviendo: b)
        halo.trazo = e.acento(alfa: 0.2)
        halo.chaflan(12, relleno: e.panel(alfa: 0.55))
        halosFichas.append(halo)
        b.pointerEntered.addHandler { [weak self, weak halo] _, _ in self?.pintarFicha(halo, encima: true) }
        b.pointerExited.addHandler { [weak self, weak halo] _, _ in self?.pintarFicha(halo, encima: false) }
        return halo.vista
    }

    private func pintarFicha(_ halo: Halo?, encima: Bool) {
        guard let halo else { return }
        let e = estilo
        halo.relleno = e.panel(alfa: encima ? 0.95 : 0.55)
        halo.trazo = e.acento(alfa: encima ? 0.9 : 0.2)
        halo.pintar(e.acento.color, aros: NeonGlow.rings(radius: e.halo(10), opacity: encima ? 0.4 : 0), esquinas: 0)
    }

    /// En una fila, como en el Mac; con las teclas de Windows no siempre caben y siguen en la de debajo.
    private func pintarAtajos(_ total: Double) {
        atajosZona.children.clear()
        atajosZona.spacing = 8
        let e = estilo
        let disponible = min(total > 0 ? total : 900, 900) - 60
        var fila = StackPanel()
        var ocupado = 0.0
        for (tecla, que) in [(L("Ctrl+Mayús+K"), L("Conectar")), (L("Ctrl+Mayús+T"), L("Terminal local")),
                             (L("Ctrl+Mayús+L"), L("Listas")), (L("Ctrl+Mayús+V"), L("Pegado seguro")),
                             (L("Ctrl+Mayús+M"), L("MultiExec")), (L("Esc"), L("Cancelar")), ("Ctrl+,", L("Ajustes"))] {
            let par = StackPanel()
            par.orientation = .horizontal
            par.spacing = 5
            par.children.append(EstiloMac.letra(tecla, tamano: 10, peso: 700, color: e.acento))
            par.children.append(EstiloMac.letra(que, tamano: 10, color: e.apagado))
            let marco = Border()
            marco.child = par
            marco.padding = Thickness(left: 8, top: 4, right: 8, bottom: 4)
            marco.cornerRadius = EstiloMac.radio(5)
            marco.borderThickness = Thickness(left: 1, top: 1, right: 1, bottom: 1)
            marco.borderBrush = e.panel
            try? marco.measure(Size(width: 10000, height: 100))
            let ancho = Double(marco.desiredSize.width)
            if ocupado == 0 || ocupado + 8 + ancho > disponible {
                fila = StackPanel()
                fila.orientation = .horizontal
                fila.spacing = 8
                fila.horizontalAlignment = .center
                atajosZona.children.append(fila)
                ocupado = ancho
            } else {
                ocupado += 8 + ancho
            }
            fila.children.append(marco)
        }
    }

    /// El rótulo de píxeles (`Banner.grid`, 5×5), con el leve desfase cromático del Mac.
    private func banner(_ texto: String) -> Canvas {
        let celda = 11.0
        let malla = Banner.grid(texto)
        let lienzo = Canvas()
        lienzo.width = Double(malla.first?.count ?? 0) * celda + 3
        lienzo.height = 5 * celda
        func pixeles(_ dx: Double) -> WinUI.Path {
            let grupo = GeometryGroup()
            grupo.fillRule = .nonzero
            for (y, fila) in malla.enumerated() {
                for (x, encendido) in fila.enumerated() where encendido {
                    grupo.children.append(rect(Double(x) * celda + dx, Double(y) * celda, celda - 2, celda - 2))
                }
            }
            let dibujo = WinUI.Path()
            dibujo.data = grupo
            return dibujo
        }
        // (el brillo del Mac, sombra de radio 12: cada capa es un trazo redondeado alrededor de todos los píxeles)
        for capa in NeonGlow.layers(radius: estilo.halo(12), opacity: 0.75, count: 12) {
            let dibujo = pixeles(0)
            dibujo.stroke = EstiloMac.pincel(estilo.tema.accent, alfa: capa.alpha)
            dibujo.strokeThickness = 2 * (capa.inner + capa.width)
            dibujo.strokeLineJoin = .round
            lienzo.children.append(dibujo)
        }
        for (pincel, dx) in [(EstiloMac.pincel(estilo.tema.accent2, alfa: 0.55), -3.0), (estilo.acento, 0.0)] {
            let dibujo = pixeles(dx)
            dibujo.fill = pincel
            lienzo.children.append(dibujo)
        }
        AutomationProperties.setName(lienzo, texto)
        return lienzo
    }

    /// La rejilla en perspectiva y las líneas de barrido (`GridBackground` del Mac).
    private func pintarCRT(_ ancho: Double, _ alto: Double) {
        capaCRT.children.clear()
        guard crt, ancho > 0, alto > 0 else { return }
        let horizonte = alto * 0.55
        for i in 0..<14 {
            let y = horizonte + pow(Double(i) / 13, 1.8) * (alto - horizonte)
            capaCRT.children.append(linea((0, y), (ancho, y), alfa: 0.05 + 0.10 * Double(i) / 13))
        }
        for i in -12...12 {
            capaCRT.children.append(linea((ancho / 2 + Double(i) * 18, horizonte), (ancho / 2 + Double(i) * ancho / 10, alto), alfa: 0.10))
        }
        let barrido = GeometryGroup()
        barrido.fillRule = .nonzero
        for y in stride(from: 0.0, to: alto, by: 3) { barrido.children.append(rect(0, y, ancho, 1)) }
        let dibujo = WinUI.Path()
        dibujo.data = barrido
        dibujo.fill = EstiloMac.pincel(RGB.black, alfa: 0.18)
        capaCRT.children.append(dibujo)
    }

    private func linea(_ desde: (Double, Double), _ hasta: (Double, Double), alfa: Double) -> WinUI.Path {
        let figura = PathFigure()
        figura.startPoint = Point(x: Float(desde.0), y: Float(desde.1))
        let tramo = LineSegment()
        tramo.point = Point(x: Float(hasta.0), y: Float(hasta.1))
        figura.segments.append(tramo)
        let geometria = PathGeometry()
        geometria.figures.append(figura)
        let trazo = WinUI.Path()
        trazo.data = geometria
        trazo.stroke = EstiloMac.pincel(estilo.tema.accent2, alfa: alfa)
        trazo.strokeThickness = 1
        return trazo
    }

    private func rect(_ x: Double, _ y: Double, _ ancho: Double, _ alto: Double) -> RectangleGeometry {
        let r = RectangleGeometry()
        r.rect = Rect(x: Float(x), y: Float(y), width: Float(ancho), height: Float(alto))
        return r
    }
}
