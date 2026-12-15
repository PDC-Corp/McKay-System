# Cómo activar el buzón de reportes

El buzón es un pequeño programa de Google (Apps Script) que corre en **tu** cuenta de soporte. Recibe los reportes de la app y de la página de soporte, y te los manda por correo. Es gratis y lo hacés una sola vez (unos 5 minutos).

## Pasos

1. Entrá a <https://script.google.com> con la cuenta **mckaysystem.soporte@gmail.com**.
2. Tocá **Nuevo proyecto**. Arriba, donde dice "Proyecto sin título", ponele **McKay System - Buzón**.
3. Borrá todo lo que aparece escrito, pegá el contenido de [`Buzon.gs`](Buzon.gs) y tocá el ícono de guardar (💾).
4. Arriba a la derecha: **Implementar → Nueva implementación**.
   - En el engranaje de "Seleccionar tipo", elegí **Aplicación web**.
   - **Ejecutar como:** Yo (mckaysystem.soporte@gmail.com).
   - **Quién tiene acceso:** Cualquier usuario.
   - Tocá **Implementar**.
5. Google te va a pedir permiso para que el script mande correos desde tu cuenta: **Autorizar acceso** → elegí la cuenta de soporte → si aparece "Google no verificó esta app", tocá **Configuración avanzada → Ir a McKay System - Buzón (no seguro)** → **Permitir**. Es normal: el script es tuyo y no está publicado para otros.
6. Opcional pero recomendado: arriba, al lado de **Ejecutar**, elegí la función **probarCorreo** y tocá **Ejecutar**. Te tiene que llegar un "Reporte de prueba" al correo de soporte; si falta un permiso, Google lo pide ahí.
7. Copiá la **URL de la aplicación web** (termina en `/exec`) y pasásela a Claude. Esa URL va en la app (`$McKayBuzon` en `app/core/Common.ps1`) y en la página de soporte (`soporte.html`).

Para comprobar que anda, abrí esa URL en el navegador: tiene que decir `"ok":true`.

## Si algún día cambiás el código

Pegá el código nuevo, guardá y andá a **Implementar → Administrar implementaciones → ✏️ → Versión: Nueva versión → Implementar**. Así la URL sigue siendo la misma.

## Qué te llega

Un correo con el asunto "Reporte McKay System …", lo que escribió la persona, su correo (si lo dejó: tocás **Responder** y le contestás directo), los adjuntos y el reporte completo como `reporte-completo.txt`.

## Seguridad

- Solo acepta imágenes PNG o JPG y archivos de texto (.txt, .log), hasta 3 por reporte y 4 MB cada uno. Revisa el contenido real, no solo el nombre, y rechaza programas disfrazados.
- Como mucho 20 reportes por hora y 60 por día, para que nadie pueda llenarte el correo.
- Igual, como con cualquier correo: no abras links raros que vengan en un reporte.
