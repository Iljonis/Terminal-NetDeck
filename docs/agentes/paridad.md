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
   compila en Windows se marca `// no verificado en Windows` hasta que se pruebe allí. En Windows corren solas todas las
   suites que compilan; si un `#if` deja una fuera, el motivo va en esa línea (`tools/comprobar_paridad.sh` falla sin él).
7. **El PR lo dice.** La plantilla de PR pregunta por la paridad; contéstala.

## Matriz (estado a 2026-12-23, revisada contra el código)
✅ igual · 🟡 parcial · ❌ falta en Windows. «Núcleo»: dónde está la lógica común. Lo de Windows de la 1.2.5 no se ha visto
todavía en un Windows real.

| Función | Estado | Núcleo y lo que falta |
|---|---|---|
| Barra de menús | ✅ | Windows la pinta dentro de la ventana (`BarraMenus`), con atajos de Ctrl |
| Barra superior configurable | ✅ | `ToolbarLayout` |
| Portada sin pestañas y rejilla CRT | ✅ | |
| Sesiones: gestor, formulario, grupos y exportar | ✅ | `SessionDraft`, `SessionForm`, `SessionGroups`, `SessionExport`. El logo de cada sesión, `SessionLogo` |
| Importador de sesiones | ✅ | `SessionImporter`, `SessionDraft` |
| Elegir otro ssh_config | ❌ | Windows usa siempre `~/.ssh/config` |
| Conexión rápida | ✅ | |
| Conexión: fin del proceso (Intro reconecta, Esc cierra), clave de equipo cambiada, salto rechazado y título que sigue al equipo | 🟡 | `ConnectionWatch`. Al reconectar en Windows, el texto anterior queda arriba, en el historial |
| «Equipo antiguo» ofrecido al fallar la negociación | 🟡 | `LegacySSH`. Falta en el Mac: allí se marca a mano en la sesión |
| Contraseñas: buscar, por equipo, renombrar, cambiar, predeterminada y usuario habitual | ✅ | `CredentialCenter`, `CredentialForm`, `CredentialUsers`. Las que comparten varias sesiones, `SharedPassword` |
| Avisos de contraseña y «¿Guardar la que has escrito?» | ✅ | `PasswordAutomation`, `TypedPassword`, `TypedOffer` |
| Listas de equipos | ✅ | `ListDraft`, `TabAutomation` |
| Botones: editor, categorías, huecos, importar y exportar | ✅ | `ButtonDraft`, `ButtonHoles`. Windows, además, ordena arrastrando (autor, 09-12) |
| Macros y grabadora | ✅ | `MacroLibrary`, `TabAutomation` |
| Túneles | ✅ | `TunnelLibrary`, `TunnelEditing`, `TunnelManager` |
| MultiExec, «Pegar» y «Pegado seguro…» | ✅ | `TabAutomation`, `PasteRules` |
| Preguntas y avisos dentro de la ventana | ✅ | `EditorAsk`, `AlertKeys`; `Pregunta` en Windows, `ThemedAlert` en el Mac |
| Mensajes de estado pasajeros | ✅ | `StatusNotice` |
| Marca ● REC | 🟡 | En Windows, en la barra de estado (autor, W16); en el Mac, en la esquina del terminal |
| Ajustes | ✅ | Salvo lo que aquí figura aparte |
| Temas: galería, importar, personalizar colores y exportar | 🟡 | `ThemeChoices`, `ThemeOverrides`, `ThemeLook`, `ThemeSamples`. En Windows, «Claro» y «Oscuro» van en una segunda fila (no caben) y los deslizadores se aplican 350 ms después de parar |
| 256 colores del terminal | ✅ | Los 240 que el tema no trae los saca SwiftTerm en las dos (`paletteColor(index:)` en Windows). Cada app fija su versión: se suben a la vez (`Colores256Tests`) |
| Atributos de texto del terminal: negrita, atenuado, tachado, oculto, parpadeo y subrayados | 🟡 | `CellText` y `UnderlineShape` en Windows (`LetraTerminal`); en el Mac los pinta SwiftTerm. WinUI suaviza siempre los bordes de las rayas (el Mac, no), y la segunda del subrayado doble, que cae en la fila de abajo, queda por encima de su fondo (en el Mac, por debajo). Falta la cursiva: la app de Windows no lleva letras cursivas y WinUI inclina la normal; el Mac usa la de la familia, si está instalada, y si no la deja derecha (con negrita y cursiva a la vez, sin ninguna de las dos). Decisión del autor |
| Letra del terminal: cada signo en su celda, sin ligaduras y «⚠» como texto | 🟡 | `CellText.fit`, `CellText.glyph` y `FontFileNames.bold`. En Windows, los marcos, bloques y signos de Powerline (U+2500–259F y U+E0B0…) salen de la letra; el Mac los dibuja él mismo. Los signos de dos celdas (chino, emoji) van a la izquierda de su hueco y en el Mac, centrados: 1,3 px a 13 puntos. El «⚠» propio de B612 Mono, que mide dos celdas, sale reducido a una. Los signos que no trae la letra salen de Segoe UI Symbol; en el Mac, casi todos de Menlo |
| Fuentes | 🟡 | `ThemeLook`, `ThemeSamples`. Windows avisa de la que falta, pero no la instala (el Mac usa Homebrew) |
| Halo de neón | 🟡 | `NeonGlow`. En Windows, sin ver al 125 o 150 % ni comparar en las pantallas nuevas; el título del asistente no lleva resplandor |
| Resaltado y editor de reglas | ✅ | `HighlightStore`, `HighlightRuleDraft` |
| Espacios de trabajo | ✅ | `WorkspaceDraft` |
| Registros: grabar y buscar | ✅ | `SessionLogger`, `LogFinder`, `LogSearch` |
| Buscar en el terminal | 🟡 | Windows usa `TerminalFind`, porque el buscador de SwiftTerm es interno. Su barra sale traducida; la del Mac, en inglés |
| Selección, menú contextual y ratón del terminal; separadores de palabra | 🟡 | `WordSelection`. «Copiar al seleccionar» y «Pegar con clic derecho» vienen encendidos en Windows (autor, W10) y apagados en el Mac. La selección en bloque va en el Mac encima del texto y con borde; en Windows, debajo y sin él (pendiente) |
| Asistente de 8 pasos | 🟡 | `SetupStep`. En Windows, «Ubicación» dice «Ya instalada», «Instalar» sólo guarda los ajustes y la barra de menús sigue a la vista |
| Explorador SFTP/FTP: pestaña, lateral, dos paneles, cola, MD5, editar y arrastrar | ✅ | `RemoteBrowser`, `RemoteEdits`, `TransferCenter`, `SFTPSidePanel`. Sin probar a mano: soltar desde el Explorador de Windows |
| Pestañas: estado, orden, reabrir y aviso al cerrar | ✅ | `TabStatus`, `OpenTabsStore`, `CloseGuard`. «Distinguir sin color» sale en Windows con contraste alto o filtros de color |
| Mover una pestaña a otra ventana ya abierta | ❌ | En Windows cada ventana es un proceso; sí se puede mover a una ventana nueva |
| Cambio de idioma | 🟡 | En Windows se aplica del todo al volver a abrir la app |
| Actualizador | ✅ | `UpdateCheck`; en Windows, `UpdateChecker` y `PortableUpdate`. Las versiones anteriores a la 1.2.5 instaladas en Windows necesitan una instalación a mano |
| Lista de salto de la barra de tareas | ❌ | Sería el equivalente al menú del Dock |
| Movimiento: botón que se encoge al pulsar, levantar al reordenar y avisos animados | ❌ | En el Mac, `Motion.swift`. Windows sólo agranda las tarjetas de temas, si las animaciones del sistema están encendidas |

## Distinto a propósito
- Reutilizar la conexión al salto (`ControlMaster`/`JumpSharing`): el OpenSSH de Windows no lo admite.
- Actualizaciones: en las dos vale el sha256 publicado en la Release. El Mac exige además `codesign --verify`; Windows no
  exige firma (el proyecto no tiene certificado: sale «Editor desconocido»), pero rechaza una firma rota. La portable de
  Windows se sustituye sola (`PortableUpdate`); en el Mac no hay versión portable.
- Opacidad de la ventana («Personalizar colores»): Windows pinta siempre opaco (`Theme.solid`, sin `systemBackdrop`), así que no
  se ofrece.
- «Trazo fino (sin suavizado de la letra)»: WinUI no deja elegir el suavizado de un `TextBlock` (los bindings de swift-winui
  0.1.1 no exponen ninguna propiedad), así que no se ofrece.
- Credenciales: Llavero (`/usr/bin/security`) frente al Administrador de credenciales.
- Nombres y teclas de cada sistema: «Mostrar en el Explorador» en vez de «Mostrar en el Finder», y Ctrl o Ctrl+Mayús en vez de ⌘.
- «Nueva ventana» en Windows lanza otro proceso (deuda: no comparten estado; ver la matriz).
