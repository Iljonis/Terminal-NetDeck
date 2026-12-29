import Foundation
import NetDeckCore
import WinSDK
import WinUI

/// El formulario del gestor, con los apartados y los textos del Mac (`SessionEditor.form`). Se hace al elegir otra sesión, otro
/// tipo o «Más opciones»; mientras se escribe, `Formulario.pintar` pone al día lo que depende de otro campo.
/// // no verificado en Windows
extension GestorSesiones {
    func formulario(_ s: EditableSession) -> StackPanel {
        f = Formulario()
        let porSSH = s.kind == .ssh || s.kind == .sftp, todo = masOpciones || s.hasAdvanced
        apartado(L("SESIÓN"), quienEs(s))
        apartado(L("CONEXIÓN"), conexion(s))
        if porSSH || s.kind == .telnet {
            apartado(L("CONTRASEÑA DE ESTE EQUIPO"), clave(s), pie: L("Sólo se escribe cuando la pide el usuario de este equipo."))
        }
        if s.kind != .ftp { f.vista.children.append(botonMasOpciones()) }
        if todo, porSSH {
            apartado(L("OPCIONES DE SSH (AVANZADO)"), [f.editor(enlace(s, \.extraText), id: "Editor_SSH", alto: 60)],
                     pie: L("Una por línea: LocalForward 8080 192.0.2.1:80 · ServerAliveInterval 30 · …"))
        }
        if todo, s.kind != .sftp, s.kind != .ftp {
            apartado(L("PERFIL"), perfil(s), pie: L("Lo que dejes en «Heredar» sigue a Ajustes. El prompt (p. ej. ^core-\\d+[#>]$) sustituye al genérico para saber que has entrado y para el pegado seguro; una línea que pide contraseña, passphrase u OTP nunca cuenta como prompt."))
        }
        apartado(L("NOTAS"), [f.editor(enlace(s, \.notesText), id: "Editor_Notas", alto: 44)],
                 pie: L("Una por línea; se guardan como comentarios «# …» de la sesión (p. ej. «@proyecto despliegue»)."))
        return f.vista
    }

    // MARK: - apartados

    private func quienEs(_ s: EditableSession) -> [FrameworkElement] {
        let sesion = enlace(s, \.self), aviso = f.nota { sesion.leer().nameNote?.text }
        f.alPintar { [e] in aviso.foreground = sesion.leer().nameNote?.isProblem == true ? e.mal : e.apagado }
        let nombre = Enlace(leer: { sesion.leer().displayName }, escribir: { [weak self] in self?.draft.rename($0) })
        let alArrancar = Enlace(leer: { [weak self] in self?.app.settings.sesionInicio == sesion.leer().name }, escribir: { [weak self] si in
            self?.app.cambiarAjustes { $0.sesionInicio = si ? sesion.leer().name : "" }
            self?.repintar()
        })
        return [
            f.nota(L("Una sesión es un equipo guardado: con un clic entras en él.")),
            e.fila(L("Grupo"), campo: f.campo(enlace(s, \.group), L("Grupo"), id: "Editor_Grupo"), detras: [elegirGrupo(s.id)]),
            e.fila(L("Nombre"), campo: f.campo(nombre, L("core-01 o Core 01 Madrid"), id: "Editor_Nombre")),
            aviso,
            e.fila(L("Descripción"), campo: f.campo(enlace(s, \.summary), L("opcional"), id: "Editor_Descripcion")),
            filaLogo(s),
            rejillaLogos(s),
            e.fila(L("⏻ Abrir al arrancar (sólo una; Ctrl+Alt+K la abre cuando quieras)"), f.interruptor(alArrancar), id: "Editor_AlArrancar"),
        ]
    }

    /// «Logo», con el nombre del elegido a la derecha.
    private func filaLogo(_ s: EditableSession) -> Grid {
        let sesion = enlace(s, \.logo), nombre = EstiloMac.letra("", tamano: 12, color: e.acento)
        f.alPintar {
            nombre.text = SessionLogo(rawValue: sesion.leer())?.name ?? L("Automático (según la conexión)")
            AutomationProperties.setName(nombre, "")             // (que el lector diga el texto, no «Logo»)
        }
        return e.fila(L("Logo"), nombre)
    }

