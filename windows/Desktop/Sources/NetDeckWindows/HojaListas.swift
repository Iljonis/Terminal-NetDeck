import Foundation
import NetDeckCore
import WinSDK
import WinUI

/// Las listas de equipos (`ListSheet` del Mac): la hoja (Ctrl+Mayús+L, con el selector de listas arriba) y la de Ajustes
/// (`embebido`: las listas a la izquierda, como el gestor de sesiones). Lo que se edita y lo que se puede hacer con ello
/// está en `ListDraft` (núcleo): aquí sólo se pinta. // no verificado en Windows
@MainActor
final class HojaListas {
    let draft = ListDraft()
    var view: ScrollViewer { embebido ? hoja.view : suelta }

    private unowned let app: NetDeckWindows
    private let embebido: Bool
    private let hoja = HojaConLista()
    private let suelta = ScrollViewer()
    private lazy var pintor = Pintor { [weak self] in self?.pintar() }
    // (se hacen de nuevo cada vez que se abre, con el tema de entonces)
    private var f = Formulario()
    private var deLaElegida: [Button] = []
    private var botonGuardar, botonAbrir: BotonNeon?

    init(_ app: NetDeckWindows, embebido: Bool = false) {
        self.app = app
        self.embebido = embebido
        suelta.verticalScrollBarVisibility = .disabled
        suelta.verticalScrollMode = .disabled
        suelta.horizontalScrollBarVisibility = .disabled
        // (en los equipos, Intro es un salto de línea: la caja se lo queda)
        suelta.keyDown.addHandler { [weak self] _, args in
            guard let self, let args, args.key == .enter else { return }
            args.handled = true
            draft.open(host, embedded: false)
        }
    }

    func mostrar() {
        draft.load(host)
        montar()
    }

    func cerrar() {
        Task { @MainActor [weak self] in if await self?.salir() == true { self?.app.showPanel(nil) } }
    }

    /// Antes de cerrar la hoja o de salir de la sección de Ajustes: con cambios, guardar, descartar o quedarse.
    func salir() async -> Bool { await draft.leave(host) }

    /// Ctrl+S, en Ajustes.
    func atajoGuardar() { if botonGuardar?.encendido == true { draft.save(host) } }

    // MARK: - armazón

    /// Todos los controles de nuevo, con el tema de ahora; lo que se está editando sigue igual.
    func montar() {
        let e = EstiloMac.actual
        f = Formulario()
        if embebido { montarEnAjustes(e) } else { montarHoja(e) }
        pintor.ya()
    }

    private func montarHoja(_ e: EstiloMac) {
        let guardadas = f.desplegable(L("Lista guardada"), id: "Listas_Guardada", { [draft] in draft.options },
                                      Enlace(leer: { [draft] in draft.selected }, escribir: { [weak self] id in self?.elegir(id) }))
        let mas = e.botonSuelto(Glifo.masOpciones, L("Más"), id: "Listas_Mas") {}
        mas.flyout = MenuTema.alAbrir { [weak self] in self?.opciones() ?? [] }
        f.apartado(nil, [e.fila(L("Lista guardada"), e.enLinea([guardadas, mas]))])
        let mensaje = f.nota { [draft] in draft.message.isEmpty ? nil : draft.message }
        f.apartado(nil, campos(e, alto: 140) + [mensaje])
        let guardar = e.boton(L("Guardar lista"), id: "Listas_Guardar") { [weak self] in if let self { draft.save(host) } }
        let abrir = e.boton(L("Abrir"), id: "Listas_Abrir") { [weak self] in if let self { draft.open(host, embedded: false) } }
        f.alPintar { [draft] in
            guardar.isEnabled = draft.hasName
            abrir.isEnabled = draft.canOpen
        }
        let pie = e.enLinea([e.boton(L("Cancelar"), id: "Listas_Cancelar") { [weak self] in self?.cerrar() }, guardar, abrir])
        pie.horizontalAlignment = .right
        pie.margin = Thickness(left: 12, top: 12, right: 12, bottom: 12)
        suelta.content = HojaConLista.enColumna([(HojaConLista.conScroll(f.vista), true), (e.raya(), false), (pie, false)])
    }

