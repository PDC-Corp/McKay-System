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

> No account or login is needed. To test: open McKay System; the Home page shows a live summary. "Diagnóstico" → "Diagnosticar ahora" runs a read-only analysis (5–8 minutes) and shows a health score. "Limpiar" → "Analizar ahora" lists what can be cleaned; nothing is deleted until the user presses the apply button. Administrator rights are only requested (UAC) when applying changes that need them. "Recuperar archivos" (file recovery) asks a few questions, then requests administrator rights to read the disk in read-only mode; recovered files are saved only to a different drive chosen by the user. The app is in Spanish, English and Portuguese: it follows the Windows display language and can be changed in Settings (Ajustes › Idioma).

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

Usar el texto de `app/novedades.json` de la versión que se sube, resumido en un párrafo. Para la 3.9.0:

Ahora en inglés y portugués: la app usa el idioma de tu Windows, y lo podés cambiar en Ajustes › Idioma. El informe del diagnóstico y la ficha técnica también salen en el idioma elegido. Nueva sección Recuperar archivos, con el motor Aurora, e Inicio con el uso de la PC en vivo.

Texto anterior (3.8.6): Para la 3.8.6 (la primera en la Store desde la 3.5.x, junta todo lo nuevo):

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


## 7. Ficha de la Store en inglés (idioma: English)

Partner Center muestra una ficha por cada idioma que declara el paquete (es-AR, en-US y pt-BR). Las capturas de cada idioma salen con `gh workflow run pruebas.yml --ref main -f capturas_tienda=true -f capturas_idioma=en` (terminan en `-en`).

### Short description

Windows diagnostics and maintenance: clear, safe and ad-free.

### Description

McKay System is a diagnostics and maintenance tool for Windows 10 and 11, designed so that anyone can understand what's going on with their PC and keep it in shape, without risks.

It checks the computer from end to end, explains every finding in plain language and applies changes only when you approve them. Every change is logged and can be undone.

FULL DIAGNOSTICS
Hardware, disk health, memory, drivers, Windows and security, summed up in a score from 0 to 100 with the recommended actions in order of priority.

FIXES BY SYMPTOM
Is the PC slow, without internet, without sound or overheating? Pick the symptom and McKay System checks just that, with fixes from the simplest to the deepest.

YOU'RE IN CONTROL
Before applying any change you see the exact list and what each item does. Anything that might be yours comes unchecked, and your documents, photos and downloads are never touched.

EVERYTHING IN ONE APP
• Full maintenance in one step, with a restore point
• Cleanup of temporary files, caches and program leftovers
• Program updates, starting with those that have security flaws
• Optimization of startup, ads and Windows privacy
• Deep uninstall, with a backup of what's removed
• Recovery of deleted files (photos, drawings, documents), even from an emptied Recycle Bin
• Windows repair with its official tools
• Drivers, security, performance, internet and disk usage
• Spec sheet of the computer, ideal for replacing parts or selling the PC
• Change history to go back whenever you want

NO SURPRISES
Free, no ads, no accounts and no paid version. It doesn't collect personal data: everything stays on your PC. Available in English, Spanish and Portuguese.

### What's new in this version

Now in English and Portuguese: the whole app follows your Windows language, and you can change it in Settings. New Recover files section, with the Aurora engine: deleted photos, drawings, documents and videos, even from an emptied Recycle Bin or a formatted USB drive. Home shows processor, memory and disk usage live. Optimize adds more privacy and performance settings.

### Features

- Full diagnostics with a health score from 0 to 100
- Fixes by symptom: slow, no internet, no sound, overheating
- Full maintenance in one step, with a restore point
- Every change is reviewed before applying it and can be undone
- Your documents, photos and downloads are never touched
- Cleanup of temporary files, caches and program leftovers
- Program updates with security first
- Optimization of startup, ads and privacy
- Deep uninstall with backup
- Recovery of deleted files, even from an emptied Recycle Bin or a formatted USB drive
- Windows repair with its official tools
- Driver and security checks
- Internet speed test and DNS comparison
- Spec sheet for replacing parts or selling the PC
- Live PC usage: processor, memory, disk and what uses the most
- Welcome guide and clear explanations at every step
- Three visual styles: Daedalus, Dark and Light
- Free, ad-free and no accounts

### Keywords

PC maintenance, PC cleaner, optimize Windows, diagnostics, repair Windows, drivers, speed up PC

### Screenshot captions

"Your PC's status at a glance", "A health score and what to do first", "Fixes for what's going on", "Every change, reviewed before applying it", "Get back what you deleted by mistake".

### License terms

Paste the Spanish text (`app/licencias/Licencia-Orion.txt`, official) followed by the courtesy translation `app/licencias/Licencia-Orion.en.txt`.

## 8. Ficha de la Store en portugués (idioma: Português (Brasil))

Capturas: `gh workflow run pruebas.yml --ref main -f capturas_tienda=true -f capturas_idioma=pt` (terminan en `-pt`).

### Descrição curta

Diagnóstico e manutenção para Windows: claro, seguro e sem publicidade.

### Descrição

O McKay System é uma ferramenta de diagnóstico e manutenção para Windows 10 e 11, pensada para que qualquer pessoa entenda o que o seu PC tem e o mantenha em forma, sem riscos.