    /// `SessionLogoPicker` del Mac: «A» (automático, vacío) y todos, de 10 en 10 (caben también en Ajustes). Con un id desconocido, ninguno marcado.
    private func rejillaLogos(_ s: EditableSession) -> StackPanel {
        let sesion = enlace(s, \.logo), rejilla = StackPanel(), e = self.e
        rejilla.spacing = 5
        var fila = StackPanel()
        for (i, logo) in ([nil] + SessionLogo.allCases.map { Optional($0) }).enumerated() {
            if i % 10 == 0 {
                fila = StackPanel()
                fila.orientation = .horizontal
                fila.spacing = 5
                rejilla.children.append(fila)
            }
            let id = logo?.id ?? "", nombre = logo?.name ?? L("Automático (según la conexión)")
            let boton = Button(), letra = EstiloMac.letra("A", tamano: 13, peso: 700)
            let dibujo = logo.map { LogoSesion.vista($0, lado: 16, pincel: e.texto) }
            if let dibujo { boton.content = dibujo } else { boton.content = letra }
            boton.width = 30
            boton.height = 30
            boton.minWidth = 0
            boton.minHeight = 0
            boton.padding = Thickness(left: 0, top: 0, right: 0, bottom: 0)
            boton.cornerRadius = EstiloMac.radio(5)
            boton.borderThickness = Thickness(left: 1, top: 1, right: 1, bottom: 1)
            ToolTipService.setToolTip(boton, nombre)
            AutomationProperties.setName(boton, nombre)
            AutomationProperties.setAutomationId(boton, "Logo_\(logo?.id ?? "auto")")
            boton.click.addHandler { _, _ in sesion.escribir(id) }
            var puesto: Bool?
            f.alPintar {
                let elegido = sesion.leer() == id
                if puesto == elegido { return }
                puesto = elegido
                let fondo = elegido ? e.acento : e.panel(alfa: 0.6), borde = e.acento(alfa: elegido ? 1 : 0.25)
                boton.background = fondo
                boton.borderBrush = borde
                // (con el ratón encima, el mismo fondo y el borde de acento)
                EstiloMac.conservarColores(boton, encima: fondo, pulsado: fondo, borde: e.acento)
                let tinta = elegido ? EstiloMac.pincel(e.tema.accent.readable) : e.texto
                letra.foreground = tinta
                dibujo?.fill = tinta
                AutomationProperties.setItemStatus(boton, elegido ? L("elegido") : "")
            }
            fila.children.append(boton)
        }
        return rejilla
    }

    private func conexion(_ s: EditableSession) -> [FrameworkElement] {
        let sesion = enlace(s, \.self), id = s.id
        let tipo = Enlace(leer: { sesion.leer().kind }, escribir: { [weak self] tipo in self?.cambiar(id) { $0.setKind(tipo) } })
        var filas: [FrameworkElement] = [
            fila(L("Tipo"), id: "Editor_Tipo", { SessionProfile.Transport.allCases.map { ($0, $0.label) } }, tipo),
        ]
        if s.kind.isNetwork {
            filas += [
                e.fila(L("IP o nombre del equipo"), campo: f.campo(enlace(s, \.host), "192.0.2.10", id: "Editor_Equipo")),
                e.fila(L("Tu usuario en ese equipo (vacío: \(AppPaths.userName))"),
                       campo: f.campo(enlace(s, \.user), AppPaths.userName, id: "Editor_Usuario")),
                e.fila(L("Puerto (vacío: el normal)"),
                       campo: f.campo(enlace(s, \.port), EditableSession.defaultPort(s.kind), id: "Editor_Puerto")),
            ]
        }
        if s.kind.isNetwork, s.kind != .ftp {
            filas += [
                fila(L("¿Hay que pasar por otro equipo para llegar?"), id: "Editor_Salto",
                     { [weak self] in self?.draft.jumps(of: sesion.leer()) ?? [] }, enlace(s, \.jump)),
                f.nota(L("Elige el equipo intermedio (bastión). Tiene que estar guardado como sesión. La app pasa por él sola.")),
            ]
        }
        if s.kind == .ssh || s.kind == .sftp {
            filas += [
                e.fila(L("Clave SSH (sólo si te han dado un archivo de clave)"),
                       campo: f.campo(enlace(s, \.keyFile), L("(ninguna)"), id: "Editor_ClaveSSH"),
                       detras: [e.boton(L("Elegir…"), id: "Editor_ElegirClaveSSH") { [weak self] in self?.elegirClaveSSH(id) }]),
                e.fila(L("Equipo antiguo: márcalo si al conectar sale un error de «no matching…»"),
                       f.interruptor(enlace(s, \.legacy)), id: "Editor_Antiguo"),
            ]
        }
        switch s.kind {
        case .sftp: filas.append(f.nota(L("Se abre en el explorador gráfico (con el mismo alias, salto, puerto y usuario que ssh); la consola sftp, con un clic. La contraseña, como en ssh.")))
        case .ftp: filas.append(f.nota(L("Se abre en el explorador gráfico de la app (subir, bajar, renombrar, borrar). FTP no va cifrado: si el equipo lo admite, mejor SFTP. La contraseña, del Llavero o se pide.")))
        case .local: filas.append(f.nota(L("Tu shell de inicio en este equipo (como Ctrl+Mayús+T): sin contraseñas ni MultiExec.")))
        case .serial: filas += serie(s)
        case .ssh, .telnet: break
        }
        return filas
    }

