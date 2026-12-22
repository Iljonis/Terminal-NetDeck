import Foundation
import NetDeckCore
import WinUI
import struct UWP.FontWeight

/// «Calcular / ver MD5», como el `MD5Panel` del Mac: una tarjeta encima del explorador con el MD5 de un archivo, para
/// copiarlo o compararlo con uno conocido (el de la web del fabricante, el de `verify /md5` en el equipo…). El archivo
/// se lee entero por su conexión (se puede seguir navegando); cerrar la tarjeta, o desconectar, para la lectura.
/// `@unchecked Sendable`: los controles sólo se tocan en el hilo de WinUI (`enqueue`).
/// no verificado en Windows
final class PanelMD5: @unchecked Sendable {
    /// El fondo en sombra con la tarjeta en medio (un clic fuera la cierra).
    let view = Border()
    /// Ejecuta una acción en el hilo de WinUI (lo pone el explorador).
    var enqueue: (@escaping () -> Void) -> Void = { $0() }

    private enum Estado { case calculando, hecho(String), fallo(String) }

    private let tarjeta = Border()
    private let glifo = TextBlock()
    private let titulo = TextBlock()
    private let detalle = TextBlock()
    private let resultado = StackPanel()
    private let comparar = StackPanel()
    private let conocido = TextBox()
    private let veredicto = TextBlock()
    private let cerrar = Button()
    // la barra de lo leído (dos columnas proporcionales, como la de las copias)
    private let leido = TextBlock()
    private let barra = Grid()
    private let lleno = ColumnDefinition()
    private let vacio = ColumnDefinition()
    private let relleno = Border()

    private var entry: RemoteEntry?
    private var estado = Estado.calculando
    private var bytes: Int64 = 0
    private var generacion = 0
    private var tarea: Task<Void, Never>?

    init() {
        montar()
        view.visibility = .collapsed
        AutomationProperties.setAutomationId(view, "SFTP_MD5")
    }

    private func montar() {
        glifo.fontFamily = EstiloMac.fuenteIconos
        glifo.fontSize = 20
        glifo.text = "\u{E8EF}"                                  // (calculadora)
        glifo.verticalAlignment = .center
        glifo.margin = Thickness(left: 0, top: 0, right: 10, bottom: 0)
        titulo.fontSize = 14
        titulo.fontWeight = FontWeight(weight: 700)
        titulo.textTrimming = .characterEllipsis
        detalle.fontSize = 11
        detalle.textTrimming = .characterEllipsis
        let textos = StackPanel()
        textos.spacing = 3
        textos.children.append(titulo)
        textos.children.append(detalle)

        leido.fontSize = 11.5
        barra.height = 4
        barra.columnDefinitions.append(lleno)
        barra.columnDefinitions.append(vacio)
        barra.children.append(relleno)
        resultado.spacing = 6

        conocido.placeholderText = L("Pega el MD5 (o la línea de md5sum / verify /md5)")
        conocido.fontFamily = EstiloMac.fuenteMono
        conocido.fontSize = 13
        AutomationProperties.setAutomationId(conocido, "SFTP_MD5_Conocido")
        AutomationProperties.setName(conocido, L("Comparar con MD5 conocido"))
        conocido.textChanged.addHandler { [weak self] _, _ in self?.pintarVeredicto() }
        veredicto.fontSize = 11.5
        veredicto.textWrapping = .wrap
        AutomationProperties.setAutomationId(veredicto, "SFTP_MD5_Veredicto")
        comparar.spacing = 6

        cerrar.horizontalAlignment = .right
        cerrar.click.addHandler { [weak self] _, _ in self?.ocultar() }
        AutomationProperties.setAutomationId(cerrar, "SFTP_MD5_Cerrar")

        let pila = StackPanel()
        pila.spacing = 12
        let piezas: [FrameworkElement] = [PiezasExplorador.enFila([(.auto, [glifo]), (.star, [textos])]), resultado,
                                          comparar, cerrar]
        for pieza in piezas { pila.children.append(pieza) }
        tarjeta.child = pila
        tarjeta.maxWidth = 480
        tarjeta.margin = Thickness(left: 12, top: 12, right: 12, bottom: 12)
        tarjeta.padding = Thickness(left: 20, top: 20, right: 20, bottom: 20)
        tarjeta.borderThickness = Thickness(left: 1, top: 1, right: 1, bottom: 1)
        tarjeta.verticalAlignment = .center
        view.child = tarjeta
        view.tapped.addHandler { [weak self] _, args in
            args?.handled = true
            self?.ocultar()
        }
        tarjeta.tapped.addHandler { _, args in args?.handled = true }        // (un clic dentro no la cierra)
        view.keyDown.addHandler { [weak self] _, args in
            guard let args, args.key.rawValue == 27 else { return }          // (Esc)
            args.handled = true
            self?.ocultar()
        }
    }

