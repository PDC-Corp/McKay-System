#requires -version 5.1
<#
    MCKAY SYSTEM - Módulo "Recuperar archivos"
    ------------------------------------------
    1. Sin Ids: muestra las preguntas (qué buscás, cuándo lo borraste, dónde estaba,
       en qué disco), todas con la opción "No sé".
    2. Analizar con lo elegido: busca primero lo rápido (lo que sigue en la papelera,
       copias automáticas de AutoCAD y Office, copias de Windows de tus carpetas) y
       después en el disco (core\Recuperar.cs). No cambia nada: solo lee.
    3. Ejecutar: copia lo marcado a la carpeta que elegiste ("destino:..."), siempre en
       otro disco si el archivo se rescata del disco. Nunca escribe en el disco revisado.
#>
[CmdletBinding()]
param(
    [ValidateSet('Analizar', 'Ejecutar')][string]$Modo = 'Analizar',
    [string[]]$Ids = @(),
    [string[]]$Desmarcados = @(),
    $Sync
)
$ErrorActionPreference = 'SilentlyContinue'
$ProgressPreference = 'SilentlyContinue'
$AppDir = Split-Path -Parent $PSScriptRoot
. (Join-Path $AppDir 'core\Common.ps1')
. (Join-Path $AppDir 'core\Tareas.ps1')

# Tipos de archivo de cada opción de "¿Qué buscás?"
$Tipos = [ordered]@{
    fotos       = @('Fotos e imágenes', 'JPG, PNG, HEIC, fotos de cámara (RAW), Photoshop...', 'jpg jpeg jfif png gif bmp tif tiff heic heif webp avif psd cr2 nef arw dng raw')
    videos      = @('Videos', 'MP4, MOV, AVI, MKV...', 'mp4 mov avi mkv wmv m4v 3gp mpg mpeg webm flv mts')
    musica      = @('Música y audios', 'MP3, WAV, audios de WhatsApp, FLAC...', 'mp3 wav m4a flac wma ogg opus aac')
    documentos  = @('Documentos', 'Word, Excel, PowerPoint, PDF, textos...', 'doc docx docm xls xlsx xlsm xlsb ppt pptx pdf txt rtf odt ods odp csv pub')
    planos      = @('Planos y diseño (AutoCAD y otros)', 'AutoCAD (DWG, DXF), Revit, SketchUp, 3D...', 'dwg dxf dwf dwfx dgn rvt rfa skp ifc max 3ds stl step stp sldprt sldasm ipt iam')
    comprimidos = @('Archivos comprimidos', 'ZIP, RAR, 7Z', 'zip rar 7z')
}
$Cuando = [ordered]@{
    hoy    = @('Hoy', 0)
    semana = @('En la última semana', 7)
    mes    = @('En el último mes', 31)
    anio   = @('En el último año', 366)
}

