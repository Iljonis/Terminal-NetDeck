<p align="center">
  <img src="docs/capturas/logo.png" width="128" height="128" alt="Logo de Terminal NetDeck">
</p>

<h1 align="center">Terminal NetDeck</h1>

<p align="center">
  <strong>El cliente SSH para macOS y Windows hecho para ingenieros de red.</strong><br>
  SSH, Telnet, SFTP/FTP y consola serie en una app nativa, gratuita y de código abierto.
</p>

<p align="center"><strong>Español</strong> · <a href="README.en.md">English</a></p>

<p align="center">
  <a href="https://github.com/Iljonis/Terminal-NetDeck/releases/latest"><img alt="Descargar para macOS" src="https://img.shields.io/badge/macOS-Terminal--NetDeck.dmg-ff2e88?style=for-the-badge&logo=apple&logoColor=white"></a>
  <a href="https://github.com/Iljonis/Terminal-NetDeck/releases/latest"><img alt="Descargar para Windows" src="https://img.shields.io/badge/Windows-Setup.exe-0078D4?style=for-the-badge&logo=windows&logoColor=white"></a>
</p>

<p align="center">
  <a href="https://github.com/Iljonis/Terminal-NetDeck/releases/latest"><img alt="versión" src="https://img.shields.io/github/v/release/Iljonis/Terminal-NetDeck?style=flat-square&label=versi%C3%B3n&color=ff2e88&labelColor=1b1b2f"></a>
  <a href="https://github.com/Iljonis/Terminal-NetDeck/releases"><img alt="descargas" src="https://img.shields.io/github/downloads/Iljonis/Terminal-NetDeck/total?style=flat-square&label=descargas&color=ff2e88&labelColor=1b1b2f"></a>
  <a href="https://github.com/Iljonis/Terminal-NetDeck/actions/workflows/tests.yml"><img alt="Tests" src="https://img.shields.io/github/actions/workflow/status/Iljonis/Terminal-NetDeck/tests.yml?branch=main&style=flat-square&label=tests&labelColor=1b1b2f"></a>
  <a href="LICENSE"><img alt="licencia: MIT" src="https://img.shields.io/badge/licencia-MIT-ff2e88?style=flat-square&labelColor=1b1b2f"></a>
</p>

<p align="center">
  <a href="#funciones">Funciones</a> · <a href="#instalación">Instalación</a> · <a href="#comparación">Comparación</a> ·
  <a href="docs/guia.md">Guía</a> · <a href="docs/guia.md#preguntas-frecuentes">Preguntas</a> · <a href="CHANGELOG.md">Cambios</a>
</p>

![Terminal NetDeck con el tema Liquid Glass: sesiones de routers y switches por carpetas, un salto por el bastión y la salida de un router Cisco resaltada en color](docs/capturas/portada-liquid-glass.png)

## Por qué Terminal NetDeck

Administrar una red es abrir veinte sesiones detrás de un bastión, escribir la misma contraseña una y otra vez y pegar
configuraciones con miedo a un `reload`. Terminal NetDeck junta todo eso en una app con una idea fija: **que nunca te
juegue una mala pasada.**

- **Tus sesiones son tuyas.** Están en formato `ssh_config`: `ssh core-01` funciona desde cualquier otra terminal.
- **Cada contraseña, a su sitio.** Vive en el Llavero (o en el Administrador de credenciales de Windows) y sólo se
  escribe sola para el usuario y el equipo que de verdad la piden.
- **Pregunta antes de romper algo.** Un `reload` o un `write erase` se confirma antes de pegarlo o de mandarlo a diez equipos.

## Funciones

| Función | Qué hace |
|---|---|
| 🔐 **Contraseñas con nombre** | Asignadas a sesiones, grupos o botones. Si la predeterminada falla, no se vuelve a escribir sola en 15 minutos, para no bloquear tu cuenta de Active Directory. |
| 🛡️ **Saltos y túneles** | `ProxyJump` encadenado con una sola conexión al bastión, y túneles locales, remotos y SOCKS. |
| ⚡ **MultiExec y pegado seguro** | Escribe en varias sesiones a la vez. Pega línea a línea esperando al prompt y se para ante un error. |
| 📂 **SFTP y FTP de dos paneles** | Junto al terminal, con copias comprobadas por MD5, edición remota y envío de servidor a servidor. |
| 🌈 **Resaltado de red** | Cisco, Juniper, Huawei, Nokia y Linux: interfaces, BGP, dBm, errores y syslog en color. |
| 🔌 **Consola serie y Telnet** | Con velocidad, paridad y BREAK, además de la terminal local. |
| 🧰 **Botones, macros y listas** | Órdenes con huecos y teclas F1–F12, grabación de macros y la misma orden en muchos equipos. |
| 🎨 **86 temas** | Con contraste comprobado, filtros CRT y LCD, y colores a tu gusto. |
| 📥 **Importación** | Desde SecureCRT, MobaXterm, PuTTY, electerm, CSV u otro `ssh_config`. |

