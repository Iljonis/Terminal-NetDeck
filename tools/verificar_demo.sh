#!/bin/bash
# tools/verificar_demo.sh — pasada funcional en la DEMO antes de un commit o tag (ver CLAUDE.md): abre la app con datos
# de ejemplo (NETDECK_HOME temporal con tools/demo, nunca tus sesiones ni el Llavero) en cada pantalla principal
# (terminal, selección rectangular, explorador SFTP, pestañas, temas, resaltado, menús de clic derecho, ajustes) y guarda una captura de cada
# una. Falla si alguna no sale, si un clic derecho no abre menú o si el terminal no muestra la salida de ejemplo.
# Con permiso de grabación de pantalla para la Terminal, la captura es la de la pantalla (con el terminal tal cual se
# ve); sin él, la que hace la app de su ventana, donde SwiftTerm no sale. El menú de un clic derecho, la que hace la
# app de él («-menu.png»: el de la pantalla se cierra si la app deja de estar delante). Hay que mirarlas.
#   tools/verificar_demo.sh [carpeta]        → capturas en esa carpeta (si no, una temporal)
#   SOLO=explorador tools/verificar_demo.sh  → sólo los casos cuyo nombre contenga eso
#   SIN_PESTANAS=1 tools/verificar_demo.sh   → todo menos las dos baterías de pestañas (release.yml las pasa aparte)
set -uo pipefail
cd "$(dirname "$0")/.."
# (con pipefail, «swift build | grep error && exit 1» no salía nunca: el estado era el de swift build y se seguía con
# el binario anterior)
if [ -n "${NETDECK_QA_APP:-}" ]; then
  NETDECK_QA_BIN="$NETDECK_QA_APP/Contents/MacOS/TerminalNetDeck"
fi
if [ -z "${NETDECK_QA_BIN:-}" ]; then
if ! log=$(swift build --product TerminalNetDeck 2>&1); then echo "$log" | grep -E "error:" | head -20; echo "✗ no compila"; exit 1; fi
BIN="$(swift build --show-bin-path)/TerminalNetDeck"
else
  BIN="$NETDECK_QA_BIN"
fi
[ -x "$BIN" ] || { echo "✗ binario de QA inexistente: $BIN"; exit 1; }
VENTANA="$(mktemp -d "${TMPDIR:-/tmp}/netdeck-ventana.XXXX")/ventana"
swiftc -O tools/ventana.swift -o "$VENTANA" 2>/dev/null || VENTANA=""
OUT="${1:-$(mktemp -d "${TMPDIR:-/tmp}/netdeck-verificacion.XXXX")}"
mkdir -p "$OUT"
fallos=0

