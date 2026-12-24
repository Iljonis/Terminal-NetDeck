#!/bin/bash
# test_paridad.sh — tools/comprobar_paridad.sh en una carpeta temporal: falla con una función de 6 o más líneas con el mismo
# cuerpo en Sources/TerminalNetDeck y en windows/Desktop/Sources (aunque cambien los espacios), deja pasar las que sólo
# comparten nombre, las cortas y las de tools/paridad_permitidos.txt. Falla también con una suite que un #if deja fuera de
# Windows sin su motivo al lado. Lo lanza ./test.sh.
set -uo pipefail
cd "$(dirname "$0")/.."
raiz=$(mktemp -d)
trap 'rm -rf "$raiz"' EXIT
fallos=0
mal() { echo "✗ test_paridad: $*"; fallos=$((fallos + 1)); }

mkdir -p "$raiz/Sources/TerminalNetDeck" "$raiz/windows/Desktop/Sources/NetDeckWindows" "$raiz/tools"
cat > "$raiz/Sources/TerminalNetDeck/A.swift" <<'SW'
struct A {
    func patron(_ q: String) -> String? {
        let hex = q.lowercased()
        guard hex.count == 12 else { return nil }
        let c = Array(hex)
        let a = String(c[0...1])
        return a
    }
    func corta() { print("a") }
    func parecida() {
        let x = 1
        let y = 2
        let z = 3
        print(x + y + z)
        print("mac")
    }
}
SW
cat > "$raiz/windows/Desktop/Sources/NetDeckWindows/B.swift" <<'SW'
final class B {
    func patron(_ q: String) -> String? {
        let hex   = q.lowercased()
        guard hex.count == 12 else { return nil }
        let c = Array(hex)
        let a = String(c[0...1])
        return a
    }
    func corta() { print("a") }
    func parecida() {
        let x = 1
        let y = 2
        let z = 3
        print(x + y + z)
        print("windows")
    }
}
SW
comprobar() { NETDECK_PARIDAD_RAIZ="$raiz" tools/comprobar_paridad.sh >"$raiz/salida" 2>&1; }

comprobar && mal "no detecta una función copiada entre Mac y Windows"
grep -q "patron" "$raiz/salida" || mal "no dice qué función está copiada"
grep -q "parecida\|corta" "$raiz/salida" && mal "da por copiadas funciones distintas o cortas: $(cat "$raiz/salida")"

printf 'patron  # motivo de la excepción\n' > "$raiz/tools/paridad_permitidos.txt"
comprobar || mal "no respeta tools/paridad_permitidos.txt: $(cat "$raiz/salida")"
rm "$raiz/tools/paridad_permitidos.txt"

sed -i.bak 's/hex.count == 12/hex.count == 13/' "$raiz/windows/Desktop/Sources/NetDeckWindows/B.swift"
comprobar || mal "no pasa cuando las dos funciones ya difieren: $(cat "$raiz/salida")"
grep -q "sin lógica copiada" "$raiz/salida" || mal "no dice que está todo en orden"

# (una suite que un #if deja fuera de Windows: con su motivo pasa; sin él falla y dice dónde, lleve @Suite o no)
mkdir "$raiz/Tests"
suite() { printf '%s\n' "$@" > "$raiz/Tests/STests.swift"; }
suite 'import Testing' '#if os(Windows)' '@Suite struct W { @Test func w() {} }' '#endif' \
      '#if canImport(Darwin)' 'import Darwin' '#endif' '#if !os(Windows)   // (sockets de Darwin)' '@Suite struct M {' \
      '    @Test func m() {}' '}' '#endif' '@Suite struct T {' '#if DEBUG' '    @Test func t() {}' '#endif' '}'
comprobar || mal "no deja pasar una suite fuera de Windows con su motivo: $(cat "$raiz/salida")"
suite 'import Testing' '#if canImport(AppKit)' '#if DEBUG' 'import AppKit' '#endif' 'struct M {' '    @Test func m() {}' '}' '#endif'
comprobar && mal "no detecta una suite fuera de Windows sin motivo"
grep -q "Tests/STests.swift:2 " "$raiz/salida" || mal "no dice qué #if deja fuera la suite: $(cat "$raiz/salida")"
suite '#if os(Windows)' '@Suite struct W {}' '#else' '@Suite struct M {}' '#endif'
comprobar && mal "no detecta una suite en el #else de Windows"

[ "$fallos" = 0 ] && echo "✓ Paridad revisa lo copiado entre Mac y Windows, deja pasar lo distinto, respeta sus excepciones y pide el motivo de cada suite fuera"
exit $((fallos > 0))