function Get-CarpetasUsuario {
    $l = [ordered]@{}
    $l.escritorio = @('Escritorio', @([Environment]::GetFolderPath('Desktop')))
    $l.documentos = @('Documentos', @([Environment]::GetFolderPath('MyDocuments')))
    $desc = ''
    try { $desc = (Get-ItemProperty 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\User Shell Folders').'{374DE290-123F-4565-9164-39C4925E467B}' } catch {}
    if ($desc) { $desc = [Environment]::ExpandEnvironmentVariables($desc) } else { $desc = Join-Path $env:USERPROFILE 'Downloads' }
    $l.descargas = @('Descargas', @($desc))
    $l.imagenes = @('Imágenes', @([Environment]::GetFolderPath('MyPictures')))
    $l.videos = @('Videos', @([Environment]::GetFolderPath('MyVideos')))
    $l.musica = @('Música', @([Environment]::GetFolderPath('MyMusic')))
    # Si la carpeta está en OneDrive, también se busca en la de siempre (y al revés)
    foreach ($k in @($l.Keys)) {
        $extra = @()
        foreach ($r in $l[$k][1]) { if ($r -and $r -like "*\OneDrive*\*") { $extra += Join-Path $env:USERPROFILE (Split-Path $r -Leaf) } }
        $l[$k] = @($l[$k][0], @(@($l[$k][1]) + $extra | Where-Object { $_ } | Select-Object -Unique))
    }
    $l
}

function Get-DiscosRecuperables {
    @(Get-CimInstance Win32_LogicalDisk -ErrorAction SilentlyContinue | Where-Object { $_.DriveType -in 2, 3 -and $_.FileSystem -in 'NTFS', 'FAT32', 'exFAT' -and $_.DeviceID } | Sort-Object DeviceID)
}
function Get-NombreDisco { param($D)
    $l = $D.DeviceID.TrimEnd(':')
    $et = if ($D.VolumeName) { " ($($D.VolumeName))" } else { '' }
    if ($D.DriveType -eq 2) { "Pendrive o tarjeta $($D.DeviceID)$et" }
    elseif ("$env:SystemDrive" -eq $D.DeviceID) { "Disco $($D.DeviceID) (Windows)" }
    else { "Disco $($D.DeviceID)$et" }
}

# Nombre que no pise nada en la carpeta de destino: "Plano.dwg", "Plano (2).dwg"...
function Get-DestinoLibre { param([string]$Carpeta, [string]$Nombre)
    $Nombre = ($Nombre -replace '[\\/:*?"<>|]', '_').Trim()
    if (-not $Nombre) { $Nombre = 'Archivo recuperado' }
    $base = [IO.Path]::GetFileNameWithoutExtension($Nombre); $ext = [IO.Path]::GetExtension($Nombre)
    $r = Join-Path $Carpeta $Nombre; $n = 2
    while (Test-Path -LiteralPath $r) { $r = Join-Path $Carpeta "$base ($n)$ext"; $n++ }
    $r
}

# Copias de Windows ("versiones anteriores"): se abren con un acceso temporal y se cierran al terminar
$script:Sombras = @{}
function Open-Sombra { param([string]$Dispositivo)
    if ($script:Sombras.ContainsKey($Dispositivo)) { return $script:Sombras[$Dispositivo] }
    $link = Join-Path $env:TEMP ("McKaySombra" + [guid]::NewGuid().ToString('N').Substring(0, 8))
    $null = & cmd.exe /c mklink /d "`"$link`"" "`"$($Dispositivo.TrimEnd('\'))\`"" 2>&1
    if (-not (Test-Path -LiteralPath $link)) { return $null }
    $script:Sombras[$Dispositivo] = $link
    $link
}
function Close-Sombras {
    # rmdir sin /s borra solo el acceso, nunca lo que hay adentro (y la copia de Windows es de solo lectura)
    foreach ($l in $script:Sombras.Values) { $null = & cmd.exe /c rmdir "`"$l`"" 2>&1 }
    $script:Sombras = @{}
}

function Test-FiltroArchivo { param([string]$Nombre, [datetime]$Fecha, [long]$Tamano)
    if ($Tamano -le 0) { return $false }
    if ($script:Ext -and $script:Ext -notcontains ([IO.Path]::GetExtension($Nombre).TrimStart('.').ToLower())) { return $false }
    if ($script:Desde -gt [datetime]::MinValue -and $Fecha -lt $script:Desde) { return $false }
    $true
}
function Get-Cabecera { param([string]$Ruta)
    try { $s = [IO.File]::OpenRead($Ruta); try { $b = New-Object byte[] 4; $n = $s.Read($b, 0, 4); [Text.Encoding]::ASCII.GetString($b, 0, $n) } finally { $s.Dispose() } } catch { '' }
}
function Format-FechaRec { param([datetime]$F) if ($F -gt [datetime]'1990-01-01') { $F.ToString('dd/MM/yyyy') } else { '' } }

# ====================================================================================
if ($Modo -eq 'Analizar' -and -not @($Ids).Count) {
    Paso 'Preparando las preguntas' 1
    foreach ($k in $Tipos.Keys) { Add-Item -Id "tipo:$k" -Grupo '¿Qué buscás?' -Titulo $Tipos[$k][0] -Detalle $Tipos[$k][1] -Marcado $false }
    Add-Item -Id 'tipo:todo' -Grupo '¿Qué buscás?' -Titulo 'No sé / cualquier archivo' -Detalle 'Busca todo lo borrado. Después podés buscar por nombre en la lista.' -Marcado $true
    foreach ($k in $Cuando.Keys) { Add-Item -Id "cuando:$k" -Grupo '¿Cuándo lo borraste?' -Titulo $Cuando[$k][0] -Detalle 'La fecha es aproximada: si no estás seguro, elegí «No sé».' -Marcado $false }
    Add-Item -Id 'cuando:nose' -Grupo '¿Cuándo lo borraste?' -Titulo 'No sé' -Detalle 'Busca sin importar la fecha.' -Marcado $true
    $cu = Get-CarpetasUsuario
    foreach ($k in $cu.Keys) { Add-Item -Id "donde:$k" -Grupo '¿Dónde estaba?' -Titulo $cu[$k][0] -Detalle (@($cu[$k][1]) -join ' · ') -Marcado $false }
    Add-Item -Id 'donde:nose' -Grupo '¿Dónde estaba?' -Titulo 'No sé / en otro lado' -Detalle 'Busca en todas las carpetas (menos las de Windows y los programas).' -Marcado $true
    $discos = Get-DiscosRecuperables
    foreach ($d in $discos) {
        $libre = if ($d.Size) { "$(Format-Tamano $d.FreeSpace) libres de $(Format-Tamano $d.Size)" } else { '' }
        Add-Item -Id "disco:$($d.DeviceID.TrimEnd(':'))" -Grupo '¿En qué disco estaba?' -Titulo (Get-NombreDisco $d) -Detalle $libre -Marcado ($discos.Count -eq 1)
    }
    if ($discos.Count -gt 1) { Add-Item -Id 'disco:todos' -Grupo '¿En qué disco estaba?' -Titulo 'No sé: buscar en todos' -Detalle 'Revisa todos los discos, pendrives y tarjetas conectados.' -Marcado $true }
    Add-Item -Id 'opc:sistema' -Grupo 'Opciones' -Titulo 'Incluir archivos de Windows y de programas' -Detalle 'Son muchísimos y casi nunca hacen falta. Dejalo sin marcar salvo que busques algo de esas carpetas.' -Marcado $false
    if ($Sync) { $Sync.Fase = 'Elegir' }
    Publish-Items
    return
}

if ($Modo -eq 'Analizar') {
    Add-Type -Path (Join-Path $AppDir 'core\Recuperar.cs') -ErrorAction Stop
    # --- Lo que eligió la persona
    $tiposElegidos = @($Ids | Where-Object { $_ -like 'tipo:*' } | ForEach-Object { $_.Substring(5) })
    $script:Ext = $null
    if ($tiposElegidos.Count -and $tiposElegidos -notcontains 'todo') { $script:Ext = @($tiposElegidos | Where-Object { $Tipos.Contains($_) } | ForEach-Object { $Tipos[$_][2] -split ' ' }) }
    $cuandos = @($Ids | Where-Object { $_ -like 'cuando:*' } | ForEach-Object { $_.Substring(7) })
    $script:Desde = [datetime]::MinValue
    if ($cuandos.Count -and $cuandos -notcontains 'nose') { $dias = ($cuandos | Where-Object { $Cuando.Contains($_) } | ForEach-Object { $Cuando[$_][1] } | Measure-Object -Maximum).Maximum; $script:Desde = (Get-Date).Date.AddDays(-[int]$dias) }
    $dondes = @($Ids | Where-Object { $_ -like 'donde:*' } | ForEach-Object { $_.Substring(6) })
    $cu = Get-CarpetasUsuario
    $rutasDonde = @()
    if ($dondes.Count -and $dondes -notcontains 'nose') { foreach ($k in $dondes) { if ($cu.Contains($k)) { $rutasDonde += $cu[$k][1] } } }
    $sistema = $Ids -contains 'opc:sistema'
    $todos = Get-DiscosRecuperables
    $elegidos = @($Ids | Where-Object { $_ -like 'disco:*' } | ForEach-Object { $_.Substring(6) })
    $discos = if (-not $elegidos.Count -or $elegidos -contains 'todos') { $todos } else { @($todos | Where-Object { $elegidos -contains $_.DeviceID.TrimEnd(':') }) }
    if ($rutasDonde.Count) { $discos = @($discos | Where-Object { $d = $_.DeviceID; @($rutasDonde | Where-Object { $_ -like "$d\*" }).Count }) }
    $total = 3 + $discos.Count
    Log ("   Tipos: {0} · Desde: {1} · Carpetas: {2} · Discos: {3}" -f $(if ($script:Ext) { $tiposElegidos -join ', ' } else { 'todos' }), $(if ($script:Desde -gt [datetime]::MinValue) { $script:Desde.ToString('dd/MM/yyyy') } else { 'sin fecha' }), $(if ($rutasDonde) { $rutasDonde -join '; ' } else { 'todas' }), (@($discos | ForEach-Object { $_.DeviceID }) -join ' '))
    $vistos = New-Object 'System.Collections.Generic.HashSet[string]' ([StringComparer]::OrdinalIgnoreCase)

    # --- 1. Lo que todavía está en la papelera
    Paso 'Mirando la papelera' $total
    $sid = [Security.Principal.WindowsIdentity]::GetCurrent().User.Value
    $nPap = 0
    foreach ($d in $todos) {
        $dir = "$($d.DeviceID)\`$Recycle.Bin\$sid"
        foreach ($i in @(Invoke-SinCorte { Get-ChildItem -LiteralPath $dir -Force -Filter '$I*' -ErrorAction Stop })) {
            $info = $null; try { $info = [McKay.Recupera]::LeerIndice($i.FullName) } catch {}
            if (-not $info) { continue }
            $r = Join-Path $dir ('$R' + $i.Name.Substring(2))
            if (-not (Test-Path -LiteralPath $r)) { continue }
            $esCarpeta = (Get-Item -LiteralPath $r -Force).PSIsContainer
            if (-not $esCarpeta -and -not (Test-FiltroArchivo $info.Nombre $info.FechaBorrado $info.Tamano)) { continue }
            if ($esCarpeta -and $script:Ext) { continue }
            if ($rutasDonde.Count -and -not @($rutasDonde | Where-Object { "$($info.Carpeta)\" -like "$_\*" }).Count) { continue }
            $nPap++
            [void]$vistos.Add("$($info.Carpeta)\$($info.Nombre)")
            Add-Item -Id "papelera|$r" -Grupo 'Todavía en la papelera' -Titulo $info.Nombre -Detalle ("Lo borraste el {0} de {1}. Sigue entero en la papelera." -f (Format-FechaRec $info.FechaBorrado), $info.Carpeta) -Tamano $(if ($esCarpeta) { 'carpeta' } else { Format-Tamano $info.Tamano }) -Marcado $false -Fecha ([long]$info.FechaBorrado.ToString('yyyyMMdd'))
        }
    }
    Log "   En la papelera: $nPap"

    # --- 2. Copias automáticas de AutoCAD y Office
    Paso 'Buscando copias automáticas de tus programas' $total
    $nCop = 0
    function Add-Copia { param($F, [string]$Que, [string]$Como, [string]$NuevaExt = '')
        if (-not $vistos.Add($F.FullName)) { return }
        if ($script:Desde -gt [datetime]::MinValue -and $F.LastWriteTime -lt $script:Desde) { return }
        $script:nCop++
        Add-Item -Id "copia|$($F.FullName)|$NuevaExt" -Grupo 'Copias automáticas de tus programas' -Titulo $F.Name -Detalle ("{0}, del {1}, en {2}. {3}" -f $Que, (Format-FechaRec $F.LastWriteTime), $F.DirectoryName, $Como) -Tamano (Format-Tamano $F.Length) -Marcado $false -Fecha ([long]$F.LastWriteTime.ToString('yyyyMMdd'))
    }
    $script:nCop = 0
    $quiereTodo = -not $script:Ext
    if ($quiereTodo -or $script:Ext -contains 'dwg') {
        # AutoCAD guarda una copia .bak al lado de cada plano y copias automáticas .sv$ en la carpeta temporal
        $dondeBak = if ($rutasDonde.Count) { $rutasDonde } else { @($cu.escritorio[1]) + @($cu.documentos[1]) + @($cu.descargas[1]) }
        foreach ($c in @($dondeBak | Where-Object { $_ -and (Test-Path -LiteralPath $_) } | Select-Object -Unique)) {
            foreach ($f in @(Invoke-SinCorte { Get-ChildItem -LiteralPath $c -Recurse -Force -File -Filter '*.bak' -ErrorAction SilentlyContinue })) {
                if ((Get-Cabecera $f.FullName) -eq 'AC10') { Add-Copia $f 'Copia de respaldo de AutoCAD' 'Al recuperarla se guarda como .dwg, lista para abrir.' 'dwg' }
            }
        }
        foreach ($c in @($env:TEMP, (Join-Path $env:LOCALAPPDATA 'Temp')) | Select-Object -Unique) {
            foreach ($f in @(Invoke-SinCorte { Get-ChildItem -LiteralPath $c -Recurse -Force -File -Filter '*.sv$' -ErrorAction SilentlyContinue })) { Add-Copia $f 'Guardado automático de AutoCAD' 'Al recuperarlo se guarda como .dwg, listo para abrir.' 'dwg' }
        }
    }
    if ($quiereTodo -or $script:Ext -contains 'docx') {
        $office = @(
            @((Join-Path $env:APPDATA 'Microsoft\Word'), '*.asd', 'Recuperación automática de Word', 'Abrilo con Word (Archivo > Abrir).'),
            @((Join-Path $env:APPDATA 'Microsoft\Word'), '*.wbk', 'Copia de seguridad de Word', 'Abrilo con Word.'),
            @((Join-Path $env:APPDATA 'Microsoft\Excel'), '*.xls*', 'Recuperación automática de Excel', 'Abrilo con Excel.'),
            @((Join-Path $env:APPDATA 'Microsoft\Excel'), '*.xar', 'Recuperación automática de Excel', 'Al recuperarlo se guarda como .xlsx.'),
            @((Join-Path $env:APPDATA 'Microsoft\PowerPoint'), '*.ppt*', 'Recuperación automática de PowerPoint', 'Abrilo con PowerPoint.'),
            @((Join-Path $env:LOCALAPPDATA 'Microsoft\Office\UnsavedFiles'), '*', 'Documento de Office sin guardar', 'Abrilo con el programa de Office que corresponda.')
        )
        foreach ($o in $office) {
            if (-not (Test-Path -LiteralPath $o[0])) { continue }
            foreach ($f in @(Invoke-SinCorte { Get-ChildItem -LiteralPath $o[0] -Recurse -Force -File -Filter $o[1] -ErrorAction SilentlyContinue })) { Add-Copia $f $o[2] $o[3] $(if ($o[1] -eq '*.xar') { 'xlsx' } else { '' }) }
        }
    }
    Log "   Copias automáticas: $script:nCop"

    # --- 3. Copias de Windows (puntos de restauración / versiones anteriores)
    Paso 'Buscando en las copias de Windows' $total
    $nVer = 0
    $vols = @{}
    foreach ($v in @(Get-CimInstance Win32_Volume -ErrorAction SilentlyContinue)) { if ($v.DriveLetter) { $vols["$($v.DeviceID)"] = "$($v.DriveLetter)" } }
    $copiasWin = @(Get-CimInstance Win32_ShadowCopy -ErrorAction SilentlyContinue | Where-Object { $vols.ContainsKey("$($_.VolumeName)") } | Sort-Object InstallDate -Descending)
    $porRelativa = @{}
    foreach ($sc in $copiasWin) {
        $letra = $vols["$($sc.VolumeName)"]
        if (-not @($discos | Where-Object { $_.DeviceID -eq $letra }).Count) { continue }
        $link = Open-Sombra "$($sc.DeviceObject)"
        if (-not $link) { continue }
        $bases = if ($rutasDonde.Count) { @($rutasDonde | Where-Object { $_ -like "$letra\*" }) } elseif ($letra -eq $env:SystemDrive) { @($cu.Values | ForEach-Object { $_[1] } | Where-Object { $_ -like "$letra\*" }) } else { @("$letra\") }
        $n = 0
        foreach ($b in ($bases | Select-Object -Unique)) {
            $rel = $b.Substring(2)
            $enSombra = $link + $rel
            if (-not (Test-Path -LiteralPath $enSombra)) { continue }
            foreach ($f in @(Invoke-SinCorte { Get-ChildItem -LiteralPath $enSombra -Recurse -Force -File -ErrorAction SilentlyContinue | Select-Object -First 30000 })) {
                # (la carpeta temporal puede venir con nombre corto o largo: se corta después del nombre del acceso)
                $hoja = Split-Path $link -Leaf
                $relF = $f.FullName.Substring($f.FullName.IndexOf($hoja) + $hoja.Length)
                if ($porRelativa.ContainsKey($relF)) { continue }
                if (-not $sistema -and $relF -match '(?i)\\(AppData|\$Recycle\.Bin|Windows|Program Files[^\\]*|ProgramData)\\') { continue }
                if (-not (Test-FiltroArchivo $f.Name $f.LastWriteTime $f.Length)) { continue }
                if (Test-Path -LiteralPath ($letra + $relF)) { continue }   # sigue estando: no hace falta
                if ($vistos.Contains($letra + $relF)) { continue }           # ya está en la papelera
                $porRelativa[$relF] = 1; $n++; $nVer++
                [void]$vistos.Add(($letra + $relF))
                $fs = [datetime]$sc.InstallDate
                Add-Item -Id "version|$($sc.DeviceObject)|$relF" -Grupo 'En copias de Windows (versiones anteriores)' -Titulo $f.Name -Detalle ("Estaba en {0}. Windows guardó una copia el {1}: se recupera como estaba ese día." -f ($letra + (Split-Path $relF -Parent)), (Format-FechaRec $fs)) -Tamano (Format-Tamano $f.Length) -Marcado $false -Fecha ([long]$f.LastWriteTime.ToString('yyyyMMdd'))
            }
        }
    }
    Close-Sombras
    Log "   En copias de Windows: $nVer ($($copiasWin.Count) copias revisadas)"

    # --- 4. En el disco: archivos borrados que todavía figuran
    $nRec = 0; $nParte = 0; $nNo = 0
    $ssd = @{}
    try { foreach ($p in @(Get-PhysicalDisk -ErrorAction Stop)) { foreach ($pa in @(Get-Partition -DiskNumber $p.DeviceId -ErrorAction SilentlyContinue)) { if ($pa.DriveLetter) { $ssd["$($pa.DriveLetter)"] = ("$($p.MediaType)" -eq 'SSD') } } } } catch {}
    foreach ($d in $discos) {
        $l = $d.DeviceID.TrimEnd(':')
        Paso "Buscando lo borrado en $(Get-NombreDisco $d)" $total
        $f = New-Object McKay.RecFiltro
        if ($script:Ext) { $f.Extensiones = [string[]]$script:Ext }
        $f.Desde = $script:Desde
        $prefijos = @($rutasDonde | Where-Object { $_ -like "$($d.DeviceID)\*" } | ForEach-Object { $_.Substring(2) })
        if ($prefijos.Count) { $f.Carpetas = [string[]]$prefijos }
        $f.IncluirSistema = $sistema
        $f.Maximo = 2000
        $res = @()
        # Que lo borrado recién quede escrito en el disco antes de leerlo
        try { Write-VolumeCache -DriveLetter $l -ErrorAction Stop } catch {}
        try { $res = @([McKay.Recupera]::Buscar($l, $f)) }
        catch { Add-Aviso "No se pudo revisar $($d.DeviceID): $($_.Exception.Message)" 'Buscar'; Log "   $($d.DeviceID): $($_.Exception.Message)"; continue }
        $esSsd = $ssd.ContainsKey($l) -and $ssd[$l]
        Log ("   {0} ({1}{2}): {3} borrados que coinciden" -f $d.DeviceID, $d.FileSystem, $(if ($esSsd) { ', SSD' } else { '' }), $res.Count)
        foreach ($a in $res) {
            if ($a.Carpeta -and $vistos.Contains("$($d.DeviceID)$($a.Carpeta)\$($a.Nombre)")) { continue }   # ya está en una copia de Windows
            $donde = if ($a.Carpeta) { "$($d.DeviceID)$($a.Carpeta)" } else { 'una carpeta que ya no existe' }
            $fecha = if ($a.FechaBorrado -gt [datetime]'1990-01-01') { "Lo borraste el $(Format-FechaRec $a.FechaBorrado) (estaba en la papelera)." } elseif ($a.Fecha -gt [datetime]'1990-01-01') { "Última fecha conocida: $(Format-FechaRec $a.Fecha)." } else { '' }
            $orden = if ($a.Fecha -gt [datetime]'1990-01-01') { [long]$a.Fecha.ToString('yyyyMMdd') } else { 0 }
            $id = "rec|$l|$($a.Clave)|$($a.Nombre)|$($a.Carpeta)"
            if ($a.Recuperable -ge 100 -and $a.Estado -ne 'distinto') {
                $nRec++
                $txt = "Estaba en $donde. $fecha " + $(if ($a.Estado -eq 'sano') { 'Se puede recuperar entero: el contenido sigue ahí.' } else { 'Se puede recuperar entero.' })
                Add-Item -Id $id -Grupo 'Borrados que se pueden recuperar' -Titulo $a.Nombre -Detalle "$txt $($a.Motivo)".Trim() -Tamano (Format-Tamano $a.Tamano) -Marcado $false -Fecha $orden
            } elseif ($a.Recuperable -gt 0) {
                $nParte++
                Add-Item -Id $id -Grupo 'Borrados que se recuperan en parte' -Titulo $a.Nombre -Detalle "Estaba en $donde. $fecha Se recupera alrededor del $($a.Recuperable) %. $($a.Motivo) Puede que no abra, o que abra con partes dañadas.".Trim() -Tamano (Format-Tamano $a.Tamano) -Marcado $false -Fecha $orden
            } else {
                $nNo++
                Add-Item -Id "info:no|$l|$($a.Clave)" -Grupo 'Borrados que ya no se pueden recuperar' -Titulo $a.Nombre -Detalle "Estaba en $donde. $fecha $($a.Motivo)".Trim() -Tamano (Format-Tamano $a.Tamano) -Marcado $false -Fecha $orden -Oculto $true
            }
        }
        if ($esSsd -and $res.Count -and -not @($res | Where-Object { $_.Recuperable -gt 0 }).Count) {
            Add-Item -Id "info:ssd$l" -Grupo 'Para tener en cuenta' -Titulo "El disco $($d.DeviceID) es SSD" -Detalle 'En los discos SSD, Windows le avisa al disco cuando borrás algo y el disco lo limpia enseguida. Por eso aparecen los nombres pero ya no el contenido. Lo que sí puede servir: la papelera, las copias automáticas y las copias de Windows de arriba, o una copia en OneDrive, Google Drive, un pendrive o el correo.' -Marcado $false
        }
    }
    if ($Items.Count -eq 0) {
        Add-Item -Id 'info:nada' -Grupo 'Resultado' -Titulo 'No se encontró nada con lo que elegiste' -Detalle 'Probá con «No sé» en la fecha, la carpeta o el tipo, o buscá en otro disco. Si estaba en OneDrive, Google Drive o el correo, mirá también su papelera en la web.' -Marcado $false
    }
    Add-Item -Id 'info:como' -Grupo 'Cómo seguir' -Titulo 'Marcá lo que querés y tocá «Recuperar»' -Detalle 'Te va a pedir una carpeta para guardarlo. Lo que se rescata del disco se guarda en OTRO disco o en un pendrive: si se guarda en el mismo, puede pisar justo lo que querés recuperar. Mientras tanto, conviene no instalar ni descargar nada en ese disco.' -Marcado $false
    if ($Sync) { $Sync.Fase = 'Resultados' }
    Log "   Para recuperar: $nRec enteros, $nParte en parte, $nNo que ya no se pueden"
    Publish-Items
    return
}

# ====================================================================================
# Ejecutar: copiar lo marcado a la carpeta elegida
Add-Type -Path (Join-Path $AppDir 'core\Recuperar.cs') -ErrorAction Stop
$destBase = @($Ids | Where-Object { $_ -like 'destino:*' } | ForEach-Object { $_.Substring(8) })[0]
$lista = @($Ids | Where-Object { $_ -and $_ -notlike 'destino:*' })
if (-not $destBase) { throw 'Falta la carpeta donde guardar lo recuperado.' }
$dest = Join-Path $destBase ("Recuperado por McKay {0}" -f (Get-Date).ToString('yyyy-MM-dd HH.mm'))
New-Item -ItemType Directory -Path $dest -Force -ErrorAction Stop | Out-Null
$raizDest = [IO.Path]::GetPathRoot($dest).ToUpper()
$ok = 0; $dudosos = 0
$i = 0
foreach ($id in $lista) {
    $i++; $nombre = $null
    $p = $id -split '\|'
    try {
        switch ($p[0]) {
            'rec' {
                $letra = $p[1]; $nombre = $p[3]
                Paso "Recuperando $nombre" $lista.Count
                if ("$($letra):\".ToUpper() -eq $raizDest) { throw 'no se puede guardar en el mismo disco donde estaba (podría pisarlo). Elegí otro disco o un pendrive.' }
                $a = [McKay.Recupera]::Volver($letra, $p[2])
                $a.Nombre = $nombre
                $archivo = Get-DestinoLibre $dest $nombre
                $estado = [McKay.Recupera]::Copiar($a, $archivo)
                if ($a.Recuperable -lt 100 -or $estado -in 'distinto', 'vacio') { $dudosos++; Log "   ? $nombre ($($a.Recuperable) %, $estado)" } else { Log "   OK $nombre" }
                $ok++
            }
            'papelera' {
                $ruta = $p[1]
                $info = $null; try { $info = [McKay.Recupera]::LeerIndice((Join-Path (Split-Path $ruta) ('$I' + (Split-Path $ruta -Leaf).Substring(2)))) } catch {}
                $nombre = if ($info) { $info.Nombre } else { Split-Path $ruta -Leaf }
                Paso "Copiando $nombre de la papelera" $lista.Count
                Copy-Item -LiteralPath $ruta -Destination (Get-DestinoLibre $dest $nombre) -Recurse -Force -ErrorAction Stop
                Log "   OK $nombre"; $ok++
            }
            'copia' {
                $ruta = $p[1]; $ext = $p[2]
                $nombre = Split-Path $ruta -Leaf
                if ($ext) { $nombre = [IO.Path]::GetFileNameWithoutExtension($nombre) + ".$ext" }
                Paso "Copiando $nombre" $lista.Count
                Copy-Item -LiteralPath $ruta -Destination (Get-DestinoLibre $dest $nombre) -Force -ErrorAction Stop
                Log "   OK $nombre"; $ok++
            }
            'version' {
                $link = Open-Sombra $p[1]
                if (-not $link) { throw 'la copia de Windows ya no está disponible' }
                $nombre = Split-Path $p[2] -Leaf
                Paso "Copiando $nombre de una copia de Windows" $lista.Count
                Copy-Item -LiteralPath ($link + $p[2]) -Destination (Get-DestinoLibre $dest $nombre) -Force -ErrorAction Stop
                Log "   OK $nombre"; $ok++
            }
        }
    }
    catch { $q = if ($nombre) { $nombre } else { $id }; Add-Aviso $_.Exception.Message $q; Log "   No se pudo: $q ($($_.Exception.Message))" }
}
Close-Sombras
Write-McKayLog 'Recuperar' "Recuperados $ok de $($lista.Count) en $dest"
$txt = "Están en la carpeta «$(Split-Path $dest -Leaf)», dentro de $destBase."
if ($dudosos) { $txt += " $dudosos podrían estar incompletos o dañados: probá abrirlos." }
Set-Resumen -Titulo $(if ($ok -eq 1) { 'Se recuperó 1 archivo' } else { "Se recuperaron $ok archivos" }) -Texto $txt
