# Pendientes de Windows (revisión desde el Mac)

Lista de trabajo para la sesión de Windows, por prioridad. Salió de la revisión del PR #7 desde el Mac del 24-11-2026
(agentes de lectura y de implementación). Qué se hizo y cómo se verificó, en `windows/ESTADO.md`; las reglas de paridad con
macOS, en `docs/agentes/paridad.md`. Marca aquí (o borra la línea) lo que cierres y apúntalo en `ESTADO.md`. Sin datos reales.

**Estado a 25-11:** la compilación de la revisión del Mac y los 557 tests están verificados en Windows, y la CI del PR en verde.
De la sección C ya están hechos: C10 (el panel `EdicionRemota` se quitó en la 1.2.5) y la prueba a mano de
MultiExec con órdenes peligrosas. El resto sigue abierto.

### Lo que queda tras la 1.2.5 (23-12) · nada visto aún en un Windows real
- **Probar en un PC:** todas las pantallas nuevas (aspecto, foco, medidas y halo al 125 y 150 %); que la barra de buscar en el
  terminal conserve el foco al abrirla desde un menú; el separador de «Buscar en los registros»; soltar archivos desde el
  Explorador de Windows; y actualizar desde la 1.2.5 (a ella se llega a mano, con Setup.exe encima).
- **256 colores:** subir SwiftTerm de Windows (1.99.3) al del Mac (1.99.6) y derivar los 240 del tema con `paletteColor(index:)`.
- **Mover una pestaña a otra ventana ya abierta:** cada ventana es un proceso.
- **Elegir otro ssh_config** e **instalar fuentes desde la app.**
- **Lista de salto** de la barra de tareas y **movimiento** (el botón que se encoge al pulsar y lo demás de `Motion.swift`).
- **Idioma:** se aplica del todo al volver a abrir la app.
- **Reconectar:** el texto anterior queda arriba, en el historial.
- **En el Mac:** ofrecer «Equipo antiguo» al fallar la negociación (`LegacySSH`), que hoy sólo lo hace Windows.
- No son deuda: opacidad, trazo fino, «Mostrar en el Explorador», Ctrl por ⌘, W10 y W16 (motivos en `docs/agentes/paridad.md`).

### Prueba de la 1.2.1 portable en Windows (autor, 09-12) · rama `windows/arreglos-1-2-1`
Probada la portable descargada de la Release (sha256 correcto) en un Windows 11 limpio. El MSI y el EXE se prueban después.
Objetivo del autor: que la app de Windows sea tan profesional como la del Mac.
- [~] **W1 Fuentes:** el tamaño cambia, pero el tipo de letra no cambia ni en el terminal ni en la app.
- [x] **W2 Instalación (asistente):** los botones «Siguiente», «Atrás»… deben quedar fijos abajo; ahora hay que bajar
  con la rueda para verlos.
- [x] **W3 Tema general:** el ambiente neón no tiene el brillo (glow) que se ve en el Mac.
- [x] **W4 Resaltado:** el desplegable de reglas confunde («Automático», «Reglas incluidas», «Las de la app»,
  «Personalizados»): ¿qué es cada una? Revisar si sobran opciones y explicarlas.
- [x] **W5 Botones · distribución:** más difícil de usar que en el Mac; copiar la distribución del Mac.
- [x] **W6 Botones · ejemplos:** que vengan preconfigurados de ejemplo como en el Mac (Linux, etc.).
- [x] **W7 Botones · tecla asignada:** elegirla con un popup o desplegable (capturar la combinación), no escribiéndola.
- [x] **W8 Registro:** en el asistente de instalación, decir dónde se guardan los registros y poder cambiarlo ya.
- [x] **W9 Terminal · historial:** 5000 líneas por defecto en Mac y Windows; se puede subir, con aviso de que mucho
  historial puede ir lento.
- [x] **W10 Terminal · ratón:** copiar al seleccionar y pegar con clic derecho activados por defecto. La selección va a
  trompicones: no se queda marcada, no sigue al subir o bajar y la rueda deja de ir; el pegado se desactiva solo.
- [x] **W11 Terminal · «Vista dividida»:** no se entiende qué hace ahí (¿la división de paneles?). Explicarlo o moverlo.
- [x] **W12 General · idioma:** «Español (España)» sobra: dejar «Español».
- [x] **W13 Sesiones:** además de «Recargar», un botón para abrir dónde está el archivo (Mac y Windows), que se vea
  aunque la carpeta esté oculta.
