# McKay System: documento de traspaso

- **Autor y dueño del proyecto:** Juan (Buenos Aires, Argentina)
- **Fecha de este documento:** 15 de diciembre de 2026
- **Versión actual de la app:** 3.8.3 (publicada en GitHub el 15/12/2026). En Microsoft Store está publicada la 3.5.1; las 3.6.x se van subiendo como envíos nuevos.

**Para qué sirve este documento:** guardar en un solo lugar qué es McKay System, cómo está hecho, qué decisiones se tomaron, cómo trabajamos con Claude y en qué estado quedó. Sirve para retomar el proyecto en una conversación nueva, con otra cuenta o con otra IA. La sección 13 trae un mensaje listo para pegar.

---

## 1. Qué es McKay System

McKay System es una app gratuita de diagnóstico y mantenimiento para Windows 10 y 11, con ventana estilo Windows 11 y textos en español rioplatense.

- Revisa la PC de punta a punta (hardware, discos, drivers, Windows, seguridad) y le pone un **puntaje de salud de 0 a 100**, con lo que conviene hacer primero.
- Explica todo en palabras simples, para gente que no sabe de computadoras.
- **Nunca cambia nada sin permiso.** Cada módulo funciona en dos pasos: *Analizar* (solo lee) y *Aplicar lo marcado* (con confirmación y registro). Lo que se puede deshacer se deshace **solo desde el Historial de cambios**.
- No recopila datos personales: todo queda en la PC, en `%LOCALAPPDATA%\McKaySystem`.

El nombre viene del científico Rodney McKay, de la serie *Stargate Atlantis*. Antes se llamaba **Taller PC**. Empezó como scripts CMD y terminó como una app publicada en la web y en Microsoft Store.

## 2. Links y datos clave

| Qué | Dato |
|---|---|
| Repositorio (público) | https://github.com/PDC-Corp/McKay-System |
| Página web | https://pdc-corp.github.io/McKay-System/ |
| Política de privacidad | https://pdc-corp.github.io/McKay-System/privacidad.html |
| Página de soporte | https://pdc-corp.github.io/McKay-System/soporte.html (correo + formulario; es el "contacto de soporte" de la Store) |
| Buzón de reportes | Script de Google (Apps Script) en la cuenta de soporte; código en `buzon/Buzon.gs`, pasos en `buzon/COMO-ACTIVARLO.md`. Su URL va en `$McKayBuzon` (`core/Common.ps1`) y en `BUZON` (`soporte.html`) |
| Descarga directa | https://github.com/PDC-Corp/McKay-System/releases/latest/download/McKay-System.exe |
| Microsoft Store | https://apps.microsoft.com/detail/9P3FZHGJWW7B (ID de la Store `9P3FZHGJWW7B`) |
| Correo de soporte | mckaysystem.soporte@gmail.com |
| Cuenta de GitHub | `PDC-Corp`. Hasta el 15/12/2026 se llamaba `juancelularmotog-hash` (ver sección 12) |
| Microsoft Partner Center | Cuenta de desarrollador individual, nombre de editor **juangates** |
| Identidad del paquete (Store) | Name `juangates.McKaySystem` · Publisher `CN=E1E7BD21-F030-4586-9138-F2354220F6D4` · PublisherDisplayName `juangates`. **No se cambia nunca** |
| Copyright | © 2026 PDC (desde la 3.7.0; antes "Juan"). PDC es la marca con la que Juan publica |
| Licencia | Licencia Orión 2.0 desde la 3.8.4 (licencia de uso, propietaria; la app sigue siendo gratuita). Antes Orión 1.0; hasta la 3.0.0, MIT |

Comando para instalar desde PowerShell:

```
irm https://raw.githubusercontent.com/PDC-Corp/McKay-System/main/run.ps1 | iex
```

## 3. Reglas y decisiones del proyecto

Estas reglas las fijó Juan y valen para cualquier cambio futuro.

**Qué tiene que ser la app**

