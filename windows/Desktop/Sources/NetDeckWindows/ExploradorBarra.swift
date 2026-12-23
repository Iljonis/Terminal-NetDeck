import Foundation
import NetDeckCore
import WinUI

// La barra de iconos del explorador y sus menús, con los botones, el orden y los pasos al estrecharse del Mac
// (`fullToolbar`, `localToolbar` y `compactToolbar`). // no verificado en Windows

/// Los controles de la barra. Los botones son siempre los mismos: al pintar sólo se encienden, apagan o esconden.
@MainActor
final class BarraExplorador {
    let view = Border()
    let panelLocal = Button(), atras = Button(), adelante = Button(), arriba = Button(), inicio = Button(), actualizar = Button()
    let nuevaCarpeta = Button(), subir = Button(), descargar = Button(), renombrar = Button(), editar = Button(), borrar = Button()
    let enExplorador = Button(), mas = Button(), ojo = Button(), ocultar = Button()
    let huecoModo = Border(), huecoEnviar = Border()
    let filtro = CampoBuscar(L("Filtrar"), id: "SFTP_Filtro")
    let rayas = [Border(), Border()]
    /// Los iconos y las rayas, en su orden.
    var piezas: [FrameworkElement] = []
    var enviar: BotonNeon?
    var iconoOjo, iconoPanelLocal: IconoBarra?

    /// Cuánto cabe (`ViewThatFits` del Mac): entera; sin atrás, adelante ni renombrar; además, «Vista gráfica / Consola» sólo
    /// con sus iconos; la mínima, con lo demás en «⋯»; y, en un panel de la vista dividida, casi todo en «⋯» (y si ni así, sin
    /// el selector: al ocultar el panel local vuelve a caber).
    enum Paso: Int, CaseIterable { case entera, estrecha, iconos, minima, justa, solo }
    var paso = Paso.entera
}

extension ExploradorSFTP {
    func montarBarra() {
        let b = barra
        b.piezas = compacto
            ? [b.atras, b.arriba, b.inicio, b.actualizar, b.subir, b.descargar, b.editar, b.borrar, b.mas]
            : local
            ? [b.atras, b.adelante, b.arriba, b.inicio, b.actualizar, b.rayas[0], b.nuevaCarpeta, b.renombrar, b.borrar, b.enExplorador, b.mas]
            : [b.panelLocal, b.huecoModo, b.rayas[0], b.atras, b.adelante, b.arriba, b.inicio, b.actualizar, b.rayas[1], b.nuevaCarpeta,
               b.subir, b.descargar, b.huecoEnviar, b.renombrar, b.editar, b.borrar, b.mas]
        let izquierda = EstiloMac.actual.enLinea(b.piezas, separacion: compacto ? 3 : 6)
        let derecha = EstiloMac.actual.enLinea(compacto ? [b.ocultar] : [b.filtro.view, b.ojo], separacion: 6)
        b.view.child = PiezasExplorador.enFila([(.auto, [izquierda]), (.star, []), (.auto, [derecha])])
        b.view.padding = compacto ? Thickness(left: 6, top: 6, right: 6, bottom: 6) : Thickness(left: 10, top: 6, right: 10, bottom: 6)
        b.view.borderThickness = Thickness(left: 0, top: 0, right: 0, bottom: 1)
        b.filtro.caja.textChanged.addHandler { [weak self] _, _ in
            guard let self, browser.filter != barra.filtro.caja.text else { return }
            browser.filter = barra.filtro.caja.text
        }
        let ordenes: [(Button, (ExploradorSFTP) -> Void)] = [
            (b.panelLocal, { $0.alternarLocal?() }), (b.atras, { $0.browser.goBack() }), (b.adelante, { $0.browser.goForward() }),
            (b.arriba, { $0.browser.goUp() }), (b.inicio, { $0.browser.open($0.browser.home) }), (b.actualizar, { $0.actualizar() }),
            (b.nuevaCarpeta, { $0.browser.askNewFolder() }), (b.subir, { $0.subir() }),
            (b.descargar, { $0.descargar($0.browser.selectedEntries) }), (b.renombrar, { $0.renombrar() }),
            (b.editar, { if let e = $0.laElegida { $0.browser.edits?.edit(e) } }), (b.borrar, { $0.browser.askDelete($0.browser.selectedEntries) }),
            (b.enExplorador, { $0.mostrarEnExplorador($0.browser.selectedEntries) }), (b.ojo, { $0.browser.showHidden.toggle() }),
            (b.ocultar, { $0.alOcultar?() })
        ]
        for (boton, orden) in ordenes { boton.click.addHandler { [weak self] _, _ in if let self { orden(self) } } }
    }

