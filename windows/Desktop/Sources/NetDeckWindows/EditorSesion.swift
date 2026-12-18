import Foundation
import NetDeckCore
import WinUI

/// Formulario del gestor para el mismo EditableSession que se lee y guarda en el ssh_config.
final class PanelEditorSesion {
    let view = ScrollViewer()
    var onSave: ((EditableSession, String?) -> Bool)?
    var onConnect: ((EditableSession, Bool) -> Void)?
    var onCancel: (() -> Void)?
    var onElegirClave: (() -> URL?)?

    private let form = StackPanel()
    /// Los botones (y el fallo al guardar), siempre a la vista: fuera de lo que se desplaza, como en el Mac.
    private let pie = StackPanel()
    private let name = TextBox()
    private let group = TextBox()
    private let summary = TextBox()
    private let kind = ComboBox()
    private let host = TextBox()
    private let user = TextBox()
    private let port = TextBox()
    private let jump = ComboBox()
    private let key = TextBox()
    private let legacy = CheckBox()
    private let credential = ComboBox()
    private let serialDevice = TextBox()
    private let serialPorts = ComboBox()
    private let speed = ComboBox()
    private let bits = ComboBox()
    private let parity = ComboBox()
    private let stop = ComboBox()
    private let tema = ComboBox()
    private let fuente = TextBox()
    private let tamano = TextBox()
    private let interlineado = TextBox()
    private let historial = ComboBox()
    private let retroceso = ComboBox()
    private let meta = ComboBox()
    private let prompt = TextBox()
    private let opcionesSSH = TextBox()
    private let notas = TextBox()
    private let error = TextBlock()
    private let conexion = StackPanel()
    private let saltos = StackPanel()
    private let ssh = StackPanel()
    private let passwords = StackPanel()
    private let serie = StackPanel()
    private let perfil = StackPanel()
    private let extra = StackPanel()
    /// El usuario habitual de cada contraseña con nombre y la predeterminada (de Ajustes), para rellenar el usuario al elegir una
    /// y decir cuál se usa sin elegir ninguna.
    var usuariosClave = CredentialUsers()
    var predeterminada: DefaultCredential?
    /// La contraseña que el grupo da a esta sesión, si la sesión no tiene una propia.
    var credencialDelGrupo: String?
    private var draft = EditableSession(name: "")
    private var original: String?
    /// Los alias de las demás sesiones (en minúsculas): el que sale de un nombre con espacios no repite ninguno.
    private var otrosAlias = Set<String>()
    private var loading = false
    private let tipos = SessionProfile.Transport.allCases
    private var credenciales: [String] = []
    private var valoresSalto = [""]
    /// «Más opciones»: plegadas salvo que la sesión ya use alguna.
    private var masOpciones = false
    private var tipoVisible = SessionProfile.Transport.ssh
    private let desplegar = Button()
    private var desplegarTexto: TextBlock?
    private var temas: [String] = []
    private var lineas: [Int] = []
    private var puertos: [String] = []
    private var enfocarNombre = false

    init() {
        form.spacing = 12
        form.maxWidth = 660
        form.padding = Thickness(left: 20, top: 12, right: 20, bottom: 20)
        for panel in [conexion, saltos, ssh, passwords, serie, perfil, extra] { panel.spacing = 6 }
        let cuerpo = ScrollViewer()
        cuerpo.content = form
        cuerpo.verticalScrollBarVisibility = .auto
        cuerpo.horizontalScrollBarVisibility = .disabled
        pie.spacing = 6
        pie.maxWidth = 660
        pie.padding = Thickness(left: 20, top: 10, right: 20, bottom: 4)
        let marco = Grid()
        for unidad in [GridUnitType.star, .auto] {
            let fila = RowDefinition()
            fila.height = GridLength(value: 1, gridUnitType: unidad)
            marco.rowDefinitions.append(fila)
        }
        Grid.setRow(pie, Int32(1))
        marco.children.append(cuerpo)
        marco.children.append(pie)
        view.content = marco
        // (sin desplazamiento propio: así `marco` mide lo que la tarjeta y sólo se desplaza el formulario)
        view.verticalScrollBarVisibility = .disabled
        view.horizontalScrollBarVisibility = .disabled
        view.visibility = .collapsed
        // El TextBox no acepta el foco hasta tener tamaño; además el menú «+» lo devuelve al botón al cerrarse.
        view.layoutUpdated.addHandler { [weak self] _, _ in
            guard let self, enfocarNombre, view.visibility == .visible, name.actualWidth > 0 else { return }
            if (try? name.focus(.keyboard)) == true {
                enfocarNombre = false
                try? name.selectAll()
            }
        }
        kind.selectionChanged.addHandler { [weak self] _, _ in self?.kindChanged() }
        credential.selectionChanged.addHandler { [weak self] _, _ in self?.credencialElegida() }
        user.textChanged.addHandler { [weak self] _, _ in self?.refrescarOpcionesClave() }
        desplegar.click.addHandler { [weak self] _, _ in
            guard let self else { return }
            masOpciones.toggle()
            visibilidad(tipoVisible)
        }
        serialPorts.selectionChanged.addHandler { [weak self] _, _ in
            guard let self, !loading, puertos.indices.contains(Int(serialPorts.selectedIndex)) else { return }
            serialDevice.text = puertos[Int(serialPorts.selectedIndex)]
        }
        for campo in [opcionesSSH, notas] {
            campo.acceptsReturn = true
            campo.textWrapping = .wrap
            campo.minHeight = 60
        }
        error.textWrapping = .wrap
    }

