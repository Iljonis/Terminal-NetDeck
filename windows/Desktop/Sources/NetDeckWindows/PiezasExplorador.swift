import Foundation
import NetDeckCore
import struct WindowsFoundation.Size
import WinUI

/// Las piezas del explorador SFTP/FTP que sólo pintan, con las medidas y colores del Mac (`RemoteBrowserView`): filas,
/// cabecera, migas de la ruta y los avisos de «conectando» y «sin conexión». El estado y las acciones, en
/// `ExploradorSFTP`; qué filas salen y con qué icono, en `RemoteListing` (núcleo).
/// no verificado en Windows
enum PiezasExplorador {
    /// Una fila pintada: lo que cambia al elegirla, al pasar el ratón o con algo arrastrado encima.
    final class Fila {
        let borde = Border()
        let entry: RemoteEntry
        /// Sólo las carpetas: el borde de «aquí se puede soltar».
        fileprivate(set) var marco: Border?
        fileprivate let nombre: TextBlock
        fileprivate let celdas: Grid
        fileprivate let impar: Bool
        fileprivate var brillo: Border?

        fileprivate init(_ entry: RemoteEntry, _ celdas: Grid, _ nombre: TextBlock, impar: Bool) {
            (self.entry, self.celdas, self.nombre, self.impar) = (entry, celdas, nombre, impar)
        }
    }

    /// Qué columnas lleva la lista según su ancho (`ExplorerColumns.fit`, núcleo, como el Mac) y si es el panel del lado
    /// del terminal, que estrecha el tamaño.
    struct Columnas: Equatable {
        let visibles: ExplorerColumns
        let compacto: Bool
        /// Ancho de la columna de la fecha: con su hueco delante si no van Permisos ni Propietario entre medias.
        var anchoFecha: Double { ExplorerColumns.modifiedWidth + (visibles.permissions ? 0 : ExplorerColumns.modifiedGap) }
        var indiceFecha: Int32 { visibles.permissions ? 5 : 3 }
    }

    /// Una columna de la cabecera: sin `clave` no ordena (propietario, como en el Mac).
    private struct Columna {
        let titulo: String
        let clave: RemoteListing.SortKey?
        let indice: Int32
        var derecha = false
    }

    /// Las columnas del Mac: icono y nombre, tamaño, permisos (104 + 14 de margen), propietario (120 + 10) y fecha.
    static func rejilla(_ columnas: Columnas) -> Grid {
        let g = Grid()
        var anchos: [Double?] = [20, nil]
        if columnas.visibles.size { anchos.append(columnas.compacto ? 70 : ExplorerColumns.sizeWidth) }
        if columnas.visibles.permissions { anchos += [118, 130] }
        if columnas.visibles.modified { anchos.append(columnas.anchoFecha) }
        for ancho in anchos {
            let c = ColumnDefinition()
            c.width = ancho.map { GridLength(value: $0, gridUnitType: .pixel) } ?? GridLength(value: 1, gridUnitType: .star)
            g.columnDefinitions.append(c)
        }
        return g
    }

    /// Una fila de columnas (`auto` o `star`) con lo que va en cada una: las barras de iconos, de ruta y el pie.
    static func enFila(_ columnas: [(ancho: GridUnitType, piezas: [FrameworkElement])]) -> Grid {
        let g = Grid()
        for (i, columna) in columnas.enumerated() {
            let c = ColumnDefinition()
            c.width = GridLength(value: 1, gridUnitType: columna.ancho)
            g.columnDefinitions.append(c)
            for pieza in columna.piezas {
                Grid.setColumn(pieza, Int32(i))
                g.children.append(pieza)
            }
        }
        return g
    }