caso() {   # nombre idioma tema acción [clic x,y] [subcarpeta del explorador] [menú esperado: archivo|fondo]
  local nombre=$1 idioma=$2 tema=$3 accion=$4 clic=${5:-} sub=${6:-} menu=${7:-} casa png
  [ -n "${SOLO:-}" ] && [[ "$nombre" != *"$SOLO"* ]] && return
  casa=$(mktemp -d /tmp/netdeck-demo.XXXX)                      # (ruta corta: se ve en el explorador)
  cp -R tools/demo/. "$casa/"
  # (el editor sólo lista las del archivo propio de la app: ahí y con su Include, como en una instalación de verdad)
  if [[ $accion == settings:sesiones || $accion == sesion-nueva ]]; then
    mkdir -p "$casa/.config/netdeck" && mv "$casa/.ssh/config" "$casa/.config/netdeck/ssh_config"
    echo 'Include ~/.config/netdeck/ssh_config' > "$casa/.ssh/config"
  fi
  local bin="$BIN"
  if [ -n "${NETDECK_QA_APP:-}" ]; then
    mkdir -p "$casa/Applications"
    cp -R "$NETDECK_QA_APP" "$casa/Applications/Terminal NetDeck.app"
    bin="$casa/Applications/Terminal NetDeck.app/Contents/MacOS/TerminalNetDeck"
  fi
  png="$casa/captura.png"
  rm -f "$OUT/$nombre.png" "$OUT/$nombre-menu.png" "$OUT/$nombre-ventana.png"
  # (explorador: SFTP sin ssh ni red sobre una carpeta de ejemplo; con más archivos de los que caben, para el scroll)
  mkdir -p "$casa/ficheros/backups" "$casa/ficheros/firmware"
  for i in $(seq -w 1 30); do printf 'hostname sw-%s\n!\n' "$i" > "$casa/ficheros/sw-acceso-$i.cfg"; done
  printf 'backup\n' > "$casa/ficheros/backups/core-01-2026-10-14.cfg"
  dd if=/dev/zero of="$casa/ficheros/firmware/ios-xe-17.12.bin" bs=1024 count=512 2>/dev/null
  NETDECK_SFTP_SERVER=/usr/libexec/sftp-server NETDECK_SFTP_DIR="$casa/ficheros${sub:+/$sub}" \
  CFFIXED_USER_HOME="$casa" NETDECK_HOME="$casa" NETDECK_SAMPLES=1 NETDECK_SNAPSHOT="$png" NETDECK_SNAPSHOT_ACTION="$accion" \
  NETDECK_SNAPSHOT_CLICK="$clic" NETDECK_SNAPSHOT_BLOCK="${BLOQUE:-}" \
    "$bin" -idioma "$idioma" -themeID "$tema" -themeAuto NO -sshConfigPath "$casa/.ssh/config" -configured YES \
           -asistenteVisto YES -sidebarVisible "${LATERAL:-YES}" -buttonBar arriba -highlightEnabled YES -highlightSource app \
           -highlightDisabled '()' -highlightThemeColors YES ${FILTRO:+-screenFilter "$FILTRO" -screenFilterOn YES} -ndToolbarOcultos "${OCULTOS:-()}" \
           >"$OUT/$nombre-proceso.log" 2>&1 &
  local pid=$!
  for _ in $(seq 1 60); do [ -s "$png" ] && break; sleep 0.25; done
  sleep 0.3
  local win real=0
  # (sólo la ventana de la app, por su número: nunca un rectángulo de la pantalla, que podría llevar otras apps)
  win=$([ -n "$VENTANA" ] && "$VENTANA" "$pid")
  [[ $win =~ ^[0-9]+$ ]] && screencapture -x -o -l "$win" "$OUT/$nombre.png" 2>/dev/null && [ -s "$OUT/$nombre.png" ] && real=1
  [ $real = 0 ] && echo "  · $nombre: sin captura de pantalla (¿permiso de grabación para la Terminal?); va la de la app"
  kill "$pid" 2>/dev/null; wait "$pid" 2>/dev/null
  local ok=1
  if [ -s "$png" ]; then
    [ $real = 1 ] || cp "$png" "$OUT/$nombre.png"
    # (la 2.ª ventana: con clic, el menú que abre; sin clic, una hoja o un tooltip que esté a la vista, no un menú)
    local otra=ventana; [ -n "$clic" ] && otra=menu
    [ -s "$casa/captura-1.png" ] && cp "$casa/captura-1.png" "$OUT/$nombre-$otra.png"
    [ -n "$clic" ] && [ ! -s "$casa/captura-1.png" ] && { echo "✗ $nombre: el clic derecho no abre ningún menú"; ok=0; }
    # (el del archivo, con sus 8 filas, es mucho más alto que el del fondo de la lista, con 3: así se sabe cuál ha salido.
    # En proporción a la ventana: en una pantalla sin Retina las dos imágenes salen con la mitad de píxeles, y con un
    # tope fijo el del archivo, de 232 px, pasaba por el del fondo según en qué pantalla se abriera la ventana)
    if [ -n "$menu" ] && [ -s "$casa/captura-1.png" ]; then
      local alto ventana rel
      alto=$(sips -g pixelHeight "$casa/captura-1.png" | awk '/pixelHeight/ {print $2}')
      ventana=$(sips -g pixelHeight "$png" | awk '/pixelHeight/ {print $2}')
      rel=$((alto * 1000 / ventana))                             # (archivo ≈ 270 ‰, fondo ≈ 100 ‰)
      [ "$menu" = archivo ] && [ "$rel" -lt 175 ] && { echo "✗ $nombre: sale el menú del fondo, no el del archivo"; ok=0; }
      [ "$menu" = fondo ] && [ "$rel" -ge 175 ] && { echo "✗ $nombre: sale el menú de un archivo, no el del fondo"; ok=0; }
    fi
  else
    echo "✗ $nombre: sin captura (¿la app no arranca?)"; ok=0
  fi
  if [ "$accion" = terminal ]; then
    cp "$png.txt" "$OUT/$nombre.txt" 2>/dev/null
    for t in "GigabitEthernet0/0/0" "file-fl.cfg" "fi fl ffi ffl" "configuración"; do
      grep -qF "$t" "$png.txt" 2>/dev/null || { echo "✗ $nombre: el terminal no muestra «${t}»"; ok=0; }
    done
    # (el resaltado, tal como sale hacia el terminal: «up» y «down» con color, y distintos; las IPs también)
    cp "$png.resaltado.txt" "$OUT/$nombre.resaltado.txt" 2>/dev/null
    local r
    r=$(python3 -I - "$png.resaltado.txt" <<'PY' 2>&1
import re, sys
try: data = open(sys.argv[1], encoding="utf-8", errors="replace").read()
except OSError: print("sin salida del resaltado"); sys.exit()
def color(word):                     # la última secuencia SGR antes de la palabra, en su misma línea
    for line in data.split("\n"):
        m = re.search(r"((?:\x1b\[[0-9;]*m)+)" + re.escape(word) + r"(?![\w.])", line)
        if m: return m.group(1)
    return None
up, down, ip = color("up"), color("down"), color("192.0.2.11")
fallos = []
if not up or not down or up == down: fallos.append(f"up/down sin resaltar o iguales (up={up!r} down={down!r})")
if not ip: fallos.append("la IP 192.0.2.11 sin resaltar")
print("; ".join(fallos))
PY
)
    [ -n "$r" ] && { echo "✗ $nombre: $r"; ok=0; }
    # (⌥ + arrastrar: sólo la columna de las IP; y la 1.ª fila, la misma celda de partida que la selección de SwiftTerm)
    if [ -n "${BLOQUE:-}" ]; then
      cp "$png.bloque.txt" "$OUT/$nombre.bloque.txt" 2>/dev/null
      [ "$(cat "$png.bloque.txt" 2>/dev/null)" = "$(printf 'IP-Address\n192.0.2.11\n198.51.100.1\n203.0.113.5')" ] \
        || { echo "✗ $nombre: la selección rectangular no es la columna de las IP: «$(tr '\n' '|' < "$png.bloque.txt" 2>/dev/null)»"; ok=0; }
      [[ "$(cat "$png.linea.txt" 2>/dev/null)" == IP-Address* ]] \
        || { echo "✗ $nombre: la celda de la app no es la de SwiftTerm («$(cat "$png.linea.txt" 2>/dev/null)»)"; ok=0; }
      [ "$(cat "$png.palabra.txt" 2>/dev/null)" = "2001:db8::1/64" ] \
        || { echo "✗ $nombre: el doble clic no elige la IPv6 entera («$(cat "$png.palabra.txt" 2>/dev/null)»)"; ok=0; }
    fi
  fi
  if [ "$accion" = "espacios:verificar" ]; then
    cp "$png.espacios.txt" "$OUT/$nombre.espacios.txt" 2>/dev/null
    grep -q '^OK espacios:' "$png.espacios.txt" 2>/dev/null || { echo "✗ $nombre: falla el flujo de espacios"; ok=0; }
  fi
  if [ "$ok" = 0 ]; then
    local errores="$casa/Library/Application Support/Terminal NetDeck/logs/error.log"
    [ ! -f "$errores" ] || cp "$errores" "$OUT/$nombre-error.log"
  fi
  [ $ok = 1 ] && echo "✓ $nombre" || fallos=$((fallos + 1))
  rm -rf "$casa"
}