    func show(_ session: EditableSession, original: String?, estilo: EstiloMac,
              credenciales disponibles: [String], saltos disponiblesSaltos: [String]) {
        loading = true
        defer { loading = false }
        draft = session
        self.original = original
        otrosAlias = Set(disponiblesSaltos.map { $0.lowercased() })
        for panel in [form, pie, conexion, saltos, ssh, passwords, serie, perfil, extra] { panel.children.clear() }

        func seccion(_ titulo: String, en panel: StackPanel) {
            panel.children.append(EstiloMac.letra(titulo, tamano: 10, peso: 700, color: estilo.acento2))
        }
        let queEs = EstiloMac.letra(L("Una sesión es un equipo guardado: con un clic entras en él."), tamano: 12, color: estilo.apagado)
        queEs.textWrapping = .wrap
        form.children.append(queEs)
        seccion(L("SESIÓN"), en: form)
        campo(L("Nombre"), name, en: form)
        campo(L("Grupo"), group, en: form)
        campo(L("Descripción"), summary, en: form)
        seccion(L("CONEXIÓN"), en: form)
        cambiarOpciones(kind, tipos.map(\.label), indice: tipos.firstIndex(of: session.kind) ?? 0)
        campo(L("Tipo"), kind, en: form)
        host.placeholderText = "192.0.2.10"
        campo(L("IP o nombre del equipo"), host, en: conexion)
        campo(L("Tu usuario en ese equipo (vacío: \(AppPaths.userName))"), user, en: conexion)
        campo(L("Puerto (vacío: el normal)"), port, en: conexion)
        // (como en el Mac: «voy directo» o una de las sesiones; un salto escrito a mano en el archivo se conserva)
        valoresSalto = [""] + disponiblesSaltos
        if !valoresSalto.contains(session.jump) { valoresSalto.append(session.jump) }
        cambiarOpciones(jump, [L("No, voy directo")] + valoresSalto.dropFirst(),
                        indice: valoresSalto.firstIndex(of: session.jump) ?? 0)
        campo(L("¿Hay que pasar por otro equipo para llegar?"), jump, en: saltos)
        let ayudaSalto = EstiloMac.letra(L("Elige el equipo intermedio (bastión). Tiene que estar guardado como sesión. La app pasa por él sola."),
                                         tamano: 11, color: estilo.apagado)
        ayudaSalto.textWrapping = .wrap
        saltos.children.append(ayudaSalto)
        let filaClave = StackPanel()
        filaClave.orientation = .horizontal
        filaClave.spacing = 8
        key.minWidth = 350
        key.header = L("Clave SSH (sólo si te han dado un archivo de clave)")
        filaClave.children.append(key)
        let buscar = boton(L("Elegir…"), estilo: estilo) { [weak self] in
            guard let self, let archivo = onElegirClave?() else { return }
            key.text = AppPaths.tilde(archivo.path)
        }
        buscar.verticalAlignment = .bottom
        filaClave.children.append(buscar)
        ssh.children.append(filaClave)
        legacy.content = L("Equipo antiguo: márcalo si al conectar sale un error de «no matching…»")
        legacy.isChecked = session.legacy
        ssh.children.append(legacy)

        seccion(L("CONTRASEÑA DE ESTE EQUIPO"), en: passwords)
        credenciales = ["", "-"] + disponibles.filter { !$0.isEmpty && $0 != "-" }
        if !credenciales.contains(session.credential) { credenciales.append(session.credential) }
        cambiarOpciones(credential, [etiquetaPorOmision(usuario: session.user), L("Ninguna del grupo")] + credenciales.dropFirst(2),
                         indice: credenciales.firstIndex(of: session.credential) ?? 0)
        campo(L("Entra con"), credential, en: passwords)
        let aclaracion = EstiloMac.letra(L("Sólo se escribe cuando la pide el usuario de este equipo."), tamano: 11, color: estilo.apagado)
        aclaracion.textWrapping = .wrap
        passwords.children.append(aclaracion)

        recargarPuertos()
        serialDevice.placeholderText = "COM3"
        campo(L("Puerto serie"), serialDevice, en: serie)
        let opcionesSerie = StackPanel()
        opcionesSerie.orientation = .horizontal
        opcionesSerie.spacing = 8
        opcionesSerie.children.append(serialPorts)
        opcionesSerie.children.append(boton(L("Volver a buscar puertos"), estilo: estilo) { [weak self] in self?.recargarPuertos() })
        serie.children.append(opcionesSerie)
        cambiarOpciones(speed, SerialLine.speeds.map(String.init), indice: SerialLine.speeds.firstIndex(of: session.serial.speed) ?? 0)
        cambiarOpciones(bits, ["8", "7", "6", "5"], indice: min(3, max(0, 8 - session.serial.dataBits)))
        cambiarOpciones(parity, [L("Ninguna"), L("Par"), L("Impar")], indice: SerialLine.Parity.allCases.firstIndex(of: session.serial.parity) ?? 0)
        cambiarOpciones(stop, ["1", "2"], indice: min(1, max(0, session.serial.stopBits - 1)))
        campo(L("Velocidad"), speed, en: serie)
        campo(L("Bits de datos"), bits, en: serie)
        campo(L("Paridad"), parity, en: serie)
        campo(L("Bits de parada"), stop, en: serie)

        seccion(L("OPCIONES DE SSH (AVANZADO)"), en: extra)
        extra.children.append(opcionesSSH)
        seccion(L("PERFIL"), en: perfil)
        let catalogo = TemasTerminal.disponibles()
        temas = [""] + catalogo.map(\.id)
        var nombresTemas = [L("Heredar")] + catalogo.map(\.name)
        if !temas.contains(session.terminal.theme) {
            temas.append(session.terminal.theme)
            nombresTemas.append(session.terminal.theme)
        }
        cambiarOpciones(tema, nombresTemas, indice: temas.firstIndex(of: session.terminal.theme) ?? 0)
        lineas = [0] + TerminalHistory.options
        if let guardadas = session.terminal.scrollback, !lineas.contains(guardadas) { lineas.append(guardadas) }
        cambiarOpciones(historial, lineas.map { $0 == 0 ? L("Heredar") : TerminalHistory.label($0) },
                        indice: lineas.firstIndex(of: session.terminal.scrollback ?? 0) ?? 0)
        cambiarOpciones(retroceso, [L("Heredar"), L("Envía DEL (^?)"), L("Envía ^H (equipos antiguos, consolas)")],
                         indice: session.terminal.backspaceSendsCtrlH.map { $0 ? 2 : 1 } ?? 0)
        cambiarOpciones(meta, [L("Heredar"), L("Escribe «@», «#», «|»… (teclado español)"), L("Como Meta (Esc + tecla: emacs, readline)")],
                         indice: session.terminal.optionAsMeta.map { $0 ? 2 : 1 } ?? 0)
        campo(L("Tema"), tema, en: perfil)
        for dato in [fuente, tamano, interlineado] { dato.placeholderText = L("Heredar") }
        campo(L("Fuente"), fuente, en: perfil)
        campo(L("Tamaño"), tamano, en: perfil)
        campo(L("Interlineado"), interlineado, en: perfil)
        campo(L("Líneas guardadas"), historial, en: perfil)
        campo(L("Alt"), meta, en: perfil)
        campo(L("Retroceso"), retroceso, en: perfil)
        campo(L("Prompt (regex)"), prompt, en: perfil)

        masOpciones = !session.extra.isEmpty || session.terminal != TerminalProfile()
        for panel in [conexion, saltos, ssh, serie, passwords] { form.children.append(panel) }
        desplegarTexto = EstiloMac.letra("", tamano: 12, peso: 500, color: estilo.texto)     // (el texto, en `visibilidad`)
        desplegar.content = desplegarTexto
        desplegar.background = estilo.panel
        AutomationProperties.setAutomationId(desplegar, "Editor_MasOpciones")
        form.children.append(desplegar)
        for panel in [extra, perfil] { form.children.append(panel) }
        seccion(L("NOTAS"), en: form)
        form.children.append(notas)
        error.text = ""
        error.foreground = estilo.mal
        pie.children.append(error)

        let acciones = StackPanel()
        acciones.orientation = .horizontal
        acciones.horizontalAlignment = .right
        acciones.spacing = 8
        acciones.children.append(boton(L("Cancelar"), estilo: estilo) { [weak self] in self?.onCancel?() })
        acciones.children.append(boton(L("Conectar"), estilo: estilo) { [weak self] in self?.conectar(guardar: false) })
        let guardar = boton(L("Guardar"), estilo: estilo) { [weak self] in
            guard let self, let session = leer() else { return }
            _ = onSave?(session, self.original)
        }
        AutomationProperties.setAutomationId(guardar, "Editor_Guardar")
        acciones.children.append(guardar)
        acciones.children.append(boton(L("Guardar y conectar"), estilo: estilo) { [weak self] in self?.conectar(guardar: true) })
        pie.children.append(acciones)

        name.text = session.displayName
        name.placeholderText = L("core-01 o Core 01 Madrid")
        ToolTipService.setToolTip(name, L("Alias para ssh y saltos: «\(session.name)»"))    // no verificado en Windows
        group.text = session.group
        host.text = session.host
        user.text = session.user
        port.text = session.port
        summary.text = session.summary
        key.text = session.keyFile
        serialDevice.text = session.serial.device
        fuente.text = session.terminal.fontFamily
        tamano.text = session.terminal.fontSize == 0 ? "" : String(Int(session.terminal.fontSize))
        interlineado.text = session.terminal.lineSpacing == 0 ? "" : String(session.terminal.lineSpacing)
        prompt.text = session.terminal.prompt
        opcionesSSH.text = session.extra.joined(separator: "\n")
        notas.text = session.notes.joined(separator: "\n")
        visibilidad(session.kind)
    }

