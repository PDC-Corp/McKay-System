#requires -version 5.1
# MCKAY SYSTEM - Reportar un problema
# Arma un reporte que la persona ve completo antes de mandarlo. Nada sale de la PC solo: se manda
# cuando la persona toca Enviar. Va directo al buzón de soporte (con su correo solo si lo escribe y
# con imágenes o textos adjuntos si quiere). Si el buzón no está activado o no responde, se guarda
# en el Escritorio y se abre el correo de la persona con el mensaje escrito, como antes.
# Se carga con punto (dot-source) desde McKaySystem.ps1.

# Saca de un texto lo que identifica a la persona: carpeta de usuario, nombre de usuario,
# nombre de la PC y direcciones de correo.
function Hide-DatosPersonales { param([string]$Texto)
    if (-not $Texto) { return '' }
    $t = $Texto
    foreach ($par in @(@($env:USERPROFILE, '%USERPROFILE%'), @($env:USERNAME, '<usuario>'), @($env:COMPUTERNAME, '<equipo>'))) {
        $v = "$($par[0])"
        if ($v.Length -ge 3) { $t = [regex]::Replace($t, '(?<![\w])' + [regex]::Escape($v) + '(?![\w])', $par[1], 'IgnoreCase') }
    }
    [regex]::Replace($t, '[\w.+-]+@[\w-]+(\.[\w-]+)+', '<correo>')
}

# Datos técnicos generales del equipo (sin nada personal)
function Get-InfoReporte {
    $l = New-Object System.Collections.Generic.List[string]
    $canal = if ($McKayStore) { 'Microsoft Store' } else { 'GitHub' }
    $l.Add("McKay System $McKayVersion (versión de $canal)")
    try {
        $cv = Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion' -ErrorAction Stop
        $nombre = "$($cv.ProductName)"
        $build = 0; [void][int]::TryParse("$($cv.CurrentBuild)", [ref]$build)
        if ($build -ge 22000) { $nombre = $nombre -replace 'Windows 10', 'Windows 11' }
        $l.Add(("{0} {1} (compilación {2}.{3})" -f $nombre, $cv.DisplayVersion, $cv.CurrentBuild, $cv.UBR).Trim())
    } catch { $l.Add('Windows: no se pudo leer la versión') }
    $l.Add(("Sistema de {0} bits · PowerShell {1}" -f $(if ([Environment]::Is64BitOperatingSystem) { 64 } else { 32 }), $PSVersionTable.PSVersion))
    try { $l.Add(('Memoria RAM: {0:N0} GB' -f ((Get-CimInstance Win32_ComputerSystem -ErrorAction Stop).TotalPhysicalMemory / 1GB))) } catch {}
    try { $l.Add("Idioma de Windows: $((Get-Culture).Name)") } catch {}
    $l.Add("Abierta con permisos de administrador: $(if (Test-Admin) { 'sí' } else { 'no' })")
    try { if ($TemaActual) { $l.Add("Color de la app: $TemaActual") } } catch {}
    $l.ToArray()
}

# Últimas líneas del registro de la app (lo que hizo y los errores que anotó)
function Get-RegistroReciente { param([int]$Lineas = 60)
    $todas = New-Object System.Collections.Generic.List[string]
    $archivos = @(Get-ChildItem (Join-Path $McKayDatos 'logs') -Filter '*.log' -ErrorAction SilentlyContinue | Sort-Object Name | Select-Object -Last 2)
    foreach ($a in $archivos) { foreach ($x in @(Get-Content $a.FullName -Encoding UTF8 -ErrorAction SilentlyContinue)) { $todas.Add("$x") } }
    if (-not $todas.Count) { return @('(el registro está vacío)') }
    $desde = [math]::Max(0, $todas.Count - $Lineas)
    $todas.GetRange($desde, $todas.Count - $desde).ToArray()
}

# El reporte completo, tal como lo ve la persona y como se guarda en el archivo
function New-McKayReporte { param([string]$Descripcion, [string]$Seccion = '', [string]$Extra = '')
    $sb = New-Object System.Text.StringBuilder
    [void]$sb.AppendLine('REPORTE DE PROBLEMA - McKay System')
    [void]$sb.AppendLine(('Fecha: {0:yyyy-MM-dd HH:mm}' -f (Get-Date)))
    if ($Seccion) { [void]$sb.AppendLine("Sección: $Seccion") }
    [void]$sb.AppendLine('')
    [void]$sb.AppendLine('QUÉ PASÓ (contado por la persona)')
    $d = "$Descripcion".Trim(); if (-not $d) { $d = '(no escribió nada)' }
    [void]$sb.AppendLine($d)
    if ("$Extra".Trim()) {
        [void]$sb.AppendLine('')
        [void]$sb.AppendLine('LO QUE MOSTRÓ LA APP')
        [void]$sb.AppendLine("$Extra".Trim())
    }
    [void]$sb.AppendLine('')
    [void]$sb.AppendLine('EQUIPO')
    foreach ($x in Get-InfoReporte) { [void]$sb.AppendLine("  $x") }
    [void]$sb.AppendLine('')
    [void]$sb.AppendLine('ÚLTIMAS ACCIONES DE LA APP')
    foreach ($x in Get-RegistroReciente) { [void]$sb.AppendLine("  $x") }
    Hide-DatosPersonales $sb.ToString()
}

