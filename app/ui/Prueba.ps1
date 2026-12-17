#requires -version 5.1
# MCKAY SYSTEM - Prueba automática de la interfaz (McKaySystem.ps1 -Prueba)
# Se carga con punto (dot-source) desde McKaySystem.ps1 al final, en lugar de mostrar la ventana.

# ---------- Prueba automática de la interfaz (sin mostrar la ventana) ----------
# Ejecuta cada pantalla con datos de ejemplo y busca errores de programación:
# conversiones imposibles, métodos mal llamados, parámetros mal pasados.
$fallas = New-Object System.Collections.Generic.List[string]
$avisos = New-Object System.Collections.Generic.List[string]
function Probar { param([string]$Nombre, [scriptblock]$Paso)
    $Error.Clear()
    try { & $Paso } catch { $Error.Insert(0, $_) }
    foreach ($e in @($Error)) {
        $ex = $e.Exception; if (-not $ex) { continue }
        $donde = if ($e.InvocationInfo) { " (línea $($e.InvocationInfo.ScriptLineNumber): $("$($e.InvocationInfo.Line)".Trim()))" } else { '' }
        $grave = $ex -is [System.Management.Automation.MethodException] -or $ex -is [System.Management.Automation.PSInvalidCastException] -or
                 $ex -is [System.Management.Automation.ParameterBindingException] -or $ex -is [System.Management.Automation.ArgumentTransformationMetadataException] -or
                 $ex -is [System.Management.Automation.CommandNotFoundException] -or $ex.Message -match 'Cannot convert|cannot be found on this object|Unable to find type'
        if ($grave) { $fallas.Add("$Nombre`: $($ex.Message)$donde") } else { $avisos.Add("$Nombre`: $($ex.Message)$donde") }
    }
}
$ejemploHist = @(
    [pscustomobject]@{ Fecha = (Get-Date).ToString('yyyy-MM-dd HH:mm'); Total = 69; Estado = 'Regular'; Html = ''; Categorias = @([pscustomobject]@{ Nombre = 'Hardware'; Valor = 55 }, [pscustomobject]@{ Nombre = 'Windows'; Valor = 84 }); Prioridades = @([pscustomobject]@{ Componente = 'Errores de hardware'; Nivel = 'REVISAR'; Detalle = 'x'; Modulo = '' }) },
    [pscustomobject]@{ Fecha = (Get-Date).AddDays(-1).ToString('yyyy-MM-dd HH:mm'); Total = 80; Estado = 'Bueno'; Html = ''; Categorias = @([pscustomobject]@{ Nombre = 'Hardware'; Valor = 71 }, [pscustomobject]@{ Nombre = 'Windows'; Valor = 60 }); Prioridades = @([pscustomobject]@{ Componente = 'Batería'; Nivel = 'FALLA'; Detalle = 'x'; Modulo = '' }) }
)
Probar 'Inicio' { Show-Pagina 'Inicio'; Update-Inicio; Update-Sugerencia; Show-Evolucion $ejemploHist; Update-Cambios $ejemploHist; $lstUltimos.ItemsSource = Convert-ListaIdioma @(Get-UltimasAcciones) }
Probar 'Tiempo estimado en palabras' {
    foreach ($c in @(@(8, '8 minutos'), @(42, '40 minutos'), @(31, '30 minutos'), @(60, '1 hora'), @(84, '1 hora y media'), @(100, '1 hora y media'), @(130, '2 horas'), @(200, '3 horas y media'))) {
        $r = Format-Duracion $c[0]; if ($r -ne $c[1]) { $fallas.Add("Format-Duracion $($c[0]): dio '$r' y se esperaba '$($c[1])'") }
    }
}
Probar 'Ahora mismo' {
    $script:Vivo.Cpu = 37; $script:Vivo.RamTotal = 8GB; $script:Vivo.RamUsada = 5.1GB; $script:Vivo.Baja = 2400000.0; $script:Vivo.Sube = 300000.0; $script:Vivo.Arranque = (Get-Date).AddDays(-8)
    $script:Vivo.Top = @([pscustomobject]@{ Nombre = 'Google Chrome'; Ram = 1.4GB; Cpu = 6.0; Disco = 120KB; N = 14 }, [pscustomobject]@{ Nombre = 'Claude'; Ram = 1.2GB; Cpu = 2.0; Disco = 0.0; N = 6 }, [pscustomobject]@{ Nombre = 'Microsoft Edge WebView2'; Ram = 410MB; Cpu = 1.0; Disco = 0.0; N = 5 }, [pscustomobject]@{ Nombre = 'Antimalware Service Executable'; Ram = 230MB; Cpu = 14.0; Disco = 6.2MB; N = 1 }, [pscustomobject]@{ Nombre = 'Explorador de Windows'; Ram = 120MB; Cpu = 0.0; Disco = 0.0; N = 1 })
    $script:Vivo.Dsk = 9; $script:Vivo.DskBytes = 6.5MB
    # Un minuto de mediciones para que los gráficos chicos tengan forma
    $script:Vivo.Activo = $true; $pgInicio.Visibility = 'Visible'
    foreach ($i in 0..28) { foreach ($par in @(@('Cpu', (25 + 15 * [math]::Sin($i / 3))), @('Ram', (62 + $i / 5)), @('Dsk', (4 + 8 * [math]::Abs([math]::Sin($i / 2)))))) { $script:VivoHist[$par[0]].Add([double]$par[1]) } }
    $script:Vivo.Prot = [pscustomobject]@{ Rt = $true; Edad = 5; OtroAV = ''; Firewall = $false; Reinicio = $true }
    $script:Vivo.Disco = [pscustomobject]@{ Salud = 'Healthy'; Tipo = 'SSD'; Bus = 'NVMe'; Desgaste = 3; Temp = 41 }
    $script:Vivo.ProtVer = 7
    Show-Pagina 'Inicio'; Update-Vivo
}
foreach ($m in $Menu) { if ($m.K -and $m.K -notin 'Inicio', 'Asistente', 'Espacio', 'Recuperar') { $k = $m.K; Probar "Pantalla $k" { Show-Pagina $k } } }
Probar 'Qué ocupa el disco' {
    $script:ModActual = 'Espacio'
    $lista = foreach ($d in @(
        @('info:espd|C: · |C: Windows|total=62577382689;libre=397321000000;sobra=25000000000;tuyo=22000000000;juegos=9000000000;windows=18000000000', '_esp', ''),
        @('info:espd|D: · |D: Datos|total=900000000000;libre=50000000000;sobra=0;tuyo=700000000000;juegos=100000000000;windows=0', '_esp', ''),
        @('del:papelera|C:\Users\x\AppData\Local\Viejo', 'C: · Se puede borrar', '12,0 GB'),
        @('del:vaciar|C:\Users\x\Videos\Captures', 'C: · Revisalo vos · Videos y grabaciones', '3,1 GB'),
        @('info:9', 'D: · Juegos instalados', '9,0 GB'),
        @('info:10', 'D: · Más detalle · Archivos más grandes', '1,0 GB'))) {
        $it = New-Object McKay.Item; $it.Id = $d[0]; $it.Grupo = $d[1]; $it.Titulo = 'x'; $it.Tamano = $d[2]; $it.VerCheck = 'Visible'; $it
    }
    $script:ModItems = @($lista); $lstMod.ItemsSource = $script:ModItems
    Show-EspacioPanel; Set-EspDisco 'D: · '; Set-EspTab 'tuyo'; Set-EspDisco 'todos'; Update-Seleccion
}
Probar 'Reportar un problema' {
    Show-Pagina 'Acerca'; Show-Reporte -Seccion 'Qué ocupa el disco' -Extra 'Cancelado'
    $txtRepDesc.Text = "Prueba automática desde $env:USERPROFILE"
    $r = Get-ReporteActual
    if ($r -notmatch 'REPORTE DE PROBLEMA' -or ($env:USERNAME.Length -ge 3 -and $r -match [regex]::Escape($env:USERPROFILE))) { throw [System.Management.Automation.MethodException]::new('El reporte no se armó bien o tiene la carpeta del usuario') }
    $c = Get-CorreoReporte -Descripcion 'x' -Seccion 'Prueba' -Archivo 'C:\x\McKay-reporte.txt'
    if (-not $c.Asunto -or $c.Cuerpo.Length -gt 2000) { throw [System.Management.Automation.MethodException]::new('El correo del reporte es demasiado largo') }
    $btnRepVista.RaiseEvent((New-Object System.Windows.RoutedEventArgs([System.Windows.Controls.Primitives.ButtonBase]::ClickEvent)))
    $ovRep.Visibility = 'Collapsed'
}
Probar 'Adjuntos del reporte' {
    $err = { param($m) throw [System.Management.Automation.MethodException]::new($m) }
    $tmp = Join-Path $env:TEMP ('mckay_adj_' + [guid]::NewGuid().ToString('N').Substring(0, 8)); New-Item -ItemType Directory $tmp -Force | Out-Null
    try {
        $png = Join-Path $tmp 'captura.png'; [IO.File]::WriteAllBytes($png, [byte[]](0x89, 0x50, 0x4E, 0x47, 13, 10, 26, 10, 0, 0, 0, 13))
        $falso = Join-Path $tmp 'falso.png'; [IO.File]::WriteAllText($falso, 'no soy una imagen')
        $prog = Join-Path $tmp 'programa.txt'; [IO.File]::WriteAllBytes($prog, [byte[]](0x4D, 0x5A, 0x90, 0, 3, 0))
        $bat = Join-Path $tmp 'script.bat'; [IO.File]::WriteAllText($bat, 'echo hola')
        $log = Join-Path $tmp 'registro.log'; [IO.File]::WriteAllText($log, "Error en $env:USERPROFILE\carpeta")
        if (-not (Test-AdjuntoReporte $png).Ok -or -not (Test-AdjuntoReporte $log).Ok) { & $err 'El reporte rechazó una captura o un texto válidos' }
        if ((Test-AdjuntoReporte $falso).Ok -or (Test-AdjuntoReporte $prog).Ok -or (Test-AdjuntoReporte $bat).Ok) { & $err 'El reporte aceptó un adjunto que no es imagen ni texto' }
        $j = New-EnvioReporte -Descripcion 'Prueba' -Correo 'alguien@ejemplo.com' -Seccion 'Prueba' -Adjuntos @($png, $log) | ConvertFrom-Json
        $txt = [Text.Encoding]::UTF8.GetString([Convert]::FromBase64String("$((@($j.adjuntos) | Where-Object { $_.nombre -eq 'registro.log' }).datos)"))
        if (@($j.adjuntos).Count -ne 2 -or -not $j.reporte -or $j.correo -ne 'alguien@ejemplo.com' -or $txt -notmatch 'Error en' -or $txt -match [regex]::Escape($env:USERPROFILE)) { & $err 'El envío del reporte no se armó bien o tiene la carpeta del usuario' }
        Show-Reporte; $script:RepAdj.Add($png); Update-RepAdjuntos
        if ($spRepAdj.Children.Count -ne 1) { & $err 'No se ve la lista de adjuntos del reporte' }
        $ovRep.Visibility = 'Collapsed'
    } finally { Remove-Item -LiteralPath $tmp -Recurse -Force -ErrorAction SilentlyContinue }
}
Probar 'Volver a una sección con el último análisis' {
    $err = { param($m) throw [System.Management.Automation.MethodException]::new($m) }
    $items = @(
        [pscustomobject]@{ Id = 'prueba:1'; Grupo = 'Archivos temporales'; Titulo = 'Temporales de Windows'; Detalle = 'x'; Tamano = '1,0 GB'; Url = ''; Marcado = $true },
        [pscustomobject]@{ Id = 'prueba:2'; Grupo = 'Archivos temporales'; Titulo = 'Temporales de programas'; Detalle = 'y'; Tamano = '2,0 GB'; Url = ''; Marcado = $true })
    Show-Pagina 'Drivers'
    $script:Guardado['Limpiar'] = @{ Items = $items; Fase = ''; Fecha = (Get-Date).AddMinutes(-5); Marcas = @('prueba:2') }
    Show-Pagina 'Limpiar'
    if ($script:ModEstado -ne 'lista' -or @($script:ModItems).Count -ne 2) { & $err 'Al volver a Limpiar no se mostró el último análisis' }
    if (@($script:ModItems | Where-Object { $_.Marcado }).Count -ne 1 -or $spModHace.Visibility -ne 'Visible') { & $err 'Al volver no quedaron las mismas casillas marcadas o falta el aviso de cuándo se analizó' }
    Show-Pagina 'Drivers'
    if ($null -eq $script:Guardado['Limpiar'].Marcas) { & $err 'No se guardó lo marcado al irse de la sección' }
    $script:Guardado['Limpiar'].Fecha = (Get-Date).AddHours(-2)
    Show-Pagina 'Limpiar'
    if ($script:ModEstado -ne 'inicio' -or $script:Guardado.ContainsKey('Limpiar') -or $txtModUltima.Text -notmatch $(if ($McKayIdioma -eq 'es') { 'viejo' } elseif ($McKayIdioma -eq 'pt') { 'velha' } else { 'out of date' })) { & $err 'Un análisis viejo se mostró como si sirviera' }
    $script:Guardado['Limpiar'] = @{ Items = $items; Fase = ''; Fecha = (Get-Date).AddMinutes(-5); Marcas = $null }
    $script:UltimaSuspension = Get-Date
    if (-not (Test-AnalisisViejo $script:Guardado['Limpiar'])) { & $err 'Después de suspender la PC, el análisis anterior no quedó viejo' }
    $script:UltimaSuspension = [datetime]::MinValue; $script:Guardado.Clear()
    Show-Pagina 'Inicio'
}
Probar 'El último análisis vuelve en todas las secciones' {
    $err = { param($m) throw [System.Management.Automation.MethodException]::new($m) }
    $it = { param($Id, $Grupo, $Tit, $Tam = '', $Marc = $true) [pscustomobject]@{ Id = $Id; Grupo = $Grupo; Titulo = $Tit; Detalle = 'detalle'; Tamano = $Tam; Url = ''; Marcado = $Marc } }
    $casos = [ordered]@{
        Optimizar   = @{ Fase = ''; Items = @((& $it 'reg:a' 'Publicidad y sugerencias de Windows' 'Sin sugerencias'), (& $it 'reg:b' 'Privacidad básica' 'Datos al mínimo')) }
        Actualizar  = @{ Fase = ''; Items = @((& $it 'winget:a' 'Versiones nuevas' 'Programa A' '10 MB'), (& $it 'winget:b' 'Versiones nuevas' 'Programa B' '20 MB')) }
        Seguridad   = @{ Fase = ''; Items = @((& $it 'seg:a' 'Acceso remoto' 'Escritorio remoto activado')) }
        Reparar     = @{ Fase = ''; Items = @((& $it 'rep:a' 'Windows' 'Reparar archivos de Windows')) }
        Drivers     = @{ Fase = ''; Items = @((& $it 'drv:a' 'Dispositivos con problemas' 'Audio')) }
        Red         = @{ Fase = ''; Items = @((& $it 'info:bajada' 'Velocidad' 'Bajada' '95 Mbps' $false), (& $it 'info:subida' 'Velocidad' 'Subida' '20 Mbps' $false), (& $it 'dns:a' 'DNS' 'Usar el DNS más rápido')) }
        Rendimiento = @{ Fase = ''; Items = @((& $it 'info:cpu1' 'Velocidad' 'Procesador' '1.234' $false), (& $it 'plan:a' 'Energía' 'Plan de alto rendimiento')) }
        Desinstalar = @{ Fase = 'Elegir'; Items = @((& $it 'prog:a' 'Programas' 'Programa A' '100 MB' $false), (& $it 'prog:b' 'Programas' 'Programa B' '50 MB' $false)) }
        Asistente   = @{ Fase = 'Elegir'; Items = @((& $it 'sintoma:lenta' 'Síntomas' 'Anda lenta' '' $false), (& $it 'sintoma:internet' 'Síntomas' 'Internet' '' $false)) }
        Mantenimiento = @{ Fase = ''; Items = @((& $it 'mant:a' 'Limpiar' 'Temporales' '1 GB')) }
        Historial   = @{ Fase = ''; Items = @((& $it 'hist:a' 'Ajustes de Optimizar' 'Volver atrás un ajuste' '' $false)) }
    }
    foreach ($k in $casos.Keys) {
        Show-Pagina 'Inicio'; Show-Pagina 'Ficha'
        $script:Guardado[$k] = @{ Items = $casos[$k].Items; Fase = $casos[$k].Fase; Fecha = (Get-Date).AddMinutes(-3); Marcas = $null }
        Show-Pagina $k
        if ($script:ModEstado -ne 'lista' -or $spModHace.Visibility -ne 'Visible' -or $script:ModFase -ne $casos[$k].Fase) { & $err "Al volver a $k no se mostró el último análisis" }
        if ($k -eq 'Red' -and -not $script:ModTablero) { & $err 'Internet y red no volvió a mostrar las mediciones' }
        if ($k -eq 'Asistente' -and -not $script:ModTiles) { & $err '¿Qué le pasa a mi PC? no volvió a mostrar las tarjetas de síntomas' }
        if ($k -eq 'Desinstalar' -and $bxModFiltro.Visibility -ne 'Visible') { & $err 'Desinstalar a fondo no volvió a mostrar el buscador' }
    }
    $script:Guardado.Clear()
    Show-Pagina 'Inicio'
}
Probar 'Recuperar archivos: preguntas y resultados' {
    $err = { param($m) throw [System.Management.Automation.MethodException]::new($m) }
    $it = { param($Id, $Grupo, $Tit, $Marc = $false, $Oc = $false) [pscustomobject]@{ Id = $Id; Grupo = $Grupo; Titulo = $Tit; Detalle = 'detalle'; Tamano = ''; Url = ''; Marcado = $Marc; Oculto = $Oc } }
    $preg = @((& $it 'tipo:fotos' '¿Qué buscás?' 'Fotos e imágenes'), (& $it 'tipo:planos' '¿Qué buscás?' 'Planos y diseño'), (& $it 'tipo:todo' '¿Qué buscás?' 'No sé / cualquier archivo' $true),
              (& $it 'cuando:hoy' '¿Cuándo lo borraste?' 'Hoy'), (& $it 'cuando:nose' '¿Cuándo lo borraste?' 'No sé' $true),
              (& $it 'disco:C' '¿En qué disco estaba?' 'Disco C: (Windows)' $true), (& $it 'opc:sistema' 'Opciones' 'Incluir archivos de Windows'))
    Show-Pagina 'Ficha'
    $script:Guardado['Recuperar'] = @{ Items = $preg; Fase = 'Elegir'; Fecha = (Get-Date).AddMinutes(-1); Marcas = $null }
    Show-Pagina 'Recuperar'
    if ($script:ModFase -ne 'Elegir' -or $txtModAplicar.Text -ne (Tr 'Buscar')) { & $err "Recuperar archivos: las preguntas no se ven bien (fase $($script:ModFase), botón '$($txtModAplicar.Text)')" }
    $get = { param($Id) @($script:ModItems | Where-Object { $_.Id -eq $Id })[0] }
    $f = & $get 'tipo:fotos'; $f.Marcado = $true; Set-RecExclusivo $f; Update-Seleccion
    if ((& $get 'tipo:todo').Marcado) { & $err 'Recuperar archivos: al elegir Fotos no se desmarcó «No sé»' }
    $p = & $get 'tipo:planos'; $p.Marcado = $true; Set-RecExclusivo $p; Update-Seleccion
    if (-not (& $get 'tipo:fotos').Marcado) { & $err 'Recuperar archivos: elegir dos tipos tendría que dejar los dos' }
    $n = & $get 'tipo:todo'; $n.Marcado = $true; Set-RecExclusivo $n; Update-Seleccion
    if ((& $get 'tipo:fotos').Marcado -or (& $get 'tipo:planos').Marcado -or -not (& $get 'cuando:nose').Marcado) { & $err 'Recuperar archivos: «No sé» no desmarcó lo demás de su pregunta (o tocó otra pregunta)' }
    (& $get 'disco:C').Marcado = $false; Update-Seleccion
    if (@(Get-RecFaltan) -notcontains '¿En qué disco estaba?') { & $err 'Recuperar archivos: no avisa que falta elegir el disco' }
    if ($txtModSel.Text -notlike "$(Tr 'Falta elegir:')*") { & $err "Recuperar archivos: abajo no dice qué falta elegir ('$($txtModSel.Text)')" }
    (& $get 'disco:C').Marcado = $true; Update-Seleccion
    if (@(Get-RecFaltan).Count -or -not $btnModAplicar.IsEnabled) { & $err "Recuperar archivos: con todo respondido igual dice que falta algo ($(@(Get-RecFaltan) -join ', '))" }
    $c1 = & $get 'cuando:hoy'; $c1.Marcado = $true; Set-RecExclusivo $c1; Update-Seleccion
    if ((& $get 'cuando:nose').Marcado) { & $err 'Recuperar archivos: al elegir una fecha no se desmarcó «No sé»' }
    (& $get 'cuando:nose').Marcado = $false; Update-Seleccion
    $c2 = & $get 'cuando:nose'; $c2.Marcado = $true; Set-RecExclusivo $c2; Update-Seleccion
    if ((& $get 'cuando:hoy').Marcado) { & $err 'Recuperar archivos: se pueden marcar dos fechas a la vez' }
    $res = @((& $it 'rec|C|ntfs:41|Plano casa.dwg|\Users\x\Desktop' 'Borrados que se pueden recuperar' 'Plano casa.dwg'), (& $it 'papelera|C:\$Recycle.Bin\S-1\$RAB12.jpg' 'Todavía en la papelera' 'Foto.jpg'),
             (& $it 'info:no|C|ntfs:77' 'Borrados que ya no se pueden recuperar' 'Viejo.pdf' $false $true), (& $it 'info:como' 'Cómo seguir' 'Marcá lo que querés'))
    Show-Pagina 'Ficha'
    $script:Guardado['Recuperar'] = @{ Items = $res; Fase = 'Resultados'; Fecha = (Get-Date).AddMinutes(-1); Marcas = $null }
    Show-Pagina 'Recuperar'
    if ($bxModFiltro.Visibility -ne 'Visible' -or $spModTipo.Visibility -ne 'Collapsed' -or $txtModFiltroPh.Text -ne (Tr 'Buscar por nombre')) { & $err 'Recuperar archivos: falta el buscador por nombre en los resultados' }
    if ("$($btnVerOcultos.Content)" -notmatch $(if ($McKayIdioma -eq 'en') { "can't be recovered" } elseif ($McKayIdioma -eq 'pt') { 'não dá mais' } else { 'ya no se pueden' })) { & $err 'Recuperar archivos: el botón de los que ya no se pueden recuperar no se ve bien' }
    if (@($lstMod.Items).Count -ne 3) { & $err "Recuperar archivos: los que ya no se pueden tendrían que empezar escondidos ($(@($lstMod.Items).Count) visibles)" }
    $txtModFiltro.Text = 'plano'; Update-FiltroOrden
    if (@($lstMod.Items).Count -ne 1) { & $err 'Recuperar archivos: el buscador por nombre no filtra' }
    $txtModFiltro.Text = ''; Update-FiltroOrden
    if ($txtModAnalizar.Text -ne (Tr 'Buscar otra cosa')) { & $err 'Recuperar archivos: el botón para volver a las preguntas no dice «Buscar otra cosa»' }
    # Marcar todo: solo lo que se ve y se puede recuperar (nunca lo escondido ni los avisos)
    $clic = { param($b) $b.RaiseEvent((New-Object System.Windows.RoutedEventArgs([System.Windows.Controls.Primitives.ButtonBase]::ClickEvent))) }
    if ($btnModTodos.Visibility -ne 'Visible' -or $btnModNinguno.Visibility -ne 'Visible') { & $err 'Recuperar archivos: falta «Marcar todo» en los resultados' }
    & $clic $btnModTodos
    $marc = @($script:ModItems | Where-Object { $_.Marcado } | ForEach-Object { $_.Id })
    if ($marc.Count -ne 2 -or $marc -contains 'info:no|C|ntfs:77') { & $err "Recuperar archivos: «Marcar todo» marcó $($marc.Count) en vez de los 2 que se pueden recuperar" }
    & $clic $btnModNinguno
    if (@($script:ModItems | Where-Object { $_.Marcado }).Count) { & $err 'Recuperar archivos: «Ninguno» no desmarcó todo' }
    # La búsqueda no vence: aunque pasen días o la PC se suspenda, se puede seguir recuperando
    $script:Guardado['Recuperar'].Fecha = (Get-Date).AddDays(-2); $script:UltimaSuspension = Get-Date
    if (Test-AnalisisViejo $script:Guardado['Recuperar'] 'Recuperar') { & $err 'Recuperar archivos: la búsqueda quedó vieja por tiempo o por suspender la PC' }
    $script:UltimaSuspension = [datetime]::MinValue
    # Después de recuperar uno, se vuelve a la misma lista con lo recuperado anotado y desmarcado
    $script:ModItems[1].Marcado = $true
    Set-RecHechos ([pscustomobject]@{ Resumen = [pscustomobject]@{ Hechos = @('papelera|C:\$Recycle.Bin\S-1\$RAB12.jpg') } })
    Set-ModFin 'ok' 'Se recuperó 1 archivo' 'Están en la carpeta.'
    if ("$($btnModOtra.Content)" -ne (Tr 'Recuperar otra cosa')) { & $err "Recuperar archivos: al terminar no ofrece «Recuperar otra cosa» ($($btnModOtra.Content))" }
    & $clic $btnModOtra
    if ($script:ModEstado -ne 'lista' -or @($script:ModItems).Count -ne 4) { & $err 'Recuperar archivos: «Recuperar otra cosa» no volvió a la misma lista' }
    $f = @($script:ModItems | Where-Object { $_.Id -like 'papelera|*' })[0]
    if ($f.Marcado -or "$($f.DetalleEs)" -notlike 'Ya lo recuperaste a las *') { & $err "Recuperar archivos: lo ya recuperado no quedó anotado y desmarcado ('$($f.DetalleEs)')" }
    Set-ModFin 'ok' 'x' 'y'
    # Muchos archivos encontrados (un disco grande): la lista tiene que seguir respondiendo
    $muchos = @(for ($k = 0; $k -lt 3000; $k++) { & $it "rec|C|ntfs:$k|archivo$k.jpg|\Users\x" 'Borrados que se pueden recuperar' "archivo$k.jpg" })
    Show-Pagina 'Ficha'
    $script:Guardado['Recuperar'] = @{ Items = $muchos; Fase = 'Resultados'; Fecha = (Get-Date).AddMinutes(-1); Marcas = $null }
    $esperar = { [System.Windows.Threading.Dispatcher]::CurrentDispatcher.Invoke([action]{}, [System.Windows.Threading.DispatcherPriority]::ApplicationIdle) }
    $reloj = [Diagnostics.Stopwatch]::StartNew()
    Show-Pagina 'Recuperar'; & $esperar
    $tAbrir = $reloj.ElapsedMilliseconds; $reloj.Restart()
    $script:Orden = 'viejo'; Update-FiltroOrden; & $esperar
    $script:Orden = 'az'; Update-FiltroOrden; & $esperar
    $tOrden = $reloj.ElapsedMilliseconds; $reloj.Restart()
    $script:ModItems[5].Marcado = $true; Update-Seleccion; & $esperar
    $tMarca = $reloj.ElapsedMilliseconds
    Write-Host "Recuperar con 3000 archivos: abrir $tAbrir ms, ordenar dos veces $tOrden ms, marcar uno $tMarca ms"
    if ($tOrden -gt 4000 -or $tMarca -gt 1500) { & $err "Recuperar archivos: con 3000 archivos la lista va lenta (ordenar $tOrden ms, marcar $tMarca ms)" }
    $script:Guardado.Clear()
    Show-Pagina 'Inicio'
}
Probar 'Guía de bienvenida' {
    $err = { param($m) throw [System.Management.Automation.MethodException]::new($m) }
    $clic = { param($b) $b.RaiseEvent((New-Object System.Windows.RoutedEventArgs([System.Windows.Controls.Primitives.ButtonBase]::ClickEvent))) }
    Show-Bienvenida
    if ($ovBienvenida.Visibility -ne 'Visible' -or $txtBvPaso.Text -ne (Tr "1 de $($Bienvenida.Count)") -or $btnBvAtras.Visibility -ne 'Collapsed') { & $err 'La guía no arranca en el primer paso' }
    for ($i = 1; $i -lt $Bienvenida.Count; $i++) { & $clic $btnBvSig }
    if ($btnBvSig.Content -ne (Tr 'Empezar') -or $spBvPuntos.Children.Count -ne $Bienvenida.Count) { & $err 'La guía no llega al último paso' }
    & $clic $btnBvAtras
    if ($txtBvPaso.Text -ne (Tr "$($Bienvenida.Count - 1) de $($Bienvenida.Count)")) { & $err 'Atrás no vuelve un paso' }
    $ovBienvenida.Visibility = 'Collapsed'
}
Probar 'Aceptar la licencia' {
    $err = { param($m) throw [System.Management.Automation.MethodException]::new($m) }
    $clic = { param($b) $b.RaiseEvent((New-Object System.Windows.RoutedEventArgs([System.Windows.Controls.Primitives.ButtonBase]::ClickEvent))) }
    $antes = "$((Get-AjustesApp).TerminosAceptados)"
    $a = Get-AjustesApp; $a | Add-Member -NotePropertyName TerminosAceptados -NotePropertyValue '' -Force; Save-AjustesApp $a
    Show-AlAbrir
    if ($ovTerminos.Visibility -ne 'Visible') { & $err 'No pide aceptar la licencia la primera vez' }
    & $clic $btnTerAceptar
    if ($ovTerminos.Visibility -ne 'Collapsed' -or -not (Test-TerminosAceptados)) { & $err 'Aceptar no guarda la licencia aceptada' }
    if ("$((Get-AjustesApp).TerminosFecha)" -eq '') { & $err 'No guarda cuándo se aceptó' }
    $ovBienvenida.Visibility = 'Collapsed'; $ovDlg.Visibility = 'Collapsed'
    if ($antes -ne $McKayTerminos) { $a = Get-AjustesApp; $a | Add-Member -NotePropertyName TerminosAceptados -NotePropertyValue $antes -Force; Save-AjustesApp $a }
}
Probar 'Ajustes abajo del menú' {
    $err = { param($m) throw [System.Management.Automation.MethodException]::new($m) }
    Show-Pagina 'Acerca'
    if (-not $navAcerca.IsChecked -or $pgAcerca.Visibility -ne 'Visible') { & $err 'Ajustes no queda marcado al abrir Acerca de' }
    Show-Pagina 'Limpiar'
    if ($navAcerca.IsChecked) { & $err 'Ajustes sigue marcado después de ir a otra sección' }
    $navAcerca.IsChecked = $true
    if ($pgAcerca.Visibility -ne 'Visible') { & $err 'Tocar Ajustes en el menú no abre la página' }
    Show-Pagina 'Inicio'
}
Probar 'Guía para abrir como administrador' {
    $err = { param($m) throw [System.Management.Automation.MethodException]::new($m) }
    Show-Pagina 'Limpiar'; Update-AvisoAdmin
    Show-GuiaAdmin
    if ($ovAdmin.Visibility -ne 'Visible') { & $err 'No se abre la guía para abrir como administrador' }
    $btnAdminListo.RaiseEvent((New-Object System.Windows.RoutedEventArgs([System.Windows.Controls.Primitives.ButtonBase]::ClickEvent)))
    if ($ovAdmin.Visibility -ne 'Collapsed') { & $err 'El botón Entendido no cierra la guía' }
    Set-ModFin 'aviso' 'Prueba' 'x'
    if ($btnModComoAdmin.Visibility -ne 'Collapsed') { & $err 'El botón de la guía aparece cuando no corresponde' }
    Set-ModEstado 'inicio'
    if ($gridIconoEsc.Visibility -ne $(if ($McKayStore) { 'Visible' } else { 'Collapsed' })) { & $err 'El botón del ícono en el escritorio aparece en la versión que no corresponde' }
    Show-Pagina 'Inicio'
}
Probar 'Créditos y licencia' {
    if (-not $btnWeb -or -not $btnPrivacidad) { throw [System.Management.Automation.MethodException]::new('Faltan los botones Página y Privacidad en Acerca de') }
    Show-Pagina 'Acerca'; Show-Licencia
    if ($ovLic.Visibility -ne 'Visible' -or $txtLicTexto.Text -notmatch 'LICENCIA ORI' -or $txtLicTexto.Text -notmatch 'no recopila') { throw [System.Management.Automation.MethodException]::new('La licencia no se muestra completa dentro de la app') }
    $btnLicCerrar.RaiseEvent((New-Object System.Windows.RoutedEventArgs([System.Windows.Controls.Primitives.ButtonBase]::ClickEvent)))
    if ($ovLic.Visibility -ne 'Collapsed') { throw [System.Management.Automation.MethodException]::new('El botón Cerrar de la licencia no cierra el cuadro') }
}
Probar 'Saludo' {
    $script:NombreWindows = 'Ana'
    if ((Get-TextoSaludo '') -notmatch ', Ana$' -or (Get-TextoSaludo '-') -match ',' -or (Get-TextoSaludo 'Juli') -notmatch ', Juli$') { throw [System.Management.Automation.MethodException]::new('El saludo no usa bien el nombre') }
    [void](Get-NombreWindows)
}
Probar 'Fin con error y reporte' { Show-Pagina 'Limpiar'; Set-ModFin 'error' 'Algo salió mal' 'Detalle: prueba'; if ($btnModReportar.Visibility -ne 'Visible') { throw [System.Management.Automation.MethodException]::new('No aparece Reportar un problema') }; Set-ModEstado 'inicio' }
# Captura de la pantalla de carga
if ($env:MCKAY_CAPTURA -and $TemaActual -eq 'Daedalus' -and $McKayIdioma -eq 'es') {
    Probar 'Captura de la pantalla de carga' {
        $sw = New-SplashVentana
        $sp = $sw.Content; $sp.Measure((New-Object System.Windows.Size(600, 360))); $sp.Arrange((New-Object System.Windows.Rect(0, 0, 600, 360))); $sp.UpdateLayout()
        $sw.FindName('bdSplashBar').Width = 300; $sp.UpdateLayout()
        $bmp = New-Object System.Windows.Media.Imaging.RenderTargetBitmap(1200, 720, 192, 192, [System.Windows.Media.PixelFormats]::Pbgra32)
        $bmp.Render($sp)
        $enc = New-Object System.Windows.Media.Imaging.PngBitmapEncoder
        $enc.Frames.Add([System.Windows.Media.Imaging.BitmapFrame]::Create($bmp))
        if (-not (Test-Path $env:MCKAY_CAPTURA)) { New-Item -ItemType Directory $env:MCKAY_CAPTURA -Force | Out-Null }
        $fs = [IO.File]::Create((Join-Path $env:MCKAY_CAPTURA 'pantalla-de-carga.png'))
        try { $enc.Save($fs) } finally { $fs.Close() }
    }
}
# Captura de Inicio con los colores del tema (la usan las versiones publicadas como vista previa)
if ($env:MCKAY_CAPTURA) {
    # En las capturas, la tarjeta del equipo muestra una PC común (no la máquina virtual de las pruebas)
    $txtPcNombre.Text = 'Notebook Lenovo IdeaPad'; $txtPcModelo.Text = 'Windows 11 Home'
    # Deja correr la interfaz (temporizadores, módulos en segundo plano) sin mostrar la ventana
    function Wait-Ui { param([int]$Ms)
        $frame = New-Object System.Windows.Threading.DispatcherFrame
        $t = New-Object System.Windows.Threading.DispatcherTimer
        $t.Interval = [TimeSpan]::FromMilliseconds($Ms)
        $t.Add_Tick({ $t.Stop(); $frame.Continue = $false }.GetNewClosure())
        $t.Start(); [System.Windows.Threading.Dispatcher]::PushFrame($frame)
    }
    function Wait-Modulo { for ($i = 0; $i -lt 240 -and $script:TrabajoMod; $i++) { Wait-Ui 500 }; Wait-Ui 800 }
    # [pantalla, sufijo, qué hacer antes]
    foreach ($pag in @(@('Inicio', '', ''), @('Diag', '-diagnostico', ''), @('Acerca', '-ajustes', ''), @('Asistente', '-asistente', 'esperar'), @('Limpiar', '-limpiar', 'analizar'), @('Optimizar', '-optimizar', 'analizar'), @('Inicio', '-bienvenida', 'guia'), @('Acerca', '-licencias', 'licencias'), @('Recuperar', '-recuperar', 'esperar'), @('Recuperar', '-recuperar-resultados', 'resultados'))) {
    $script:PagCaptura = $pag
    Probar "Captura $($pag[0])" {
        Wait-Modulo
        $ovBienvenida.Visibility = 'Collapsed'; $ovLic.Visibility = 'Collapsed'
        Show-Pagina $script:PagCaptura[0]; if ($script:PagCaptura[0] -eq 'Inicio') { Update-Vivo }
        if ($script:PagCaptura[2] -eq 'analizar') { Start-Modulo 'Analizar' }
        if ($script:PagCaptura[2] -eq 'guia') { Show-Bienvenida; $script:BvPaso = 3; Show-PasoBienvenida }
        if ($script:PagCaptura[2] -eq 'licencias') { Show-Licencia }
        if ($script:PagCaptura[2] -eq 'resultados') {
            # Resultados de ejemplo (en GitHub no hay nada borrado para mostrar)
            $ej = @(
                @('rec|C|ntfs:41|Plano casa de campo.dwg|\Users\Juan\Desktop\Obra', 'Borrados que se pueden recuperar', 'Plano casa de campo.dwg', 'Estaba en C:\Users\Juan\Desktop\Obra. Lo borraste el 14/12/2026 (estaba en la papelera). Se puede recuperar entero: el contenido sigue ahí.', '2 MB'),
                @('rec|C|ntfs:42|Cumpleaños de la abuela.jpg|\Users\Juan\Pictures', 'Borrados que se pueden recuperar', 'Cumpleaños de la abuela.jpg', 'Estaba en C:\Users\Juan\Pictures. Última fecha conocida: 10/12/2026. Se puede recuperar entero: el contenido sigue ahí.', '3 MB'),
                @('rec|E|fat:812:9000000|Video del viaje.mp4|\DCIM', 'Borrados que se pueden recuperar', 'Video del viaje.mp4', 'Estaba en E:\DCIM. Última fecha conocida: 02/12/2026. Se puede recuperar entero.', '9 MB'),
                @('copia|C:\Users\Juan\Desktop\Obra\Corte AA.bak|dwg', 'Copias automáticas de tus programas', 'Corte AA.bak', 'Copia de respaldo de AutoCAD, del 12/12/2026. Al recuperarla se guarda como .dwg, lista para abrir.', '780 KB'),
                @('rec|C|ntfs:90|Presupuesto 2026.xlsx|\Users\Juan\Documents', 'Borrados que se recuperan en parte', 'Presupuesto 2026.xlsx', 'Estaba en C:\Users\Juan\Documents. Se recupera alrededor del 60 %. Otro archivo ocupó parte de ese lugar: se recupera incompleto.', '58 KB'),
                @('info:como', 'Cómo seguir', 'Marcá lo que querés y tocá «Recuperar»', 'Te va a pedir una carpeta para guardarlo, en otro disco o un pendrive.', ''))
            Show-Pagina 'Ficha'   # primero salir de Recuperar, así no se pisan las marcas guardadas
            $script:Guardado['Recuperar'] = @{ Items = @($ej | ForEach-Object { [pscustomobject]@{ Id = $_[0]; Grupo = $_[1]; Titulo = $_[2]; Detalle = $_[3]; Tamano = $_[4]; Url = ''; Marcado = ($_[0] -like '*Plano*'); Oculto = $false } }); Fase = 'Resultados'; Fecha = (Get-Date).AddMinutes(-1); Marcas = @($ej | Where-Object { $_[0] -match 'Plano|abuela|Video' } | ForEach-Object { $_[0] }) }
            Show-Pagina 'Recuperar'; $script:Guardado.Clear(); $spModHace.Visibility = 'Collapsed'
        }
        if ($script:PagCaptura[2] -in 'esperar', 'analizar') { Wait-Ui 500; Wait-Modulo }
        foreach ($pg in $pgInicio, $pgDiag, $pgAcerca, $pgModulo) { $pg.BeginAnimation([System.Windows.UIElement]::OpacityProperty, $null); $pg.Opacity = 1; $pg.RenderTransform = $null }
        $raiz = $Win.Content; $ancho = 1240; $alto = 720; $prefijo = 'colores'
        # Capturas para la ficha de Microsoft Store (piden 1366x768 o más)
        if ("$env:MCKAY_CAPTURA_TAM" -match '^(\d+)x(\d+)$') { $ancho = [int]$matches[1]; $alto = [int]$matches[2]; $prefijo = 'tienda' }
        $raiz.Measure((New-Object System.Windows.Size($ancho, $alto)))
        $raiz.Arrange((New-Object System.Windows.Rect(0, 0, $ancho, $alto)))
        $raiz.UpdateLayout()
        $dv = New-Object System.Windows.Media.DrawingVisual
        $dc = $dv.RenderOpen()
        $dc.DrawRectangle((Pincel $Pal.BG), $null, (New-Object System.Windows.Rect(0, 0, $ancho, $alto)))
        $dc.Close()
        $bmp = New-Object System.Windows.Media.Imaging.RenderTargetBitmap($ancho, $alto, 96, 96, [System.Windows.Media.PixelFormats]::Pbgra32)
        $bmp.Render($dv)
        $bmp.Render($raiz)
        $enc = New-Object System.Windows.Media.Imaging.PngBitmapEncoder
        $enc.Frames.Add([System.Windows.Media.Imaging.BitmapFrame]::Create($bmp))
        if (-not (Test-Path $env:MCKAY_CAPTURA)) { New-Item -ItemType Directory $env:MCKAY_CAPTURA -Force | Out-Null }
        $fs = [IO.File]::Create((Join-Path $env:MCKAY_CAPTURA "$prefijo-$($TemaActual.ToLower())$($script:PagCaptura[1])$(if ($McKayIdioma -ne 'es') { '-' + $McKayIdioma }).png"))
        try { $enc.Save($fs) } finally { $fs.Close() }
    }
    }
}
# Grupos que quedaron con el ícono genérico (puede ser que se haya cambiado su nombre: ver $ReglasGrupo en ui\Secciones.ps1)
foreach ($g in $script:GruposGenericos) { $avisos.Add("Grupo con ícono genérico: $g") }
foreach ($a in $avisos) { Write-Host "::warning::$a" }
foreach ($f in $fallas) { Write-Host "::error::$f" }
Write-Host ("::notice::Interfaz probada ({0}): {1} fallas, {2} avisos" -f $TemaActual, $fallas.Count, $avisos.Count)
$PruebaCodigo = $(if ($fallas.Count) { 1 } else { 0 })
