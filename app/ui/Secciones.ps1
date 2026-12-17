#requires -version 5.1
<#
    MCKAY SYSTEM - Ficha de cada sección
    -----------------------------------
    Todo lo que la app dice de cada sección, en un solo lugar:
      Info    título (T), script del módulo (S) y descripción larga (D)
      Sub     la línea debajo del título
      Corto   la descripción de la pantalla de inicio del módulo
      Nota    la nota de tranquilidad al pie
      Revisa  los chips de "Qué revisa" (ícono de Segoe Fluent y texto)
      Dura    cuánto tarda
      Verbo   el texto del botón de aplicar
      Resumen el título del número grande de los resultados
      Claves  palabras para el buscador de arriba
    Al final se arman las tablas que usa el resto de la app ($ModInfo, $ModSub, etc.).
#>

$Secciones = [ordered]@{
    Inicio = @{
        Claves = 'resumen principal puntaje'
    }
    Mantenimiento = @{
        Info = @{ T = 'Mantenimiento completo'; S = 'Mantenimiento.ps1'; D = 'Analiza juntos Seguridad, Actualizar, Limpiar, Optimizar (publicidad y privacidad de Windows), Reparar Windows y Drivers, en el orden del menú (3 a 5 minutos), y te deja marcado solo lo recomendado. Revisás la lista, tocás Aplicar y se hace todo en ese orden, con un punto de restauración antes de empezar.' }
        Sub = 'Analiza todo, deja marcado lo recomendado y lo aplica en orden.'
        Corto = 'Revisa todo junto en 3 a 5 minutos y deja marcado solo lo recomendado. Vos revisás la lista y aplicás.'
        Nota = 'Se aplica en el orden del menú, con un punto de restauración antes de empezar.'
        Claves = 'todo completo un clic mantener mantenimiento general'
        Revisa = @(@('EA18', 'Seguridad'), @('E895', 'Actualizaciones'), @('E74D', 'Limpieza'), @('E713', 'Publicidad y privacidad de Windows'), @('E90F', 'Reparar Windows'), @('EC7A', 'Drivers'))
        Dura = 'Tarda de 3 a 5 minutos'
        Verbo = 'Hacer el mantenimiento'
        Resumen = 'Tareas marcadas'
    }
    Asistente = @{
        Info = @{ T = '¿Qué le pasa a mi PC?'; S = 'Asistente.ps1'; D = 'Marcá lo que le pasa a la PC. El asistente hace solo los chequeos de ese problema, te explica lo que encontró y te propone arreglos, de lo más simple a lo más profundo.' }
        Sub = 'Marcá qué le pasa y revisa solo eso.'
        Corto = 'Marcá lo que le pasa a la PC y se revisa solo eso, con arreglos de lo más simple a lo más profundo.'
        Claves = 'problema anda lenta lento se traba cuelga error falla ayuda no funciona no anda se calienta pantallazo azul sonido no se escucha bateria'
    }
    Diag = @{
        Claves = 'diagnostico analizar revisar salud estado puntaje informe hardware disco ram bateria'
    }
    Rendimiento = @{
        Info = @{ T = 'Rendimiento'; S = 'Rendimiento.ps1'; D = 'Prueba de velocidad del procesador, la memoria y el disco, comparada con valores típicos y con tus mediciones anteriores. Además busca lo que frena la PC. Tarda alrededor de un minuto; conviene tener el cargador enchufado y no usar la PC mientras mide.' }
        Sub = 'Velocidad real del procesador, la memoria y el disco.'
        Corto = 'Mide la velocidad real del procesador, la memoria y el disco, y la compara con valores típicos y con tus mediciones anteriores.'
        Claves = 'rendimiento velocidad lenta lento rapido procesador memoria ram disco ssd arranque benchmark'
        Revisa = @(@('E770', 'Procesador'), @('E770', 'Memoria RAM'), @('EDA2', 'Disco'), @('E7F4', 'Placa de video'), @('E7E8', 'Plan de energía'), @('E946', 'Qué conviene mejorar'))
        Dura = 'Tarda alrededor de 1 minuto'
        Verbo = 'Aplicar'
    }
    Red = @{
        Info = @{ T = 'Internet y red'; S = 'Red.ps1'; D = 'Mide la velocidad, la estabilidad y la señal del Wi-Fi, compara servidores DNS y revisa si tu canal está saturado. Tarda 1 a 2 minutos; no uses internet mientras mide. Guarda cada medición para comparar.' }
        Sub = 'Velocidad, estabilidad, Wi-Fi y servidores DNS.'
        Corto = 'Mide la velocidad, la estabilidad y el Wi-Fi, y compara servidores DNS. Mientras mide, no uses internet.'
        Claves = 'internet red wifi wi-fi lento conexion velocidad ping dns señal router'
        Revisa = @(@('EC4A', 'Velocidad'), @('E701', 'Estabilidad (ping)'), @('E701', 'Señal y canal del Wi-Fi'), @('E774', 'DNS más rápido'))
        Dura = 'Tarda de 1 a 2 minutos'
        Verbo = 'Aplicar'
    }
    Espacio = @{
        Info = @{ T = 'Qué ocupa el disco'; S = 'Espacio.ps1'; D = 'Elegís qué discos revisar y te muestra qué ocupa lugar, separado en: lo que se puede borrar, lo tuyo (videos, descargas, capturas), juegos y Windows. Lo seguro se borra desde acá y va a la papelera.' }
        Sub = 'Qué ocupa lugar en tus discos, y borrar desde acá lo que es seguro.'
        Corto = 'Te muestra qué ocupa lugar en tus discos, separado en lo que se puede borrar, lo que es tuyo, juegos y Windows. Lo seguro se borra desde acá mismo y va a la papelera.'
        Nota = 'Lo que borrás desde acá va a la papelera: si te arrepentís, lo recuperás.'
        Claves = 'espacio disco lleno que ocupa pesa pesado carpetas archivos grandes videos juegos documentos descargas grabaciones capturas'
        Verbo = 'Borrar'
        Resumen = 'Para borrar'
    }
    Seguridad = @{
        Info = @{ T = 'Seguridad'; S = 'Seguridad.ps1'; D = 'No hace análisis de virus (para eso está Windows Defender): revisa lo que Defender no te muestra. Las amenazas que encontró y los rastros que dejaron, programas de acceso remoto (AnyDesk, TeamViewer...) y cuentas de administrador que no son la tuya, carpetas compartidas y red, escondites típicos de virus (tareas, servicios, registro), navegador secuestrado, macros de Office y protecciones de Windows apagadas. Antes de cambiar algo guarda una copia.' }
        Sub = 'Rastros de virus, acceso remoto, red y protecciones de Windows.'
        Corto = 'Revisa lo que Defender no te muestra: rastros de virus, acceso remoto, cuentas, red y protecciones apagadas. No es un antivirus.'
        Claves = 'seguridad virus antivirus defender firewall malware hackeo extensiones proxy hosts extension archivos ocultas anydesk teamviewer acceso remoto estafa cuentas compartida smb dns ransomware macros navegador secuestrado'
        Revisa = @(@('E7BA', 'Rastros de virus'), @('E77B', 'Acceso remoto y cuentas'), @('E701', 'Red y carpetas compartidas'), @('E72E', 'Escondites de virus'), @('E774', 'Navegador y Office'), @('EA18', 'Protecciones de Windows'))
        Dura = 'Tarda menos de 1 minuto'
        Verbo = 'Arreglar'
        Resumen = 'Arreglos marcados'
    }
    Actualizar = @{
        Info = @{ T = 'Actualizar'; S = 'Actualizar.ps1'; D = 'Primero lo urgente: programas con fallas de seguridad conocidas o que ya no tienen soporte. Después, componentes que algún programa pidió y no están (Visual C++, .NET, WebView2: nada se instala por las dudas), versiones nuevas de tus programas con winget y firmas de Defender. Si una actualización te trae problemas, desde el Historial de cambios volvés a la versión anterior. Windows Update no se toca: de eso ya se encarga Windows.' }
        Sub = 'Tus programas y Defender. Windows Update lo sigue manejando Windows.'
        Corto = 'Busca versiones nuevas de tus programas, los que tienen fallas de seguridad y los componentes que faltan. Si una actualización trae problemas, desde acá volvés a la anterior.'
        Nota = 'Antes de instalar se crea un punto de restauración.'
        Claves = 'actualizar actualizacion programas versiones winget visual c++ net webview defender inseguro'
        Revisa = @(@('E895', 'Programas desactualizados'), @('EA18', 'Con fallas de seguridad'), @('E7BA', 'Sin soporte'), @('E7B8', 'Componentes que faltan'), @('EA18', 'Lista de virus de Defender'))
        Dura = 'Tarda de 1 a 2 minutos'
        Verbo = 'Actualizar'
    }
    Limpiar = @{
        Info = @{ T = 'Limpiar'; S = 'Limpiar.ps1'; D = 'Solo cosas de Windows, de drivers y de programas: temporales, registros viejos, volcados de errores, drivers viejos que ya no se usan, restos de instaladores de NVIDIA y AMD, caché de navegadores y de apps instaladas (Discord, Teams, Steam, Battle.net, EA, Ubisoft, Riot, Xbox, Adobe...), espacio de puntos de restauración y restos de programas desinstalados (incluidos accesos directos rotos del menú Inicio). Tus archivos (Escritorio, Documentos, Descargas, Imágenes, Videos, Música y OneDrive) tienen un candado: nunca se tocan.' }
        Sub = 'Solo Windows, drivers y apps. Tus archivos nunca se tocan.'
        Corto = 'Encuentra temporales, cachés y restos que Windows y los programas van acumulando. Tus archivos personales nunca se tocan.'
        Nota = 'Tus carpetas personales tienen candado: nunca se tocan.'
        Claves = 'limpiar espacio disco lleno liberar temporales basura cache papelera drivers viejos juegos battle.net ea ubisoft riot xbox adobe premiere accesos directos rotos'
        Revisa = @(@('E74D', 'Temporales y cachés'), @('E774', 'Navegadores y apps'), @('EC7A', 'Drivers viejos'), @('E7B8', 'Restos de programas'), @('E770', 'Windows'))
        Dura = 'Tarda menos de 1 minuto'
        Verbo = 'Limpiar'
    }
    Optimizar = @{
        Info = @{ T = 'Optimizar'; S = 'Optimizar.ps1'; D = 'Programas y tareas programadas que arrancan solos, actualizadores que quedan corriendo de fondo, apps que siguen activas cerradas, apps que vienen con Windows y casi nadie usa, funciones de IA, Edge de fondo, publicidad, privacidad básica y efectos visuales. Cada ajuste se puede deshacer desde el Historial de cambios, y después de reiniciar ves el antes y después.' }
        Sub = 'Arranque, segundo plano, publicidad y privacidad. Todo se deshace desde el Historial de cambios.'
        Corto = 'Encuentra lo que frena el arranque y lo que queda corriendo de fondo, más publicidad y privacidad. Cada cambio se deshace desde el Historial de cambios.'
        Nota = 'Cada cambio queda anotado y se deshace desde el Historial de cambios.'
        Claves = 'optimizar arranque inicio programas que arrancan segundo plano publicidad privacidad telemetria efectos tareas programadas copilot recall inteligencia artificial ia edge'
        Revisa = @(@('E7E8', 'Lo que demora el arranque'), @('E9E9', 'Programas y tareas que arrancan solos'), @('E7B8', 'Apps de fondo'), @('E72E', 'Publicidad y privacidad'), @('E734', 'IA de Windows'), @('E774', 'Edge'))
        Dura = 'Tarda menos de 1 minuto'
        Verbo = 'Optimizar'
        Resumen = 'Cambios marcados'
    }
    Desinstalar = @{
        Info = @{ T = 'Desinstalar a fondo'; S = 'Desinstalar.ps1'; D = 'Elegís programas, revisás qué se va a quitar y recién ahí se aplica: primero su propio desinstalador y después los restos que deja (carpetas y configuración). Nada se borra directo: los restos van a una carpeta de respaldo por si algo hacía falta. Incluye apps de la Microsoft Store, juegos de Steam y programas sin desinstalador. Los drivers y componentes que usan Windows u otros programas quedan ocultos (se pueden mostrar con un botón).' }
        Sub = 'El desinstalador del programa y después sus restos, con respaldo.'
        Corto = 'Elegís programas y ves qué se va a quitar antes de hacerlo: primero su propio desinstalador y después los restos que deja, que van a una carpeta de respaldo.'
        Nota = 'Los restos van a una carpeta de respaldo, no se borran.'
        Claves = 'desinstalar quitar borrar programa restos eliminar aplicacion'
        Revisa = @(@('E7B8', 'Programas y apps de la Store'), @('E7FC', 'Juegos de Steam'), @('E8B7', 'Programas sin desinstalador'), @('E74D', 'Restos con puntaje de confianza'), @('E81C', 'Copia de respaldo'))
        Dura = 'Tarda unos segundos'
        Verbo = 'Desinstalar'
        Resumen = 'Se va a hacer'
    }
    Reparar = @{
        Info = @{ T = 'Reparar Windows'; S = 'Reparar.ps1'; D = 'Herramientas oficiales de Windows en orden: punto de restauración, DISM, SFC, revisión de disco, Windows Update, red y Tienda. El análisis marca solo lo que hace falta.' }
        Sub = 'Herramientas oficiales de Windows, de la más simple a la más profunda.'
        Corto = 'Usa las herramientas oficiales de Windows (DISM, SFC y la revisión de disco) y marca solo las que hacen falta.'
        Nota = 'Antes de reparar se crea un punto de restauración.'
        Claves = 'reparar arreglar sfc dism chkdsk windows roto dañado'
        Revisa = @(@('E90F', 'Archivos de Windows (DISM y SFC)'), @('EDA2', 'Disco'), @('E895', 'Windows Update'), @('E701', 'Red'), @('E7B8', 'Microsoft Store'))
        Dura = 'Tarda 1 o 2 minutos'
        Verbo = 'Reparar'
        Resumen = 'Reparaciones marcadas'
    }
    Drivers = @{
        Info = @{ T = 'Drivers'; S = 'Drivers.ps1'; D = 'Dispositivos con problemas, drivers nuevos de Windows Update y links a la web de tu fabricante y de tu placa de video. Antes de instalar respalda todos tus drivers.' }
        Sub = 'Dispositivos con problemas y drivers nuevos, con respaldo antes.'
        Corto = 'Busca dispositivos con problemas y drivers nuevos en Windows Update. Antes de instalar, respalda los tuyos.'
        Nota = 'Antes de instalar se respaldan todos tus drivers.'
        Claves = 'drivers controladores dispositivos placa de video sonido bluetooth bios'
        Revisa = @(@('E7BA', 'Dispositivos con problemas'), @('E895', 'Drivers de Windows Update'), @('E81C', 'Copia de respaldo'))
        Dura = 'Tarda de 1 a 3 minutos'
        Verbo = 'Instalar'
        Resumen = 'Drivers marcados'
    }
    Historial = @{
        Info = @{ T = 'Historial de cambios'; S = 'Historial.ps1'; D = 'Todo lo que cambió McKay System y se puede deshacer, del más nuevo al más viejo: ajustes de Optimizar, actualizaciones, restos de programas desinstalados, configuración que quitó Limpiar o Seguridad y drivers respaldados.' }
        Sub = 'Lo que cambió la app, con su botón para volver atrás.'
        Corto = 'Junta en una lista todo lo que cambió McKay System y se puede deshacer. Elegís qué volver atrás y vuelve a como estaba.'
        Nota = 'Todo viene desmarcado: se deshace solo lo que elijas.'
        Claves = 'historial cambios deshacer volver atras restaurar recuperar respaldo arrepenti me equivoque'
        Revisa = @(@('E9E9', 'Ajustes de Optimizar'), @('E895', 'Versiones anteriores'), @('E7B8', 'Restos de desinstalados'), @('E74D', 'Lo que quitó Limpiar'), @('EA18', 'Lo que quitó Seguridad'), @('EC7A', 'Drivers respaldados'))
        Dura = 'Tarda unos segundos'
        Verbo = 'Deshacer'
        Resumen = 'Cambios para deshacer'
    }
    Recuperar = @{
        Info = @{ T = 'Recuperar archivos'; S = 'Recuperar.ps1'; D = 'Busca lo que borraste: primero lo rápido (lo que sigue en la papelera, las copias automáticas de AutoCAD y Office y las copias que guarda Windows de tus carpetas) y después en el disco, donde quedan los nombres de lo borrado. Te dice de cada archivo si se puede recuperar entero, en parte o ya no. Solo lee: nunca escribe en el disco que revisa, y lo recuperado se guarda en otro disco o un pendrive.' }
        Sub = 'Fotos, planos, documentos y más que borraste, incluso de la papelera vaciada.'
        Corto = 'Contestás qué buscás, cuándo lo borraste y dónde estaba (todo con «No sé»), y busca en la papelera, en las copias automáticas y en el disco. Cuanto antes busques, más chances hay.'
        Nota = 'Motor Aurora: hace todo lo que está a su alcance para encontrar tus archivos. Solo lee el disco, y lo recuperado se guarda en otro disco o en un pendrive.'
        Claves = 'recuperar archivos borrados borre sin querer papelera vaciada perdi foto fotos plano autocad dwg documento word excel video pendrive tarjeta undelete rescatar'
        Revisa = @(@('E74D', 'Papelera (también vaciada)'), @('E8C8', 'Copias de AutoCAD y Office'), @('E81C', 'Copias de Windows'), @('EDA2', 'Lo borrado del disco'), @('E721', 'Búsqueda a fondo por contenido'), @('E88E', 'Pendrives y tarjetas'))
        Dura = 'Tarda de unos segundos a pocos minutos'
        Verbo = 'Recuperar'
        Resumen = 'Para recuperar'
    }
    Ficha = @{
        Info = @{ T = 'Ficha técnica'; S = 'Ficha.ps1'; D = 'Una página para imprimir o mandar con todo el equipo: procesador, placa madre, cada memoria RAM (marca, modelo y ranura), placa de video, pantalla, red, discos (marca, modelo, salud, desgaste y horas de uso), batería con su historial, licencia de Windows y el último puntaje. Ideal para vender o comprar una PC usada.' }
        Sub = 'Todo el hardware (RAM, placa, discos, video) en una página.'
        Corto = 'Arma una página con todo el hardware de la PC, lista para imprimir o mandar. Sirve para vender o comprar una PC usada.'
        Claves = 'ficha tecnica especificaciones vender comprar equipo modelo imprimir'
        Revisa = @(@('E770', 'Procesador y placa'), @('E770', 'Cada memoria RAM'), @('EDA2', 'Discos'), @('E7F4', 'Video y pantalla'), @('E701', 'Red y sonido'), @('E83F', 'Batería'))
        Dura = 'Tarda unos segundos'
        Verbo = 'Generar ficha'
        Resumen = 'Secciones incluidas'
    }
}