- **Universal:** tiene que andar en cualquier PC o notebook, de marca o armada. Nada atado a un fabricante.
- **Actualizar** no usa Windows Update, ni herramientas de fabricantes, ni la Microsoft Store. Usa winget y detecta componentes que faltan.
- **Limpiar nunca borra archivos personales.** Candado: nunca toca Escritorio, Documentos, Descargas, Imágenes, Videos, Música ni OneDrive.
- **Limpiar muestra números reales:** el total "Podés liberar" solo suma lo que de verdad se libera (no cuenta archivos en uso). Lo que decide Windows (hibernación, compresión, puntos de restauración) dice "según Windows", sin número inventado.
- **Lo que Limpiar borra, lo borra del todo** (no pasa por la papelera). La papelera solo se vacía si el usuario la marca, y viene desmarcada.
- Lo que podría ser del usuario viene **desmarcado**.
- **Volver atrás solo desde el Historial de cambios.** Optimizar y Actualizar no ofrecen deshacer en su propia lista.
- **Sin funciones semanales ni programadas**, ni mantenimiento automático. Sin relleno.
- La **batería nunca entra en el puntaje**.
- **Menú lateral** (desde la 3.7.0): arriba Inicio, Mantenimiento completo y ¿Qué le pasa a mi PC?; **Revisar** (Diagnóstico, Rendimiento, Internet y red, Qué ocupa el disco); **Mantener** (Seguridad, Actualizar, Limpiar, Optimizar, Desinstalar a fondo); **Reparar** (Reparar Windows, Drivers); **Herramientas** (Historial de cambios, Ficha técnica). Mantener y Reparar siguen el orden del Mantenimiento completo. Abajo de todo, fijo, **"Ajustes"** con engranaje (abre la página de ajustes, actualizaciones, ayuda y créditos); la ⓘ de arriba también queda.
- **Guía de bienvenida:** 5 pasos cortos con Siguiente/Atrás/Saltar, solo la primera vez que se instala (a quien actualiza no se le muestra). Se vuelve a ver desde Ajustes › Ayuda y soporte.
- La app no abre ninguna consola de PowerShell visible.
- La app abre **sin** permisos de administrador. No se fuerza abrirla como administrador; Windows pide permiso cuando una tarea lo necesita, **una sola vez por sesión**. Si Windows no deja pedirlo (configuración de la PC), la app explica cómo abrirla con clic derecho → «Ejecutar como administrador».
- **Reportar un problema** va directo a soporte por el buzón: el correo de la persona es opcional y solo se aceptan adjuntos PNG, JPG, .txt y .log (hasta 3, 4 MB cada uno, se revisa el contenido real). Si el buzón no responde, se abre el correo de la persona como antes.
- La rueda del mouse mueve las listas de a unos 40 píxeles y con suavidad (nada de saltar de a filas enteras).
- **Último análisis por sección:** si la persona se va a otra sección y vuelve, ve el último análisis con lo que había marcado. Si pasó más de 30 minutos o la PC se suspendió, no se muestra y, antes de aplicar, se pide analizar de nuevo. Nunca se aplica nada en base a un análisis viejo. **Excepción, Recuperar archivos (desde la 3.9.2):** la búsqueda no vence (solo lee el disco, y al recuperar cada archivo se vuelve a leer y revisar en el disco); después de recuperar se puede volver a la misma lista con «Recuperar otra cosa» y lo ya recuperado queda anotado («Ya lo recuperaste a las HH:mm»). Mientras busca o recupera, la app le pide a Windows que no suspenda la PC (`SetThreadExecutionState`); la pantalla sí se puede apagar, y si se cierra la tapa de la notebook, manda Windows.
- **Permisos en la versión de la Store:** no se usan trucos para pedir permisos (se descartó lanzar PowerShell aparte y la capacidad `allowElevation`, que la Store casi nunca aprueba). Si Windows no deja pedirlos, la app muestra una guía con dibujos para abrirla como administrador y, desde ahí, las secciones que lo necesitan muestran un aviso chico con "Ver cómo". No aparece cada vez que se abre la app.
- **Ícono en el escritorio (Store):** se ofrece una sola vez, la primera vez que se abre; nunca se crea sin preguntar. También está en Ajustes. La versión de la página ya lo crea al instalar.
- **Recuperar archivos (desde la 3.8.0):** primero las preguntas (qué buscás, cuándo lo borraste, dónde estaba, en qué disco), todas con «No sé»; elegir una opción concreta desmarca el «No sé» de esa pregunta y al revés. Busca en este orden: lo que sigue en la papelera, copias automáticas (AutoCAD .bak/.sv$, Word/Excel/PowerPoint), copias de Windows (versiones anteriores) y recién después lee el disco. **Solo lee:** nunca escribe en el disco revisado. Lo que se rescata del disco se guarda **siempre en otro disco o pendrive** (la app no deja elegir el mismo y, si no hay otro, pide conectar un pendrive). De cada archivo dice si se recupera entero, en parte o ya no; los que ya no, quedan escondidos con un botón para verlos. En SSD avisa con honestidad que probablemente solo quedó el nombre. No se descarga ningún programa de terceros: el código es propio (la parte NTFS basada en ntfstool, MIT).
- **Novedades (`app/novedades.json`):** se escriben para el usuario. Se cuenta lo que gana ("Optimizar funciona mejor en..."), no el error que había ("ya no se corta", "salían en negro"). Nada interno: GitHub, repositorio, licencias técnicas, ayudantes, registros, pruebas. Los arreglos chicos van juntos como "mejoras". Frases cortas y sin tecnicismos.

**Funciones que se descartaron a propósito:** instalar apps en lote, respaldo, llevar en pendrive, antivirus de terceros, copia de programas entre PCs, más cachés estilo BleachBit, temperaturas con LibreHardwareMonitor, y "programas que no abrís hace meses".

**Diseño**

- Aspecto Windows 11 nativo, pero premium. Que no parezca "hecho por IA".
- Colores con significado: verde = bien, ámbar = revisar, rojo = problema, gris = información, azul = botones.
- Temas: **Daedalus** (de fábrica), **Oscuro** y **Claro**.
- **Color Aurora (cobre):** detalle sutil solo de Recuperar archivos, inspirado en el casco cobrizo de la nave Aurora (elegido por Juan entre 4 ideas: "A + D"): el aviso "Motor Aurora" bajo el título, un filo cobre arriba de la tarjeta de resumen, la barra de progreso, los íconos de lo que se puede recuperar y las casillas marcadas de la lista (recurso `ChkOn` de `lstMod`). El ícono del menú NO va en cobre, y los botones siguen azules. Claves `AUR`, `AURT`, `AURB` en `ui/Temas.ps1`.

**Acerca de y créditos (decidido por Juan)**

- Orden de la página: Ajustes, Actualizaciones, Tus datos, Ayuda y soporte (Reportar un problema, Ver la guía de bienvenida, Página de soporte), Créditos y licencias (Página, Privacidad, Ver licencias). "Ver licencias" lleva arriba el logo, la versión y "© 2026 PDC".
- Botones de créditos: Página, Privacidad y Ver licencias. **No** se muestra que es de código abierto, ni GitHub, ni Bulk Crap Uninstaller, ni "con la asistencia de Claude".
- Créditos (desde la 3.8.4): "McKay System · © 2026 PDC. Todos los derechos reservados. Gratuito y hecho para ayudar: para que cualquiera pueda cuidar su PC sin saber de computadoras. Uso sujeto a la Licencia Orión 2.0." En la app no se menciona GitHub en ningún texto (errores de actualización, informe de reporte, descargas: van a la página).
- **Marca:** en la app, la web, la licencia, el instalador y el copyright de la Store va **PDC**. En la Store el editor sigue siendo "juangates" hasta que Juan decida cambiarlo en Partner Center (Configuración de la cuenta › Nombre del editor). Si lo cambia: Microsoft revisa la cuenta de nuevo, y hay que poner el nombre nuevo en `PublisherDisplayName` de `store/identidad.json` y subir un paquete nuevo; `Name` y `Publisher` (CN) no cambian, así que la app sigue siendo la misma para quien ya la tiene.
- **Créditos (desde la 3.8.3, decidido por Juan):** en Ajustes › Créditos y licencias solo va McKay System; los componentes de terceros van dentro de «Ver licencias», que muestra la Licencia Orión, el motor Aurora, los componentes de terceros y el texto MIT de ntfstool. Atribución obligatoria (Apache 2.0): **"Desinstalar a fondo © Marcin Szeniak, Apache 2.0"** (dentro de Ver licencias). El código adaptado (`core/BuscaRestos.cs`) se deja como está.
- Atribución de Recuperar archivos (MIT): **"Recuperar archivos funciona con el motor Aurora, basado en ntfstool © thewhiteninja (MIT) y en las firmas de archivos de Foremost (dominio público)"**. El texto de la licencia MIT va en `app/licencias/MIT-ntfstool.txt` (lo exige la licencia). PhotoRec, RecuperaBit y Kickass Undelete son GPL: solo se tomaron ideas, nada de código.
- "Ver licencias" muestra el texto **dentro de la app** (no abre carpetas ni el Bloc de notas).