# Los clics y arrastres se prueban sobre EL MISMO ejecutable; el informe ausente o incompleto bloquea la demo.
if [ -z "${SIN_PESTANAS:-}" ] && [[ pestanas-interaccion == *"${SOLO:-}"* ]]; then
  NETDECK_QA_BIN="$BIN" tools/verificar_pestanas.sh "$OUT" || fallos=$((fallos + 1))
fi
# (y con el tema de cristal: en macOS 26 las pestañas y los botones llevan Liquid Glass, y se tienen que poder pulsar,
# cerrar y arrastrar igual; los mismos puntos, que salen de los marcos de la barra)
if [ -z "${SIN_PESTANAS:-}" ] && [[ pestanas-cristal == *"${SOLO:-}"* ]]; then
  TEMA=liquid-glass NOMBRE=pestanas-cristal NETDECK_QA_BIN="$BIN" tools/verificar_pestanas.sh "$OUT" || fallos=$((fallos + 1))
fi
# (Liquid Glass en macOS 26: barra, pestañas, el menú «+» y el aviso de cristal; el terminal, nunca)
caso cristal-portada       es liquid-glass       ""
caso cristal-claro-portada en liquid-glass-claro ""
caso cristal-terminal      es liquid-glass       terminal
caso cristal-claro-terminal es liquid-glass-claro terminal
caso cristal-pestanas      es liquid-glass       "pestañas:12"
caso cristal-nuevo         es liquid-glass       nuevo
caso cristal-claro-nuevo   en liquid-glass-claro nuevo

