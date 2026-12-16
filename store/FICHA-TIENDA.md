# McKay System en Microsoft Store: todo lo que pide Partner Center

Textos listos para copiar y pegar al crear la ficha de la app. Están en el orden en que aparecen en Partner Center.

---

## 1. Datos de la app (Product identity)

Se completan solos al reservar el nombre **McKay System**. Copiá estos tres valores en `store/identidad.json`, o pasáselos a Claude, y GitHub arma el paquete en cada versión.

| Campo de Partner Center | Va en `identidad.json` como |
|---|---|
| Package/Identity/Name | `Name` |
| Package/Identity/Publisher | `Publisher` (empieza con `CN=`) |
| Package/Properties/PublisherDisplayName | `PublisherDisplayName` |

## 2. Precio y disponibilidad

- **Precio:** gratis.
- **Mercados:** todos. La app está en castellano y funciona en cualquier país.
- **Visibilidad:** pública.

## 3. Propiedades

- **Categoría:** Utilidades y herramientas (Utilities & tools). Subcategoría: Copia de seguridad y administración (o la que más se acerque a "mantenimiento").
- **Política de privacidad (URL):** https://pdc-corp.github.io/McKay-System/privacidad.html
- **Sitio web:** https://pdc-corp.github.io/McKay-System/
- **Contacto de soporte:** https://pdc-corp.github.io/McKay-System/soporte.html (desde la 3.6.5: página con el correo y un formulario; antes: mckaysystem.soporte@gmail.com)
- **Requisitos del sistema:** Windows 10 versión 1809 o posterior, o Windows 11. 64 bits. Teclado y mouse.
- **Requiere internet:** no para revisar la PC; sí para actualizar programas, buscar drivers y medir la velocidad.

## 4. Clasificación por edad

Partner Center hace un cuestionario (IARC). Respuestas:

- **Tipo de app:** utilidad, no es un juego.
- **Violencia, contenido sexual, lenguaje, drogas, juegos de azar:** no.
- **Comparte la ubicación del usuario:** no.
- **Permite que los usuarios se comuniquen o compartan contenido entre sí:** no.
- **Compras dentro de la app:** no.
- **Navegador web sin restricciones:** no. Solo abre enlaces en el navegador del sistema.

Resultado esperado: apta para todo público (3+).

## 5. Paquete

Subí `McKay-System-para-Store.msix`, que está en la versión publicada en GitHub (Releases). Ese archivo aparece cuando `identidad.json` tiene los datos reales.

### Capacidad restringida: runFullTrust (justificación)

Partner Center pide explicar por qué la app usa `runFullTrust`. Texto para pegar:

> McKay System is a classic desktop (Win32) maintenance tool for Windows. It needs full trust to run the built-in Windows tools it relies on (PowerShell, DISM, SFC, winget, Windows Update) in order to diagnose the PC and, only after the user reviews and confirms each change, clean temporary files, repair Windows components and update installed programs. Its "Recuperar archivos" (file recovery) section opens disk volumes in read-only mode to find deleted files and copies them, only when the user asks, to a different drive; it never writes to the scanned disk. Changes that require administrator rights trigger the standard Windows UAC prompt. The app collects no personal data and every change can be undone from its change history.

### Notas para la certificación (Notes for certification)

> No account or login is needed. To test: open McKay System; the Home page shows a live summary. "Diagnóstico" → "Diagnosticar ahora" runs a read-only analysis (5–8 minutes) and shows a health score. "Limpiar" → "Analizar ahora" lists what can be cleaned; nothing is deleted until the user presses the apply button. Administrator rights are only requested (UAC) when applying changes that need them. "Recuperar archivos" (file recovery) asks a few questions, then requests administrator rights to read the disk in read-only mode; recovered files are saved only to a different drive chosen by the user. The app is in Spanish.

## 6. Ficha de la Store (idioma: español)

### Nombre

McKay System

### Descripción corta (hasta 100 caracteres)

Diagnóstico y mantenimiento para Windows: claro, seguro y sin publicidad.

### Descripción

(La Store muestra texto plano: los títulos van en mayúsculas, sin asteriscos.)

McKay System es una herramienta de diagnóstico y mantenimiento para Windows 10 y 11, pensada para que cualquier persona entienda qué tiene su PC y la mantenga en forma, sin riesgos.

Revisa el equipo de punta a punta, explica cada hallazgo en un lenguaje claro y aplica cambios solo cuando vos los aprobás. Cada cambio queda registrado y se puede deshacer.

DIAGNÓSTICO COMPLETO
Hardware, salud de los discos, memoria, drivers, Windows y seguridad, resumidos en un puntaje de 0 a 100 con las acciones recomendadas en orden de prioridad.

SOLUCIONES POR SÍNTOMA
¿La PC está lenta, sin internet, sin sonido o se calienta? Elegís el síntoma y McKay System revisa solo eso, con soluciones de la más simple a la más profunda.

VOS TENÉS EL CONTROL
Antes de aplicar cualquier cambio ves la lista exacta y qué hace cada ítem. Lo que podría ser tuyo viene sin marcar, y tus documentos, fotos y descargas nunca se tocan.

TODO EN UNA SOLA APP
• Mantenimiento completo en un paso, con punto de restauración
• Limpieza de archivos temporales, cachés y restos de programas
• Actualización de programas, empezando por los que tienen fallas de seguridad
• Optimización del arranque, la publicidad y la privacidad de Windows
• Desinstalación a fondo, con respaldo de lo que se quita
• Recuperación de archivos borrados (fotos, planos, documentos), incluso de la papelera vaciada
• Reparación de Windows con sus herramientas oficiales
• Drivers, seguridad, rendimiento, internet y uso del disco
• Ficha técnica del equipo, ideal para cambiar partes o vender la PC
• Historial de cambios para volver atrás cuando quieras

