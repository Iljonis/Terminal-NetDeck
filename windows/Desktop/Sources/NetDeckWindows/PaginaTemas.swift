import NetDeckCore
import WinSDK
import WinUI

/// Ajustes → Temas (`ThemeSettings` del Mac): la vista previa fija arriba, los botones y, con su propio desplazamiento, los
/// colores del tema y la galería. Toda la página va con los colores del tema. // no verificado en Windows
@MainActor
final class PaginaTemas: SeccionAjustes {
    private unowned let app: NetDeckWindows
    private let vista = Border()
    private let hueco = Border(), colores = Border()
    private let previa: VistaTema
    private let lista = ScrollViewer()
    private var f = Formulario()
    private lazy var galeria = GaleriaTemas(encima: { [weak self] in self?.mirar($0) }, elegir: { [weak self] in self?.elegir($0) },
                                            quitar: { [weak self] in self?.quitar($0) })

    private var todos: [(theme: Theme, source: ThemeLibrary.Source)] = []
    private var encima: String?
    private var mirando = false
    private var abierto = false
    private var mensaje = "", mensajeColores = ""

    /// Lo que enseña el editor de colores: sólo se rehace si cambia.
    private struct Editor: Equatable {
        let tema: Theme
        let capa: ThemeOverrides
        let abierto: Bool
        let mensaje: String
    }
    private var editor: Editor?

    init(_ app: NetDeckWindows) {
        self.app = app
        previa = VistaTema(app)
        previa.vista.height = 190
        previa.vista.margin = Thickness(left: 14, top: 14, right: 14, bottom: 0)
        colores.padding = Thickness(left: 14, top: 14, right: 14, bottom: 0)
        galeria.vista.margin = Thickness(left: 14, top: 14, right: 14, bottom: 14)
        let dentro = StackPanel()
        dentro.children.append(colores)
        dentro.children.append(galeria.vista)
        lista.verticalScrollBarVisibility = .auto
        lista.horizontalScrollBarVisibility = .disabled
        lista.content = dentro
        vista.child = HojaConLista.enColumna([(previa.vista, false), (hueco, false), (lista, true)])
    }

    private var ajustes: AjustesTerminal { app.settings }

    /// El tema con sus colores a medida, para enseñarlo (sin su cristal); de `todos`, sin volver a leer los archivos.
    private func tema(_ id: String) -> Theme? {
        todos.first { $0.theme.id == id }.map {
            ThemeOverrides.effective($0.theme, ajustes.coloresTema[id].map { ThemeOverrides($0) }, solid: true)
        }
    }
    private var actual: Theme { tema(ajustes.idTemaActual) ?? EstiloMac.actual.tema }

    func abrir() -> FrameworkElement? {
        (mensaje, mensajeColores, encima, abierto) = ("", "", nil, false)
        leer()
        vestir()
        _ = try? lista.changeView(nil, 0, nil, true)
        return vista
    }

    private func leer() { todos = TemasTerminal.biblioteca().all() }

    func vestir() {
        let e = EstiloMac.actual
        vista.background = e.fondo
        f = Formulario()
        hueco.child = botones(e)
        editor = nil
        pintar()
    }

    func pintar() {
        f.pintar()
        previa.pintar(encima.flatMap(tema) ?? actual)
        galeria.enseñar(todos, colores: ajustes.coloresTema, activo: ajustes.idTemaActual)
        let t = actual
        let nuevo = Editor(tema: t, capa: ThemeOverrides(ajustes.coloresTema[t.id] ?? [:]), abierto: abierto, mensaje: mensajeColores)
        guard nuevo != editor else { return }
        editor = nuevo
        colores.child = desplegar(nuevo)
    }

    // MARK: - los botones