caso portada               es neo-tokyo     ""
caso portada-en            en neo-tokyo     ""
caso terminal-mobaxterm    es mobaxterm-net terminal
caso terminal-neo-tokyo    es neo-tokyo     terminal
caso terminal-papel        es papel         terminal
BLOQUE=1,23,4,35 caso terminal-bloque es neo-tokyo terminal
# (filtros de pantalla, forzados con FILTRO=…: el texto se tiene que leer igual y la selección, verse; el tema de cada
# uno si ya está en el catálogo y, si no, uno parecido)
tema_o() { [ -f "Temas/$1.tema" ] && echo "$1" || echo "$2"; }
FILTRO=lcd caso filtro-lcd es "$(tema_o portatil-verde guardia-verde)" terminal
FILTRO=crt caso filtro-crt es "$(tema_o terminal-3270 neo-tokyo)" terminal
caso pestanas              es neo-tokyo     "pestañas:12"
caso explorador            es mobaxterm-net explorador
caso explorador-vista      es neo-tokyo     explorador:vista
caso explorador-md5        es neo-tokyo     explorador:md5
caso explorador-local      es neo-tokyo     explorador:local
# (sin la lista de sesiones: en los 1024 px de GitHub, cada mitad mide unos 509, como en un Mac pequeño. «<false/>» y no
# «NO», que en la línea de órdenes es un texto y la app lo toma por no puesto)
LATERAL='<false/>' caso explorador-local-vista es neo-tokyo explorador:local-vista
caso panel-sftp            es neo-tokyo     panel-sftp
caso macros                es neo-tokyo     macros
caso macros-en             en neo-tokyo     macros
caso tuneles               es neo-tokyo     tuneles
caso espacios              es neo-tokyo     espacios:verificar
caso espacios-en           en neo-tokyo     espacios:verificar
caso sesion-nueva          es neo-tokyo     sesion-nueva
caso ajustes-sesiones      es neo-tokyo     settings:sesiones
caso ajustes-general       en neo-tokyo     settings:general
# (barra superior: por defecto todo visible, aunque tus ajustes reales tengan algo oculto: el binario sin .app lee los de TerminalNetDeck; reducida: los ids ocultos van como en Ajustes → General; con pestañas, para ver que se encogen las pestañas, no los botones)
OCULTOS='(Macros,Tuneles,DividirTerminal,Llavero,MultiExec,Espacios)' caso barra-reducida es neo-tokyo "pestañas:12"
OCULTOS='(NuevaLocal,PegarSeguro,Macros,Tuneles,DividirTerminal,Llavero,MultiExec,BuscarTerminal,Espacios,ExploradorSFTP,MostrarSesiones)' caso barra-minima-en en neo-tokyo ""
caso ajustes-contrasenas   es neo-tokyo     settings:contraseñas
caso ajustes-credencial    es neo-tokyo     settings:credencial
caso password-selector     es neo-tokyo     password-selector
caso password-selector-en  en papel         password-selector
caso credencial-bloqueada     es neo-tokyo credencial-bloqueada
caso credencial-bloqueada-en  en papel     credencial-bloqueada
caso ajustes-terminal      es neo-tokyo     settings:terminal
caso ajustes-pegar         en papel         settings:terminal:pegar
caso pegar-revision        es neo-tokyo     pegar
caso pegar-revision-en     en papel         pegar
caso ajustes-temas         es neo-tokyo     settings:temas
caso ajustes-resaltado     es neo-tokyo     settings:resaltado
caso ajustes-botones       es neo-tokyo     settings:botones
caso asistente             es neo-tokyo     setup:0
caso buscar-registros      es neo-tokyo     buscar-registros
caso buscar-registros-en   en papel         "buscar-registros:aa:bb:cc:dd:ee:ff"
# (menús de clic derecho: puntos de la ventana, desde arriba a la izquierda; «fila-cortada», la última, que asoma a
# medias por abajo: con «y» negativa, desde abajo, porque la ventana mide 1512×860 aquí y 1024×674 en GitHub Actions;
# «fondo-lista», la zona vacía de una carpeta con un solo archivo)
caso menu-archivo          es neo-tokyo     explorador "${CLIC_ARCHIVO:-700,300}" ""       archivo
caso menu-fila-cortada     es neo-tokyo     explorador "${CLIC_CORTADA:-700,-54}" ""       archivo
caso menu-fondo-lista      es neo-tokyo     explorador "${CLIC_FONDO:-700,600}"   firmware fondo
caso menu-pestana          es neo-tokyo     "pestañas:3" "${CLIC_PESTANA:-330,20}"
caso menu-sesion           es neo-tokyo     "" "${CLIC_SESION:-90,208}"

echo "Capturas: $OUT"
[ $fallos = 0 ] && echo "✓ demo: todo responde (mira las capturas)" || { echo "✗ demo: $fallos caso(s) con fallos"; exit 1; }
