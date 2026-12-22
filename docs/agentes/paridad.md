# Paridad Mac ↔ Windows (detalle)

Léelo antes de añadir o cambiar una función visible. El objetivo del autor: **la app de Windows es la misma que la de
Mac**. No lo garantiza la memoria de nadie; lo garantizan estas reglas y `tools/comprobar_paridad.sh` (dentro de
`./test.sh`).

## Reglas
0. **Windows es el Mac, exactamente.** (Autor, 2026-12-18.) Mismo diseño, colores, orden, sitio de cada cosa y flujo.
   El Mac es la referencia: antes de pintar o cambiar una pantalla de Windows, se lee su vista del Mac y se copia su
   estructura (dónde vive: pestaña, panel lateral, hoja, menú; qué abre qué). Una pantalla que en el Mac va dentro de la
   ventana del terminal no puede ser en Windows una ventana, tarjeta o diálogo emergente. Lo que no coincide y no lo
   impone la plataforma (regla 5) es un fallo y se arregla; si no se arregla ya, queda en la matriz como deuda. Ningún
   agente decide por su cuenta que «en Windows queda mejor así».
1. **Una lógica, un sitio.** Todo lo que no sea pintar (buscar, validar, decidir, formatear, leer y escribir archivos,
   reglas de pestañas, de contraseñas, de pegado) vive en `Sources/NetDeckCore`, sin AppKit, SwiftUI ni WinUI, con tests
   que corren en macOS. `Sources/TerminalNetDeck` y `windows/Desktop` sólo la llaman y la pintan. Copiar una función de
   una interfaz a la otra está prohibido: `tools/comprobar_paridad.sh` falla si dos funciones de 6 o más líneas tienen el
   mismo cuerpo. Una excepción justificada va en `tools/paridad_permitidos.txt` (nombre y motivo).
2. **Misma entrega, o anotado.** Una función nueva o un cambio visible llega a las dos apps en el mismo PR. Si una no
   puede (no se puede compilar en el equipo del autor, o depende de la plataforma), el PR deja una fila en la matriz de
   abajo con quién la hace y qué falta. Nunca queda sin anotar.
3. **Mismo lenguaje.** Mismos nombres de ajustes, modos y valores por defecto; mismos textos (`L("…")` con una sola
   entrada en `Ingles.swift`); atajos equivalentes (⌘ en Mac ↔ Ctrl o Ctrl+Mayús en Windows) y mismo orden en menús y
   paneles. Las dos apps nombran igual lo que hace lo mismo.
4. **Un arreglo, dos apps.** Al arreglar un fallo en una app, se mira la otra: se arregla o se anota en la matriz.
   Un arreglo de lógica va al núcleo y arregla las dos a la vez.
5. **Las diferencias, con motivo.** Lo que de verdad cambia por la plataforma (ControlMaster no existe en el OpenSSH de
   Windows, Liquid Glass es de macOS, la firma Authenticode frente a `codesign`…) se escribe en la sección «Distinto a
   propósito» con su porqué. Lo demás es una deuda, no una diferencia.
6. **Quien toca el núcleo, prueba el Mac.** Un cambio en `Sources/NetDeckCore` pasa `./test.sh` y la demo en el Mac
   (`tools/verificar_demo.sh`) y, para el código de Windows, `windows/scripts/test.ps1 --no-parallel`. Lo que sólo se
   compila en Windows se marca `// no verificado en Windows` hasta que se pruebe allí.
7. **El PR lo dice.** La plantilla de PR pregunta por la paridad; contéstala.

## Matriz (estado a 2026-11-30, revisada contra el código)
✅ igual · 🟡 parcial · ❌ falta en Windows · ⚙️ lógica ya en el núcleo, falta sólo la interfaz de Windows.

