// Textos en inglés de la interfaz. Clave: el texto en castellano tal como está en `L("…")`, con %@ en lugar de
// cada valor interpolado (y %% por cada %). Lo comprueba IdiomaTests: toda clave del código tiene que estar aquí.
enum Ingles {
    static let textos: [String: String] = [
        "No está %@ en este PC": "%@ not found on this PC",
        "No está telnet.exe en este PC: actívalo en «Características de Windows» (Cliente Telnet)":
            "telnet.exe not found on this PC: turn on “Telnet Client” in Windows Features",
        "Desconecta FTP y espera a que terminen las transferencias antes de renombrar": "Disconnect FTP and wait for transfers to finish before renaming",
        "Espera a que termine el renombrado de la credencial": "Wait for the credential rename to finish",
        "%@ (con nombre)": "%@ (named)",
        "%@ (equipo)": "%@ (device)",
        "; revisa estos archivos antes de borrar ninguna: %@": "; review these files before deleting either entry: %@",
        "; se han restaurado los archivos modificados": "; modified files have been restored",
        "Al renombrarla se actualizan sus asignaciones en sesiones, grupos, botones, listas y la predeterminada.": "Renaming updates its assignments in sessions, groups, buttons, lists and the default credential.",
        "Contraseña nueva (opcional)": "New password (optional)",
        "Credencial renombrada: %@": "Credential renamed: %@",
        "Deja ambos campos vacíos para conservar la contraseña. Renombrar conserva también su bloqueo por fallo.": "Leave both fields empty to keep the password. Renaming also preserves its failure block.",
        "Editar credencial": "Edit credential",
        "Editar credencial…": "Edit credential…",
        "El archivo %@ ha cambiado mientras se renombraba: no se sobrescribe": "File %@ changed during renaming: it will not be overwritten",
        "El nombre o la cuenta de la credencial no es válido": "The credential name or account is invalid",
        "Espera a que termine la autenticación pendiente antes de renombrar": "Wait for the pending authentication to finish before renaming",
        "Guarda y cierra los otros editores antes de renombrar una credencial": "Save and close the other editors before renaming a credential",
        "Guardada como «%@». Se conserva «%@» porque todavía la usa una sesión o configuración externa.": "Saved as “%@”. “%@” is kept because a session or external configuration still uses it.",
        "Guardada como «%@»; no se pudo borrar la entrada anterior: %@": "Saved as “%@”; could not delete the previous entry: %@",
        "La credencial que quieres renombrar ya no está en el Llavero": "The credential you want to rename is no longer in Keychain",
        "La cuenta propia corresponde a ese usuario y equipo. Para contraseñas distintas según el servicio, usa credenciales con nombre.": "A device account belongs to that user and device. Use named credentials for different passwords on different services.",
        "Las asignaciones que la usen quedarán sin contraseña guardada.": "Assignments using it will have no stored password.",
        "No se ha completado el renombrado: %@. Se conservan las dos entradas del Llavero": "Renaming was not completed: %@. Both Keychain entries are kept",
        "No se puede cambiar el tipo de una credencial al renombrarla": "A credential’s type cannot change when renaming it",
        "Nueva credencial": "New credential",
        "Por ejemplo: Red principal": "For example: Main network",
        "Se guarda únicamente en el Llavero de macOS.": "Stored only in macOS Keychain.",
        "Sin coincidencias": "No matches",
        "Una lista usa una cuenta compartida por dos tipos de credencial: revísala antes de renombrar": "A list uses an account shared by two credential types: review it before renaming",
        "Ya existe una contraseña con ese nombre o cuenta": "A password with that name or account already exists",
        "Ya existe una credencial con ese nombre o cuenta": "A credential with that name or account already exists",
        "Ya se está modificando una credencial": "A credential is already being modified",
        "el nombre o la cuenta lleva caracteres de control": "the name or account contains control characters",
        "falta el nombre o la cuenta de la contraseña": "the password name or account is missing",
        "la contraseña lleva un carácter nulo": "the password contains a null character",
        "la cuenta debe tener el formato usuario@equipo, sin espacios": "the account must use the user@device format, without spaces",
        "tu.usuario": "your.user",
        "«-» está reservado para la contraseña propia del equipo": "“−” is reserved for the device’s own password",
        "Este servidor no permite guardar una copia sin riesgo de sobrescribir otro archivo. Tu copia local se conserva.": "This server cannot save a copy without risking overwriting another file. Your local copy is preserved.",
        "⏳ La pestaña ya tiene una secuencia en marcha; pulsa Esc para cortarla": "⏳ This tab already has a sequence running; press Esc to stop it",
        "✗ El pegado seguro requiere una pestaña SSH/Telnet autenticada": "✗ Safe paste requires an authenticated SSH/Telnet tab",
        "⚠️ Confirmar guardado de «%@»": "⚠️ Confirm saving “%@”",

        "Hay dos túneles con el mismo identificador": "Two tunnels have the same identifier",
        "ssh -G ha devuelto una configuración incompleta o demasiado grande": "ssh -G returned an incomplete or oversized configuration",
        "El ssh_config añade LocalForward, RemoteForward o DynamicForward a esta conexión. Usa una sesión sin reenvíos heredados para iniciar sólo este túnel.": "The ssh_config adds LocalForward, RemoteForward or DynamicForward to this connection. Use a session without inherited forwarding to start only this tunnel.",
        "No se ha podido comprobar el ssh_config con ssh -G: %@": "Could not check ssh_config with ssh -G: %@",
        "ssh -G no ha contestado en %@ s": "ssh -G did not respond within %@ s",
        "No se puede escribir en el puerto: %@": "Cannot write to the port: %@",
        "No se puede enviar BREAK: %@": "Cannot send BREAK: %@",
        "grupos repetidos con alternativas o cuantificadores (pueden bloquear la app)": "repeated groups containing alternatives or quantifiers (they can freeze the app)",
        "Hay dos macros con el mismo identificador («%@»)": "Two macros have the same identifier (“%@”)",
        "No se ha podido confirmar la sustitución de «%@». Revisa el destino y las copias conservadas: anterior «%@»; nueva «%@».": "Couldn’t confirm the replacement of “%@”. Check the destination and preserved copies: previous “%@”; new “%@”.",
        "✗ No se ha podido subir «%@»: %@. Tu copia está en %@": "✗ Couldn’t upload “%@”: %@. Your copy is in %@",
        "✗ Copias de edición conservadas en %@. Puedes seguir guardándolas en el editor; ya no se subirán al servidor.": "✗ Editing copies preserved in %@. You can keep saving them in the editor; they will no longer be uploaded to the server.",
        "Enviar BREAK (consola serie)": "Send BREAK (serial console)",
        "El espacio necesita un nombre de 1 a 120 caracteres":
            "A workspace needs a name of 1 to 120 characters",
        "Un espacio necesita entre 1 y 64 pestañas":
            "A workspace needs 1 to 64 tabs",
        "Las referencias de las pestañas del espacio no son válidas":
            "The workspace tab references are invalid",
        "La distribución del espacio no es válida":
            "The workspace layout is invalid",
        "No se guardan conexiones de loopback en los espacios":
            "Loopback connections are not saved in workspaces",
        "No se guardan saltos escritos a mano en los espacios":
            "Manually typed jumps cannot be saved in workspaces",
        "El espacio contiene una conexión no válida":
            "The workspace contains an invalid connection",
        "Formato de espacios de otra versión: se conserva el archivo":
            "Workspace format from another version: the file is preserved",
        "Se permiten hasta 100 espacios":
            "Up to 100 workspaces are allowed",
        "Los nombres y los identificadores de los espacios deben ser únicos":
            "Workspace names and identifiers must be unique",
        "El archivo de espacios es demasiado grande":
            "The workspace file is too large",
        "✗ El espacio no tiene sesiones disponibles":
            "✗ The workspace has no available sessions",
        "Faltan sesiones del espacio":
            "Some workspace sessions are missing",
        "Abrir las disponibles":
            "Open available sessions",
        "¿Sustituir las pestañas abiertas?":
            "Replace open tabs?",
        "Se cerrarán las conexiones actuales. Las copias del editor remoto se conservan.":
            "Current connections will close. Remote editor copies are preserved.",
        "Sustituir pestañas":
            "Replace tabs",
        "✓ Espacio «%@» abierto (%@ pestañas)":
            "✓ Workspace “%@” opened (%@ tabs)",
        "Espacios de trabajo":
            "Workspaces",
        "Espacios de trabajo…":
            "Workspaces…",
        "Guarda las pestañas, su orden, la selección y la distribución. Abrir un espacio requiere tu confirmación; MultiExec queda apagado.":
            "Save tabs, order, selection and layout. Opening a workspace requires your confirmation; MultiExec stays off.",
        "%@ pestañas":
            "%@ tabs",
        "Nombre del espacio":
            "Workspace name",
        "Guardar disposición actual":
            "Save current layout",
        "¿Actualizar este espacio?":
            "Update this workspace?",
        "Se guardará la disposición actual de la ventana.":
            "The current window layout will be saved.",
        "✓ Espacio guardado":
            "✓ Workspace saved",
        "¿Borrar el espacio «%@»?":
            "Delete workspace “%@”?",
        "Las sesiones y las pestañas abiertas se conservan.":
            "Sessions and open tabs are preserved.",
        "Añadir pestañas":
            "Add tabs",
        "Separador de paneles":
            "Pane divider",
        "regla %@":
            "rule %@",
        "%@: falta regex o color":
            "%@: missing regex or color",
        "%@: expresión no válida":
            "%@: invalid expression",
        "Ejecutar":
            "Run",
        "Escribir":
            "Type",
        "Contraseña":
            "Password",
        "Sesión":
            "Session",
        "línea %@: el formato es «Grupo :: modo :: Nombre :: comando»":
            "line %@: the format is “Group :: mode :: Name :: command”",
        "línea %@: modo «%@» (usa run, type, pass, clave, login o sesion)":
            "line %@: mode “%@” (use run, type, pass, clave, login or sesion)",
        "línea %@: la tecla %@ ya la usa otro botón (éste se queda sin ella)":
            "line %@: key %@ is already used by another button (this one goes without it)",
        "en cola":
            "queued",
        "esperando al salto":
            "waiting for the jump host",
        "conectando":
            "connecting",
        "contraseña enviada":
            "password sent",
        "dentro ✓":
            "in ✓",
        "denegada: %@":
            "denied: %@",
        "fallo: %@":
            "failed: %@",
        "sin intentar: %@":
            "not attempted: %@",
        "no se ha podido abrir la pestaña":
            "couldn't open the tab",
        "nombre no válido para la shell del salto":
            "invalid name for the jump host's shell",
        "el salto no ha llegado a su prompt":
            "the jump host didn't reach its prompt",
        "«%@» no ha valido: no se prueba en más equipos (15 min)":
            "“%@” didn't work: not trying it on more devices (15 min)",
        "«%@» denegada":
            "“%@” denied",
        "no se ha podido conectar desde el salto":
            "couldn't connect from the jump host",
        "«%@» falló hace poco: la escribes tú":
            "“%@” failed recently: type it yourself",
        "contraseña a mano (%@)":
            "manual password (%@)",
        "no está en el Llavero":
            "not in the Keychain",
        "el equipo no ha contestado":
            "the device didn't respond",
        "piden una contraseña nueva o repetida: escríbela tú":
            "a new or repeated password is requested: type it yourself",
        "ninguna guardada es de «%@»: escríbela tú":
            "none of the saved ones belongs to “%@”: type it yourself",
        "la orden dice «%@» y el prompt «%@»: escríbela tú":
            "the command says “%@” and the prompt “%@”: type it yourself",
        "«%@» falló hace poco: no se escribe sola (cuenta AD)":
            "“%@” failed recently: not typed automatically (AD account)",
        "no se sabe qué usuario la pide: escríbela tú":
            "unknown which user is asking: type it yourself",
        "no hay ninguna guardada":
            "no saved password",
        "%@%@ Esc = cancelar%@\n%@ %@'s password: ":
            "%@%@ Esc = cancel%@\n%@ %@'s password: ",
        "%@%@ cancelado%@\n":
            "%@%@ cancelled%@\n",
        "¿Guardarla como «%@»?":
            "Save it as “%@”?",
        "¿Guardar la %@contraseña de %@ en el Llavero?":
            "Save the %@password for %@ in the Keychain?",
        "nueva ":
            "new ",
        "%@%@ guardada ✓%@\n":
            "%@%@ saved ✓%@\n",
        "%@%@ %@ %@ (Esc = no)%@ ":
            "%@%@ %@ %@ (Esc = no)%@ ",
        "[S/n]":
            "[Y/n]",
        "[s/N]":
            "[y/N]",
        "la contraseña lleva un salto de línea":
            "the password contains a line break",
        "no se entiende la contraseña que devuelve": "can't understand the password it returns",
        "Llavero: %@":
            "Keychain: %@",
        "Los saltos de «%@» forman un bucle":
            "The jump hosts of “%@” form a loop",
        "Salto no válido: «%@»":
            "Invalid jump host: “%@”",
        "Equipo no válido: «%@»":
            "Invalid device: “%@”",
        "«%@»: el alias para ssh no puede llevar espacios ni * ? !":
            "“%@”: the ssh alias can't contain spaces or * ? !",
        "«%@» está repetida":
            "“%@” is duplicated",
        "«%@»: puerto «%@»":
            "“%@”: port “%@”",
        "«%@»: equipo «%@»":
            "“%@”: device “%@”",
        "«%@»: usuario «%@»":
            "“%@”: user “%@”",
        "«%@» salta por sí misma":
            "“%@” jumps through itself",
        "ssh no lo entiende: %@":
            "ssh doesn't understand it: %@",
        "código %@":
            "code %@",
        "SecureCRT de este Mac":
            "SecureCRT on this Mac",
        "no reconozco el formato":
            "unrecognized format",
        "tipo %@":
            "type %@",
        "sin host":
            "no host",
        "host, usuario o puerto no válidos":
            "invalid host, user or port",
        "ya la tienes como «%@»":
            "you already have it as “%@”",
        "No se puede leer %@: %@":
            "Can't read %@: %@",
        "falta o está mal el color «%@» (formato #rrggbb)":
            "color “%@” is missing or wrong (format #rrggbb)",
        "Conectar / Salto…":
            "Connect / Jump…",
        "Sesiones…":
            "Sessions…",
        "Cerrar pestaña":
            "Close Tab",
        "Ajustes…":
            "Settings…",
        "Asistente de instalación…":
            "Setup Assistant…",
        "Buscar actualizaciones…":
            "Check for Updates…",
        "Actualizar desde el código…":
            "Update from Source…",
        "Buscar en la salida…":
            "Find in Output…",
        "Buscar en todos los registros…":
            "Find in All Logs…",
        "Buscando…":
            "Searching…",
        "Abrir el registro de depuración":
            "Open Debug Log",
        "Carpeta de registros":
            "Logs Folder",
        "Terminal":
            "Terminal",
        "Pegado seguro…":
            "Safe Paste…",
        "MultiExec":
            "MultiExec",
        "Resaltado":
            "Highlighting",
        "Reconectar":
            "Reconnect",
        "Clonar pestaña":
            "Clone Tab",
        "Pestaña siguiente":
            "Next Tab",
        "Pestaña anterior":
            "Previous Tab",
        "Ir a la pestaña": "Go to Tab",
        "Pestaña %@": "Tab %@",
        "Última pestaña": "Last Tab",
        "Mostrar/ocultar sesiones":
            "Show/Hide Sessions",
        "Cancelar lo automático (Esc)":
            "Cancel Automation (Esc)",
        "Recargar ssh_config":
            "Reload ssh_config",
        "Sesiones guardadas (%@)":
            "Sessions saved (%@)",
        "Conectando a %@…":
            "Connecting to %@…",
        "✗ «%@» no es una sesión ni usuario@equipo":
            "✗ “%@” is neither a session nor user@device",
        "🔑 «%@» escrita en %@":
            "🔑 “%@” typed in %@",
        "⎋ Contraseña cancelada":
            "⎋ Password cancelled",
        "🔑 «%@» no ha valido: bloqueada 15 min en todas las pestañas":
            "🔑 “%@” didn't work: locked for 15 min in all tabs",
        "🔑 Ahí no piden contraseña ahora":
            "🔑 No password is being requested there right now",
        "🔑 «%@» no está en el Llavero":
            "🔑 “%@” is not in the Keychain",
        "Pegado en %@: ":
            "Pasted in %@: ",
        "%@: %@/%@ dentro":
            "%@: %@/%@ in",
        "✓ %@/%@ líneas":
            "✓ %@/%@ lines",
        "⎋ parado en %@/%@":
            "⎋ stopped at %@/%@",
        "✗ error en la línea %@: %@":
            "✗ error on line %@: %@",
        "✗ paginador en la línea %@ (falta «terminal length 0»)":
            "✗ pager on line %@ (missing “terminal length 0”)",
        "✗ sin prompt tras la línea %@":
            "✗ no prompt after line %@",
        "✗ línea %@ peligrosa sin confirmar: %@":
            "✗ line %@ is dangerous and not confirmed: %@",
        "🔑 piden contraseña: no pego nada ahí":
            "🔑 a password is being requested: not pasting anything there",
        "🔑 piden contraseña tras la línea %@: paro (la siguiente iría como contraseña)":
            "🔑 password requested after line %@: stopping (the next line would be sent as the password)",
        "⎋ Cancelado: no se envía nada más":
            "⎋ Cancelled: nothing else is sent",
        "⏳ Enviando… Esc para cortar (lo que tecleas no se envía)":
            "⏳ Sending… Esc to stop (what you type is not sent)",
        "Botones guardados (%@) en %@":
            "Buttons saved (%@) in %@",
        "✗ Botón «%@»: el login es «usuario / nombre-de-la-contraseña»":
            "✗ Button “%@”: the login is “user / password-name”",
        "🔑 Login «%@»: %@":
            "🔑 Login “%@”: %@",
        "✗ Sin repositorio de actualizaciones (NETDECK_REPO al instalar)":
            "✗ No update repository (NETDECK_REPO at install time)",
        "⬆ Buscando actualizaciones…":
            "⬆ Checking for updates…",
        "Terminal NetDeck %@ disponible":
            "Terminal NetDeck %@ available",
        "Tienes la %@. ":
            "You have %@. ",
        "Se descarga de GitHub, se comprueba y se vuelve a abrir con tus pestañas. ":
            "It is downloaded from GitHub, verified and reopened with your tabs. ",
        "Descarga el .dmg y sustituye la app. ":
            "Download the .dmg and replace the app. ",
        "Tus sesiones, ajustes y el Llavero se conservan.":
            "Your sessions, settings and Keychain are kept.",
        "Actualizar ahora":
            "Update Now",
        "Ver qué cambia":
            "What's New",
        "⬆ Descargando la %@…":
            "⬆ Downloading %@…",
        "el .dmg no trae la app":
            "the .dmg does not contain the app",
        "la app del .dmg no es Terminal NetDeck":
            "the app in the .dmg is not Terminal NetDeck",
        "la app del .dmg no es la versión %@":
            "the app in the .dmg is not version %@",
        "GitHub no ha dejado bajar el .dmg (%@): inténtalo más tarde o bájalo desde la página de la versión": "GitHub would not let the .dmg download (%@): try again later or get it from the release page",
        "el .dmg no coincide con el publicado (sha256)":
            "the .dmg does not match the published one (sha256)",
        "no se ha podido abrir el .dmg":
            "could not open the .dmg",
        "la firma de la app del .dmg no es válida":
            "the signature of the app in the .dmg is not valid",
        "no se ha podido copiar la app nueva":
            "could not copy the new app",
        "Abrir la página":
            "Open Page",
        "Descargar":
            "Download",
        "Más tarde":
            "Later",
        "⬆ Hay una versión nueva: %@":
            "⬆ A new version is available: %@",
        "⬆ Estás al día (%@)":
            "⬆ You're up to date (%@)",
        "✗ No se ha podido comprobar: %@":
            "✗ Couldn't check: %@",
        "✗ No encuentro el código (actualizar.sh) en este Mac":
            "✗ Can't find the source code (actualizar.sh) on this Mac",
        "⬆ Actualizando: compilando… (se cerrará y se abrirá sola con tus pestañas)":
            "⬆ Updating: building… (it will close and reopen with your tabs)",
        "✗ No se ha podido actualizar: %@":
            "✗ Couldn't update: %@",
        "2 lado a lado":
            "2 side by side",
        "2 arriba y abajo":
            "2 top and bottom",
        "3 columnas":
            "3 columns",
        "Todas (cuadrícula)":
            "All (grid)",
        "Cambiar de grupo de botones":
            "Switch button group",
        "Editar los botones":
            "Edit buttons",
        "contraseña «%@»":
            "password “%@”",
        " · en todas (MultiExec)":
            " · on all (MultiExec)",
        "Editar…":
            "Edit…",
        "Copiar la orden":
            "Copy Command",
        "✗ botones.txt tiene líneas mal escritas: arréglalas en Ajustes → Botones para poder ordenar arrastrando":
            "✗ botones.txt has malformed lines: fix them in Settings → Buttons to reorder by dragging",
        "Cancelar":
            "Cancel",
        "Aplicar":
            "Apply",
        "Personalizar color":
            "Customize color",
        "Elige un color o escribe su código hexadecimal.":
            "Choose a color or enter its hexadecimal code.",
        "Código hexadecimal":
            "Hex code",
        "Barra superior":
            "Toolbar",
        "El botón «+», Ajustes y los controles de acciones activas siempre permanecen visibles.":
            "The ‘+’ button, Settings, and active action controls always remain visible.",
        "Enviar a todas (MultiExec)":
            "Send to All (MultiExec)",
        "Enviar":
            "Send",
        "Barra":
            "Bar",
        "Arriba":
            "Top",
        "Abajo":
            "Bottom",
        "Oculta":
            "Hidden",
        "Por grupos (☰)":
            "By groups (☰)",
        "Elige un botón o crea uno":
            "Pick a button or create one",
        "Recargar":
            "Reload",
        "Guardar":
            "Save",
        "✓ Guardados":
            "✓ Saved",
        "Nuevo botón":
            "New button",
        "Borrar":
            "Delete",
        "Subir":
            "Move Up",
        "Bajar":
            "Move Down",
        "Grupo":
            "Group",
        "Nombre":
            "Name",
        "Modo":
            "Mode",
        "Tecla rápida":
            "Shortcut key",
        "(ninguna)":
            "(none)",
        "La tecla %@ la usa otro botón":
            "Key %@ is used by another button",
        "Probar en la pestaña activa":
            "Try in the active tab",
        "Orden (varias con « ;; »)":
            "Command (several with “ ;; ”)",
        "Texto a escribir":
            "Text to type",
        "Nombre de la contraseña del Llavero":
            "Keychain password name",
        "usuario / nombre-de-la-contraseña":
            "user / password-name",
        "Sesión del ssh_config":
            "ssh_config session",
        "Escribe la orden y pulsa Intro. Varias: una a una esperando al equipo (se para si da error). Huecos: {{interfaz}}, {{vlan=100}}.":
            "Types the command and presses Return. Several: one by one, waiting for the device (stops on error). Placeholders: {{interface}}, {{vlan=100}}.",
        "Sólo la escribe, para que la completes tú. También admite huecos {{…}}.":
            "Only types it, so you can finish it. Placeholders {{…}} also work.",
        "Escribe esa contraseña del Llavero + Intro, sólo si la línea pide «Password:» (si no, no hace nada).":
            "Types that Keychain password + Return, only if the line asks for “Password:” (otherwise does nothing).",
        "Escribe el usuario cuando pidan «Username:/login:» y luego su contraseña cuando la pidan.":
            "Types the user when asked “Username:/login:” and then its password when asked.",
        "Abre una pestaña con esa sesión.":
            "Opens a tab with that session.",
        "Botones de ejemplo: «Guardar» para crear el archivo":
            "Sample buttons: “Save” to create the file",
        "Nuevo":
            "New",
        "Pegado seguro: revisa líneas peligrosas antes de enviarlas (⇧⌘V)":
            "Safe paste: checks dangerous lines before sending them (⇧⌘V)",
        "Volver a pestañas sueltas":
            "Back to separate tabs",
        "Dividir la pantalla":
            "Split the screen",
        "Escribir en «%@»":
            "Type in “%@”",
        "Contraseñas y Llavero…":
            "Passwords & Keychain…",
        "Corta cualquier secuencia automática (Esc o Ctrl+C en el terminal, ⌘.)":
            "Stops any automatic sequence (Esc or Ctrl+C in the terminal, ⌘.)",
        "Mostrar/ocultar sesiones (⌃⌘S)":
            "Show/hide sessions (⌃⌘S)",
        "Ajustes (⌘,)":
            "Settings (⌘,)",
        "NetDeck":
            "NetDeck",
        "NETDECK":
            "NETDECK",
        "TERMINAL":
            "TERMINAL",
        " · en el salto: %@":
            " · on the jump host: %@",
        " · ahora en %@":
            " · now on %@",
        "Clonar (otra pestaña igual)":
            "Clone (another identical tab)",
        "Quitar de la vista dividida":
            "Remove from split view",
        "Añadir a la vista dividida":
            "Add to split view",
        "Incluir en MultiExec":
            "Include in MultiExec",
        "Excluir de MultiExec":
            "Exclude from MultiExec",
        "Buscar… (⌘F)":
            "Find… (⌘F)",
        "● Grabar registro":
            "● Record log",
        "■ Parar el registro":
            "■ Stop recording",
        "Abrir el registro":
            "Open log",
        "Cerrar":
            "Close",
        "Mostrar en Finder":
            "Show in Finder",
        "Parar el registro":
            "Stop recording",
        "REC":
            "REC",
        "Grabando en %@":
            "Recording to %@",
        "VISTA ×%@":
            "VIEW ×%@",
        "Pantalla dividida · clic derecho: volver a pestañas sueltas":
            "Split screen · right-click: back to separate tabs",
        "Escribir «%@»":
            "Type “%@”",
        "Piden contraseña: %@ · o elígela en 🔑":
            "Password requested: %@ · or pick it in 🔑",
        "«%@» no ha valido: bloqueada 15 min en todas las pestañas (cuenta AD)":
            "“%@” didn't work: locked for 15 min in all tabs (AD account)",
        "Listo":
            "Ready",
        "MULTIEXEC ×%@":
            "MULTIEXEC ×%@",
        "🔑 SESIÓN %@ · EQUIPOS %@":
            "🔑 SESSION %@ · DEVICES %@",
        "AUTO":
            "AUTO",
        "SUGERIR":
            "SUGGEST",
        "NO":
            "OFF",
        "IP, MAC (cualquier formato), interfaz, texto…":
            "IP, MAC (any format), interface, text…",
        "Buscar":
            "Search",
        "Se busca en %@":
            "Searching in %@",
        "%@%@ líneas": "%@%@ lines",
        "1 archivo": "1 file",
        "%@ archivos": "%@ files",
        "%@ en %@": "%@ in %@",
        "Hay más aciertos: se muestran los primeros %@. Afina la búsqueda.":
            "There are more matches: showing the first %@. Narrow the search.",
        "1 archivo comprimido sin leer": "1 compressed file not read",
        "%@ archivos comprimidos sin leer": "%@ compressed files not read",
        "Por equipo: %@": "By device: %@",
        "Expresión regular no válida": "Invalid regular expression",
        "Hoy": "Today",
        "Últimos 7 días": "Last 7 days",
        "Últimos 30 días": "Last 30 days",
        "Todo": "All time",
        "Todos los equipos": "All devices",
        "Periodo": "Period",
        "Regex": "Regex",
        "Mayúsculas": "Match case",
        "Palabra": "Whole word",
        "Interpretar como expresión regular": "Treat as a regular expression",
        "Distinguir mayúsculas de minúsculas": "Match upper and lower case",
        "Sólo palabras completas": "Whole words only",
        "Copiar línea": "Copy line",
        "Copiar ruta": "Copy path",
        "%@ importadas: revísalas y pulsa «Guardar»":
            "%@ imported: review them and press “Save”",
        "SESIONES":
            "SESSIONS",
        "● sin guardar":
            "● unsaved",
        "Filtrar":
            "Filter",
        "Nueva sesión":
            "New session",
        "Duplicar":
            "Duplicate",
        "Importar":
            "Import",
        "Contraseña del grupo: %@":
            "Group password: %@",
        "Nueva sesión en «%@»":
            "New session in “%@”",
        "Renombrar grupo…":
            "Rename group…",
        "Contraseña del grupo":
            "Group password",
        "Quitar el grupo (sus sesiones pasan a General)":
            "Remove the group (its sessions move to General)",
        "Elige una sesión o crea una nueva":
            "Pick a session or create a new one",
        "core-01 o Core 01 Madrid":
            "core-01 or Core 01 Madrid",
        "Alias para ssh y saltos: «%@»":
            "Alias for ssh and jump hosts: “%@”",
        "Descripción":
            "Description",
        "SESIÓN":
            "SESSION",
        "Protocolo":
            "Protocol",
        "SSH":
            "SSH",
        "Telnet":
            "Telnet",
        "Usuario":
            "User",
        "Directo":
            "Direct",
        "Clave privada":
            "Private key",
        "Elegir…":
            "Choose…",
        "CONEXIÓN":
            "CONNECTION",
        "%@ (no está en el Llavero)":
            "%@ (not in the Keychain)",
        "OPCIONES DE SSH (AVANZADO)":
            "SSH OPTIONS (ADVANCED)",
        "Una por línea: LocalForward 8080 192.0.2.1:80 · ServerAliveInterval 30 · …":
            "One per line: LocalForward 8080 192.0.2.1:80 · ServerAliveInterval 30 · …",
        "Guardar y conectar":
            "Save and Connect",
        "¿Borrar la sesión «%@»?":
            "Delete the session “%@”?",
        "Se quita al pulsar «Guardar» (queda una copia en ssh_config.anterior). Su contraseña del Llavero no se toca.":
            "It's removed when you press “Save” (a copy stays in ssh_config.anterior). Its Keychain password is not touched.",
        "Renombrar el grupo «%@»":
            "Rename the group “%@”",
        "✓ Guardadas":
            "✓ Saved",
        "Hay cambios sin guardar":
            "There are unsaved changes",
        "Descartar":
            "Discard",
        "Aceptar":
            "OK",
        "IMPORTAR SESIONES":
            "IMPORT SESSIONS",
        "SecureCRT (la carpeta Sessions o un .ini), MobaXterm (.mxtsessions), PuTTY (.reg), electerm (.json), ":
            "SecureCRT (the Sessions folder or an .ini), MobaXterm (.mxtsessions), PuTTY (.reg), electerm (.json), ",
        "Elegir archivo o carpeta…":
            "Choose file or folder…",
        "%@: %@ nuevas":
            "%@: %@ new",
        "· %@ saltadas":
            "· %@ skipped",
        "Ninguna":
            "None",
        "Todas":
            "All",
        "Saltadas":
            "Skipped",
        "Añadir %@ al gestor":
            "Add %@ to the manager",
        "Contraseñas":
            "Passwords",
        "Temas":
            "Themes",
        "Fuentes":
            "Fonts",
        "Botones":
            "Buttons",
        "Registro":
            "Logging",
        "General":
            "General",
        "AJUSTES":
            "SETTINGS",
        "Ajustes":
            "Settings",
        "Al abrir SSH o SFTP, usa sólo la contraseña asignada a esa sesión y a cada salto. Si falta, te la pide; Telnet se inicia a mano. ":
            "When opening SSH or SFTP, only the password assigned to that session and each jump host is used. If missing, you are asked; Telnet starts manually. ",
        "Sesiones":
            "Sessions",
        "Cuando un equipo pide contraseña":
            "When a device asks for a password",
        "Por defecto":
            "Default",
        "🔒 «%@» · Desbloquear": "🔒 “%@” · Unlock",
        "🔑 «%@» desbloqueada: vuelve a escribirse sola": "🔑 “%@” unlocked: it is typed automatically again",
        "Un equipo la ha rechazado: no se escribe sola durante 15 min. Clic para que vuelva a escribirse sola.":
            "A device rejected it: it is not typed automatically for 15 min. Click to have it typed automatically again.",
        "Desbloquear":
            "Unlock",
        "Guardada ✓ (%@)":
            "Saved ✓ (%@)",
        "¿Borrar «%@» del Llavero?":
            "Delete “%@” from the Keychain?",
        "No se puede deshacer.":
            "This can't be undone.",
        "Seguir al Mac (claro / oscuro)":
            "Follow the Mac (light / dark)",
        "Claro":
            "Light",
        "Oscuro":
            "Dark",
        "Importar tema…":
            "Import Theme…",
        "Un .tema de NetDeck o un .json de NyaTerm": "A NetDeck .tema or a NyaTerm .json",
        "no es un tema de NyaTerm (un .json con «name» y «colors»)": "not a NyaTerm theme (a .json with “name” and “colors”)",
        "La ventana y el terminal": "The window and the terminal",
        "El texto normal del terminal y de la app": "Normal text in the terminal and the app",
        "Botones, iconos activos, bordes y reloj": "Buttons, active icons, borders and clock",
        "Títulos, iconos y pestañas sin elegir": "Headings, icons and unselected tabs",
        "La pestaña y la opción elegidas": "The selected tab and option",
        "El texto seleccionado en el terminal": "Selected text in the terminal",
        "El cursor del terminal": "The terminal cursor",
        "«Acento» también colorea las interfaces físicas en el terminal y «Acento 2», las IP, si el resaltado va con los colores del tema y no fija otros. Los demás colores del texto resaltado se eligen en Ajustes → Resaltado.":
            "“Accent” also colors physical interfaces in the terminal and “Accent 2”, IP addresses, when highlighting uses the theme’s colors and sets no others. The remaining highlighted text colors are chosen in Settings → Highlighting.",
        "Los usan los equipos y programas que ya mandan su texto en color (ls, vi, htop…). Arriba, los normales; abajo, los intensos.":
            "Used by devices and programs that already send colored text (ls, vi, htop…). Normal ones on top; bright ones below.",
        "%@ intenso": "bright %@",
        "Ninguna regla lo usa": "No rule uses it",
        "Color": "Color",
        "Color del botón": "Button color",
        "%@ (el del modo)": "%@ (the mode’s)",
        "Usar el del modo": "Use the mode’s",
        "Fuente":
            "Font",
        "Automática: la del tema (%@)":
            "Automatic: the theme's (%@)",
        "monoespaciada del sistema":
            "system monospaced",
        "Tamaño":
            "Size",
        "%@ pt":
            "%@ pt",
        "core-01(config)# interface xe-0/0/1\nadmin@core-01> show bgp summary | match Estab":
            "core-01(config)# interface xe-0/0/1\nadmin@core-01> show bgp summary | match Estab",
        "Interfaz":
            "Interface",
        "La del tema (%@)":
            "The theme's (%@)",
        "Monoespaciada del sistema":
            "System monospaced",
        "oficial de %@":
            "official for %@",
        "Instalar":
            "Install",
        "Fuentes de los temas":
            "Theme fonts",
        "Se instalan mediante Homebrew (brew install --cask font-…).":
            "Installed via Homebrew (brew install --cask font-…).",
        "Si una no está instalada, Windows usa otra parecida.":
            "If one isn’t installed, Windows uses a similar one.",
        "Instalando «%@»…":
            "Installing “%@”…",
        "«%@» instalada ✓":
            "“%@” installed ✓",
        "No se ha podido instalar «%@» (¿falta Homebrew?)":
            "Couldn't install “%@” (is Homebrew missing?)",
        "Resaltar la salida de los equipos":
            "Highlight device output",
        "Reglas":
            "Rules",
        "Automático":
            "Automatic",
        "Reglas incluidas (chromaterm.yml)":
            "Built-in rules (chromaterm.yml)",
        "Las de la app":
            "The app's",
        "Personalizadas":
            "Custom",
        "Con los colores del tema":
            "With the theme's colors",
        "No se han podido leer: ":
            "Couldn't read: ",
        "Resaltado tipo ChromaTerm":
            "ChromaTerm-style highlighting",
        "Mismo formato que ChromaTerm (description, regex, color «f.cyan bold», exclusive). ":
            "Same format as ChromaTerm (description, regex, color “f.cyan bold”, exclusive). ",
        "No toca los colores que ya pone el equipo ni las pantallas completas (vi, less, top).":
            "It doesn't touch colors the device already sets, nor full-screen programs (vi, less, top).",
        "Vista previa":
            "Preview",
        "Reglas (%@)":
            "Rules (%@)",
        "Grabar todas las sesiones a un archivo":
            "Record all sessions to a file",
        "Elegir carpeta…":
            "Choose folder…",
        "Abrir":
            "Open",
        "Volver a la predeterminada (~/Documents/netdeck-logs)":
            "Back to the default (~/Documents/netdeck-logs)",
        "Registro de las sesiones":
            "Session logging",
        "Texto limpio: sin colores y con los paginadores borrados, en CARPETA/AAAA-MM-DD/sesión_HH-MM-SS.log. ":
            "Clean text: no colors and with pagers removed, in FOLDER/YYYY-MM-DD/session_HH-MM-SS.log. ",
        "Mientras graba sale ● REC en la esquina; clic derecho en una pestaña para grabar o parar sólo esa.":
            "While recording, ● REC shows in the corner; right-click a tab to record or stop just that one.",
        "Ahora":
            "Now",
        "Ninguna pestaña grabando":
            "No tab recording",
        "Parar":
            "Stop",
        "Registro de depuración":
            "Debug log",
        "Depuración":
            "Debugging",
        "Qué hace la app (pestañas, saltos, MultiExec, decisiones de contraseña…), nunca contraseñas.":
            "What the app does (tabs, jump hosts, MultiExec, password decisions…), never passwords.",
        "Idioma":
            "Language",
        "Idioma de la interfaz":
            "Interface language",
        "%@ sesiones · anotaciones: # @grupo, # @clave, # @clave-grupo, # @desc, # @telnet":
            "%@ sessions · annotations: # @grupo, # @clave, # @clave-grupo, # @desc, # @telnet",
        "Ventana":
            "Window",
        "Mostrar la lista de sesiones":
            "Show the session list",
        "Efecto CRT en la portada (rejilla y líneas de barrido)":
            "CRT effect on the home screen (grid and scan lines)",
        "Bienvenida":
            "Welcome",
        "Ubicación":
            "Location",
        "✓ App instalada en %@":
            "✓ App installed in %@",
        "✗ No se ha podido copiar la app: %@":
            "✗ Couldn't copy the app: %@",
        "… fuente «%@»":
            "… font “%@”",
        "✓ Fuente «%@» instalada":
            "✓ Font “%@” installed",
        "✗ Fuente «%@»: no se ha podido (Homebrew)":
            "✗ Font “%@”: failed (Homebrew)",
        "✓ Ajustes guardados · tema «%@»":
            "✓ Settings saved · theme “%@”",
        "Probar sin instalar":
            "Try without installing",
        "Atrás":
            "Back",
        "Abrir Terminal NetDeck":
            "Open Terminal NetDeck",
        "Empezar":
            "Get Started",
        "Instalando…":
            "Installing…",
        "Siguiente":
            "Next",
        "Terminal nativo para ingenieros de red":
            "Native terminal for network engineers",
        "Dónde se instala la app":
            "Where the app is installed",
        "¿PREFIERES NEÓN?": "PREFER NEON?",
        "De serie va Liquid Glass. Estos son los de neón de NetDeck: clic para usar uno.": "Liquid Glass is the default. These are NetDeck's neon themes: click one to use it.",
        "Todos vienen con la app: pasa por encima para verlo, clic para usarlo (se cambia cuando quieras)":
            "All of them come with the app: hover to preview, click to use it (change it whenever you like)",
        "Aparte de los temas: se pueden cambiar cuando quieras en Ajustes → Fuentes":
            "Separate from themes: you can change them anytime in Settings → Fonts",
        "Colores en la salida de los equipos, como ChromaTerm":
            "Colors in device output, like ChromaTerm",
        "Revisa y pulsa «Instalar»":
            "Review and press “Install”",
        "Configuración existente encontrada":
            "Existing configuration found",
        "Omitir":
            "Skip",
        "Sesiones de este Mac":
            "Sessions on this Mac",
        "%@ sesiones leídas de %@ ":
            "%@ sessions read from %@ ",
        "(y lo que incluye): son las tuyas, la app no trae ninguna.":
            "(and what it includes): they are yours, the app ships none.",
        "Se respetan el Llavero, el ssh_config, los temas y los ajustes que ya tenías ":
            "Your existing Keychain, ssh_config, themes and settings are kept ",
        "(%@ sesiones · tema «%@»).":
            "(%@ sessions · theme “%@”).",
        "Desde «swift run»":
            "From “swift run”",
        "No hay .app que copiar: para instalarla usa ./install.sh (o ./install.sh --dmg). ":
            "There's no .app to copy: to install it use ./install.sh (or ./install.sh --dmg). ",
        "Puedes seguir para elegir temas y ajustes.":
            "You can continue to pick themes and settings.",
        "Ya instalada":
            "Already installed",
        "Para todos los usuarios del Mac":
            "For all users of this Mac",
        "Sólo para ti":
            "Just for you",
        "Si ya había una versión instalada, se sustituye. Tus temas, ajustes y contraseñas se conservan.":
            "If a version was already installed, it's replaced. Your themes, settings and passwords are kept.",
        "Automática (la del tema)":
            "Automatic (the theme's)",
        "La del tema":
            "The theme's",
        "RECOMENDADAS POR TUS TEMAS":
            "RECOMMENDED BY YOUR THEMES",
        "se instalará con Homebrew":
            "will be installed with Homebrew",
        "falta Homebrew":
            "Homebrew missing",
        "Resaltar la salida":
            "Highlight output",
        "Reglas incluidas (o las tuyas): interfaces, IPs, estados, dBm, errores, prompts…":
            "Built-in rules (or yours): interfaces, IPs, states, dBm, errors, prompts…",
        "sin copiar":
            "not copied",
        "Tema":
            "Theme",
        "ninguna nueva":
            "no new ones",
        "sesión %@ · equipos: %@":
            "session %@ · devices: %@",
        "automática":
            "automatic",
        "a mano":
            "manual",
        "sin permiso de escritura":
            "no write permission",
        "Equipo":
            "Device",
        "192.0.2.5 · admin@core-01 · core-01:2222":
            "192.0.2.5 · admin@core-01 · core-01:2222",
        "Salto":
            "Jump host",
        "(el del equipo o el de la sesión)":
            "(the device's or the session's)",
        "Conectar":
            "Connect",
        "Una a una, esperando al equipo. Se para si da error, si pagina o con Esc.":
            "One by one, waiting for the device. Stops on error, on a pager or with Esc.",
        "Confirmo %@ peligrosa(s): %@":
            "I confirm %@ dangerous line(s): %@",
        "A todas las pestañas (MultiExec)":
            "To all tabs (MultiExec)",
        "Enviar %@ líneas":
            "Send %@ lines",
        "¿Pegar 1 línea?":
            "Paste 1 line?",
        "¿Pegar %@ líneas?":
            "Paste %@ lines?",
        "En %@ pestañas a la vez (MultiExec)":
            "In %@ tabs at once (MultiExec)",
        "⚠ Lleva %@ orden(es) peligrosa(s): revísalas antes de pegar":
            "⚠ Contains %@ dangerous command(s): review them before pasting",
        "Se pega entero y de golpe, como siempre. «Pegado seguro…» lo envía línea a línea esperando al equipo.":
            "Pasted in one go, as usual. “Safe Paste…” sends it line by line, waiting for the device.",
        "⎋ Cierra lo que está abierto para revisar y pegar ese texto": "⎋ Close what is open to review and paste that text",
        "⚠ Ahora va a %@ pestaña(s): no se ha pegado. Revísalo y vuelve a pulsar «Pegar».":
            "⚠ It now goes to %@ tab(s): nothing was pasted. Review it and press “Paste” again.",
        "Órdenes peligrosas en las líneas %@": "Dangerous commands on lines %@",
        "Texto que se va a pegar":
            "Text to be pasted",
        "Revisar antes de pegar":
            "Review before pasting",
        "Si tiene más de":
            "If it has more than",
        "1 línea":
            "1 line",
        "Con ⌘V, «Pegar» o el clic derecho, sale una ventana con el texto si pasa de ese número de líneas o lleva órdenes peligrosas (reload, clear ip bgp…). Sólo pregunta: al aceptar se pega entero y de golpe. Apagado, nunca sale, ni con órdenes peligrosas.":
            "With ⌘V, “Paste” or right-click, a window shows the text if it has more than that number of lines or contains dangerous commands (reload, clear ip bgp…). It only asks: when accepted, it's pasted in one go. Off, it never shows, not even with dangerous commands.",
        "¿Enviar «%@» a %@ pestañas a la vez?":
            "Send “%@” to %@ tabs at once?",
        "Es una orden peligrosa y MultiExec la escribe en todas las pestañas en las que estás tecleando.":
            "It's a dangerous command and MultiExec types it in every tab you're typing in.",
        "Enviar a todas":
            "Send to all",
        "⎋ «%@» no se ha enviado: sigue escrita (bórrala, o vuelve a pulsar Intro para confirmarla)":
            "⎋ “%@” not sent: it's still typed (delete it, or press Return again to confirm it)",
        "⎋ «%@» no se ha enviado": "⎋ “%@” not sent",
        "Enviar igualmente":
            "Send anyway",
        "⎋ Botón «%@»: no se ha enviado":
            "⎋ Button “%@”: not sent",
        "Usuario en los equipos":
            "User on the devices",
        "(a mano)":
            "(manual)",
        "%@ equipos · una sola pestaña prueba la contraseña a la vez; si falla, no se escribe en las demás":
            "%@ devices · only one tab tries the password at a time; if it fails, it isn't typed in the others",
        "Gestionar sesiones y grupos":
            "Manage sessions and groups",
        "Importar de SecureCRT, MobaXterm, PuTTY, CSV…":
            "Import from SecureCRT, MobaXterm, PuTTY, CSV…",
        "sin sesiones todavía":
            "no sessions yet",
        "sesiones de ejemplo":
            "sample sessions",
        "Recargar el ssh_config (⇧⌘R)":
            "Reload ssh_config (⇧⌘R)",
        "Abrir las %@":
            "Open the %@",
        "Abrir las %@ en vista dividida":
            "Open the %@ in split view",
        "Gestionar el grupo…":
            "Manage group…",
        "Abierta":
            "Open",
        "Conectar en la vista dividida":
            "Connect in split view",
        "Quitar de ★ favoritas":
            "Remove from ★ favorites",
        "★ Favorita":
            "★ Favorite",
        "Duplicar…":
            "Duplicate…",
        "Copiar orden ssh":
            "Copy ssh command",
        "EXCLUIDA":
            "EXCLUDED",
        "⧉ MULTIEXEC":
            "⧉ MULTIEXEC",
        "Excluir de MultiExec (lo que escribas no le llegará)":
            "Exclude from MultiExec (what you type won't reach it)",
        "Ver sola (la vista sigue en «⊞ VISTA»)":
            "View alone (the view stays in “⊞ VIEW”)",
        "Sacar de la vista (sigue abierta en su pestaña)":
            "Take out of the view (stays open in its tab)",
        "Cerrar esta sesión":
            "Close this session",
        "PANEL LIBRE":
            "EMPTY PANE",
        "Pestaña abierta":
            "Open tab",
        "Clonar «%@»":
            "Clone “%@”",
        "Abrir sesión":
            "Open session",
        "\r\n\u{1b}[38;5;51m[NetDeck] Reconectando…\u{1b}[0m\r\n":
            "\r\n\u{1b}[38;5;51m[NetDeck] Reconnecting…\u{1b}[0m\r\n",
        "\r\n\u{1b}[38;5;204m[NetDeck] El salto no ha llegado a su prompt: escribe tú «%@»\u{1b}[0m\r\n":
            "\r\n\u{1b}[38;5;204m[NetDeck] The jump host didn't reach its prompt: type “%@” yourself\u{1b}[0m\r\n",
        "\r\n\u{1b}[38;5;204m[NetDeck] Sesión cerrada%@\u{1b}[0m":
            "\r\n\u{1b}[38;5;204m[NetDeck] Session closed%@\u{1b}[0m",
        " (código %@)":
            " (code %@)",
        " · \u{1b}[1mIntro\u{1b}[0m reconectar · \u{1b}[1mEsc\u{1b}[0m cerrar la pestaña\r\n":
            " · \u{1b}[1mReturn\u{1b}[0m reconnect · \u{1b}[1mEsc\u{1b}[0m close the tab\r\n",
        "OTROS":
            "OTHERS",
        "Usar «%@»":
            "Use “%@”",
        "Quitar (importado)":
            "Remove (imported)",
        "importado":
            "imported",
        "local":
            "local",
        "Tema «%@» importado":
            "Theme “%@” imported",
        "TERMINAL NATIVO PARA INGENIEROS DE RED":
            "NATIVE TERMINAL FOR NETWORK ENGINEERS",
        "Reabrir las %@ de la última vez: ":
            "Reopen the %@ from last time: ",
        "Reabrir las %@ de la última vez": "Reopen the %@ from last time",
        "Exportar todas las sesiones (JSON)…": "Export all sessions (JSON)…",
        "Exportar todas las sesiones (CSV)…": "Export all sessions (CSV)…",
        "sesión · usuario@equipo[:puerto]":
            "session · user@device[:port]",
        "CONECTAR":
            "CONNECT",
        "COINCIDEN":
            "MATCHES",
        "Pegado seguro":
            "Safe paste",
        "Esc":
            "Esc",
        "directo":
            "direct",
        "Sí":
            "Yes",
        "No":
            "No",
        "Cyberpunk":
            "Cyberpunk",
        "Sistemas":
            "Systems",
        "Anime y cine":
            "Anime & film",
        "Kawaii":
            "Kawaii",
        "Retro":
            "Retro",
        "Sobrias":
            "Understated",
        "Prácticas":
            "Practical",
        "Corporativas":
            "Corporate",
        "Sin grupo":
            "No group",
        "Importadas":
            "Imported",
        "Actualizaciones":
            "Updates",
        "Buscar versiones nuevas automáticamente (una vez al día)":
            "Check for new versions automatically (once a day)",
        "Versión %@":
            "Version %@",
        "Buscar ahora":
            "Check Now",
        "⬆ Versión %@ disponible":
            "⬆ Version %@ available",
        "Hay una versión nueva de Terminal NetDeck: clic para verla":
            "A new version of Terminal NetDeck is available: click to see it",
        "No se puede leer %@: no lo sobrescribo (¿no es UTF-8?). Revísalo o muévelo y vuelve a probar.":
            "Can't read %@: not overwriting it (is it not UTF-8?). Check or move it and try again.",
        "sesiones: %@%@":
            "sessions: %@%@",
        "grupos: %@":
            "groups: %@",
        "por defecto":
            "default",
        "Contraseña nueva":
            "New password",
        "No coinciden":
            "They don't match",
        "Cambiar «%@»":
            "Change “%@”",
        "Guardar «%@»":
            "Save “%@”",
        "Se guarda sólo en el Llavero y se olvida su bloqueo por fallo.":
            "It's saved only in the Keychain and its failure lock is cleared.",
        "Sustituir":
            "Replace",
        "Categoría: renombrar, ordenar, borrar…":
            "Category: rename, reorder, delete…",
        "Nueva categoría":
            "New category",
        "Renombrar…":
            "Rename…",
        "Subir la categoría":
            "Move category up",
        "Bajar la categoría":
            "Move category down",
        "Nuevo botón aquí":
            "New button here",
        "Borrar y pasar sus botones a…":
            "Delete and move its buttons to…",
        "Borrar con sus botones…":
            "Delete with its buttons…",
        " (copia)":
            " (copy)",
        "Mover a la categoría":
            "Move to category",
        "Nueva categoría…":
            "New category…",
        "Nombre de la categoría nueva":
            "Name of the new category",
        "Categoría":
            "Category",
        "Ya hay una categoría «%@»":
            "There's already a category “%@”",
        "Nombre no válido (sin «::» ni «#» delante)":
            "Invalid name (no “::” and no leading “#”)",
        "Renombrar la categoría «%@»":
            "Rename category “%@”",
        "Ya hay una categoría «%@»: ¿juntarlas?":
            "There's already a category “%@”: merge them?",
        "Juntar":
            "Merge",
        "¿Borrar la categoría «%@» y sus %@ botones?":
            "Delete category “%@” and its %@ buttons?",
        "No se guarda hasta que pulses «Guardar» (queda copia en botones.txt.anterior).":
            "Nothing is saved until you press “Save” (a copy stays in botones.txt.anterior).",
        "Usa: 🔑 %@ (la del grupo)":
            "Uses: 🔑 %@ (the group's)",
        "Usa: 🔑 %@":
            "Uses: 🔑 %@",
        "Usa: la de %@@%@":
            "Uses: the one for %@@%@",
        "Usa: ninguna (a mano)":
            "Uses: none (manual)",
        "(no está en el Llavero)":
            "(not in the Keychain)",
        "Cambiar contraseña…":
            "Change Password…",
        "Guardarla…":
            "Save It…",
        "¿Escribir «%@» en «%@»?":
            "Type “%@” into “%@”?",
        "Va como texto al terminal aunque no pidan contraseña: si no es un prompt de contraseña, se verá en pantalla (y puede quedar en el historial del equipo).":
            "It goes to the terminal as text even if no password is being asked for: if it isn't a password prompt, it will show on screen (and may stay in the device's history).",
        "Escribir sin esperar a que la pida":
            "Type Without Waiting for the Prompt",
        "Sin Intro":
            "Without Return",
        "Con Intro":
            "With Return",
        "Lista guardada":
            "Saved list",
        "(nueva, sin guardar)":
            "(new, unsaved)",
        "Nueva":
            "New",
        "Importar equipos de un .txt/.csv…":
            "Import Devices from a .txt/.csv…",
        "Borrar…":
            "Delete…",
        "No valen (se ignoran): %@":
            "Not valid (ignored): %@",
        "Guardar lista":
            "Save List",
        "✓ Lista «%@» guardada":
            "✓ List “%@” saved",
        "✓ Copia «%@»":
            "✓ Copy “%@”",
        "Renombrar la lista «%@»":
            "Rename list “%@”",
        "✓ Renombrada":
            "✓ Renamed",
        "¿Borrar la lista «%@»?":
            "Delete list “%@”?",
        "Queda una copia en listas.json.anterior. Las contraseñas del Llavero no se tocan.":
            "A copy stays in listas.json.anterior. Keychain passwords are not touched.",
        "✓ Borrada":
            "✓ Deleted",
        "%@ equipos importados de %@":
            "%@ devices imported from %@",
        " · %@ no valen (se ignoran)":
            " · %@ not valid (ignored)",
        "Conexiones":
            "Connections",
        "Enviar el idioma del Mac a los servidores (LANG, LC_*)":
            "Send the Mac's language to servers (LANG, LC_*)",
        "Desactivado, los servidores usan su propio idioma y no salen avisos como «setlocale: LC_CTYPE». Se aplica a las conexiones nuevas.":
            "When off, servers use their own language and warnings like “setlocale: LC_CTYPE” don't appear. Applies to new connections.",
        "Terminal local":
            "Local terminal",
        "✗ No hay sesión de inicio: márcala con clic derecho en una sesión":
            "✗ No startup session: set one by right-clicking a session",
        "Nueva terminal local":
            "New Local Terminal",
        "Abrir la sesión de inicio":
            "Open Startup Session",
        "Herramientas":
            "Tools",
        "Listas de equipos…":
            "Device Lists…",
        "Listas de equipos: la misma orden en muchos equipos por un salto (⇧⌘L)":
            "Device lists: the same command on many devices via a jump host (⇧⌘L)",
        "Se abre al arrancar (⌥⌘K)":
            "Opens at startup (⌥⌘K)",
        "No abrir al arrancar":
            "Don't open at startup",
        "⏻ Abrir al arrancar":
            "⏻ Open at startup",
        "⏻ Abrir al arrancar (sólo una; ⌥⌘K la abre cuando quieras)":
            "⏻ Open at startup (only one; ⌥⌘K opens it any time)",
        "Al arrancar":
            "At startup",
        "Sesión de inicio":
            "Startup session",
        "%@ (ya no existe)":
            "%@ (no longer exists)",
        "Abrir una terminal local al arrancar si no hay otras pestañas":
            "Open a local terminal at startup if there are no other tabs",
        "La sesión de inicio también se marca con clic derecho en la lista y se abre con ⌥⌘K; la terminal local, con ⌘T.":
            "The startup session can also be set by right-clicking it in the list and opened with ⌥⌘K; the local terminal, with ⌘T.",
        "Listas":
            "Lists",
        "puerto serie no válido":
            "invalid serial port",
        "«%@»: puerto serie «%@»":
            "“%@”: serial port “%@”",
        "«%@»: saltos de línea en el grupo o las notas":
            "“%@”: line breaks in the group or the notes",
        "«%@»: una nota no puede empezar por @grupo, @clave-grupo ni @nombre":
            "“%@”: a note can't start with @grupo, @clave-grupo or @nombre",
        "Puerto serie no válido: «%@» (sólo /dev/cu.* o /dev/tty.*)":
            "Invalid serial port: “%@” (only /dev/cu.* or /dev/tty.*)",
        "Puerto serie no válido: «%@» (sólo COMn)":
            "Invalid serial port: “%@” (only COMn)",
        "Velocidad no admitida: %@": "Unsupported speed: %@",
        "Trama no admitida: «%@»": "Unsupported framing: “%@”",
        "No se puede abrir «%@»: %@": "Can't open “%@”: %@",
        "el puerto se ha cerrado": "the port has closed",
        "El puerto no admite configuración: %@": "The port can't be configured: %@",
        "El puerto no admite la velocidad %@": "The port doesn't support the speed %@",
        "El puerto no acepta %@ %@: %@": "The port doesn't accept %@ %@: %@",
        "El puerto no ha aceptado: %@": "The port hasn't accepted: %@",
        "velocidad %@ (queda %@)": "speed %@ (left at %@)",
        "%@ bits de datos": "%@ data bits",
        "paridad %@": "parity %@",
        "%@ bits de parada": "%@ stop bits",
        "sin control de flujo": "no flow control",
        "No está «%@»: ¿está conectado el adaptador USB-serie?":
            "“%@” is not there: is the USB-serial adapter plugged in?",
        "No está %@ en este Mac":
            "%@ is not on this Mac",
        "Serie":
            "Serial",
        "Local":
            "Local",
        "Subir (dentro de su grupo)":
            "Move up (within its group)",
        "Bajar (dentro de su grupo)":
            "Move down (within its group)",
        "Todas (JSON)…":
            "All (JSON)…",
        "Todas (CSV)…":
            "All (CSV)…",
        "Grupo «%@» (JSON)…":
            "Group “%@” (JSON)…",
        "Exportar (sin contraseñas)":
            "Export (no passwords)",
        "SecureCRT, MobaXterm, PuTTY, electerm, CSV, un ssh_config o un JSON exportado":
            "SecureCRT, MobaXterm, PuTTY, electerm, CSV, an ssh_config or an exported JSON",
        "Exportar el grupo (JSON)…":
            "Export the group (JSON)…",
        "Exportar el grupo (CSV)…":
            "Export the group (CSV)…",
        "Este Mac":
            "This Mac",
        "Tipo":
            "Type",
        "Tu shell de inicio en este Mac (como ⌘T): sin contraseñas ni MultiExec.":
            "Your login shell on this Mac (like ⌘T): no passwords and no MultiExec.",
        "NOTAS":
            "NOTES",
        "Una por línea; se guardan como comentarios «# …» de la sesión (p. ej. «@proyecto despliegue»).":
            "One per line; saved as “# …” comments of the session (e.g. “@proyecto rollout”).",
        "Puerto serie":
            "Serial port",
        "(elige uno)":
            "(choose one)",
        "%@ (no conectado)":
            "%@ (not connected)",
        "Volver a buscar puertos":
            "Look for ports again",
        "Ruta del puerto":
            "Port path",
        "Sólo /dev/cu.* o /dev/tty.*, sin espacios ni símbolos":
            "Only /dev/cu.* or /dev/tty.*, no spaces or symbols",
        "Velocidad":
            "Speed",
        "Bits de datos":
            "Data bits",
        "Paridad":
            "Parity",
        "Par":
            "Even",
        "Impar":
            "Odd",
        "Bits de parada":
            "Stop bits",
        "La app abre el puerto y le aplica velocidad, bits de datos, paridad y bits de parada (sin control de flujo); si el puerto no acepta algún valor, la pestaña lo dice y no se conecta. Para salir, cierra la pestaña.":
            "The app opens the port and applies speed, data bits, parity and stop bits (no flow control); if the port doesn't accept a value, the tab says so and doesn't connect. To quit, close the tab.",
        "✗ No hay sesiones que exportar":
            "✗ No sessions to export",
        "✓ %@ exportadas a %@ (sin contraseñas)":
            "✓ %@ exported to %@ (no passwords)",
        "CSV del inventario, un ssh_config o un JSON exportado desde aquí. Las carpetas pasan a ser grupos. Nunca se importa ninguna contraseña.":
            "an inventory CSV, an ssh_config or a JSON exported from here. Folders become groups. No password is ever imported.",
        "Queda una copia en ssh_config.anterior. Su contraseña del Llavero no se toca.":
            "A copy stays in ssh_config.anterior. Its Keychain password is not touched.",
        "Buscar sesión, equipo, IP, usuario o tipo":
            "Search session, device, IP, user or type",
        "Nueva sesión en este grupo…":
            "New session in this group…",
        "Copiar orden sftp":
            "Copy sftp command",
        "%@ a %@ %@ · para salir, cierra la pestaña":
            "%@ at %@ %@ · to quit, close the tab",
        "✗ «%@»: %@":
            "✗ “%@”: %@",
        "(elige una)":
            "(choose one)",
        "%@ (no está en tus sesiones)":
            "%@ (not in your sessions)",
        "Contraseña del Llavero":
            "Keychain password",
        "Su contraseña del Llavero":
            "Its Keychain password",
        "Gestionar…":
            "Manage…",
        "Guardar o cambiar contraseñas del Llavero (Ajustes → Contraseñas)":
            "Save or change Keychain passwords (Settings → Passwords)",
        "No hay contraseñas con nombre en el Llavero: guárdala primero en Ajustes → Contraseñas.":
            "There are no named passwords in the Keychain: save it first in Settings → Passwords.",
            "Abrir en el editor…":
            "Open in Editor…",
        "Crea una copia personalizada (si no la hay) y la abre en tu editor de texto":
            "Creates a custom copy (if there isn't one) and opens it in your text editor",
        "No encuentro las reglas de la app":
            "Can't find the app's rules",
        "Editar la regla":
            "Edit Rule",
        "Nueva regla…":
            "New Rule…",
        "Restaurar las de serie…":
            "Restore Defaults…",
        "Van por orden: la primera que encaja colorea. Al cambiar algo se guardan en tu archivo personalizado.":
            "Rules apply in order: the first one that matches colors. Any change is saved to your custom file.",
        "✓ Regla «%@» guardada":
            "✓ Rule “%@” saved",
        "✓ Duplicada: «%@»":
            "✓ Duplicated: “%@”",
        "¿Borrar la regla «%@»?":
            "Delete the rule “%@”?",
        "Queda una copia del archivo anterior (resaltado.yml.anterior).":
            "A copy of the previous file is kept (resaltado.yml.anterior).",
        "✓ Borrada «%@»":
            "✓ Deleted “%@”",
        "¿Volver a las reglas de serie?":
            "Go back to the default rules?",
        "Tus reglas personalizadas se sustituyen (queda copia en resaltado.yml.anterior) y se encienden todas.":
            "Your custom rules are replaced (a copy is kept in resaltado.yml.anterior) and all of them are turned on.",
        "Restaurar":
            "Restore",
        "✓ Reglas de serie restauradas":
            "✓ Default rules restored",
        "Falta la descripción":
            "Description is missing",
        "Ya hay otra regla con esa descripción":
            "Another rule already has that description",
        "p. ej. VLAN":
            "e.g. VLAN",
        "Expresión regular":
            "Regular expression",
        "✓ Válida · %@ grupos":
            "✓ Valid · %@ groups",
        "Exclusiva: lo que colorea ya no lo colorea ninguna regla de después":
            "Exclusive: what it colors is not colored by any later rule",
        "Nueva regla":
            "New Rule",
        "Sintaxis de ChromaTerm/Python: (?i) sin distinguir mayúsculas, \\b borde de palabra, (…) grupos.":
            "ChromaTerm/Python syntax: (?i) case-insensitive, \\b word boundary, (…) groups.",
        "Añadir color para un grupo":
            "Add Color for a Group",
        "Colores":
            "Colors",
        "Grupo 0 = todo el acierto. Los colores con nombre siguen al tema (si está activado «Con los colores del tema»).":
            "Group 0 = the whole match. Named colors follow the theme (if “With the theme colors” is on).",
        "Vista previa (sólo esta regla)":
            "Preview (this rule only)",
        "Colorea %@ líneas de la muestra":
            "Colors %@ lines of the sample",
        "todo":
            "all",
        "Texto":
            "Text",
        "Fondo":
            "Background",
        "Negrita":
            "Bold",
        "Cursiva":
            "Italic",
        "Subrayado":
            "Underline",
        "Quitar este color":
            "Remove this color",
        "Ninguno":
            "None",
        "%@: otro color (#rrggbb)":
            "%@: another color (#rrggbb)",
        "Abrir el registro de errores":
            "Open Error Log",
        "Conectar, terminal local, sesión nueva o una favorita":
            "Connect, local terminal, new session or a favorite",
        "Nueva sesión…":
            "New Session…",
        "Nueva sesión SFTP…":
            "New SFTP Session…",
        "Nueva sesión serie…":
            "New Serial Session…",
        "Favoritas":
            "Favorites",
        "Falta la expresión":
            "Expression is missing",
        "La expresión no puede llevar saltos de línea":
            "The expression can't contain line breaks",
        "Expresión no válida (revisa paréntesis, corchetes y escapes)":
            "Invalid expression (check parentheses, brackets and escapes)",
        "Encaja con el texto vacío: no colorearía nada":
            "Matches empty text: it would color nothing",
        // Ratón, barra superior y lista de sesiones
        "Ratón":
            "Mouse",
        "Copiar al seleccionar":
            "Copy on select",
        "Pegar con clic derecho":
            "Paste on right-click",
        "Como en PuTTY o SecureCRT. El clic derecho pega igual que ⌘V; con ⌃ o ⌥ abre el menú de siempre.":
            "Like PuTTY or SecureCRT. Right-click pastes just like ⌘V; with ⌃ or ⌥ it opens the usual menu.",
        "Copiar":
            "Copy",
        "Pegar":
            "Paste",
        "Seleccionar todo":
            "Select All",
        "Nueva terminal local: tu shell en este Mac (⌘T)":
            "New local terminal: your shell on this Mac (⌘T)",
        "al arrancar":
            "at launch",
        "Recientes":
            "Recent",
        "Nada coincide con «%@»":
            "Nothing matches “%@”",
        "✓ %@ · %@ archivos":
            "✓ %@ · %@ files",
        "🔑 «%@» guardada en el Llavero":
            "🔑 “%@” saved in the Keychain",
        "✗ Nombre no válido":
            "✗ Invalid name",
        "⇅ TRANSFERENCIAS %@/%@":
            "⇅ TRANSFERS %@/%@",
        "%@ elegidos":
            "%@ selected",
        "%@ elementos":
            "%@ items",
        "%@ elementos · %@":
            "%@ items · %@",
        "Abre otra pestaña SFTP o FTP y conéctala":
            "Open another SFTP or FTP tab and connect it",
        "Abrir la consola":
            "Open the console",
        "Abrir también en el Finder":
            "Also open in Finder",
        "Actualizar":
            "Refresh",
        "Adelante":
            "Forward",
        "¿Borrar %@ elementos?":
            "Delete %@ items?",
        "¿Borrar «%@»?":
            "Delete “%@”?",
        "cancelada":
            "cancelled",
        "Cancelada":
            "Cancelled",
        "Carpeta de arriba":
            "Parent folder",
        "Carpeta vacía":
            "Empty folder",
        "Conexión cerrada":
            "Connection closed",
        "Consola":
            "Console",
        "Consola sftp":
            "sftp console",
        "Contraseña de %@@%@":
            "Password for %@@%@",
        "Copiando de «%@» a «%@»…":
            "Copying from “%@” to “%@”…",
        "Copiar directamente a otro servidor abierto (en memoria, sin pasar por el disco del Mac)":
            "Copy straight to another open server (in memory, never touching the Mac's disk)",
        "Copiar la ruta":
            "Copy path",
        "Crear":
            "Create",
        "Demasiados niveles de carpetas en «%@»":
            "Too many folder levels in “%@”",
        "Descargar…":
            "Download…",
        "Descargar al Mac":
            "Download to the Mac",
        "Descargar aquí":
            "Download here",
        "Desplegar aquí":
            "Expand here",
        "¿Dónde guardo %@?":
            "Where should %@ be saved?",
        "El servidor no lo admite":
            "The server doesn't support it",
        "Enviar a…":
            "Send to…",
        "Enviar a otro servidor":
            "Send to another server",
        "Error del servidor (%@)":
            "Server error (%@)",
        "Escribir la ruta":
            "Type the path",
        "Fin del archivo":
            "End of file",
        "FTP no tiene consola: macOS no trae cliente":
            "FTP has no console: macOS ships no client",
        "FTP no tiene consola: usa la vista gráfica":
            "FTP has no console: use the graphical view",
        "FTP no va cifrado: la contraseña viaja tal cual por la red.":
            "FTP isn't encrypted: the password travels in clear over the network.",
        "FTP: %@":
            "FTP: %@",
        "FTP: el servidor ha cerrado la conexión":
            "FTP: the server closed the connection",
        "FTP: listado demasiado grande":
            "FTP: listing too large",
        "FTP: modo pasivo no válido":
            "FTP: invalid passive mode",
        "FTP: respuesta demasiado larga":
            "FTP: reply too long",
        "FTP: respuesta no válida":
            "FTP: invalid reply",
        "FTP: sin cifrar":
            "FTP: unencrypted",
        "FTP: usuario o contraseña no válidos":
            "FTP: invalid user or password",
        "Guardarla en el Llavero como «%@»":
            "Save it in the Keychain as “%@”",
        "La consola sftp de siempre (put, get, ls…)":
            "The usual sftp console (put, get, ls…)",
        "La consola sftp ha terminado: la vista gráfica sigue conectada":
            "The sftp console has ended: the graphical view is still connected",
        "Las carpetas se borran con todo lo que llevan dentro. No se puede deshacer.":
            "Folders are deleted with everything inside. This can't be undone.",
        "Más de %@ archivos: cópialos por partes":
            "More than %@ files: copy them in parts",
        "Modificado":
            "Modified",
        "Mostrar los archivos ocultos (.algo)":
            "Show hidden files (.something)",
        "No arranca %@":
            "%@ doesn't start",
        "No arranca %@: %@":
            "%@ doesn't start: %@",
        "No arranca %@: atributos (alloc)":
            "%@ doesn't start: attribute list allocation failed",
        "No arranca %@: CreatePseudoConsole 0x%@":
            "%@ doesn't start: CreatePseudoConsole 0x%@",
        "No arranca %@: InitializeProcThreadAttributeList":
            "%@ doesn't start: InitializeProcThreadAttributeList",
        "No arranca %@: tuberias de entrada":
            "%@ doesn't start: input pipe error",
        "No arranca %@: tuberias de salida":
            "%@ doesn't start: output pipe error",
        "No arranca %@: UpdateProcThreadAttribute":
            "%@ doesn't start: UpdateProcThreadAttribute",
        "No existe":
            "Doesn't exist",
        "No se ha podido conectar":
            "Couldn't connect",
        "No se puede escribir en «%@»":
            "Can't write to “%@”",
        "Nombre no válido":
            "Invalid name",
        "Nueva carpeta":
            "New folder",
        "Nueva carpeta…":
            "New folder…",
        "Nueva carpeta en %@":
            "New folder in %@",
        "Permiso denegado":
            "Permission denied",
        "Permisos":
            "Permissions",
        "Plegar":
            "Collapse",
        "Propietario":
            "Owner",
        "Quitar las acabadas":
            "Clear finished",
        "Reintentar":
            "Retry",
        "Renombrar":
            "Rename",
        "Renombrar «%@»":
            "Rename “%@”",
        "Se borra del servidor. No se puede deshacer.":
            "It's deleted from the server. This can't be undone.",
        "Se ha cerrado la conexión":
            "The connection was closed",
        "Se ha perdido la conexión":
            "The connection was lost",
        "FTP no disponible en este sistema":
            "FTP not available on this system",
        "Se suben a %@":
            "They're uploaded to %@",
        "Se sustituirá lo que haya en el servidor de destino.":
            "Whatever is on the destination server will be replaced.",
        "Se sustituirá lo que haya en el servidor.":
            "Whatever is on the server will be replaced.",
        "servidor ↔ servidor en memoria · sin pasar por el disco del Mac":
            "server ↔ server in memory · never touching the Mac's disk",
        "SFTP: cifrado (ssh)":
            "SFTP: encrypted (ssh)",
        "SFTP: el servidor no habla SFTP":
            "SFTP: the server doesn't speak SFTP",
        "SFTP: paquete cortado":
            "SFTP: truncated packet",
        "SFTP: respuesta inesperada":
            "SFTP: unexpected reply",
        "sftp> put · get · ls · cd · help":
            "sftp> put · get · ls · cd · help",
        "Subir aquí…":
            "Upload here…",
        "Subir archivos o carpetas del Mac":
            "Upload files or folders from the Mac",
        "Suelta para subir a %@":
            "Drop to upload to %@",
        "TRANSFERENCIAS":
            "TRANSFERS",
        "Tu carpeta de inicio":
            "Your home folder",
        "Usuario o contraseña no válidos":
            "Invalid user or password",
        "Vista gráfica":
            "Graphical view",
        "Ya existe «%@»":
            "“%@” already exists",
        "Ya existe en %@: %@":
            "Already exists in %@: %@",
        "Se abre en el explorador gráfico (con el mismo alias, salto, puerto y usuario que ssh); la consola sftp, con un clic. La contraseña, como en ssh.":
            "Opens in the graphical browser (same alias, jump, port and user as ssh); the sftp console is one click away. The password works as in ssh.",
        "Se abre en el explorador gráfico de la app (subir, bajar, renombrar, borrar). FTP no va cifrado: si el equipo lo admite, mejor SFTP. La contraseña, del Llavero o se pide.":
            "Opens in the app's graphical browser (upload, download, rename, delete). FTP isn't encrypted: prefer SFTP if the device supports it. The password comes from the Keychain or is asked for.",
        "✗ Es la misma carpeta del mismo servidor: elige otra de destino":
            "✗ That's the same folder on the same server: pick another destination",
        "✗ «%@» es la misma carpeta que la de origen: no se copia nada encima del original":
            "✗ “%@” is the same folder as the source: nothing is copied over the original",
        "No se ha podido comprobar que «%@» no es la carpeta de origen: no se copia":
            "Couldn't check that “%@” isn't the source folder: nothing copied",
        "Calcular / ver MD5…":
            "Compute / show MD5…",
        "MD5 de «%@»":
            "MD5 of “%@”",
        "Leyendo del servidor… %@":
            "Reading from the server… %@",
        "Copiado":
            "Copied",
        "Copiar MD5":
            "Copy MD5",
        "Comparar con MD5 conocido":
            "Compare with a known MD5",
        "Pega el MD5 (o la línea de md5sum / verify /md5)":
            "Paste the MD5 (or the md5sum / verify /md5 line)",
        "✓ Coincide: el archivo es idéntico":
            "✓ Match: the file is identical",
        "✗ No coincide: el archivo no es el esperado":
            "✗ No match: this isn't the expected file",
        "Pega un MD5 para comprobar el archivo":
            "Paste an MD5 to check the file",
        "No hay un MD5 (32 caracteres hexadecimales) en lo pegado":
            "There's no MD5 (32 hex characters) in what you pasted",
        "Abre la sesión tal como está, sin guardar los cambios":
            "Opens the session as it is, without saving the changes",
        "Guarda los cambios sin abrir ninguna pestaña":
            "Saves the changes without opening a tab",
        "✗ No se encuentra «%@» en las sesiones guardadas":
            "✗ Can't find “%@” among the saved sessions",
        "✓ «%@» abierta sin guardar: los cambios siguen aquí":
            "✓ “%@” opened without saving: your changes are still here",
        "«%@»: saltos de línea o caracteres de control en un campo":
            "“%@”: line breaks or control characters in a field",
        "«%@»: «%@» no puede ir en las opciones (abriría otro bloque)":
            "“%@”: “%@” can't go in the options (it would open another block)",
        "«%@»: el equipo, el usuario o el salto no pueden empezar por «-»":
            "“%@”: the host, user or jump host can't start with “-”",
        "«%@»: el nombre no puede empezar por «-»":
            "“%@”: the name can't start with “-”",
        "Conexión cancelada":
            "Connection cancelled",
        "no contesta en %@ s (¿está bloqueado?)":
            "no answer in %@ s (is it locked?)",
        "error %@ del Administrador de credenciales de Windows":
            "Windows Credential Manager error %@",
        "%@:%@ no contesta en %@ s (¿cortafuegos, VPN o puerto equivocado?)":
            "%@:%@ doesn't answer in %@ s (firewall, VPN or wrong port?)",
        "%@ rechaza la conexión en el puerto %@":
            "%@ refuses the connection on port %@",
        "No hay ruta hasta %@ (¿VPN desconectada?)":
            "No route to %@ (VPN disconnected?)",
        "No se encuentra el equipo «%@»":
            "Can't find host “%@”",
        "FTP: el servidor no contesta (%@ s)":
            "FTP: the server doesn't answer (%@ s)",
        "FTP: no se pudo inicializar la red":
            "FTP: network initialisation failed",
        "Comprobar MD5":
            "Check MD5",
        "Al acabar cada archivo se vuelve a leer del destino y su MD5 tiene que ser el de lo leído del origen; si no, no se guarda. Con destino remoto tarda más (se lee dos veces).":
            "When each file is done it's read back from the destination and its MD5 must match what was read from the source; otherwise it isn't saved. With a remote destination it takes longer (it's read twice).",
        " · MD5 ✓":
            " · MD5 ✓",
        "«%@»: el salto no deja reenviar (-J)":
            "“%@”: the jump host doesn't allow forwarding (-J)",
        "Para llegar, la app entraría en «%@» y escribiría allí «%@». Lo que escribas después (también la contraseña del destino) pasará por la shell de ese salto: hazlo sólo si confías en él. La contraseña del destino no se escribirá sola.":
            "To get there, the app would log into “%@” and type “%@” there. Whatever you type next (the destination password too) will go through that jump host's shell: only do it if you trust it. The destination password won't be typed automatically.",
        "Entrar por el salto":
            "Go through the jump host",
        "\r\n\u{1b}[38;5;204m[NetDeck] El salto no deja reenviar (-J) y no se ha entrado por él\u{1b}[0m":
            "\r\n\u{1b}[38;5;204m[NetDeck] The jump host doesn't allow forwarding (-J) and it wasn't used\u{1b}[0m",
        "\r\n\u{1b}[38;5;221m[NetDeck] El salto no deja reenviar (-J): entro en el salto y escribo «%@» (la contraseña del destino sólo se sugiere)\u{1b}[0m\r\n":
            "\r\n\u{1b}[38;5;221m[NetDeck] The jump host doesn't allow forwarding (-J): logging into it and typing “%@” (the destination password is only suggested)\u{1b}[0m\r\n",
        "MD5 distinto en «%@» (origen %@, copia %@): no se ha guardado":
            "MD5 mismatch for “%@” (source %@, copy %@): not saved",
        "Borrando «%@»…":
            "Deleting “%@”…",
        "Borrando %@ elementos…":
            "Deleting %@ items…",
        "ssh -G no ha contestado en %@ s (¿un Include o «Match exec» que no acaba?)":
            "ssh -G didn't answer in %@ s (an Include or “Match exec” that never ends?)",
        "El servidor no contesta (%@ s): se ha cancelado":
            "The server doesn't answer (%@ s): cancelled",
        "¿Abrir las %@ sesiones de «%@»?":
            "Open the %@ sessions in “%@”?",
        "Cada una en su pestaña (también las de sus subcarpetas).":
            "Each one in its own tab (subfolders included).",
        "Grupos":
            "Groups",
        "Abrir todas":
            "Open all",
        "Abrir las %@ (si son varias, en la vista dividida)":
            "Open all %@ (several go into the split view)",
        "Cada equipo en su pestaña por el salto (tal como está, sin guardar)":
            "Each device in its own tab through the jump host (as it is, without saving)",
        "LISTAS":
            "LISTS",
        "%@ equipos":
            "%@ devices",
        "Pon los equipos, el salto y «Guardar lista»":
            "Enter the devices, the jump host and “Save list”",
        "La lista «%@» tiene cambios sin guardar":
            "The list “%@” has unsaved changes",
        "✗ Ponle un nombre a la lista":
            "✗ Give the list a name",
        "Reutilizar la conexión al salto":
            "Reuse the jump host connection",
        "Las pestañas que pasan por el mismo salto usan una sola conexión a él (abierta 2 min tras cerrar la última): no se vuelven a autenticar en el bastión.":
            "Tabs that go through the same jump host share a single connection to it (kept open for 2 min after the last one closes): they don't authenticate on the bastion again.",
        "Empezar con los de ejemplo":
            "Start with the sample ones",
        "Unos botones de muestra (show interfaces de Cisco, Juniper y Huawei, ping…) para editarlos a tu gusto":
            "A few sample buttons (Cisco, Juniper and Huawei show interfaces, ping…) to edit as you like",
        "Carpeta de destino no válida":
            "Invalid destination folder",
        "«%@» no se puede mover dentro de sí misma":
            "“%@” can't be moved into itself",
        "Ya hay «%@» en %@: no se mueve":
            "“%@” already exists in %@: not moved",
        "Mover a…":
            "Move to…",
        "Mover «%@» a…":
            "Move “%@” to…",
        "Mover %@ elementos a…":
            "Move %@ items to…",
        "Carpeta de destino en este servidor (ruta completa). Se mueve sin copiar: no se sustituye nada que ya exista.":
            "Destination folder on this server (full path). It's moved without copying: nothing that already exists is replaced.",
        "Mover":
            "Move",
        "Carpeta":
            "Folder",
        "Moviendo «%@»…":
            "Moving “%@”…",
        "Moviendo %@ elementos…":
            "Moving %@ items…",
        "Suelta para mover a %@":
            "Drop to move to %@",
        "No se puede leer lo que has soltado": "What you dropped can’t be read",
        "no se ha podido volver a leer la carpeta": "the folder couldn’t be read again",
        "✗ Carpeta de destino no válida":
            "✗ Invalid destination folder",
        "Elegir el color de «f.%@»":
            "Choose the color of “f.%@”",
        "«f.%@»: %@": "“f.%@”: %@",
        "Volver al color del tema":
            "Back to the theme color",
        "Colores del resaltado (tema «%@»)":
            "Highlight colors (theme “%@”)",
        "Volver a los del tema":
            "Back to the theme ones",
        "Sólo cambian el texto que colorea el resaltado en el terminal, y sólo con este tema: la interfaz y los demás temas siguen igual. Las reglas piden el hueco («f.green»): aquí eliges su color, el nombre de al lado dice el que se ve y debajo sale qué reglas lo usan.":
            "Only the text the highlighting colors in the terminal changes, and only with this theme: the interface and the other themes stay as they are. Rules ask for the slot (“f.green”): here you choose its color, the name next to it says the one you see and below it are the rules that use it.",
        "rojo": "red",
        "naranja": "orange",
        "amarillo": "yellow",
        "verde": "green",
        "cian": "cyan",
        "azul": "blue",
        "morado": "purple",
        "magenta": "magenta",
        "rosa": "pink",
        "blanco": "white",
        "gris": "gray",
        "negro": "black",
        "%@ claro": "light %@",
        "%@ oscuro": "dark %@",
        "Añadir las nuevas de serie (%@)":
            "Add the new built-in ones (%@)",
        "✓ Añadidas: %@":
            "✓ Added: %@",
        "Reglas que trae la app y no están en las tuyas; las tuyas no cambian":
            "Rules that come with the app and are not in yours; yours do not change",
        "Hay reglas que no se pueden leer (%@): arréglalas en el editor y pulsa Recargar; así no se pierden":
            "Some rules cannot be read (%@): fix them in the editor and press Reload, so they are not lost",
        "✗ Faltaba el archivo de sesiones: recuperadas %@ sesiones de %@":
            "✗ The sessions file was missing: %@ sessions recovered from %@",
        "✗ %@ no incluía tus sesiones: vuelto a incluir (copia del anterior junto a él)":
            "✗ %@ didn't include your sessions: included again (copy of the previous one next to it)",
        "✗ No se ha podido comprobar que %@ incluya tus sesiones: %@": "✗ Couldn't check that %@ includes your sessions: %@",
        "%@ líneas": "%@ lines",
        "Historial": "Scrollback",
        "Líneas guardadas por pestaña": "Lines kept per tab",
        "Las que puedes volver a ver subiendo con la rueda o la barra. Se aplica también a las pestañas abiertas: si bajas el número, se pierden las más antiguas que no quepan.":
            "The lines you can scroll back to with the wheel or the scroll bar. Also applies to open tabs: lowering it drops the oldest lines that no longer fit.",
        "Selección rectangular: mantén ⌥ y arrastra para elegir sólo unas columnas (p. ej. las IP de un «show ip interface brief»); ⌘C la copia.":
            "Rectangular selection: hold ⌥ and drag to pick just some columns (e.g. the IPs of a “show ip interface brief”); ⌘C copies it.",
        "no se puede ejecutar %@": "can't run %@",
        "no se puede ejecutar %@: %@": "can't run %@: %@",
        "ssh -G ha terminado con la señal %@": "ssh -G was ended by signal %@",
        "no se ha podido hacer la copia de seguridad de las sesiones (%@): no se ha guardado nada":
            "couldn't back up the sessions (%@): nothing has been saved",
        "no se ha podido añadir el Include a %@: no se ha guardado nada": "couldn't add the Include to %@: nothing has been saved",
        "Ya se están guardando las sesiones": "The sessions are already being saved",
        "Guardando…": "Saving…",
        "La clave que presenta el equipo no es la guardada en known_hosts. Puede que se haya reinstalado o cambiado, o que alguien esté interceptando la conexión (ataque «man in the middle»). Acepta sólo si sabes por qué ha cambiado.":
            "The key the host presents isn't the one saved in known_hosts. It may have been reinstalled or replaced, or someone may be intercepting the connection (a “man in the middle” attack). Accept only if you know why it changed.",
        "Huella de la clave nueva (%@): %@": "New key fingerprint (%@): %@",
        "Clave antigua en %@": "Old key in %@",
        "⚠️ La clave del equipo «%@» ha cambiado": "⚠️ The host key of “%@” has changed",
        "Aceptar y Actualizar Clave": "Accept and Update Key",
        "«%@» → «%@» no vale": "“%@” → “%@” isn't valid",
        "no se ha podido copiar la app nueva (sigue la de antes): %@": "couldn't copy the new app (the previous one stays): %@",
        "no se ha podido apartar la app de antes (sigue en su sitio): %@": "couldn't move the previous app aside (it stays in place): %@",
        "no se ha podido poner la app nueva (sigue la de antes): %@": "couldn't put the new app in place (the previous one stays): %@",
        "«%@» no es un equipo válido": "“%@” isn't a valid host",
        "\r\n\u{1b}[38;5;204m[NetDeck] La clave del equipo «%@» ha cambiado: no se ha conectado\u{1b}[0m\r\n":
            "\r\n\u{1b}[38;5;204m[NetDeck] The host key of “%@” has changed: not connected\u{1b}[0m\r\n",
        "\u{1b}[38;5;204m[NetDeck] known_hosts no se ha tocado\u{1b}[0m": "\u{1b}[38;5;204m[NetDeck] known_hosts left untouched\u{1b}[0m",
        "\u{1b}[38;5;204m[NetDeck] No se ha podido quitar la clave vieja: %@\u{1b}[0m":
            "\u{1b}[38;5;204m[NetDeck] Couldn't remove the old key: %@\u{1b}[0m",
        "\u{1b}[38;5;51m[NetDeck] Clave vieja de «%@» quitada de %@\u{1b}[0m": "\u{1b}[38;5;51m[NetDeck] Old key of “%@” removed from %@\u{1b}[0m",
        "\r\n\u{1b}[38;5;204m[NetDeck] ¡Ojo! La huella no es la que aceptaste: contesta tú\u{1b}[0m\r\n":
            "\r\n\u{1b}[38;5;204m[NetDeck] Careful! The fingerprint isn't the one you accepted: answer yourself\u{1b}[0m\r\n",
        "%@ · y %@ no ha vuelto a como estaba: tienes su copia en .anterior":
            "%@ · and %@ couldn't be put back as it was: its copy is in .anterior",
        "no se ha podido poner la app nueva ni volver a la de antes: las dos están en %@ (la anterior es «anterior.app»)":
            "couldn't put the new app in place nor restore the previous one: both are in %@ (the previous one is “anterior.app”)",
        "el aviso es de «%@», no de esta conexión (%@)": "the warning is about “%@”, not this connection (%@)",
        "ssh no ha dicho de qué equipo es la clave": "ssh didn't say which host the key belongs to",
        "ssh no ha dicho en qué known_hosts está la clave vieja": "ssh didn't say which known_hosts holds the old key",
        "«%@» no es un known_hosts de esta conexión": "“%@” isn't a known_hosts file of this connection",
        "«ssh -G» no ha dicho qué known_hosts usa esta conexión": "“ssh -G” didn't say which known_hosts this connection uses",
        "\u{1b}[38;5;204m[NetDeck] No se toca known_hosts: %@\u{1b}[0m": "\u{1b}[38;5;204m[NetDeck] known_hosts left untouched: %@\u{1b}[0m",
        "✓ Guardadas; los cambios de mientras se guardaba siguen sin guardar": "✓ Saved; the changes made while saving are still unsaved",
        "✓ «%@» abierta: los cambios sin guardar siguen aquí": "✓ “%@” opened: the unsaved changes are still here",
        "Espera a que terminen de guardarse": "Wait until saving finishes",
        "«%@» es una carpeta o un enlace en el destino: no se sustituye ni se toca": "“%@” is a folder or a link at the destination: it isn't replaced or touched",
        "✗ No se graba «%@»: no se puede escribir en %@ (%@)": "✗ “%@” isn't being logged: can't write to %@ (%@)",
        "✗ Se ha dejado de grabar «%@»: %@": "✗ Logging of “%@” has stopped: %@",
        "Cerrar la pestaña": "Close the tab",
        "No se sabe qué es «%@» en el destino: no se sustituye": "It's unknown what “%@” is at the destination: it isn't replaced",
        "Cerrar «%@»": "Close “%@”",
        "fuente «%@» no válida": "invalid font “%@”",
        "tamaño de letra «%@»": "font size “%@”",
        "tema «%@» no válido": "invalid theme “%@”",
        "historial «%@» fuera de lo admitido": "scrollback “%@” out of the allowed range",
        "prompt: %@": "prompt: %@",
        "vacío": "empty",
        "más de %@ caracteres": "more than %@ characters",
        "saltos de línea o caracteres de control": "line breaks or control characters",
        "no es una expresión regular válida": "not a valid regular expression",
        "«%@»: «@%@» va en la sección Perfil, no en las notas": "“%@”: “@%@” belongs in the Profile section, not in the notes",
        "«%@»: %@": "“%@”: %@",
        "Heredar (%@)": "Inherit (%@)",
        "%@ (no está)": "%@ (missing)",
        "%@ (no instalada)": "%@ (not installed)",
        "Líneas guardadas": "Scrollback lines",
        "Tecla ⌥": "⌥ key",
        "escribe «@», «#», «|»…": "types “@”, “#”, “|”…",
        "Escribe «@», «#», «|»… (teclado español)": "Types “@”, “#”, “|”… (Spanish keyboard)",
        "Como Meta (Esc + tecla: emacs, readline)": "As Meta (Esc + key: emacs, readline)",
        "Retroceso": "Backspace",
        "Envía DEL (^?)": "Sends DEL (^?)",
        "Envía ^H (equipos antiguos, consolas)": "Sends ^H (old devices, consoles)",
        "Prompt (regex)": "Prompt (regex)",
        "Heredar (genérico)": "Inherit (generic)",
        "Prompt no válido: %@": "Invalid prompt: %@",
        "PERFIL": "PROFILE",
        "Lo que dejes en «Heredar» sigue a Ajustes. El prompt (p. ej. ^core-\\d+[#>]$) sustituye al genérico para saber que has entrado y para el pegado seguro; una línea que pide contraseña, passphrase u OTP nunca cuenta como prompt.": "Whatever you leave on “Inherit” follows Settings. The prompt (e.g. ^core-\\d+[#>]$) replaces the generic one to know you're logged in and for safe paste; a line asking for a password, passphrase or OTP never counts as a prompt.",
        "Esconder los ocultos": "Hide hidden files",
        "Mostrar los ocultos": "Show hidden files",
        "Más": "More",
        "Ocultar el explorador (⇧⌘B)": "Hide the browser (⇧⌘B)",
        "Editar en tu editor de texto: al guardar se sube al servidor": "Edit in your text editor: saving uploads it to the server",
        "Ocultar": "Hide",
        "Arrastra para cambiar el ancho del explorador": "Drag to change the browser's width",
        "El explorador se conecta cuando entre el terminal": "The browser connects once the terminal has logged in",
        "Explorador SFTP sin conectar": "SFTP browser not connected",
        "Conectar ya": "Connect now",
        "✗ «%@» es demasiado grande para editarlo (máximo %@)": "✗ “%@” is too large to edit (maximum %@)",
        "Bajando «%@» para editarlo…": "Downloading “%@” to edit it…",
        "✗ No se puede editar «%@»: %@": "✗ Can't edit “%@”: %@",
        "✗ No se puede abrir «%@» en el editor: %@": "✗ Can't open “%@” in the editor: %@",
        "✎ «%@» abierto en el editor: al guardarlo se sube al servidor": "✎ “%@” open in the editor: saving it uploads it to the server",
        "✗ «%@» guardado en el Mac pero sin conexión: se subirá al reconectar el explorador": "✗ “%@” saved on the Mac but there's no connection: it will be uploaded when the browser reconnects",
        "Subiendo «%@»…": "Uploading “%@”…",
        "✓ «%@» guardado en el servidor (MD5 comprobado)": "✓ “%@” saved on the server (MD5 verified)",
        "«%@» ya no está en el servidor.": "“%@” is no longer on the server.",
        "«%@» ha cambiado en el servidor desde que lo abriste (otro tamaño u otro MD5).": "“%@” has changed on the server since you opened it (different size or MD5).",
        "⚠️ «%@» ha cambiado en el servidor": "⚠️ “%@” has changed on the server",
        "No se ha sobrescrito nada. Tu copia sigue en %@.": "Nothing has been overwritten. Your copy is still in %@.",
        "Sobrescribir": "Overwrite",
        "Guardar como copia": "Save as a copy",
        "✗ Sin conexión: no se ha guardado la copia de «%@»": "✗ No connection: the copy of “%@” hasn't been saved",
        "✓ Guardado como «%@» junto al original (que no se ha tocado)": "✓ Saved as “%@” next to the original (left untouched)",
        "✗ No se ha podido guardar la copia de «%@»: %@": "✗ Couldn't save the copy of “%@”: %@",
        "✗ No se han podido guardar las favoritas: %@": "✗ Couldn't save the favorites: %@",
        "«%@» lleva un salto de línea: en botones.txt cada botón va en una sola línea (varias órdenes, con « ;; »)":
            "“%@” contains a line break: in botones.txt each button goes on a single line (several commands, with “ ;; ”)",
        "«%@» no se ha subido: el servidor y tu copia siguen como estaban": "“%@” hasn't been uploaded: the server and your copy are unchanged",
        "Mostrar/ocultar el explorador SFTP": "Show/hide the SFTP browser",
        "Ocultar el explorador SFTP": "Hide the SFTP browser",
        "Explorador SFTP al lado (⇧⌘B)": "SFTP browser alongside (⇧⌘B)",
        "«%@» no es un archivo normal: no se edita": "“%@” isn't a regular file: it can't be edited",
        "«%@» no es un archivo de texto: no se edita": "“%@” isn't a text file: it can't be edited",
        "«%@» es demasiado grande para editarlo (máximo %@)": "“%@” is too large to edit (maximum %@)",
        "No se puede leer la copia local de «%@»": "Can't read the local copy of “%@”",
        "El explorador lateral sólo está en las pestañas ssh": "The side browser is only available in ssh tabs",
        "El salto no deja reenviar (-J): el explorador lateral no puede llegar a «%@»": "The jump host doesn't allow forwarding (-J): the side browser can't reach “%@”",
        "Macros guardadas (%@) en %@": "Macros saved (%@) in %@",
        "✗ Para grabar una macro, abre antes una pestaña de terminal": "✗ To record a macro, first open a terminal tab",
        "● Grabando una macro en «%@»: escribe las órdenes (las contraseñas no se graban)": "● Recording a macro in “%@”: type the commands (passwords aren't recorded)",
        "Grabación parada: no hay órdenes que guardar": "Recording stopped: no commands to save",
        "macro": "macro",
        "■ Grabadas %@ órdenes": "■ %@ commands recorded",
        " · %@ sin grabar (secretos)": " · %@ not recorded (secrets)",
        "✗ Macro «%@»: %@": "✗ Macro “%@”: %@",
        "⏳ Ya hay una macro en marcha (■ para pararla)": "⏳ A macro is already running (■ to stop it)",
        "✗ No hay ninguna pestaña donde reproducir «%@»": "✗ There's no tab to play “%@” in",
        "✗ Para la grabación antes de reproducir una macro en esa pestaña": "✗ Stop recording before playing a macro in that tab",
        "¿Reproducir «%@»?": "Play “%@”?",
        "%@ órdenes en %@": "%@ commands in %@",
        "Reproducir": "Play",
        "«%@» lleva órdenes peligrosas": "“%@” contains dangerous commands",
        "\n\nEn: %@": "\n\nIn: %@",
        "Reproducir igualmente": "Play anyway",
        "⎋ «%@» no se ha reproducido": "⎋ “%@” hasn't been played",
        "▶ «%@»": "▶ “%@”",
        " · Esc para cortar": " · Esc to stop",
        "«%@» en %@: ": "“%@” in %@: ",
        "✓ %@/%@ órdenes": "✓ %@/%@ commands",
        "⎋ parada en %@/%@": "⎋ stopped at %@/%@",
        "✗ error en el paso %@: %@": "✗ error at step %@: %@",
        "✗ paginador en el paso %@ (falta «terminal length 0»)": "✗ pager at step %@ (missing “terminal length 0”)",
        "✗ sin respuesta a tiempo en el paso %@": "✗ no response in time at step %@",
        "✗ paso %@ peligroso sin confirmar: %@": "✗ dangerous step %@ not confirmed: %@",
        "🔑 piden contraseña en el paso %@: paro (no escribo nada ahí)": "🔑 password requested at step %@: stopping (nothing is typed there)",
        "✗ macro no válida: %@": "✗ invalid macro: %@",
        "Macros…": "Macros…",
        "Grabar macro": "Record macro",
        "Parar la grabación": "Stop recording",
        "MACROS": "MACROS",
        "%@ órdenes": "%@ commands",
        "Grabar una macro en la pestaña activa": "Record a macro in the active tab",
        "Confirmar antes de reproducir": "Confirm before playing",
        "Sin pasos: añade uno abajo o graba una macro (●)": "No steps: add one below or record a macro (●)",
        "Añadir:": "Add:",
        "⚠ Lleva órdenes peligrosas: se confirman antes de reproducirla (%@)": "⚠ Contains dangerous commands: they're confirmed before playing (%@)",
        "Se para si el equipo da error, pagina o pide una contraseña (nunca la escribe). Esc, Ctrl+C o ■ la cortan.": "It stops if the device returns an error, pages or asks for a password (it never types it). Esc, Ctrl+C or ■ stop it.",
        "orden, p. ej. show ip interface brief": "command, e.g. show ip interface brief",
        "regex, p. ej. ^\\[OK\\]": "regex, e.g. ^\\[OK\\]",
        "dura": "lasts",
        "máx.": "max.",
        "Quitar": "Remove",
        "Reproducir aquí": "Play here",
        "En «%@»": "In “%@”",
        "En MultiExec": "In MultiExec",
        "En todas las pestañas de MultiExec que no se están autenticando": "In every MultiExec tab that isn't authenticating",
        "ya hay una macro con ese nombre": "there's already a macro with that name",
        "%@ ignoradas: ": "%@ ignored: ",
        "La macro «%@» tiene cambios sin guardar": "The macro “%@” has unsaved changes",
        "✓ Macro «%@» guardada": "✓ Macro “%@” saved",
        "¿Borrar la macro «%@»?": "Delete the macro “%@”?",
        "Queda una copia en macros.json.anterior.": "A copy remains in macros.json.anterior.",
        "Esperar prompt": "Wait for prompt",
        "Esperar texto": "Wait for text",
        "Pausa": "Pause",
        "Escribe una orden en la pestaña y pulsa Intro": "Types a command in the tab and presses Enter",
        "Espera a que el equipo vuelva a su prompt (como mucho «máx.» segundos)":
            "Waits for the device to return to its prompt (at most “max.” seconds)",
        "Espera a que salga un texto (expresión regular), como mucho «máx.» segundos":
            "Waits for a text to appear (regular expression), at most “max.” seconds",
        "Espera unos segundos sin mirar la salida": "Waits a few seconds without looking at the output",
        "Una macro repite órdenes en la pestaña activa. Tras cada «Enviar», espera al prompt antes de seguir.":
            "A macro repeats commands in the active tab. After each “Send”, it waits for the prompt before going on.",
        "Ejemplo: Enviar «terminal length 0» → Esperar prompt → Enviar «show ip interface brief» → Esperar prompt.":
            "Example: Send “terminal length 0” → Wait for prompt → Send “show ip interface brief” → Wait for prompt.",
        "Esperar texto: sigue cuando aparece la expresión regular (p. ej. ^\\[OK\\]), como mucho los segundos de «máx.».":
            "Wait for text: goes on when the regular expression appears (e.g. ^\\[OK\\]), at most the “max.” seconds.",
        "● Grabar: escribe las órdenes en la pestaña y pulsa ■ en la barra; vuelves aquí con ellas.":
            "● Record: type the commands in the tab and press ■ in the bar; you come back here with them.",
        "■ Parar la grabación": "■ Stop recording",
        "● Grabar macro en «%@»": "● Record macro in “%@”",
        "● Grabar macro": "● Record macro",
        "■ Parar la macro (Esc)": "■ Stop the macro (Esc)",
        "Reproducir en MultiExec (%@)": "Play in MultiExec (%@)",
        "Reproducir en «%@»": "Play in “%@”",
        "línea vacía": "empty line",
        "el tiempo de espera va de 1 a %@ s": "the timeout goes from 1 to %@ s",
        "la pausa va de 0,1 a %@ s": "the pause goes from 0.1 to %@ s",
        "sin nombre": "no name",
        "nombre de más de %@ caracteres": "name longer than %@ characters",
        "el nombre lleva caracteres de control": "the name contains control characters",
        "sin pasos": "no steps",
        "más de %@ pasos": "more than %@ steps",
        "no envía ninguna orden": "it doesn't send any command",
        "paso %@: %@": "step %@: %@",
        "%@ no se entiende (JSON roto): no lo sobrescribo hasta que guardes; entonces queda aparte en macros.json.ilegible": "%@ can't be understood (broken JSON): I won't overwrite it until you save; then it's set aside in macros.json.ilegible",
        "%@ es de otra versión (%@): no lo sobrescribo hasta que guardes; entonces queda aparte en macros.json.ilegible": "%@ is from another version (%@): I won't overwrite it until you save; then it's set aside in macros.json.ilegible",
        "macro %@: no se entiende; se ignora": "macro %@: can't be understood; ignored",
        "«%@»: %@; se ignora": "“%@”: %@; ignored",
        "«%@»: repetida; se ignora": "“%@”: duplicated; ignored",
        "Hay dos macros con el nombre «%@»": "There are two macros named “%@”",
        "Sesión no válida: «%@»": "Invalid session: “%@”",
        "elige una sesión o escribe el equipo": "choose a session or type the device",
        "Escucha no válida: «%@»": "Invalid listen address: “%@”",
        "el puerto de escucha va de 1 a 65535": "the listen port goes from 1 to 65535",
        "escuchar en «%@» abre el túnel a otros equipos: márcalo expresamente o deja 127.0.0.1": "listening on “%@” opens the tunnel to other machines: allow it explicitly or keep 127.0.0.1",
        "falta el destino (equipo y puerto)": "the destination is missing (device and port)",
        "Destino no válido: «%@»": "Invalid destination: “%@”",
        "el puerto de destino va de 1 a 65535": "the destination port goes from 1 to 65535",
        "puerto %@ por debajo de 1024: en el servidor sólo lo puede abrir root": "port %@ is below 1024: on the server only root can open it",
        "puerto %@ por debajo de 1024: reservado para servicios del sistema": "port %@ is below 1024: reserved for system services",
        "⚠ Escucha en «%@» del servidor: cualquiera que llegue a él entra por el túnel (y el servidor tiene que permitirlo con GatewayPorts)": "⚠ Listens on the server's “%@”: anyone who can reach it goes through the tunnel (and the server must allow it with GatewayPorts)",
        "⚠ Escucha en «%@»: cualquiera que llegue a este Mac por la red entra por el túnel": "⚠ Listens on “%@”: anyone who can reach this Mac over the network goes through the tunnel",
        "No está la sesión «%@» en el ssh_config": "The session “%@” isn't in the ssh_config",
        "«%@» no es una sesión ssh: los túneles van por ssh": "“%@” isn't an ssh session: tunnels go over ssh",
        "%@ no se entiende (JSON roto): no lo sobrescribo hasta que guardes; entonces queda aparte en tuneles.json.ilegible": "%@ can't be understood (broken JSON): I won't overwrite it until you save; then it's set aside in tuneles.json.ilegible",
        "%@ es de otra versión (%@): no lo sobrescribo hasta que guardes; entonces queda aparte en tuneles.json.ilegible": "%@ is from another version (%@): I won't overwrite it until you save; then it's set aside in tuneles.json.ilegible",
        "túnel %@: no se entiende; se ignora": "tunnel %@: can't be understood; ignored",
        "«%@»: repetido; se ignora": "“%@”: duplicated; ignored",
        "Hay dos túneles con el nombre «%@»": "There are two tunnels named “%@”",
        "no se encuentra la dirección «%@»": "the address “%@” can't be found",
        "el puerto %@ ya está en uso en %@": "port %@ is already in use on %@",
        "sin permiso para escuchar en el puerto %@": "no permission to listen on port %@",
        "«%@» no es una dirección de este Mac": "“%@” isn't an address of this Mac",
        "«%@» no es una dirección de este equipo": "“%@” isn't an address on this machine",
        "no se puede escuchar en %@:%@ (%@)": "can't listen on %@:%@ (%@)",
        "el puerto de escucha ya está en uso (Address already in use)": "the listen port is already in use (Address already in use)",
        "el servidor no deja abrir el puerto remoto (remote port forwarding failed: ¿ocupado, menor que 1024 o prohibido?)": "the server won't open the remote port (remote port forwarding failed: in use, below 1024 or forbidden?)",
        "el servidor o el salto no permiten reenviar puertos (administratively prohibited)": "the server or the jump host doesn't allow port forwarding (administratively prohibited)",
        "autenticación fallida (Permission denied)": "authentication failed (Permission denied)",
        "la clave del equipo no coincide con known_hosts (Host key verification failed)": "the host key doesn't match known_hosts (Host key verification failed)",
        "no se encuentra el equipo (Could not resolve hostname)": "the device can't be found (Could not resolve hostname)",
        "conexión rechazada (Connection refused)": "connection refused",
        "no responde (tiempo agotado)": "no response (timed out)",
        "ssh ha terminado (señal %@)": "ssh has ended (signal %@)",
        "ssh ha terminado (código %@)": "ssh has ended (code %@)",
        "Túneles guardados (%@) en %@": "Tunnels saved (%@) in %@",
        "Túnel «%@» activo": "Tunnel “%@” active",
        "✗ Túnel «%@»: %@": "✗ Tunnel “%@”: %@",
        "TÚNELES": "TUNNELS",
        "detenido": "stopped",
        "iniciando…": "starting…",
        "activo": "active",
        "error: %@": "error: %@",
        "(nuevo, sin guardar)": "(new, unsaved)",
        "Iniciar": "Start",
        "Por": "Via",
        "Sesión guardada": "Saved session",
        "Saltos": "Jump hosts",
        "bastion (opcional; varios, con comas)": "bastion (optional; several, comma-separated)",
        "Escucha en el servidor": "Listen on the server",
        "Escucha en este Mac": "Listen on this Mac",
        "Destino (desde este Mac)": "Destination (from this Mac)",
        "Destino (desde el servidor)": "Destination (from the server)",
        "Permitir conexiones de otros equipos (escuchar fuera de loopback)": "Allow connections from other machines (listen outside loopback)",
        "-L: lo que llega a la escucha de este Mac sale desde el servidor hacia el destino.": "-L: what reaches the listen address on this Mac goes out from the server to the destination.",
        "-R: lo que llega a la escucha del servidor viene a este Mac y sale hacia el destino.": "-R: what reaches the listen address on the server comes to this Mac and goes out to the destination.",
        "-D: proxy SOCKS en este Mac; las conexiones salen desde el servidor.": "-D: SOCKS proxy on this Mac; connections go out from the server.",
        "-L: lo que llega a la escucha de este equipo sale desde el servidor hacia el destino.": "-L: what reaches the listener on this computer leaves from the server to the destination.",
        "-R: lo que llega a la escucha del servidor viene a este equipo y sale hacia el destino.": "-R: what reaches the listener on the server comes to this computer and leaves to the destination.",
        "-D: proxy SOCKS en este equipo; las conexiones salen desde el servidor.": "-D: SOCKS proxy on this computer; connections leave from the server.",
        "Escucha en este equipo": "Listen on this computer",
        "Destino (desde este equipo)": "Destination (from this computer)",
        "Guarda las pestañas, su orden, la selección y la distribución. Al abrir un espacio, MultiExec queda apagado.":
            "Saves the tabs, their order, the selection and the layout. Opening a workspace leaves MultiExec off.",
        "Guarda los cambios y lo inicia": "Saves the changes and starts it",
        "Inicia el túnel": "Starts the tunnel",
        "ya hay un túnel con ese nombre": "there's already a tunnel with that name",
        "%@ ignorados: ": "%@ ignored: ",
        "túnel": "tunnel",
        "El túnel «%@» tiene cambios sin guardar": "The tunnel “%@” has unsaved changes",
        "✓ Guardado: los cambios valen al pararlo e iniciarlo de nuevo": "✓ Saved: the changes apply when you stop and start it again",
        "✓ Túnel «%@» guardado": "✓ Tunnel “%@” saved",
        "¿Borrar el túnel «%@»?": "Delete the tunnel “%@”?",
        "Está en marcha: se para. Queda una copia en tuneles.json.anterior.": "It's running: it will be stopped. A copy stays in tuneles.json.anterior.",
        "Queda una copia en tuneles.json.anterior.": "A copy stays in tuneles.json.anterior.",
        "✓ Borrado": "✓ Deleted",
        "Local (-L)": "Local (-L)",
        "Remoto (-R)": "Remote (-R)",
        "SOCKS (-D)": "SOCKS (-D)",
        "Túneles SSH…": "SSH Tunnels…",
        "Los espacios ocuparían más de 5 MB: quita alguno o algunas pestañas (no se ha guardado)": "The workspaces would take more than 5 MB: remove some of them or some tabs (nothing was saved)",
        "Aún no hay espacios: abre las pestañas que quieras, ponle un nombre y pulsa «Guardar disposición actual».": "No workspaces yet: open the tabs you want, give it a name and press “Save current layout”.",
        "No se ha podido copiar %@ antes de cambiar la app: no se cambia nada": "Couldn't back up %@ before replacing the app: nothing was changed",
        "Importar…": "Import…",
        "Exportar…": "Export…",
        "Añade los botones de un botones.txt (p. ej. el de un compañero); no se guardan hasta pulsar «Guardar»": "Adds the buttons from a botones.txt (e.g. a colleague’s); nothing is saved until you press “Save”",
        "Guarda estos botones en un .txt para pasárselos a otro (las contraseñas no van: sólo su nombre en el Llavero)": "Saves these buttons to a .txt to share them (passwords aren’t included: only their Keychain name)",
        "Elige el botones.txt que quieres importar": "Choose the botones.txt you want to import",
        "✗ %@ es demasiado grande para ser un botones.txt": "✗ %@ is too large to be a botones.txt",
        "✗ No se ha podido leer %@ (¿es un texto UTF-8?)": "✗ Couldn’t read %@ (is it UTF-8 text?)",
        "✗ %@ no tiene botones (formato «Grupo :: modo :: Nombre :: comando»)": "✗ %@ has no buttons (format “Group :: mode :: Name :: command”)",
        " · %@ líneas mal escritas se han saltado": " · %@ malformed lines were skipped",
        "Importar %@ botones de %@": "Import %@ buttons from %@",
        "«Añadir» los junta con los tuyos (los repetidos no se duplican); «Sustituir» deja sólo los importados.": "“Add” merges them with yours (duplicates are skipped); “Replace” keeps only the imported ones.",
        "Añadir": "Add",
        "✓ %@ botones importados: «Guardar» para quedártelos": "✓ %@ buttons imported: “Save” to keep them",
        "✓ %@ añadidos, %@ ya los tenías: «Guardar» para quedártelos": "✓ %@ added, %@ you already had: “Save” to keep them",
        "✓ %@ botones exportados a %@": "✓ %@ buttons exported to %@",
        "Renombrar la pestaña…": "Rename Tab…",
        "Nombre de la pestaña (se queda hasta que entres en otro equipo)": "Tab name (it stays until you log into another device)",
        "Volver al nombre del equipo": "Back to the device name",
        "Reabrir las %@ de la última vez, en %@ ventanas: ": "Reopen the %@ from last time, in %@ windows: ",
        "✗ Para la grabación de la macro antes de mover la pestaña": "✗ Stop recording the macro before moving the tab",
        "⏳ Hay una secuencia en marcha: Esc para cortarla antes de mover la pestaña": "⏳ A sequence is running: press Esc to stop it before moving the tab",
        "¿Cerrar esta ventana y sus %@ pestañas?": "Close this window and its %@ tabs?",
        "Se cortan sus conexiones; las de las otras ventanas siguen abiertas.": "Its connections are closed; those in the other windows stay open.",
        "Cerrar la ventana": "Close Window",
        "Nueva ventana": "New Window",
        "Cerrar ventana": "Close Window",
        "Mover la pestaña a una ventana nueva": "Move Tab to New Window",
        "Mover a una ventana nueva": "Move to New Window",
        "Mover a la ventana": "Move to Window",
        "portada": "start page",
        "Ventana %@: %@ (%@)": "Window %@: %@ (%@)",
        "✗ Esto ya se está editando aquí: guárdalo o ciérralo antes de abrirlo en otra ventana": "✗ This is already being edited here: save or close it before opening it in another window",
        "✗ Cierra antes lo que tienes abierto en esta ventana para mover la pestaña": "✗ Close what's open in this window before moving the tab",
        "✗ La otra ventana tiene algo abierto (pegado, Ajustes…): ciérralo antes de llevarle la pestaña": "✗ The other window has something open (paste, Settings…): close it before moving the tab there",
        "«%@» queda fuera de MultiExec en esta ventana: inclúyela con clic derecho si quieres": "“%@” stays out of MultiExec in this window: right-click to include it if you want",
        "¿Cerrar la ventana y salir de Terminal NetDeck?": "Close the window and quit Terminal NetDeck?",
        "¿Salir de Terminal NetDeck?": "Quit Terminal NetDeck?",
        "Se corta la conexión abierta; al volver a abrir la app podrás reabrir las pestañas.":
            "The open connection is closed; when you open the app again you can reopen the tabs.",
        "Se cortan las %@ conexiones abiertas; al volver a abrir la app podrás reabrir las pestañas.":
            "The %@ open connections are closed; when you open the app again you can reopen the tabs.",
        "Salir": "Quit",
        "Se cortan sus %@ conexiones; al volver a abrir la app podrás reabrir sus pestañas.": "Its %@ connections are closed; when you open the app again you can reopen its tabs.",
        "la contraseña está vacía": "the password is empty",
        "%@%@ está vacía: escríbela o pulsa Esc para cancelar%@\n%@ %@'s password: ":
            "%@%@ it's empty: type it or press Esc to cancel%@\n%@ %@'s password: ",
        "Contraseña para %@": "Password for %@",
        "🔑 Otra autenticación con «%@» sigue pendiente; escríbela a mano o, si ya terminó, restablécela en Ajustes → Contraseñas → «Restablecer pendiente»":
            "🔑 Another authentication using “%@” is still pending; type it manually or, if it has ended, reset it in Settings → Passwords → “Reset pending attempt”",
        "otra autenticación con «%@» sigue pendiente; escríbela a mano o, si ya terminó, restablécela en Ajustes → Contraseñas → «Restablecer pendiente»":
            "another authentication using “%@” is still pending; type it manually or, if it has ended, reset it in Settings → Passwords → “Reset pending attempt”",
        "Restablecer pendiente": "Reset pending attempt",
        "Úsalo sólo si el login pendiente ya terminó. No cambia la contraseña guardada.": "Only use this when the pending login has ended. It does not change the saved password.",
        "🔑 Ya se está escribiendo una contraseña en «%@»; espera a que conteste":
            "🔑 A password is already being typed in “%@”; wait for the reply",
        "✗ Botón «%@»: «%@» pide una contraseña; no escribo órdenes ahí (usa un botón de contraseña)":
            "✗ Button “%@”: “%@” is asking for a password; commands are not typed there (use a password button)",
        "✗ Botón «%@»: «%@» aún no ha entrado en el equipo":
            "✗ Button “%@”: “%@” has not logged in to the device yet",
        "✗ Botón «%@»: ninguna pestaña puede recibirlo ahora":
            "✗ Button “%@”: no tab can receive it right now",
        "✗ Botón «%@»: piden la contraseña de «%@», no la de «%@»":
            "✗ Button “%@”: the password requested is for “%@”, not “%@”",
        "🔑 «%@» no ha valido: escríbela tú":
            "🔑 “%@” did not work: type it yourself",
        "«%@» no ha valido: escríbela tú o elige otra en 🔑":
            "“%@” did not work: type it yourself or choose another one in 🔑",
        "«%@» no ha valido: escríbela tú":
            "“%@” did not work: type it yourself",
        "%@%@ la contraseña guardada «%@» no ha funcionado en %@: escríbela tú%@\n":
            "%@%@ the saved password “%@” did not work on %@: type it yourself%@\n",
        "\r\n\u{1b}[38;5;204m[NetDeck] La contraseña guardada «%@» no ha valido\u{1b}[0m":
            "\r\n\u{1b}[38;5;204m[NetDeck] The saved password “%@” did not work\u{1b}[0m",
        "No espera a otras pestañas. Si no vale, te la pide a ti (no se bloquea).":
            "It does not wait for other tabs. If it does not work, you are asked for it (it is not locked).",
        "Nueva…": "New…",
        "Guardar una contraseña nueva en el Llavero y usarla en este botón": "Save a new password in the Keychain and use it in this button",
        "•••• (no está en el Llavero)": "•••• (not in the Keychain)",
        "Aquí hay un texto que no es una contraseña del Llavero. Si es la contraseña, guárdala en el Llavero: así no queda escrita en botones.txt.":
            "This is text, not a Keychain password. If it is the password, save it in the Keychain so it is not left written in botones.txt.",
        "Guardarla en el Llavero…": "Save it in the Keychain…",
        "pulsa «Guardar» para quitarla de botones.txt (sus copias .anterior y .original la conservan)":
            "press “Save” to remove it from botones.txt (its .anterior and .original backups keep it)",
        "🔑 Botón «%@»: su contraseña no está en el Llavero; edítalo en Ajustes → Botones":
            "🔑 Button “%@”: its password is not in the Keychain; edit it in Settings → Buttons",
        "escrita en el botón": "written in the button",
        "Origen": "Source",
        "Del Llavero": "From the Keychain",
        "Escrita en el botón": "Written in the button",
        "Queda en botones.txt y en sus copias de seguridad (sólo tu usuario puede leerlas); no va al exportar.":
            "It stays in botones.txt and its backups (only your user can read them); it is left out when exporting.",
        "Dejarla escrita en el botón": "Keep it written in the button",
        "Escribe la contraseña de este botón + Intro, sólo si la línea pide «Password:» (si no, no hace nada).":
            "Types this button's password + Return, only if the line asks for “Password:” (otherwise it does nothing).",
        "🔑 Botón «%@»: no tiene contraseña; escríbela en Ajustes → Botones":
            "🔑 Button “%@”: it has no password; type it in Settings → Buttons",
        "botón «%@»": "button “%@”",
        "De usuario y equipo (%@)": "Per user and device (%@)",
        "Ofrecer guardar la que escribo yo": "Offer to save the ones I type",
        "Al conectar": "When connecting",
        "Sólo la del mismo usuario que piden. Si escribes tú la de una sesión y entra, te pregunta si la guardas (no la de un ssh que lanzas desde ella). Los códigos de un solo uso, siempre a mano.":
            "Only the one for the exact user asked. If you type a session's password yourself and it works, you are asked whether to save it (not for an ssh you start from inside it). One-time codes are always typed by hand.",
        "Para guardar, rellena el usuario y el equipo.": "To save, fill in the user and the device.",
        "Guarda aquí cada usuario con su contraseña y elígelo en los equipos que lo usen. Si la contraseña cambia, la cambias sólo aquí.":
            "Save each username with its password here and pick it on the devices that use it. When the password changes, you change it only here.",
        "Se pone sola en los equipos que pidan el usuario «%@».":
            "Typed automatically on devices that ask for the username “%@”.",
        "Para que se ponga sola, escribe su usuario en «Editar credencial…».":
            "To have it typed automatically, add its username in “Edit credential…”.",
        "Nombre (opcional)":
            "Name (optional)",
        "Si lo dejas vacío, se usa el usuario":
            "Leave it empty to use the username",
        "El usuario es el habitual: si la eliges en un equipo con otro usuario, vale también para él.":
            "This is the usual username: if you pick this password on a device with another user, it works for that user too.",
        "Entra con":
            "Logs in with",
        "La predeterminada: %@":
            "The default one: %@",
        "La escribo yo":
            "I type it myself",
        "Sólo se escribe cuando la pide el usuario de este equipo.":
            "Only typed when this device’s user is the one asked for.",
        "Para guardar, escribe el usuario.": "To save it, type the username.",
        "Para guardar, ponle un nombre.": "To save, give it a name.",
        "Para guardar, escribe la contraseña.": "To save, type the password.",
        "Para guardar, repite la contraseña en la segunda caja.": "To save, type the password again in the second box.",
        "Las dos contraseñas no coinciden.": "The two passwords do not match.",
        "Todavía no se usa: elígela al editar una sesión, o hazla la predeterminada.":
            "Not used yet: choose it when editing a session, or make it the default.",
        "Usar como predeterminada": "Use as default",
        "Aquí puedes tener órdenes a un clic (por ejemplo, «show interfaces»). Pulsa ✎ para crear una.":
            "Keep commands one click away here (for example, “show interfaces”). Press ✎ to add one.",
        "Macros: grabar lo que escribes para repetirlo":
            "Macros: record what you type and play it again",
        "Túneles: llegar a una web o servicio de dentro a través de un equipo":
            "Tunnels: reach an internal website or service through one of your devices",
        "Poner una contraseña guardada en esta pestaña":
            "Type a saved password into this tab",
        "Escribir en varias pestañas a la vez (MultiExec, ⇧⌘M). Clic derecho en un panel para dejarlo fuera":
            "Type in several tabs at once (MultiExec, ⇧⌘M). Right-click a pane to leave it out",
        "Guardar estas pestañas para abrirlas otro día":
            "Save these tabs to open them another day",
        "Ver y copiar archivos de este equipo (⇧⌘B)":
            "Browse and copy this device's files (⇧⌘B)",
        "Todavía no has guardado ninguna. Pulsa «Nueva…».":
            "You have not saved any yet. Press “New…”.",
        "Poner mi contraseña guardada al conectar":
            "Type my saved password when connecting",
        "Ponerla sola":
            "Type it for me",
        "Preguntarme antes (sale un botón)":
            "Ask me first (a button appears)",
        "No hacer nada":
            "Do nothing",
        "Contraseña para los equipos que no tengan una propia":
            "Password for devices without one of their own",
        "Ninguna (preguntarme)":
            "None (ask me)",
        "Sólo se usa cuando el equipo pide ese mismo usuario. Si has elegido otra en una sesión, manda la de la sesión.":
            "Only used when the device asks for that same user name. A password chosen in a session takes priority.",
        "Para varios equipos":
            "For several devices",
        "Sólo para un equipo":
            "For one device only",
        "Escríbela otra vez":
            "Type it again",
        "Una sesión es un equipo guardado: con un clic entras en él.":
            "A session is a saved device: one click and you are in.",
        "IP o nombre del equipo":
            "Device IP or host name",
        "Tu usuario en ese equipo (vacío: %@)":
            "Your user name on that device (empty: %@)",
        "Puerto (vacío: el normal)":
            "Port (empty: the usual one)",
        "¿Hay que pasar por otro equipo para llegar?":
            "Do you have to go through another device to get there?",
        "No, voy directo":
            "No, I connect directly",
        "Elige el equipo intermedio (bastión). Tiene que estar guardado como sesión. La app pasa por él sola.":
            "Pick the device in between (jump host). It has to be saved as a session. The app goes through it for you.",
        "Clave SSH (sólo si te han dado un archivo de clave)":
            "SSH key (only if you were given a key file)",
        "Equipo antiguo: márcalo si al conectar sale un error de «no matching…»":
            "Old device: tick this if connecting fails with a “no matching…” error",
        "Ocultar las opciones de más":
            "Hide the extra options",
        "Más opciones (no hace falta tocarlas)":
            "More options (you do not need them)",
        "La propia de este equipo":
            "This device's own",
        "Ninguna del grupo":
            "Not the group's",
        "CONTRASEÑA DE ESTE EQUIPO":
            "PASSWORD FOR THIS DEVICE",
        "La app nunca pone la contraseña de un usuario distinto del que te piden.":
            "The app never types the password of a user other than the one being asked for.",
        "Cómo funciona":
            "How it works",
        "Tres cosas, y ya está":
            "Three things and you are set",
        "Las contraseñas se guardan cifradas en este Mac, en el Llavero, no en un archivo de la app.":
            "Passwords are stored encrypted on this Mac, in the Keychain, not in a file of the app.",
        "Esta app sirve para entrar en tus equipos de red y servidores. Los guardas una vez y después entras con un clic, sin escribir la IP ni el usuario.":
            "This app logs you in to your network devices and servers. Save each one once, then connect with one click, without typing the IP or user name.",
        "Ahora eliges cómo se ve y cómo se guardan las contraseñas. Si no sabes qué poner, pulsa «Siguiente»: lo que viene marcado funciona.":
            "Next you choose how it looks and how passwords are kept. If in doubt, press “Next”: the preselected choices work.",
        "1. Añade un equipo":
            "1. Add a device",
        "Pulsa «+» y escribe su IP y tu usuario.":
            "Press “+” and type its IP and your user name.",
        "2. Conecta":
            "2. Connect",
        "Haz clic en su nombre, a la izquierda.":
            "Click its name, on the left.",
        "3. Guarda la contraseña":
            "3. Save the password",
        "La primera vez la escribes; si la guardas, la app la pone por ti.":
            "You type it the first time; if you save it, the app types it for you.",
        "Cuando ya estás en un equipo y saltas a otro escribiendo «ssh» o «telnet»":
            "When you are on a device and jump to another by typing “ssh” or “telnet”",
        "ponerla sola":
            "type it for me",
        "preguntarme antes":
            "ask me first",
        "no hacer nada":
            "do nothing",
        "Tu primer equipo":
            "Your first device",
        "Las contraseñas se guardan cifradas en este ordenador, en el Administrador de credenciales de Windows, no en un archivo de la app.":
            "Passwords are stored encrypted on this computer, in Windows Credential Manager, not in a file of the app.",
        "Añade tu primer equipo":
            "Add your first device",
        "Sólo hacen falta un nombre y la IP. Si no tienes uno a mano, pulsa «Omitir».":
            "You only need a name and the IP. If you do not have one at hand, press “Skip”.",
        "Nombre para reconocerlo (por ejemplo, core-01)":
            "A name to recognise it (for example, core-01)",
        "IP o nombre del equipo (192.0.2.10)":
            "Device IP or host name (192.0.2.10)",
        "Puerto (vacío: el 22, el normal)":
            "Port (empty: 22, the usual one)",
        "Ya está. Tu equipo está a la izquierda: haz clic en él para entrar. Todo esto se cambia en Ajustes.":
            "Done. Your device is on the left: click it to connect. You can change all of this in Settings.",
        "La del grupo o la propia de este equipo":
            "The group's or this device's own",
        "Escribir en varias pestañas a la vez (MultiExec, Ctrl+Mayús+M). Clic derecho en un panel para dejarlo fuera":
            "Type in several tabs at once (MultiExec, Ctrl+Shift+M). Right-click a pane to leave it out",
        "Ver y copiar archivos de este equipo":
            "Browse and copy this device's files",
        "Contraseñas guardadas":
            "Saved passwords",
        "Se usará en los equipos que pidan el usuario «%@» y no tengan contraseña propia.":
            "It will be used on devices that ask for the user “%@” and have no password of their own.",
        "Cambiar…": "Change…",
        "Cambiar el nombre o la contraseña": "Change the name or the password",
        "botones: %@%@": "buttons: %@%@",
        "Se usa en: ": "Used in: ",
        "La del grupo: %@": "The group's: %@",
        "Guardar una contraseña nueva en el Llavero y usarla en esta sesión":
            "Save a new password in the Keychain and use it in this session",
        "Para todo el grupo «%@»": "For the whole group “%@”",
        "¿Guardar en el Llavero la contraseña que has escrito?": "Save the password you typed in the Keychain?",
        "La de «%@». La próxima vez se escribe sola. Puedes desactivar esta pregunta en Ajustes → Contraseñas.":
            "The one for “%@”. Next time it is typed for you. You can turn this question off in Settings → Passwords.",
        "Guardar…": "Save…",
        "Ahora no": "Not now",
        "asignada a la sesión «%@»": "assigned to the session “%@”",
        "Guardar una contraseña nueva en el Llavero y usarla en esta lista":
            "Save a new password in the Keychain and use it in this list",
        "no se ha podido leer el Llavero (¿bloqueado?): escríbela tú":
            "couldn't read the Keychain (locked?): type it yourself",
        "🔑 No se ha podido leer el Llavero (¿bloqueado?): escribe tú la contraseña en %@ o elígela en 🔑":
            "🔑 Couldn't read the Keychain (locked?): type the password in %@ yourself or pick it in 🔑",
        " (sustituye la guardada)": " (replaces the saved one)",
        "%@%@ no guardada: el Llavero no la ha aceptado%@\n": "%@%@ not saved: the Keychain didn't accept it%@\n",
        "%@ no guardada\n": "%@ not saved\n",
        "✗ Cierra la ventana abierta antes de guardar la contraseña": "✗ Close the open window before saving the password",
        "no se ha podido guardar la contraseña": "couldn't save the password",
        "el nombre de la cuenta es demasiado largo": "the account name is too long",
        "la contraseña es demasiado larga (más de %@ bytes)": "the password is too long (more than %@ bytes)",
        "🔑 Guardada en el Llavero: «%@»": "🔑 Saved in the Keychain: “%@”",
        "🔑 No se ha podido guardar en el Llavero «%@»": "🔑 Couldn't save “%@” in the Keychain",
        // accesibilidad (VoiceOver)
        "conectada": "connected",
        "pide contraseña": "asking for a password",
        "sin conexión": "not connected",
        "cerrada": "closed",
        "con salida nueva": "with new output",
        "en la vista dividida": "in the split view",
        "Pantalla dividida": "Split screen",
        "%@ paneles": "%@ panes",
        "Escribir una contraseña": "Type a password",
        "Macros": "Macros",
        "no se ha podido leer el Administrador de credenciales: escríbela tú": "Couldn't read Credential Manager: type the password yourself",
        "¿Guardar la %@contraseña de %@ en el Administrador de credenciales?": "Save the %@password for %@ in Credential Manager?",
        "%@%@ no guardada: el Administrador de credenciales no la ha aceptado%@\n": "%@%@ not saved: Credential Manager didn't accept it%@\n",
        "desplegado": "expanded",
        "plegado": "collapsed",
        "desplegado, %@ sesiones": "expanded, %@ sessions",
        "plegado, %@ sesiones": "collapsed, %@ sessions",
        "favorita": "favorite",
        // 1.0.0 · temas
        "Neon Glass": "Neon Glass",
        "Ciencia ficción": "Science fiction",
        "Ordenadores clásicos": "Classic computers",
        "Videojuegos retro": "Retro games",
        "Naturaleza": "Nature",
        "Centro de datos": "Data centre",
        // 1.0.0 · colores
        "El nombre no vale: no puede estar vacío, empezar por «-» ni llevar «#»":
            "That name won’t do: it can’t be empty, start with “-” or contain “#”",
        "Ya hay un tema «%@»: elige otro nombre": "There’s already a theme “%@”: choose another name",
        "✓ Tema «%@» guardado en %@": "✓ Theme “%@” saved in %@",
        "✓ Tema exportado a %@": "✓ Theme exported to %@",
        "Acento": "Accent",
        "Acento 2": "Accent 2",
        "Pestaña activa": "Active tab",
        "Selección": "Selection",
        "Cursor": "Cursor",
        "Colores ANSI del terminal": "Terminal ANSI colors",
        "Algunos colores se leen mal sobre el fondo (⚠). Puedes dejarlos así.":
            "Some colors are hard to read on the background (⚠). You can leave them as they are.",
        "Restablecer todo": "Reset all",
        "Guardar como tema nuevo…": "Save as New Theme…",
        "Exportar .tema…": "Export .tema…",
        "Sólo cambian este tema y no tocan su archivo .tema: los demás temas siguen igual.":
            "They only change this theme and leave its .tema file untouched: the other themes stay the same.",
        "Personalizar colores (tema «%@»)": "Customize colors (theme “%@”)",
        "Personalizar colores…": "Customize Colors…",
        "personalizado": "customized",
        "Elegir el color de «%@»": "Choose the color for “%@”",
        "ANSI %@ (%@): %@": "ANSI %@ (%@): %@",
        "Se lee mal: contraste %@:1 (mínimo %@:1)": "Hard to read: contrast %@:1 (minimum %@:1)",
        "Opacidad del fondo": "Background opacity",
        "Volver a la del tema": "Back to the theme’s",
        "(con «Reducir transparencia» del Mac va opaco)": "(with the Mac’s “Reduce transparency” it is opaque)",
        "¿Volver a los colores del tema «%@»?": "Go back to the colors of the theme “%@”?",
        "Se quitan todos sus colores a medida.": "All its custom colors are removed.",
        "Guardar como tema nuevo": "Save as new theme",
        "Con los colores de ahora. Se guarda en %@.": "With the current colors. It is saved in %@.",
        "Nombre del tema": "Theme name",
        "%@ a medida": "Custom %@",
        // 1.0.0 · filtros
        "CRT": "CRT",
        "LCD": "LCD",
        "Fósforo": "Phosphor",
        "Holograma": "Hologram",
        "Filtro de pantalla": "Screen Filter",
        "Filtro": "Filter",
        "Intensidad": "Intensity",
        "%@ %%": "%@%%",
        "Filtro encima del terminal": "Filter over the Terminal",
        "Filtro encima del terminal (⌥⌘F)": "Filter over the terminal (⌥⌘F)",
        "Automático (el del tema)": "Automatic (the Theme’s)",
        "Automático: el del tema (%@)": "Automatic: the theme’s (%@)",
        "Filtro de pantalla apagado": "Screen filter off",
        "Ahora apagado por Accesibilidad del Mac": "Off for now: macOS Accessibility settings",
        "Filtro de pantalla apagado: el Mac pide menos efectos (Accesibilidad → Pantalla)":
            "Screen filter off: the Mac asks for fewer effects (Accessibility → Display)",
        "Filtro de pantalla: este tema no lleva ninguno (elige uno en Ver → Filtro de pantalla)":
            "Screen filter: this theme has none (pick one in View → Screen Filter)",
        "Filtro de pantalla: %@": "Screen filter: %@",
        "Ahora apagado: el Mac tiene activado «Reducir movimiento», «Reducir transparencia» o «Aumentar contraste» (Ajustes del Sistema → Accesibilidad → Pantalla).":
            "Off right now: the Mac has “Reduce motion”, “Reduce transparency” or “Increase contrast” turned on (System Settings → Accessibility → Display).",
        "Líneas de barrido, rejilla de píxeles o resplandor encima del texto, como en una pantalla antigua. «Automático» usa el del tema. Es un dibujo fijo: no gasta mientras sale texto y no toca el ratón ni la selección.":
            "Scan lines, a pixel grid or a glow over the text, like an old screen. “Automatic” uses the theme’s. It’s a fixed drawing: it costs nothing while text comes in and doesn’t touch the mouse or the selection.",
        // 1.0.0 · fuentes
        "Automático: el del tema (%@ pt)": "Automatic: the theme’s (%@ pt)",
        "Interlineado": "Line spacing",
        "Activar resaltado": "Enable highlighting",
        "Editar": "Edit",
        "Devolver pestaña": "Return tab",
        "Mover pestaña a otra ventana": "Move tab to another window",
        "Escribe un comando válido de una línea": "Enter a valid single-line command",
        "Botón «%@» guardado": "Button “%@” saved",
        "El archivo de botones cambió. Vuelve a abrir el panel.": "The button file changed. Reopen the panel.",
        "Completa el grupo, el nombre y la orden en una sola línea": "Enter a group, a name and a command on one line",
        "Revisar": "Review",
        "Usar botón": "Use button",
        "Orden o nombre de sesión": "Command or session name",
        "Botones de órdenes": "Command buttons",
        "Para la grabación antes de enviar órdenes en esa pestaña": "Stop recording before sending commands in that tab",
        "Espera al prompt de la sesión antes de grabar": "Wait for the session prompt before recording",
        "Pasos avanzados conservados": "Advanced steps are preserved",
        "FTP requiere una conexión directa": "FTP requires a direct connection",
        "El archivo remoto cambió. Tu copia se conserva en %@.": "The remote file changed. Your copy is kept at %@.",
        "El texto supera el límite de edición o contiene caracteres NUL": "The text exceeds the editing limit or contains NUL characters",
        "Guardar compara la versión del servidor antes de subir.": "Save checks the server version before uploading.",
        "Editar «%@»": "Edit “%@”",
        "El archivo no es texto UTF-8": "The file is not UTF-8 text",
        "Abriendo «%@»…": "Opening “%@”…",
        "Editar archivo remoto": "Edit remote file",
        "El servidor no permite subir sin riesgo de sobrescribir": "The server cannot upload without overwrite risk",
        "Escribe una carpeta absoluta distinta de la de origen": "Enter an absolute folder different from the source",
        "Carpeta de destino para «%@»": "Destination folder for “%@”",
        "Espera al prompt de la sesión antes de enviar órdenes": "Wait for the session prompt before sending commands",
        "Ya hay un envío en curso": "Commands are already being sent",
        "El texto supera el límite de pegado de 100 KB": "The text exceeds the 100 KB paste limit",
        "El texto contiene órdenes peligrosas. Revísalas antes de continuar.": "The text contains dangerous commands. Review them before continuing.",
        "Enviar órdenes peligrosas": "Send dangerous commands",
        "Detener envío": "Stop sending",
        "Pestañas restauradas: %@ de %@": "Restored %@ of %@ tabs",
        "No se ha podido abrir ninguna pestaña del espacio": "No workspace tabs could be opened",
        "Espacio «%@» guardado": "Workspace “%@” saved",
        "Mostrando %@ de %@ coincidencias": "Showing %@ of %@ matches",
        "Buscar en «%@»": "Search “%@”",
        "Texto que buscar": "Search text",
        "Guardar pestañas actuales": "Save current tabs",
        "Espacios": "Workspaces",
        "Abre otra pestaña para dividir la pantalla": "Open another tab to split the view",
        "Cerrar división": "Close split view",
        "Orientación de la vista dividida": "Split view orientation",
        "Arriba y abajo": "Top and bottom",
        "Lado a lado": "Side by side",
        "Trazo fino (sin suavizado de la letra; se nota en pantallas Retina)":
            "Thin strokes (no font smoothing; noticeable on Retina displays)",
        "«%@» no está instalada: se usa %@": "“%@” isn’t installed: using %@",
        "la monoespaciada del sistema": "the system monospaced font",
        "interlineado «%@»": "line spacing “%@”",
        "Letra más grande": "Bigger Text",
        "Letra más pequeña": "Smaller Text",
        "Tamaño de letra normal": "Default Text Size",
        "Letra de la pestaña: %@ pt (la de siempre)": "Tab text: %@ pt (the usual size)",
        "Letra de la pestaña: %@ pt · ⌘0, la de siempre": "Tab text: %@ pt · ⌘0 for the usual size",
        "instalada": "installed",
        "%@ (se instalará)": "%@ (will be installed)",
        "Editar sesión": "Edit session",
        "El nombre es obligatorio": "The name is required",
        "No se puede leer el archivo de sesiones: %@": "Can’t read the sessions file: %@",
        "No se puede guardar: %@": "Can’t save: %@",
        "Sesión «%@» guardada": "Session “%@” saved",
        "Ajustes guardados": "Settings saved",
        "Fuente del terminal": "Terminal font",
        "Tamaño de fuente": "Font size",
        "Sistema (Mica)": "System (Mica)",
        "No hay ningún terminal abierto": "No terminal is open",
        "El portapapeles no tiene texto": "The clipboard has no text",
        "Pegar varias líneas": "Paste multiple lines",
        "Se van a pegar %@ líneas (%@ caracteres). Revísalas antes de enviarlas.": "%@ lines (%@ characters) will be pasted. Review them before sending.",
        "Se ven los primeros 2000 caracteres; se pega todo.": "The first 2000 characters are shown; everything is pasted.",
        "El comando se envía a todas las pestañas SSH y Telnet abiertas.": "The command is sent to every open SSH and Telnet tab.",
        "Escribe un comando": "Enter a command",
        "No hay pestañas SSH o Telnet abiertas": "No SSH or Telnet tabs are open",
        "Comando enviado a %@ pestañas": "Command sent to %@ tabs",
        "Subir archivo": "Upload file",
        "Explorador SFTP": "SFTP explorer",
        "Conectando…": "Connecting…",
        "Leyendo…": "Reading…",
        "No se puede leer la carpeta: %@": "Can’t read the folder: %@",
        "Nombre no válido: «%@»": "Invalid name: “%@”",
        "Subido «%@»": "Uploaded “%@”",
        "Abrir explorador SFTP": "Open SFTP browser",
        "FTP no disponible aún en la versión de Windows": "FTP isn’t available yet in the Windows version",
        "Túneles SSH": "SSH tunnels",
        "Túneles": "Tunnels",
        "Nuevo túnel": "New tunnel",
        "Editar túnel": "Edit tunnel",
        "Equipo (usuario@equipo:puerto, si no hay sesión)": "Host (user@host:port, if there is no session)",
        "Remoto": "Remote",
        "Puerto de escucha": "Listening port",
        "Destino (equipo)": "Target (host)",
        "Puerto de destino": "Target port",
        "Escuchar fuera de este equipo": "Listen outside this computer",
        "Detener": "Stop",
        "Parado": "Stopped",
        "Iniciando…": "Starting…",
        "Activo": "Active",
        "Error: %@": "Error: %@",
        "No hay túneles": "No tunnels",
        "Los puertos tienen que ser números": "Ports must be numbers",
        "Túnel": "Tunnel",
        "Túnel «%@» guardado": "Tunnel “%@” saved",
        "No se pueden guardar los túneles: %@": "Can’t save the tunnels: %@",
        "No se puede iniciar el túnel «%@»: %@": "Can’t start tunnel “%@”: %@",
        "Bienvenido a Terminal NetDeck": "Welcome to Terminal NetDeck",
        "Crear sesión": "Create session",
        "¡Todo listo!": "All set!",
        "¡Todo listo! Haz clic en tu sesión para conectar.": "All set! Click your session to connect.",
        "Escribe al menos un nombre y un equipo": "Enter at least a name and a host",
        "el sha256 de la release no coincide con el de su archivo .sha256": "the release’s sha256 doesn’t match its .sha256 file",
        "la release no publica el sha256 del instalador: no se ofrece": "the release doesn’t publish the installer’s sha256: not offered",
        "el enlace de descarga no es de github.com/%@": "the download link isn’t from github.com/%@",
        "el sha256 del instalador no es el publicado": "the installer’s sha256 isn’t the published one",
        "no se ha podido bloquear el instalador descargado": "the downloaded installer couldn’t be locked",
        "el instalador no está firmado": "the installer isn’t signed",
        "la firma del instalador no es válida (error %@)": "the installer’s signature isn’t valid (error %@)",
        "la descarga no ha terminado bien": "the download didn’t finish properly",
        "Buscar actualizaciones": "Check for updates",
        "Buscando actualizaciones…": "Checking for updates…",
        "Estás al día (versión %@)": "You’re up to date (version %@)",
        "Terminal NetDeck no ha podido iniciar Windows App Runtime 1.5: %@": "Terminal NetDeck couldn’t start Windows App Runtime 1.5: %@",
        "Terminal NetDeck no ha podido cargar el Windows App Runtime que lleva dentro (código %@).": "Terminal NetDeck couldn’t load its bundled Windows App Runtime (code %@).",
        "Queda una copia en botones.txt.anterior.": "A copy is kept in botones.txt.anterior.",
        "%@ iguales a otro": "%@ identical to another",
        "%@ con el mismo nombre que otro": "%@ with the same name as another",
        "Botones repetidos en su categoría: %@ — %@": "Repeated buttons in their category: %@ — %@",
        "Repite a otro botón de su categoría": "Repeats another button in its category",
        "Quitar los repetidos": "Remove repeats",
        "%@ quitados · pulsa «Guardar»": "%@ removed · press «Save»",
        "Quita los botones iguales a otro de su categoría (mismo nombre, modo y orden). Los que sólo se llaman igual se quedan.": "Removes buttons identical to another in their category (same name, mode and command). Ones that only share the name stay.",
        "%@ botones repetidos quitados": "%@ repeated buttons removed",
        "Ya hay un botón igual en «%@»: «%@»": "There's already an identical button in «%@»: «%@»",
        "Ojo: ya hay otro «%@» en «%@»": "Note: there's already another «%@» in «%@»",
        "No se puede comprobar: %@": "Can’t check: %@",
        "Actualización disponible: %@": "Update available: %@",
        "Se descargará de github.com, se comprobarán el sha256 y la firma y Windows pedirá permisos de administrador. No se instala nada sin tu clic.": "It will be downloaded from github.com, its sha256 and signature will be checked, and Windows will ask for administrator permission. Nothing is installed without your click.",
        "Sin notas de la versión": "No release notes",
        "Descargar e instalar": "Download and install",
        "Descargando la actualización…": "Downloading the update…",
        "Instalador lanzado: cierra Terminal NetDeck para completar la actualización": "Installer launched: close Terminal NetDeck to complete the update",
        "No se ha podido lanzar el instalador": "Couldn’t launch the installer",
        "No se puede actualizar: %@": "Can’t update: %@",
        "Nuevo nombre de «%@»": "New name for “%@”",
        "Nombre de la carpeta nueva": "New folder name",
        "Sólo se borran carpetas vacías.": "Only empty folders can be deleted.",
        "Se borrará todo su contenido.": "All its contents will be deleted.",
        "Elegir archivo para subir": "Choose file to upload",
        "Es el mismo nombre": "That’s the same name",
        "Trabajando…": "Working…",
        "No se puede renombrar «%@»": "Can’t rename “%@”",
        "No se puede crear la carpeta «%@»": "Can’t create folder “%@”",
        "No se puede borrar «%@»": "Can’t delete “%@”",
        "Ya existe «%@» en esta carpeta": "“%@” already exists in this folder",
        "«%@» renombrado a «%@»": "“%@” renamed to “%@”",
        "Carpeta «%@» creada": "Folder “%@” created",
        "«%@» borrado": "“%@” deleted",
        "Colores del terminal": "Terminal colours",
        "(Predeterminado)": "(Default)",
        "Contraseña (Llavero)": "Password (Keychain)",
        "Contraseña (literal)": "Literal password",
        "Atajo (F5, S-F5, M-F5, C-F5)": "Shortcut (F5, S-F5, M-F5, C-F5)",
        "Contraseña del botón": "Button password",
        "Espera a que la sesión pida «Password:»": "Wait for the session to ask for \u{201C}Password:\u{201D}",
        "Contraseña enviada": "Password sent",
        "El botón login necesita «usuario / nombre-de-la-contraseña»": "The login button requires \u{201C}user / password-name\u{201D}",
        "Login «%@»": "Login \u{201C}%@\u{201D}",
        "✗ sin prompt de usuario en 30s": "✗ no user prompt in 30 s",
        "✗ sin prompt de contraseña en 30s": "✗ no password prompt in 30 s",
        "✓ login completado": "✓ login completed",
        "Gestionar contrase\u{00F1}as\u{2026}": "Manage passwords\u{2026}",
        "Nombre de la credencial": "Credential name",
        "Guardar credencial": "Save credential",
        "Borrar credencial": "Delete credential",
        "Recargar lista": "Reload list",
        "Usada por %d bot\u{00F3}n(es)": "Used by %d button(s)",
        "\u{00BF}Borrar \u{00AB}%@\u{00BB} del Llavero de Windows?": "Delete \u{201C}%@\u{201D} from the Windows Credential Store?",
        "Credencial guardada": "Credential saved",
        "Credencial borrada": "Credential deleted",
        "Sin botones que la usen": "Not used by any button",
        "El nombre no puede estar vac\u{00ED}o": "Name cannot be empty",
        "Buscar sesi\u{00F3}n\u{2026}": "Search session\u{2026}",
        "A\u{00F1}adir a favoritas": "Add to favorites",
        "Quitar de favoritas": "Remove from favorites",
        "Borrar sesi\u{00F3}n": "Delete session",
        "Recargar sesiones": "Reload sessions",
        "Sesiones recargadas": "Sessions reloaded",
        "Esta acci\u{00F3}n no se puede deshacer.": "This action cannot be undone.",
        "Sesi\u{00F3}n \u{00AB}%@\u{00BB} borrada": "Session \u{201C}%@\u{201D} deleted",
        "No se puede borrar: %@": "Cannot delete: %@",
        "Conexi\u{00F3}n r\u{00E1}pida": "Quick connect",
        "Buscar en la salida de la pestaña (⌘F) o en todos los registros (⇧⌘F)":
            "Find in the tab’s output (⌘F) or in all logs (⇧⌘F)",
        "Importadas %@ sesiones": "Imported %@ sessions",
        "Equipo / host": "Host / address",
        "Salto SSH (opcional)": "SSH jump (optional)",
        "Escribe el equipo o direcci\u{00F3}n IP": "Enter the host or IP address",
        "Edici\u{00F3}n de ficheros remotos": "Remote file editing",
        "Nombre de sesi\u{00F3}n": "Session name",
        "Ruta remota": "Remote path",
        "Escribe el nombre de la sesi\u{00F3}n": "Enter the session name",
        "Escribe la ruta remota": "Enter the remote path",
        "Abrir para editar": "Open for editing",
        "Ediciones activas:": "Active edits:",
        "Listo \u{2014} vigilando cambios": "Ready \u{2014} watching for changes",
        "Sincronizado": "Synced",
        "Error al subir: %@": "Upload error: %@",
        "Importar sesiones": "Import sessions",
        "Ruta del fichero o carpeta": "File or folder path",
        "Pega aqu\u{00ED} la ruta completa al fichero": "Paste the full path to the file",
        "Leer fichero": "Read file",
        "Escribe la ruta del fichero": "Enter the file path",
        "Fichero no encontrado": "File not found",
        "Formato: %@ \u{00B7} %@ sesiones": "Format: %@ \u{00B7} %@ sessions",
        " \u{00B7} %@ omitidas (ya existen o no v\u{00E1}lidas)": " \u{00B7} %@ skipped (already exist or invalid)",
        "Importar %@ sesiones": "Import %@ sessions",
        "\u{2026} y %@ m\u{00E1}s": "\u{2026} and %@ more",
        "SecureCRT (.ini), MobaXterm (.ini/.mxtsessions), PuTTY (.reg), electerm (.json) o CSV (.csv).": "SecureCRT (.ini), MobaXterm (.ini/.mxtsessions), PuTTY (.reg), electerm (.json) or CSV (.csv).",
        "Transporte": "Transport",
        "Credencial": "Credential",
        "(copia)": "(copy)",
        "Descargando\u{2026}": "Downloading\u{2026}",
        "Subiendo\u{2026}": "Uploading\u{2026}",
        "Buscar en el terminal": "Search the terminal",
        "Cerrar (Esc)": "Close (Esc)",
        "Autom\u{00E1}tico: el del tema": "Automatic: the theme's",
        "Cerrar pesta\u{00F1}a (Ctrl+W)": "Close tab (Ctrl+W)",
        "Colorea la salida de los equipos (interfaces, estados, IP, errores) con reglas.": "Colours device output (interfaces, states, IPs, errors) with rules.",
        "Duplicar pesta\u{00F1}a": "Duplicate tab",
        "Editar los botones\u{2026}": "Edit buttons\u{2026}",
        "Editar reglas de resaltado\u{2026}": "Edit highlight rules\u{2026}",
        "El idioma se aplica del todo al volver a abrir la app.": "The language fully applies when you reopen the app.",
        "La barra de botones de \u{00F3}rdenes bajo las pesta\u{00F1}as (botones.txt).": "The command button bar below the tabs (botones.txt).",
        "La letra del terminal. Los cambios se ven al momento.": "The terminal font. Changes show at once.",
        "Las credenciales se guardan en el Administrador de credenciales de Windows, nunca en texto claro.": "Credentials are kept in Windows Credential Manager, never in plain text.",
        "Mostrar la barra de botones": "Show the button bar",
        "Muestra": "Sample",
        "Nueva sesi\u{00F3}n en este grupo": "New session in this group",
        "Pulsa un tema y se aplica al momento a toda la app: barras, pesta\u{00F1}as, barra lateral y terminal.": "Click a theme and it applies at once to the whole app: bars, tabs, sidebar and terminal.",
        "Reconectar (Ctrl+May\u{00FA}s+R)": "Reconnect (Ctrl+Shift+R)",
        "Renombrar la pesta\u{00F1}a": "Rename the tab",
        "Vac\u{00ED}o: vuelve a su nombre.": "Empty: back to its own name.",
        "Tama\u{00F1}o: %@ pt": "Size: %@ pt",
        "Abrir todas (%@)": "Open all (%@)",
        "Letra: %@ pt": "Font: %@ pt",
        "%@ %": "%@ %",
        "(demo: s\u{00F3}lo en memoria)": "(demo: in memory only)",
        "Archivo: %@": "File: %@",
        "Como en PuTTY o SecureCRT. El clic derecho pega igual que Ctrl+May\u{00FA}s+V.": "Like PuTTY or SecureCRT. Right-click pastes just like Ctrl+Shift+V.",
        "Con Ctrl+May\u{00FA}s+V, \u{00AB}Pegar\u{00BB} o el clic derecho, sale una ventana con el texto si pasa de ese n\u{00FA}mero de l\u{00ED}neas o lleva \u{00F3}rdenes peligrosas (reload, clear ip bgp\u{2026}). S\u{00F3}lo pregunta: al aceptar se pega entero y de golpe. Apagado, nunca sale, ni con \u{00F3}rdenes peligrosas.": "With Ctrl+Shift+V, \u{201C}Paste\u{201D} or right-click, a window shows the text if it has more than that many lines or contains dangerous commands (reload, clear ip bgp\u{2026}). It only asks: on accepting, it is pasted whole and at once. Off, it never shows, not even with dangerous commands.",
        "Con \u{00AB}Por grupos\u{00BB}, un desplegable elige el grupo y s\u{00F3}lo salen sus botones; si no, todos seguidos.": "With \u{201C}By groups\u{201D}, a drop-down picks the group and only its buttons show; otherwise, all of them in a row.",
        "Editar las reglas\u{2026}": "Edit the rules\u{2026}",
        "Enviar el idioma de Windows a los servidores (LANG, LC_*)": "Send the Windows language to servers (LANG, LC_*)",
        "La terminal local tambi\u{00E9}n se abre con Ctrl+N o con el bot\u{00F3}n de terminal de la barra.": "The local terminal also opens with Ctrl+N or the terminal button in the bar.",
        "Las del Administrador de credenciales": "Those in Credential Manager",
        "L\u{00ED}neas de barrido, rejilla de p\u{00ED}xeles o resplandor encima del texto, como en una pantalla antigua. \u{00AB}Autom\u{00E1}tico\u{00BB} usa el del tema.": "Scan lines, pixel grid or glow over the text, like an old screen. \u{201C}Automatic\u{201D} uses the theme's.",
        "No existe la sesi\u{00F3}n \u{00AB}%@\u{00BB}": "The session \u{201C}%@\u{201D} does not exist",
        "Orientaci\u{00F3}n": "Orientation",
        "Pasa el rat\u{00F3}n por un tema para verlo arriba; p\u{00FA}lsalo y se aplica al momento a toda la app.": "Hover over a theme to see it above; click it and it applies at once to the whole app.",
        "Reglas de resaltado recargadas": "Highlight rules reloaded",
        "Se guardan s\u{00F3}lo en el Administrador de credenciales de Windows. El\u{00ED}gelas por su nombre en sesiones, grupos, botones y listas.": "Stored only in Windows Credential Manager. Choose them by name in sessions, groups, buttons and lists.",
        "Vista dividida": "Split view",
        "botones.txt: grupo, modo, nombre, tecla y orden de cada bot\u{00F3}n": "botones.txt: group, mode, name, key and command of each button",
        "ssh_config: %@": "ssh_config: %@",
        "Contraseñas y Llavero": "Passwords and keychain",
        "Este equipo": "This PC",
        "MultiExec: lo que escribes va a la vez a varias pesta\u{00F1}as": "MultiExec: what you type goes to several tabs at once",
        "Pegado seguro: revisa l\u{00ED}neas peligrosas antes de enviarlas": "Safe paste: review dangerous lines before sending them",
        "Recargar las sesiones": "Reload sessions",
        "Sesi\u{00F3}n abierta": "Session open",
        "Sin botones de \u{00F3}rdenes: cr\u{00E9}alos con el l\u{00E1}piz": "No command buttons: create them with the pencil",
        "T\u{00FA}neles SSH: locales, remotos y SOCKS": "SSH tunnels: local, remote and SOCKS",
        "Elegir archivo…": "Choose file…",
        "Archivos de sesión": "Session files",
        "No se puede abrir el selector de archivos (Windows: %@)": "Could not open the file picker (Windows: %@)",
        "Ctrl+Mayús+L": "Ctrl+Shift+L",
        "Ctrl+Mayús+M": "Ctrl+Shift+M",
        "Ctrl+Mayús+T": "Ctrl+Shift+T",
        "Mostrar en el Explorador": "Show in File Explorer",
        "Seguir a Windows (claro / oscuro)": "Follow Windows (light / dark)",
        "Temas (.tema)": "Themes (.tema)",
        "Temas (.tema, .json de NyaTerm)": "Themes (.tema, NyaTerm .json)",
        "SecureCRT (la carpeta Sessions o un .ini), MobaXterm (.mxtsessions/.mobaconf), PuTTY (.reg), electerm (.json), ":
            "SecureCRT (the Sessions folder or an .ini), MobaXterm (.mxtsessions/.mobaconf), PuTTY (.reg), electerm (.json), ",
        "Exporta las sesiones de MobaXterm como .mxtsessions o elige una copia .mobaconf que incluya sesiones.":
            "Export your MobaXterm sessions as .mxtsessions or choose a .mobaconf backup that includes sessions.",
        "Alt": "Alt",
        "Todos los archivos": "All files",
        "Heredar": "Inherit",
        "Sólo la del mismo usuario que piden. Los códigos de un solo uso, siempre a mano.": "Use only the password for the requested user. One-time codes are always entered manually.",
        "Explorador SFTP al lado (Ctrl+Mayús+B)": "SFTP side panel (Ctrl+Shift+B)",
        "Archivos de texto y CSV": "Text and CSV files",
        "Ctrl+Mayús+K": "Ctrl+Shift+K",
        "Ctrl+Mayús+F": "Ctrl+Shift+F",
        "Ctrl+Mayús+N": "Ctrl+Shift+N",
        "Ctrl+Mayús+C": "Ctrl+Shift+C",
        "Ctrl+Mayús+V": "Ctrl+Shift+V",
        "Ctrl+Alt+Mayús+F": "Ctrl+Alt+Shift+F",
        "Equipos": "Devices",
        "Escribe la contraseña": "Enter the password",
        "1 + 2": "1 + 2",
        "4 (2 × 2)": "4 (2 × 2)",
        "Listas de equipos: la misma orden en muchos equipos por un salto (Ctrl+Mayús+L)":
            "Device lists: the same command on several devices through a jump host (Ctrl+Shift+L)",
        "Recargar el ssh_config (Ctrl+Alt+Mayús+R)":
            "Reload ssh_config (Ctrl+Alt+Shift+R)",
        "Cerrar pestaña (Ctrl+Mayús+W)": "Close tab (Ctrl+Shift+W)",
        "La terminal local también se abre con Ctrl+Mayús+T o con el botón de terminal de la barra.":
            "The local terminal also opens with Ctrl+Shift+T or the terminal button in the bar.",
        // (explorador de Windows: copias, selección múltiple y contraseña FTP)
        "%@ elementos borrados": "%@ items deleted",
        "Contraseña de %@": "Password for %@",


        // Windows · textos propios de la app de Windows que no tenían inglés (asistente de inicio y pegado seguro)
        "Haz clic en uno para usarlo: toda la app lo adopta al momento. Puedes cambiarlo cuando quieras en Ajustes.":
            "Click one to use it: the whole app switches to it at once. You can change it any time in Settings.",
        "La del terminal y la de la interfaz. Se pueden cambiar cuando quieras en Ajustes → Fuentes.":
            "The terminal font and the interface font. You can change them any time in Settings → Fonts.",
        "Recomendadas por tus temas": "Recommended by your themes",
        "Al abrir SSH o SFTP usa solo la contraseña asignada a esa sesión y a cada salto. Si falta, te la pide; Telnet se inicia a mano. Si no vale, te la pide a ti (no se bloquea).":
            "When opening SSH or SFTP, only the password assigned to that session and each jump host is used. If missing, you are asked; Telnet starts manually. If it is wrong, you are asked (nothing gets locked).",
        "Colores en la salida de los equipos, como ChromaTerm: interfaces, IPs, estados, dBm, errores, prompts…":
            "Colors in device output, like ChromaTerm: interfaces, IPs, states, dBm, errors, prompts…",
        "sesión automática": "automatic for sessions",
        "sesión a mano": "manual for sessions",
        "equipos": "devices",
        "sí": "yes",
        "no": "no",
        // explorador de dos paneles (panel local)
        "Ocultar el panel local": "Hide the local pane",
        "Panel local: las carpetas del Mac al lado": "Local pane: your Mac’s folders alongside",
        "Llevar a la Papelera": "Move to Trash",
        "Mostrar en el Finder": "Show in Finder",
        "Suelta para copiar a %@": "Drop to copy to %@",
        "Subir al servidor": "Upload to the server",
        "Bajar al panel local": "Download to the local pane",
        "¿Llevar «%@» a la Papelera?": "Move “%@” to the Trash?",
        "¿Llevar %@ elementos a la Papelera?": "Move %@ items to the Trash?",
        "Se puede recuperar desde la Papelera del Mac.": "You can restore it from the Mac’s Trash.",
        "A la Papelera": "Move to Trash",
        "Sustituir, copiar con otro nombre («nombre 2») o saltar los que ya están.":
            "Replace, copy with another name (“name 2”) or skip the ones already there.",
        "Mantener los dos": "Keep both",
        "Saltar": "Skip",
        "Nada que copiar: ya estaba todo en %@": "Nothing to copy: everything was already in %@",
        "Subir lo elegido al servidor (a %@)": "Upload the selection to the server (to %@)",
        "Bajar lo elegido al Mac (a %@)": "Download the selection to the Mac (to %@)",
        "Elige una carpeta": "Choose a folder",
        "No se puede llevar a la papelera «%@»": "Can’t move “%@” to the Recycle Bin",
        "No existe «%@»": "“%@” doesn’t exist",
        "Sin permiso para «%@»": "No permission for “%@”",
        "No se puede escribir «%@»": "Can’t write “%@”",
        "Aquí no hay papelera": "There’s no trash here",
        "Subir lo elegido al servidor": "Upload the selection to the server",
        "Bajar lo elegido a este equipo": "Download the selection to this PC",
        "Bajar lo elegido a este equipo (a %@)": "Download the selection to this PC (to %@)",
        "Copiando «%@»": "Copying “%@”",
        "Copiado «%@» en %@": "Copied “%@” to %@",
        "Panel local: las carpetas de este equipo al lado": "Local pane: this PC’s folders alongside",
        "Llevar a la papelera": "Move to the Recycle Bin",
        "¿Llevar «%@» a la papelera?": "Move “%@” to the Recycle Bin?",
        "A la papelera": "Move to Recycle Bin",
        "«%@» llevado a la papelera": "“%@” moved to the Recycle Bin",
        "¿Llevar %@ elementos a la papelera?": "Move %@ items to the Recycle Bin?",
        "%@ elementos llevados a la papelera": "%@ items moved to the Recycle Bin",
        "Arrastra para cambiar el ancho de los paneles (doble clic: mitad y mitad)":
            "Drag to change the panes’ width (double-click: half and half)",
        // Arreglos de la prueba de la 1.2.1 en Windows
        "Cada sesión puede grabarse en un archivo de texto con todo lo que sale en el terminal, para buscar después o guardar las evidencias de un cambio. Se puede cambiar cuando quieras en Ajustes → Registro.":
            "Each session can be recorded to a text file with everything the terminal shows, to search it later or keep evidence of a change. You can change this any time in Settings → Logging.",
        "Carpeta de los registros": "Log folder",
        "La predeterminada": "Default",
        "Los registros se guardan sólo en este equipo. Si contienen configuraciones o contraseñas escritas a mano, guárdalos en una carpeta tuya, no en una compartida.":
            "Logs are saved only on this PC. If they contain configurations or passwords typed by hand, keep them in a folder of your own, not a shared one.",
        "Con más de %@ líneas por pestaña la app puede ir más lenta y gastar más memoria, sobre todo con muchas pestañas abiertas.":
            "With more than %@ lines per tab the app may run slower and use more memory, especially with many tabs open.",
        "Con dos paneles, ponerlos": "With two panes, place them",
        "Uno al lado del otro": "Side by side",
        "Uno encima del otro": "One above the other",
        "El botón «Pantalla dividida» de la barra de arriba enseña dos o más pestañas a la vez en la misma ventana, por ejemplo para comparar dos equipos. Aquí eliges cómo se colocan cuando son dos.":
            "The “Split screen” button in the top bar shows two or more tabs at once in the same window, for example to compare two devices. Here you choose how they are placed when there are two.",
        "Mostrar el archivo de sesiones en el Explorador": "Show the sessions file in File Explorer",
        "Mostrar el archivo de sesiones en el Finder": "Show the sessions file in Finder",
        "En la demo las sesiones están sólo en memoria: no hay archivo": "In the demo, sessions are only in memory: there is no file",
        "«%@» es un equipo antiguo": "“%@” is a legacy device",
        "Sólo acepta algoritmos SSH que ya no se usan de serie (%@). Con «Equipo antiguo» esta sesión los permite; las demás no cambian. Se puede quitar en el editor de la sesión.":
            "It only accepts SSH algorithms that are no longer enabled by default (%@). With “Legacy device” this session allows them; other sessions don’t change. You can turn it off in the session editor.",
        "Activar y volver a conectar": "Turn on and reconnect",
        "%@ es un equipo antiguo (%@): guárdalo como sesión y activa «Equipo antiguo»":
            "%@ is a legacy device (%@): save it as a session and turn on “Legacy device”",
        "%@ sólo ofrece %@: ni con «Equipo antiguo» lo acepta este ssh":
            "%@ only offers %@: this ssh doesn’t accept it even with “Legacy device”",
        "Automático (recomendado)": "Automatic (recommended)",
        "Las de un chromaterm.yml": "From a chromaterm.yml",
        "Sólo las de serie de NetDeck": "NetDeck’s built-in only",
        "Sólo las mías": "Mine only",
        "Usa las tuyas si has cambiado alguna aquí; si no, las de un chromaterm.yml si lo tienes; y si no, las de serie. Es lo que conviene casi siempre.":
            "Uses yours if you’ve changed any here; otherwise a chromaterm.yml if you have one; otherwise the built-in ones. This is almost always the right choice.",
        "Las del archivo chromaterm.yml de la carpeta de NetDeck, por si ya usabas ChromaTerm y quieres sus mismas reglas.":
            "The ones in the chromaterm.yml file in the NetDeck folder, in case you already used ChromaTerm and want the same rules.",
        "Las que trae la app, sin tus cambios. Útil para comparar o para volver a empezar.":
            "The ones that come with the app, without your changes. Useful to compare or to start over.",
        "Las que has añadido o cambiado aquí (se guardan en resaltado.yml).":
            "The ones you’ve added or changed here (saved in resaltado.yml).",
        "Botón nuevo": "New button",
        "Todavía no hay botones. Crea uno con «Nuevo» o empieza con los de ejemplo y edítalos a tu gusto.":
            "No buttons yet. Create one with “New” or start with the examples and edit them as you like.",
        "Unos botones de muestra (Cisco, Juniper, Huawei, Linux, ping…) para editarlos a tu gusto":
            "Some sample buttons (Cisco, Juniper, Huawei, Linux, ping…) to edit as you like",
        "Ctrl+": "Ctrl+",
        "Alt+": "Alt+",
        "Mayús+": "Shift+",
        "La tecla %@ ya la usa «%@»": "Key %@ is already used by “%@”",
        "Escribe la orden y pulsa Intro. Huecos como {{interfaz}} te los pregunta al pulsarlo.":
            "Types the command and presses Enter. Placeholders like {{interfaz}} are asked for when you press it.",
        "Sólo lo escribe, sin pulsar Intro: para terminarlo tú a mano.": "Only types it, without pressing Enter, so you can finish it by hand.",
        "Escribe esa contraseña guardada, sin enseñarla.": "Types that saved password without showing it.",
        "La contraseña va escrita en botones.txt: mejor guárdala en el Llavero.":
            "The password is written in botones.txt: better save it in the Keychain.",
        "Escribe el usuario, Intro, y la contraseña guardada.": "Types the user, Enter, and the saved password.",
        "Abre esa sesión en una pestaña nueva.": "Opens that session in a new tab.",
        // Actualización de la versión portable
        "el .zip de la actualización trae rutas que salen de su carpeta": "the update .zip contains paths outside its folder",
        "el .zip de la actualización no es la versión portable de Terminal NetDeck":
            "the update .zip is not the portable version of Terminal NetDeck",
        "ruta no válida": "invalid path",
        "no se ha podido descomprimir la actualización (tar %@)": "couldn’t extract the update (tar %@)",
        "Se descargará de github.com y se comprobará su sha256. Al pulsar «Actualizar ahora», Terminal NetDeck se cierra, se sustituye por la versión nueva conservando tu carpeta «datos» y se vuelve a abrir. Guarda antes lo que tengas a medias.":
            "It will be downloaded from github.com and its sha256 checked. When you click “Update now”, Terminal NetDeck closes, is replaced by the new version keeping your “datos” folder, and opens again. Save any unfinished work first.",
        "esta copia no es la portable": "this copy is not the portable version",
        "no se ha podido lanzar la sustitución": "couldn’t start the replacement",
        "Actualizando: Terminal NetDeck se cierra y se vuelve a abrir…": "Updating: Terminal NetDeck will close and open again…",
        // Botones de Windows como los del Mac
        "✓ Contraseña «%@» guardada en el Llavero": "✓ Password “%@” saved in the Keychain",
        "pulsa «Guardar»": "click “Save”",
        "Sugerencias": "Suggestions",
        "Cierra el editor de botones para ordenarlos en la barra": "Close the button editor to reorder them in the bar",
        "El archivo de botones cambió. Vuelve a intentarlo.": "The buttons file changed. Try again.",
        "«%@»: el nombre y la categoría no pueden estar vacíos ni llevar «::»": "“%@”: the name and category can’t be empty or contain “::”"
]
}
