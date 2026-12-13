# Propuesta de movimiento para la interfaz macOS (2026-12-01)

Auditoría de `Sources/TerminalNetDeck` con las skills `emil:find-animation-opportunities` y `emil:apple-design`. Se
hizo leyendo el código, sin verlo en marcha (después se implementó: ver «Estado»). Las capturas de la demo son fotos
fijas: el «tacto» del movimiento se prueba en vivo (`netdeck-run`, `NETDECK_HOME` temporal), también con «Reducir
movimiento» activado.

Criterio: un ingeniero de red trabaja con el teclado y mira la salida del terminal. Lo que se usa cientos de veces al
día no se anima; lo que aparece solo (avisos) o se coge con el ratón (botones, arrastres, separadores) sí puede llevar
un movimiento corto que diga «te he oído» o «vengo de aquí». Cada idea pasa cuatro filtros: frecuencia, propósito,
duración dentro de presupuesto (UI < 300 ms) y que no estorbe a lo que se lee.

## Estado

Implementado en el Mac el 2026-12-01 (las 8 propuestas). Los valores y las reglas de «Reducir movimiento» viven en
`Sources/TerminalNetDeck/Motion.swift` (`Motion`, `AnyTransition.netdeck`, `PressScaleStyle`). Diferencias con lo
propuesto abajo:
- Ajustes (n.º 8): el velo y el panel funden juntos y sólo el panel crece de 0,98 a 1 al entrar (`onAppear`); al
  salir sólo funde. Escalar la capa entera dejaba ver los bordes del velo.
- Iconos de la barra superior (n.º 3): sin escala cuando llevan el cristal interactivo de macOS 26, que ya responde al
  pulsar; con escala cuando están encendidos o sin cristal.
- Avisos de contraseña (n.º 2): un solo `SessionNotices` para la pestaña sola y la vista dividida, con `.id` de la
  pestaña para que cambiar de pestaña no los anime.
- Windows: pendiente, anotado en la matriz de `paridad.md`.

## Veredicto

La app ya está cerca de lo correcto: pocas animaciones, cortas y casi todas `easeOut` (pulsado de la ✕ 0,1 s, hover
0,12 s, reordenar 0,15 s, desplazar la tira de pestañas 0,2 s). Le faltan dos cosas de verdad: **ninguna vista lee
«Reducir movimiento»** (`accessibilityReduceMotion` no aparece en `Sources/TerminalNetDeck`; sólo
`ScreenFilterView.swift:22` mira `accessibilityDisplayShouldReduceMotion`, y para otra cosa) y **los avisos que salen
solos aparecen de golpe** encima del terminal. La idea con más palanca es la n.º 2 (avisos de contraseña), seguida del
pulsado de la barra de botones (n.º 3).

## Valores de referencia

Se reutilizan los que ya hay en el código, no se inventan otros:

| Uso | Valor SwiftUI | Ya está en |
|---|---|---|
| Pulsado | `.easeOut(duration: 0.1)` | `ContentView.swift:896` (✕ de la pestaña) |
| Hover | `.easeOut(duration: 0.12)` | `ThemeUI.swift:240`, `Welcome.swift:148`, `ThemedForm.swift:131` |
| Movimiento pequeño (reordenar) | `.easeInOut(duration: 0.15)` | `Reorder.swift:44` |
| Panel o aviso que entra | `.easeOut(duration: 0.2)` | `SetupWizard.swift:217`, `ContentView.swift:495` |
| Asentar algo que se soltó | `.spring(duration: 0.25, bounce: 0)` | (nuevo: muelle críticamente amortiguado) |
| Con «Reducir movimiento» | `.easeOut(duration: 0.15)` y sólo `.opacity` | (nuevo) |

Nada de rebote (`bounce > 0`): ningún gesto de la app lleva inercia que lo justifique.

## Propuestas, por prioridad