    func focusName() { enfocarNombre = true }

    private func campo(_ titulo: String, _ control: Control, en panel: StackPanel) {
        if let t = control as? TextBox { t.header = titulo }
        if let c = control as? ComboBox { c.header = titulo }
        panel.children.append(control)
    }

    private func boton(_ texto: String, estilo: EstiloMac, accion: @escaping () -> Void) -> Button {
        let b = Button()
        b.content = EstiloMac.letra(texto, tamano: 12, peso: 500, color: estilo.texto)
        b.background = estilo.panel
        b.click.addHandler { _, _ in accion() }
        return b
    }

    /// Lo que pasa sin elegir ninguna: la del grupo o, si el usuario de este equipo es el de la predeterminada, ésa.
    private func etiquetaPorOmision(usuario: String) -> String {
        if let grupo = credencialDelGrupo { return L("La del grupo: \(grupo)") }
        let escrito = usuario.trimmingCharacters(in: .whitespacesAndNewlines)
        if let predeterminada, !escrito.isEmpty, predeterminada.user == escrito {
            return L("La predeterminada: \(predeterminada.name)")
        }
        return L("La del grupo o la propia de este equipo")
    }

    /// Al escribir el usuario cambia cuál sería la predeterminada: se rehace la primera opción, sin mover la elegida.
    private func refrescarOpcionesClave() {
        guard !loading else { return }
        let elegida = Int(credential.selectedIndex)
        loading = true
        defer { loading = false }
        cambiarOpciones(credential, [etiquetaPorOmision(usuario: user.text), L("Ninguna del grupo")] + credenciales.dropFirst(2),
                        indice: elegida)
    }

