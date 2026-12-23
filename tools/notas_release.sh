#!/bin/bash
# Notas de la Release: las novedades de esa versión de README.md y README.en.md y la tabla de descargas. Falla si falta
# alguna de las dos, para que no salga una versión sin explicar.
#   tools/notas_release.sh 1.2.5 [v1.2.4]   → con la etiqueta anterior, añade el enlace a los cambios
set -euo pipefail
cd "$(dirname "$0")/.."
V=${1:?Indica la versión, p. ej. 1.2.5}
anterior=${2:-}
REPO="https://github.com/${GITHUB_REPOSITORY:-Iljonis/Terminal-NetDeck}"

seccion() {   # archivo título → el texto entre ese «## título» y el siguiente «## »
  local texto
  texto=$(awk -v t="## $2" '/^## /{dentro = ($0 == t); next} dentro' "$1")
  [[ $texto == *[![:space:]]* ]] || { echo "✗ $1 no tiene la sección «$2» o está vacía" >&2; return 1; }
  printf '%s\n' "${texto//](CHANGELOG.md)/]($REPO/blob/main/CHANGELOG.md)}"    # (en la Release, un enlace relativo no llega)
}
es=$(seccion README.md "Novedades de $V")
en=$(seccion README.en.md "New in $V")

cat <<NOTAS
## Novedades

$es

## Descargas · Downloads

| Sistema · System | Archivo · File |
|---|---|
| macOS 15+ (Apple Silicon) | \`Terminal-NetDeck.dmg\` |
| Windows 10/11 x64, instalador · installer | \`Terminal-NetDeck-$V-Setup.exe\` (\`.msi\`) |
| Windows 10/11 x64, portable | \`Terminal-NetDeck-$V-portable-x64.zip\` |

Cada archivo lleva su \`.sha256\`. Los de Windows se suben unos minutos después que el del Mac. Primera apertura:
[guía de instalación]($REPO#readme).

---

## What's new

$en

Every file comes with its \`.sha256\`. Windows files are uploaded a few minutes after the Mac one. First launch:
[installation guide]($REPO/blob/main/README.en.md).
NOTAS
[ -z "$anterior" ] || printf '\n**Cambios · Changes**: %s\n' "$REPO/compare/$anterior...v$V"