**Nombres y derechos**

- Nombres internos de la serie: **Orión** (la licencia, cubre toda la app), **Daedalus** (el tema), **Aurora** (el motor de Recuperar archivos, desde la 3.8.1; la sección se sigue llamando "Recuperar archivos"), **Pegaso** (reservado). Juan decidió no hacer una licencia aparte para Aurora: todo queda bajo Orión.
- Logo y arte **originales**. No se usan imágenes, naves ni logos de Stargate.
- No se inventan testimonios, reseñas ni cantidades de descargas.
- Aviso de marcas en la web y el README: "Windows y Microsoft Store son marcas de Microsoft. McKay System no está afiliado a Microsoft."

## 4. Qué hace (secciones de la app)

| Sección | Qué hace |
|---|---|
| Inicio | Resumen en vivo, barras de puntaje por categoría, último mantenimiento, sugerencia |
| Diagnóstico | Hardware, discos (SMART), batería, RAM, drivers, eventos de 90 días, programas, restos y seguridad. Solo lee. Da el puntaje |
| Puntaje e informe | Puntaje por categoría, "qué hacer primero", informe HTML, TXT para pasarle a una IA, historial por equipo |
| ¿Qué le pasa a mi PC? | Asistente por síntomas |
| Internet y red | Velocidad, ping, pérdida, Wi-Fi, canales vecinos, comparación de DNS |
| Pruebas manuales | Parlantes, micrófono, cámara, pantalla, teclado, touchpad, cargador, USB |
| Actualizar | Programas con fallas de seguridad o sin soporte, componentes faltantes, versiones nuevas con winget (verifica que de verdad se actualizaron), firmas de Defender |
| Limpiar | Temporales, registros, volcados, drivers viejos, restos de instaladores, cachés, restos de programas desinstalados, accesos rotos, papelera (desmarcada). Al terminar muestra lo liberado de cada cosa y avisa lo que quedó en uso |
| Reparar Windows | Punto de restauración, DISM, SFC, chkdsk, Windows Update, red, Tienda |
| Drivers | Respaldo de drivers, dispositivos con problemas, links al fabricante |
| Rendimiento | Prueba de velocidad con historial, plan de energía, TRIM, discos, RAM sin XMP, placa de video |
| Seguridad | Lo que Defender no muestra: acceso remoto, cuentas extra, carpetas compartidas, SMBv1, DNS, tareas y servicios sospechosos, navegador secuestrado, hosts, exclusiones |
| Qué ocupa el disco | Resumen en palabras simples; lo que se borra desde ahí va a la papelera |
| Optimizar | Arranque, inicio, tareas, actualizadores de fondo, apps preinstaladas, IA de Windows, publicidad, privacidad, efectos. Se deshace desde el Historial |
| Desinstalar a fondo | Programas, apps de la Store, juegos de Steam, componentes ocultos. Busca restos con un puntaje de confianza adaptado de Bulk Crap Uninstaller (Apache 2.0) |
| Mantenimiento completo | Punto de restauración y después Seguridad, Actualizar, Limpiar, Optimizar, Reparar Windows y Drivers, en el orden del menú. Deja marcado solo lo recomendado: de Optimizar, solo publicidad, sugerencias y privacidad de Windows (inicio, apps de fondo, apps de Windows, IA, Edge y efectos van sin marcar); de Limpiar, todo menos restos de programas; de Actualizar, todo menos quitar o volver atrás; de Reparar, DISM, SFC, chkdsk y Windows Update |
| Historial de cambios | Todo lo que cambió la app, con vuelta atrás (incluye volver a la versión anterior de lo actualizado) |
| Recuperar archivos | Archivos borrados (también de la papelera vaciada) en discos NTFS, pendrives y tarjetas FAT32/exFAT, con nombre, carpeta y % recuperable; papelera, copias automáticas de AutoCAD/Office y copias de Windows. Filtros por tipo, fecha, carpeta y disco, con buscador por nombre en los resultados |
| Ficha técnica | Página imprimible: arriba un resumen para cambiar o sumar partes (qué RAM comprar y cuánta entra, discos y conexiones M.2/SATA, zócalo, placa, ranuras, Wi-Fi, USB, requisitos de Windows 11) y después el detalle de cada componente. La batería solo aparece en notebooks |
| Ajustes | Se abre desde "Ajustes" abajo del menú o la ⓘ de arriba. Ajustes (saludo, qué abrir, colores, avisos, ícono en el escritorio en la Store), Actualizaciones, Tus datos, Ayuda y soporte (reportar un problema, guía de bienvenida, página de soporte) y Créditos y licencias |

**Puntaje:** cada hallazgo resta (FALLA 30, REVISAR 12, MEJORA 4). Por categoría: `100 · e^(-penalización/70)`. Total: Hardware 30 %, Windows 25 %, Seguridad 25 %, Rendimiento 20 %. Con alguna FALLA, el total no pasa de 69.

## 5. Arquitectura técnica