    /// Los textos de una fila de columnas `star`, como en un `HStack` del Mac: cada columna llega hasta lo que ocupa el suyo
    /// (`anchos`) y, si no caben todos, ceden a partes iguales y acaban en «…»; en una `auto` se salían del panel. `hueco`: la
    /// que se queda lo que sobre y la primera que cede.
    static func repartir(_ fila: Grid, _ anchos: [Int: Double], hueco: Int? = nil) {
        // (+1: que el redondeo al píxel no le quite una letra a un texto que cabe)
        for (i, ancho) in anchos { fila.columnDefinitions[i]?.maxWidth = ancho == 0 ? 0 : ancho + 1 }
        if let hueco { fila.columnDefinitions[hueco]?.width = GridLength(value: 0.001, gridUnitType: .star) }
    }

    /// Uno o dos botones en el centro, con 8 entre ellos: si no caben, ceden también como en el Mac.
    static func botones(_ lista: [BotonNeon]) -> Grid {
        let fila = enFila([(.star, [])] + lista.map { (.star, [$0.vista]) } + [(.star, [])])
        var anchos: [Int: Double] = [:]
        for (i, boton) in lista.enumerated() {
            // (+5: al medir, WinUI redondea hacia abajo en cada nivel. Pegados uno al otro, eso que sobra queda por fuera)
            boton.vista.horizontalAlignment = lista.count == 1 ? .center : (i == 0 ? .right : .left)
            boton.vista.margin = Thickness(left: 4, top: 0, right: 4, bottom: 0)
            anchos[i + 1] = BotonNeon.ancho(boton.titulo, EstiloMac.actual) + 8 + 5
        }
        repartir(fila, anchos, hueco: 0)
        repartir(fila, [:], hueco: lista.count + 1)
        return fila
    }

    /// La raya vertical entre grupos de iconos.
    static func separador() -> FrameworkElement {
        let s = Border()
        s.width = 1
        s.height = 20
        s.margin = Thickness(left: 2, top: 0, right: 2, bottom: 0)
        s.background = EstiloMac.actual.panel
        s.verticalAlignment = .center
        return s
    }

    static func texto(_ s: String, mono tamano: Double, peso: UInt16 = 400, color: SolidColorBrush) -> TextBlock {
        let t = EstiloMac.letra(s, tamano: tamano, peso: peso, color: color)
        t.fontFamily = EstiloMac.fuenteMono
        return t
    }

    /// Cabecera de 24: MAYÚSCULAS de 10 en negrita y `acento2`; clic en una columna, ordenar por ella.
    static func cabecera(_ orden: RemoteListing.SortKey, ascendente: Bool, _ tipo: Columnas, alOrdenar: @escaping (RemoteListing.SortKey) -> Void) -> Grid {
        let e = EstiloMac.actual
        let g = rejilla(tipo)
        var columnas = [Columna(titulo: L("Nombre"), clave: .name, indice: 0)]
        if tipo.visibles.size { columnas.append(Columna(titulo: L("Tamaño"), clave: .size, indice: 2, derecha: true)) }
        if tipo.visibles.permissions {
            columnas += [Columna(titulo: L("Permisos"), clave: .permissions, indice: 3),
                         Columna(titulo: L("Propietario"), clave: nil, indice: 4)]
        }
        if tipo.visibles.modified {
            columnas.append(Columna(titulo: L("Modificado"), clave: .modified, indice: tipo.indiceFecha))
        }
        for columna in columnas {
            let contenido = StackPanel()
            contenido.orientation = .horizontal
            contenido.spacing = 3
            contenido.horizontalAlignment = columna.derecha ? .right : .left
            let titulo = EstiloMac.letra(columna.titulo.uppercased(), tamano: 10, peso: 700, color: e.acento2)
            titulo.characterSpacing = e.espaciado(10, e.tema.titleTracking / 2)
            contenido.children.append(titulo)
            if let clave = columna.clave, orden == clave {
                contenido.children.append(EstiloMac.icono(ascendente ? Glifo.flechaArriba : Glifo.flechaAbajo,
                                                          tamano: 8, color: e.acento2))
            }
            var celda: FrameworkElement = contenido
            if let clave = columna.clave {
                let b = Button()
                e.plano(b)
                b.minHeight = 0
                b.height = 22
                b.padding = Thickness(left: 0, top: 0, right: 0, bottom: 0)
                b.content = contenido
                EstiloMac.conservarColores(b, encima: e.transparente, pulsado: e.acento(alfa: 0.12))
                AutomationProperties.setName(b, columna.titulo)
                b.click.addHandler { _, _ in alOrdenar(clave) }
                celda = b
            }
            if columna.indice == 3 { celda.margin = Thickness(left: 14, top: 0, right: 0, bottom: 0) }   // (permisos o fecha)
            Grid.setColumn(celda, columna.indice)
            if columna.indice == 0 { Grid.setColumnSpan(celda, 2) }
            g.children.append(celda)
        }
        return g
    }