    /// (en el Mac, «Claro» y «Oscuro» van en la misma fila y se encogen; aquí no encogen, así que van debajo)
    private func botones(_ e: EstiloMac) -> FrameworkElement {
        let seguir = e.fila(L("Seguir a Windows (claro / oscuro)"), f.interruptor(enlace(\.temaAuto)), id: "Temas_SeguirSistema")
        let importar = e.boton(L("Importar tema…"), id: "Temas_Importar") { [weak self] in self?.importar() }
        ToolTipService.setToolTip(importar, L("Un .tema de NetDeck o un .json de NyaTerm"))
        let acciones = e.enLinea([e.boton(L("Personalizar colores…"), id: "Temas_Personalizar") { [weak self] in self?.abrirColores() },
                                  importar], separacion: 10)
        let fila = PiezasExplorador.enFila([(.star, [seguir]), (.auto, [acciones])])
        fila.columnSpacing = 28
        let opciones = { [weak self] in (self?.todos ?? []).map { (value: $0.theme.id, label: $0.theme.name) } }
        let claroOscuro = e.enLinea([
            e.parrafo(L("Claro")), f.desplegable(L("Claro"), id: "Temas_Claro", opciones, enlace(\.temaClaro)),
            e.parrafo(L("Oscuro")), f.desplegable(L("Oscuro"), id: "Temas_Oscuro", opciones, enlace(\.temaOscuro)),
        ])
        let dicho = e.parrafo("", tamano: 11)
        f.alPintar { [weak self] in
            guard let self else { return }
            claroOscuro.visibility = ajustes.temaAuto ? .visible : .collapsed
            dicho.text = mensaje
            dicho.visibility = mensaje.isEmpty ? .collapsed : .visible
        }
        let columna = StackPanel()
        columna.spacing = 10
        columna.padding = Thickness(left: 14, top: 10, right: 14, bottom: 10)
        for pieza in [fila, claroOscuro, dicho] as [FrameworkElement] { columna.children.append(pieza) }
        return columna
    }

    private func enlace<V>(_ campo: WritableKeyPath<AjustesTerminal, V>) -> Enlace<V> {
        Enlace(leer: { [app] in app.settings[keyPath: campo] },
               escribir: { [app] valor in app.cambiarAjustes { $0[keyPath: campo] = valor } })
    }

    private func importar() {
        guard let owner = GetActiveWindow() else { return }
        do {
            let archivos = try SelectorArchivos.abrirVarios(titulo: L("Importar tema…"), tipo: L("Temas (.tema, .json de NyaTerm)"),
                                                            patron: "*.tema;*.json", owner: owner)
            guard !archivos.isEmpty else { return }
            mensaje = archivos.map(TemasTerminal.biblioteca().importReport).joined(separator: " · ")
        } catch {
            mensaje = "✗ " + error.localizedDescription
        }
        leer()
        app.cambiarAjustes { _ in }                          // (si es el que se está usando, con lo que traiga el archivo)
        pintar()
    }

    // MARK: - la galería

    /// Al pasar de una tarjeta a otra llegan juntos el «fuera» y el «encima»: se pinta una vez, con lo último.
    private func mirar(_ id: String?) {
        encima = id
        guard !mirando else { return }
        mirando = true
        Task { @MainActor [weak self] in
            guard let self else { return }
            mirando = false
            previa.pintar(encima.flatMap(tema) ?? actual)
        }
    }

    private func elegir(_ id: String) {
        app.cambiarAjustes {
            $0.temaAuto = false
            $0.temaTerminal = id
        }
    }

    /// Un tema importado y sus colores a medida, salvo que debajo haya uno de la app con el mismo id.
    private func quitar(_ id: String) {
        do {
            try TemasTerminal.biblioteca().remove(id)
        } catch {
            ErrorLog.warning("temas", "quitar \(id): \(error.localizedDescription)")
            mensaje = "✗ " + error.localizedDescription
            return pintar()
        }
        leer()
        encima = nil
        let queda = todos.contains { $0.theme.id == id }
        app.cambiarAjustes {
            if queda { return }
            $0.coloresTema[id] = nil
            if $0.temaTerminal == id { $0.temaTerminal = Theme.builtIn.id }
        }
        pintar()
    }

    // MARK: - los colores del tema (`ThemeColorsEditor`)

    private func abrirColores() {
        abierto = true
        pintar()
        _ = try? lista.changeView(nil, 0, nil, false)
    }

    private func cambiarColores(_ id: String, _ cambio: (inout ThemeOverrides) -> Void) {
        app.cambiarAjustes {
            var capa = ThemeOverrides($0.coloresTema[id] ?? [:])
            cambio(&capa)
            $0.coloresTema[id] = capa.stored
        }
    }