    /// Al elegir una contraseña en un equipo sin usuario se escribe el habitual de esa contraseña, a la vista; con otro
    /// usuario no se toca (la contraseña vale también para ése).
    private func credencialElegida() {
        guard !loading, credenciales.indices.contains(Int(credential.selectedIndex)) else { return }
        let nombre = credenciales[Int(credential.selectedIndex)]
        guard let habitual = usuariosClave.prefill(for: nombre, current: user.text) else { return }
        loading = true
        user.text = habitual
        loading = false
        refrescarOpcionesClave()
    }

    private func cambiarOpciones(_ combo: ComboBox, _ valores: [String], indice: Int) {
        combo.items.clear()
        for valor in valores { combo.items.append(valor) }
        combo.selectedIndex = Int32(indice)
    }

    private func recargarPuertos() {
        puertos = SerialLine.devices()
        cambiarOpciones(serialPorts, puertos, indice: puertos.firstIndex(of: serialDevice.text) ?? -1)
        serialPorts.placeholderText = L("(elige uno)")
    }

    private func kindChanged() {
        guard !loading, tipos.indices.contains(Int(kind.selectedIndex)) else { return }
        draft.port = port.text
        draft.setKind(tipos[Int(kind.selectedIndex)])
        port.text = draft.port
        visibilidad(draft.kind)
    }

