#requires -version 5.1
<#
    MCKAY SYSTEM - Módulo "Recuperar archivos"
    ------------------------------------------
    1. Sin Ids: muestra las preguntas (qué buscás, cuándo lo borraste, dónde estaba,
       en qué disco), todas con la opción "No sé".
    2. Analizar con lo elegido: busca primero lo rápido (lo que sigue en la papelera,
       copias automáticas de AutoCAD y Office, copias de Windows de tus carpetas) y
       después en el disco con el motor Aurora (core\Recuperar.cs). No cambia nada: solo lee.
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
    semana = @('Últimos 7 días', 7)
    mes    = @('Últimos 30 días', 30)
    anio   = @('Último año', 365)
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
# ¿El archivo es de verdad de ese tipo? (por cómo empieza). Evita listar archivos de programas que solo comparten la extensión
$FirmasVivas = @{
    dwg = @('AC10'); pdf = @('%PDF'); docx = @('PK'); xlsx = @('PK'); pptx = @('PK'); docm = @('PK'); xlsm = @('PK'); odt = @('PK'); ods = @('PK'); odp = @('PK'); zip = @('PK'); skp = @('PK', 'ÿþÿ')
    dwfx = @('PK'); doc = @('ÐÏ'); xls = @('ÐÏ'); ppt = @('ÐÏ'); pub = @('ÐÏ'); rvt = @('ÐÏ'); rfa = @('ÐÏ'); max = @('ÐÏ'); rar = @('Rar!'); '7z' = @("7z")
    stp = @('ISO-10303-21'); step = @('ISO-10303-21'); ifc = @('ISO-10303-21'); rtf = @('{\rtf')
}
function Test-FirmaViva { param([string]$Ruta, [string]$Ext)
    if (-not $FirmasVivas.ContainsKey($Ext)) { return $true }
    try {
        $s = [IO.File]::OpenRead($Ruta)
        try { $b = New-Object byte[] 12; $n = $s.Read($b, 0, 12); $cab = [Text.Encoding]::GetEncoding(28591).GetString($b, 0, $n) } finally { $s.Dispose() }
    } catch { return $false }
    foreach ($f in $FirmasVivas[$Ext]) { if ($cab.StartsWith($f)) { return $true } }
    $false
}
function Format-FechaRec { param([datetime]$F) if ($F -gt [datetime]'1990-01-01') { $F.ToString('dd/MM/yyyy') } else { '' } }