    /// Las carpetas de la ruta en mono 12: la última en negrita y `acento`, las «/» en `apagado`.
    static func migas(_ ruta: String, alElegir: @escaping (String) -> Void,
                      preparar: (Button, String) -> Void = { _, _ in }) -> [FrameworkElement] {
        let e = EstiloMac.actual
        var out: [FrameworkElement] = []
        for (i, miga) in RemotePath.breadcrumbs(ruta).enumerated() {
            if i > 1 { out.append(texto("/", mono: 12, color: e.apagado)) }
            let ultima = miga.path == ruta
            let b = Button()
            e.plano(b)
            b.minHeight = 0
            b.minWidth = 0
            b.height = 22
            b.padding = Thickness(left: 5, top: 0, right: 5, bottom: 0)
            let nombre = texto(miga.name, mono: 12, peso: ultima ? 700 : 400, color: ultima ? e.acento : e.texto)
            b.content = nombre
            b.pointerEntered.addHandler { _, _ in nombre.foreground = e.acento }
            b.pointerExited.addHandler { _, _ in nombre.foreground = ultima ? e.acento : e.texto }
            EstiloMac.conservarColores(b, encima: e.acento(alfa: 0.12), pulsado: e.acento(alfa: 0.2))
            AutomationProperties.setName(b, miga.path)
            let destino = miga.path
            b.click.addHandler { _, _ in alElegir(destino) }
            preparar(b, destino)                                // (se puede soltar en ella)
            out.append(b)
        }
        return out
    }

    /// El ▸ de una carpeta del árbol: desplegada (▾), leyéndose (reloj) y qué hacer al pulsarlo.
    struct Plegable {
        let abierta: Bool
        let cargando: Bool
        let alternar: () -> Void
    }