SIN SORPRESAS
Gratis, sin publicidad, sin cuentas y sin versión paga. No recopila datos personales: todo queda en tu PC.

### Novedades de esta versión

Usar el texto de `app/novedades.json` de la versión que se sube, resumido en un párrafo. Para la 3.8.6 (la primera en la Store desde la 3.5.x, junta todo lo nuevo):

Nueva sección Recuperar archivos, con el motor Aurora: fotos, planos, documentos y videos borrados, incluso de la papelera vaciada o de un pendrive formateado. Inicio muestra en vivo el procesador, la memoria y el disco, con una tabla de lo que más consume. Optimizar suma más ajustes de privacidad y rendimiento. Menú ordenado en grupos, guía de bienvenida, textos más claros y más legibles.

### Características (una por línea, hasta 20)

- Diagnóstico completo con puntaje de salud de 0 a 100
- Soluciones por síntoma: lenta, sin internet, sin sonido, se calienta
- Mantenimiento completo en un paso, con punto de restauración
- Cada cambio se revisa antes de aplicarlo y se puede deshacer
- Tus documentos, fotos y descargas nunca se tocan
- Limpieza de temporales, cachés y restos de programas
- Actualización de programas con prioridad en seguridad
- Optimización del arranque, la publicidad y la privacidad
- Desinstalación a fondo con respaldo
- Recuperación de archivos borrados, incluso de la papelera vaciada o de un pendrive formateado
- Reparación de Windows con sus herramientas oficiales
- Revisión de drivers y de seguridad
- Prueba de velocidad de internet y comparación de DNS
- Ficha técnica para cambiar partes o vender la PC
- Uso de la PC en vivo: procesador, memoria, disco y lo que más consume
- Guía de bienvenida y explicaciones claras en cada paso
- Tres estilos visuales: Daedalus, Oscuro y Claro
- Gratis, sin publicidad y sin cuentas

### Términos de licencia (Partner Center → Propiedades / Términos de licencia adicionales)

Pegar el texto completo de `app/licencias/Licencia-Orion.txt` (Licencia Orión 2.0). La app además pide aceptarla una vez al abrirse («Antes de empezar»).

### Palabras clave (hasta 7)

mantenimiento PC, limpiar PC, optimizar Windows, diagnóstico, reparar Windows, drivers, acelerar PC

### Capturas de pantalla

Sacarlas con `gh workflow run pruebas.yml --ref main -f capturas_tienda=true` (salen como líneas `CAPTURA64` en el registro del trabajo «Capturas para la página»; la tarjeta del equipo dice «Notebook Lenovo IdeaPad»). Son de 1920×1080; la Store pide 1366×768 o más. Orden sugerido:

1. `tienda-daedalus.png`: Inicio
2. `tienda-daedalus-diagnostico.png`: Diagnóstico
3. `tienda-daedalus-asistente.png`: ¿Qué le pasa a mi PC?
4. `tienda-daedalus-limpiar.png`: Limpiar
5. `tienda-daedalus-recuperar-resultados.png`: Recuperar archivos

Texto de cada captura: "El estado de tu PC, de un vistazo", "Un puntaje de salud y qué hacer primero", "Soluciones según lo que le pasa", "Cada cambio, revisado antes de aplicarlo", "Recuperá lo que borraste sin querer".

### Logos de la ficha

- **Logo 1:1 (300×300 y 1080×1080):** `store/logo-tienda-300.png` y `store/logo-tienda-1080.png`
- Los logos del paquete ya están en `store/Assets`.

### Copyright y marca

- **Copyright:** © 2026 PDC. Todos los derechos reservados.
- **Información adicional de licencia:** Licencia Orión 2.0. Incluye código adaptado de Bulk Crap Uninstaller (Apache 2.0), detallado en la app, en Acerca de › Licencias.

---

## Revisión de derechos (hecha antes de publicar)

- **Código propio:** todo es de PDC (© 2026, Licencia Orión 2.0), salvo la búsqueda de restos de Desinstalar a fondo, adaptada de Bulk Crap Uninstaller (Apache 2.0), y la búsqueda de archivos borrados en NTFS del motor Aurora de Recuperar archivos, basada en ntfstool (MIT). Las dos licencias lo permiten mientras se mantenga el aviso: los créditos están en Ajustes › Créditos y licencias, y los textos de las licencias en `app/licencias` (Apache-2.0.txt y MIT-ntfstool.txt). Las firmas de tipos de archivo siguen la idea de Foremost (dominio público).
- **Logo, pantalla de carga e íconos:** son dibujos propios. Los íconos de la app son los de Windows (Segoe Fluent Icons), que vienen con el sistema.
- **Nombres:** "McKay" es un apellido común. El color Daedalus y la Licencia Orión usan nombres de la mitología griega. En la ficha, la página y la app no se nombran series, personajes ni marcas ajenas, y así tiene que seguir.
- **Marcas de terceros:** Windows, Microsoft Defender, Cloudflare, Google y los fabricantes aparecen solo para decir con qué funciona la app o adónde lleva un enlace. Es un uso descriptivo y no da a entender que la recomienden.
- **Capturas:** son de la app misma, en una PC de pruebas.
