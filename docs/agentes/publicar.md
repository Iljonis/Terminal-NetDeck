# Publicar una versión (detalle)

Léelo antes de cambiar el número de versión, etiquetar o publicar. Con Claude, la skill `netdeck-publicar` añade el
seguimiento de la Release y qué hacer si falla.

**OBLIGATORIO en cada cambio de versión:** antes de etiquetar o publicar, actualiza `README.md`, `README.en.md`,
`install.sh` y cualquier otro archivo de documentación o script que lleve el número de versión actual. Compruébalo con
`grep -rnE "v?[0-9]+\.[0-9]+\.[0-9]+" README*.md install.sh docs tools`: ninguno puede quedarse en la versión anterior.

1. Sube `VERSION` en `install.sh`, «Versión actual» en `README.md` y «Current version» en `README.en.md`. Los README
   sólo llevan las novedades de la versión actual («Novedades de X.Y.Z» / «New in X.Y.Z», que sustituyen a las de la
   anterior); el detalle de cada función va en `docs/guia.md` y `docs/guide.en.md`, y el historial, en `CHANGELOG.md` (en inglés, Keep a Changelog): pasa lo de `[Unreleased]` a una sección
   `[X.Y.Z] - fecha` y añade su enlace de comparación al final. Después:
   `./test.sh`, `tools/seguridad_cron.sh` y una pasada de `ecc:security-reviewer` y `ecc:opensource-sanitizer`.
   Windows lleva dentro el cliente OpenSSH y el runtime (`windows/installer/dependencias.json`), que Windows Update no
   actualiza: mira si hay una versión nueva de Win32-OpenSSH (<https://github.com/PowerShell/Win32-OpenSSH/releases>,
   sobre todo si es de seguridad) y de Windows App SDK 1.5, y si la hay, cambia URL, sha256 y versión a la vez.
2. `rm -rf graphify-out && git checkout -- graphify-out && graphify update .` y `git add graphify-out` al commit de la
   versión: es su mapa del código, con los nombres de sus grupos (`comandos.md`). Commit, push,
   `git tag -a vX.Y.Z -m "Terminal NetDeck X.Y.Z"` y `git push origin vX.Y.Z`.
3. Nada más. `.github/workflows/release.yml` comprueba que el tag y `VERSION` coinciden, pasa los tests, hace el
   .dmg, ejecuta `tools/privacidad.sh --binario` y crea la Release con el .dmg y su
   sha256. Las notas salen solas de «Novedades de X.Y.Z» y «New in X.Y.Z» (`tools/notas_release.sh`): escríbelas para
   quien usa la app. La app se la ofrece («Actualizar
   ahora») a quien tenga una versión anterior, también a tu copia instalada.

## La página web
Sale de `docs/` en `main` (GitHub Pages): lo que se fusiona se publica solo. `docs/google6caeabf7bd84671b.html` le demuestra
a Google que la web es del autor (Search Console). No se borra ni se edita: sin él se pierde el alta.

Cada página tiene su pareja en inglés en `docs/en/`: se cambian las dos. Una página nueva se enlaza desde la principal y se
añade a `docs/sitemap.xml`. Las de alternativas (SecureCRT y MobaXterm) citan precios y límites ajenos con su fecha: al
tocarlas, se vuelven a mirar en las webs oficiales.