    /// Los puertos COM que hay ahora (o el nombre a mano), velocidad y trama.
    private func serie(_ s: EditableSession) -> [FrameworkElement] {
        let linea = enlace(s, \.serial)
        let aviso = f.nota(e.mal) {
            let suya = linea.leer()
            return suya.device.isEmpty || SerialLine.isValidDevice(suya.device) ? nil : suya.problem
        }
        let puerto = f.desplegable(L("Puerto serie"), id: "Editor_PuertoSerie", { [weak self] in
            let hay = self?.puertos ?? [], suyo = linea.leer().device
            return [("", L("(elige uno)"))] + (suyo.isEmpty || hay.contains(suyo) ? [] : [(suyo, L("\(suyo) (no conectado)"))]) + hay.map { ($0, $0) }
        }, enlace(s, \.serial.device))
        let otraVez = e.botonIcono(Glifo.recargar, ayuda: L("Volver a buscar puertos"), id: "Editor_BuscarPuertos") { [weak self] in
            self?.puertos = SerialLine.devices()
            self?.repintar()
        }
        return [
            e.fila(L("Puerto serie"), e.enLinea([puerto, otraVez])),
            e.fila(L("Ruta del puerto"), campo: f.campo(enlace(s, \.serial.device), "COM3", id: "Editor_RutaPuerto")),
            aviso,
            fila(L("Velocidad"), id: "Editor_Velocidad", { SerialLine.speeds.map { ($0, "\($0)") } }, enlace(s, \.serial.speed)),
            e.fila(L("Bits de datos"), f.segmentos([8, 7, 6, 5].map { ($0, "\($0)") }, id: "Editor_Bits", enlace(s, \.serial.dataBits))),
            e.fila(L("Paridad"), f.segmentos([(.none, L("Ninguna")), (.even, L("Par")), (.odd, L("Impar"))], id: "Editor_Paridad",
                                             enlace(s, \.serial.parity))),
            e.fila(L("Bits de parada"), f.segmentos([(1, "1"), (2, "2")], id: "Editor_Parada", enlace(s, \.serial.stopBits))),
            f.nota(L("La app abre el puerto y le aplica velocidad, bits de datos, paridad y bits de parada (sin control de flujo); si el puerto no acepta algún valor, la pestaña lo dice y no se conecta. Para salir, cierra la pestaña.")),
        ]
    }

