# Agentes y skills (detalle)

Léelo antes de encargar trabajo a un agente o de fusionar su rama.

## Orquestador (siempre, regla del autor del 2026-12-25)
La sesión principal orquesta: decide, reparte, comprueba y firma. Ella sólo hace lo que se resuelve en pocas llamadas.
1. **Leer:** `Explore`, para toda lectura o búsqueda amplia. Devuelve conclusiones con archivo:línea.
2. **Decidir:** la sesión principal, con lo que ha vuelto. Si hay algo de gusto (un diseño), se enseña antes de escribirlo.
3. **Escribir:** `netdeck-implementador`. Dos a la vez sólo si no comparten archivos.
4. **Comprobar:** `vigilante`, siempre que un agente haya escrito código, y el revisor que toque de la tabla. Si devuelve el
   trabajo, una segunda vuelta al que lo escribió; si vuelve a fallar, se para y se le cuenta al autor.

`Explore` y `vigilante` son agentes del autor (`~/.claude/agents`, fuera del repo). Con Codex, un agente nuevo de sólo
lectura que no haya escrito el cambio.

## Agentes
Los de este proyecto están en `.claude/agents/` (Claude) y `.codex/agents/` (Codex) y conocen ya las reglas. Los de
ECC (plugin) se usan para auditorías de sólo lectura.

| Agente | Para qué | Cómo |
|---|---|---|
| `netdeck-implementador` | Funciones nuevas o cambios grandes | En `isolation: worktree`. Deja su trabajo en una rama con commits; luego se revisa y se fusiona a `main` |
| `netdeck-auditor` | Revisar un cambio: errores, seguridad y estabilidad con las reglas de la raíz | Sólo lectura; informe con archivo:línea y arreglo |
| `netdeck-revisor-ui` | Interfaz: SwiftUI, puente con AppKit, accesibilidad, macOS Tahoe y Liquid Glass (skills `swiftui-pro`, `appkit-swiftui-bridge`, `ui-review-tahoe`) | Sólo lectura; puede hacer capturas de demo |
| `netdeck-revisor-red` | Resaltado, órdenes peligrosas del pegado y MultiExec, detección de prompts, con salidas reales de cada fabricante (skills de red de ECC) | Sólo lectura; prueba las reglas en un banco temporal |
| `netdeck-depurador` | Fallos, tests inestables y casos de demo que fallan: reproducir, demostrar la causa y arreglar con un test (skill `systematic-debugging`) | En `isolation: worktree` si va a arreglar; «sólo investigar» si no |
| `ecc:security-reviewer` | Secretos, datos personales, Llavero, inyección de órdenes, actualizaciones, scripts | Sólo lectura, antes de cada versión |
| `ecc:code-reviewer` | Errores reales en el diff (`git diff <base>..HEAD`) | Sólo lectura |
| `ecc:silent-failure-hunter` | Errores tragados, pérdida de datos, procesos bloqueados | Sólo lectura |
| `ecc:performance-optimizer` | Fugas de memoria, congelaciones del hilo principal, CPU | Sólo lectura |
| `ecc:swift-reviewer` · `ecc:swift-build-resolver` | Revisión idiomática de Swift · arreglar compilaciones rotas | Según haga falta |
| `ecc:opensource-sanitizer` | Comprobar que el repo público no lleva nada privado | Antes de publicar una versión |

Cómo se trabaja con ellos:
1. Encargo preciso: qué archivos tocar, qué reglas aplican y qué no tocar si hay otro trabajo en paralelo.
2. La implementación, en una worktree. Si dos agentes tocan `Ingles.swift` o los mismos archivos de Ajustes, mejor uno
   detrás del otro. Al fusionar, los conflictos de «añadidos al final» se resuelven quedándose con los dos lados.
3. Revisión del diff antes de fusionar, sobre todo de contraseñas, MultiExec, archivos del usuario y textos sin
   traducir.
4. Tras fusionar, `swift build` y `./test.sh` en verde. Si hay interfaz nueva, una captura con un `NETDECK_HOME` de
   ejemplo.
5. Una pasada de `netdeck-auditor` o de los agentes de ECC. Se arreglan los hallazgos reales y se descartan, con su
   motivo, los que no lo son. Con Claude, al recibir esos informes (o los de Codex), la skill `receiving-code-review`:
   cada hallazgo se comprueba en el código antes de aplicarlo.

## Skills
Las del proyecto están en `.agents/skills/` (Codex, en el repo) y, con el mismo contenido, en `.claude/skills/`
(Claude, local: el `.gitignore` global del autor excluye `.claude/`). Si cambias una, copia el archivo a la otra.
- `terminal-netdeck-patterns`: mapa, archivos que cambian juntos y reglas aprendidas de regresiones (contraseñas, ratón,
  tests en la CI).
- `netdeck-verificar-demo`: antes de un commit o un tag.
- `netdeck-publicar`: versión, tag y Release.
- `netdeck-texto-visible`: `L("…")` e `Ingles.swift`.
- `netdeck-run`: arrancar la app y hacer capturas con datos de demo.
- `graphify`: el mapa del código, para encontrar algo sin leerlo todo (`comandos.md`). Es de terceros (Apache-2.0): no se
  edita a mano, la pone su instalador.

De ECC, cuando el trabajo lo pida:
- `swiftui-patterns`: vistas y `@Observable`.
- `swift-protocol-di-testing`: tests sin Llavero, ssh ni red.
- `swift-actor-persistence`: estado compartido y archivos.
- `cisco-ios-patterns`, `network-config-validation` y `network-interface-health`: reglas de resaltado y órdenes
  peligrosas del pegado seguro.
- `accessibility`: contraste de los temas y VoiceOver.
- `security-review`: contraseñas, askpass, actualizaciones.
- `liquid-glass-design`: está escrita para iOS 26; en macOS, sólo tras `if #available(macOS 26, *)`.

Instaladas para el usuario (`~/.claude/skills`, no en el repo), si están:
- `swiftui-pro` (twostraws): revisión de SwiftUI moderna, rendimiento, accesibilidad y localización.
- `appkit-swiftui-bridge` y `ui-review-tahoe` (rshankras): puente AppKit-SwiftUI (SwiftTerm, `NSPanel`, monitores
  de ratón) y revisión de interfaz para macOS Tahoe (HIG, Liquid Glass).
- `systematic-debugging` y `receiving-code-review` (obra/superpowers): buscar la causa antes de arreglar, y comprobar
  cada hallazgo de una revisión (de Codex o del auditor) antes de aplicarlo.