# Windows frente a Mac · recorrido del 2026-12-16

Rama `windows/textos-primer-dia`, datos de ejemplo. Windows: run 49826219275 de «windows-release» (47 capturas,
artefacto `interfaz-windows`). Mac: demo con tema Liquid Glass.

## Fallos de Windows
1. **La revisión antes de pegar enseña sólo la primera línea** la primera vez de cada arranque («¿Pegar 2 líneas?» y
   sólo `show version`; `reload` no se ve). Causa en `PanelTexto.show`: asigna `box.text` antes de
   `box.acceptsReturn`, y WinUI corta en el primer salto de línea. El orden está así desde la 1.2.0.
2. **«Guardar» del editor de sesión queda fuera de la vista** (1920×1080): los botones van al final de lo que se
   desplaza. En el Mac están fijos abajo.

## Funciones que Windows no tiene
- El botón de la llave sólo abre el gestor: no hay forma de escribir a mano una contraseña guardada en la pestaña (el Mac
  lo hace desde ese menú). Sólo sale el botón «Escribir «…»» de la barra de estado cuando la app lo sugiere.
- Ajustes → Contraseñas no lista las guardadas: sólo «Gestionar contraseñas…».
- No hay portada con conexión rápida y tarjetas de sesiones (ya en la matriz).

## Distinto
- Sesiones: en el Mac, lista y editor juntos; en Windows, lista con «Editar / Duplicar / Borrar» y editor aparte.
- Editor: en Windows una sola columna sin título, y «Nombre» va antes que «Grupo» (al revés que en el Mac).
- Espacios de trabajo: en Windows no explica para qué sirve.
- Aviso de pegado: en una terminal local, Windows no marca las órdenes peligrosas; el Mac sí.
- Color: Windows opaco y casi negro; el Mac, gris translúcido. Iconos de Segoe sin borde frente a SF Symbols con borde.

## Igual
Barra de iconos (mismo orden), barra de botones, barra lateral, menú «+», barra de estado, las diez secciones de
Ajustes y los temas.

## Sin mirar
Explorador SFTP (hace falta una sesión conectada), «Conectar / Salto», resaltado en una salida real, vista dividida
montada, arrastre de pestañas, tema claro e inglés.