| # | Dónde | Hoy | Propósito | Frecuencia | Movimiento |
|---|---|---|---|---|---|
| 1 | Toda la UI | Nada respeta «Reducir movimiento» | Accesibilidad | — | Un `Motion` común que cambie a fundido o a nada |
| 2 | `ContentView.swift:1056-1059`, `SplitView.swift:66-69` | Los avisos de contraseña aparecen y se van de golpe | Evitar un cambio brusco · origen espacial | Ocasional (por login) | Fundido + escala 0,97 desde la esquina, 0,2 s `easeOut` |
| 3 | `Buttons.swift:79-96`, `ContentView.swift:732-748` | Botones de la barra e iconos sin estado de pulsado | Respuesta | Decenas al día | Escala 0,96 al pulsar, 0,1 s `easeOut`; hover 0,12 s |
| 4 | `ContentView.swift:1361-1385` y `:47` | El aviso ✗ 🔑 ⎋ ⬆ sólo funde, con `easeInOut` 0,3 s | Coherencia espacial | Ocasional | Sube 8 pt desde abajo + fundido, muelle 0,3 s sin rebote |
| 5 | `Reorder.swift:44, 50, 64-68` | La sombra del arrastre aparece de golpe; al soltar, `easeOut` 0,15 s | Respuesta · manipulación directa | Ocasional | «Levantar» 1,03 en 0,12 s; asentar con muelle 0,25 s |
| 6 | `SplitView.swift:180-191` | El separador de la vista dividida no cambia el cursor ni se ilumina | Respuesta | Ocasional | Cursor de redimensionar + línea de acento en hover, 0,12 s |
| 7 | `ContentView.swift:1318-1334` | «⬆ Versión…» y «🔒 … Desbloquear» aparecen de golpe en la barra de estado | Indicar un estado | Rara | Fundido + 4 pt hacia arriba, 0,2 s `easeOut` |
| 8 | `ContentView.swift:49`, `SettingsView.swift:46` | Ajustes lleva `.transition(.opacity)` que nunca se ejecuta | Evitar un cambio brusco | Ocasional (⌘,) | Velo 0,18 s + panel 0,98→1; o quitar la transición muerta |

### 1. «Reducir movimiento» en toda la UI (base de lo demás)

- **Hoy:** las animaciones de `ContentView.swift:47`, `:495`, `:896`, `Reorder.swift:44/50`, `Sidebar.swift:180`,
  `ThemedMenus.swift:294`, `ThemeGallery.swift:104-105` (escala 1,02 en hover) y `SetupWizard.swift:217` corren igual con
  la opción activada. SwiftUI en macOS **no** suaviza solo las animaciones propias.
- **Qué:** un tipo pequeño en `Sources/TerminalNetDeck` (es pintar, no lógica: no va al núcleo), por ejemplo
  `enum Motion` con `press`, `hover`, `swap`, `enter`, `settle` y una función `Motion.of(_:reduce:)` que con
  `reduce == true` devuelva `.easeOut(duration: 0.15)` para fundidos y `nil` para desplazamientos y escalas. En las
  vistas, `@Environment(\.accessibilityReduceMotion)`; en código sin entorno (`RowDrag`),
  `NSWorkspace.shared.accessibilityDisplayShouldReduceMotion`, como ya hace `ScreenFilterView.swift:22`.
- **Por qué:** es la regla de Apple («gentler, not zero») y sin ella cualquier idea de abajo empeora la accesibilidad.
  Con la opción activada: fundidos sí (ayudan a entender), escalas, desplazamientos y el `scrollTo` animado no.
- **Windows:** ✅ igualable. `NetDeckWindows.swift:199` ya crea un `UISettings()`; su `animationsEnabled` es el
  equivalente («Efectos de animación» de Windows). Las transiciones de tema de WinUI lo respetan solas.

### 2. Avisos de contraseña que entran desde su esquina

- **Hoy:** `PasswordNotice` y `TypedOfferNotice` salen arriba a la derecha del terminal sin transición
  (`ContentView.swift:1056-1059`; en la vista dividida, `SplitView.swift:66-69`). Los pone y quita `AppModel`
  (`AppModel.swift:1134-1144`, `:909`, `:1053`) y el temporizador de 20 s (`ContentView.swift:1182-1186`): aparecen y
  desaparecen mientras el usuario mira la salida, que es justo el «teletransporte» que distrae.