    /// Las celdas de una fila (mono 11.5; el nombre, 12 y en seminegrita si es carpeta; lo secundario, `apagado`). Como el
    /// Mac: ▸ (carpetas, 14), icono (18) y nombre, con 16 de sangría por nivel del árbol.
    static func fila(_ entry: RemoteEntry, ruta: String, _ tipo: Columnas, nivel: Int, plegable: Plegable?, impar: Bool) -> Fila {
        let e = EstiloMac.actual
        let grid = rejilla(tipo)
        let cabeza = Grid()
        for ancho in [14.0, 20.0, nil] {
            let c = ColumnDefinition()
            c.width = ancho.map { GridLength(value: $0, gridUnitType: .pixel) } ?? GridLength(value: 1, gridUnitType: .star)
            cabeza.columnDefinitions.append(c)
        }
        cabeza.margin = Thickness(left: Double(nivel) * 16, top: 0, right: 0, bottom: 0)
        if let plegable {
            let flecha = EstiloMac.icono(plegable.cargando ? Glifo.espera : plegable.abierta ? Glifo.flechaAbajo : Glifo.flechaDerecha,
                                         tamano: 9, color: e.apagado)
            flecha.width = 14
            flecha.verticalAlignment = .center
            AutomationProperties.setName(flecha, plegable.abierta ? L("Plegar") : L("Desplegar aquí"))
            flecha.tapped.addHandler { _, args in
                args?.handled = true                    // (no elige la fila)
                plegable.alternar()
            }
            flecha.doubleTapped.addHandler { _, args in args?.handled = true }
            cabeza.children.append(flecha)
        }
        let icono = EstiloMac.icono(glifo(entry), tamano: 12, color: color(entry, e))
        icono.horizontalAlignment = .left
        icono.verticalAlignment = .center
        let nombre = texto(entry.name, mono: 12, peso: entry.isDirectory ? 600 : 400, color: entry.isDirectory ? e.acento2 : e.texto)
        nombre.verticalAlignment = .center
        Grid.setColumn(icono, 1)
        let huecoNombre = e.recortado(nombre, porElCentro: true)
        ToolTipService.setToolTip(huecoNombre, ruta)
        Grid.setColumn(huecoNombre, 2)
        cabeza.children.append(icono)
        cabeza.children.append(huecoNombre)
        Grid.setColumnSpan(cabeza, 2)
        let size = texto(entry.isDirectory ? "\u{2014}" : entry.size.map(RemoteListing.size) ?? "?", mono: 11.5, color: e.texto)
        size.horizontalAlignment = .right
        grid.children.append(cabeza)                    // (columnas 0 y 1)
        var celdas: [FrameworkElement] = tipo.visibles.size ? [size] : []
        if tipo.visibles.permissions {
            let permisos = texto(entry.permissionString, mono: 11.5, color: e.apagado)
            permisos.margin = Thickness(left: 14, top: 0, right: 0, bottom: 0)
            let dueno = texto([entry.owner, entry.group].compactMap { $0 }.joined(separator: ":"), mono: 11.5, color: e.apagado)
            dueno.margin = Thickness(left: 0, top: 0, right: 10, bottom: 0)
            celdas += [permisos, dueno]
        }
        if tipo.visibles.modified {
            let fecha = texto(entry.modified.map { fechas.string(from: $0) } ?? "", mono: 11.5, color: e.apagado)
            if !tipo.visibles.permissions { fecha.margin = Thickness(left: ExplorerColumns.modifiedGap, top: 0, right: 0, bottom: 0) }
            celdas.append(fecha)
        }
        for (index, cell) in celdas.enumerated() {
            Grid.setColumn(cell, Int32(index + 2))
            grid.children.append(cell)
        }
        let fila = Fila(entry, grid, nombre, impar: impar)
        if entry.isDirectory {
            let marco = encima(de: grid)
            marco.borderBrush = e.acento
            marco.borderThickness = Thickness(left: 1.5, top: 1.5, right: 1.5, bottom: 1.5)
            marco.cornerRadius = EstiloMac.radio(4)
            marco.visibility = .collapsed
            fila.marco = marco
        }
        fila.borde.child = grid
        fila.borde.height = 24
        fila.borde.padding = Thickness(left: 8, top: 0, right: 10, bottom: 0)   // (+2 de la raya de la elegida: 10, como el Mac)
        fila.borde.borderThickness = Thickness(left: 2, top: 0, right: 0, bottom: 0)
        ToolTipService.setToolTip(fila.borde, ruta)
        AutomationProperties.setAutomationId(fila.borde, "SFTP_Fila_\(entry.name)")
        AutomationProperties.setName(fila.borde, entry.name)
        return fila
    }

    /// Una capa que cubre la fila entera (con sus márgenes) y no recibe el ratón.
    private static func encima(de celdas: Grid) -> Border {
        let capa = Border()
        capa.isHitTestVisible = false
        capa.margin = Thickness(left: -10, top: 0, right: -10, bottom: 0)
        Grid.setColumnSpan(capa, 6)
        celdas.children.append(capa)
        return capa
    }