    private func montarEnAjustes(_ e: EstiloMac) {
        f.apartado(nil, campos(e, alto: 220))
        let guardar = BotonNeon(L("Guardar lista"), glifo: Glifo.hecho, tinte: e.tema.accent, estilo: e, id: "Listas_Guardar") { [weak self] in
            if let self { draft.save(host) }
        }
        let abrir = BotonNeon(L("Abrir"), glifo: Glifo.conectar, tinte: e.tema.good, estilo: e, id: "Listas_Abrir") { [weak self] in
            if let self { draft.open(host, embedded: true) }
        }
        ToolTipService.setToolTip(abrir.boton, L("Cada equipo en su pestaña por el salto (tal como está, sin guardar)"))
        (botonGuardar, botonAbrir) = (guardar, abrir)
        hoja.montar(e, titulo: L("LISTAS"), ancho: 250, barra: barra(e), detalle: HojaConLista.conScroll(f.vista),
                    pie: [guardar.vista, abrir.vista], ruta: AppPaths.tilde(ListLibrary.defaultURL.path), id: "Listas_Estado")
    }

    private func barra(_ e: EstiloMac) -> Grid {
        let nueva = e.botonIcono(Glifo.mas, ayuda: L("Nueva"), id: "Listas_Nueva") { [weak self] in self?.elegir(nil) }
        deLaElegida = [(Glifo.duplicar, L("Duplicar"), "Listas_Duplicar", ListDraft.Action.duplicate),
                       (Glifo.editar, L("Renombrar…"), "Listas_Renombrar", .rename),
                       (Glifo.papelera, L("Borrar…"), "Listas_Borrar", .remove)].map { glifo, ayuda, id, accion in
            e.botonIcono(glifo, ayuda: ayuda, id: id) { [weak self] in if let self { draft.perform(accion, host) } }
        }
        let importar = e.botonIcono(Glifo.importar, ayuda: L("Importar equipos de un .txt/.csv…"), id: "Listas_Importar") { [weak self] in
            self?.importar()
        }
        return PiezasExplorador.enFila([(.star, [e.enLinea([nueva] + deLaElegida, separacion: 6)]), (.auto, [importar])])
    }

    private func campos(_ e: EstiloMac, alto: Double) -> [FrameworkElement] {
        let nueva = e.boton(L("Nueva…"), id: "Listas_ClaveNueva") { [weak self] in
            self?.app.nuevaCredencial(.init(namedOnly: true, askUser: false)) { [weak self] ref, mensaje in
                self?.draft.form.credential = ref.account
                self?.draft.message = mensaje
            }
        }
        ToolTipService.setToolTip(nueva, L("Guardar una contraseña nueva en el Llavero y usarla en esta lista"))
        let salto = f.desplegable(L("Salto"), id: "Listas_Salto", { [app, draft] in draft.jumpOptions(app.sessions) }, enlace(\.jump))
        let clave = f.desplegable(L("Contraseña"), id: "Listas_Clave",
                                  { [app, draft] in draft.credentialOptions(app.credenciales.accounts) }, enlace(\.credential))
        let equipos = f.editor(enlace(\.devices), id: "Listas_Equipos", alto: alto)
        AutomationProperties.setName(equipos, L("Equipos"))
        return [
            e.fila(L("Nombre"), campo: f.campo(enlace(\.name), L("Nombre"), id: "Listas_Nombre")),
            e.fila(L("Salto"), salto),
            e.fila(L("Usuario en los equipos"), campo: f.campo(enlace(\.user), L("tu.usuario"), id: "Listas_Usuario")),
            e.fila(L("Contraseña"), e.enLinea([clave, nueva])),
            equipos,
            f.nota { [draft] in draft.devicesNote },
            f.nota(e.aviso) { [draft] in draft.rejectedNote },
        ]
    }