- **Lenguaje:** PowerShell 5.1 + WPF. El diseño de la ventana está en `ui/Ventana.xaml` (desde la 3.8.5), con marcadores `{{CLAVE}}` que se reemplazan con la paleta del tema (`$Pal`), `{{NAV}}` (menú) y `{{NAVAJUSTES}}`.
- **Ficha de cada sección** (`ui/Secciones.ps1`, desde la 3.8.5): título, descripciones, nota, qué revisa, cuánto tarda, texto del botón, resumen y palabras del buscador, todo junto por sección. De ahí se arman `$ModInfo`, `$ModSub`, `$ModCorto`, `$ModNota`, `$ModRevisa`, `$ModDura`, `$ModVerbo`, `$ModResumen` y `$Claves`. En el mismo archivo están `$ReglasGrupo` y `$DefectoGrupo`: el ícono y el color de cada grupo de las listas (por sección y generales). Si un grupo queda con el ícono genérico, la prueba de la ventana lo avisa.
- **Módulos en runspaces**, para que la ventana no se congele.
- **Motor común** (`core/Tareas.ps1`): analizar → lista marcable → aplicar → registrar. `Get-TamanoCarpeta -SoloBorrables` mide sin contar archivos en uso.
- **Partes en C#** compiladas al vuelo: `core/Escaner.cs` y `core/BuscaRestos.cs`.
- **`core/Common.ps1`:** `$McKayVersion`, `$McKayRepo` (`PDC-Corp/McKay-System`), `$McKayWeb`, `$McKaySoporte`, `$McKayBuzon` (URL del buzón de reportes), `$McKayStore`, ajustes, registro (`Write-McKayLog`) y `Start-PSOculto`.
- **Permisos de administrador:** `core/Elevado.ps1` es un ayudante que corre con permisos y atiende varios pedidos numerados (`pedido.N.json` → `log.N`, `estado.N`, `resultado.N`, `fin.N`) en una carpeta temporal, así Windows pide permiso una sola vez. Solo corre módulos de `modules\`. Se cierra al cerrar la ventana o tras 5 minutos sin pedidos. **Seguridad (3.8.5):** la ventana le pasa una clave al azar al abrirlo (`-Clave`) y firma cada pedido (`pedido.N.firma`, HMAC-SHA256); un pedido sin firma o con firma mala se rechaza. Además nunca acepta `resto:` (borrar) sobre la raíz de un disco, dentro de Windows o sobre las carpetas principales en sí (Archivos de programa, ProgramData, Usuarios, la carpeta del usuario), ni `destino:` (guardar lo recuperado) dentro de Windows o de Archivos de programa. Limitación honesta: un programa malicioso que ya corre en la misma cuenta podría, con mucho trabajo, leer la clave de la memoria de la ventana; esto frena lo simple y limita el daño. El lado de la ventana es `core/ElevadoCliente.ps1`. Errores: `PERMISO_NEGADO` (la persona canceló el aviso de Windows) y `SIN_ELEVACION|...` (Windows no dejó: rechazo instantáneo, error al lanzar, el ayudante no arrancó o arrancó sin permisos y dejó `sin_permisos`).
- **Límite de reportes:** el buzón acepta 20 por hora y 60 por día en total; además la app deja mandar 3 por hora desde cada PC (`reportes.txt` en los datos del usuario) y la página de soporte 3 por hora desde cada navegador.
- **Reportar un problema:** `core/Reporte.ps1` arma el informe, oculta datos personales, revisa los adjuntos (`Test-AdjuntoReporte`) y arma el envío (`New-EnvioReporte`). La ventana lo manda al buzón en otro hilo; si falla o `$McKayBuzon` está vacío, usa el correo de la persona (mailto o Gmail).
- **Recuperar archivos:** `core/Recuperar.cs` (C# 5) abre la unidad en crudo (`\\.\X:`, solo lectura) y busca borrados: NTFS recorre la `$MFT` (con su lista de atributos si la tabla está muy partida) y mira el `$Bitmap` para el % recuperable; reconoce los pares `$R`/`$I` de la papelera vaciada y devuelve el nombre original y la fecha exacta; FAT32 y exFAT recorren las carpetas (en FAT32 se supone el archivo junto, y los nombres cortos 8.3 pierden la primera letra). Antes de mostrar, lee los primeros bytes y compara con la firma del tipo (si son ceros = SSD que ya lo borró). **Búsqueda a fondo** (`Recupera.Tallar`, opción `opc:profundo`): recorre solo el espacio libre, cluster por cluster, busca el comienzo de cada tipo y mide el final leyendo su estructura (JPG por marcadores, PNG por bloques hasta IEND, GIF, BMP y WAV/AVI/WEBP por su tamaño, PDF hasta el último %%EOF cercano, ZIP/DOCX/XLSX/PPTX hasta el fin del directorio central, MP4/MOV/HEIC por cajas). Los planos DWG no dicen su tamaño: se toma hasta donde termina el espacio libre (por eso "en parte"). Los nombres no vuelven: "Foto recuperada 1.jpg" o "Foto del 2026-12-10 14.22.jpg" si la foto tiene fecha EXIF. **Historial de archivos:** busca `X:\FileHistory\usuario\PC\Data\...` en todos los discos y toma la versión más nueva de lo que ya no existe. `Recupera.ImagenDisco` sirve solo para probar con una imagen de disco en vez de una unidad. `modules/Recuperar.ps1`: fase `Elegir` (preguntas) y fase `Resultados`; Ids `rec|X|clave|nombre|carpeta`, `papelera|ruta $R`, `copia|ruta|ext nueva`, `version|dispositivo|ruta relativa` y `destino:carpeta` al aplicar. Las copias de Windows se abren con un acceso temporal (`mklink /d` en TEMP, se cierra con `rmdir` sin `/s`). La búsqueda corre con permisos: la ventana le pasa los datos de la persona (`ctx:sid`, `ctx:temp`, `ctx:appdata`, `ctx:local`, `ctx:carpeta:clave:ruta`) para no usar los de otra cuenta de administrador.
- **Rueda del mouse:** `PreviewMouseWheel` de la ventana + `$TimerRueda` en `McKaySystem.ps1`; las listas con estilo `Lista` usan `CanContentScroll=False`.
- **Lanzador `McKay System.exe`** (`lanzador/McKaySystem.cs`, C# 5): sin argumentos abre la app sin consola; `--ps <script> [--esperar]` corre un script oculto; `--instalar` es el instalador (baja el zip, verifica SHA256, copia a `%LOCALAPPDATA%\McKaySystem\app`).
- **Modo Store:** `$McKayStore` es verdadero si corre desde `WindowsApps` o con `MCKAY_STORE=1`. No consulta GitHub ni ofrece actualizar.
- **Datos del usuario:** `%LOCALAPPDATA%\McKaySystem\` → `informes`, `historial`, `manual`, `logs`, `respaldos`.

- **Idiomas (3.9.0): castellano, inglés y portugués (Brasil).** El castellano (con «vos») es el original y no cambia. `core/Idioma.ps1` elige el idioma: variable `MCKAY_IDIOMA` → `Idioma` de ajustes.json (`auto`, `es`, `en`, `pt`) → idioma de Windows (es→es, pt→pt, cualquier otro→en). Se cambia en Ajustes › Idioma (pide reabrir). `Tr "texto"` busca el texto en castellano en `app/idiomas/en.json` o `pt.json` (clave = texto en castellano, valor = traducción); si no está, lo deja en castellano. Plantillas: `{0}` es cualquier texto, `{0:n}` solo un número; lo que entra en `{0}` también se traduce. Un texto de varias oraciones que no tiene clave se traduce oración por oración, y uno de varias líneas, línea por línea. Las claves distinguen mayúsculas («Completo» y «completo»): por eso el archivo se lee con el lector de .NET y no con `ConvertFrom-Json`. Dónde se aplica: el XAML antes de armar la ventana (`Convert-XamlIdioma`), las listas (`Convert-ListaIdioma`), los ítems de los módulos (se guardan `GrupoEs`, `TituloEs`, `DetalleEs` para la lógica y se muestra lo traducido), los diálogos, el informe y la ficha técnica (`Convert-HtmlIdioma` traduce el texto visible del HTML), el TXT para IA (`Convert-TextoIdioma`) y la consola de pruebas manuales. Lo que **queda en castellano a propósito:** el registro técnico y el contenido de «Reportar un problema» (para que Juan los entienda). **Licencia:** el texto oficial es el castellano; en inglés y portugués la app muestra primero la traducción de cortesía (`app/licencias/Licencia-Orion.en.txt` / `.pt.txt`) y después el texto oficial. **Pruebas:** la sección 3b de `ci/Probar.ps1` abre la ventana en en y pt y lista las líneas `FALTA(en|pt):` (textos sin traducir que aparecieron); casi todas son nombres de programas, rutas o datos. **Para sumar un texto nuevo:** escribirlo en castellano como siempre y agregar su clave en los dos JSON; si no se agrega, se ve en castellano (no se rompe nada).
- **Página en otros idiomas:** `en/` y `pt/` se arman con `python3 ci/web-idiomas.py` desde las páginas en castellano (index, soporte, privacidad, licencia). Si se cambia un texto en castellano, hay que cambiarlo también en la lista del script; si no, el script avisa «FALTA» y no deja la página a medias. La privacidad y la licencia en inglés y portugués dicen que son traducciones de cortesía y enlazan al texto oficial.

### Estructura del repositorio

```
run.ps1                 instalador de una línea (solo ASCII)
index.html              página web (GitHub Pages)
en/, pt/                la página en inglés y portugués (las arma ci/web-idiomas.py)
privacidad.html         política de privacidad
soporte.html            página de soporte (correo + formulario al buzón)
buzon/                  Buzon.gs (script de Google) y COMO-ACTIVARLO.md
LICENSE                 Licencia Orión 2.0 (mismo texto que app/licencias)
licencia.html           la licencia en la página: lee app/licencias/Licencia-Orion.txt al abrirse (un solo texto)
descargas/              McKay-System.exe que ofrece la página (lo actualiza publicar.yml)
capturas/               capturas reales de la app para la web
lanzador/McKaySystem.cs código del McKay System.exe
app/
  McKaySystem.ps1       la app (ventana WPF)
  version.txt           versión; cambiarla en main publica una versión nueva
  novedades.json        cambios de cada versión
  licencias/            Licencia-Orion.txt (oficial), .en.txt y .pt.txt (traducciones de cortesía), Apache-2.0.txt y MIT-ntfstool.txt
  idiomas/              en.json y pt.json: traducciones (clave = texto en castellano)
  core/                 Common, Tareas, Elevado, ElevadoCliente, Reporte, Escaner.cs, BuscaRestos.cs, Recuperar.cs...
  modules/              un archivo por sección
  ui/                   Ventana.xaml (diseño), Secciones (ficha de cada sección), Temas, Inicio, Espacio, Version, Prueba (prueba automática de la ventana)