    /// Fondo de una fila (como el Mac): elegida, acento al 16 % con la raya a la izquierda; con el ratón, al 7 %;
    /// si no, cebra del panel al 18 %.
    static func pintar(_ fila: Fila, elegida: Bool, encima: Bool) {
        let e = EstiloMac.actual
        fila.borde.background = elegida ? e.acento(alfa: 0.16) : encima ? e.acento(alfa: 0.07)
            : fila.impar ? e.panel(alfa: 0.18) : e.transparente       // (transparente pero con clic)
        fila.borde.borderBrush = elegida ? e.acento : e.transparente
        fila.nombre.foreground = elegida ? e.acento : fila.entry.isDirectory ? e.acento2 : e.texto
        if elegida, e.brilla, fila.brillo == nil {              // (el halo de la raya, sólo en la que se elige)
            let brillo = Self.encima(de: fila.celdas)
            e.lineaNeon(brillo, color: e.acento.color, opacidad: 1, radio: 4, grosor: 2, orilla: .izquierda)
            brillo.margin.left -= 10
            fila.brillo = brillo
        }
        fila.brillo?.visibility = elegida ? .visible : .collapsed
    }

    /// «Carpeta vacía» o, con filtro, «Nada coincide con «…»», centrado en la lista.
    static func vacio(filtro q: String) -> TextBlock {
        let t = EstiloMac.letra(q.isEmpty ? L("Carpeta vacía") : L("Nada coincide con «\(q)»"), tamano: 12, color: EstiloMac.actual.apagado)
        t.horizontalAlignment = .center
        t.margin = Thickness(left: 30, top: 30, right: 30, bottom: 30)
        return t
    }

    /// Conectando: icono, reloj de espera y «Conectando a …». (Sin ProgressRing: es de Microsoft.UI.Xaml.Controls, como el
    /// RadialGradientBrush que tumbaba la app con el runtime incluido.)
    static func conectando(_ etiqueta: String) -> [FrameworkElement] {
        let e = EstiloMac.actual
        return [EstiloMac.icono(Glifo.antena, tamano: 34, color: e.acento2), EstiloMac.icono(Glifo.espera, tamano: 16, color: e.acento),
                EstiloMac.letra(L("Conectando a \(etiqueta)…"), tamano: 13, color: e.texto)]
    }

    /// Sin conexión: icono, «No se ha podido conectar» y el motivo.
    static func fallo(_ motivo: String) -> [FrameworkElement] {
        let e = EstiloMac.actual
        let t = e.parrafo(motivo, tamano: 11.5, apagado: true)      // (el motivo entero, en líneas)
        t.fontFamily = EstiloMac.fuenteMono
        t.textAlignment = .center
        t.maxWidth = 560
        t.isTextSelectionEnabled = true
        AutomationProperties.setAutomationId(t, "SFTP_Motivo")
        return [EstiloMac.icono(Glifo.conectar, tamano: 34, color: e.mal),
                EstiloMac.letra(L("No se ha podido conectar"), tamano: 14, peso: 700, color: e.texto), t]
    }

    /// La tarjeta de la contraseña de FTP y la del MD5: icono, título y una línea debajo; luego, lo suyo.
    static func tarjeta(_ glifo: String, color: SolidColorBrush, titulo: TextBlock, detalle: FrameworkElement, _ resto: [FrameworkElement],
                        ancho: Double) -> FrameworkElement {
        let e = EstiloMac.actual
        let textos = StackPanel(), pila = StackPanel(), caja = Border()
        textos.spacing = 3
        textos.children.append(titulo)
        textos.children.append(detalle)
        let dibujo = EstiloMac.icono(glifo, tamano: 20, color: color)
        dibujo.verticalAlignment = .center
        dibujo.margin = Thickness(left: 0, top: 0, right: 10, bottom: 0)
        pila.spacing = 12
        for pieza in [enFila([(.auto, [dibujo]), (.star, [textos])])] + resto { pila.children.append(pieza) }
        caja.child = pila
        caja.maxWidth = ancho
        caja.padding = Thickness(left: 20, top: 20, right: 20, bottom: 20)
        caja.background = EstiloMac.pincel(e.tema.bar.opaque)
        caja.borderBrush = e.acento(alfa: 0.4)
        caja.borderThickness = Thickness(left: 1, top: 1, right: 1, bottom: 1)
        caja.cornerRadius = EstiloMac.radio(e.esquinas(8))
        let halo = Halo(envolviendo: caja)
        e.halo(para: halo, color: e.acento.color, opacidad: 0.3, radio: 12, esquinas: e.esquinas(8))
        halo.vista.verticalAlignment = .center
        halo.vista.horizontalAlignment = .center
        return halo.vista
    }