<p align="center">
  <img src="docs/capturas/multiexec.png" width="49%" alt="MultiExec: vista dividida con tres sesiones SSH a switches, dos en el grupo y una excluida">
  <img src="docs/capturas/revisar-pegado.png" width="49%" alt="Revisar antes de pegar: cinco líneas de configuración con un reload marcado como orden peligrosa">
</p>
<p align="center">
  <img src="docs/capturas/neon-glass.png" width="49%" alt="Tema Neon Glass «Neón Tokio» sobre la salida resaltada de un router">
  <img src="docs/capturas/windows-portada.png" width="49%" alt="Terminal NetDeck en Windows 11 con el tema Liquid Glass">
</p>

Cada función, con detalle y más capturas, en la **[guía](docs/guia.md)**.

## Novedades de 1.2.5

- **En Windows, esta vez hay que instalarla a mano:** si usas la versión instalada, descarga el `…-Setup.exe` y ábrelo
  encima; no pierdes nada. El actualizador pedía una firma de pago que la app no tiene y no dejaba pasar ninguna versión.
  Ya está arreglado: desde la 1.2.5 se actualiza sola. La portable, como siempre.
- **La app de Windows, como la del Mac:** barra de menús, Ajustes, sesiones, contraseñas, túneles, macros, temas y
  asistente tienen las mismas pantallas, en el mismo sitio. Se abre con una portada para conectar o reabrir lo último.
- **SFTP y FTP dentro de la ventana de Windows:** en su pestaña o junto al terminal, con «Enviar a…», arrastrar y soltar y
  una tarjeta para comparar el MD5.
- **Conexiones más claras en Windows:** si se corta la sesión, Intro reconecta y Esc cierra. Cada pestaña enseña su
  estado, y la app avisa antes de cerrar con conexiones abiertas o si ha cambiado la clave de un equipo.
- **El terminal de Windows:** menú del clic derecho, ratón en vim, tmux y mc, y «Pegar» envía el texto entero después de
  revisarlo. Para ir línea a línea, «Pegado seguro…».
- **Un clic conecta:** las sesiones de la lista se abren con un solo clic, no con dos. En el Mac funciona a la primera
  aunque la app esté detrás de otra ventana.
- **Cada contraseña guardada lleva su usuario habitual:** al elegirla en un equipo sin usuario, lo rellena. Lo que tenías
  configurado se conserva.
- **El doble clic elige lo que esperas:** una IP, una interfaz, una MAC o una ruta enteras. Los separadores se cambian en
  Ajustes → Terminal.
- **Arreglos:** «Añadir las nuevas de serie» ya no cuelga Ajustes en el Mac, los túneles se enteran de que su ssh ha
  terminado, y renombrar por FTP, subir o copiar archivos ya no sustituye otro sin avisar.
- **Seguridad en Windows:** al copiar una carpeta al panel local o editar un archivo, un servidor malicioso ya no puede
  escribir fuera de la carpeta que has elegido.