    private func enlace(_ cual: WritableKeyPath<ListDraft.Form, String>) -> Enlace<String> {
        Enlace(leer: { [draft] in draft.form[keyPath: cual] }, escribir: { [draft] in draft.form[keyPath: cual] = $0 })
    }

    private func pintar() {
        f.pintar()
        guard embebido else { return }
        hoja.contar(draft.library.lists.count, sinGuardar: draft.dirty)
        hoja.listar(partes())
        hoja.decir(draft.message)
        for b in deLaElegida { EstiloMac.activar(b, draft.selected != nil) }
        botonGuardar?.activo = draft.dirty
        botonGuardar?.encendido = draft.dirty && draft.hasName
        botonAbrir?.encendido = draft.canOpen
    }

    // MARK: - lista

    private func partes() -> [HojaConLista.Parte] {
        var partes = draft.library.lists.map { l -> HojaConLista.Parte in
            .fila(clave: "\(l.id)", l.name, l.summary, elegida: l.id == draft.selected) { [weak self] in
                let fila = HojaConLista.Fila(Glifo.lista, id: "Lista_\(l.name)") { [weak self] in self?.elegir(l.id) }
                fila.boton.contextFlyout = MenuTema.alAbrir { [weak self] in self?.opciones(de: l.id) ?? [] }
                return fila
            }
        }
        if draft.selected == nil {
            let nueva = L("(nueva, sin guardar)")
            partes.append(.fila(clave: "", draft.form.name.isEmpty ? nueva : draft.form.name, nueva, elegida: true) {
                .init(Glifo.lista, id: "Lista_nueva") {}
            })
        }
        if draft.library.lists.isEmpty {
            partes.append(.otra(clave: "vacia") {
                let t = EstiloMac.actual.parrafo(L("Pon los equipos, el salto y «Guardar lista»"), tamano: 11, apagado: true)
                t.margin = Thickness(left: 8, top: 8, right: 8, bottom: 8)
                return t
            })
        }
        return partes
    }

    /// Las de una fila de Ajustes o, sin `id`, las del menú «⋯» de la hoja (con la elegida).
    private func opciones(de id: SavedList.ID? = nil) -> [MenuTema.Entrada] {
        let hay = id != nil || draft.selected != nil
        func orden(_ titulo: String, _ accion: ListDraft.Action, peligro: Bool = false) -> MenuTema.Entrada {
            .orden(titulo, activa: hay, peligro: peligro) { [weak self] in if let self { draft.perform(accion, on: id, host) } }
        }
        let deEsta = [orden(L("Duplicar"), .duplicate), orden(L("Renombrar…"), .rename)]
        guard id == nil else { return deEsta + [.separador, orden(L("Borrar…"), .remove)] }
        return [.orden(L("Nueva")) { [weak self] in self?.elegir(nil) }] + deEsta
            + [.orden(L("Importar equipos de un .txt/.csv…")) { [weak self] in self?.importar() }, .separador,
               orden(L("Borrar…"), .remove, peligro: true)]
    }

    // MARK: - acciones

    private var host: ListDraft.Host {
        .init(load: { [app] in try app.leerListas() }, store: { [app] in try app.guardarListas($0) }, sessions: { [app] in app.sessions },
              credentials: { [app] in app.credenciales.accounts }, ask: .pregunta("Listas_Pregunta"),
              finish: { [app] in app.showPanel(nil) },
              run: { [app] lista in Task { @MainActor in await app.automatismos.run(lista) } })
    }

    private func elegir(_ id: SavedList.ID?) { draft.choose(id, host) }

    private func importar() {
        guard let ventana = GetActiveWindow() else { return }
        do {
            if let url = try SelectorArchivos.abrir(titulo: L("Importar equipos de un .txt/.csv…"), tipo: L("Archivos de texto y CSV"),
                                                    patron: "*.txt;*.csv;*.tsv", owner: ventana) { draft.importDevices(from: url) }
        } catch { draft.message = "✗ \(error.localizedDescription)" }
    }
}