    /// Una sola elegida (renombrar y editar).
    private var laElegida: RemoteEntry? {
        let todas = browser.selectedEntries
        return todas.count == 1 ? todas[0] : nil
    }

    private func renombrar() { if let e = laElegida { browser.askRename(e) } }

    private func actualizar() { if browser.state == .connected { browser.refresh() } else { reconectar() } }

    func ponerSelector() {
        barra.huecoModo.child = selector?.vista
        barra.huecoModo.verticalAlignment = .center
        ajustarBarra()
    }

    func vestirBarra(_ e: EstiloMac) {
        let b = barra
        b.view.background = e.barra
        for raya in b.rayas {
            raya.child = e.raya(vertical: true)
            raya.height = 20
            raya.margin = Thickness(left: 2, top: 0, right: 2, bottom: 0)
            raya.verticalAlignment = .center
        }
        let iconos: [(Button, String, String, String)] = [
            (b.atras, Glifo.atras, L("Atrás"), "SFTP_Atras"), (b.adelante, Glifo.adelante, L("Adelante"), "SFTP_Adelante"),
            (b.arriba, Glifo.arriba, L("Carpeta de arriba"), "SFTP_Arriba"), (b.inicio, Glifo.inicio, L("Tu carpeta de inicio"), "SFTP_Inicio"),
            (b.actualizar, Glifo.recargar, L("Actualizar"), "SFTP_Actualizar"),
            (b.nuevaCarpeta, Glifo.nuevaCarpeta, L("Nueva carpeta"), "SFTP_NuevaCarpeta"),
            (b.subir, Glifo.subir, L("Subir archivos de este equipo (las carpetas, arrastrándolas)"), "SFTP_Subir"),
            (b.descargar, Glifo.descargar, L("Descargar a este equipo"), "SFTP_Descargar"),
            (b.renombrar, Glifo.editar, L("Renombrar"), "SFTP_Renombrar"),
            (b.editar, Glifo.editarArchivo, L("Editar en tu editor de texto: al guardar se sube al servidor"), "SFTP_Editar"),
            (b.enExplorador, Glifo.exploradorWindows, L("Mostrar en el Explorador"), "Local_EnExplorador"),
            (b.mas, Glifo.masOpciones, L("Más"), "SFTP_Mas"),
            (b.ocultar, Glifo.panelDerecho, L("Ocultar el explorador (Ctrl+Mayús+B)"), "SFTP_Ocultar")
        ]
        for (boton, glifo, ayuda, id) in iconos { e.vestirIcono(boton, glifo, ayuda: ayuda, id: id) }
        e.vestirIcono(b.borrar, Glifo.borrar, ayuda: local ? L("Llevar a la papelera") : L("Borrar"), id: "SFTP_Borrar", tinte: e.mal)
        b.iconoOjo = e.vestirIcono(b.ojo, Glifo.ocultos, ayuda: L("Mostrar los archivos ocultos (.algo)"), id: "SFTP_Ocultos")
        b.iconoPanelLocal = e.vestirIcono(b.panelLocal, Glifo.barraLateral, ayuda: localVisible ? L("Ocultar el panel local")
                                              : L("Panel local: las carpetas de este equipo al lado"), id: "SFTP_PanelLocal")
        b.iconoPanelLocal?.marcar(activo: localVisible)
        b.mas.flyout = MenuTema.alAbrir { [weak self] in self?.opcionesMas() ?? [] }
        let enviar = BotonNeon(L("Enviar a…"), glifo: Glifo.enviar, tinte: e.tema.accent2, estilo: e, id: "SFTP_EnviarA")
        enviar.boton.flyout = MenuTema.alAbrir { [weak self] in self.map { $0.opcionesEnviar($0.browser.selectedEntries) } ?? [] }
        ToolTipService.setToolTip(enviar.boton, L("Copiar directamente a otro servidor abierto (en memoria, sin pasar por el disco de este equipo)"))
        b.enviar = enviar
        b.huecoEnviar.child = enviar.vista
        b.huecoEnviar.verticalAlignment = .center
        b.filtro.vestir(e)
        selector?.pintar()
        ajustarBarra()
    }