# Guarda el reporte en el Escritorio (si no se puede, en la carpeta de informes de la app)
function Save-McKayReporte { param([string]$Texto)
    $nombre = 'McKay-reporte-{0:yyyyMMdd-HHmm}.txt' -f (Get-Date)
    $carpetas = @([Environment]::GetFolderPath('Desktop'), (Join-Path $McKayDatos 'informes'))
    foreach ($c in $carpetas) {
        if (-not $c) { continue }
        try {
            if (-not (Test-Path $c)) { New-Item -ItemType Directory -Path $c -Force | Out-Null }
            $ruta = Join-Path $c $nombre
            [IO.File]::WriteAllText($ruta, $Texto, (New-Object System.Text.UTF8Encoding($true)))
            return $ruta
        } catch {}
    }
    return ''
}

# Asunto y cuerpo corto del correo (un enlace mailto no puede ser muy largo)
function Get-CorreoReporte { param([string]$Descripcion, [string]$Seccion = '', [string]$Archivo = '')
    $asunto = "Reporte McKay System $McKayVersion" + $(if ($Seccion) { " - $Seccion" } else { '' })
    $d = "$Descripcion".Trim()
    if ($d.Length -gt 700) { $d = $d.Substring(0, 700) + '...' }
    $c = New-Object System.Text.StringBuilder
    [void]$c.AppendLine('Hola Juan, te mando un problema que encontré en McKay System.')
    [void]$c.AppendLine('')
    [void]$c.AppendLine("Qué pasó: $(Hide-DatosPersonales $d)")
    [void]$c.AppendLine('')
    foreach ($x in @(Get-InfoReporte | Select-Object -First 3)) { [void]$c.AppendLine((Hide-DatosPersonales $x)) }
    if ($Archivo) {
        [void]$c.AppendLine('')
        [void]$c.AppendLine("Adjunto el reporte completo: $(Split-Path -Leaf $Archivo) (quedó en mi Escritorio).")
    }
    @{ Asunto = $asunto; Cuerpo = $c.ToString() }
}

# Abre el correo de la persona con el mensaje escrito. Devuelve $false si Windows no tiene un programa de correo.
function Open-CorreoReporte { param([string]$Asunto, [string]$Cuerpo)
    $url = 'mailto:{0}?subject={1}&body={2}' -f $McKaySoporte, [Uri]::EscapeDataString($Asunto), [Uri]::EscapeDataString($Cuerpo)
    try { Start-Process $url -ErrorAction Stop; return $true } catch { return $false }
}

# Plan B: Gmail en el navegador, con el destinatario y el asunto ya puestos
function Open-GmailReporte { param([string]$Asunto, [string]$Cuerpo)
    $url = 'https://mail.google.com/mail/?view=cm&fs=1&to={0}&su={1}&body={2}' -f [Uri]::EscapeDataString($McKaySoporte), [Uri]::EscapeDataString($Asunto), [Uri]::EscapeDataString($Cuerpo)
    try { Start-Process $url -ErrorAction Stop } catch {}
}

# --- Envío directo al buzón de soporte (sin pasar por el correo de la persona) -----------
# Adjuntos permitidos: imágenes y textos. Nada que se pueda ejecutar.
$RepAdjExt = @('.png', '.jpg', '.jpeg', '.txt', '.log')
$RepAdjMax = 3
$RepAdjMaxBytes = 4MB
$RepAdjMaxTotal = 8MB

