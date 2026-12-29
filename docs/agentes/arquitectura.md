# Arquitectura (detalle)

Léelo antes de tocar sesiones, ventanas o pestañas, el entorno de ssh, la importación, las actualizaciones o los
errores. Las reglas en corto están en la raíz (CLAUDE.md / AGENTS.md); aquí, el porqué y los nombres.

- **Sesiones:** se guardan en el archivo propio de la app, en formato ssh_config (`SessionFile`, validado con
  `ssh -G`). `~/.ssh/config` sólo recibe un `Include`, y no hay ningún `sesiones.json` aparte: así `ssh core-01` vale
  desde cualquier terminal. Los datos propios de la app van como anotaciones: `# @grupo` (con `/` para carpetas),
  `# @clave`, `# @clave-grupo`, `# @desc`, `# @telnet`, `# @tipo sftp|ftp|serie|local`, `# @serie /dev/cu.x 9600 8N1`
  y `# @antiguo`. El perfil de cada sesión también: `# @tema`, `# @fuente`, `# @interlineado`, `# @scrollback`,
  `# @teclado`, `# @prompt`. Un nombre con espacios va en `# @nombre` (lo que se ve: lista, pestaña, menús); el
  `Host` es su alias sin espacios (`SessionImporter.validName`), y es lo que guardan saltos, listas, favoritas,
  recientes, túneles y espacios.
- **Ventanas:** hay un `AppCore`, común a todas, con los ajustes, temas, sesiones, Llavero, botones, macros, túneles,
  espacios y resaltado, y con un `abiertas.json` por ventana con su marco. Cada ventana tiene su `AppModel`, con sus
  pestañas, vista dividida, MultiExec, hojas y avisos.
  - Lo común se lee con las propiedades de siempre (`model.settings`…), que reenvían a `AppCore`. Lo que afecta a
    todas las pestañas va por `core.allTabs`.
  - Una pestaña pasa de una ventana a otra sin cortar su conexión: `moveTab(_:to:)`, y `wire` la engancha a la nueva.
  - Los menús actúan sobre `core.front` y se refrescan con `MenuRefresh`, porque SwiftUI no los vuelve a evaluar con
    los cambios `@Observable`. Cada acción comprueba `modalOpen` al hacerse.
- **Entorno de las pestañas:** `TerminalEnvironment`. A ssh no le llegan `LANG` ni `LC_*` salvo que se active; sólo
  `LC_CTYPE=C.UTF-8`, sin el que ssh escribe en octal los acentos de los banners.
- **Importar:** `SessionImporter.safeExtra` quita las opciones que ejecutan órdenes. Los nombres, equipos y usuarios que
  empiezan por `-` se rechazan (`SessionManager.route`). Tamaño máximo, 20 MB.
- **Actualizaciones** (`UpdateChecker`, `UpdateCheck`, `Updater`): se buscan una vez al día, en silencio, y sólo se
  aceptan enlaces https de github.com. Nada se instala sin el clic en «Actualizar ahora». Entonces se baja el .dmg y se
  comprueba: el sha256 que publica GitHub, el mismo id, la versión anunciada y `codesign --verify`. Un ayudante
  sustituye la app al cerrarse (si falla, deja la de antes) y la reabre con sus pestañas. Registro:
  `~/Library/Logs/Terminal NetDeck/actualizar.log`.
- **Errores:** `ErrorLog` escribe en `~/Library/Application Support/Terminal NetDeck/logs/error.log`, con nivel y
  detalle, sin secretos.
- **Accesibilidad y cristal:** con «Reducir transparencia» o «Aumentar contraste», `ThemeStore.current` da el tema
  opaco (`Theme.solid`): ventana, desenfoque y fondo del terminal sin transparencias. El Liquid Glass de macOS 26 sólo
  va con `GlassGroup` + `netdeckGlass` (barra, pestañas, «+») y en los temas «cristal», sólo en lo inactivo: lo
  elegido o encendido (`active`), el aviso y el terminal, opacos. Lo que se pulsa con un gesto propio lleva `pressable`
  (VoiceOver y teclado), los menús con tema, `menuKeyboard`, y `IconButton`/`IconMenu`, la ayuda en `help:` (también
  les da nombre para VoiceOver).