- [x] **W14 Sesiones · equipos antiguos:** al abrir algunas importadas sale `Unable to negotiate … no matching key
  exchange method found. Their offer: diffie-hellman-group-exchange-sha1`. Detectarlo (al importar o al conectar) y
  ofrecer en un aviso activar la compatibilidad con equipos antiguos en esa sesión.
- [x] **W15 Actualizaciones (portable):** «Comprobar» no enseña nada. En la portable, actualizar sola sustituyendo la
  carpeta (conservando `datos`), sin mover carpetas a mano.
- [x] **W16 Terminal · REC:** la marca de grabación (● REC) va encima del texto del terminal y tapa lo que hay detrás.
  Moverla a un sitio que no moleste (la barra de estado de abajo o la cabecera del panel).
- **Hecho el 09-12 (sin probar aún en pantalla, falta una portable nueva):** W1 con la fuente por URI de su archivo
  (`FontFileNames` en el núcleo, `Arranque.familia`): queda por ver en la portable que WinUI la carga sin paquete
  (`ms-appx:///Fonts/…`); si no, pasar a `file:///`. W15 hecho después: la portable baja su .zip, comprueba el
  sha256 (sin firma: decisión del autor) y, con «Actualizar ahora», se sustituye sola conservando `datos` (`PortableUpdate`).
  W3: los temas que brillan son los mismos que en el Mac (`Theme.glows`); en Windows el halo se calculaba con σ = r/2 y
  salía la mitad de ancho y más flojo: ahora σ = r (`NeonGlow`).
  **Comparado el 17-12** (neo-tokyo, capturas de `demo-mac` y `demo-windows`); **sin arreglar**:
  - Pestaña elegida, botones y punto de estado: **arreglado el 20-12** (el halo eran 6 aros de 4 px, o de 1,5 en el punto,
    y la tira de pestañas lo cortaba a 4 o 5 px: ahora cae píxel a píxel y a los lados se corta donde el Mac). Falta verlo
    con la pantalla al 125 o 150 %.
  - Botón principal, campo con foco e interruptores de los paneles: **hecho el 20-12** (`BrilloControles`, una capa
    encima de cada hoja). «Confirmar antes de reproducir» ya es un interruptor (1.2.5).
  - La letra de la interfaz según el tema: **hecho en la 1.2.5** (`ThemeLook`).
- **Aviso para Codex (24-12):** `windows/scripts/test.ps1` ya no lleva la lista `$suitesWindows`: pasa todo lo que compila en
  Windows. Lo que no puede correr allí lleva su `#if` con el motivo al lado.
- [ ] **Tests · 14 suites fuera de Windows sólo por compartir archivo** con otra que sí es del Mac: `MultiExecSecretosTests`,
  `MultiExecPeticionesDesconocidasTests`, `RegistroRobustoTests` y `SustituirRemotoTests` (`AuditoriaTests.swift`);
  `EdicionCicloDeVidaTests` y `FTPColaCancelableTests` (`EdicionTransaccionesTests.swift`); `CancelarSinColgarseTests`,
  `RegistroSinCicloTests` y `EditorMientrasGuardaTests` (`TransferenciasTests.swift`); `TunelValidacionTests`,
  `TunelOrdenTests`, `TunelArchivoTests` y `TunelLoopbackTests` (`TunelesTests.swift`); `RemoteSizeTests`
  (`RemoteBrowserTests.swift`). Falta acotar el `#if` de cada archivo y probarlas en GitHub.
- [ ] **Tests · `salidaAtravesDelBufer`** (`ConPTYProcessTests`) no corre en ningún sitio: pide SwiftTerm, que los tests no
  tienen en Windows (`Package.swift`).

### De la revisión de seguridad de la 1.2.2 (13-12, desde el Mac; sin arreglar, gravedad baja)
- [ ] **Portable · script que no arranca:** la app se cierra en cuanto lanza `powershell.exe`; con una directiva de equipo
  `AllSigned` el script no corre y la app no vuelve. Que el script deje una marca al empezar y cerrar sólo al verla.
- [ ] **«Equipo antiguo» con salto:** se ofrece aunque el rechazo venga del bastión, y activarlo en el destino no lo
  arregla. Ofrecerlo sólo si el equipo del mensaje de ssh es el destino (`LegacySSH`).