    private func desplegar(_ d: Editor) -> FrameworkElement {
        let e = EstiloMac.actual
        let titulo = e.enLinea([EstiloMac.icono(d.abierto ? Glifo.flechaAbajo : Glifo.flechaDerecha, tamano: 9, color: e.texto),
                                EstiloMac.letra(L("Personalizar colores (tema «\(d.tema.name)»)"), tamano: 12.5, peso: 700, color: e.texto)])
        if !d.capa.isEmpty { titulo.children.append(EstiloMac.letra(L("personalizado"), tamano: 10, peso: 600, color: e.acento)) }
        for case let t? in titulo.children { (t as? FrameworkElement)?.verticalAlignment = .center }
        let cabecera = Button()
        e.plano(cabecera, fijo: e.transparente)
        cabecera.horizontalAlignment = .left
        cabecera.padding = Thickness(left: 0, top: 2, right: 6, bottom: 2)
        cabecera.content = titulo
        AutomationProperties.setAutomationId(cabecera, "Temas_Colores")
        AutomationProperties.setName(cabecera, L("Personalizar colores (tema «\(d.tema.name)»)"))
        cabecera.click.addHandler { [weak self] _, _ in
            self?.abierto.toggle()
            self?.pintar()
        }
        let todo = StackPanel()
        todo.spacing = 12
        todo.children.append(cabecera)
        if d.abierto { for pieza in piezas(d, e) { todo.children.append(pieza) } }
        return todo
    }

    private func piezas(_ d: Editor, _ e: EstiloMac) -> [FrameworkElement] {
        let t = d.tema, avisos = ThemeOverrides.warningsByKey(t)
        // (el fondo avisa con el texto: es la misma pareja)
        let filas = ThemeOverrides.colorKeys.map { fila($0, d, avisos[$0], e) }
        let ansi = (0..<16).map { celda($0, d, avisos["ansi\($0)"], e) }
        var piezas: [FrameworkElement] = [
            EstiloMac.cuadricula(filas, columnas: 2, hueco: (12, 8)),
            e.parrafo(ThemeOverrides.usesNote, tamano: 11, apagado: true),
            EstiloMac.letra(L("Colores ANSI del terminal"), tamano: 11.5, peso: 700, color: e.acento2),
            e.parrafo(ThemeOverrides.ansiNote, tamano: 11, apagado: true),
            EstiloMac.cuadricula(ansi, columnas: 8, hueco: (8, 8)),
        ]
        if !avisos.isEmpty {
            let aviso = e.parrafo("⚠ " + L("Algunos colores se leen mal sobre el fondo (⚠). Puedes dejarlos así."), tamano: 11)
            aviso.foreground = e.aviso
            piezas.append(aviso)
        }
        piezas.append(PiezasExplorador.enFila([
            (.star, [e.enLinea([e.boton(L("Restablecer todo"), id: "Temas_Restablecer", activo: !d.capa.isEmpty) { [weak self] in
                self?.restablecer(t)
            }])]),
            (.auto, [e.enLinea([
                e.boton(L("Guardar como tema nuevo…"), id: "Temas_GuardarNuevo") { [weak self] in self?.guardarNuevo(t) },
                e.boton(L("Exportar .tema…"), id: "Temas_Exportar") { [weak self] in self?.exportar(t) },
            ], separacion: 10)]),
        ]))
        if !d.mensaje.isEmpty { piezas.append(e.parrafo(d.mensaje, tamano: 11)) }
        piezas.append(e.parrafo(L("Sólo cambian este tema y no tocan su archivo .tema: los demás temas siguen igual."), tamano: 11, apagado: true))
        return piezas
    }

    /// Selector, nombre, qué pinta, el nombre real del color, el aviso de contraste y «Volver al color del tema».
    private func fila(_ clave: String, _ d: Editor, _ aviso: ThemeOverrides.ContrastWarning?, _ e: EstiloMac) -> FrameworkElement {
        let titulo = ThemeOverrides.labels[clave] ?? clave, color = ThemeOverrides.color(clave, in: d.tema)
        let textos = StackPanel()
        textos.spacing = 1
        textos.maxWidth = 240                                // (en una fila, sin él no se parte en líneas)
        textos.children.append(EstiloMac.letra(titulo, tamano: 12, peso: d.capa[clave] != nil ? 700 : 400, color: e.texto))
        for texto in [ThemeOverrides.uses[clave] ?? "", color.nombre] { textos.children.append(e.parrafo(texto, tamano: 10, apagado: true)) }
        let fila = e.enLinea([selector(clave, color, d.tema, ayuda: L("Elegir el color de «\(titulo)»"), e), textos]
                                + avisos(clave, d, aviso, e), separacion: 6)
        for case let pieza? in fila.children { (pieza as? FrameworkElement)?.verticalAlignment = .top }
        return fila
    }