    /// Abre la tarjeta y lee el archivo. Pedirlo otra vez para el mismo no relee nada (salvo que haya fallado); para
    /// otro, cancela la lectura anterior.
    func calcular(_ nueva: RemoteEntry, en fs: any RemoteFileSystem) {
        if view.visibility == .visible, entry?.path == nueva.path, case .calculando = estado { return }
        if view.visibility == .visible, entry?.path == nueva.path, case .hecho = estado { return }
        ocultar()
        entry = nueva
        estado = .calculando
        bytes = 0
        conocido.text = ""
        view.visibility = .visible
        pintar()
        _ = try? cerrar.focus(.programmatic)
        let gen = generacion
        let etiqueta = fs.label
        tarea = Task { [weak self] in
            do {
                let hash = try await TransferDigest.of(try await fs.openRead(nueva.path)) { n in
                    self?.avisar(gen) { me in
                        me.bytes = max(me.bytes, n)
                        me.pintarLeido()
                    }
                }
                DebugLog.log("md5", "\(etiqueta):\(nueva.path) = \(hash)")
                self?.avisar(gen) { me in
                    me.estado = .hecho(hash)
                    me.pintar()
                    _ = try? me.conocido.focus(.programmatic)
                }
            } catch {
                guard !Task.isCancelled else { return }
                ErrorLog.error("md5", "\(etiqueta):\(nueva.path): \(error.localizedDescription)")
                let motivo = error.localizedDescription
                self?.avisar(gen) { me in
                    me.estado = .fallo(motivo)
                    me.pintar()
                }
            }
        }
    }

    /// Cierra la tarjeta y para la lectura.
    func ocultar() {
        generacion += 1
        tarea?.cancel()
        tarea = nil
        entry = nil
        view.visibility = .collapsed
    }

    /// Sólo si la tarjeta sigue con la misma lectura.
    private func avisar(_ gen: Int, _ cuerpo: @escaping (PanelMD5) -> Void) {
        enqueue { [weak self] in
            guard let self, generacion == gen else { return }
            cuerpo(self)
        }
    }

    // MARK: - pintar

    func aplicarEstilo() {
        let e = EstiloMac.actual
        view.background = EstiloMac.pincel(e.tema.background.opaque, alfa: 0.6)
        tarjeta.background = e.barra
        tarjeta.borderBrush = e.acento(alfa: 0.4)
        tarjeta.cornerRadius = EstiloMac.radio(8)
        glifo.foreground = e.acento
        titulo.foreground = e.texto
        detalle.foreground = e.apagado
        leido.foreground = e.apagado
        barra.background = e.panel(alfa: 0.7)
        relleno.background = e.acento
        if view.visibility == .visible { pintar() }
    }

    private func pintar() {
        guard let entry else { return }
        let e = EstiloMac.actual
        titulo.text = L("MD5 de «\(entry.name)»")
        detalle.text = entry.path + (entry.size.map { " · " + ArchivosExplorador.human($0) } ?? "")
        resultado.children.clear()
        comparar.children.clear()
        var terminado = false
        switch estado {
        case .calculando:
            resultado.children.append(leido)
            resultado.children.append(barra)
            pintarLeido()
        case .hecho(let hash):
            terminado = true
            resultado.children.append(filaHash(hash))
            comparar.children.append(EstiloMac.letra(L("Comparar con MD5 conocido"), tamano: 11.5, peso: 700, color: e.texto))
            comparar.children.append(conocido)
            comparar.children.append(veredicto)
            pintarVeredicto()
        case .fallo(let motivo):
            let texto = EstiloMac.letra("✗ \(motivo)", tamano: 11.5, color: e.mal)
            texto.textWrapping = .wrap
            resultado.children.append(texto)
        }
        comparar.visibility = terminado ? .visible : .collapsed
        cerrar.content = terminado ? L("Cerrar") : L("Cancelar")
    }

    private func pintarLeido() {
        leido.text = L("Leyendo del servidor… \(ArchivosExplorador.human(bytes))")
        let parte = TransferDigest.fraction(read: bytes, size: entry?.size) ?? 0
        lleno.width = GridLength(value: parte, gridUnitType: .star)
        vacio.width = GridLength(value: 1 - parte, gridUnitType: .star)
    }

    private func filaHash(_ hash: String) -> FrameworkElement {
        let e = EstiloMac.actual
        let texto = TextBlock()                       // (sin el recorte de `letra`: el MD5 entero, y se puede seleccionar)
        texto.text = hash
        texto.fontFamily = EstiloMac.fuenteMono
        texto.fontSize = 14
        texto.foreground = e.texto
        texto.isTextSelectionEnabled = true
        texto.textWrapping = .wrap
        texto.verticalAlignment = .center
        AutomationProperties.setAutomationId(texto, "SFTP_MD5_Hash")
        let copiar = Button()
        copiar.content = L("Copiar MD5")
        copiar.margin = Thickness(left: 8, top: 0, right: 0, bottom: 0)
        AutomationProperties.setAutomationId(copiar, "SFTP_MD5_Copiar")
        copiar.click.addHandler { [weak copiar] _, _ in
            VistaTerminal.escribirPortapapeles(hash)
            copiar?.content = L("Copiado")
        }
        return PiezasExplorador.enFila([(.star, [texto]), (.auto, [copiar])])
    }

    private func pintarVeredicto() {
        guard case .hecho(let hash) = estado else { return }
        let e = EstiloMac.actual
        switch TransferDigest.verdict(conocido.text, hash: hash) {
        case true?:
            veredicto.text = L("✓ Coincide: el archivo es idéntico")
            veredicto.foreground = e.bien
        case false?:
            veredicto.text = L("✗ No coincide: el archivo no es el esperado")
            veredicto.foreground = e.mal
        case nil:
            veredicto.text = conocido.text.isEmpty ? L("Pega un MD5 para comprobar el archivo")
                : L("No hay un MD5 (32 caracteres hexadecimales) en lo pegado")
            veredicto.foreground = e.apagado
        }
    }
}