    /// Qué se puede pulsar ahora.
    func pintarBarra() {
        let b = barra, listo = browser.state == .connected, elegidas = browser.selectedEntries
        EstiloMac.activar(b.atras, !browser.back.isEmpty)
        EstiloMac.activar(b.adelante, !browser.forward.isEmpty)
        EstiloMac.activar(b.arriba, listo && browser.path != "/")
        for boton in [b.inicio, b.nuevaCarpeta, b.subir, b.enExplorador] { EstiloMac.activar(boton, listo) }
        for boton in [b.descargar, b.borrar] { EstiloMac.activar(boton, !elegidas.isEmpty) }
        EstiloMac.activar(b.renombrar, elegidas.count == 1)
        EstiloMac.activar(b.editar, listo && elegidas.count == 1 && RemoteEdits.canEdit(elegidas[0]))
        ToolTipService.setToolTip(b.actualizar, listo || local ? L("Actualizar") : L("Reconectar"))
        b.enviar?.encendido = !elegidas.isEmpty
        b.iconoOjo?.cambiar(glifo: browser.showHidden ? Glifo.ver : Glifo.ocultos)
        b.iconoOjo?.marcar(activo: browser.showHidden)
    }

    // MARK: - cuánta barra cabe

    private func escondidas(en paso: BarraExplorador.Paso) -> [FrameworkElement] {
        let b = barra
        var fuera: [FrameworkElement] = dosPaneles ? [b.subir, b.descargar, b.huecoEnviar] : []        // (las flechas del medio)
        if alternarLocal == nil { fuera.append(b.panelLocal) }
        switch paso {
        case .entera: fuera.append(b.mas)
        case .estrecha, .iconos: fuera += [b.mas, b.atras, b.adelante, b.renombrar]
        case .minima: fuera += [b.adelante, b.nuevaCarpeta, b.renombrar] + b.rayas + (local ? [] : [b.atras, b.subir, b.descargar, b.huecoEnviar])
        case .justa, .solo:
            let quedan = local ? [b.arriba, b.mas] : paso == .solo ? [b.panelLocal, b.mas] : [b.panelLocal, b.huecoModo, b.mas]
            fuera += b.piezas.filter { pieza in !quedan.contains { $0 === pieza } }
        }
        return fuera
    }

    /// Lo que ocupa: márgenes, iconos de 30, rayas de 5 y 6 entre piezas; y el filtro (110 como poco) y el ojo.
    private func necesita(_ paso: BarraExplorador.Paso) -> Double {
        let b = barra, fuera = escondidas(en: paso)
        let soloIconos = paso.rawValue >= BarraExplorador.Paso.iconos.rawValue
        // (sin el filtro, los 6 de menos son los de la primera pieza, que no lleva hueco delante)
        var total = paso.rawValue >= BarraExplorador.Paso.minima.rawValue ? 20.0 - 6 : 20.0 + 8 + 110 + 6 + 30
        for pieza in b.piezas where !fuera.contains(where: { $0 === pieza }) {
            let suyo = pieza === b.huecoModo ? selector?.ancho(soloIconos: soloIconos) ?? 0
                : pieza === b.huecoEnviar ? BotonNeon.ancho(L("Enviar a…"), EstiloMac.actual)
                : b.rayas.contains { $0 === pieza } ? 5 : 30
            total += 6 + suyo
        }
        return total
    }