- **Qué:** en el `overlay(alignment: .topTrailing)`:
  `.transition(.opacity.combined(with: .scale(scale: 0.97, anchor: .topTrailing)))` en cada aviso y
  `.animation(.easeOut(duration: 0.2), value: model.notices[s.id])` en el overlay (también para `typedOffers`).
  Al irse, lo mismo; si se nota lento, salida a 0,15 s con `.asymmetric`. Nunca desde `scale(0)`.
- **Por qué:** el aviso «crece» desde la esquina a la que pertenece, se ve llegar sin sobresalto y no mueve el terminal
  (es un overlay: ni el PTY ni la salida cambian de tamaño). La animación no toca el foco: el teclado sigue en el
  terminal como ahora.
- **Reducir movimiento:** sólo `.opacity`, 0,15 s.
- **Comprobar antes:** `PasswordAutomation.Event` ya se compara con `==` (`ContentView.swift:1184`); que
  `AppModel.TypedOffer` sea `Equatable` **no lo he comprobado**.
- **Windows:** 🟡 probable. WinUI 3 tiene `UIElement.OpacityTransition` y `ScaleTransition` (o `PopupThemeTransition`
  en un `Popup`). **No he comprobado** si swift-winui 0.1.1 los expone ni cómo pinta Windows hoy el selector de
  contraseña; si no se puede, fila en la matriz de `paridad.md`.

### 3. Pulsado de la barra de botones y de los iconos de la barra superior

- **Hoy:** `CommandChip` (`Buttons.swift:79-96`) e `IconButton` (`ContentView.swift:732-748`) usan
  `.buttonStyle(.plain)`: el hover cambia el relleno de golpe y al pulsar no pasa nada visible. Un botón de la barra
  envía órdenes a un equipo (o a todos, con MultiExec): es donde más importa saber que el clic ha entrado. La ✕ de la
  pestaña ya lo hace bien (`TabCloseStyle`, `ContentView.swift:886-897`).
- **Qué:** un `ButtonStyle` propio (p. ej. `ChipPressStyle`) con `.scaleEffect(configuration.isPressed ? 0.96 : 1)` y
  `.animation(.easeOut(duration: 0.1), value: configuration.isPressed)`; el hover, con
  `.animation(.easeOut(duration: 0.12), value: hover)` como el resto de la app. La acción sigue al soltar, como ahora:
  no se añade latencia, la respuesta es al bajar el botón.
- **Por qué:** respuesta inmediata y coherente con la ✕. 0,96 (no 0,9) porque los chips son anchos y se pulsan mucho.
- **Reducir movimiento:** sin escala; el pulsado se marca con el relleno (`opacity` 1 frente a 0,9), que no es
  movimiento.
- **No tocar:** el estado `active` de los iconos (MultiExec encendido, etc.) debe seguir cambiando al instante.
- **Windows:** ✅ igualable en lo esencial. Los `Button` de WinUI ya tienen estados «PointerOver» y «Pressed» (los
  colores se ajustan en `EstiloMac.swift:149-179`); la escala, con `ScaleTransition` si swift-winui la expone (no
  comprobado). Pulsado sin escala en Windows sería una diferencia aceptable que se anota.

### 4. El aviso de `model.status` entra y sale por el mismo borde

- **Hoy:** `StatusToast` (`ContentView.swift:1361-1385`) usa `.transition(.opacity)` con
  `.animation(.easeInOut(duration: 0.3), value: model.toast)` (`:47`). `easeInOut` en una entrada se siente lento al
  arrancar, y `model.themes.busy`, que también alimenta el aviso, no está en el `value` (aparece sin animación).
- **Qué:** `.transition(.opacity.combined(with: .offset(y: 8)))` y `.animation(.spring(duration: 0.3, bounce: 0),
  value: model.toast)` más otro `.animation(…, value: model.themes.busy)`. Sale por el mismo sitio por el que entró.
- **Por qué:** coherencia espacial (viene del borde de abajo, donde está la barra de estado) y un muelle sin rebote
  arranca rápido y se asienta suave; si llega otro aviso a media animación, el muelle reorienta sin salto.
- **Reducir movimiento:** sólo `.opacity`, `.easeOut(duration: 0.15)`.
- **Windows:** no aplica tal cual: Windows no tiene aviso flotante, pinta el estado en la barra
  (`NetDeckWindows.swift:185-195`). Es una diferencia anterior a esta propuesta; no la crea ni la arregla.