- **Página web** en castellano e inglés: [iljonis.github.io/Terminal-NetDeck](https://iljonis.github.io/Terminal-NetDeck/).

Las versiones anteriores están en el [CHANGELOG](CHANGELOG.md).

## Instalación

Versión actual: **[v1.2.5](https://github.com/Iljonis/Terminal-NetDeck/releases/tag/v1.2.5)**

### macOS

Necesita macOS 15 o posterior y Apple Silicon.

1. Descarga [`Terminal-NetDeck.dmg`](https://github.com/Iljonis/Terminal-NetDeck/releases/latest) y arrastra la app a **Aplicaciones**.
2. Autorízala una vez, porque no está notarizada por Apple. Ábrela y ve a **Ajustes del Sistema → Privacidad y
   seguridad → Abrir igualmente**, o usa esta orden:

   ```bash
   sudo xattr -cr "/Applications/Terminal NetDeck.app"
   ```

3. Ábrela: el asistente configura sesiones, tema, contraseñas y resaltado.

### Windows

Necesita Windows 10 (2004) o Windows 11, de 64 bits (x64). En la [última versión](https://github.com/Iljonis/Terminal-NetDeck/releases/latest) tienes:

- **`…-Setup.exe`**, el instalador recomendado, y **`.msi`** para despliegues.
- **`…-portable-x64.zip`**, que no se instala ni pide ser administrador.

Llevan dentro todo lo que necesitan. Aún no están firmados, así que SmartScreen avisa al abrirlos. Más en la
[guía de Windows](windows/README.md).

### Desde el código

Con macOS 15.6 o posterior y Swift 6.2:

```bash
git clone https://github.com/Iljonis/Terminal-NetDeck.git
cd Terminal-NetDeck
./install.sh
```

La app avisa cuando hay una versión nueva y sólo la instala si pulsas **Actualizar ahora**.

## Comparación

| | Terminal NetDeck | SecureCRT | MobaXterm | iTerm2 | Royal TSX |
|---|:-:|:-:|:-:|:-:|:-:|
| Sistemas | macOS y Windows | macOS, Windows, Linux | Windows | macOS | macOS (Royal TS en Windows) |
| Precio | Gratis | De pago | Gratis (Home) y de pago (Pro) | Gratis | Gratis con límites y de pago |
| Código abierto | ✅ MIT | ❌ | ❌ | ✅ GPL | ❌ |
| Gestor de sesiones con carpetas | ✅ | ✅ | ✅ | ➖ perfiles | ✅ |
| Sesiones en tu `ssh_config` estándar | ✅ | ❌ formato propio | ❌ formato propio | ➖ no guarda sesiones | ❌ formato propio |
| Saltos y bastiones | ✅ `ProxyJump` | ✅ | ✅ | ➖ con `ssh -J` | ✅ |
| SSH y Telnet | ✅ | ✅ | ✅ | ➖ desde la shell | ✅ |
| Consola serie | ✅ | ✅ | ✅ | ➖ con `screen` o `cu` | ? |
| Explorador SFTP gráfico | ✅ SFTP y FTP | ➖ con SecureFX, aparte | ✅ | ❌ | ✅ |
| Escribir en varias sesiones a la vez | ✅ MultiExec | ✅ | ✅ MultiExec | ✅ | ? |
| Contraseñas en el Llavero de macOS | ✅ | ? | — | ✅ | ? |
| Resaltado de salida de red listo para usar | ✅ | ➖ palabras clave a mano | ? | ➖ triggers con regex | ? |
| Scripting | ➖ macros y botones | ✅ Python, VBScript… | ➖ macros | ✅ API de Python | ➖ tareas |
| Escritorio remoto (RDP, VNC) | ❌ | ➖ RDP, sólo en Windows | ✅ | ❌ | ✅ |

✅ incluido · ➖ en parte o de otra forma · ❌ no incluido · — no aplica · ? no lo hemos comprobado

Según lo que publica cada producto, a noviembre de 2026 y sin probar todas sus versiones. Si algo está mal o ha
cambiado, [abre un issue](https://github.com/Iljonis/Terminal-NetDeck/issues) y lo corregimos.

## Documentación

| Documento | Contenido |
|---|---|
| [Guía completa](docs/guia.md) | Funciones, [primeros pasos](docs/guia.md#primeros-pasos), [atajos](docs/guia.md#atajos-de-teclado) y [preguntas frecuentes](docs/guia.md#preguntas-frecuentes) |
| [Guía de Windows](windows/README.md) | Instalación, atajos, importación y compilación |
| [Seguridad y privacidad](docs/guia.md#seguridad-y-privacidad) | Qué hace la app con tus contraseñas y tus archivos; no envía datos de uso |
| [Cambios](CHANGELOG.md) | Todas las versiones (en inglés) |

## Hoja de ruta

- [ ] Firma de código del instalador de Windows, para que SmartScreen no avise.

¿Echas algo en falta? [Propón una función](https://github.com/Iljonis/Terminal-NetDeck/issues/new/choose).

## Contribuir

- **Errores y peticiones:** [abre un issue](https://github.com/Iljonis/Terminal-NetDeck/issues/new/choose), nunca con datos reales
  (usa `192.0.2.x`, `tu.usuario` o `core-01`).
- **Código:** lee [CONTRIBUTING.md](CONTRIBUTING.md), el [código de conducta](CODE_OF_CONDUCT.md) y el
  [mapa de módulos](docs/guia.md#para-desarrolladores).
- **Fallos de seguridad:** en privado, como explica [SECURITY.md](SECURITY.md).

¿Te ahorra tiempo en el día a día? Una ⭐ ayuda a que otros ingenieros de red la encuentren.

## Licencia

[MIT](LICENSE) © 2026 Jonay / Iljonis. Hecho con Swift 6.2, SwiftUI, WinUI 3 y [SwiftTerm](https://github.com/migueldeicaza/SwiftTerm).
Las licencias de las dependencias y la atribución de las paletas de color están en
[THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md), que también va dentro de la app.

<details>
<summary>Marcas</summary>

Cisco, Oracle, Juniper, Huawei, Nokia, DIGI, Ubuntu, Apple, macOS, Liquid Glass, Microsoft, Windows, SecureCRT,
SecureFX, MobaXterm, iTerm2, Royal TS, Royal TSX, PuTTY, IBM, Commodore, Amiga y el resto de nombres de empresas,
productos, obras o paletas que aparecen en este proyecto son marcas de sus respectivos propietarios. Se citan sólo
para describir combinaciones de colores, la compatibilidad (por ejemplo, «inspirada en», «estilo» o «importar de») o
para compararlas. Terminal NetDeck es un proyecto independiente: no está afiliado, patrocinado ni respaldado por
ninguno de ellos, y no incluye logotipos ni recursos oficiales suyos.

</details>