    func ajustarBarra() {
        guard !compacto, !barra.piezas.isEmpty else { return }
        let pasos: [BarraExplorador.Paso] = local ? [.entera, .minima, .justa] : BarraExplorador.Paso.allCases
        let paso = pasos.first { necesita($0) <= ancho } ?? pasos[pasos.count - 1]
        let fuera = escondidas(en: paso), minima = paso.rawValue >= BarraExplorador.Paso.minima.rawValue
        barra.paso = paso
        for pieza in barra.piezas { pieza.visibility = fuera.contains { $0 === pieza } ? .collapsed : .visible }
        selector?.soloIconos = paso == .iconos || minima
        barra.filtro.view.visibility = minima ? .collapsed : .visible
        barra.ojo.visibility = barra.filtro.view.visibility
        barra.filtro.view.width = min(dosPaneles ? 150 : 200, max(110, 110 + ancho - necesita(paso)))
        // (sin el campo a la vista, un filtro puesto escondería archivos sin decirlo)
        if minima, !browser.filter.isEmpty {
            barra.filtro.caja.text = ""
            browser.filter = ""
        }
    }

    // MARK: - menús

    /// «⋯» del lateral y de la barra mínima: lo que no cabe en la barra.
    private func opcionesMas() -> [MenuTema.Entrada] {
        let listo = browser.state == .connected, elegidas = browser.selectedEntries, copias = !compacto && !dosPaneles
        let justa = !compacto && barra.paso.rawValue >= BarraExplorador.Paso.justa.rawValue      // (casi todo está aquí)
        var out: [MenuTema.Entrada] = []
        if justa {
            out = [.orden(L("Atrás"), Glifo.atras, activa: !browser.back.isEmpty) { [weak self] in self?.browser.goBack() },
                   .orden(L("Carpeta de arriba"), Glifo.arriba, activa: listo && browser.path != "/") { [weak self] in self?.browser.goUp() },
                   .orden(L("Tu carpeta de inicio"), Glifo.inicio, activa: listo) { [weak self] in
                       if let self { browser.open(browser.home) }
                   },
                   .orden(listo || local ? L("Actualizar") : L("Reconectar"), Glifo.recargar) { [weak self] in self?.actualizar() },
                   .separador]
        }
        out.append(.orden(L("Nueva carpeta…"), Glifo.nuevaCarpeta, activa: listo) { [weak self] in self?.browser.askNewFolder() })
        if copias {
            out += [.orden(L("Subir aquí…"), Glifo.subir, activa: listo) { [weak self] in self?.subir() },
                    .orden(L("Descargar…"), Glifo.descargar, activa: !elegidas.isEmpty) { [weak self] in self?.descargar(elegidas) }]
        }
        out += [.orden(L("Renombrar…"), Glifo.editar, activa: elegidas.count == 1) { [weak self] in self?.renombrar() },
                .orden(browser.showHidden ? L("Esconder los ocultos") : L("Mostrar los ocultos"),
                       browser.showHidden ? Glifo.ocultos : Glifo.ver) { [weak self] in self?.browser.showHidden.toggle() }]
        if justa {
            out.append(local
                ? .orden(L("Mostrar en el Explorador"), Glifo.exploradorWindows, activa: listo) { [weak self] in self?.mostrarEnExplorador(elegidas) }
                : .orden(L("Editar…"), Glifo.editarArchivo, activa: listo && laElegida.map(RemoteEdits.canEdit) == true) { [weak self] in
                    if let self, let e = laElegida { browser.edits?.edit(e) }
                })
            out.append(.orden(local ? L("Llevar a la papelera") : L("Borrar…"), Glifo.papelera, activa: !elegidas.isEmpty, peligro: true) { [weak self] in
                self?.browser.askDelete(elegidas)
            })
        }
        return copias || compacto ? out + [.separador] + opcionesEnviar(elegidas) : out
    }