### Próxima versión (pedido por el autor el 27-11)
- ~~**Botones · categorías en Windows**~~ hecho en la 1.1.1 (`PanelBotones.swift` + `categoriaBotones` en `NetDeckWindows.swift`). Falta probarlo
  en pantalla: crear, renombrar, juntar, subir/bajar, borrar y cambiar la categoría de un botón.
- **Botones · duplicados (Mac y Windows):** avisar desde la interfaz de botones repetidos (mismo nombre en la misma categoría, o la misma orden)
  al crear, editar o importar, y poder verlos y quitarlos. La detección va UNA vez en `NetDeckCore` (`ButtonBar.swift`) con tests, y las dos
  apps sólo la pintan.
- **Windows sin requisitos:** runtime y OpenSSH dentro (1.1.1, ver `ESTADO.md`): comprobar en un PC real que la
  portable se abre sin administrador y que SSH, SFTP, `-J` y túneles van con el OpenSSH incluido.

### A. Hecho en el Mac (ya compilado y probado en Windows el 25-11; se deja como referencia)
Archivos tocados que sólo compilan en Windows:
- `Support/SafeFile.swift` (`replace` con MoveFileExW + reintentos, `write` con reintentos), `Support/WindowsTypes.swift` (`kill`), `Support/SystemTools.swift`
  (`locateWindows`, `telnet`), `Update/UpdateChecker.swift` (`InstallerLock`, `allowUnsigned` sólo DEBUG), `Terminal/SessionLog.swift` (ACL),
  `Sessions/SessionManager.swift` (`requireSafeJump`), `Sessions/ConnectionRoute.swift` (telnet.exe), `Remote/ConPTYProcess.swift` (`write`).
- App: `NetDeckWindows.swift` (`deleteProfile` con `archivoEditable()`, `confirmMultiExec` con
  confirmación de órdenes peligrosas, ruta del ssh_config con `~`), `PanelAjustes.swift`.
- CI: `.github/workflows/windows.yml` sin `continue-on-error`, runner `windows-2022` (con `windows-latest` fallaba `STL1000: expected Clang 22 or newer`; los jobs ya
  estaban en rojo y no se veía). Si el primer run sigue rojo, es un fallo real: léelo.
- Pruebas a ejecutar a mano: borrar una sesión (¿el archivo queda intacto si falla?), MultiExec «Enviar a todas» con `reload` (¿pide confirmar?), telnet directo
  (¿arranca telnet.exe? Es una característica opcional de Windows), registro de sesión en una carpeta ajena (¿ACL sólo tú+SYSTEM?), actualización con el .msi suelto
  (¿se rechaza?), editar dos archivos remotos con el mismo nombre.

### B. Decisiones tomadas (con su porqué)
- **D1** `SystemTools.locate` (cambiada el 27-11, a petición del autor: «como hace Moba, SecureCRT»): primero el Win32-OpenSSH que lleva la app (carpeta `OpenSSH` junto al exe, `incluir-dependencias.ps1`); si no está (compilación de desarrollo), System32\OpenSSH y, si falta, PATH dentro de SystemRoot/Program Files. Quien tenga ssh en otra ruta verá «No está ssh.exe».
- **D2** `Highlighter` y escapes de reposicionamiento (CUP/CUF) de ConPTY: NO se toca todavía. Es una hipótesis (en el banco del Mac, con el volcado «repintado» simulado, IOS perdía
  37 trozos de color y XR 13). Hace falta un volcado REAL de ConPTY: en Windows graba los bytes crudos de `cls` y de un redimensionado en una pestaña ssh a un equipo de pruebas y guárdalos
  en `Tests/` como fixture sin datos reales. Con eso el Mac parchea `Highlighter.line()` (separador para los CSI que no son SGR) y hace la pasada de demo, porque cambia código de macOS.
- **D3** `DangerousCommands` (compartido con macOS): sin ampliar hasta pasar `netdeck-revisor-red` y la demo en el Mac. Candidatas: `ip access-group X in`, `vrf forwarding X`,
  `switchport mode access`, `no neighbor X activate`, `no network …`, `install add … activate`, `request platform software package install`. Las de PowerShell/cmd NO valen la pena:
  las pestañas locales ya no pasan por esa comprobación.