# Tablas por campo, armadas desde las fichas (así el resto de la app no cambia)
$ModInfo = @{}; $ModSub = @{}; $ModCorto = @{}; $ModNota = @{}; $Claves = @{}; $ModRevisa = @{}; $ModDura = @{}; $ModVerbo = @{}; $ModResumen = @{}
& {   # en un bloque aparte, para que $k, $s y $par no queden sueltas en el resto de la app
foreach ($k in $Secciones.Keys) {
    $s = $Secciones[$k]
    foreach ($par in @(@('Info', $ModInfo), @('Sub', $ModSub), @('Corto', $ModCorto), @('Nota', $ModNota), @('Claves', $Claves), @('Revisa', $ModRevisa), @('Dura', $ModDura), @('Verbo', $ModVerbo), @('Resumen', $ModResumen))) {
        if ($s.Contains($par[0])) { $par[1][$k] = $s[$par[0]] }
    }
}
}

# Ícono y color de cada grupo de las listas. Se revisa en orden: primero las reglas de la sección (Mod), después las
# generales (*). El patrón se compara con el nombre del grupo en minúsculas. Si cambiás el nombre de un grupo en un
# módulo, la prueba de interfaz avisa qué grupos quedaron con el ícono genérico.
$ReglasGrupo = @(   # la coma de adelante evita que PowerShell junte todas las reglas en una sola lista
    # Grupos que usan el mismo ícono que su sección (así la prueba no los marca como genéricos)
    ,@('Limpiar', '^archivos temporales$', 'E74D', 'Azul')
    ,@('Actualizar', '^versiones nuevas$', 'E895', 'Azul')
    ,@('Red', '^velocidad$|^dns$', 'E701', 'Azul')
    ,@('Rendimiento', '^velocidad$|^energía$', 'EC4A', 'Azul')
    ,@('Asistente', '^síntomas$|^¿qué le pasa a tu pc\?', 'E897', 'Azul')
    ,@('Mantenimiento', '^limpiar$', 'E945', 'Azul')
    ,@('Historial', '^optimizar', 'E9E9', 'Azul')
    ,@('Historial', '^actualizar', 'E895', 'Azul')
    ,@('Historial', '^desinstalar', 'E7B8', 'Azul')
    ,@('Historial', '^limpiar', 'E74D', 'Azul')
    ,@('Historial', '^seguridad', 'EA18', 'Azul')
    ,@('Historial', '^drivers', 'EC7A', 'Azul')
    ,@('!Historial', '^placa de video$', 'E7F4', 'Azul')
    ,@('Espacio', 'elegí|elegi|rápido|rapido', 'EDA2', 'Azul')
    ,@('Espacio', 'se puede borrar', 'E74D', 'Verde')
    ,@('Espacio', 'revisalo vos · videos', 'E714', 'Ambar')
    ,@('Espacio', 'revisalo vos · fotos', 'E91B', 'Ambar')
    ,@('Espacio', 'revisalo vos · descargas', 'E896', 'Ambar')
    ,@('Espacio', 'revisalo vos · música|revisalo vos · musica', 'E8D6', 'Ambar')
    ,@('Espacio', 'revisalo vos · documentos', 'E8A5', 'Ambar')
    ,@('Espacio', 'revisalo vos · copias', 'E8F1', 'Ambar')
    ,@('Espacio', 'revisalo vos · datos', 'E7B8', 'Ambar')
    ,@('Espacio', 'revisalo', 'E77B', 'Ambar')
    ,@('Espacio', 'juegos', 'E7FC', 'Azul')
    ,@('Espacio', 'no tocar', 'E72E', 'Gris')
    ,@('Espacio', 'tipo de archivo', 'E8F1', 'Azul')
    ,@('Espacio', 'archivos más grandes|archivos mas grandes', 'E8A5', 'Azul')
    ,@('Recuperar', 'qué buscás|que buscas', 'E721', 'Azul')
    ,@('Recuperar', 'cuándo|cuando', 'E787', 'Azul')
    ,@('Recuperar', 'dónde|donde', 'E8B7', 'Azul')
    ,@('Recuperar', 'disco', 'EDA2', 'Azul')
    ,@('Recuperar', 'papelera', 'E74D', 'Aurora')
    ,@('Recuperar', 'copias automáticas|copias automaticas', 'E8C8', 'Aurora')
    ,@('Recuperar', 'copias de windows|historial de archivos', 'E81C', 'Aurora')
    ,@('Recuperar', 'por su contenido', 'E721', 'Aurora')
    ,@('Recuperar', 'abriste hace poco', 'E81C', 'Azul')
    ,@('Recuperar', 'siguen en tu pc', 'E8C8', 'Aurora')
    ,@('Recuperar', 'en la nube', 'E753', 'Azul')
    ,@('Recuperar', 'se pueden recuperar', 'E73E', 'Aurora')
    ,@('Recuperar', 'en parte', 'E7BA', 'Ambar')
    ,@('Recuperar', 'ya no', 'E711', 'Gris')
    ,@('Recuperar', 'tener en cuenta', 'E7BA', 'Ambar')
    ,@('Desinstalar', 'restos seguros', 'E74D', 'Verde')
    ,@('Desinstalar', 'revisalos', 'E77B', 'Ambar')
    ,@('Desinstalar', 'cómo funciona|como funciona', 'E946', 'Gris')
    ,@('Seguridad', 'amenaza|rastro|escondite', 'E7BA', 'Rojo')
    ,@('Seguridad', 'remoto|cuentas', 'E77B', 'Ambar')
    ,@('Seguridad', '^red', 'E701', 'Ambar')
    ,@('Seguridad', 'navegador|extensiones', 'E774', 'Ambar')
    ,@('Seguridad', 'exclusiones', 'E7BA', 'Ambar')
    ,@('*', '^juegos$', 'E7FC', 'Azul')
    ,@('*', 'segur|falla|sin soporte|urgente|peligr', 'E7BA', 'Rojo')
    ,@('*', 'driver|placa|dispositivo|bios', 'EC7A', 'Azul')
    ,@('*', 'deshacer|anterior|volver|respaldo', 'E7A7', 'Azul')
    ,@('*', 'antes y desp|cómo funciona|como funciona|informaci', 'E946', 'Gris')
    ,@('*', 'privacidad|publicidad|sugerencias', 'EA18', 'Violeta')
    ,@('*', 'funciones de ia', 'E734', 'Violeta')
    ,@('*', 'arranc|segundo plano|actualizadores|efectos|activas|edge', 'EC4A', 'Azul')
    ,@('*', 'app|navegador|programa|componente|tienda', 'E71D', 'Violeta')
    ,@('*', 'windows|sistema|disco', 'E770', 'Azul')
    ,@('*', 'resto|revis|papelera', 'E74D', 'Gris')
)
# Lo que se usa si ninguna regla de la sección coincide (antes de mirar las generales)
$DefectoGrupo = @{ Historial = @('E81C', 'Gris'); Espacio = @('E8B7', 'Azul'); Recuperar = @('E946', 'Gris'); Desinstalar = @('E7B8', 'Azul'); Seguridad = @('EA18', 'Verde') }