### 5. Levantar y asentar al reordenar pestañas y botones

- **Hoy:** `RowDrag.changed` pone `dragging` sin animación, así que la sombra (`Reorder.swift:68`) y el `zIndex`
  aparecen de golpe; los vecinos se apartan con `easeInOut` 0,15 s (`:44`, bien) y al soltar vuelve con `easeOut`
  0,15 s (`:50`).
- **Qué:** en `reorderable`, `.scaleEffect(dragging ? 1.03 : 1)` y la sombra con
  `.animation(.easeOut(duration: 0.12), value: dragging)`; al soltar, `withAnimation(.spring(duration: 0.25,
  bounce: 0))` en vez de `easeOut`. El `offset` mientras se arrastra **sigue sin animación** (1:1 con el ratón).
- **Por qué:** la pestaña «se levanta» al cogerla (Apple: respuesta al empezar, no al acabar) y al soltarla se asienta
  desde donde está con un muelle, que admite volver a cogerla a mitad sin salto.
- **Reducir movimiento:** sin escala; la sombra puede fundirse; los vecinos cambian de sitio sin deslizarse
  (`withAnimation(nil)`).
- **Windows:** 🟡 probable. Windows reordena pestañas (`NetDeckWindows.swift:41`, `arrastrePestana`);
  `RepositionThemeTransition` en el contenedor da el apartado de los vecinos gratis. No comprobado en swift-winui.

### 6. Separador de la vista dividida con cursor y luz al pasar

- **Hoy:** el separador entre paneles (`SplitView.swift:180-191`) es un `Rectangle` de 6 pt sin hover, sin cursor de
  redimensionar y sin cambio al arrastrar. El del explorador SFTP sí los tiene (`SFTPSidePanel.swift:107-128`:
  `NeonLine` con acento y `.pointerStyle(.columnResize)`): son dos separadores que se comportan distinto.
- **Qué:** lo mismo que el de SFTP: `.pointerStyle(vertical ? .rowResize : .columnResize)`, `NeonLine` en acento con
  hover o arrastre y `.animation(.easeOut(duration: 0.12), value: hover)`. El arrastre en sí, sin animar (1:1).
- **Por qué:** respuesta y familiaridad (lo que parece igual se comporta igual). Es más una mejora de respuesta que
  de movimiento, pero es la que más se echa de menos al usarlo.
- **Reducir movimiento:** el cambio de color se queda (no es movimiento).
- **Windows:** 🟡. Los separadores son `Border` (`NetDeckWindows.swift:4398-4412`); el color en hover se hace como en
  `NetDeckWindows.swift:3696` (`pointerEntered`). El cursor (`ProtectedCursor`) es protegido en WinUI y puede necesitar
  una subclase: no comprobado en swift-winui.

### 7. Estados nuevos en la barra de estado

- **Hoy:** «⬆ Versión … disponible» y «🔒 «…» · Desbloquear» (`ContentView.swift:1318-1334`) aparecen de golpe. Salen
  solos, sin que el usuario haga nada, y pocas veces.
- **Qué:** `.transition(.opacity.combined(with: .offset(y: 4)))` y `.animation(.easeOut(duration: 0.2), value: …)`
  sobre `model.availableUpdate` y `model.core.blockedCredentials`.
- **Excluido a propósito:** la etiqueta MULTIEXEC (`:1326-1328`). Es un modo peligroso que se enciende con ⇧⌘M: debe
  verse en el mismo fotograma, sin fundido.
- **Reducir movimiento:** sólo `.opacity`.
- **Windows:** ✅ igualable con `OpacityTransition` en las etiquetas de la barra (`NetDeckWindows.swift:394`), si
  swift-winui la expone (no comprobado); si no, se queda sin animar y se anota.

### 8. Ajustes: o funciona la transición o se quita

- **Hoy:** `SettingsOverlay` declara `.transition(.opacity)` (`SettingsView.swift:46`), pero `showSettings` cambia sin
  `withAnimation` (`AppModel.swift:496-501`) y el `overlay` de `ContentView.swift:49` no lleva `.animation`: la
  transición no se ejecuta nunca. Es código muerto.