Verifica o computador de ponta a ponta, explica cada descoberta em linguagem clara e aplica alterações só quando você aprova. Cada alteração fica registrada e pode ser desfeita.

DIAGNÓSTICO COMPLETO
Hardware, saúde dos discos, memória, drivers, Windows e segurança, resumidos numa pontuação de 0 a 100 com as ações recomendadas em ordem de prioridade.

SOLUÇÕES POR SINTOMA
O PC está lento, sem internet, sem som ou esquentando? Você escolhe o sintoma e o McKay System verifica só isso, com soluções da mais simples à mais profunda.

VOCÊ NO CONTROLE
Antes de aplicar qualquer alteração você vê a lista exata e o que faz cada item. O que poderia ser seu vem desmarcado, e seus documentos, fotos e downloads nunca são tocados.

TUDO NUM SÓ APP
• Manutenção completa num passo, com ponto de restauração
• Limpeza de arquivos temporários, caches e restos de programas
• Atualização de programas, começando pelos que têm falhas de segurança
• Otimização da inicialização, da publicidade e da privacidade do Windows
• Desinstalação a fundo, com backup do que é removido
• Recuperação de arquivos apagados (fotos, desenhos, documentos), mesmo da Lixeira esvaziada
• Reparo do Windows com suas ferramentas oficiais
• Drivers, segurança, desempenho, internet e uso do disco
• Ficha técnica do computador, ideal para trocar peças ou vender o PC
• Histórico de alterações para voltar atrás quando quiser

SEM SURPRESAS
Grátis, sem publicidade, sem contas e sem versão paga. Não coleta dados pessoais: tudo fica no seu PC. Disponível em português, espanhol e inglês.

### Novidades desta versão

Agora em português e inglês: o app inteiro segue o idioma do seu Windows, e dá para mudar em Configurações. Nova seção Recuperar arquivos, com o motor Aurora: fotos, desenhos, documentos e vídeos apagados, mesmo da Lixeira esvaziada ou de um pendrive formatado. O Início mostra ao vivo o uso do processador, da memória e do disco. O Otimizar ganha mais ajustes de privacidade e desempenho.

### Recursos

- Diagnóstico completo com pontuação de saúde de 0 a 100
- Soluções por sintoma: lento, sem internet, sem som, esquentando
- Manutenção completa num passo, com ponto de restauração
- Cada alteração é revisada antes de ser aplicada e pode ser desfeita
- Seus documentos, fotos e downloads nunca são tocados
- Limpeza de temporários, caches e restos de programas
- Atualização de programas com prioridade em segurança
- Otimização da inicialização, da publicidade e da privacidade
- Desinstalação a fundo com backup
- Recuperação de arquivos apagados, mesmo da Lixeira esvaziada ou de um pendrive formatado
- Reparo do Windows com suas ferramentas oficiais
- Verificação de drivers e de segurança
- Teste de velocidade da internet e comparação de DNS
- Ficha técnica para trocar peças ou vender o PC
- Uso do PC ao vivo: processador, memória, disco e o que mais consome
- Guia de boas-vindas e explicações claras em cada passo
- Três estilos visuais: Daedalus, Escuro e Claro
- Grátis, sem publicidade e sem contas

### Palavras-chave

manutenção PC, limpar PC, otimizar Windows, diagnóstico, reparar Windows, drivers, acelerar PC

### Texto das capturas

"O estado do seu PC, num relance", "Uma pontuação de saúde e o que fazer primeiro", "Soluções para o que está acontecendo", "Cada alteração, revisada antes de aplicar", "Recupere o que apagou sem querer".

### Termos de licença

Colar o texto em espanhol (`app/licencias/Licencia-Orion.txt`, oficial) seguido da tradução de cortesia `app/licencias/Licencia-Orion.pt.txt`.

---

## Revisión de derechos (hecha antes de publicar)

- **Código propio:** todo es de PDC (© 2026, Licencia Orión 2.0), salvo la búsqueda de restos de Desinstalar a fondo, adaptada de Bulk Crap Uninstaller (Apache 2.0), y la búsqueda de archivos borrados en NTFS del motor Aurora de Recuperar archivos, basada en ntfstool (MIT). Las dos licencias lo permiten mientras se mantenga el aviso: los créditos están en Ajustes › Créditos y licencias, y los textos de las licencias en `app/licencias` (Apache-2.0.txt y MIT-ntfstool.txt). Las firmas de tipos de archivo siguen la idea de Foremost (dominio público).
- **Logo, pantalla de carga e íconos:** son dibujos propios. Los íconos de la app son los de Windows (Segoe Fluent Icons), que vienen con el sistema.
- **Nombres:** "McKay" es un apellido común. El color Daedalus y la Licencia Orión usan nombres de la mitología griega. En la ficha, la página y la app no se nombran series, personajes ni marcas ajenas, y así tiene que seguir.
- **Marcas de terceros:** Windows, Microsoft Defender, Cloudflare, Google y los fabricantes aparecen solo para decir con qué funciona la app o adónde lleva un enlace. Es un uso descriptivo y no da a entender que la recomienden.
- **Capturas:** son de la app misma, en una PC de pruebas.