    private func celda(_ i: Int, _ d: Editor, _ aviso: ThemeOverrides.ContrastWarning?, _ e: EstiloMac) -> FrameworkElement {
        let clave = "ansi\(i)", color = d.tema.ansi[i]
        let nombre = EstiloMac.letra(ThemeOverrides.ansiName(i % 8), tamano: 10, color: e.apagado)
        let numero = EstiloMac.letra("\(i)", tamano: 10, peso: d.capa[clave] != nil ? 700 : 400, color: e.apagado)
        numero.fontFamily = EstiloMac.fuenteMono
        let celda = StackPanel()
        celda.spacing = 2
        for pieza in [selector(clave, color, d.tema, ayuda: L("ANSI \(String(i)) (\(ThemeOverrides.ansiName(i))): \(color.nombre)"), e),
                      nombre, e.enLinea([numero] + avisos(clave, d, aviso, e), separacion: 2)] as [FrameworkElement] {
            pieza.horizontalAlignment = .center
            celda.children.append(pieza)
        }
        return celda
    }

    private func selector(_ clave: String, _ color: RGB, _ tema: Theme, ayuda: String, _ e: EstiloMac) -> Button {
        let b = e.muestra(color, ayuda: ayuda) { [weak self] in
            self?.app.elegirColor(color) { nuevo in
                if let nuevo { self?.cambiarColores(tema.id) { $0[clave] = nuevo } }
            }
        }
        AutomationProperties.setAutomationId(b, "Temas_Color_\(clave)")
        return b
    }

    private func avisos(_ clave: String, _ d: Editor, _ aviso: ThemeOverrides.ContrastWarning?, _ e: EstiloMac) -> [FrameworkElement] {
        var piezas: [FrameworkElement] = []
        if let aviso {
            let icono = EstiloMac.icono(Glifo.aviso, tamano: 11, color: e.aviso)
            ToolTipService.setToolTip(icono, aviso.message)
            AutomationProperties.setName(icono, aviso.message)
            piezas.append(icono)
        }
        if d.capa[clave] != nil {
            let id = d.tema.id
            piezas.append(e.botonSuelto(Glifo.deshacer, L("Volver al color del tema"), id: "Temas_Volver_\(clave)", tamano: 11) { [weak self] in
                self?.cambiarColores(id) { $0[clave] = nil }
            })
        }
        return piezas
    }

    private func restablecer(_ t: Theme) {
        Task { @MainActor [weak self] in
            guard await Pregunta.principal.confirmar(L("¿Volver a los colores del tema «\(t.name)»?"), L("Se quitan todos sus colores a medida."),
                                                     ok: L("Restablecer todo"), destructivo: true, id: "Temas_Pregunta") else { return }
            self?.cambiarColores(t.id) { $0 = ThemeOverrides() }
        }
    }

    /// El tema con sus colores a medida, como uno nuevo entre los importados; y se pasa a él.
    private func guardarNuevo(_ t: Theme) {
        let biblioteca = TemasTerminal.biblioteca(), carpeta = AppPaths.shown(biblioteca.importDirectory.path)
        Task { @MainActor [weak self] in
            let r = await Pregunta.principal.run(L("Guardar como tema nuevo"), L("Con los colores de ahora. Se guarda en \(carpeta)."),
                                                 botones: [L("Guardar"), L("Cancelar")],
                                                 campo: (L("Nombre del tema"), L("\(t.name) a medida")), id: "Temas_Pregunta")
            guard r.boton == 0, let self else { return }
            do {
                let nuevo = try biblioteca.saveNew(ajustes.temaPersonalizado(t.id) ?? t, name: r.texto)
                mensajeColores = L("✓ Tema «\(nuevo.name)» guardado en \(carpeta)")
                leer()
                elegir(nuevo.id)
            } catch {
                ErrorLog.warning("temas", "guardar como tema nuevo: \(error.localizedDescription)")
                mensajeColores = "✗ " + error.localizedDescription
            }
            pintar()
        }
    }

    /// A un .tema donde digas, con otro id: al volver a importarlo no sustituye al de la app del que sale.
    private func exportar(_ t: Theme) {
        guard let owner = GetActiveWindow(),
              let destino = SelectorArchivos.guardar(titulo: L("Exportar .tema…"), tipo: L("Temas (.tema)"), patron: "*.tema",
                                                     nombre: "\(t.id)-a-medida.tema", owner: owner) else { return }
        do {
            try SafeFile.write((ajustes.temaPersonalizado(t.id) ?? t).temaText, to: destino)
            mensajeColores = L("✓ Tema exportado a \(AppPaths.tilde(destino.path))")
        } catch {
            ErrorLog.error("temas", "exportar \(destino.lastPathComponent): \(error.localizedDescription)")
            mensajeColores = "✗ " + error.localizedDescription
        }
        pintar()
    }
}