# Revisa un archivo antes de sumarlo al reporte: tipo, tamaño y que el contenido sea lo que dice ser.
# Devuelve @{ Ok; Motivo; Nombre; Bytes }
function Test-AdjuntoReporte { param([string]$Ruta)
    $r = @{ Ok = $false; Motivo = ''; Nombre = ''; Bytes = 0L }
    try { $f = Get-Item -LiteralPath $Ruta -ErrorAction Stop } catch { $r.Motivo = 'No se pudo abrir el archivo.'; return $r }
    $r.Nombre = $f.Name; $r.Bytes = [long]$f.Length
    $ext = $f.Extension.ToLowerInvariant()
    if ($RepAdjExt -notcontains $ext) { $r.Motivo = 'Solo se pueden adjuntar imágenes (PNG o JPG) y archivos de texto (.txt o .log).'; return $r }
    if ($f.Length -le 0) { $r.Motivo = 'El archivo está vacío.'; return $r }
    if ($f.Length -gt $RepAdjMaxBytes) { $r.Motivo = ('Es muy grande ({0:N1} MB). El máximo es 4 MB.' -f ($f.Length / 1MB)); return $r }
    $cab = New-Object byte[] ([int][math]::Min(65536, $f.Length))
    try { $fs = [IO.File]::OpenRead($f.FullName); try { [void]$fs.Read($cab, 0, $cab.Length) } finally { $fs.Dispose() } } catch { $r.Motivo = 'No se pudo leer el archivo (¿está abierto en otro programa?).'; return $r }
    $ok = switch ($ext) {
        '.png'  { $cab.Length -gt 8 -and $cab[0] -eq 0x89 -and $cab[1] -eq 0x50 -and $cab[2] -eq 0x4E -and $cab[3] -eq 0x47 }
        '.jpg'  { $cab.Length -gt 3 -and $cab[0] -eq 0xFF -and $cab[1] -eq 0xD8 -and $cab[2] -eq 0xFF }
        '.jpeg' { $cab.Length -gt 3 -and $cab[0] -eq 0xFF -and $cab[1] -eq 0xD8 -and $cab[2] -eq 0xFF }
        default {
            # Texto: no puede ser un programa (MZ) ni tener bytes 0 (salvo los de un texto Unicode de Windows)
            $uni = $cab.Length -ge 2 -and (($cab[0] -eq 0xFF -and $cab[1] -eq 0xFE) -or ($cab[0] -eq 0xFE -and $cab[1] -eq 0xFF))
            (-not ($cab.Length -ge 2 -and $cab[0] -eq 0x4D -and $cab[1] -eq 0x5A)) -and ($uni -or ([Array]::IndexOf($cab, [byte]0) -lt 0))
        }
    }
    if (-not $ok) { $r.Motivo = 'El contenido no coincide con el tipo de archivo, así que no se adjunta.'; return $r }
    $r.Ok = $true
    $r
}

# Contenido del adjunto en base64. A los textos se les ocultan los datos personales, igual que al reporte.
function Get-AdjuntoBase64 { param([string]$Ruta)
    if ([IO.Path]::GetExtension($Ruta).ToLowerInvariant() -in '.txt', '.log') {
        $t = [IO.File]::ReadAllText($Ruta)
        return [Convert]::ToBase64String([Text.Encoding]::UTF8.GetBytes((Hide-DatosPersonales $t)))
    }
    [Convert]::ToBase64String([IO.File]::ReadAllBytes($Ruta))
}

# Lo que se manda al buzón (JSON). El correo de la persona va solo si lo escribió.
function New-EnvioReporte { param([string]$Descripcion, [string]$Correo = '', [string]$Seccion = '', [string]$Extra = '', [string[]]$Adjuntos = @())
    $adj = @(foreach ($a in @($Adjuntos | Where-Object { $_ })) { @{ nombre = [IO.Path]::GetFileName($a); datos = (Get-AdjuntoBase64 $a) } })
    $equipo = (@(Get-InfoReporte) | ForEach-Object { Hide-DatosPersonales $_ }) -join "`n"
    ConvertTo-Json -Depth 4 -Compress @{
        descripcion = (Hide-DatosPersonales "$Descripcion".Trim())
        correo      = "$Correo".Trim()
        seccion     = "$Seccion"
        version     = "$McKayVersion"
        origen      = 'app'
        equipo      = $equipo
        reporte     = (New-McKayReporte -Descripcion $Descripcion -Seccion $Seccion -Extra $Extra)
        adjuntos    = $adj
    }
}

# Lo que corre aparte (para que la ventana no se congele): manda el JSON y devuelve la respuesta del buzón
$EnviarAlBuzon = {
    param([string]$Url, [string]$Json)
    try {
        [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
        $wc = New-Object Net.WebClient
        $wc.Encoding = [Text.Encoding]::UTF8
        $wc.Headers['Content-Type'] = 'text/plain; charset=utf-8'
        $resp = $wc.UploadString($Url, 'POST', $Json)
        $r = $resp | ConvertFrom-Json
        if ($r.ok) { @{ Ok = $true; Error = '' } } else { @{ Ok = $false; Error = "$($r.error)" } }
    } catch { @{ Ok = $false; Error = "$($_.Exception.Message)" } }
}
