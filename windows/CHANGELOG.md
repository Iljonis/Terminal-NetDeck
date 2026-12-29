# Changelog (Windows)

Historial de cambios de la versión de Windows de Terminal NetDeck. Sigue el formato de
[Keep a Changelog](https://keepachangelog.com/es-ES/1.1.0/). El de la versión de macOS está en el [CHANGELOG de la raíz](../CHANGELOG.md).

## Sin publicar

### Corregido

- **En un explorador SFTP/FTP estrecho ya no se cortan los textos del pie ni los de la cola de copias.** «Quitar las acabadas»
  se quedaba en una «Q»: ahora ceden todos por igual y acaban en «…», como en el Mac. Lo mismo hacen «Reintentar» y «Abrir la
  consola» si se cae la conexión, y la ayuda de la consola SFTP pasa a otra línea en vez de salirse.
- **El pie del explorador, con la letra del tema**, como en el Mac: usaba siempre la de Windows. Y «Comprobar MD5», a la altura
  de los textos de al lado.

## 1.2.6 - 2026-12-29

### Añadido

- **Un logo por sesión** (router, switch, cortafuegos, OLT, servidor… 29 en total), como en el Mac: se elige en Sesiones y,
  sin elegir ninguno, lo pone la conexión. Se guarda como `# @logo` en el archivo de sesiones y viaja en el JSON exportado.

### Corregido

- **Dos sesiones con el mismo usuario y contraseñas distintas ya no se la cambian la una a la otra.** Si la que escribes
  sustituye a una que también usan otras sesiones, la app pregunta: con Intro se guarda sólo para ésa, o puedes cambiarla en
  todas. Y una contraseña nueva sin nombre ya no toma el de otra. Lo que tenías guardado se sigue usando igual.
- **La contraseña que acabas de teclear y aceptas guardar pasa a ser la de esa sesión**, aunque ya tuviera otra. Antes seguía
  entrando con la vieja, que no valía.
- **Cancelar la pregunta de la contraseña corta la conexión a la primera:** al pulsar Esc o «Cancelar», volvía a salir hasta
  tres veces y cada vez le llegaba al equipo una contraseña vacía.
- **Los 256 colores del terminal salen del tema**, como en el Mac: con un tema claro o muy teñido se veían distintos
  (SwiftTerm 1.99.6, la misma versión que el Mac).
- **La negrita, el atenuado, el tachado y el texto oculto del terminal se ven como en el Mac:** la negrita en uno de los ocho
  colores básicos sale con el vivo; los otros tres no se distinguían del texto normal.
- **Cada signo del terminal, en su celda**, como en el Mac: una línea con texto en negrita ya no se separa de su fondo, de la
  selección ni del cursor; «->» o «!=» ya no se juntan en un solo signo; y «⚠» sale del color del texto, no como un emoji amarillo.
- **El texto que parpadea parpadea**, y los subrayados doble, ondulado, de puntos, a rayas o con su propio color se ven como en el
  Mac. Con las animaciones de Windows apagadas, no parpadea.
- **Pegado seguro con un prompt propio que lo acepta todo (`.*`):** con el equipo muy cargado podía tomar medio «Verification
  code:» por el prompt y mandar ahí la línea siguiente.
- **Explorador SFTP/FTP en un panel muy estrecho** (los dos paneles en la pantalla dividida): se quita la columna Tamaño antes
  que dejar los nombres en «s…fg», y la ✕ que cancela una copia ya no se tapa.

## 1.2.5 - 2026-12-23

> **Esta vez hay que instalarla a mano.** Si usas la versión instalada, descarga el `…-Setup.exe` y ábrelo encima: tus sesiones,
> contraseñas y ajustes se conservan. El actualizador que llevas ahora no puede con ella; desde la 1.2.5 ya se actualiza sola.
> La portable se actualiza como siempre.

### Añadido

- **Barra de menús dentro de la ventana**, con los mismos menús, opciones y orden que en el Mac.
- **Al caer la sesión, Intro vuelve a conectar y Esc cierra la pestaña**, como en el Mac.
- **Si la clave de un equipo ha cambiado, la app lo explica y pregunta** antes de aceptar la nueva. Si el salto no deja pasar, te
  ofrece entrar en él y conectar desde allí.
- **Ofrece guardar la contraseña que escribes en el terminal** cuando has entrado con ella; se apaga en Ajustes → Contraseñas.
- **Separadores de palabra** en Ajustes → Terminal → Ratón: deciden qué elige el doble clic. De serie, una IP, una interfaz, una
  MAC, una IPv6 o una ruta salen enteras; al arrastrar después, se sigue por palabras.
- **Ajustes → Contraseñas** tiene todas las guardadas, con un buscador, para renombrarlas, cambiarlas o elegir la predeterminada.
- **Túneles:** duplicar uno y entrar por varios saltos, desde el panel.
- **Cada contraseña guardada lleva su usuario habitual**, como en el Mac: la predeterminada ya no tiene un campo de usuario
  aparte, y al elegir una contraseña en un equipo sin usuario se rellena el suyo. Un equipo con otro usuario no cambia.
- **«Mover a una ventana nueva» vale también para las pestañas SFTP y FTP:** el explorador se va con ella sin cortar la
  conexión, y «Devolver pestaña» lo trae de vuelta.
- Explorador SFTP/FTP, como en el Mac: tarjeta del MD5 con «Comparar», «Enviar a…», arrastrar y soltar, «Mover a…» de varios,
  elegir la carpeta al descargar y columnas según el ancho.
- **Menú del clic derecho en el terminal:** Copiar, Pegar, Seleccionar todo y Buscar en la salida, como en el Mac. Con
  «Pegar con clic derecho» puesto sigue pegando; con Ctrl o Alt sale el menú.
- **Aviso al cerrar con conexiones abiertas**, al cerrar la ventana y al cerrar una pestaña suelta. Cerrar la ventana
  principal cierra también las sueltas.
- **Reabrir las pestañas de la última vez** desde la portada, cada una en su ventana y en su sitio (las sueltas, sueltas); tras
  actualizar la portable vuelven solas. La ventana sale donde se cerró.
- **Grupos de sesiones:** renombrar, quitar, contraseña del grupo y exportar (JSON o CSV) desde su menú; subir y bajar una
  sesión. En Ajustes → Sesiones se exportan todas a la vez.
- **El ratón llega a vim, tmux y mc** cuando piden su modo de ratón: clic, arrastre, rueda y movimiento; con Mayús, el terminal
  selecciona. En vim o less sin modo de ratón, la rueda mueve el cursor.
- **Portada sin pestañas**, como en el Mac: conexión rápida (también por un salto), reabrir, tus sesiones y los atajos, con su
  efecto CRT en Ajustes.
- **Panel de contraseña sobre el terminal**, como en el Mac: qué escribir, o por qué no se ha escrito. Sustituye al botón
  «Escribir «…»» de la barra de estado.
- **La portada brilla en neón**: el rótulo, la caja de conexión y las fichas, con su esquina cortada.
- **La pestaña enseña la llave** cuando piden contraseña, corta el título por el centro y, con contraste alto o filtros de color,
  dice el estado también con la forma.
- **El punto de la pestaña** pasa de ámbar (conectando) a verde cuando sale el prompt y a rojo al cerrarse; una pestaña con salida
  nueva lleva un «•», y la de la vista dividida, su icono.

### Cambiado

- **Las pantallas son las del Mac, en el mismo sitio:** Ajustes con sus diez secciones, gestor e importador de sesiones, listas,
  botones, macros, túneles, espacios, búsqueda en registros, conexión rápida y el asistente, ahora de ocho pasos. Las preguntas
  salen dentro de la ventana, con los colores de tu tema.
- **Temas:** al pasar el ratón por uno se ve arriba cómo queda la app. **Fuentes:** «Automática» usa la del tema. **Resaltado:** el
  editor de reglas se abre encima de Ajustes, con vista previa.
- **«Pegar» (Ctrl+Mayús+V o clic derecho) pega el texto entero** después de revisarlo, como en el Mac y como decía
  Ajustes; antes lo enviaba línea a línea. Para eso está «Pegado seguro…», en la propia revisión y en la barra.
- **El explorador SFTP/FTP va dentro de la ventana, como en el Mac:** cada sesión SFTP o FTP abre una pestaña con el
  explorador (también en la vista dividida y al abrir un espacio) y, en las SFTP, «Vista gráfica / Consola» cambia a la consola sftp. Ya no sale
  en una tarjeta encima del terminal. En una pestaña ssh sigue al lado (Ctrl+Mayús+B).
- **Al arrancar sale la portada** en vez de una terminal local; se vuelve a lo de antes en Ajustes → General → «Abrir una
  terminal local al arrancar».
- **Los mensajes ya no salen en la barra de estado**, como en el Mac: sólo los importantes (errores, contraseñas, cortes y versiones
  nuevas) salen un momento abajo a la derecha.
- **Un clic en una sesión de la lista conecta** (antes hacía falta doble clic, aunque el asistente decía lo contrario). El
  segundo clic de un doble clic no abre otra pestaña, aunque la lista se mueva al conectar.

### Quitado

- El panel y el menú «Enviar a todas (MultiExec)»: MultiExec funciona igual, escribiendo en una pestaña del grupo.
- El ajuste «Con dos paneles, ponerlos»: la disposición se elige al dividir la vista.

### Corregido

- **La versión instalada no podía actualizarse:** decía «el instalador no está firmado». Pedía una firma de Windows que el proyecto
  no tiene, porque es de pago. Ahora comprueba el sha256 publicado con cada versión, como el Mac; un instalador con una firma rota
  se sigue rechazando. Windows seguirá diciendo «Editor desconocido» al abrirlo.
- **Con un salto que no deja pasar conexiones**, la app entraba en él y no escribía la orden para seguir hasta el equipo.
- **La contraseña guardada no se escribía sola** si el `ssh` o el `telnet` lo enviaba una macro, un botón, un pegado o MultiExec.
- **La grabadora de macros perdía las líneas editadas** con las flechas o completadas con Tab.
- **Las pestañas en su propia ventana** no tenían los avisos de contraseña, la revisión del pegado ni la opción de reconectar.
- **Renombrar por FTP** ya no sustituye sin avisar otro archivo que tenga ese nombre.
- **Subir archivos, o copiarlos de un explorador a otro,** pregunta antes de sustituir uno que haya aparecido después de leer la
  carpeta: sólo miraba la lista en pantalla.
- **El explorador, durante una copia,** ya no te devuelve a la carpeta ni a lo elegido de antes, y una conexión cortada se ve como
  cortada.
- **Borrar en una unidad de red o USB**, que no tiene papelera, avisa de que se borra del todo.
- **La pestaña no se enteraba de que su proceso había terminado** (al escribir `exit` o al cortarse el ssh): se quedaba
  como abierta. Ahora queda cerrada, con lo que hubiera en pantalla; el panel SFTP de al lado sigue hasta cerrarla.
- **La terminal local se abría en la carpeta de la app** (o en la que se hubiera lanzado). Ahora abre en la tuya.
- **Un túnel cuyo ssh había muerto podía quedarse como en marcha** si su ProxyCommand seguía vivo. Ahora, como en el
  Mac, el ProxyCommand se cierra con el ssh y al parar el túnel.
- **La versión portable enseñaba sus archivos como si estuvieran en tu AppData** (`~/AppData/Roaming/…`): ahora dice
  `datos/…`, que es donde están.
- **El brillo de neón de la pestaña elegida se veía como un marco escalonado**: ahora se apaga poco a poco, como en el
  Mac. Lo mismo en el punto de estado y en los demás halos.
- **En los temas que brillan faltaba el brillo de los paneles:** ahora brillan el botón principal, los demás al pasar el
  ratón, los interruptores, casillas y segmentos elegidos y el campo en el que escribes, como en el Mac.
- **La barra del explorador ya no se corta en la vista dividida:** si no cabe, quita iconos como en el Mac y, en un panel
  estrecho, deja lo de cada día y pone el resto en «⋯».
- **La versión portable guardaba sus ajustes fuera de `datos`** (tema, fuentes, idioma, «asistente visto»): los ajustes no
  viajaban con ella y una instalación posterior los heredaba. Ahora van a `datos\...\ajustes.plist`.
- **«Recientes» y las favoritas no se guardaban** si tus sesiones estaban sólo en `~/.ssh/config` y aún no habías guardado
  ninguna en la app: faltaba la carpeta.
- **Dos sesiones iguales abiertas a la vez se graban las dos** (por ejemplo, al abrir un espacio de trabajo): de la
  segunda no quedaba registro, sólo un aviso.
- **Una pestaña en su propia ventana cambia de colores con el tema**; su barra se quedaba con los del anterior.
- **Lo que escribes en una casilla ya no sale subrayado en rojo** (usuarios, equipos, órdenes…): era el corrector
  ortográfico de Windows.
- **La fila elegida no se leía con el ratón encima** en muchos temas (letra oscura sobre fondo oscuro): en Ajustes, Túneles,
  Listas, Macros, Espacios, la barra de botones y las cabeceras de la vista dividida.
- **Un túnel en marcha dejaba abierta la ventana negra de ssh** encima de la app, y ahí pedía la contraseña. Ahora, como
  en el Mac, no se abre nada: usa la contraseña guardada y, si no hay, la pide la app en una ventana. Al entrar dice si la
  ha guardado.
- **El explorador SFTP se quedaba conectando para siempre** si hacía falta una contraseña sin guardar (o aceptar un equipo
  nuevo): ssh lo preguntaba en una consola que no se ve. Ahora sale la misma ventana.
- **Las preguntas de la contraseña salían siempre en el idioma de Windows**, aunque en Ajustes hubieras elegido el otro.
- **Un clic ya no se pierde si justo entonces termina otra conexión:** la barra de pestañas, la lista de sesiones, las
  cabeceras de la vista dividida y la lista de túneles se rehacían enteras, con el botón que estabas pulsando.
- **«Buscar en todos los registros…» tiene ya «Copiar línea» y «Copiar ruta»**, como en el Mac: los botones estaban
  hechos, pero no salían nunca.
- **Con el panel local en «Este equipo»** (la lista de unidades) no se copia ni se crea nada: pide elegir una carpeta.

### Seguridad

- **Un servidor malicioso podía escribir fuera de la carpeta elegida** al copiar una carpeta al panel local o al editar un
  archivo, con nombres como `..\..\x`. Ahora la copia se para y dice qué nombre no vale.
- **«Pegar» ya no llega a la consola sftp que queda detrás** cuando la pestaña enseña la vista gráfica.
- **El CSV exportado no lleva celdas que Excel ejecutaría** como fórmulas.

## 1.2.4 - 2026-12-21

### Añadido

- **«Importar tema…» acepta los temas de NyaTerm** (`.json`), además de los `.tema`.
- **Interfaces lógicas en otro color** (agregados, loopbacks, túneles, IRB/SVI, puentes): magenta, como las VLAN.
- **Botones con color propio** (Ajustes → Botones → Color), guardado en `botones.txt` como `[#rrggbb]`.
- **Tema 4Cayetanus.**

### Cambiado

- «Personalizar colores» dice qué pinta cada color y el nombre de cada color ANSI; los colores del resaltado, qué
  reglas los usan.

## 1.2.3 - 2026-12-17

### Corregido

- **Con muchas pestañas, la elegida podía quedar fuera de la vista** por la derecha: ahora la tira se desliza hasta ella.
- **La revisión antes de pegar sólo enseñaba la primera línea** la primera vez que salía: el resto no se veía, órdenes
  peligrosas incluidas (desde la 1.2.0). Lo mismo pasaba con las notas de una versión nueva.
- **«Guardar» del editor de sesión quedaba fuera de la vista:** los botones van ahora fijos abajo, como en el Mac.
- **La credencial predeterminada no se escribía nunca:** «Usuario exacto» nacía vacío. Ahora nace con tu usuario, como
  en el Mac, y Ajustes → Contraseñas avisa si falta. Si ya habías elegido una con el campo vacío, rellénalo.
- **«Guardar» de una credencial se quedaba apagado sin decir por qué** (por ejemplo, si faltaba «Repítela»). Ahora dice
  qué falta, y una recién creada se puede hacer la predeterminada con un clic.
- **El asistente de la primera vez ocupa la ventana entera**, con la lista de pasos a la izquierda, como en el Mac: no se
  ve el terminal detrás ni se cierra con Esc. La terminal local se abre al terminarlo.
- **Textos para quien no conoce la app:** asistente con un paso «Cómo funciona», editor de sesión con lo avanzado
  plegado y el salto como lista, y explicaciones más claras en Ajustes → Contraseñas y en los iconos.
- El LEEME de la portable avisa arriba de que hay que extraer el .zip antes de abrirla.

## 1.2.2 - 2026-12-15

### Añadido

- **La portable se actualiza sola:** descarga el `.zip` nuevo, comprueba su sha256 y, con «Actualizar ahora», sustituye
  los archivos de la app. La carpeta `datos` y lo que hayas guardado tú ahí se quedan.
- **Botones como en el Mac:** editor y barra, ordenar botones y categorías arrastrando, tecla elegida de una lista y
  panel de huecos con sugerencias. Botones de ejemplo para Linux.
- **Equipos antiguos:** si ssh no se entiende con un equipo viejo, ofrece activar «Equipo antiguo» y volver a conectar.
- Botón para ver el archivo de sesiones en el Explorador.

### Cambiado

- Historial de 5000 líneas por defecto, hasta 50 000, con aviso a partir de 10 000.
- «Copiar al seleccionar» y «Pegar con clic derecho» activados de serie; ● REC en la barra de estado; el brillo de neón
  tan ancho como en el Mac; el asistente deja «Atrás/Siguiente» fijos y pregunta dónde guardar los registros.
- Las opciones de reglas de resaltado tienen nombres claros y una explicación.

### Corregido

- La fuente elegida se aplica al terminal y a la interfaz; la selección se queda al usar la rueda o al llegar salida.

### Seguridad

- Un salto de línea dentro del valor de un hueco de botón ya no parte la orden en dos (la segunda iba sin la
  confirmación de órdenes peligrosas).
- Los botones de contraseña sólo escriben donde piden contraseña, como en el Mac (nunca en una pregunta «yes/no»), y
  vuelven a mirar la línea después de leer la guardada.

## 1.2.1 - 2026-12-09

### Corregido

- **Terminal:** el cursor es un bloque alineado con su celda, con la letra en el color del fondo (sólo contorno en el
  panel no activo de una división); doble clic elige la palabra (una IP, interfaz, MAC o ruta enteras) y triple clic
  la fila; y el arrastre ya no se queda pegado al ratón si se pierde la suelta del botón.

### Añadido

- **Explorador SFTP/FTP de dos paneles, como FileZilla y como el Mac:** a la izquierda las carpetas de este equipo (con
  las unidades en «Este equipo») y a la derecha el servidor. ← y → copian lo elegido (también carpetas enteras), igual
  que arrastrar filas de un panel al otro y el doble clic en un archivo. Si algo ya existe, una sola pregunta:
  sustituir, mantener los dos («nombre 2») o saltar. Borrar en el panel local lleva a la papelera. «Panel local» lo
  oculta y se recuerda, igual que la última carpeta local de cada conexión.

## 1.2.0 - 2026-11-30

### Añadido

- **Explorador SFTP/FTP como el del Mac:** barra de iconos, ruta con candado y migas de pan, columnas que se ordenan,
  filtro, ocultos, estados de conexión, panel de transferencias con barra de progreso y MD5, selección múltiple,
  árbol de carpetas y la tarjeta de la contraseña FTP dentro del explorador. Cerrar la tarjeta ya no desconecta.
- **Macros** con el editor del Mac: lista de macros, una fila visible por paso, ayuda con un ejemplo, «En MultiExec».
- **Temas y resaltado 100 % personalizables:** lista y editor de reglas con vista previa, colores del resaltado,
  deshacer y aviso de contraste por color, «Guardar como tema nuevo…», «Exportar .tema…», galería con etiquetas,
  importar varios temas y aviso de fuente no instalada.
- **Brillo de neón** de los temas y pestañas con chaflán, como en el Mac.
- **Botones repetidos** (también en el Mac) y **nombres de sesión con espacios** (también en el Mac).

### Corregido

- La app se cerraba al arrancar con el runtime incluido si pintaba un `RadialGradientBrush` o un `ProgressRing`
  (`Microsoft.UI.Xaml.Controls.dll`): los halos van con aros y «Conectando» con un icono.
- Textos sin inglés; el terminal usa Cascadia Mono si falta la fuente elegida (antes, Segoe UI).

## 1.1.1 - 2026-11-27

### Añadido

- **Categorías de botones**, como en el Mac: en el panel de botones, crear, renombrar (si ya existe, se juntan),
  subir, bajar y borrar con sus botones (pide confirmación; queda copia en `botones.txt.anterior`). Cambiar la
  categoría de un botón lo lleva al final de la suya, y uno nuevo entra al final de su categoría. Las operaciones son
  las de `ButtonFile` del núcleo.

### Cambiado

- **Nada que instalar antes:** el Setup.exe, el `.msi` y la portable llevan dentro Windows App Runtime 1.5 (modo «self-contained» de
  Microsoft: sus archivos junto al ejecutable y las clases WinRT en el manifiesto del `.exe`) y el cliente de Win32-OpenSSH 10.4 de
  Microsoft (carpeta `OpenSSH`), como MobaXterm o SecureCRT. La portable se abre sin ser administrador y sin la Microsoft Store, y
  SSH, SFTP y los túneles funcionan aunque el PC no tenga la característica opcional «Cliente OpenSSH».
  - `incluir-dependencias.ps1` los baja de URL fijas con sha256 (`dependencias.json`) y comprueba la firma de Microsoft de cada
    `.exe` y `.dll`; `preparar-instalador.ps1` lo llama.
  - La app usa el runtime incluido si está `Microsoft.WindowsAppRuntime.dll` junto al ejecutable (sin bootstrapper); una compilación
    de desarrollo sigue usando el instalado. `SystemTools` prefiere el `ssh.exe` incluido y la app lo pone delante en el PATH (para
    `-J` y `sftp.exe`).
  - El `.msi` ya no comprueba el runtime ni se niega a instalar, y el Setup.exe ya no instala el redistribuible de Microsoft (el que
    dejó la 1.1.0 se queda en el equipo).
  - El CI prueba la portable y el Setup.exe en un Windows sin el runtime y comprueba que no lo instalan.

## 1.1.0 - 2026-11-26

<!-- La versión de Windows es la del repositorio y va en la misma Release que el .dmg: windows-release.yml comprueba que
     existe la sección «## X.Y.Z» de la versión del tag. Lo nuevo después de publicar va en una sección «## Sin publicar». -->

Primera versión oficial para Windows.

### Añadido

- Selector nativo de importación con vista previa y selección de sesiones. Admite `.mobaconf` y `.mxtsessions` de
  MobaXterm, SecureCRT, PuTTY, electerm, JSON de NetDeck, CSV y OpenSSH.
- Menú «+» con conexión rápida, terminal local, sesiones nuevas, listas, favoritas y grupos desde los que conectar.
- Terminal con historial por rueda y barra, selección normal y rectangular, copia al seleccionar y grabación
  a archivo con indicador ● REC.
- Filtros CRT, LCD, fósforo y holograma. Ajustes de fuente de interfaz, colores de cada tema, importación de `.tema`,
  tema claro u oscuro según Windows, origen y vista previa del resaltado, contraseñas, registro y listas.
- Editor de sesiones con saltos, clave SSH, credencial por nombre, notas, perfil de terminal y parámetros COM.
  Consola serie nativa con envío de BREAK.
- Vista dividida con seis disposiciones y separadores arrastrables. Los espacios de trabajo guardan tamaños y paneles.
- SFTP lateral para terminales SSH, listas de equipos por salto y MultiExec en vivo con exclusión por pestaña.
- Túneles SSH, asistente de primer arranque, edición remota, macros, botones de órdenes y pegado seguro.
- Instalador MSI con WiX 4, Sparse Package y comprobación de Windows App Runtime 1.5. El actualizador verifica
  el SHA-256 y la firma del instalador.
- Instalador de un paso, `Terminal-NetDeck-X.Y.Z-Setup.exe` (WiX Burn, en castellano):
  - lleva dentro el redistribuible oficial de Windows App Runtime 1.5 y lo instala en silencio si falta, antes de la app;
  - el CI lo prueba en un Windows sin el runtime;
  - el actualizador de la app prefiere este instalador al `.msi`.
- Asistente de primer arranque de siete pasos, como el del Mac: bienvenida con el logo, tema (se aplica al momento),
  fuentes, contraseñas, resaltado con vista previa, primera sesión y resumen. Se puede reabrir desde el engranaje.
- Arrastre de pestañas: la pestaña sigue al cursor, las vecinas se deslizan al hueco y se reordena al soltar; soltando
  fuera de la ventana se separa en otra, con «Devolver pestaña».
- Logo de NetDeck en el ejecutable (barra de tareas, Alt+Tab, accesos anclados), en el instalador y en el asistente.
- Selector de color propio, con muestras y campo hexadecimal, para los colores de temas y resaltado, y búsqueda en
  todos los registros.
- 76 archivos de fuentes (32 familias monoespaciadas) incluidos con sus licencias OFL/UFL.

### Cambiado

- La barra lateral sigue el orden del Mac, con menús de sesiones, favoritas, recientes y grupos.
- Los atajos que interferían con la entrada de la consola usan Mayús o Alt. Véase la
  [tabla de atajos](README.md#atajos-de-teclado).
- La demo usa `ssh_config` y `known_hosts` temporales. `NETDECK_BUILD_ONLY=1` permite compilar con `-Demo` sin
  abrir la ventana.
- Bordes y líneas más contrastados (botón REC, botones de comandos, tarjetas y barras): con 1 px y el acento al 30 %
  se veían finos y dentados en pantallas sin densidad alta.
- La instalación y la desinstalación ya no abren ventanas de PowerShell.
- Apariencia más cercana a la del Mac, con la esencia de cada tema:
  - Todos los controles de las ventanas emergentes (botones, campos, desplegables, casillas, interruptores, menús y
    ayudas) usan los colores del tema, no los de Windows.
  - Avisos y confirmaciones como los del Mac: icono, título y explicación; «Cancelar» y el botón de confirmar a la
    derecha, en rojo si no se puede deshacer (borrar, órdenes peligrosas); caja de una línea para renombrar.
  - Pegado seguro: «¿Pegar N líneas?», la pestaña de destino y ⚠ delante de cada orden peligrosa.
  - Barra de estado con las etiquetas del Mac (⬆ versión nueva, MULTIEXEC ×n, modo de las contraseñas), la hora con
    el formato del tema y los avisos importantes (✗ 🔑 ⎋ ⬆) en color.
  - Iconos de la barra de 30×26 con el color del tema al pasar el ratón y estado activo (MultiExec, pantalla
    dividida, SFTP lateral, sesiones).

### Corregido

- El `ssh_config` de NetDeck ya no hereda permisos que OpenSSH rechazaba («Bad owner or permissions»): se protege al
  guardarlo y se repara antes de cada conexión.
- La pestaña elegida ya no se ve gris con el ratón encima y se puede llevar al primer puesto al arrastrarla. El
  arrastre funciona también desde una ventana en segundo plano.
- La ventana de una pestaña separada usa el tema (barra de título y botón).
- Guardar sesiones ya no añade otro bloque «Include» al `~/.ssh/config` cada vez, y se siguen los Include con «~» o
  «C:/…» del `~/.ssh/config` propio.
- Una instalación nueva en un Windows en castellano arranca en castellano (antes, en inglés).
- El explorador SFTP lateral ya no sale vacío.
- La edición remota ya no cierra la app al abrir un archivo.

- El buscador vacío de la barra lateral vuelve a mostrar todas las sesiones.
- Los dispositivos COM válidos llegan a la apertura Win32, aunque no existan como archivos.
- La edición remota comparte ruta y autenticación con el explorador SFTP.

### Seguridad

- El importador sólo conserva opciones SSH seguras y excluye las contraseñas de las sesiones importadas.
- Askpass usa el Administrador de credenciales para las contraseñas guardadas. Al iniciar SSH se limpian las
  variables de entorno de herramientas y ayudantes externos.
- Los enlaces del actualizador se limitan a GitHub y la instalación requiere una firma válida.

El [informe de escritorio](resultados/escritorio-2026-11-19.md) recoge la compilación, las pruebas y la pasada visual
pendiente. El [estado del port](ESTADO.md) documenta la distribución.