## Lógica común de las pantallas (1.2.5)
Cada pieza está una vez en `Sources/NetDeckCore`; las apps la pintan y, donde hace falta, le dan un `Host` (dónde se guarda,
cómo se conecta). «Mac» y «Win» dicen quién la usa.

- `Sessions/SessionDraft` y `SessionForm`: el gestor de sesiones (archivo sin guardar, elegida, importar) y las opciones y avisos
  de su formulario. Mac `SessionEditor`; Win `GestorSesiones`, `ImportadorSesiones`.
- `Sessions/WorkspaceDraft`: la hoja de espacios de trabajo. Mac `Workspaces`; Win `PanelEspacios`.
- `Security/CredentialCenter` y `CredentialForm`: las credenciales guardadas con sus cambios, de uno en uno, y el formulario de
  una. Mac `CredentialManagement`, `PasswordSettings`; Win `Credenciales`, `HojaCredencial`.
- `Security/SharedPassword`: cambiar una contraseña con la que entran varias sesiones nunca es en silencio: el askpass y FTP
  preguntan (en todas o sólo en ésta, que se queda con una suya), la que se teclea en la pestaña crea una nueva
  (`CredentialCenter.form`) y el formulario de la sesión lo avisa.
- `Productivity/ListDraft`: el editor de listas de equipos. Mac `Sheets`; Win `HojaListas`.
- `Productivity/ButtonDraft`: Ajustes → Botones. Mac `Buttons`; Win `EditorBotones`. Los huecos de un botón, en `ButtonHoles`.
- `Support/EditorAsk`: cómo pregunta un editor común. Mac `ThemedAlert`; Win `Pregunta`.
- `Support/SetupStep`: los 8 pasos del asistente, con su orden y textos. Mac `SetupWizard`; Win `AsistenteInicio`.
- `Input/TabAutomation`: lo que la app escribe en las pestañas de una ventana (teclado con MultiExec, pegado, macros y su
  grabación, botones, listas, contraseñas elegidas a mano). Mac `AppModel`; Win `Automatismos`.
- `Terminal/ConnectionWatch`: la conexión de una pestaña de principio a fin (salto, clave de equipo cambiada, título,
  contraseñas, qué se dice al terminar). Mac `TerminalSession`; Win `PestanaTerminal+Conexion`.
- `Terminal/LogFinder`: la hoja «Buscar en los registros»; busca con `LogSearch`. Mac `LogSearch`; Win `PanelBuscarRegistros`.
- `Terminal/CellText` y `UnderlineShape`: cómo se pinta el texto de una celda (color en negrita o atenuado, qué signos son de
  texto y no emoji, cómo entra cada uno en su hueco, la forma de cada subrayado). Sólo Win (`TemasTerminal`,
  `LetraTerminal`); en el Mac lo hace SwiftTerm.
- `Terminal/TerminalFind`: buscar en la salida. Sólo Win (`PanelBuscarTerminal`); el Mac usa la barra de SwiftTerm.
- `Terminal/WordSelection`: la palabra del doble clic y sus separadores de serie. Mac `TerminalSession`; Win `SeleccionTerminal`.
- `Highlight/HighlightRuleDraft`: el editor de una regla de resaltado. Mac `HighlightEditor`; Win `EditorRegla`.
- `Themes/ThemeLook` y `ThemeSamples`: letra, esquinas y espaciado de la interfaz según el tema; muestras, opciones de fuente y
  avisos de contraste. Las dos apps, en Ajustes → Temas y Fuentes.
- `Remote/RemoteBrowser` y `RemoteBrowserActions`: el explorador SFTP/FTP (conexión, carpeta, árbol, selección) y lo que pregunta
  antes de actuar. Mac `RemoteBrowserView`; Win `ExploradorSFTP`.
- `Remote/RemoteEdits`: «Editar» un archivo remoto (bajar, abrir y subir al guardar). Mac `RemoteBrowserView`; Win `ExploradorBarra`.
- `Remote/SFTPSidePanel`: el explorador al lado del terminal ssh. Mac `SFTPSidePanelView`; Win `ExploradorLateral`.
- `Remote/TransferCenter`: las copias de todas las pestañas; copiar lo hace `TransferRun`. Mac `AppCore`; Win `ColaTransferencias`.