- **D4** `Package.swift`: `swift-crypto` seguirá declarado para todas las plataformas (condicionarlo cambia `Package.resolved` según el equipo y ensucia macOS).
- **D5** `.github/workflows/windows-release.yml` (activo desde el 26-11, sin firma): dos jobs (`build` con permisos de lectura y sin credenciales guardadas; `publish`, el único con `contents: write`), acciones fijadas por SHA, `windows-2022`, versión portable (.zip con `NetDeck.portable`). Se lanza a mano o con un push que cambie ese archivo (no publica); en tags sólo con la variable `WINDOWS_RELEASE=true`. Falta fijar la versión. La firma Authenticode ya no hace falta para actualizarse (1.2.5: basta el sha256 publicado); sigue siendo recomendable, porque sin ella Windows dice «Editor desconocido».
- **D6** Tests desactivados con «pendiente P7»: no se reactivan a ciegas. Orden en Windows: (1) `test.ps1 --no-parallel` sin los `#if !os(Windows)`; (2) si siguen con error 32, Procmon filtrando
  `SHARING VIOLATION` (¿ssh.exe o MsMpEng/SearchProtocolHost?); (3) causa probable: `Data.write(.atomic)` deja el temporal heredable y un `Foundation.Process` lanzado a la vez lo hereda
  (CreateProcessW con bInheritHandles sin lista). Arreglo (a): `SafeFile.write` con temporal por `CreateFileW` no heredable (share READ|WRITE|DELETE) + `SafeFile.replace`; (b) lanzar `ssh -G`
  (`SessionFile.sshCheck`), `KnownHosts` (2) y `Tunnels` con el lanzador de `ChildProcess` (HANDLE_LIST). Cuenta los reintentos de `replace`/`write` en DebugLog para no esconder el problema.
  `copiaObligatoriaAntesDeInstalar` e `ilegibleEsError` usan chmod 0o000: en Windows no impide leer; simular con `CreateFileW(dwShareMode=0)`.

### C. Pendiente de código en Windows (por prioridad)
**Seguridad / datos**
- **Hecho (comprobado el 17-12: el panel ya usa `PasswordBox` y quita los saltos).** C1 Botón de modo `.clave`: la contraseña se escribe en un `TextBox` y se ve (`PanelBotones.swift:17,117,127`). Usar `PasswordBox` en ese modo y quitar saltos de línea (el Mac usa `SecureField`).
- C2 `FileLock.acquire` nil → `CredentialLedger.locked` sigue SIN candado (`CredentialLedger.swift:~329`): registrar y tratar la ausencia de candado como «no escribir sola» (el bloqueo de 15 min puede fallar).
- C3 `WindowsACL.restrict` falla en silencio (`SafeFile.swift`, `SessionFile.swift`, `AppPaths.ensure`, `repairPermissions`): `ErrorLog.warning` una vez con `GetLastError`; las copias `.original`/`.anterior` de `SafeFile.backup` nunca se restringen.
- C4 `ConPTYProcess` sin Job Object (los túneles ya van con `WindowsChild`): `terminate()` sólo mata el ssh raíz; sobreviven askpass y ProxyCommand (`ConPTYProcess.swift`). Reutilizar `WindowsChild`. `commandLine` de ConPTY es otra copia y no entrecomilla tabuladores.
- C5 `PestanaTerminal`, `nuevaVentana` y `Resaltado`: ruta desde `CommandLine.arguments[0]`; usar `GetModuleFileNameW`, como `Arranque`.
- C6 (hecho en el actualizador) Ruta absoluta a `%SystemRoot%\System32` para `powershell.exe` en `NetDeckWindows.wxs`.
- C7 Actualizador: el día que haya certificado, exigir la firma y fijar el firmante; distinguir «UAC cancelado» de «no se pudo lanzar».
  Hecho: `lastUpdateCheck` sólo se guarda si GitHub contesta y la descarga se borra al acabar el instalador.
- C8 `TerminalEnvironment`: con «Enviar el idioma» activo se heredan `SSH_ASKPASS`/`GIT_SSH` (y variantes de mayúsculas); quitarlas siempre en la rama Windows.
- C9 `NETDECK_SFTP_SERVER`, `NETDECK_UPDATE_FAKE`, `NETDECK_ASISTENTE`, `NETDECK_TEMAS` y `NETDECK_DESKTOP_DEMO` (apaga el askpass): acotarlos con `#if DEBUG`.

**Fiabilidad**
- C10 (cerrado en la 1.2.5) `PanelEdicionRemota` no tenía quien lo abriera: se ha quitado con su cableado. Editar un archivo
  remoto se hace desde el explorador, con `RemoteEdit`, que sí comprueba si el remoto ha cambiado.