# Configuración de AutoCAD de la persona (HKEY_USERS con su SID: con permisos de otra cuenta, HKCU sería de esa cuenta)
function Get-ClavesAcad { param([string]$Sid)
    foreach ($prod in 'AutoCAD', 'AutoCAD LT') {
        foreach ($r in @(Get-ChildItem -LiteralPath "Registry::HKEY_USERS\$Sid\Software\Autodesk\$prod" -ErrorAction SilentlyContinue)) {
            foreach ($a in @(Get-ChildItem -LiteralPath $r.PSPath -ErrorAction SilentlyContinue | Where-Object { $_.PSChildName -like 'ACAD*' })) { $a.PSPath }
        }
    }
}
# Carpetas donde AutoCAD guarda sus copias automáticas (.sv$), si la persona la cambió en Opciones
function Get-CarpetasGuardadoAcad { param([string]$Sid)
    foreach ($a in @(Get-ClavesAcad $Sid)) {
        foreach ($pf in @(Get-ChildItem -LiteralPath "$a\Profiles" -ErrorAction SilentlyContinue)) {
            $v = "$((Get-ItemProperty -LiteralPath "$($pf.PSPath)\General" -ErrorAction SilentlyContinue).SavefilePath)".Trim()
            if ($v) { [Environment]::ExpandEnvironmentVariables($v).TrimEnd('\') }
        }
    }
}
# Los últimos planos que abrió AutoCAD (su lista de archivos recientes)
function Get-RecientesAcad { param([string]$Sid)
    foreach ($a in @(Get-ClavesAcad $Sid)) {
        foreach ($k in @("$a\Recent File List") + @(Get-ChildItem -LiteralPath "$a\Profiles" -ErrorAction SilentlyContinue | ForEach-Object { "$($_.PSPath)\Recent File List" })) {
            $pr = Get-ItemProperty -LiteralPath $k -ErrorAction SilentlyContinue
            if ($pr) { foreach ($x in $pr.PSObject.Properties) { if ($x.Name -match '^File\d+$' -and "$($x.Value)".Trim()) { "$($x.Value)".Trim() } } }
        }
    }
}
# Recorre carpetas buscando archivos de ciertos tipos que siguen existiendo (rápido, en C#, con tiempo máximo)
if (-not ('McKay.Vivas' -as [type])) {
    Add-Type -TypeDefinition @'
using System;
using System.Collections.Generic;
using System.IO;
namespace McKay {
    public static class Vivas {
        public static bool Completo;
        public static List<string> Buscar(string[] raices, string[] exts, string[] saltear, int segundos, int maximo) {
            HashSet<string> ext = new HashSet<string>(exts, StringComparer.OrdinalIgnoreCase);
            HashSet<string> salta = new HashSet<string>(saltear, StringComparer.OrdinalIgnoreCase);
            DateTime fin = DateTime.UtcNow.AddSeconds(segundos);
            List<string> res = new List<string>();
            Stack<string> pila = new Stack<string>();
            for (int i = raices.Length - 1; i >= 0; i--) pila.Push(raices[i]);
            while (pila.Count > 0 && res.Count < maximo && DateTime.UtcNow < fin) {
                string d = pila.Pop();
                try { foreach (string f in Directory.EnumerateFiles(d)) { string e = Path.GetExtension(f); if (e.Length > 1 && ext.Contains(e.Substring(1))) res.Add(f); } } catch { }
                try {
                    foreach (string s in Directory.EnumerateDirectories(d)) {
                        try {
                            DirectoryInfo di = new DirectoryInfo(s);
                            if ((di.Attributes & FileAttributes.ReparsePoint) != 0) continue;
                            if (salta.Contains(di.Name)) continue;
                            pila.Push(s);
                        } catch { }
                    }
                } catch { }
            }
            Completo = pila.Count == 0;
            return res;
        }
    }
}
'@ -ErrorAction SilentlyContinue
}

# ====================================================================================
if ($Modo -eq 'Analizar' -and -not @($Ids).Count) {
    Paso 'Preparando las preguntas' 1
    foreach ($k in $Tipos.Keys) { Add-Item -Id "tipo:$k" -Grupo '¿Qué buscás?' -Titulo $Tipos[$k][0] -Detalle $Tipos[$k][1] -Marcado $false }
    Add-Item -Id 'tipo:todo' -Grupo '¿Qué buscás?' -Titulo 'No sé / cualquier archivo' -Detalle 'Busca todo lo borrado. Después podés buscar por nombre en la lista.' -Marcado $true
    # Cada período dice desde qué fecha busca (siempre hasta hoy). La fecha es aproximada: Windows solo sabe con
    # seguridad cuándo se borró algo si pasó por la papelera; si no, usa la última fecha que conoce del archivo.
    foreach ($k in $Cuando.Keys) {
        $desdeF = (Get-Date).Date.AddDays(-$Cuando[$k][1])
        $det = if ($k -eq 'hoy') { 'Desde hoy a las 00:00.' } else { "Desde el $($desdeF.ToString('dd/MM/yyyy')) hasta hoy." }
        Add-Item -Id "cuando:$k" -Grupo '¿Cuándo lo borraste?' -Titulo $Cuando[$k][0] -Detalle "$det La fecha es aproximada: Windows no siempre sabe cuándo se borró algo. Si dudás, elegí un período más largo o «No sé»." -Marcado $false
    }
    Add-Item -Id 'cuando:nose' -Grupo '¿Cuándo lo borraste?' -Titulo 'No sé' -Detalle 'Cualquier fecha. Es lo más seguro.' -Marcado $true
    $cu = Get-CarpetasUsuario
    foreach ($k in $cu.Keys) { Add-Item -Id "donde:$k" -Grupo '¿Dónde estaba?' -Titulo $cu[$k][0] -Detalle (@($cu[$k][1]) -join ' · ') -Marcado $false }
    Add-Item -Id 'donde:nose' -Grupo '¿Dónde estaba?' -Titulo 'No sé / en otro lado' -Detalle 'Busca en todas las carpetas (menos las de Windows y los programas).' -Marcado $true
    $discos = Get-DiscosRecuperables
    foreach ($d in $discos) {
        $libre = if ($d.Size) { "$(Format-Tamano $d.FreeSpace) libres de $(Format-Tamano $d.Size)" } else { '' }
        Add-Item -Id "disco:$($d.DeviceID.TrimEnd(':'))" -Grupo '¿En qué disco estaba?' -Titulo (Get-NombreDisco $d) -Detalle $libre -Marcado ($discos.Count -eq 1)
    }
    if ($discos.Count -gt 1) { Add-Item -Id 'disco:todos' -Grupo '¿En qué disco estaba?' -Titulo 'No sé: buscar en todos' -Detalle 'Revisa todos los discos, pendrives y tarjetas conectados.' -Marcado $true }
    Add-Item -Id 'opc:profundo' -Grupo 'Opciones' -Titulo 'Búsqueda a fondo (más lenta)' -Detalle 'Además busca por el contenido en todo el espacio libre: encuentra fotos, PDF, documentos de Office, videos, audios y planos aunque ya no quede su nombre, incluso en un pendrive formateado. Los nombres originales no vuelven. Tarda según el espacio libre: un pendrive de 32 GB, unos 10 a 20 minutos.' -Marcado $false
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
    # Datos de la persona (vienen de la ventana: con permisos de administrador de otra cuenta, $env y HKCU serían de esa cuenta)
    $ctx = @{}; $cu = [ordered]@{}
    foreach ($x in @($Ids | Where-Object { $_ -like 'ctx:*' })) {
        $resto = $x.Substring(4); $p = $resto.IndexOf(':'); if ($p -lt 1) { continue }
        $clave = $resto.Substring(0, $p); $valor = $resto.Substring($p + 1)
        if ($clave -eq 'carpeta') {
            $q = $valor.IndexOf(':'); if ($q -lt 1) { continue }
            $k = $valor.Substring(0, $q); $ruta = $valor.Substring($q + 1)
            if (-not $cu.Contains($k)) { $cu[$k] = @($k, @()) }
            $cu[$k] = @($k, @(@($cu[$k][1]) + $ruta))
        } else { $ctx[$clave] = $valor }
    }
    if (-not $cu.Count) { $cu = Get-CarpetasUsuario }
    $temp = if ($ctx.temp) { $ctx.temp } else { $env:TEMP }
    $appdata = if ($ctx.appdata) { $ctx.appdata } else { $env:APPDATA }
    $local = if ($ctx.local) { $ctx.local } else { $env:LOCALAPPDATA }
    $rutasDonde = @()
    if ($dondes.Count -and $dondes -notcontains 'nose') { foreach ($k in $dondes) { if ($cu.Contains($k)) { $rutasDonde += $cu[$k][1] } } }
    $sistema = $Ids -contains 'opc:sistema'
    $profundo = $Ids -contains 'opc:profundo'
    $usuario = if ($ctx.usuario) { $ctx.usuario } else { $env:USERNAME }
    $todos = Get-DiscosRecuperables
    $elegidos = @($Ids | Where-Object { $_ -like 'disco:*' } | ForEach-Object { $_.Substring(6) })
    $discos = if (-not $elegidos.Count -or $elegidos -contains 'todos') { $todos } else { @($todos | Where-Object { $elegidos -contains $_.DeviceID.TrimEnd(':') }) }
    if ($rutasDonde.Count) { $discos = @($discos | Where-Object { $d = $_.DeviceID; @($rutasDonde | Where-Object { $_ -like "$d\*" }).Count }) }
    $total = 5 + $discos.Count * $(if ($Ids -contains 'opc:profundo') { 2 } else { 1 })
    Log ("   Tipos: {0} · Desde: {1} · Carpetas: {2} · Discos: {3}" -f $(if ($script:Ext) { $tiposElegidos -join ', ' } else { 'todos' }), $(if ($script:Desde -gt [datetime]::MinValue) { $script:Desde.ToString('dd/MM/yyyy') } else { 'sin fecha' }), $(if ($rutasDonde) { $rutasDonde -join '; ' } else { 'todas' }), (@($discos | ForEach-Object { $_.DeviceID }) -join ' '))
    $vistos = New-Object 'System.Collections.Generic.HashSet[string]' ([StringComparer]::OrdinalIgnoreCase)

    # --- 1. Lo que todavía está en la papelera
    Paso 'Mirando la papelera' $total
    $sid = if ($ctx.sid) { $ctx.sid } else { [Security.Principal.WindowsIdentity]::GetCurrent().User.Value }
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
        $dondeBak = if ($rutasDonde.Count) { $rutasDonde } else { @(foreach ($k in 'escritorio', 'documentos', 'descargas') { if ($cu.Contains($k)) { $cu[$k][1] } }) }
        foreach ($c in @($dondeBak | Where-Object { $_ -and (Test-Path -LiteralPath $_) } | Select-Object -Unique)) {
            foreach ($f in @(Invoke-SinCorte { Get-ChildItem -LiteralPath $c -Recurse -Force -File -Filter '*.bak' -ErrorAction SilentlyContinue })) {
                if ((Get-Cabecera $f.FullName) -eq 'AC10') { Add-Copia $f 'Copia de respaldo de AutoCAD' 'Al recuperarla se guarda como .dwg, lista para abrir.' 'dwg' }
            }
        }
        foreach ($c in @(@($temp, (Join-Path $local 'Temp')) + @(Get-CarpetasGuardadoAcad $sid) | Where-Object { $_ -and (Test-Path -LiteralPath $_) } | Select-Object -Unique)) {
            foreach ($f in @(Invoke-SinCorte { Get-ChildItem -LiteralPath $c -Recurse -Force -File -Filter '*.sv$' -ErrorAction SilentlyContinue })) { Add-Copia $f 'Guardado automático de AutoCAD' 'Al recuperarlo se guarda como .dwg, listo para abrir.' 'dwg' }
        }
    }
    if ($quiereTodo -or $script:Ext -contains 'docx') {
        $office = @(
            @((Join-Path $appdata 'Microsoft\Word'), '*.asd', 'Recuperación automática de Word', 'Abrilo con Word (Archivo > Abrir).'),
            @((Join-Path $appdata 'Microsoft\Word'), '*.wbk', 'Copia de seguridad de Word', 'Abrilo con Word.'),
            @((Join-Path $appdata 'Microsoft\Excel'), '*.xls*', 'Recuperación automática de Excel', 'Abrilo con Excel.'),
            @((Join-Path $appdata 'Microsoft\Excel'), '*.xar', 'Recuperación automática de Excel', 'Al recuperarlo se guarda como .xlsx.'),
            @((Join-Path $appdata 'Microsoft\PowerPoint'), '*.ppt*', 'Recuperación automática de PowerPoint', 'Abrilo con PowerPoint.'),
            @((Join-Path $local 'Microsoft\Office\UnsavedFiles'), '*', 'Documento de Office sin guardar', 'Abrilo con el programa de Office que corresponda.')
        )
        foreach ($o in $office) {
            if (-not (Test-Path -LiteralPath $o[0])) { continue }
            foreach ($f in @(Invoke-SinCorte { Get-ChildItem -LiteralPath $o[0] -Recurse -Force -File -Filter $o[1] -ErrorAction SilentlyContinue })) { Add-Copia $f $o[2] $o[3] $(if ($o[1] -eq '*.xar') { 'xlsx' } else { '' }) }
        }
    }
    Log "   Copias automáticas: $script:nCop"

    # --- 2b. Lo que abrió hace poco y ya no está: Windows y AutoCAD guardan la ruta completa aunque el archivo se borre.
    #         Sirve para saber cómo se llamaba la carpeta, y esas carpetas se suman a la búsqueda en las copias de Windows.
    Paso 'Revisando lo que abriste hace poco' $total
    $recientes = @{}
    $dirRec = Join-Path $appdata 'Microsoft\Windows\Recent'
    $sh = $null; try { $sh = New-Object -ComObject WScript.Shell } catch {}
    if ($sh -and (Test-Path -LiteralPath $dirRec)) {
        foreach ($lnk in @(Get-ChildItem -LiteralPath $dirRec -Filter '*.lnk' -File -Force -ErrorAction SilentlyContinue | Sort-Object LastWriteTime -Descending | Select-Object -First 800)) {
            $t = ''; try { $t = "$($sh.CreateShortcut($lnk.FullName).TargetPath)" } catch {}
            if ($t -and -not $recientes.ContainsKey($t)) { $recientes[$t] = $lnk.LastWriteTime }
        }
    }
    foreach ($t in @(Get-RecientesAcad $sid)) { if (-not $recientes.ContainsKey($t)) { $recientes[$t] = [datetime]::MinValue } }
    $carpetasRecientes = New-Object System.Collections.Generic.List[string]
    $nRecientes = 0
    foreach ($t in @($recientes.Keys | Sort-Object { $recientes[$_] } -Descending)) {
        if ($t -notmatch '^[A-Za-z]:\\[^\\]') { continue }
        $extR = [IO.Path]::GetExtension($t).TrimStart('.').ToLower()
        if (-not $extR -or $extR -in 'lnk', 'exe', 'url', 'msi', 'tmp') { continue }
        if ($script:Ext -and $script:Ext -notcontains $extR) { continue }
        if (-not (Test-Path -LiteralPath $t.Substring(0, 3))) { continue }    # un pendrive o disco que ahora no está conectado
        if (Test-Path -LiteralPath $t) { continue }                          # sigue estando
        if ($rutasDonde.Count -and -not @($rutasDonde | Where-Object { $t -like "$_\*" }).Count) { continue }
        $carpR = Split-Path $t -Parent
        if (-not $carpetasRecientes.Contains($carpR)) { $carpetasRecientes.Add($carpR) }
        if ($nRecientes -ge 150) { continue }
        $nRecientes++
        $nomR = Split-Path $t -Leaf
        $det = "Estaba en $carpR." + $(if ($recientes[$t] -gt [datetime]'1990-01-01') { " Lo abriste por última vez el $(Format-FechaRec $recientes[$t])." } else { '' }) + " Buscá «$nomR» en la lista para ver si se puede recuperar."
        Add-Item -Id "info:reciente|$t" -Grupo 'Lo que abriste hace poco y ya no está' -Titulo $nomR -Detalle $det -Marcado $false -Fecha $(if ($recientes[$t] -gt [datetime]'1990-01-01') { [long]$recientes[$t].ToString('yyyyMMdd') } else { 0 })
    }
    Log "   Abiertos hace poco que ya no están: $nRecientes (en $($carpetasRecientes.Count) carpetas)"

    # --- 2c. Copias que siguen en la PC: el mismo tipo de archivo en otras carpetas (descargas, adjuntos de Outlook,
    #         WhatsApp, Teams, otros discos). Solo para planos, documentos y comprimidos: con fotos o música serían miles.
    $nViv = 0
    $extVivas = @($script:Ext | Where-Object { $_ -and (($Tipos['planos'][2] + ' ' + $Tipos['documentos'][2] + ' ' + $Tipos['comprimidos'][2]) -split ' ') -contains $_ })
    if ($extVivas.Count) {
        Paso 'Buscando copias que siguen en tu PC' $total
        $perfil = Split-Path (Split-Path $appdata -Parent) -Parent
        $raices = New-Object System.Collections.Generic.List[string]
        if ($perfil -and (Test-Path -LiteralPath $perfil)) { $raices.Add($perfil) }
        foreach ($d in $todos) {
            foreach ($sub in @(Invoke-SinCorte { [IO.Directory]::GetDirectories("$($d.DeviceID)\") })) {
                $hoja = Split-Path $sub -Leaf
                if ($hoja -match '^(Windows|Program Files.*|ProgramData|Users|\$.*|System Volume Information|Recovery|PerfLogs|MSOCache|Config\.Msi|OneDriveTemp|FileHistory|Intel|AMD|NVIDIA|Drivers)$') { continue }
                $raices.Add($sub)
            }
        }
        $saltear = [string[]]@('node_modules', '.git', '$Recycle.Bin', 'System Volume Information', 'McKaySystem', 'WinSxS', 'Program Files', 'Program Files (x86)')
        $vivas = @()
        try { $vivas = @([McKay.Vivas]::Buscar([string[]]$raices.ToArray(), [string[]]$extVivas, $saltear, 45, 5000)) } catch { Log "   Copias que siguen: $($_.Exception.Message)" }
        $infos = foreach ($v in $vivas) { if ($vistos.Contains($v)) { continue }; try { [IO.FileInfo]::new($v) } catch {} }
        foreach ($fi in @($infos | Where-Object { $_ -and $_.Length -gt 0 } | Sort-Object LastWriteTime -Descending | Where-Object { Test-FirmaViva $_.FullName $_.Extension.TrimStart('.').ToLower() } | Select-Object -First 1000)) {
            [void]$vistos.Add($fi.FullName); $nViv++
            $lugar = switch -Regex ($fi.FullName) {
                'WhatsApp' { ' Llegó por WhatsApp.'; break }
                'Content\.Outlook|\\Outlook\\|\\INetCache\\' { ' Es un adjunto de correo que Windows guardó.'; break }
                '\\(Microsoft\\Teams|MSTeams)' { ' Llegó por Teams.'; break }
                'Telegram' { ' Llegó por Telegram.'; break }
                '\\(Downloads|Descargas)\\' { ' Lo descargaste.'; break }
                default { '' }
            }
            Add-Item -Id "copia|$($fi.FullName)|" -Grupo 'Copias que siguen en tu PC' -Titulo $fi.Name -Detalle ("Sigue en $($fi.DirectoryName). Modificado el $(Format-FechaRec $fi.LastWriteTime).$lugar Es una copia que todavía existe: se recupera entera.") -Tamano (Format-Tamano $fi.Length) -Marcado $false -Fecha ([long]$fi.LastWriteTime.ToString('yyyyMMdd'))
        }
        Log "   Copias que siguen en la PC: $nViv$(if (-not [McKay.Vivas]::Completo) { ' (se cortó por tiempo: no se recorrió todo)' })"
    }

    # --- 2d. La nube: lo borrado de OneDrive, Google Drive o Dropbox queda en su papelera web (el disco no la toca)
    $perfilN = Split-Path (Split-Path $appdata -Parent) -Parent
    $nubes = [ordered]@{}
    if (@(Get-ChildItem -LiteralPath $perfilN -Directory -Filter 'OneDrive*' -ErrorAction SilentlyContinue).Count -or (Test-Path -LiteralPath "Registry::HKEY_USERS\$sid\Software\Microsoft\OneDrive\Accounts\Personal") -or (Test-Path -LiteralPath "Registry::HKEY_USERS\$sid\Software\Microsoft\OneDrive\Accounts\Business1")) {
        $nubes['OneDrive'] = @('https://onedrive.com', 'Entrá con tu cuenta y abrí «Papelera de reciclaje» en el menú de la izquierda.')
    }
    if ((Test-Path -LiteralPath "Registry::HKEY_USERS\$sid\Software\Google\DriveFS") -or (Test-Path -LiteralPath (Join-Path $local 'Google\DriveFS'))) {
        $nubes['Google Drive'] = @('https://drive.google.com/drive/trash', 'Se abre directamente su papelera.')
    }
    if ((Test-Path -LiteralPath (Join-Path $appdata 'Dropbox')) -or (Test-Path -LiteralPath (Join-Path $local 'Dropbox'))) {
        $nubes['Dropbox'] = @('https://www.dropbox.com/deleted_files', 'Se abre directamente la lista de archivos borrados.')
    }
    foreach ($n in $nubes.Keys) {
        Add-Item -Id "nube:$n" -Grupo 'Revisá también en la nube' -Titulo "Papelera de $n" -Detalle ("Si el archivo estaba en tu carpeta de $n, al borrarlo pasó a su papelera en la web. Ahí queda unos 30 días aunque el disco ya lo haya limpiado. $($nubes[$n][1])") -Url $nubes[$n][0] -Marcado $false
    }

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
        $bases = @(@($bases) + @($carpetasRecientes | Where-Object { $_ -like "$letra\*" }))   # carpetas de lo que abrió hace poco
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

    # --- 3b. Historial de archivos de Windows (copia de seguridad en un disco externo, si la persona la activó)
    # Guarda "X:\FileHistory\usuario\PC\Data\C\Users\...\Nombre (2026_12_10 14_00_00 UTC).ext"
    $nHis = 0; $porOriginal = @{}
    foreach ($d in $todos) {
        foreach ($data in @(Invoke-SinCorte { Get-ChildItem -LiteralPath "$($d.DeviceID)\FileHistory\$usuario" -Directory -ErrorAction Stop | ForEach-Object { Join-Path $_.FullName 'Data' } | Where-Object { Test-Path -LiteralPath $_ } })) {
            $bases = if ($rutasDonde.Count) { $rutasDonde } else { @($cu.Values | ForEach-Object { $_[1] }) }
            $bases = @(@($bases) + @($carpetasRecientes))
            foreach ($b in ($bases | Where-Object { $_ -match '^[A-Za-z]:\\' } | Select-Object -Unique)) {
                $enCopia = Join-Path $data ($b.Substring(0, 1) + $b.Substring(2))
                if (-not (Test-Path -LiteralPath $enCopia)) { continue }
                foreach ($f in @(Invoke-SinCorte { Get-ChildItem -LiteralPath $enCopia -Recurse -Force -File -ErrorAction SilentlyContinue | Select-Object -First 30000 })) {
                    if ($f.Name -notmatch '^(.*) \((\d{4})_(\d\d)_(\d\d) (\d\d)_(\d\d)_(\d\d) UTC\)(\.[^.]*)?$') { continue }
                    $orig = $matches[1] + $matches[8]
                    $fechaCopia = try { [datetime]::new([int]$matches[2], [int]$matches[3], [int]$matches[4], [int]$matches[5], [int]$matches[6], [int]$matches[7], [DateTimeKind]::Utc).ToLocalTime() } catch { $f.LastWriteTime }
                    $rel = $f.DirectoryName.Substring($data.Length + 1)
                    $original = $rel.Substring(0, 1) + ':' + $rel.Substring(1) + '\' + $orig
                    if (Test-Path -LiteralPath $original) { continue }        # sigue estando
                    if ($vistos.Contains($original)) { continue }
                    if (-not (Test-FiltroArchivo $orig $fechaCopia $f.Length)) { continue }
                    if ($porOriginal.ContainsKey($original) -and $porOriginal[$original].Cuando -ge $fechaCopia) { continue }
                    $porOriginal[$original] = @{ Ruta = $f.FullName; Cuando = $fechaCopia; Nombre = $orig; Largo = $f.Length; Donde = Split-Path $original -Parent }
                }
            }
        }
    }
    foreach ($k in $porOriginal.Keys) {
        $h = $porOriginal[$k]; $nHis++; [void]$vistos.Add($k)
        Add-Item -Id "historial|$($h.Ruta)|$($h.Nombre)" -Grupo 'En el Historial de archivos de Windows' -Titulo $h.Nombre -Detalle ("Estaba en {0}. Windows guardó una copia el {1}: se recupera como estaba ese día." -f $h.Donde, (Format-FechaRec $h.Cuando)) -Tamano (Format-Tamano $h.Largo) -Marcado $false -Fecha ([long]$h.Cuando.ToString('yyyyMMdd'))
    }
    Log "   En el Historial de archivos: $nHis"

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
                Add-Item -Id $id -Grupo 'Borrados que se recuperan en parte' -Titulo $a.Nombre -Detalle "Estaba en $donde. $fecha $(if ($a.Recuperable -le 5) { 'Se puede intentar.' } else { "Se recupera alrededor del $($a.Recuperable) %." }) $($a.Motivo) Puede que no abra, o que abra con partes dañadas.".Trim() -Tamano (Format-Tamano $a.Tamano) -Marcado $false -Fecha $orden
            } else {
                $nNo++
                Add-Item -Id "info:no|$l|$($a.Clave)" -Grupo 'Borrados que ya no se pueden recuperar' -Titulo $a.Nombre -Detalle "Estaba en $donde. $fecha $($a.Motivo)".Trim() -Tamano (Format-Tamano $a.Tamano) -Marcado $false -Fecha $orden -Oculto $true
            }
        }
        # --- 5. Búsqueda a fondo: por el contenido, en el espacio libre (si la persona la eligió)
        if ($profundo) {
            Paso "Búsqueda a fondo en $(Get-NombreDisco $d) (puede tardar)" $total
            $excluir = [long[]]@($res | Where-Object { $_.Recuperable -gt 0 -and $_.Tramos.Count } | ForEach-Object { $_.Tramos[0].Inicio })
            $trabajo = [powershell]::Create()
            [void]$trabajo.AddScript({ param($u, $fi, $ex) [McKay.Recupera]::Tallar($u, $fi, $ex) }).AddArgument($l).AddArgument($f).AddArgument($excluir)
            $h = $trabajo.BeginInvoke()
            $iniFondo = Get-Date
            while (-not $h.IsCompleted) {
                Start-Sleep -Milliseconds 700
                $pr = [McKay.Recupera]::Progreso
                # Cuánto falta, según cuánto tardó lo que ya recorrió
                $falta = ''
                if ($pr -ge 3 -and $pr -lt 100) {
                    $resto = ((Get-Date) - $iniFondo).TotalSeconds * (100 - $pr) / $pr
                    $falta = if ($resto -lt 90) { ' · falta menos de 2 minutos' } elseif ($resto -lt 5400) { " · faltan unos $([math]::Ceiling($resto / 60)) minutos" } else { " · faltan unas $([math]::Round($resto / 3600, 1)) horas" }
                }
                if ($Sync) { $Sync.Estado = "Búsqueda a fondo en $($d.DeviceID): $pr %$falta"; if ($Sync.Cancelado) { [McKay.Recupera]::Cancelar = $true } }
            }
            $tall = @()
            try { $tall = @($trabajo.EndInvoke($h)) } catch { Add-Aviso "La búsqueda a fondo en $($d.DeviceID) no pudo terminar: $($_.Exception.Message)" 'Buscar' }
            $trabajo.Dispose()
            $nombresTipo = @{ jpg = 'Foto'; heic = 'Foto'; png = 'Imagen'; gif = 'Imagen'; bmp = 'Imagen'; webp = 'Imagen'; pdf = 'PDF'; docx = 'Documento de Word'; xlsx = 'Planilla de Excel'; pptx = 'Presentación de PowerPoint'; odt = 'Documento'; ods = 'Planilla'; zip = 'Comprimido'; mp4 = 'Video'; mov = 'Video'; '3gp' = 'Video'; avi = 'Video'; m4a = 'Audio'; wav = 'Audio'; dwg = 'Plano de AutoCAD' }
            $cuenta = @{}
            foreach ($a in $tall) {
                $extT = $a.Extension; $tn = if ($nombresTipo.ContainsKey($extT)) { $nombresTipo[$extT] } else { 'Archivo' }
                $cuenta[$extT] = 1 + [int]$cuenta[$extT]
                $fem = $tn -match '^(Foto|Imagen|Planilla|Presentación)'
                $nom = if ($a.Fecha -gt [datetime]'1990-01-01') { "$tn del $($a.Fecha.ToString('yyyy-MM-dd HH.mm')).$extT" } else { "$tn $(if ($fem) { 'recuperada' } else { 'recuperado' }) $($cuenta[$extT]).$extT" }
                $txt = "Encontrado por su contenido en el espacio libre de $($d.DeviceID). El nombre original no se conserva." + $(if ($a.Fecha -gt [datetime]'1990-01-01') { " La foto es del $(Format-FechaRec $a.Fecha)." } else { '' }) + " $($a.Motivo)"
                $nRec++
                Add-Item -Id "rec|$l|$($a.Clave)|$nom|" -Grupo 'Encontrados por su contenido (sin el nombre original)' -Titulo $nom -Detalle $txt.Trim() -Tamano (Format-Tamano $a.Tamano) -Marcado $false -Fecha $(if ($a.Fecha -gt [datetime]'1990-01-01') { [long]$a.Fecha.ToString('yyyyMMdd') } else { 0 })
            }
            Log "   Búsqueda a fondo en $($d.DeviceID): $($tall.Count) encontrados por su contenido"
        }
        if ($esSsd -and $res.Count -and -not @($res | Where-Object { $_.Recuperable -gt 0 }).Count) {
            Add-Item -Id "info:ssd$l" -Grupo 'Para tener en cuenta' -Titulo "El disco $($d.DeviceID) es SSD" -Detalle 'En los discos SSD, Windows le avisa al disco cuando borrás algo y el disco lo limpia enseguida. Por eso aparecen los nombres pero ya no el contenido. Lo que sí puede servir: la papelera, las copias automáticas y las copias de Windows de arriba, o una copia en OneDrive, Google Drive, un pendrive o el correo.' -Marcado $false
        }
    }
    if (-not @($Items | Where-Object { $_.Id -notlike 'nube:*' }).Count) {
        Add-Item -Id 'info:nada' -Grupo 'Resultado' -Titulo 'No se encontró nada con lo que elegiste' -Detalle $(if ($profundo) { 'Probá con «No sé» en la fecha, la carpeta o el tipo, o buscá en otro disco.' } else { 'Probá la «Búsqueda a fondo» (en Opciones, tocando «Buscar otra cosa»): encuentra archivos aunque ya no quede su nombre. También podés probar con «No sé» en la fecha, la carpeta o el tipo.' }) + ' Si estaba en OneDrive, Google Drive o el correo, mirá también su papelera en la web.' -Marcado $false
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
$hechos = New-Object System.Collections.Generic.List[string]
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
                $ok++; $hechos.Add($id)
            }
            'papelera' {
                $ruta = $p[1]
                $info = $null; try { $info = [McKay.Recupera]::LeerIndice((Join-Path (Split-Path $ruta) ('$I' + (Split-Path $ruta -Leaf).Substring(2)))) } catch {}
                $nombre = if ($info) { $info.Nombre } else { Split-Path $ruta -Leaf }
                Paso "Copiando $nombre de la papelera" $lista.Count
                Copy-Item -LiteralPath $ruta -Destination (Get-DestinoLibre $dest $nombre) -Recurse -Force -ErrorAction Stop
                Log "   OK $nombre"; $ok++; $hechos.Add($id)
            }
            'historial' {
                $nombre = $p[2]
                Paso "Copiando $nombre del Historial de archivos" $lista.Count
                Copy-Item -LiteralPath $p[1] -Destination (Get-DestinoLibre $dest $nombre) -Force -ErrorAction Stop
                Log "   OK $nombre"; $ok++; $hechos.Add($id)
            }
            'copia' {
                $ruta = $p[1]; $ext = $p[2]
                $nombre = Split-Path $ruta -Leaf
                if ($ext) { $nombre = [IO.Path]::GetFileNameWithoutExtension($nombre) + ".$ext" }
                Paso "Copiando $nombre" $lista.Count
                Copy-Item -LiteralPath $ruta -Destination (Get-DestinoLibre $dest $nombre) -Force -ErrorAction Stop
                Log "   OK $nombre"; $ok++; $hechos.Add($id)
            }
            'version' {
                $link = Open-Sombra $p[1]
                if (-not $link) { throw 'la copia de Windows ya no está disponible' }
                $nombre = Split-Path $p[2] -Leaf
                Paso "Copiando $nombre de una copia de Windows" $lista.Count
                Copy-Item -LiteralPath ($link + $p[2]) -Destination (Get-DestinoLibre $dest $nombre) -Force -ErrorAction Stop
                Log "   OK $nombre"; $ok++; $hechos.Add($id)
            }
        }
    }
    catch { $q = if ($nombre) { $nombre } else { $id }; Add-Aviso $_.Exception.Message $q; Log "   No se pudo: $q ($($_.Exception.Message))" }
}
Close-Sombras
Write-McKayLog 'Recuperar' "Recuperados $ok de $($lista.Count) en $dest"
$txt = "Están en la carpeta «$(Split-Path $dest -Leaf)», dentro de $destBase."
if ($dudosos) { $txt += " $dudosos podrían estar incompletos o dañados: probá abrirlos." }
Set-Resumen -Titulo $(if ($ok -eq 1) { 'Se recuperó 1 archivo' } else { "Se recuperaron $ok archivos" }) -Texto $txt -Hechos $hechos.ToArray()