    /// El menú de una fila: sobre lo elegido si la fila está entre ello.
    func opcionesFila(_ entry: RemoteEntry) -> [MenuTema.Entrada] {
        let lista = objetivos(entry)
        var out: [MenuTema.Entrada] = []
        if entry.isDirectory {
            out += [.orden(L("Abrir"), Glifo.carpetaAbierta) { [weak self] in self?.browser.open(entry.path) },
                    .orden(browser.expanded.contains(entry.path) ? L("Plegar") : L("Desplegar aquí"), Glifo.desplegarAqui) { [weak self] in
                        self?.browser.toggle(entry)
                    }]
        }
        if let alOtro {
            out.append(.orden(local ? L("Subir al servidor") : L("Bajar al panel local"),
                              local ? Glifo.haciaDerecha : Glifo.haciaIzquierda) { alOtro(lista) })
        }
        if local {
            out.append(.orden(L("Mostrar en el Explorador"), Glifo.exploradorWindows) { [weak self] in self?.mostrarEnExplorador(lista) })
        } else {
            out.append(.orden(L("Descargar…"), Glifo.descargar) { [weak self] in self?.descargar(lista) })
            out += opcionesEnviar(lista)
        }
        out += [
            .separador,
            .orden(L("Renombrar…"), Glifo.editar, activa: lista.count == 1) { [weak self] in self?.browser.askRename(entry) },
            .orden(L("Mover a…"), Glifo.moverACarpeta, activa: !browser.moving) { [weak self] in self?.browser.askMove(lista) },
            .orden(L("Copiar la ruta"), Glifo.copiar) { [weak self] in
                if let self { _ = VistaTerminal.escribirPortapapeles(lista.map { self.browser.systemPath($0.path) }.joined(separator: "\r\n")) }
            }
        ]
        if !entry.isDirectory {                      // (el del archivo del clic, aunque haya otros elegidos)
            out.append(.orden(L("Calcular / ver MD5…"), Glifo.md5) { [weak self] in self?.browser.computeMD5(entry) })
            if !local {
                out.append(.orden(L("Editar…"), Glifo.editarArchivo, activa: RemoteEdits.canEdit(entry)) { [weak self] in
                    self?.browser.edits?.edit(entry)
                })
            }
        }
        return out + [.separador, .orden(local ? L("Llevar a la papelera") : L("Borrar…"), Glifo.papelera, peligro: true) { [weak self] in
            self?.browser.askDelete(lista)
        }]
    }

    /// Clic derecho en el hueco de la lista: lo de la carpeta abierta.
    func opcionesCarpeta() -> [MenuTema.Entrada] {
        var out: [MenuTema.Entrada] = [
            .orden(L("Nueva carpeta…"), Glifo.nuevaCarpeta) { [weak self] in self?.browser.askNewFolder() },
            local ? .orden(L("Mostrar en el Explorador"), Glifo.exploradorWindows) { [weak self] in self?.mostrarEnExplorador([]) }
                  : .orden(L("Subir aquí…"), Glifo.subir) { [weak self] in self?.subir() },
            .orden(L("Actualizar"), Glifo.recargar) { [weak self] in self?.browser.refresh() }
        ]
        if let url = browser.route.ftpURL {
            out += [.separador, .orden(L("Abrir también en el Explorador"), Glifo.exploradorWindows) {
                ArchivosExplorador.abrirEnExplorador(url.absoluteString)
            }]
        }
        return out
    }

    /// «Enviar a otro servidor»: los otros exploradores conectados (SFTP o FTP), a la carpeta en la que estén.
    func opcionesEnviar(_ entries: [RemoteEntry]) -> [MenuTema.Entrada] {
        let otros = Self.abiertos.filter { $0 !== self && !$0.local && $0.sistema != nil }
        return [.titulo(L("Enviar a otro servidor"))] + (otros.isEmpty ? [.nota(L("Abre otra pestaña SFTP o FTP y conéctala"))] : otros.map { otro in
            .orden("\(otro.browser.title) → \(otro.browser.path)", otro.esFTP ? Glifo.disco : Glifo.servidor, activa: !entries.isEmpty) { [weak self, weak otro] in
                if let otro { self?.browser.send(entries, to: otro.browser) }
            }
        })
    }
}