ci/                     Probar.ps1, Modulo.ps1, ProbarRecuperar.ps1 y Disco.ps1 (discos virtuales de prueba)
store/                  identidad, manifiesto, ArmarMsix.ps1, logos y FICHA-TIENDA.md
.github/workflows/      pruebas.yml, publicar.yml, vista-previa.yml
docs/                   este documento y otros
```

## 6. Pruebas y publicación automática (GitHub Actions)

- **`pruebas.yml`:** corre `ci/Probar.ps1` en un Windows de GitHub: sintaxis, C#, lanzador, ventana en los 3 temas, módulos y el ayudante con permisos (incluye que rechace pedidos sin firma o peligrosos). Para una rama se lanza a mano (workflow_dispatch). Después corre **PSScriptAnalyzer** (revisión de código de Microsoft): solo avisa, no hace fallar. Con la opción `capturas_web` (`gh workflow run pruebas.yml --ref <rama> -f capturas_web=true`, y `-f capturas_idioma=en|pt|todos` para otros idiomas; esas capturas terminan en `-en` / `-pt`) además hace un diagnóstico real y saca las capturas para la página (líneas `CAPTURA64` en el registro); en las capturas la tarjeta del equipo dice «Notebook Lenovo IdeaPad / Windows 11 Home» para no mostrar la máquina virtual. No crear ramas aparte para capturas.
- **`publicar.yml`:** se dispara cuando cambia `app/version.txt` en `main`. Corre las pruebas, arma `McKay-System.zip`, `McKay-System.exe`, sus `.sha256` y `McKay-System-para-Store.msix`, y crea la etiqueta y el release solo.
- **Recuperar archivos** se prueba con discos virtuales (VHD) que crea Windows con diskpart (`ci/Disco.ps1`): NTFS, FAT32 y exFAT. Se ponen archivos, se borran (algunos por la papelera, que se vacía), se busca, se recupera y se compara byte por byte con el original; se prueban los filtros, que no deje guardar en el mismo disco y que después de llenar el disco no prometa nada que salga roto. También el módulo completo con papelera, copia .bak de AutoCAD y una copia de Windows (sección 7 de `ci/Probar.ps1`). La búsqueda a fondo se prueba con archivos reales (JPG, PNG, GIF, BMP, PDF, DOCX, MP4, WAV y un plano) en discos formateados (FAT32, exFAT y NTFS): tienen que salir idénticos. El Historial de archivos se prueba con una copia armada en el disco virtual.
- **`vista-previa.yml`:** capturas de todas las pantallas (push a la rama `vista-previa`).

**Cómo publicar una versión:** cambiar el código, sumar la entrada en `app/novedades.json` (arriba de todo), subir la versión en `app/version.txt` **y** en `$McKayVersion` de `core/Common.ps1`, y hacer push a `main`.

## 7. Microsoft Store

- **Publicada y aprobada:** 3.5.1. ID de la Store `9P3FZHGJWW7B`.
- **Cada versión nueva para la Store:** bajar `McKay-System-para-Store.msix` del release de GitHub y subirlo en Partner Center con "Iniciar actualización" → Paquetes (borrar paquetes viejos sin enviar) → Novedades → Enviar.
- El `.msix` **no se instala con doble clic** fuera de la Store (no está firmado; lo firma Microsoft al publicar). Para probar fuera de la Store se usa el instalador o el zip de la página.
- La Store no acepta dos veces el mismo número de versión: cada paquete nuevo lleva versión más alta.
- `store/FICHA-TIENDA.md` tiene todos los textos de la ficha, la justificación de `runFullTrust` y el aviso de Apache para Microsoft.

## 8. Página web

- **Regla (desde 3.8.4): la página no menciona ni enlaza a GitHub.** Solo queda la dirección github.io (un dominio propio cuesta plata; Juan decidió dejarla).
- Secciones: portada (con «Nuevo: Recuperar archivos»), números, "¿Te suena?", funciones con capturas (Diagnóstico, ¿Qué le pasa a mi PC?, Limpiar y Recuperar archivos con el motor Aurora), las 17 secciones agrupadas como el menú de la app, seguridad, comparación, "Lo nuevo" (texto fijo y sencillo, sin lista por versión), descargas, preguntas, llamado final y pie.
- Cambiador de capturas en la portada: Daedalus/Oscuro/Claro × Inicio/Diagnóstico/Recuperar archivos (`capturas/colores-<tema>[-diagnostico|-recuperar-resultados].webp`, salen de las capturas de la prueba de interfaz).
- **Descargas:** dos tarjetas: Microsoft Store y el instalador `McKay-System.exe`, que se sirve desde la propia página (`descargas/McKay-System.exe`). Al publicar una versión, `publicar.yml` copia el .exe nuevo ahí y lo sube a main. Sin comando ni ZIP en la página (siguen adjuntos en la versión, para uso interno).
- El número de versión de la página se lee de `app/version.txt` (misma dirección).
- Pie: «Licencia Orión 2.0» enlaza a `licencia.html` (mismo texto que `app/licencias/Licencia-Orion.txt`: si cambia uno, cambiar el otro). `privacidad.html` habla del "servicio que aloja las descargas" en lugar de nombrar a GitHub.

## 9. Licencia Orión 2.0 (versión actual)

Desde la 3.8.4 (Juan decidió "sellar" la app: más privada, pero gratuita). Preámbulo: McKay System es gratuito y está hecho para ayudar; la licencia da permiso de uso y el programa sigue siendo de PDC. Secciones: 1. Qué podés hacer (usarlo sin costo, en tus equipos y los de otros para ayudarlos; recomendarlo con los enlaces oficiales). 2. Qué no podés hacer sin autorización (copiar o distribuir fuera de los enlaces oficiales, modificar o desarmar el código, usar código/textos/diseño/nombre/logo/motor Aurora, venderlo, quitar avisos). 3. Propiedad. 4. Componentes de terceros (Apache 2.0 y MIT, en Ver licencias). 5. Sin garantía (desde la 3.8.5, aviso corto pedido por Juan: «se ofrece tal como está… revisá lo que vas a hacer y guardá tus archivos importantes. PDC no se hace responsable por pérdidas de datos ni por el uso que se le dé a la app, incluida la recuperación de archivos»; sin nombrar países). 6. Microsoft Store. 7. Privacidad. 8. Cambios. Texto en `app/licencias/Licencia-Orion.txt` y `LICENSE`. **Aceptación (3.8.5):** al abrir la app por primera vez (y una vez al actualizar) aparece «Antes de empezar» (`ovTerminos`) con tres frases y «Aceptar y empezar» / «Salir». Se guarda `TerminosAceptados` (valor de `$McKayTerminos`, hoy `Orion-2.0`) y `TerminosFecha` en ajustes.json. Si la licencia cambia de forma importante, cambiar `$McKayTerminos` y se vuelve a pedir. En Partner Center conviene pegar la licencia en «Términos de licencia adicionales».

### Orión 1.0 (anterior, corta)

Secciones: 1. Uso (gratis, en tus equipos y para ayudar a otros; compartir enlaces oficiales o copias sin modificar). 2. Restricciones (sin autorización no se modifica, no se distribuye modificado, no se reutiliza código/textos/nombre/logo, no se vende, no se quita el aviso). 3. Sin garantía. 4. Microsoft Store. 5. Privacidad ("McKay System no recopila datos personales. Solo se envía lo que vos elijas mandar desde «Reportar un problema»."). Titular: PDC. Contacto: mckaysystem.soporte@gmail.com.

No menciona a Claude, ni código abierto, ni GitHub, ni terceros (la atribución está en Acerca de y `Apache-2.0.txt` sigue en el paquete).

## 10. Historial de versiones

| Versión | Qué trajo |
|---|---|
| 1.x – 2.x | Época "Taller PC" |
| 3.0.0 – 3.4.1 | Pruebas automáticas, McKay System, Licencia Orión, temas, Daedalus, `McKay System.exe` |
| 3.5.0 / 3.5.1 | Modo Store, privacidad, identidad de Partner Center, primer MSIX. **Aprobada en la Store** |
| 3.6.0 | Reportar un problema, aviso de secciones en segundo plano, Actualizar verifica de verdad, saludo con nombre |
| 3.6.1 | Barras de puntaje reales, aviso de "Abrir con permisos", Acerca sobria, créditos; Limpiar con totales reales, restos borrados del todo, papelera medida con sus archivos, lo liberado por ítem; un solo permiso de administrador por sesión |
| 3.6.2 | Volver atrás solo desde el Historial (sacado de Optimizar y Actualizar); botón de la Store en la página |
| 3.6.3 | Licencias dentro de la app; se eliminó `AVISOS-DE-TERCEROS.md` |
| 3.6.4 | Licencia corta y prolija; nueva cuenta de GitHub `PDC-Corp` y página en `pdc-corp.github.io` |
| 3.6.5 | Reportar directo a soporte (buzón, correo opcional, capturas); aviso para abrir como administrador cuando Windows no deja pedir permisos; arreglo de Optimizar ("Cannot bind argument to parameter 'Path'"); rueda del mouse suave; Dédalo pasa a llamarse Daedalus; página de soporte |
| 3.6.6 | Actualizar desde la app sin que quede a medias (cambio de carpetas en un paso, se vuelve a abrir sola); último análisis guardado por sección (con vencimiento); ficha técnica completa con resumen para cambiar partes; guía con dibujos para abrir como administrador; ícono en el escritorio en la versión de la Store (preguntando); novedades reescritas para el usuario |
| 3.8.3 | Tiempo estimado y tiempo que falta en Recuperar archivos; color cobre del motor Aurora; Ver licencias con terceros; aviso de Windows sin actualizar hace más de un año; ficha de notebooks sin la frase de piezas cambiables |
| 3.8.2 | Recuperar archivos: búsqueda a fondo por contenido (opcional; también con el disco formateado), Historial de archivos de Windows, pendrives FAT32 grandes, "se puede intentar" cuando el comienzo sigue ahí, carpeta raíz bien mostrada |
| 3.8.1 | Recuperar archivos presenta su motor: Aurora (créditos y nota de la sección) |
| 3.8.0 | Recuperar archivos: papelera (también vaciada), copias automáticas de AutoCAD y Office, copias de Windows y archivos borrados en NTFS, FAT32 y exFAT |
| 3.9.0 | Idiomas: inglés y portugués (Brasil) además del castellano, en la app, el informe, la ficha técnica, la licencia (traducción de cortesía) y la página (`en/`, `pt/`); fichas de la Store en los tres idiomas |
| 3.9.1 | Listas rápidas con miles de resultados (virtualización, filtro con espera de 250 ms); Recuperar busca en recientes, copias vivas (con firma de formato) y carpetas de guardado de AutoCAD, avisa de papeleras en la nube; cada pregunta exige respuesta y la fecha es de una sola opción con fecha explícita |
| 3.9.2 | Recuperar: «Marcar todo» en los resultados; después de recuperar, «Recuperar otra cosa» vuelve a la misma lista (lo recuperado queda anotado); la búsqueda no vence por tiempo ni por suspender; la PC no se suspende mientras busca o recupera |
| 3.8.5 | Inicio como el Administrador de tareas (gráficos del último minuto, tarjeta de Disco, tabla de lo que más consume); 6 ajustes nuevos en Optimizar (servicio de telemetría, widgets, compartir actualizaciones, grabación de juegos, publicidad de la pantalla de bloqueo, «Terminá de configurar»); tiempo estimado en palabras; ayudante con permisos con firma y control de rutas; límite de reportes; textos más legibles; diseño en `ui/Ventana.xaml` y fichas en `ui/Secciones.ps1`; aviso legal corto en la Licencia Orión 2.0 |
| 3.8.4 | Licencia Orión 2.0, app sin menciones a GitHub, ajustes del cobre y del chip del motor Aurora; página nueva sin GitHub |
| 3.7.0 | Menú en grupos (Revisar, Mantener, Reparar, Herramientas), Ajustes fijo abajo, guía de bienvenida, marca PDC, Ajustes y acerca de reordenado, textos nuevos para la Store y la web |

## 11. Problemas que aparecieron y cómo se resolvieron

- **Barras del Inicio siempre al 50 %:** WPF no tomaba objetos `GridLength` desde PowerShell. Se pasan como texto (`"84*"`).
- **Limpiar anunciaba 10 GB y liberaba 500 MB:** sumaba archivos en uso, estimaciones y cosas que iban a la papelera. Se corrigió (ver regla en la sección 3).
- **"Abrir con permisos" no hacía nada:** el error se tragaba en silencio. Ahora muestra un aviso. En la versión de la Store puede que Windows no lo permita; no se confirmó.
- **Windows pedía permiso dos veces en Limpiar:** se hizo el ayudante compartido.
- **El `.msix` no se instala fuera de la Store:** es normal, no está firmado.
- **GitHub bloqueaba subir etiquetas desde la sesión:** el flujo de publicación crea la etiqueta solo.
- **"Acceso denegado" al actualizar:** el antivirus bloqueaba `irm | iex`; hay caminos alternativos.
- **Optimizar: "Cannot bind argument to parameter 'Path' because it is an empty string":** en PCs sin actualizar hay apps de Windows sin carpeta de instalación, y `Join-Path` con texto vacío corta todo el análisis (aunque esté `SilentlyContinue`). Se saltean. Lo mismo con carpetas especiales que no existen (`GetFolderPath` devuelve vacío): Inicio en Optimizar, Videos/Imágenes/Documentos en "Qué ocupa el disco".
- **Actualizar desde la app dejaba la app rota (hasta la 3.6.5):** el instalador heredaba como carpeta de trabajo la carpeta de la app, y Windows no deja borrar una carpeta que un programa tiene como carpeta de trabajo. Borraba los archivos, fallaba al borrar la carpeta y no llegaba a copiar la versión nueva: el ícono quedaba apuntando a nada. Desde la 3.6.6: el instalador trabaja desde TEMP, espera a que se cierre la app (`--instalar --esperar <pid>`), prepara la versión nueva en `app.nueva` y cambia las carpetas de nombre (`app` → `app.anterior`, `app.nueva` → `app`). Si no puede, no toca nada y vuelve a abrir la versión que estaba. Lo mismo en `run.ps1` y en "volver a la versión anterior". Hay una prueba automática que lo simula (sección 6 de `ci/Probar.ps1`). Ojo: quien tenga la 3.6.5 o anterior actualiza con el instalador viejo; si le queda rota, se arregla bajando el `.exe` de la página (no se pierde nada).
- **Optimizar, "¿Qué le pasa a mi PC?" y Mantenimiento se cortaban con "The parameter is incorrect":** `Get-WinEvent` corta todo cuando un registro de Windows está apagado o no existe, aunque tenga `-ErrorAction SilentlyContinue`. En el Mantenimiento, eso frenaba Reparar y Drivers. Ahora cada consulta va dentro de `Invoke-SinCorte { ... -ErrorAction Stop }` (en `core/Common.ps1`). Las pruebas no lo veían porque `ci/Modulo.ps1` daba por bueno un módulo cortado; ahora lo marca como falla, con el motivo.
- **"The system cannot find the file specified" al recorrer carpetas:** `Get-ChildItem -Recurse` corta todo si un archivo desaparece mientras recorre (pasa en temporales), aunque tenga `SilentlyContinue`. Desde la 3.7.0 todos los recorridos van dentro de `Invoke-SinCorte` (lo ya contado se conserva).
- **Actualizar se cortaba con "op_Subtraction":** a veces Windows no informa la fecha de las firmas de Defender y `(Get-Date) - $null` corta todo. Desde la 3.7.0 se revisa que sea una fecha (Actualizar y Seguridad). `ci/Modulo.ps1` ahora muestra también la pila del error (línea real dentro del módulo).
- **Listas que saltaban de golpe con la rueda:** el `ListBox` agrupado se desplazaba de a filas enteras. Se pasó a píxeles y con movimiento suave.
- **Buzón: "No cuentas con el permiso para llamar a MailApp.sendEmail":** el permiso de Google quedó a medias (varias cuentas abiertas en Chrome mezclan la autorización). Se arregla borrando el acceso en myaccount.google.com/connections y ejecutando `probarCorreo` en una ventana de incógnito, marcando todas las casillas. Después de cambiar el código hay que publicar una **nueva versión** de la implementación. El buzón manda siempre a `DESTINO` (fijo) y devuelve el `detalle` del error.
- **Variables de PowerShell que se pisan:** PowerShell no distingue mayúsculas de minúsculas en los nombres de variables: `$tipos` y `$Tipos`, o `$sombras` y `$script:Sombras`, son la misma. Pasó dos veces en Recuperar archivos. Usar nombres distintos de verdad. También: `@(@('a','b'))` se aplana; para una lista de una lista va `@(, @('a','b'))`.
- **FAT32 en pendrives grandes: todo salía "ya no se puede recuperar" (3.8.0 y 3.8.1):** al borrar en FAT32, Windows pone en cero la parte alta del número del primer lugar del archivo. En discos chicos no se nota, pero en un pendrive de varios GB el archivo queda en un lugar mayor a 65.535 y el número apuntaba a otro lado (ocupado). Lo encontró Juan probando con su pendrive. Desde la 3.8.2 se prueban todas las posibilidades y se elige la que está libre y empieza como ese tipo de archivo. La prueba con discos virtuales ahora pone archivos más allá del lugar 65.536 (la versión anterior daba 0 %, la nueva los recupera idénticos).
- **NTFS reusa enseguida el lugar en la tabla de lo recién borrado:** si después de borrar se crea otro archivo (por ejemplo, al mandar algo a la papelera), puede quedarse con el registro del borrado y se pierde su nombre. Es así en Windows; las pruebas borran primero lo de la papelera.
- **"Optimizar no pide permisos" en algunas PCs:** Windows configurado para rechazar el pedido (o el control de cuentas apagado). Ahora se detecta y se explica cómo abrir la app como administrador.

## 12. Pendientes

- **Sellar la app (pedido de Juan):** nivel 1 (textos sin GitHub en la app) y nivel 2 (Licencia Orión 2.0) hechos en la 3.8.4. Falta el nivel 3, junto con la página: repositorio de código privado + repositorio público solo con instaladores (y que la app se actualice desde ahí), dominio propio para la página (hoy `github.io`), sacar GitHub y "código a la vista" de la web y del README. Opcional: empaquetar los scripts dentro del `.exe` para que no queden a la vista en la PC (frena al curioso, no es protección perfecta).
- **Partner Center (3.8.3):** cambiar el contacto de soporte a `https://pdc-corp.github.io/McKay-System/soporte.html`, el sitio web a `https://pdc-corp.github.io/McKay-System/` y la política de privacidad a `https://pdc-corp.github.io/McKay-System/privacidad.html`. Subir el `.msix` de la 3.8.3 (ya verificado: versión 3.8.3.0, identidad correcta, editor "juangates"), después de que Juan pruebe Recuperar archivos, y enviar, con la descripción nueva de `store/FICHA-TIENDA.md`. Si Juan cambia antes el nombre de editor, hay que cambiar `PublisherDisplayName` en `store/identidad.json` y publicar una versión nueva. Los links de Propiedades ya los cambió Juan. El buzón ya está activado y probado.
- Probar la 3.7.0 en la PC de Juan y en la que Optimizar fallaba. Juan conviene que la instale desde el `.exe` de la página: su 3.6.5 actualiza con el instalador viejo.
- En la Store: probar el ícono del escritorio y la guía para abrir como administrador cuando Microsoft publique la 3.7.0.
- Idea pendiente (Juan no la pidió todavía): análisis rápido de Defender opcional en Mantenimiento completo.
- Recuperar archivos: Juan tiene que volver a probar con su pendrive FAT32 (en la 3.8.1 daba 0 % por el error de FAT32 grande) y probar la búsqueda a fondo. Ideas para más adelante: miniaturas de fotos que guarda Windows (thumbcache) y más tipos en la búsqueda a fondo (DOC/XLS viejos, MP3, RAR).
- **Nombre viejo de GitHub:** crear una cuenta nueva llamada `juancelularmotog-hash` (con otro correo), **sin** un repositorio llamado McKay-System, para que nadie tome el nombre y GitHub siga redirigiendo a las copias viejas. Opcional.
- Probar la 3.6.x en la PC de Juan: Limpiar (totales y lo liberado), el pedido único de permisos, las barras, "Abrir con permisos" en la versión de la Store.
- "Qué ocupa el disco" sigue mandando a la papelera (se dejó así a propósito; cambiarlo solo si Juan lo pide).
- Sin resolver: "Qué ocupa el disco" a veces se cancela al cambiar de página y volver.
- 4.0 "Aurora". (La versión en inglés y portugués se hizo en la 3.9.0.)
- `docs/McKay-System-Documento-de-traspaso.pdf` es una versión vieja de este documento.

