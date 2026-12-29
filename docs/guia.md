# Guía de Terminal NetDeck

**Español** · [English](guide.en.md) · [Volver a la portada](../README.md) · [Guía de Windows](../windows/README.md)

- [Funciones](#funciones-para-ingenieros-de-red)
- [Requisitos](#requisitos-y-compatibilidad)
- [Instalación](#instalación-y-primer-uso-en-macos-15-sequoia) y [actualizaciones](#mantenerla-al-día)
- [Primeros pasos](#primeros-pasos)
- [Atajos de teclado](#atajos-de-teclado)
- [Seguridad y privacidad](#seguridad-y-privacidad)
- [Preguntas frecuentes](#preguntas-frecuentes)
- [Para desarrolladores](#para-desarrolladores)

## Funciones para ingenieros de red

### 🔐 Contraseñas en el Llavero de macOS, sin equivocarse de equipo

- **Sólo en el Llavero** de macOS: nunca en archivos, argumentos ni registros (salvo la que tú escribas en un botón).
- **Una lista de contraseñas con nombre**, como en SecureCRT: eliges «Red principal» en una sesión, un grupo, un
  botón o una lista de equipos, con **Nueva…** al lado de cada selector.
- **Las sesiones guardadas abren directamente:** SSH/SFTP usan su contraseña asignada y la propia de cada salto, sin
  adivinar ni esperar a otras pestañas. Telnet se inicia a mano.
- **Regla de usuario estricta:** una contraseña sólo se escribe sola si es exactamente del usuario que la pide.
- **Y del equipo correcto:** un servidor que escriba en pantalla un `admin@core-01's password:` falso no se lleva la
  contraseña de core-01; sólo cuentan el destino y los saltos de esa pestaña.
- **Tu cuenta de Active Directory, a salvo:** si la credencial por defecto, escrita sola, falla, no se vuelve a
  escribir sola en 15 minutos en ninguna pestaña (salvo si ha entrado hace menos de 5 minutos: entonces el rechazo es
  de ese equipo, y la escribes tú sólo esa vez). Se desbloquea con un clic en la barra de abajo. Las de las sesiones
  no se bloquean (si una no vale, te la pide), y lo que eliges tú —menú 🔑 o un botón— se escribe siempre.
- **El Llavero nunca congela la app:** se consulta en segundo plano y con un tope de 10 segundos.

<details>
<summary><b>Cómo se eligen y se asignan las contraseñas</b></summary>

- **Equipos abiertos desde una sesión:** la ayuda sólo se activa al enviar una orden SSH/Telnet y termina al entrar,
  cancelar o enviar otra orden. Un `show run`, `show config`, banner o registro no la activa. El modo sugerir ofrece
  las credenciales compatibles en un selector pequeño ligado a esa pestaña y ese login.
- Menú 🔑 para escribir cualquiera a mano, también en prompts raros que la app no reconoce.

En **Ajustes → Contraseñas** tienes tu lista: cada una con su nombre (por ejemplo, «Red principal»), dónde se usa,
**Cambiar…** (nombre o contraseña; deja los campos vacíos para conservarla) y la papelera. **Nueva…** añade otra; un
nombre existente no se sobrescribe. Las antiguas de usuario y equipo siguen funcionando, plegadas al final.

En **Sesiones → Contraseña**, elige una por su nombre, la del grupo o **Nueva…** para crearla ahí mismo; **Para todo
el grupo** la asigna a todas las del grupo. La indicación **Usa:** muestra la que se usará; pulsa **Guardar** para
conservar la asignación. Cada salto usa la de su propia sesión. Si escribes tú la contraseña de la sesión y entras,
la app te ofrece guardarla (se puede desactivar en Ajustes → Contraseñas) y la próxima vez entra con ella: cambia la que
tenía o, si también es la de otras sesiones o la del grupo, crea una sólo para ésta.

Si la guardada también es la de otras sesiones, al escribir otra la app pregunta si cambiarla en todas. Con Intro o Esc no
se cambia: la nueva se guarda sólo para esa sesión, con el nombre `usuario@sesión`, y las demás siguen con la suya.

Cada contraseña guarda su **usuario habitual**: al elegirla en un equipo sin usuario, lo rellena. En **Por defecto** eliges
la que se pone sola en los equipos abiertos desde una sesión que no tengan una propia, y sólo cuando piden ese mismo
usuario; **Ninguna (preguntarme)** la desactiva. El login inicial de una sesión guardada usa su asignación, sin recurrir a la
predeterminada.

Al renombrar se actualizan sesiones, grupos, botones, listas y predeterminada. Si una configuración externa aún usa
el nombre anterior, la app conserva esa entrada y lo indica. Los archivos externos no se reescriben; los secretos
siguen únicamente en el Llavero de macOS.

</details>

### 🛡️ Saltos SSH (jump host) y bastiones, sin sorpresas

- Tus sesiones con `ProxyJump`, encadenadas, y telnet a través del salto.
- **Una sola conexión al bastión:** las pestañas que pasan por el mismo salto la comparten (como SecureCRT; abierta
  2 min tras cerrar la última) y no se vuelven a autenticar en él. Se desactiva en Ajustes → General → Conexiones.
- **Salto a mano blindado:** si un bastión no deja reenviar (`-J`), la app te pregunta antes de entrar en él, y la
  contraseña del destino sólo se sugiere, nunca se escribe sola por la shell del salto.
- **Túneles SSH** locales (`-L`), remotos (`-R`) y SOCKS (`-D`), con estado e inicio y parada a mano.
- **Nada de inyecciones:** un equipo o usuario que empiece por `-` no llega a ssh como opción, todas las órdenes
  llevan `--` antes del destino y al importar sesiones sólo pasan las opciones de ssh seguras (fuera `ProxyCommand`,
  bloques `Host *`, reenvíos de puertos…).

### ⚡ MultiExec, pegado seguro y listas de equipos

- **MultiExec** y **vista dividida:** lo que escribes va a la vez a varios paneles (excluye los que quieras). Un
  `reload`, `clear ip bgp *` o `write erase` pregunta antes de salir hacia varias pestañas.
- **Revisar antes de pegar:** más de 3 líneas, o algo peligroso, se enseña antes de enviarse.
- **Pegado seguro:** línea a línea esperando al prompt; se para ante errores de la CLI, paginadores, órdenes
  peligrosas sin confirmar (`reload`, `delete`…) o una petición de contraseña.
- **Listas de equipos:** la misma orden en muchos equipos detrás de un salto, probando la contraseña de uno en uno.
- **Macros:** grabar, editar y reproducir órdenes, esperar al prompt o a un texto y añadir pausas, en la pestaña
  activa o en todas las de MultiExec. Ejemplo: Enviar «terminal length 0» → Esperar prompt → Enviar
  «show ip interface brief» → Esperar prompt.
- **Barra de botones** con categorías, teclas F1–F12 y huecos como `{{vlan=100}}`. En Ajustes → Botones se
  **exportan** a un `.txt` para pasárselos a un compañero y se **importan** los suyos (añadiéndolos a los tuyos sin
  repetir, o sustituyéndolos). Las contraseñas no viajan: sólo el nombre con el que están en el Llavero.

<p align="center">
  <img src="capturas/multiexec.png" width="49%" alt="MultiExec en Terminal NetDeck: vista dividida con tres sesiones SSH a switches, dos en el grupo MultiExec y una excluida">
  <img src="capturas/revisar-pegado.png" width="49%" alt="Revisar antes de pegar en Terminal NetDeck: cinco líneas de configuración con un reload marcado como orden peligrosa antes de enviarlas al router">
</p>

### 📂 Cliente SFTP y FTP integrado, con copias atómicas

- **Junto al terminal SSH:** el explorador SFTP se abre al lado, con el mismo equipo, usuario y saltos (⇧⌘B).
- Árbol y lista con tamaños, permisos, dueño y fecha; subir arrastrando desde el Finder, bajar, renombrar, borrar.
- **Copias atómicas:** se escribe primero en un temporal y sólo al acabar se sustituye el archivo. Una copia que falla
  o cancelas conserva los archivos recuperables y sus permisos; si el servidor no confirma el reemplazo, se indican
  las rutas que debes revisar.
- **Integridad MD5:** cada archivo se vuelve a leer del destino y su MD5 tiene que coincidir con el del origen.
- **De servidor a servidor** («Enviar a…»), SFTP ↔ SFTP o SFTP ↔ FTP, en memoria y sin tocar el disco del Mac.
- **Edición remota:** abre un archivo de texto de hasta 5 MB en tu editor; al guardar comprueba que nadie lo ha
  cambiado en el servidor.

![Explorador SFTP de Terminal NetDeck junto al terminal SSH, en vista dividida, con copias de seguridad de configuración y firmware, permisos, tamaños y copias de servidor a servidor](capturas/explorador.png)

### 🌈 Resaltado de la salida de Cisco, Juniper, Huawei y Nokia

- **Tipo ChromaTerm:** IPs, MAC, interfaces, estados, BGP, dBm, contadores de errores y syslog en color, para Cisco
  IOS, IOS-XE e IOS-XR, Juniper Junos, Huawei VRP, Nokia SR-OS (prompts clásico y MD-CLI, puertos `1/1/c1/1`,
  alarmas) y Linux.
- Con los colores del tema y editable con vista previa. Puedes elegir qué tono es cada color del resaltado, por tema,
  sin tocar la interfaz; si tienes reglas tuyas, las nuevas de cada versión se añaden con un clic.

![Editor de reglas de resaltado de Terminal NetDeck con vista previa de la salida de Cisco y Juniper: interfaces, IPs, estados BGP y potencia óptica en color](capturas/resaltado.png)

### 🔌 Consola serie, Telnet y terminal local

- **Tipos de sesión:** SSH, Telnet, SFTP, FTP, terminal local y consola serie (velocidad, bits, paridad y parada
  aplicados y comprobados, y BREAK desde el menú Terminal).
- **Sin avisos de locale** en servidores Linux: ssh no manda el idioma del Mac salvo que lo actives.

### 🗂️ Gestor de sesiones, pestañas y varias ventanas

- **Gestor de sesiones** con carpetas (`Clientes/Madrid/Core`), favoritas, recientes y botón **Conectar** para probar
  sin guardar.
- **Importar** de SecureCRT, MobaXterm, PuTTY, electerm, CSV u otro `ssh_config`; **exportar** a JSON o CSV.
  Nunca contraseñas.
- **Un logo por sesión** (router, switch, cortafuegos, OLT, servidor…), que se elige en Sesiones y se ve en la lista,
  la portada y ⌘K. Sin elegir ninguno, lo pone la conexión; en el `ssh_config` es `# @logo router`.
- **Perfiles por sesión:** tema, fuente, tamaño, interlineado, historial, teclado y prompt en anotaciones del propio
  `ssh_config` (`# @tema`, `# @fuente`, `# @interlineado`, `# @prompt`…); lo que no definas hereda de Ajustes.
- Las pestañas se reparten el ancho de la ventana y, si no caben, se desplazan sin perder de vista la activa.
- El título es sólo el **equipo de destino** (`core-02`, no `core-02 ⟵ bastion`); el camino entero sale al pasar el
  ratón. Si desde una sesión saltas a otro equipo, la pestaña lo refleja.
- **Renombrar la pestaña** (clic derecho): el nombre que pones se queda mientras sigas en ese equipo (también al
  reconectar) y vuelve el del equipo cuando sale el prompt de otro.
- **Varias ventanas:** ⌘N abre otra. Arrastra una pestaña fuera de su ventana para llevarla a otra pantalla o a la
  barra de otra ventana, sin reconectar. Al salir se guarda cada ventana con sus pestañas y su sitio.
- **Espacios de trabajo:** guarda el orden, el panel SFTP y la distribución de las pestañas para volver a abrirlas
  juntas.

![Barra de pestañas de Terminal NetDeck con nueve sesiones SSH abiertas a routers, switches y un bastión](capturas/pestanas.png)

### 🧰 Y además

- **Selección rectangular:** mantén ⌥ y arrastra para copiar sólo unas columnas (las IP de un `show ip interface
  brief`, sin el resto de la línea).
- **Historial configurable:** 5.000 líneas por pestaña de serie; de 1.000 a 50.000 en Ajustes → Terminal.
- **Registro** de las sesiones en texto limpio y **búsqueda** en todos ellos (IP, MAC en cualquier formato…), con regex,
  mayúsculas, palabra completa, equipo y periodo; las coincidencias salen resaltadas, con su contexto.
- **Español de España e inglés**, se cambia al momento en Ajustes → General → Idioma.

![Ajustes del terminal de Terminal NetDeck en inglés: historial configurable y selección rectangular](capturas/ajustes-en.png)

### 🎨 86 temas, filtros de pantalla y colores a tu gusto

Desde un NOC de guardia a las tres de la mañana hasta una presentación con proyector. Todos tienen su paleta ANSI y su
fuente, pueden **seguir al modo claro u oscuro del Mac**, y **todos pasan una prueba de contraste WCAG** (texto
≥ 4,5:1). Además está la original, **NetDeck Cyberpunk**, que siempre queda de reserva.

- **Neon Glass:** el cristal de macOS 26 con neón, con brillo y cristal teñido del color del tema.
- **Filtros de pantalla** sobre el terminal: CRT, LCD, fósforo y holograma, con su intensidad. Se cambian o se apagan
  desde Ajustes y desde el menú, cada tema puede traer el suyo y se apagan con las opciones de accesibilidad del Mac.
- **Colores a tu gusto en cualquier tema:** cambia los que quieras en una capa encima del tema, con vista previa y
  aviso de contraste; restablécelos, guárdalos como tema nuevo o expórtalos a un `.tema` para compartirlo.
- **Fuentes:** tamaño de 8 a 36 viendo el tamaño real, ⌘+ / ⌘- / ⌘0, interlineado, suavizado y un aviso si falta la
  fuente del tema.
- ¿Prefieres partir de cero? Copia un archivo `.tema` de `Temas/`, cambia los colores e impórtalo. También se importan los temas de NyaTerm (`.json`).

<p align="center">
  <img src="capturas/neon-glass.png" width="49%" alt="Tema Neon Glass «Neón Tokio» en Terminal NetDeck: cristal de macOS 26 teñido del color del tema y brillo de neón sobre la salida resaltada de un router">
  <img src="capturas/filtro-crt.png" width="49%" alt="Filtro de pantalla CRT sobre el tema Terminal 3270 de Terminal NetDeck, aplicado a la salida resaltada de un router">
</p>

![Ajustes → Temas de Terminal NetDeck: galería de 86 temas de terminal para macOS con vista previa en vivo](capturas/temas.png)

![Colores a tu gusto en Terminal NetDeck: editor de colores de un tema con vista previa, aviso de contraste y los botones restablecer, guardar como tema nuevo y exportar .tema](capturas/colores.png)

#### Temas nuevos en 1.0.0

| Familia | Temas |
|---|---|
| **Neon Glass** | Neón Tokio, Ámbar, Ácido, Ocaso, Corpo, Hielo, Unidad, Zaibatsu, Nocturna, Sección |
| **Ordenadores clásicos** | Terminal 3270, Comandante, Ocho bits, Banco de trabajo |
| **Ciencia ficción** | Puente de mando, Nostromo, Imperio, HAL |
| **Centro de datos** | Rack, Fibra óptica, NORAD, Consola de rescate |
| **Naturaleza** (8 temas) | Aurora boreal, Desierto, Volcán y Arrecife, cada uno en claro y en oscuro |
| **Videojuegos retro** | Portátil verde, Laboratorio, Arcade |

<details>
<summary><b>Ver el catálogo completo: los 86 temas (✦ familias nuevas en 1.0.0)</b></summary>

| Grupo | Tema | Cómo es |
|---|---|---|
| **Cyberpunk** | **Cyber Neón** | Amarillo eléctrico, cian y rojo neón sobre negro. |
|  | **Corpo rojo** | Negro, rojo corporativo y blanco. Sobrio, con rótulos en kanji. |
|  | **Neo-Tokyo** | Cyberpunk japonés: índigo profundo, magenta y cian. |
|  | **Synthwave** | Atardecer retrowave: rosa, violeta y naranja. |
|  | **Grid** | Negro absoluto con cian eléctrico y naranja (estilo Tron). |
|  | **Vaporwave** | Turquesa y rosa pastel sobre violeta, estética noventera. |
| **Sistemas** | **Liquid Glass** | Como macOS 27: cristal transparente y desenfocado, con los colores del sistema. |
|  | **Liquid Glass Claro** | macOS 27 de día: vidrio claro y desenfocado, texto oscuro bien legible. |
|  | **Windows 11** | Fluent y Mica: gris oscuro translúcido, acento azul, Cascadia Mono y la paleta Campbell. |
|  | **Windows 11 Claro** | Fluent de día: Mica clara, acento azul y la paleta «One Half Light». |
|  | **MobaXterm Net** | Gris carbón y texto blanco, con los colores de un NOC: verde up, rojo down e IPs en azul. |
| **Anime y cine** | **Unidad-01** | Morado y verde neón, avisos en naranja (estilo EVA-01). |
|  | **Unidad-02** | Rojo y naranja intensos con verde lima (estilo EVA-02). |
|  | **Neo-Tokio rojo** | Rojo moto, negro y blanco con kanji (estilo Akira). |
|  | **Fantasma rojo** | Rojo, negro y blanco con contraste brutal (estilo Persona 5). |
|  | **Replicante** | Neblina naranja y azul petróleo (estilo Blade Runner). |
|  | **Sección 9** | Verde agua y blanco sobre pizarra (estilo Ghost in the Shell). Con el filtro de holograma de serie. |
|  | **Bosque** | Verdes musgo, cielo y tonos cálidos (estilo Ghibli). |
|  | **Andén** | Panel LED naranja de estación japonesa. |
| **Kawaii** | **Kawaii futurista** | Lavanda oscuro, rosa, menta y lila. Detalles ♡ ✧. |
|  | **Sakura** | Clara y suave, para fondo blanco. |
|  | **Alba rosa** | Clara de amanecer: crema, rosa viejo, lirio y pino (inspirada en Rosé Pine Dawn). |
| **Retro** | **Fósforo** | Monitor clásico de fósforo verde. Con el filtro de fósforo de serie. |
|  | **Ámbar** | Terminal ámbar de los 80, cálida para muchas horas. Con el filtro de fósforo de serie. |
|  | **Otoño retro** | Cálida y con poco azul, inspirada en Gruvbox: buena para la noche. |
|  | **Monokai** | La de los editores de siempre: verde, amarillo y rosa intensos sobre gris oliva. |
|  | **Trigo** | Papel crema con tinta tostada (inspirada en Gruvbox claro): pareja diurna de Otoño retro. |
| **Sobrias** | **Ártico** | Sobria con contraste: hielo, aurora y ámbar. |
|  | **Medianoche** | Azules y violetas suaves (estilo Tokyo Night). |
|  | **Vampiro** | Morado, rosa y verde sobre gris (estilo Dracula). |
|  | **Océano profundo** | Azul abisal con brillos aguamarina y coral. |
|  | **Grafito** | Gris carbón en vez de negro: no deslumbra al pasar de una ventana clara a la terminal. |
|  | **Solar oscuro** | La paleta clásica Solarized en oscuro: descansa la vista en turnos largos. |
|  | **Solar claro** | Solarized en claro: pareja de Solar oscuro (ideal en modo Auto). |
|  | **Moca** | Pasteles suaves sobre fondo oscuro, inspirada en Catppuccin Mocha. |
|  | **Fiordo** | Gris pizarra ártico con azules escarcha (inspirada en Nord): calma para turnos largos. |
|  | **Café con leche** | Clara y cremosa (inspirada en Catppuccin Latte): pareja diurna de Moca. |
|  | **Gran ola** | Tinta índigo, papel envejecido y azules de grabado japonés (inspirada en Kanagawa). |
|  | **4Cayetanus** | Para ivan con todo el cariño: negro cálido con los azules de GitHub (sale de un tema de NyaTerm). |
|  | **Taiga** | Verde bosque apagado con salvia, arena y musgo (inspirada en Everforest). |
| **Prácticas** | **Accesible** | Para daltonismo: bien en azul, mal en naranja. |
|  | **Alto contraste** | Blanco puro sobre negro y colores al máximo. |
|  | **Pro** | El perfil «Pro» de Terminal de macOS. |
|  | **Papel** | Clara y muy legible: oficinas con mucha luz, proyector o compartir pantalla. |
|  | **NOC** | Para pantallas de guardia: lo normal apagado y las alarmas saltando a la vista. |
|  | **Guardia ámbar** | Consola de NOC: ámbar sobre negro cálido, letra grande y estados inconfundibles. |
|  | **Guardia verde** | Consola de NOC: verde suave sobre negro, alarmas en rojo y avisos en ámbar. |
| **Corporativas** | **DIGI** | Azul DIGI Mobil (#1275B7) y el punto rojo del logo, sobre azul marino. |
|  | **Oracle** | Rojo Oracle (#C74634) sobre el gris cálido de Redwood (#312D2A). |
|  | **Cisco** | Azul Cisco (#049FD9) sobre azul noche, con los colores de estado de Cisco. |
|  | **Juniper** | Verde Juniper (#84B135) y lima (#CCDB2A) sobre gris pizarra. |
|  | **Huawei** | Rojo Huawei (#CF0A2C) y su negro (#232527). |
|  | **Ubuntu** | Naranja Ubuntu (#E95420) sobre berenjena (#300A24), como su terminal. |
| **Neon Glass** ✦ | **Neón Tokio** | Cristal índigo sobre la ciudad de noche: pestaña magenta, interfaces en cian y el brillo de NetDeck. |
|  | **Neón Ámbar** | Bruma ámbar de 2049 tras el cristal: naranja de farola, carteles turquesa y lluvia en el vidrio. |
|  | **Neón Ácido** | Verde ácido que gotea por el cristal: código en verde fósforo y lima sobre negro verdoso. |
|  | **Neón Ocaso** | Atardecer synthwave detrás del vidrio: violeta, rosa chicle, sol amarillo y rejilla cian. |
|  | **Neón Corpo** | Torre corporativa de cristal ahumado: rojo de alarma, cromo blanco y nada que sobre. |
|  | **Neón Hielo** | ICE: cortafuegos de cristal helado, azul glaciar y blanco escarcha sobre azul marino profundo. |
|  | **Neón Unidad** | Cristal morado de cabina, verde neón de arranque y avisos en naranja (estilo EVA-01). |
|  | **Neón Zaibatsu** | Cristal negro mate de sala de juntas: carmesí, blanco y rótulos en kanji (estilo Arasaka). |
|  | **Neón Nocturna** | Ciudad nocturna tras el vidrio: pestaña amarillo eléctrico, interfaces cian y rótulos rojos (estilo Night City). |
|  | **Neón Sección** | Holograma sobre pizarra: verde agua, blanco y gris azulado, vidrio fino (estilo Ghost in the Shell). Con el filtro de holograma de serie. |
| **Ordenadores clásicos** ✦ | **Terminal 3270** | Pantalla verde de mainframe, campos en cian y avisos en amarillo (estilo IBM 3270). Con el filtro de fósforo de serie. |
|  | **Comandante** | Paneles azules de DOS, texto cian y la barra de teclas de función (estilo Norton Commander). Con el filtro CRT de serie. |
|  | **Ocho bits** | Azul violáceo de 8 bits, texto lila y el READY. de siempre, con más contraste (estilo C64). Con el filtro CRT de serie. |
|  | **Banco de trabajo** | Escritorio azul, ventanas blancas y el naranja de los iconos (estilo Amiga Workbench). Con el filtro CRT de serie. |
| **Ciencia ficción** ✦ | **Puente de mando** | Bloques naranja, lila y azul pastel sobre negro (estilo LCARS de Star Trek). |
|  | **Nostromo** | Monitor de fósforo verde de la nave y avisos en ámbar (estilo Alien). Con el filtro de fósforo de serie. |
|  | **Imperio** | Gris acero, blanco de armadura y un único rojo imperial (estilo Star Wars). |
|  | **HAL** | Negro absoluto, blanco limpio y el ojo rojo que todo lo ve (estilo 2001). |
| **Centro de datos** ✦ | **Rack** | Chapa negra de armario y los LEDs de los equipos: verde enlace, ámbar actividad, rojo fallo. |
|  | **Fibra óptica** | Los colores de las fibras de un tubo (azul, naranja, verde, marrón, pizarra…) sobre azul noche (TIA-598). |
|  | **NORAD** | Pantallas de mando de la Guerra Fría: azul profundo, blanco y la alerta en DEFCON (estilo WarGames). |
|  | **Consola de rescate** | Para un ROMMON de madrugada: letra grande, blanco sobre negro y amarillo donde hay que mirar. |
| **Naturaleza** ✦ | **Aurora boreal oscura** | Noche polar: cortinas verdes y violetas sobre azul de hielo. |
|  | **Aurora boreal clara** | La misma aurora de día, sobre nieve: pareja de Aurora boreal oscura (ideal en modo Auto). |
|  | **Desierto oscuro** | Dunas de noche: arena tostada, brasas de hoguera y cielo turquesa. |
|  | **Desierto claro** | Arena al sol, terracota y sombra de palmera: pareja de Desierto oscuro (ideal en modo Auto). |
|  | **Volcán oscuro** | Roca negra y ríos de lava: naranja incandescente, azufre y ceniza. |
|  | **Volcán claro** | Ceniza clara y piedra pómez con la lava en los acentos: pareja de Volcán oscuro (ideal en modo Auto). |
|  | **Arrecife oscuro** | Mar profundo de noche: turquesa, coral y peces que brillan. |
|  | **Arrecife claro** | Agua clara de laguna, coral y arena: pareja de Arrecife oscuro (ideal en modo Auto). |
| **Videojuegos retro** ✦ | **Portátil verde** | Los verdes de la pantalla LCD, IPs en azul marino y «mal» en el morado de los botones (estilo Game Boy). Con el filtro LCD de serie. |
|  | **Laboratorio** | Paredes blancas de pruebas, portal naranja y portal azul (estilo Portal). |
|  | **Arcade** | Recreativa de los 80: negro, colores puros y la puntuación arriba. Con el filtro CRT de serie. |

</details>

## Requisitos y compatibilidad

- macOS Sequoia (15.0) o posterior.
- Windows 10 versión 2004 o posterior y Windows 11, de 64 bits (x64); lleva dentro su cliente OpenSSH. Más en la
  [guía de Windows](../windows/README.md#requisitos).
- Para compilar desde el código: Swift 6.2 o posterior (Xcode 26 o sus Command Line Tools, que piden macOS 15.6 o
  posterior). La app compilada funciona desde macOS 15.0.

## Instalación y primer uso en macOS 15 (Sequoia)

1. **Descarga** `Terminal-NetDeck.dmg` de la [última versión](https://github.com/Iljonis/Terminal-NetDeck/releases/latest).
2. **Ábrelo** y arrastra **Terminal NetDeck** a **Aplicaciones**.
3. **Autoriza la app una vez.** La app se distribuye con firma *ad hoc* y sin notarizar. El método recomendado es
   retirar el atributo de cuarentena desde Terminal:

   ```bash
   sudo xattr -cr "/Applications/Terminal NetDeck.app"
   ```

   > **Alternativa gráfica:** abre la app una vez y, tras el aviso de macOS, ve a **Ajustes del Sistema → Privacidad y
   > seguridad → Abrir igualmente**.

4. **Ábrela.** El asistente configura sesiones, tema, fuente, contraseñas y resaltado.

Las actualizaciones desde la propia app y las instalaciones con `./install.sh` no necesitan este paso.

Tus datos se quedan en tu Mac: la configuración en `~/Library/Application Support/Terminal NetDeck/`, las sesiones en
formato `ssh_config` y las contraseñas, sólo en el Llavero de macOS. Actualizar sólo sustituye la app: antes se copian
tus sesiones, `~/.ssh/config`, botones y listas en `~/Library/Application Support/Terminal NetDeck/copias/`, y si al
arrancar faltara el archivo de sesiones o su `Include`, la app los recupera sola.

![Asistente de bienvenida de Terminal NetDeck: importar el ssh_config, guardar contraseñas en el Llavero y elegir tema](capturas/asistente.png)

### Mantenerla al día

- **Desde la propia app.** Una vez al día comprueba en silencio si hay versión nueva. Si la hay, verás un aviso
  discreto en la barra de estado: pulsa **Actualizar ahora** y se descarga, se comprueba (sha256 publicado por GitHub y
  firma) y se vuelve a abrir con tus pestañas. Nunca se instala nada sin ese clic.
- **Desde el código, en un momento:**

  ```bash
  cd Terminal-NetDeck
  git pull
  ./actualizar.sh        # compila, sustituye la app y la reabre con tus pestañas
  ```

<details>
<summary><b>Instalar desde el código</b> (macOS 15.6+ y Swift 6.2)</summary>

```bash
xcode-select --install          # si no tienes Xcode ni las Command Line Tools
git clone https://github.com/Iljonis/Terminal-NetDeck.git
cd Terminal-NetDeck
./install.sh                    # compila y la instala en /Applications (o ~/Applications)
```

| Orden | Para qué |
|---|---|
| `./install.sh --usuario` | Instalarla en `~/Applications` |
| `./install.sh --dmg` | Crear `dist/Terminal-NetDeck.dmg` |
| `./install.sh --asistente` | Abrir el asistente sin instalar (para probarlo) |
| `./install.sh --fuente "Kode Mono"` | Instalar una fuente con Homebrew |
| `./desinstalar.sh [--todo]` | Quitar la app (`--todo`: también temas y ajustes; el Llavero no se toca) |

</details>

## Primeros pasos

1. **Abre la app.** El asistente te guía por las sesiones, el tema, la fuente, las contraseñas y el resaltado.
2. **Conéctate al momento** con ⌘K: escribe el nombre de una sesión o `tu.usuario@192.0.2.11`, directo o por un salto.
3. **Guarda tus equipos** en el gestor de sesiones (⇧⌘E), con carpetas y «Saltar por» para el bastión. Se guardan en
   formato `ssh_config`, en el archivo de la app, con un `Include` en tu `~/.ssh/config`:

   ```sshconfig
   # @grupo Core

   Host core-01
       # @clave Red principal
       HostName 192.0.2.11
       User tu.usuario
       ProxyJump bastion
   ```

   Así `ssh core-01` funciona también desde cualquier otra terminal. ¿Vienes de otro programa? **Importar de
   SecureCRT, MobaXterm, PuTTY, CSV…** las trae (sin contraseñas).
4. **Añade una contraseña** en Ajustes → Contraseñas → **Nueva…** (por ejemplo, «Red principal») y elígela en la sesión
   o en su carpeta. Se queda en el Llavero.
5. **Trabaja en varios a la vez:** ⇧⌘M activa MultiExec en las pestañas abiertas y ⇧⌘L lanza la misma orden en una
   lista de equipos.

## Atajos de teclado

| Atajo | Qué hace |
|---|---|
| ⌘K | Conectar (sesión o `usuario@equipo[:puerto]`, directo o por un salto) |
| ⌘T | Nueva terminal local |
| ⌘N | Nueva ventana |
| ⇧⌘W | Cerrar la ventana (pregunta si tiene conexiones y hay más ventanas) |
| ⌥⌘K | Abrir la sesión de inicio |
| ⇧⌘E | Gestor de sesiones |
| ⇧⌘L | Listas de equipos |
| ⇧⌘V | Pegado seguro |
| ⇧⌘M | MultiExec |
| ⌘1…⌘9 | Ir a la pestaña de ese número (⌘9, a la última) |
| ⇧⌘B | Explorador SFTP al lado del terminal |
| ⌘F / ⇧⌘F | Buscar en la salida / en todos los registros |
| ⌘+ / ⌘- / ⌘0 | Letra de la pestaña más grande / más pequeña / la de siempre (no cambia Ajustes) |
| Esc o ⌘. | Cortar cualquier secuencia automática |
| ⌥ + arrastrar | Selección rectangular (sólo esas columnas); ⌘C la copia |
| ⌘, | Ajustes |

## Seguridad y privacidad

- Contraseñas sólo en el Llavero, con la regla de usuario y de equipo, y 15 minutos sin escribirse sola la credencial
  por defecto tras un fallo.
- MultiExec y el pegado seguro sólo llegan a pestañas SSH/Telnet: nunca a una terminal local, SFTP o consola serie.
  Una línea sólo se reparte si la empiezas en el prompt del equipo, y sólo a las pestañas que están en el suyo: lo que
  escribes en una contraseña, passphrase, OTP o cualquier petición que no sea un prompt se queda en su pestaña. Si un
  equipo tiene un prompt raro, ponlo en el perfil de la sesión (`# @prompt`).
- Tus archivos (`ssh_config`, botones, listas) nunca se sobrescriben si no se pueden leer, con copia `.anterior` en cada
  guardado; carpetas y archivos de la app sólo para ti (0700/0600).
- Antes de cada actualización y de cada guardado de sesiones, copia fuera de `~/.config/netdeck`; un test comprueba en
  cada cambio que actualizar deja tus sesiones idénticas.
- Actualizaciones sólo de github.com, comprobadas con su sha256 y su firma, y nada se instala sin tu clic.
- Firma ad hoc con hardened runtime.
- Cada cambio pasa una comprobación de privacidad (nada personal en el código, la app ni el `.dmg`) y, cada semana,
  una auditoría de dependencias contra la base de vulnerabilidades OSV.dev.
- Los errores van a `~/Library/Application Support/Terminal NetDeck/logs/error.log` (Ayuda → Abrir el registro de
  errores), nunca con contraseñas.

¿Has encontrado un fallo de seguridad? No abras un issue público: sigue [SECURITY.md](../SECURITY.md).

## Preguntas frecuentes

<details>
<summary><b>¿Sirve como alternativa a SecureCRT o a MobaXterm en el Mac y en Windows?</b></summary>

Para el trabajo diario con equipos de red, sí: sesiones con carpetas y saltos, SSH, Telnet, consola serie, SFTP/FTP,
MultiExec, botones y resaltado de la salida. No tiene escritorio remoto ni un lenguaje de scripting como el de
SecureCRT; la [comparación](../README.md#comparación) lo detalla. Tus sesiones de
SecureCRT o MobaXterm se importan sin contraseñas.

</details>

<details>
<summary><b>¿Es gratis? ¿Recoge datos?</b></summary>

Sí, gratis y de código abierto (MIT), sin cuentas. No envía datos de uso: sólo consulta GitHub una vez al día para
ver si hay versión nueva, y eso se desactiva en Ajustes → General → Actualizaciones.

</details>

<details>
<summary><b>¿Por qué macOS avisa al abrirla la primera vez?</b></summary>

Porque se firma *ad hoc* y no está notarizada por Apple. Autorízala una vez como se explica en
[Instalación](#instalación-y-primer-uso-en-macos-15-sequoia); las actualizaciones desde la propia app ya no lo piden.
Si lo prefieres, compílala tú desde el código.

</details>

<details>
<summary><b>¿Respeta mi <code>~/.ssh/config</code>, mis claves y mi agente?</b></summary>

Sí. Usa el `ssh` de macOS, así que tus claves, `ssh-agent`, `known_hosts` y tus propios `Host` siguen funcionando. Sus
sesiones van en un archivo aparte, en el mismo formato, con un `Include` en tu `~/.ssh/config`, y nunca se sobrescribe
un archivo que no se pueda leer.

</details>

<details>
<summary><b>¿Puede bloquear mi cuenta de Active Directory?</b></summary>

Está hecha para evitarlo: una contraseña sólo se escribe sola para su usuario exacto y su equipo, y si la credencial
por defecto falla, no se vuelve a escribir sola en 15 minutos en ninguna pestaña. Las listas de equipos se paran al
primer rechazo.

</details>

<details>
<summary><b>¿Puedo traer mis sesiones de SecureCRT, MobaXterm o PuTTY?</b></summary>

Sí. En el gestor de sesiones, abre **Importar de SecureCRT, MobaXterm, PuTTY, CSV…**. Para MobaXterm puedes elegir
un `.mxtsessions` o una copia `.mobaconf` que incluya sesiones. También puedes importar desde electerm u otro `ssh_config`.
Se omiten las contraseñas y sólo se conservan las opciones SSH seguras.

</details>

<details>
<summary><b>¿Puedo hacer mi propio tema o quitar el efecto CRT?</b></summary>

Sí. Cambia los colores de cualquier tema en Ajustes, con vista previa y aviso de contraste, y guárdalo como tema
nuevo o expórtalo a un `.tema`. Los filtros de pantalla se cambian o se apagan desde Ajustes y desde el menú, y se
apagan con las opciones de accesibilidad del Mac.

</details>

<details>
<summary><b>¿Hay versión para Windows? ¿Funciona en un Mac con Intel o en Linux?</b></summary>

El `.dmg` es para Mac con Apple Silicon y macOS 15 o posterior. En un Mac con Intel puedes compilarla desde el código
con `./install.sh` (no se prueba en Intel). No hay versión para Linux.
Sí hay versión para Windows 10 (2004 o posterior) y Windows 11 x64 desde la 1.1.0: se descarga de la misma página
(ver [Windows](../windows/README.md)).

</details>

<details>
<summary><b>¿Cómo la desinstalo?</b></summary>

Arrastra la app a la Papelera. Tus sesiones siguen en formato `ssh_config` y tus contraseñas en el Llavero. Desde el
código, `./desinstalar.sh --todo` quita también los temas y los ajustes (el Llavero no se toca).

</details>

## Para desarrolladores

```bash
swift build
swift run TerminalNetDeck              # -idioma en: en inglés
./test.sh                              # privacidad + actualizar sin tocar tus datos + tests del núcleo
tools/capturas.sh                      # regenera docs/capturas con datos de ejemplo
tools/verificar_demo.sh                # pasada funcional en la demo antes de un commit o tag
```

| Módulo | Contenido |
|---|---|
| `NetDeckCore/Sessions` | `ssh_config`, saltos, `ssh -J`, telnet por el salto, importadores |
| `NetDeckCore/Security` | Llavero, askpass, regla de usuario, bloqueo compartido tras un fallo |
| `NetDeckCore/Remote` | SFTP y FTP, copias atómicas con MD5, servidor a servidor |
| `NetDeckCore/Productivity` | Pegado seguro, MultiExec, listas por salto, barra de botones |
| `NetDeckCore/Highlight` · `Themes` | Resaltado tipo ChromaTerm · formato `.tema` y catálogo |
| `NetDeckCore/Support` | Rutas, registros, actualizaciones, idiomas (`L("…")` + `Ingles.swift`) |
| `TerminalNetDeck` | La app (SwiftUI) |
| `Temas/` · `Resaltado/` | Catálogo de temas y reglas de resaltado |

Las convenciones del proyecto (textos traducibles, datos de ejemplo, contraseñas, seguridad) y cómo se trabaja con
agentes de revisión están en [CLAUDE.md](../CLAUDE.md). Los tests se ejecutan en GitHub Actions en cada push.
