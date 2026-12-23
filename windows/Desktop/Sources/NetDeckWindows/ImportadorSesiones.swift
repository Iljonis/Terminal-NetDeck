import Foundation
import NetDeckCore
import WinSDK
import WinUI

/// Importar, en el gestor (`ImportPane` del Mac): lo que hay en este equipo (SecureCRT, exports) o un archivo o carpeta; marcas
/// cuáles y se añaden a lo que se está editando. // no verificado en Windows
@MainActor
final class ImportadorSesiones {
    let vista: Grid
    private let draft: SessionDraft
    private let e = EstiloMac.actual
    private var resultado: SessionImporter.Result?
    private var elegidas: Set<Foundation.UUID> = [] { didSet { contar() } }
    private var casillas: [Foundation.UUID: CheckBox] = [:]
    private let error: TextBlock
    private let leido = Grid()
    private var neones: [BotonNeon] = []
    private var añadir: BotonNeon?
    private var todas: Button?

    init(_ draft: SessionDraft) {
        self.draft = draft
        let titulo = EstiloMac.letra(L("IMPORTAR SESIONES"), tamano: 16, peso: 800, color: e.acento)
        titulo.characterSpacing = e.espaciado(16, 3)
        let ayuda = e.parrafo(L("SecureCRT (la carpeta Sessions o un .ini), MobaXterm (.mxtsessions), PuTTY (.reg), electerm (.json), ")
            + L("CSV del inventario, un ssh_config o un JSON exportado desde aquí. Las carpetas pasan a ser grupos. Nunca se importa ninguna contraseña."),
                              tamano: 11, apagado: true)
        error = e.parrafo("", tamano: 11)
        error.foreground = e.mal
        error.visibility = .collapsed
        let botones = StackPanel()
        botones.spacing = 8
        vista = HojaConLista.enColumna([(titulo, false), (ayuda, false), (botones, false), (error, false), (leido, true)], separacion: 14)
        vista.padding = Thickness(left: 20, top: 20, right: 20, bottom: 20)

        // (los diálogos de Windows son dos: el de archivos no deja elegir una carpeta)
        neones = SessionImporter.suggestions().enumerated().map { i, sugerida in
            BotonNeon(sugerida.0, glifo: Glifo.sugerencia, tinte: e.tema.accent2, estilo: e, id: "Importador_Sugerida_\(i)") { [weak self] in
                self?.leer(sugerida.1)
            }
        } + [
            BotonNeon(L("Elegir archivo…"), glifo: Glifo.documento, tinte: e.tema.accent, estilo: e, id: "Importador_ElegirArchivo") { [weak self] in
                self?.elegirArchivo()
            },
            BotonNeon(L("Elegir carpeta…"), glifo: Glifo.carpeta, tinte: e.tema.accent, estilo: e, id: "Importador_ElegirCarpeta") { [weak self] in
                self?.elegirCarpeta()
            },
        ]
        // (hasta tres por línea: con varias sugerencias no caben en una)
        for i in stride(from: 0, to: neones.count, by: 3) {
            botones.children.append(e.enLinea(neones[i..<min(i + 3, neones.count)].map(\.vista)))
        }
    }

    private func elegirArchivo() {
        guard let ventana = GetActiveWindow() else { return }
        do {
            if let url = try SelectorArchivos.abrir(titulo: L("Importar sesiones"), tipo: L("Archivos de sesión"),
                                                    patron: "*.ini;*.mxtsessions;*.mobaconf;*.reg;*.json;*.csv;ssh_config;config",
                                                    owner: ventana) { leer(url) }
        } catch let fallo {
            error.text = fallo.localizedDescription
            error.visibility = .visible
        }
    }

    private func elegirCarpeta() {
        if let ventana = GetActiveWindow(), let url = SelectorArchivos.carpeta(titulo: L("Elegir carpeta…"), owner: ventana) { leer(url) }
    }

    private func leer(_ url: URL) {
        error.visibility = .collapsed
        let r = draft.read(url)
        resultado = r
        casillas = [:]
        leido.children.clear()
        let nuevas = EstiloMac.letra(L("\(r.format): \(r.sessions.count) nuevas"), tamano: 12, peso: 700, color: e.texto)
        let saltadas = EstiloMac.letra(r.skipped.isEmpty ? "" : L("· \(r.skipped.count) saltadas"), tamano: 11, color: e.apagado)
        let todas = e.boton("", id: "Importador_Todas") { [weak self] in self?.alternarTodas() }
        self.todas = todas
        let cabecera = PiezasExplorador.enFila([(.star, [e.enLinea([nuevas, saltadas])]), (.auto, [todas])])

        let lista = StackPanel()
        lista.spacing = 6
        for s in r.sessions { lista.children.append(fila(s)) }
        if !r.skipped.isEmpty {
            lista.children.append(e.encabezado(L("Saltadas")))
            for (nombre, motivo) in r.skipped { lista.children.append(e.parrafo("\(nombre): \(motivo)", tamano: 10.5, apagado: true)) }
        }
        let añadir = BotonNeon("", glifo: Glifo.mas, tinte: e.tema.accent, estilo: e, id: "Importador_Importar") { [weak self] in
            guard let self, let resultado else { return }
            draft.take(resultado.sessions.filter { self.elegidas.contains($0.id) })
        }
        self.añadir = añadir
        añadir.vista.horizontalAlignment = .right
        leido.children.append(HojaConLista.enColumna([(cabecera, false), (HojaConLista.conScroll(lista), true), (añadir.vista, false)],
                                                     separacion: 14))
        elegidas = Set(r.sessions.map(\.id))
    }

    private func fila(_ s: EditableSession) -> CheckBox {
        let casilla = e.casilla(s.name, true, id: "Importador_\(s.name)") { [weak self] si in
            if si { self?.elegidas.insert(s.id) } else { self?.elegidas.remove(s.id) }
        }
        let destino = EstiloMac.letra(s.importedEndpoint, tamano: 10.5, color: e.apagado)
        destino.margin = Thickness(left: 8, top: 0, right: 8, bottom: 0)
        casilla.content = PiezasExplorador.enFila([
            (.auto, [EstiloMac.letra(s.name, tamano: 12, peso: 600, color: e.texto)]), (.star, [destino]),
            (.auto, [EstiloMac.letra(L(nombre: s.group), tamano: 10, peso: 700, color: e.acento2)]),
        ])
        casilla.horizontalAlignment = .stretch
        casilla.horizontalContentAlignment = .stretch
        casillas[s.id] = casilla
        return casilla
    }

    private func alternarTodas() {
        let marcar = elegidas.count != casillas.count
        for casilla in casillas.values { casilla.isChecked = marcar }
        elegidas = marcar ? Set(casillas.keys) : []
    }

    private func contar() {
        if let todas { e.rotular(todas, elegidas.count == casillas.count ? L("Ninguna") : L("Todas")) }
        añadir?.rotular(L("Añadir \(elegidas.count) al gestor"))
        añadir?.encendido = !elegidas.isEmpty
        añadir?.activo = !elegidas.isEmpty
    }
}