    private func clave(_ s: EditableSession) -> [FrameworkElement] {
        let id = s.id, sesion = enlace(s, \.self)
        let nueva = e.boton(L("Nueva…"), id: "Editor_ClaveNueva") { [weak self] in
            guard let self else { return }
            app.nuevaCredencial(.init(namedOnly: true, usualUser: draft.session?.user ?? "", session: draft.session?.name ?? "")) { [weak self] ref, mensaje in
                guard let self else { return }
                draft.use(ref.account, users: app.settings.usuariosClave)
                draft.message = mensaje
            }
        }
        ToolTipService.setToolTip(nueva, L("Guardar una contraseña nueva en el Llavero y usarla en esta sesión"))
        let suya = Enlace(leer: { sesion.leer().credential }, escribir: { [weak self] in
            if let self { draft.use($0, users: app.settings.usuariosClave) }
        })
        let propia = f.desplegable(L("Entra con"), id: "Editor_Clave", { [weak self] in self?.clave(de: sesion.leer()).own ?? [] }, suya)
        let paraGrupo = e.parrafo("")
        let compartida = Enlace(leer: { [weak self] in self?.draft.file.groupCredentials[sesion.leer().group] ?? "" }, escribir: { [weak self] in
            self?.draft.file.setGroupCredential($0.isEmpty ? nil : $0, for: sesion.leer().group)
        })
        let delGrupo = f.desplegable(L("Contraseña del grupo"), id: "Editor_ClaveGrupo",
                                     { [weak self] in self?.clave(de: sesion.leer()).group ?? [] }, compartida)
        let usa = f.nota(""), falta = f.nota(L("(no está en el Llavero)"))
        falta.foreground = e.aviso
        falta.margin = Thickness(left: 8, top: 0, right: 0, bottom: 0)
        let cambiarla = e.boton("", id: "Editor_CambiarClave") { [weak self] in
            guard let self, let s = draft.session, s.id == id, let ref = clave(de: s).assigned else { return }
            app.cambiarClave(ref, aviso: draft.sharing(ref, in: app.sessions)) { [weak self] in self?.draft.message = $0 }
        }
        f.alPintar { [weak self] in
            guard let self else { return }
            let s = sesion.leer(), clave = clave(de: s)
            paraGrupo.text = L("Para todo el grupo «\(s.group)»")
            usa.text = clave.inUse
            falta.visibility = clave.missing ? .visible : .collapsed
            cambiarla.visibility = clave.assigned == nil ? .collapsed : .visible
            e.rotular(cambiarla, clave.missing ? L("Guardarla…") : L("Cambiar contraseña…"))
        }
        let abajo = PiezasExplorador.enFila([(.auto, [usa]), (.star, [falta]), (.auto, [cambiarla])])
        for texto in [usa, falta] { texto.verticalAlignment = .center }
        return [e.fila(L("Entra con"), e.enLinea([propia, nueva])), e.fila(paraGrupo, delGrupo, nombre: L("Contraseña del grupo")), abajo]
    }

    private func clave(de s: EditableSession) -> SessionPassword {
        draft.password(of: s, known: app.credenciales.accounts, byDefault: app.settings.credencialPorDefecto)
    }

    private func botonMasOpciones() -> StackPanel {
        let aparte = StackPanel()
        let boton = e.boton(masOpciones ? L("Ocultar las opciones de más") : L("Más opciones (no hace falta tocarlas)"),
                            id: "Editor_MasOpciones") { [weak self] in
            self?.masOpciones.toggle()
            self?.repintar()
        }
        e.apartado(nil, [boton], en: aparte)
        f.alPintar { [weak self] in aparte.visibility = self?.draft.session?.hasAdvanced == true ? .collapsed : .visible }
        return aparte
    }