    /// La barra de lo hecho (`NeonProgress` del Mac): 4 px, el fondo del panel y lo hecho de su color. Dos columnas
    /// proporcionales, sin medir el ancho.
    final class Progreso {
        let vista = Grid()
        private let lleno = ColumnDefinition(), vacio = ColumnDefinition(), relleno = Border()

        init() {
            vista.height = 4
            vista.columnDefinitions.append(lleno)
            vista.columnDefinitions.append(vacio)
            let pista = Border()
            pista.cornerRadius = EstiloMac.radio(2)
            pista.background = EstiloMac.actual.panel(alfa: 0.7)
            Grid.setColumnSpan(pista, 2)
            relleno.cornerRadius = EstiloMac.radio(2)
            relleno.minWidth = 2
            vista.children.append(pista)
            vista.children.append(relleno)
        }

        func pintar(_ parte: Double, _ color: SolidColorBrush) {
            let parte = min(1, max(0, parte))
            lleno.width = GridLength(value: parte, gridUnitType: .star)
            vacio.width = GridLength(value: 1 - parte, gridUnitType: .star)
            relleno.background = color
        }
    }

    private static func glifo(_ entry: RemoteEntry) -> String {
        switch RemoteListing.icon(for: entry) {       // (el tipo lo decide el núcleo, igual que en el Mac)
        case .folder: Glifo.carpeta
        case .folderLink: Glifo.carpetaAbierta
        case .link: Glifo.enlace
        case .other: Glifo.desconocido
        case .text: Glifo.documento
        case .archive: Glifo.paquete
        case .code: Glifo.codigo
        case .file: Glifo.documento
        }
    }

    private static func color(_ entry: RemoteEntry, _ e: EstiloMac) -> SolidColorBrush {
        switch entry.kind {
        case .directory: e.acento2
        case .link: e.especial
        case .other: e.apagado
        case .file: e.bien
        }
    }

    private static let fechas: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM-dd HH:mm"
        return f
    }()
}

extension EstiloMac {
    /// Lo que ocupa un texto en una línea, sin ponerlo en pantalla.
    static func ancho(de texto: String, tamano: Double, peso: UInt16) -> Double {
        ancho(letra(texto, tamano: tamano, peso: peso))
    }

    /// Lo mismo, de una pieza ya hecha que aún no está en pantalla.
    static func ancho(_ pieza: FrameworkElement) -> Double {
        try? pieza.measure(Size(width: 10000, height: 100))
        return Double(pieza.desiredSize.width)
    }
}

extension BotonNeon {
    /// Lo que ocupa el botón: su letra, el icono de 11, el hueco entre los dos, el relleno y el borde.
    static func ancho(_ titulo: String, _ e: EstiloMac) -> Double {
        EstiloMac.ancho(de: titulo, tamano: 11.5, peso: 600) + EstiloMac.ancho(EstiloMac.icono(Glifo.cerrar, tamano: 11)) + 6
            + (e.tema.style == .glass ? 24 : 20) + 2        // (el icono se mide: crece con el «Tamaño del texto» de Windows)
    }
}
