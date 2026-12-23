import Foundation
import NetDeckCore
import WinUI

/// Espacios de trabajo, la hoja `WorkspaceSheet` del Mac (720 × 480). Lo que se puede hacer está en `WorkspaceDraft` (núcleo);
/// de dónde sale la disposición y cómo se restaura, en `Espacios.swift`: aquí sólo se pinta. // no verificado en Windows
@MainActor
final class PanelEspacios {
    let view = ScrollViewer()
    /// Los de la demo, que no se escriben en el disco.
    var demo = WorkspaceLibrary()

    private unowned let app: NetDeckWindows
    private let draft = WorkspaceDraft()
    private lazy var pintor = Pintor { [weak self] in self?.pintar() }
    // (se hacen de nuevo cada vez que se abre, con el tema de entonces)
    private var f = Formulario()
    private var filas = FilasDeLista()

    init(_ app: NetDeckWindows) {
        self.app = app
        view.verticalScrollBarVisibility = .disabled
        view.verticalScrollMode = .disabled
        view.horizontalScrollBarVisibility = .disabled
    }

    func mostrar() {
        draft.load(app.hostEspacios)
        montar()
        pintor.ya()
    }

    private func montar() {
        let e = EstiloMac.actual
        f = Formulario()
        let explicacion = e.parrafo(
            L("Guarda las pestañas, su orden, la selección y la distribución. Abrir un espacio requiere tu confirmación; MultiExec queda apagado."),
            apagado: true)

        filas = FilasDeLista()
        filas.panel.margin = Thickness(left: 10, top: 10, right: 10, bottom: 10)
        AutomationProperties.setAutomationId(filas.panel, "Espacios_Lista")
        let vacio = e.parrafo(
            L("Aún no hay espacios: abre las pestañas que quieras, ponle un nombre y pulsa «Guardar disposición actual»."), apagado: true)
        vacio.margin = Thickness(left: 30, top: 30, right: 30, bottom: 30)
        vacio.textAlignment = .center
        vacio.verticalAlignment = .center
        let dentro = Grid()
        dentro.children.append(HojaConLista.conScroll(filas.panel))
        dentro.children.append(vacio)
        let caja = Border()
        caja.child = dentro
        caja.background = e.panel(alfa: 0.5)
        caja.cornerRadius = EstiloMac.radio(e.tema.style == .neon ? 3 : 6)

        let nombre = f.campo(Enlace(leer: { [draft] in draft.name }, escribir: { [draft] in draft.name = $0 }),
                             L("Nombre del espacio"), id: "Espacios_Nombre")
        AutomationProperties.setName(nombre, L("Nombre del espacio"))
        let guardar = boton(L("Guardar disposición actual"), "Guardar") { $0.save($1) }
        let nuevo = boton(L("Nuevo"), "Nuevo") { draft, _ in draft.choose(nil) }
        let arriba = PiezasExplorador.enFila([(.star, [nombre]), (.auto, [e.enLinea([guardar, nuevo])])])
        arriba.columnSpacing = 8

        let nota = e.parrafo("", tamano: 11, apagado: true)
        nota.maxLines = 3
        nota.textTrimming = .characterEllipsis
        AutomationProperties.setAutomationId(nota, "Espacios_Estado")

        let borrar = boton(L("Borrar…"), "Borrar") { $0.remove($1) }
        let abrir = boton(L("Añadir pestañas"), "Abrir") { $0.open($1, replacing: false) }
        let sustituir = boton(L("Sustituir pestañas"), "Sustituir") { $0.open($1, replacing: true) }
        let cerrar = e.boton(L("Cerrar"), id: "Espacios_Cerrar") { [app] in app.showPanel(nil) }
        let pie = PiezasExplorador.enFila([(.star, [e.enLinea([borrar])]), (.auto, [e.enLinea([abrir, sustituir, cerrar])])])

        f.alPintar { [app, draft] in
            vacio.visibility = draft.library.workspaces.isEmpty ? .visible : .collapsed
            guardar.isEnabled = draft.canSave(anyTab: !app.terminals.isEmpty)
            borrar.isEnabled = draft.canRemove
            abrir.isEnabled = draft.picked != nil
            sustituir.isEnabled = draft.picked != nil
            nota.text = draft.note
        }
        let hoja = HojaConLista.enColumna([(e.cabecera(L("Espacios de trabajo"), tamano: 19), false), (explicacion, false), (caja, true),
                                           (arriba, false), (nota, false), (pie, false)], separacion: 14)
        hoja.padding = Thickness(left: 20, top: 20, right: 20, bottom: 20)
        view.content = hoja
    }

    private func boton(_ titulo: String, _ id: String, _ accion: @escaping @MainActor (WorkspaceDraft, WorkspaceDraft.Host) -> Void) -> Button {
        f.e.boton(titulo, id: "Espacios_" + id) { [weak self] in
            if let self { accion(draft, app.hostEspacios) }
        }
    }

    private func pintar() {
        f.pintar()
        filas.listar(draft.library.workspaces.map { w in
            // (la clave lleva la cuenta: al actualizarlo cambia lo de detrás, que sólo se hace al crear la fila)
            .fila(clave: "\(w.id) \(w.tabs.count)", w.name, elegida: w.id == draft.selected) { [weak self] in
                let e = EstiloMac.actual
                let cuantas = EstiloMac.letra(L("\(w.tabs.count) pestañas"), tamano: 13, color: EstiloMac.pincel(e.tema.text, alfa: 0.55))
                return .init(detras: cuantas, deSistema: true, id: "Espacio_\(w.name)") { [weak self] in
                    if let self, draft.selected != w.id { draft.choose(w.id) }
                }
            }
        })
    }
}