    /// Perfil de la pestaña (`TerminalProfile`): cada campo, de serie, «Heredar» lo de Ajustes (y sigue sus cambios).
    private func perfil(_ s: EditableSession) -> [FrameworkElement] {
        let temas = TemasTerminal.disponibles()
        let fuentes = AjustesTerminal.fuentes.filter(Arranque.fuentesInstaladas.contains)
        let suyo = enlace(s, \.terminal)
        let aviso = f.nota(e.mal) {
            let escrito = suyo.leer().prompt
            return escrito.isEmpty ? nil : PromptRule.problem(escrito).map { L("Prompt no válido: \($0)") }
        }
        let prompt = f.campo(enlace(s, \.terminal.prompt), L("Heredar (genérico)"), id: "Editor_Prompt")
        prompt.fontFamily = EstiloMac.fuenteMono
        /// Las opciones, con lo que pone ahora Ajustes en lo que se hereda.
        func heredando<V>(_ opciones: @escaping (TerminalProfile, TerminalProfile.Inherited) -> FormOptions<V>) -> () -> FormOptions<V> {
            { [weak self] in
                let perfil = suyo.leer()
                return self.map { opciones(perfil, $0.app.settings.heredado(tema: perfil.theme)) } ?? []
            }
        }
        return [
            fila(L("Tema"), id: "Editor_Tema", heredando { $0.themeOptions($1, all: temas) }, enlace(s, \.terminal.theme)),
            fila(L("Fuente"), id: "Editor_Fuente", heredando { $0.fontOptions($1, installed: fuentes) }, enlace(s, \.terminal.fontFamily)),
            fila(L("Tamaño"), id: "Editor_Tamano", heredando { $0.sizeOptions($1) }, enlace(s, \.terminal.fontSize)),
            fila(L("Interlineado"), id: "Editor_Interlineado", heredando { $0.spacingOptions($1) }, enlace(s, \.terminal.lineSpacing)),
            fila(L("Líneas guardadas"), id: "Editor_Historial", heredando { $0.scrollbackOptions($1) }, enlace(s, \.terminal.savedLines)),
            fila(L("Alt"), id: "Editor_Alt", { TerminalProfile.metaOptions }, enlace(s, \.terminal.optionAsMeta)),
            fila(L("Retroceso"), id: "Editor_Retroceso", { TerminalProfile.backspaceOptions }, enlace(s, \.terminal.backspaceSendsCtrlH)),
            e.fila(L("Prompt (regex)"), campo: prompt),
            aviso,
        ]
    }

    // MARK: - piezas

    private var e: EstiloMac { .actual }

    private func apartado(_ titulo: String, _ filas: [FrameworkElement], pie: String? = nil) {
        let rotulo = EstiloMac.letra(titulo, tamano: 10, peso: 700, color: e.acento2)
        rotulo.characterSpacing = e.espaciado(10, 2)
        f.apartado([rotulo], filas, pie: pie)
    }

    private func cambiar(_ id: Foundation.UUID, _ cambio: (inout EditableSession) -> Void) {
        if let i = draft.file.sessions.firstIndex(where: { $0.id == id }) { cambio(&draft.file.sessions[i]) }
    }

    /// Un dato de esa sesión, aunque se elija otra; si ya no está, lo que tenía.
    private func enlace<V>(_ s: EditableSession, _ cual: WritableKeyPath<EditableSession, V>) -> Enlace<V> {
        let id = s.id
        return Enlace(leer: { [weak self] in (self?.draft.file.sessions.first { $0.id == id } ?? s)[keyPath: cual] },
                      escribir: { [weak self] valor in self?.cambiar(id) { $0[keyPath: cual] = valor } })
    }

    private func fila<V: Equatable>(_ nombre: String, id: String, _ opciones: @escaping () -> FormOptions<V>, _ valor: Enlace<V>) -> Grid {
        e.fila(nombre, f.desplegable(nombre, id: id, opciones, valor))
    }

    // MARK: - acciones

    private func elegirGrupo(_ id: Foundation.UUID) -> Button {
        let flecha = Border()
        flecha.width = 15
        flecha.height = 15
        flecha.cornerRadius = EstiloMac.radio(7.5)
        flecha.borderBrush = e.texto
        flecha.borderThickness = Thickness(left: 1, top: 1, right: 1, bottom: 1)
        let punta = EstiloMac.icono(Glifo.flechaAbajo, tamano: 7, color: e.texto)
        punta.horizontalAlignment = .center
        punta.verticalAlignment = .center
        flecha.child = punta
        let boton = e.botonSuelto("", L("Grupo"), id: "Editor_Grupos") {}
        boton.content = flecha
        boton.flyout = MenuTema.alAbrir { [weak self] in
            (self?.draft.file.groups ?? []).map { grupo in .orden(grupo) { [weak self] in self?.cambiar(id) { $0.group = grupo } } }
        }
        return boton
    }

    private func elegirClaveSSH(_ id: Foundation.UUID) {
        guard let ventana = GetActiveWindow() else { return }
        do {
            guard let url = try SelectorArchivos.abrir(titulo: L("Clave privada"), tipo: L("Todos los archivos"), patron: "*.*",
                                                       owner: ventana) else { return }
            cambiar(id) { $0.keyFile = AppPaths.tilde(url.path) }
        } catch { draft.message = "✗ \(error.localizedDescription)" }
    }
}