- C11 FTP: `recv`/`WSAPoll` con error devuelven nil como «fin normal» (un LIST puede salir truncado) y el canal de datos no tiene timeout (`FTPClient.swift:~274,282`).
- C12 (hecho lo de las sesiones: `saveInBackground`) `ImportadorSesiones` lee la carpeta entera en el hilo de UI.
- C13 Resaltado en el hilo de WinUI (`PestanaTerminal.swift:~107`): pasarlo a una cola serial como `netdeck.salida` del Mac (3-8 ms por línea larga medido en macOS).
- C14 (cerrado casi entero: los errores ya van a `ErrorLog`) Queda un `print(error…)` en el arranque de `NetDeckWindows.swift`.
- C15 Líneas partidas entre dos lecturas del `Highlighter` y OSC de título de más de 64 B (ambos también en macOS; ver D2).
- **Hecho (1.2.5, por código; sin ver en Windows).** C18 El foco saltaba a la ✕ al elegir un túnel con el teclado: `FilasDeLista` conserva los
  controles de la lista mientras no cambien sus filas, y la usan todas las hojas con lista.

**Textos**
- **Hecho (comprobado el 17-12: `IdiomaTests` ya recorre `windows/Desktop/Sources` y pasa).** C16 15 claves del asistente sin inglés (`AsistenteInicio.swift` 293, 298, 376, 397, 425, 428, 429, 439, 445, 557-560) y `PestanaTerminal.swift:62` (motivo de SerialPort). `IdiomaTests` sólo recorre `Sources/TerminalNetDeck` y `Sources/NetDeckCore`: añadir `windows/Desktop/Sources`.
- **Hecho (17-12, rama `windows/paridad-paneles`: «Pegar» pega entero y «Pegado seguro…» línea a línea).** C17 El texto de Ajustes dice que el pegado «se pega entero» (`PanelAjustes.swift:~1238`) y el código usa `SafePaster` línea a línea.

### D. Tests (de la revisión de cobertura)
Mover fuera de `#if os(Windows)` para probarla en el Mac: `commandLine`/`quoted`/`windowsEnvironmentBlock` (`ChildProcess.swift`), `UpdateChecker.candidate/checksum/isAllowedDownload/safeFileName` y los
layouts WINTRUST (16/32/88), `AppPaths.tilde` con rutas Windows, `FTPClient.windowsListingLines`, `SerialLine.deviceRuleWindows/deviceForOpen`, `launchProblem`/`systemShells`.
Tests que faltan: ACL con SID exacto + flag PROTECTED + herencia de carpeta (los actuales hacen `guard restrict else return` y pasan sin comprobar); `replace` falla sin tocar `url`; `FileLock` entre procesos; `KeychainStore`
(unicode, vacío, límite de 2560 B del blob, no mezclar servicios); FTP LIST/pasivo. Desactivados que ocultan bugs: `CredentialRenamerTests` Unicode combinante (`:48`) y `CredentialManagementTests:8`,
`AskpassRechazosTests:225` (grupo entero), `SessionKindTests:70/82` y `SessionFileTests:91` (reescribir con `SystemTools`), `AutopassRobustoTests` (se quitaron `#expect` de mensajes), `IdiomaTests:59` (mínimo 400 → 100).

### E. Paridad con el Mac («exactamente igual»)
**Hecho el 18-12 en `windows/paridad-ventana` (sin ver en pantalla):** menú contextual del terminal, aviso al cerrar (`CloseGuard`),
reabrir pestañas y ventanas y recordar la posición (`OpenTabsStore`), gestión de grupos y exportar JSON/CSV (`SessionGroups`), un clic
conecta en la lista de sesiones y los ajustes de la portable en `datos` (`AppDefaults`). Después, también: la barra de estado como en el Mac (G3:
mensajes en un aviso, sólo los importantes), el estado de las pestañas (G6: punto conectando/conectada/cerrada, «•» de salida nueva,
icono de vista dividida) y el reporte de ratón a vim/tmux/mc. **Hecho el 21-12 (misma rama):** llave de
«pide contraseña», título cortado por el centro, formas con contraste alto o filtros de color, ratón sin botón, rueda como
flechas en vim/less y la portada. El panel flotante del aviso de contraseña y el halo y el chaflán de la
portada en neón, hechos también el 21-12.
El cuerpo del PR tenía errores: los modos de botón son los MISMOS que en el Mac (run, type, pass, clave, login, session); importar `.tema` SÍ existe; MD5 existe a medias («Calcular MD5»); `ButtonFile.merge/render/renameGroup/moveGroup`,
`SessionExport`, `OpenWindows`, `GroupTree`, `JumpBatchRunner`, `MacroLibrary`, `TunnelLibrary` ya están en NetDeckCore: sólo falta la interfaz. Las ~15 claves sin inglés son 15 de 664.
**Hecho en la 1.2.5:** el resto de la interfaz. Lo que queda, en «Lo que queda tras la 1.2.5», arriba.
Las extracciones al núcleo que se proponían aquí están hechas (`docs/agentes/arquitectura.md`).