| Función | Estado | Nota |
|---|---|---|
| Fin del proceso de una pestaña (`exit`, ssh cortado) y contraseñas de los túneles | 🟡 | Las dos se enteran. Faltan en Windows: el texto «Sesión cerrada (código N) · Intro reconectar · Esc cerrar» y esas teclas, saldar los intentos de contraseña (`settleAfterExit`), el aviso de clave de equipo cambiada y la vuelta al salto; los túneles no usan el askpass (ssh pregunta en su consola) |
| Buscar en los registros de las sesiones | 🟡→✅ | Un único motor en el núcleo (`LogSearch`); las dos interfaces lo pintan |
| Barra superior configurable (Ajustes → General → «Barra superior») | 🟡→✅ | Catálogo, ids y guardado únicos en `ToolbarLayout`; clave `ndToolbarOcultos`. Un solo botón «Explorador SFTP» (el lateral de la pestaña ssh; editar se hace desde él); los ids antiguos `EditarRemoto` y `PanelSFTP` migran a `ExploradorSFTP`. `PanelEdicionRemota`, que quedaba sin botón, se quitó en la 1.2.5 |
| Foco en la pestaña nueva (botón +, ⌘T, favoritas, conexión rápida) | 🟡→✅ | Un único camino «abrir ⇒ seleccionar ⇒ enfocar» |
| Mensajes de estado como aviso pasajero (`StatusNotice`) | ✅ | Como el Mac: la barra de estado ya no enseña cada mensaje; sólo lo importante (✗ 🔑 ⎋ ⬆) sale 4 s abajo a la derecha, y lo demás va al registro. Sin ver en pantalla |
| Estado de la pestaña: punto, «•» de salida nueva, llave de «pide contraseña», icono de la vista dividida y título cortado por el centro | 🟡 | `TabStatus`, el aviso de contraseña (`Event.notice`) y el corte (`truncatedMiddle`) ⚙️. «Distinguir sin color» no existe en Windows: las formas salen con contraste alto o con los filtros de color. La llave sólo sale en los saltos tecleados (el askpass de las guardadas va en su diálogo). El panel flotante del aviso (`PasswordNotice`) sale en las dos (`Event.noticeText` ⚙️) |
| Pestañas: arrastre, mover entre ventanas, devolver | 🟡 | Windows reordena y separa; falta mover a una ventana abierta |
| Reabrir pestañas y ventanas, posición de ventana | 🟡 | `OpenTabsStore` ⚙️ (lectura y escritura de `abiertas.json`, varias copias a la vez) y `WindowPlacement` ⚙️; en Windows, «Reabrir las N de la última vez» en la portada y en «+», también las SFTP/FTP, que ya son pestañas |
| Aviso al cerrar con conexiones abiertas | ✅ | `CloseGuard` ⚙️ (regla y textos); Windows pregunta al cerrar la ventana y cada pestaña suelta. Sin ver en pantalla |
| Menú contextual del terminal, selección por palabra o línea, reporte de ratón | 🟡 | Doble clic (palabra, `WordSelection` ⚙️), triple clic (fila, `ClickCounter` ⚙️), menú contextual, ratón para vim/tmux/mc (clic, arrastre, rueda y movimiento sin botón; con Mayús se selecciona) y rueda como flechas en el búfer alterno (`WheelRoute` ⚙️). Sin ver en pantalla |
| Portada sin pestañas (`Welcome`) y su efecto CRT | 🟡 | Rótulo, conexión rápida con salto, «Reabrir», sesiones, atajos (con las teclas de Windows) y rejilla CRT con su ajuste; en neón, con el halo del rótulo y de la caja y las fichas con chaflán (2026-12-21). «Terminal local al arrancar» viene apagada, como en el Mac |
| Gestión de grupos (renombrar, quitar, contraseña de grupo, reordenar) | ✅ | `SessionGroups` ⚙️; en Windows, en el menú del grupo y de la sesión de la barra lateral. Sin ver en pantalla |
| Exportar sesiones JSON/CSV | ✅ | `SessionExport` ⚙️; Windows, desde el menú del grupo y el de ajustes |
| Categorías de botones (crear, renombrar o juntar, ordenar, borrar, cambiar la de un botón) | ⚙️→✅ | `ButtonFile.renameGroup/moveGroup/removeGroup/moveButton(toGroup:)`; en Windows, en el panel de botones (1.1.1, sin compilar al escribirlo). Mover botones dentro de la categoría y duplicar, aún sólo en el Mac |
| Importar y exportar `botones.txt` | ⚙️ | `ButtonFile.merge` |
| Macros: duplicar, subir/bajar, MultiExec | ⚙️→✅ | `MacroLibrary.duplicate/blankMacro/recordedMacro/problem(saving:)/saving`, `Macro.moveStep`, `MacroStep.blank/parseSeconds` y la ayuda (`Macro.editorHelp`, `Kind.title/help`) en el núcleo; en Windows, el editor de dos columnas como el Mac (2026-11-27, sin compilar al escribirlo) |
| Túneles: saltos y duplicar | ⚙️→✅ | Lo que no es pintar (textos, duplicar, comprobar antes de guardar), en `TunnelEditing` (núcleo); el panel de Windows tiene la forma de la hoja del Mac (2026-12-17) |
| Paneles y diálogos con la forma de los del Mac (Llavero, Túneles, Espacios, Buscar en el terminal, Conexión rápida, avisos; botones de Macros, Botones, Listas, Huecos y Buscar en registros) | 🟡 | Piezas comunes en `EstiloMac+Controles` (2026-12-17). Faltan en los espacios de Windows borrar, «Nuevo», actualizar y elegir entre añadir o sustituir pestañas; el foco inicial en los avisos con campo y revisar el explorador, el editor de sesiones y «Acceso FTP» |
| Revisión antes de pegar: «Pegar» entero y «Pegado seguro…» línea a línea | 🟡→✅ | Desde el 2026-12-17 «Pegar» (Ctrl+Mayús+V o clic derecho) pega entero, como ⌘V. Faltan en Windows editar el texto antes del pegado seguro y repartir el pegado a las pestañas de MultiExec |
| SFTP/FTP: selección múltiple, arrastrar y soltar, cola, filtro, ocultos, «Enviar a…», `verifyTransfers` | 🟡→✅ | Aspecto, filtro, ocultos, orden y atrás/adelante ya en las dos (`RemoteListing`, `RemoteHistory`; Windows sin compilar). Desde el 2026-11-30, también en las dos (Windows sin compilar): cola de copias con su panel y «Comprobar MD5» (`TransferRun`, `TransferStatus`, `TransferQueue`), selección con Ctrl/Mayús (`RemoteSelection`), árbol desplegable (`RemoteListing.tree`) y la contraseña FTP dentro del explorador (`FTPLogin`). Desde el 2026-12-18, también en Windows (rama `windows/paridad-sftp`; compila y pasa la demo de Windows en GitHub, salvo lo de abajo): panel del MD5 con «Comparar» (`PanelMD5`), «Enviar a…» (`RemoteSend`, núcleo: choques, nombres, misma carpeta), elegir la carpeta al descargar, «Mover a…» de varios (también FTP) y arrastrar y soltar (filas sobre carpetas y migas, entre exploradores, y archivos del Explorador de Windows a la carpeta abierta). Sin probar a mano: soltar desde el Explorador de Windows (la demo no lo automatiza) |
| SFTP/FTP de dos paneles (como FileZilla): carpetas locales a la izquierda, servidor a la derecha, ← → , arrastrar entre paneles, doble clic, nombres repetidos (sustituir / mantener los dos / saltar), ocultar el panel local | 🟡→✅ | Lógica única en el núcleo: `LocalFileSystem` (el disco como un `RemoteFileSystem`; en Windows «/» = las unidades), `TransferRunner` (copia de carpetas enteras, la del Mac), `TransferNames` y lo recordado en `SFTPPanelStore` (`local`). Windows (`ExploradorDoble`, sin probar a mano): el borde entre paneles se arrastra (`PaneSplit`, núcleo; doble clic = mitad y mitad; el Mac usa `HSplitView`) |
| Dónde vive el explorador SFTP/FTP: una sesión SFTP/FTP es una pestaña cuyo contenido es el explorador («Vista gráfica / Consola» en su barra y «Consola sftp» en el menú de la pestaña; la consola arranca al pedirla, FTP no tiene); en una ssh, al lado (Ctrl+Mayús+B, icono «Explorador SFTP») | 🟡→✅ | Regla única en el núcleo (`SFTPPanel.isBrowserTab`, `offersConsole` y `offers`, con tests; el Mac las usa desde el 2026-12-18). Windows (rama `windows/paridad-sftp`, 2026-12-18): la tarjeta emergente se ha quitado; `PestanaExplorador` pone el `ExploradorDoble` en el panel de la pestaña (también en la vista dividida) y el punto sigue a su conexión, como el Mac. «Mover a una ventana nueva» se lleva el explorador (2026-12-21). Barra: entera o sin atrás/adelante ni renombrar, como el `ViewThatFits` del Mac; si tampoco cabe, Windows pone la del lateral con «⋯» y **el Mac se corta por los dos lados** (se ve en su `explorador-vista`): falta ese tercer escalón en el Mac |
| Columnas del explorador según el ancho del panel (Permisos y Propietario, luego Modificado, se quitan antes que aplastar el nombre) | ✅ | Regla única en el núcleo (`ExplorerColumns.fit`, con tests). El Mac la usa en `RemoteBrowserView` (2026-12-09); Windows la usa desde el 2026-12-18 en `ExploradorSFTP` (`PiezasExplorador.Columnas`), también en el lateral y con el panel local al lado |
| Resaltado: reglas (encender, editar, duplicar, ordenar, borrar, nuevas y restaurar las de serie), editor con vista previa, colores con nombre | 🟡→✅ | Lógica única en `HighlightStore` (`HighlightRuleBook`, `HighlightSample`…); Windows sin compilar (2026-11-27). El fondo de un trozo en las vistas previas, con `TextHighlighter` en las posiciones de `HighlightSample.backgrounds` (2026-11-30, sin compilar) |
| Temas: 86, importar varios `.tema` (o `.json` de NyaTerm), galería con etiquetas y menú, personalizar colores, guardar como tema nuevo, exportar `.tema` | 🟡→✅ | `ThemeChoices` + `ThemeOverrides`; Windows sin compilar (2026-11-27) |
| Fuentes: catálogo de los temas e interlineado | 🟡 | Windows ya sabe si una fuente está (`InstalledFonts`: registro y carpeta Fonts de la app), la marca «(no instalada)» y avisa como el Mac; el terminal cae en Cascadia Mono (2026-11-30, sin compilar). Falta instalarla desde la app (el Mac usa Homebrew) |
| Halo de neón de los temas y pestañas con chaflán | 🟡 | Regla y caída de la luz una vez en el núcleo (`Theme.glows`, `NeonGlow`); Windows lo pinta con aros y degradados, sin Composition (2026-11-27, sin compilar): pestaña elegida, punto de estado, iconos activos, «VISTA», botones al pasar el ratón, buscador con foco, panel activo, barra de estado y REC; desde el 2026-11-30, el parpadeo de REC, los separadores de la barra lateral, su pie y la barra de botones, la raya de 2 px y la barra al pasar el ratón de los menús propios («+», buscar, ajustes) y la barra con halo de la sesión elegida. Faltan los `MenuFlyout` de WinUI (contextuales: sin raya ni barra, su plantilla no se cambia con lo que ya usa la app), las `NeonLine` de los paneles (macros, túneles, ajustes, editor de sesiones, SFTP), `NeonLabel` (Windows no tiene esas etiquetas: su vista previa de tema es otra) y calibrarlo: comparado el 17-12 (diferencias en W3 de `windows/PENDIENTE.md`); desde el 2026-12-20 el halo cae píxel a píxel (antes, escalones que parecían un marco) y la tira de pestañas lo corta a los lados como la del Mac; los botones, interruptores, casillas, segmentos y campos de las hojas brillan con `BrilloControles` |
| Asistente de primer arranque a ventana entera, con «Cómo funciona» | 🟡 | El Mac tiene además «Ubicación» e «Instalar»; Windows, «Registro» y «Tu primer equipo». En Windows falta la vista previa de temas al pasar el ratón |
| Listas, vista dividida, MultiExec en vivo | ✅ | |
| Credenciales | 🟡 | En Windows falta escribir a mano una guardada desde el botón de la llave y la lista en Ajustes → Contraseñas |
| Usuario habitual de cada contraseña con nombre (2026-12-18) | ✅ | `CredentialUsers` y `CredentialValidation.formState(user:)` una vez en el núcleo; Windows: formulario del Llavero con «Usuario» y «Nombre (opcional)» (sin usuario en los botones), la predeterminada sin campo aparte en Ajustes y «Entra con» que rellena el usuario si el equipo no tiene ninguno (sin compilar en Windows al escribir esto; no mira si el equipo tiene credencial propia en el Llavero, para no leerlo en el hilo de la interfaz) |
| Accesibilidad | 🟡 | Windows no detecta el alto contraste del sistema |
| «¿Guardar la que has escrito?» al teclear una contraseña y entrar (`TypedPassword`) | 🟡 | Sólo el Mac. Windows guarda desde el cuadro del askpass, pero no lo tecleado en el terminal (telnet, por ejemplo), aunque tiene el interruptor en Ajustes |
| «Equipo antiguo» ofrecido al fallar la negociación de algoritmos (`LegacySSH`) | 🟡 | Sólo Windows lo ofrece en un aviso (1.2.2); en el Mac hay que activarlo a mano en la sesión. La detección ya está en el núcleo ⚙️ |
| Marca ● REC del registro | 🟡 | Windows la lleva en la barra de estado (1.2.2); el Mac, en la esquina del terminal |
| Jump List de la barra de tareas | ❌ | Equivalente al menú del Dock |
| Movimiento: avisos de contraseña y de estado, pulsado de botones e iconos, levantar al reordenar, separador de la vista, Ajustes y «Reducir movimiento» | ❌ | Hecho en el Mac (`Motion.swift`, docs/agentes/propuesta-movimiento.md). En Windows, con `OpacityTransition`/`ScaleTransition`/`RepositionThemeTransition` y `UISettings.animationsEnabled` si swift-winui 0.1.1 los expone (sin comprobar) |

## Distinto a propósito
- Reutilizar la conexión al salto (`ControlMaster`/`JumpSharing`): el OpenSSH de Windows no lo admite.
- Firma y actualizaciones: `codesign`/`.dmg` frente a Authenticode/MSI. La portable de Windows se actualiza sola comprobando
  sólo el sha256 (`PortableUpdate`); en el Mac no hay versión portable.
- Opacidad del fondo de los temas de cristal («Personalizar colores»): Windows pinta siempre opaco (`EstiloMac` usa `Theme.solid` y la
  ventana va sin `systemBackdrop`), así que no se ofrece.
- Credenciales: Llavero (`/usr/bin/security`) frente al Administrador de credenciales.
- «Trazo fino (sin suavizado de la letra)»: WinUI no deja elegir el suavizado de un `TextBlock` (lo decide DirectWrite; no hay
  ninguna propiedad para ello en los bindings de swift-winui 0.1.1), así que el terminal de Windows no puede cumplirlo y no se ofrece.
- «Nueva ventana» en Windows lanza otro proceso (deuda: no comparten estado; ver la matriz).