- **Qué (una de dos):**
  1. Hacerla funcionar: `.animation(.easeOut(duration: 0.18), value: model.showSettings)` en el overlay; el velo
     (`Color.black.opacity(0.45)`) funde y el panel entra con `.opacity.combined(with: .scale(scale: 0.98))`, centrado
     (los modales no salen de su botón). Salida más rápida, 0,12 s, con `.asymmetric`.
  2. Quitar la transición muerta y dejarlo instantáneo.
- **Recomendación:** la 1, pero corta, porque Ajustes se abre unas pocas veces al día. Se abre con ⌘, y el foco ya se
  mueve al instante (`AppModel.swift:111-120`), así que el fundido no retrasa al teclado. Si en la demo se siente
  lento, la 2.
- **Reducir movimiento:** sólo el fundido, 0,12 s.
- **Windows:** 🟡. `PanelAjustes` puede fundir con `OpacityTransition` (no comprobado). Si no, se anota.

## Lo que no debe animarse

- **Salida del terminal y cursor** (SwiftTerm, `TerminalHost`). Cualquier animación es latencia entre el equipo y los
  ojos. El parpadeo del cursor es un ajuste del usuario, no un adorno.
- **Cambiar de pestaña** (clic, ⌘1…9, ⌃⇥) **y abrir o cerrar con ⌘T / ⌘W.** Cientos de veces al día y desde el teclado.
  Tampoco un deslizamiento de la tira al insertar una pestaña. El `scrollTo` animado de `ContentView.swift:495` puede
  quedarse, pero sin animación con «Reducir movimiento».
- **Mostrar u ocultar el explorador SFTP lateral (⇧⌘B) y la lista de sesiones (⌃⌘S).** Animar el ancho redimensiona
  el terminal en cada fotograma: SwiftTerm recoloca líneas y el PTY manda un `SIGWINCH` al equipo remoto por fotograma,
  y en un IOS o un Junos eso se ve como redibujados raros. Instantáneo es lo correcto. Lo mismo para crear o deshacer
  la vista dividida y para arrastrar cualquier separador (1:1, nunca con retardo).
- **Borde del panel activo de la vista dividida** (`SplitView.swift:62, 72`): cambia con cada clic o atajo. Instantáneo.
- **Menús y hojas.** `ThemedMenu` usa `.popover` (`ThemedMenus.swift:306`) y las hojas, `.sheet`: macOS ya los anima
  y los ancla a su botón. Añadir algo encima los haría más lentos.
- **Latido del 🔑 o del «•» de actividad en la pestaña** (`ContentView.swift:843-844`). Un bucle en la visión
  periférica durante horas cansa, y la actividad cambia constantemente.
- **Sacudida en los avisos ✗.** Un error se lee; no hace falta dramatizarlo, y en un mal día salen muchos.

## Cómo probarlo

- Las capturas de `tools/verificar_demo.sh` son fotos fijas: no enseñan el movimiento. Hay que verlo en vivo con
  `netdeck-run` (`NETDECK_HOME` temporal con `tools/demo`), también con Ajustes del Sistema → Accesibilidad →
  Pantalla → «Reducir movimiento» activado.
- Para la n.º 2 la demo ya tiene la acción `password-selector` (`ContentView.swift:96-120`).
- Que ninguna animación quite el foco al terminal: escribir en la pestaña mientras aparece un aviso.

## Paridad

Un cambio visible llega a las dos apps en el mismo PR o queda anotado en la matriz de `docs/agentes/paridad.md`. Para
esto, una fila tipo «Movimiento (avisos, pulsado, separadores, reducir movimiento)» con 🟡 y lo que falte en Windows.
Los valores (duraciones) son sólo pintar: pueden repetirse en las dos interfaces sin romper
`tools/comprobar_paridad.sh`, que compara cuerpos de funciones; si se quieren idénticos, una tabla de constantes en
`NetDeckCore` (sin AppKit ni WinUI) valdría para las dos. Lo que está marcado «no comprobado» depende de qué tipos de
WinUI 3 expone swift-winui 0.1.1, y hay que mirarlo en Windows.