## 13. Cómo trabajamos y cómo retomar

**Cómo trabaja Juan con Claude**

- Juan escribe desde el celular, en español rioplatense (con "vos"). Respuestas **cortas, simples y sin tecnicismos**; si no entiende, pide que se lo expliques más fácil.
- Juan pide los cambios; Claude los hace en una **rama** nueva (por ejemplo `ajustes-3.6.5`), sube la versión, corre las pruebas automáticas y le cuenta qué cambió.
- **Nunca se publica ni se hace merge a `main` sin que Juan lo diga** ("publicalo", "mergealo", "sí").
- Orden de publicación: primero **en la página** (merge a `main` → se publica en GitHub) para que Juan lo pruebe; **después** se le pasa el `.msix` para la Store, verificado por dentro (identidad, versión y que estén los cambios).
- Antes de afirmar algo, se verifica (en el código, en el paquete publicado o en la página en vivo). Si algo no se pudo probar, se dice.

**Detalles técnicos para la sesión**

- Los `.ps1` van en UTF-8 **con BOM** y saltos de línea **CRLF**; hay que mantenerlos así al editar. `run.ps1` solo en ASCII.
- Después de editar, revisar el balance de llaves y que el XAML de `McKaySystem.ps1` siga siendo válido.
- Pruebas de una rama: `gh workflow run pruebas.yml --ref <rama>` y esperar el resultado.
- Commits con el pie de atribución que indique la sesión.

**Mensaje para pegar al empezar una conversación nueva** (con el repositorio `PDC-Corp/McKay-System` conectado):

> Hola. Seguimos con mi proyecto McKay System, una app de mantenimiento para Windows en PowerShell 5.1 + WPF. El repositorio es github.com/PDC-Corp/McKay-System (antes mi cuenta se llamaba juancelularmotog-hash). Antes de hacer nada, leé docs/McKay-System-Documento-de-traspaso.md, sobre todo la sección 3 (reglas), la 12 (pendientes) y la 13 (cómo trabajamos). Escribime corto y simple, en español rioplatense. Hacé los cambios en una rama, corré las pruebas automáticas y no publiques ni hagas merge a main sin que yo te lo diga. Lo que quiero hacer ahora es: [escribí acá lo que necesitás].