    private func visibilidad(_ tipo: SessionProfile.Transport) {
        conexion.visibility = tipo.isNetwork ? .visible : .collapsed
        saltos.visibility = tipo.isNetwork && tipo != .ftp ? .visible : .collapsed
        let usaSSH = tipo == .ssh || tipo == .sftp
        ssh.visibility = usaSSH ? .visible : .collapsed
        tipoVisible = tipo
        desplegar.visibility = [.sftp, .ftp].contains(tipo) && !usaSSH ? .collapsed : .visible
        extra.visibility = usaSSH && masOpciones ? .visible : .collapsed
        desplegarTexto?.text = masOpciones ? L("Ocultar las opciones de más") : L("Más opciones (no hace falta tocarlas)")
        passwords.visibility = [.ssh, .telnet, .sftp].contains(tipo) ? .visible : .collapsed
        serie.visibility = tipo == .serial ? .visible : .collapsed
        perfil.visibility = ![.sftp, .ftp].contains(tipo) && masOpciones ? .visible : .collapsed
    }

    private func conectar(guardar: Bool) {
        guard let session = leer() else { return }
        if guardar, onSave?(session, original) != true { return }
        onConnect?(session, guardar)
    }

    private func leer() -> EditableSession? {
        func texto(_ campo: TextBox) -> String { campo.text.trimmingCharacters(in: .whitespacesAndNewlines) }
        func lineas(_ campo: TextBox) -> [String] {
            campo.text.split(whereSeparator: \.isNewline).map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        }
        var s = draft
        // (con espacios: «# @nombre» y un alias sin ellos; una ya guardada, `original`, conserva su alias al renombrarla)
        s.setDisplayName(texto(name), taken: otrosAlias, keepAlias: original != nil)
        s.group = texto(group).isEmpty ? "General" : texto(group)
        s.summary = texto(summary)
        s.host = texto(host)
        s.user = texto(user)
        s.port = texto(port)
        s.jump = valoresSalto[max(0, Int(jump.selectedIndex))]
        s.keyFile = texto(key)
        s.legacy = legacy.isChecked == true
        s.credential = credenciales[max(0, Int(credential.selectedIndex))]
        s.notes = lineas(notas)
        s.extra = lineas(opcionesSSH)
        if s.kind == .serial {
            s.serial = SerialLine(device: texto(serialDevice).uppercased(), speed: SerialLine.speeds[max(0, Int(speed.selectedIndex))],
                                  dataBits: 8 - max(0, Int(bits.selectedIndex)),
                                  parity: SerialLine.Parity.allCases[max(0, Int(parity.selectedIndex))],
                                  stopBits: max(0, Int(stop.selectedIndex)) + 1)
        }
        s.terminal.theme = temas[max(0, Int(tema.selectedIndex))]
        s.terminal.fontFamily = texto(fuente)
        s.terminal.fontSize = Double(texto(tamano)) ?? (texto(tamano).isEmpty ? 0 : -1)
        s.terminal.lineSpacing = Double(texto(interlineado).replacingOccurrences(of: ",", with: "."))
            ?? (texto(interlineado).isEmpty ? 0 : -1)
        let n = self.lineas[max(0, Int(historial.selectedIndex))]
        s.terminal.scrollback = n == 0 ? nil : n
        s.terminal.backspaceSendsCtrlH = retroceso.selectedIndex > 0 ? retroceso.selectedIndex == 2 : nil
        s.terminal.optionAsMeta = meta.selectedIndex > 0 ? meta.selectedIndex == 2 : nil
        s.terminal.prompt = texto(prompt)
        var prueba = SessionFile()
        prueba.sessions = [s]
        if let problema = prueba.problems().first { error.text = problema; return nil }
        return s
    }
}