### F. Antes de fusionar a main
- Pasada completa en el Mac (`./test.sh` + `tools/verificar_demo.sh`): `./test.sh` ya está en verde con estos cambios; falta la demo (la hace el autor).
- Instalación en máquina limpia sin Windows App Runtime + asistente en el primer arranque del MSI.
- CI de Windows en verde de verdad (ver A) y decidir si `Privacidad` es el único check obligatorio (el filtro `paths` deja PRs sin `build`/`test`).
- `windows/ESTADO.md` tiene mojibake en varias líneas; `windows/scripts/desktop.ps1` y `windows/installer/preparar-instalador.ps1` llevan acentos sin BOM (PowerShell 5.1 los leería mal).
- PR #6 (borrador «Propuesta») sigue abierto: ciérralo o fusiónalo cuando el #7 lo sustituya.

### G. Paridad visual Mac ↔ Windows (revisión del 25-11, por lectura de código y de las capturas `docs/capturas/windows-*.png`)
**Criterio del autor (26-11):** la apariencia mantiene la esencia de NetDeck (sus temas, colores, iconos y tipografía) con el estilo del Mac
en las ventanas emergentes, menús, diálogos y el resto del marco; nada de controles WinUI con su aspecto por defecto.
Clases: **A** = dato o constante que puede vivir en NetDeckCore y compartirse; **B** = sólo interfaz WinUI; **C** = limitación de la
plataforma. Rutas: `M` = `Sources/TerminalNetDeck/`, `W` = `windows/Desktop/Sources/NetDeckWindows/`. No comprobado: modo claro, ventana
estrecha (Windows no fija tamaño mínimo y ~13 iconos pueden recortarse; el Mac sí, `AppCore.swift:247`), foco y flechas en los flyouts y el aspecto
real de los menús de Windows.

Por impacto visible:
1. **Hecho (1.2.5).** Paneles con el tema.
2. **Hecho (1.2.5).** Confirmaciones y avisos: `Pregunta`, dentro de la ventana y con el foco en el campo.
3. **Hecho (18-12).** Barra de estado: `StatusNotice`.
4. **Hecho (1.2.5).** Barra de iconos: `ToolbarLayout`.
5. **Hecho (1.2.5).** Estado activo y ratón encima de los iconos: `IconoBarra`.
6. **Hecho (18 y 21-12).** Pestañas: `TabStatus`, «•», llave y título cortado por el centro.
7. **Hecho (1.2.5).** Menús contextuales con el tema (`MenuTema`). Falta «Mover a la ventana…» (cada ventana es un proceso).
8. **Hecho (1.2.5).** Menú «+» con su raya de neón.
9. **Hecho (1.2.5).** Barra lateral, con el buscador propio (`CampoBuscar`).
10. **Hecho (1.2.5).** Barra de botones: 32 px, tecla en el botón y relleno con halo al pasar el ratón.
11. **Hecho (1.2.5).** Ajustes: 1000×720, con las secciones y los controles del Mac.
12. **Hecho (1.2.5).** Tipografía de la interfaz: `ThemeLook`.
13. **Hecho (1.2.5).** Esquinas, halo y espaciado según el tema: `ThemeLook`, `NeonGlow`.
14. **Hecho (1.2.5).** Asistente a ventana entera, con los 8 pasos de `SetupStep`.
15. **Hecho (1.2.5).** Pegado seguro: se edita el texto antes y va también a MultiExec.
16. **Hecho (18-12).** Menú contextual del terminal (`MenuTerminal`).
17. **Hecho (1.2.5).** Iconos: glifos revisados. El trazo de Segoe Fluent no es el de SF Symbols (plataforma).

Limitaciones de plataforma (C): cristal real (la UI de Windows es opaca), botones del sistema y el renderizado de iconos.

**Por hacer:** una lista común de los menús (título, orden y atajo) y un test que compare los de las dos apps:
`comprobar_paridad.sh` sólo detecta cuerpos duplicados, no datos distintos.
