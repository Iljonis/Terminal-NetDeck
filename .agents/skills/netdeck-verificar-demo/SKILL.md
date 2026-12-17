---
name: netdeck-verificar-demo
description: "Use in Terminal NetDeck before finishing, merging or tagging a change, or for any final test report (verificación, demo, capturas, «pasa la demo»): the mandatory demo pass on GitHub for macOS and Windows (never on the author's Mac), how to read its screenshots, the known flaky cases and the report the author expects"
---

# Verificación integral en demo (Terminal NetDeck)

Obligatoria antes de dar un cambio por terminado, de fusionarlo o de etiquetar (CLAUDE.md). **Se pasa en GitHub, nunca en
el Mac del autor** (petición suya, 2026-12-16): no lances `tools/verificar_demo.sh` ni abras la app aquí.

## Pasos

1. `./test.sh` (privacidad, prueba de actualización y tests del núcleo) antes del commit. Guarda el resumen.
2. Sube la rama (cuando el autor haya pedido el commit). Corren solas:
   - **Demo macOS** (`.github/workflows/demo.yml`): `tools/verificar_demo.sh` en `macos-26`; artefacto `demo-mac`.
   - **Demo de Windows** (ramas `windows/*`, job «probar-interfaz» de `windows-release.yml`):
     `windows/scripts/verificar-demo.ps1`, los mismos casos; artefacto `demo-windows` y tabla en el resumen del run.
   - Sin subir nada nuevo: `gh workflow run demo.yml --ref <rama>`.
3. Espera con `gh run watch <id> --exit-status` en segundo plano y baja las capturas a una carpeta nueva:
   `gh run download <id> -n demo-mac -D <carpeta>` (pide permiso al autor si no lo ha dado ya).
4. **Mira las capturas con Read**, no basta con «✓». Como mínimo:
   - `portada`, `portada-en`: barra lateral, pestañas, barra de botones; textos en castellano / inglés, sin claves.
   - `terminal-*` (mobaxterm-net, neo-tokyo, papel): la salida de `tools/demo/salida.txt` resaltada y legible en
     tema oscuro y claro (up ≠ down, IPs).
   - `explorador*`, `panel-sftp`, `menu-*`: lista con scroll, menú del archivo frente al del fondo.
   - `pestanas`, `menu-pestana`: 12 pestañas visibles, ninguna aplastada; menú de clic derecho.
   - `ajustes-*`, `password-selector*`, `asistente`, `macros*`, `tuneles`, `espacios*`: nada cortado ni sin traducir.
   - Si sale «sin captura de pantalla (¿permiso de grabación…?)», la captura es la de la app y SwiftTerm no aparece:
     el terminal sólo se ve en `*.txt`/`*.resaltado.txt`. Dilo en el informe.
   - En Windows, los casos «NO EXISTE» son huecos de la app, no fallos: dilos en el informe.
5. Si hiciste un `.dmg`: `tools/privacidad.sh --binario`. La versión sin `--binario` ya la ejecuta `./test.sh`.

## Si un caso falla
- «✗ … sin captura (¿la app no arranca?)»: mira el paso «Demo» del run antes de tocar nada.
- «el terminal no muestra…» o «up/down sin resaltar»: compara `*.txt` con `*.resaltado.txt`. Si el texto está pero
  sin color, el fallo está en el resaltado o en el tema, no en el terminal.
- Un menú de clic derecho que no sale o que sale el equivocado: casi siempre son las coordenadas (`CLIC_*`) frente al
  tamaño de la ventana. No muevas el clic para que el test pase sin entender por qué ha cambiado la interfaz.
- NUNCA des por buena una captura que no has abierto, ni hagas el commit con un ✗ que no esté explicado en el informe.

## Casos inestables conocidos

- `pestañas` y `reabrir en sus ventanas` (SnapshotDrags) fallan a veces: un `gh run rerun <id> --failed` suele
  pasar. Si fallan dos veces seguidas, es un fallo real: no reintentes más, arréglalo.
- En la CI la pantalla es de 1024 px: clics y ventanas de los tests no deben tapar los puntos de arrastre ni caer fuera
  (pasó con `menu-fila-cortada`).

## Informe (formato que pide el autor)

```
Problemas detectados: …          (caso y captura, o «ninguno»)
Arreglos aplicados:   …          (archivo:línea)
./test.sh:            ✓ N tests  / ✗ cuáles
tools/privacidad.sh:  ✓ / ✗
Demo macOS:           ✓ / ✗ cuáles (run …; capturas revisadas: …); inestables reintentados: …
Demo Windows:         ✓ / ✗ cuáles / NO EXISTE cuáles (run …)
```

No des el cambio por terminado sin haber enseñado este informe.
