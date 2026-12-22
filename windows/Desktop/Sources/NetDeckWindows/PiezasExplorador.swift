import Foundation
import NetDeckCore
import WinUI

/// Las piezas del explorador SFTP/FTP que sólo pintan, con las medidas y colores del Mac (`RemoteBrowserView`): filas,
/// cabecera, migas de la ruta y los avisos de «conectando» y «sin conexión». El estado y las acciones, en
/// `ExploradorSFTP`; qué filas salen y con qué icono, en `RemoteListing` (núcleo).
/// no verificado en Windows
enum PiezasExplorador {
    /// Una fila pintada: lo que cambia al elegirla o al pasar el ratón.
    struct Fila {
        let borde: Border
        let nombre: TextBlock
        let entry: RemoteEntry
        let impar: Bool
    }

    /// Un botón de icono de la barra (para vestirlos todos de una vez al cambiar de tema).
    struct Icono {
        let boton: Button
        let glifo: String
        let ayuda: String
        let id: String
        var tinte: SolidColorBrush?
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
        var anchos: [Double?] = [20, nil, columnas.compacto ? 70 : ExplorerColumns.sizeWidth]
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

    static func item(_ titulo: String, _ accion: @escaping () -> Void) -> MenuFlyoutItem {
        let i = MenuFlyoutItem()
        i.text = titulo
        i.click.addHandler { _, _ in accion() }
        return i
    }

    /// Cabecera de 24: MAYÚSCULAS de 10 en negrita y `acento2`; clic en una columna, ordenar por ella.
    static func cabecera(_ listado: RemoteListing, _ tipo: Columnas, alOrdenar: @escaping (RemoteListing.SortKey) -> Void) -> Grid {
        let e = EstiloMac.actual
        let g = rejilla(tipo)
        var columnas = [Columna(titulo: L("Nombre"), clave: .name, indice: 0),
                        Columna(titulo: L("Tamaño"), clave: .size, indice: 2, derecha: true)]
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
            contenido.children.append(EstiloMac.letra(columna.titulo.uppercased(), tamano: 10, peso: 700, color: e.acento2))
            if let clave = columna.clave, listado.sortKey == clave {
                contenido.children.append(EstiloMac.icono(listado.ascending ? Glifo.flechaArriba : Glifo.flechaAbajo,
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
            b.content = texto(miga.name, mono: 12, peso: ultima ? 700 : 400, color: ultima ? e.acento : e.texto)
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
    static func celdas(_ entry: RemoteEntry, _ tipo: Columnas, nivel: Int = 0,
                       plegable: Plegable? = nil) -> (rejilla: Grid, nombre: TextBlock) {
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
        Grid.setColumn(nombre, 2)
        cabeza.children.append(icono)
        cabeza.children.append(nombre)
        Grid.setColumnSpan(cabeza, 2)
        let size = texto(entry.isDirectory ? "\u{2014}" : entry.size.map(ArchivosExplorador.human) ?? "?", mono: 11.5, color: e.texto)
        size.horizontalAlignment = .right
        grid.children.append(cabeza)                    // (columnas 0 y 1)
        var celdas: [FrameworkElement] = [size]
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
        return (grid, nombre)
    }

    /// Fondo de una fila (como el Mac): elegida, acento al 16 % con la raya a la izquierda; con el ratón, al 7 %;
    /// si no, cebra del panel al 18 %.
    static func pintar(_ fila: Fila, elegida: Bool, encima: Bool) {
        let e = EstiloMac.actual
        fila.borde.background = elegida ? e.acento(alfa: 0.16) : encima ? e.acento(alfa: 0.07)
            : fila.impar ? e.panel(alfa: 0.18) : e.transparente       // (transparente pero con clic)
        fila.borde.borderBrush = elegida ? e.acento : e.transparente
        fila.nombre.foreground = elegida ? e.acento : fila.entry.isDirectory ? e.acento2 : e.texto
    }

    /// «Carpeta vacía» o, con filtro, «Nada coincide con «…»», centrado en la lista.
    static func vacio(filtro q: String) -> TextBlock {
        let t = EstiloMac.letra(q.isEmpty ? L("Carpeta vacía") : L("Nada coincide con «\(q)»"), tamano: 12, color: EstiloMac.actual.apagado)
        t.horizontalAlignment = .center
        t.margin = Thickness(left: 30, top: 30, right: 30, bottom: 30)
        return t
    }

    /// Conectando: icono, reloj de espera, «Conectando a …» y «Cancelar». (Sin ProgressRing: es de
    /// Microsoft.UI.Xaml.Controls, como el RadialGradientBrush que tumbaba la app con el runtime incluido; sin comprobar
    /// que éste también lo haga, se evita.)
    static func conectando(_ etiqueta: String, cancelar: @escaping () -> Void) -> [FrameworkElement] {
        let e = EstiloMac.actual
        return [EstiloMac.icono(Glifo.red, tamano: 34, color: e.acento2), EstiloMac.icono(Glifo.espera, tamano: 18, color: e.acento),
                EstiloMac.letra(L("Conectando a \(etiqueta)…"), tamano: 13, color: e.texto),
                fila([botonTexto(L("Cancelar"), Glifo.cerrar, id: "SFTP_CancelarConexion", tinte: e.mal, cancelar)])]
    }

    /// Sin conexión: icono, «No se ha podido conectar», el motivo en mono `apagado`, «Reintentar» y, al lado del
    /// terminal, «Ocultar».
    static func fallo(_ motivo: String, reintentar: @escaping () -> Void, ocultar: (() -> Void)?) -> [FrameworkElement] {
        let e = EstiloMac.actual
        let t = TextBlock()                          // (sin el recorte de `letra`: el motivo entero, en líneas)
        t.text = motivo
        t.fontFamily = EstiloMac.fuenteMono
        t.fontSize = 11.5
        t.foreground = e.apagado
        t.textWrapping = .wrap
        t.textAlignment = .center
        t.maxWidth = 560
        t.isTextSelectionEnabled = true
        AutomationProperties.setAutomationId(t, "SFTP_Motivo")
        var botones = [botonTexto(L("Reintentar"), Glifo.recargar, id: "SFTP_Reintentar", principal: true, reintentar)]
        if let ocultar { botones.append(botonTexto(L("Ocultar"), Glifo.barraLateral, id: "SFTP_OcultarFallo", ocultar)) }
        return [EstiloMac.icono(Glifo.error, tamano: 34, color: e.mal),
                EstiloMac.letra(L("No se ha podido conectar"), tamano: 14, peso: 700, color: e.texto), t, fila(botones)]
    }

    private static func fila(_ botones: [Button]) -> StackPanel {
        let s = StackPanel()
        s.orientation = .horizontal
        s.spacing = 8
        for b in botones { s.children.append(b) }
        return s
    }

    /// Un botón con texto e icono como los `NeonButton` del Mac: el principal, relleno de acento.
    static func botonTexto(_ titulo: String, _ glifo: String, id: String, principal: Bool = false,
                           tinte: SolidColorBrush? = nil, _ accion: @escaping () -> Void) -> Button {
        let e = EstiloMac.actual
        let color = principal ? EstiloMac.pincel(e.tema.accent.readable) : (tinte ?? e.texto)
        let contenido = StackPanel()
        contenido.orientation = .horizontal
        contenido.spacing = 6
        contenido.children.append(EstiloMac.icono(glifo, tamano: 12, color: color))
        contenido.children.append(EstiloMac.letra(titulo, tamano: 12.5, peso: 600, color: color))
        let b = Button()
        b.content = contenido
        b.cornerRadius = EstiloMac.radio(6)
        b.padding = Thickness(left: 12, top: 4, right: 12, bottom: 4)
        b.background = principal ? e.acento : e.panel(alfa: 0.6)
        b.borderBrush = principal ? e.acento : (tinte ?? e.acento(alfa: 0.6))
        EstiloMac.conservarColores(b, encima: principal ? e.acento(alfa: 0.85) : e.panel(alfa: 0.85),
                                   pulsado: principal ? e.acento(alfa: 0.7) : e.acento(alfa: 0.3))
        b.click.addHandler { _, _ in accion() }
        AutomationProperties.setAutomationId(b, id)
        AutomationProperties.setName(b, titulo)
        return b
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
