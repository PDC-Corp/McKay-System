#requires -version 5.1
<#
    MCKAY SYSTEM - Prueba del motor de "Recuperar archivos" con discos virtuales
    ----------------------------------------------------------------------------
    Para cada formato (NTFS, FAT32, exFAT):
      1. Crea un disco virtual, le pone archivos de prueba (fotos, planos, videos, documentos,
         uno chiquito y una carpeta entera) y guarda una copia de cada original.
      2. Los borra del todo (en NTFS, algunos pasan antes por la papelera y se vacía).
      3. Busca con el motor y revisa: que aparezcan con su nombre y su carpeta, que digan
         100 % recuperable, que los filtros funcionen y que NO deje guardar en el mismo disco.
      4. Los recupera en otra carpeta y compara byte por byte con el original.
      5. Llena el disco (pisa todo lo borrado) y revisa que ya no prometa recuperarlos.
    Devuelve la cantidad de fallas.
#>
$ErrorActionPreference = 'Stop'
$raiz = Split-Path -Parent $PSScriptRoot
. (Join-Path $PSScriptRoot 'Disco.ps1')
Add-Type -Path (Join-Path $raiz 'app\core\Recuperar.cs')
$script:fallas = 0
function Falla { param([string]$T) Write-Host "::error::$T"; $script:fallas++ }
function Bien { param([string]$T) Write-Host "      OK $T" }

# Contenido de prueba: la firma real de cada tipo + bytes al azar (siempre los mismos)
function New-Contenido { param([string]$Ext, [int]$Tamano, [int]$Semilla)
    $firmas = @{
        jpg  = [byte[]](0xFF, 0xD8, 0xFF, 0xE0, 0x00, 0x10, 0x4A, 0x46, 0x49, 0x46)
        png  = [byte[]](0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A)
        pdf  = [Text.Encoding]::ASCII.GetBytes("%PDF-1.7`n")
        dwg  = [Text.Encoding]::ASCII.GetBytes('AC1032')
        mp4  = [byte[]](0x00, 0x00, 0x00, 0x18) + [Text.Encoding]::ASCII.GetBytes('ftypmp42')
        xlsx = [byte[]](0x50, 0x4B, 0x03, 0x04)
        txt  = [Text.Encoding]::UTF8.GetBytes('Notas de la obra. ')
    }
    $b = New-Object byte[] $Tamano
    (New-Object System.Random $Semilla).NextBytes($b)
    if ($Ext -eq 'txt') { for ($i = 0; $i -lt $b.Length; $i++) { $b[$i] = [byte](97 + ($b[$i] % 26)) } }
    $f = $firmas[$Ext]
    [Array]::Copy($f, $b, [Math]::Min($f.Length, $b.Length))
    , $b
}
function Get-Hash { param([string]$Ruta) (Get-FileHash -LiteralPath $Ruta -Algorithm SHA256).Hash }

$originales = Join-Path $env:TEMP 'mckay-originales'
$salida = Join-Path $env:TEMP 'mckay-recuperados'

foreach ($fs in 'NTFS', 'FAT32', 'exFAT') {
    Write-Host "== $fs"
    $vhd = Join-Path $env:TEMP "mckay-rec-$fs.vhd"
    Remove-Item $originales, $salida -Recurse -Force -ErrorAction SilentlyContinue
    New-Item -ItemType Directory -Path $originales, $salida -Force | Out-Null
    try {
        $L = New-DiscoPrueba -Ruta $vhd -Formato $fs -TamanoMB 300 -Etiqueta 'RECUPERAR'
        # Archivos: carpeta relativa, nombre, tipo, tamaño, ¿por la papelera?
        $lista = @(
            @('Obra\Planos',          'Plano casa de campo.dwg',        'dwg',  2500000, $false),
            @('Obra\Planos',          'Corte AA (versión final).dwg',   'dwg',   800000, $true),
            @('Fotos',                'Cumpleaños de la abuela.jpg',    'jpg',  3100000, $false),
            @('Fotos',                'Captura.png',                    'png',   150000, $true),
            @('Videos',               'Video del viaje.mp4',            'mp4',  9000000, $false),
            @('Documentos',           'Presupuesto 2026.xlsx',          'xlsx',   60000, $false),
            @('Documentos',           'Contrato.pdf',                   'pdf',   420000, $true),
            @('Documentos',           'nota.txt',                       'txt',      400, $false),
            @('Documentos\Para tirar','Viejo informe.pdf',              'pdf',   250000, $false)
        )
        if ($fs -ne 'NTFS') { foreach ($x in $lista) { $x[4] = $false } }   # la papelera solo existe en discos NTFS
        $n = 0
        foreach ($x in $lista) {
            $n++
            $dir = "$($L):\$($x[0])"
            New-Item -ItemType Directory -Path $dir -Force | Out-Null
            $b = New-Contenido -Ext $x[2] -Tamano $x[3] -Semilla (1000 + $n)
            [IO.File]::WriteAllBytes((Join-Path $dir $x[1]), $b)
            [IO.File]::WriteAllBytes((Join-Path $originales $x[1]), $b)
        }
        # Un archivo que NO se borra (no tiene que aparecer)
        [IO.File]::WriteAllBytes("$($L):\Documentos\Sigue aca.pdf", (New-Contenido -Ext pdf -Tamano 90000 -Semilla 7))
        Write-VolumeCache -DriveLetter $L -ErrorAction SilentlyContinue

        # Borrar: primero los que van a la papelera (y después se vacía), después el resto directo.
        # (Al revés, Windows reusa el lugar de la tabla de los ya borrados para anotar los de la papelera:
        # eso pasa de verdad, pero la prueba necesita saber qué esperar.)
        Add-Type -AssemblyName Microsoft.VisualBasic
        foreach ($x in @($lista | Where-Object { $_[4] }) + @($lista | Where-Object { -not $_[4] })) {
            $ruta = "$($L):\$($x[0])\$($x[1])"
            if ($x[0] -eq 'Documentos\Para tirar') { continue }
            if ($x[4]) { [Microsoft.VisualBasic.FileIO.FileSystem]::DeleteFile($ruta, 'OnlyErrorDialogs', 'SendToRecycleBin') }
            else { Remove-Item -LiteralPath $ruta -Force }
        }
        Remove-Item -LiteralPath "$($L):\Documentos\Para tirar" -Recurse -Force   # una carpeta entera
        if ($fs -eq 'NTFS') {
            $enPapelera = @(Get-ChildItem "$($L):\`$Recycle.Bin" -Recurse -Force -File -ErrorAction SilentlyContinue | Where-Object Name -like '$R*').Count
            if ($enPapelera -lt 3) { Falla "$($fs): no quedaron los archivos en la papelera ($enPapelera)." } else { Bien "$enPapelera archivos en la papelera" }
            Clear-RecycleBin -DriveLetter $L -Force -ErrorAction SilentlyContinue
            $quedan = @(Get-ChildItem "$($L):\`$Recycle.Bin" -Recurse -Force -File -ErrorAction SilentlyContinue | Where-Object Name -like '$R*').Count
            if ($quedan) { Falla "$($fs): la papelera no se vació." } else { Bien 'papelera vaciada' }
        }
        Write-VolumeCache -DriveLetter $L -ErrorAction SilentlyContinue
        # Desmontar y volver a montar: así todo lo borrado queda escrito en el disco
        Dismount-DiscoPrueba -Ruta $vhd; Mount-DiscoPrueba -Ruta $vhd -Letra $L

        if ([McKay.Recupera]::Sistema($L) -ne $fs) { Falla "$($fs): no reconoce el formato ($([McKay.Recupera]::Sistema($L)))." }

        # --- Buscar todo
        $t0 = Get-Date
        $f = New-Object McKay.RecFiltro
        $res = @([McKay.Recupera]::Buscar($L, $f))
        Bien ("búsqueda: {0} encontrados en {1:N1} s" -f $res.Count, ((Get-Date) - $t0).TotalSeconds)
        foreach ($r in $res) { Write-Host ("         {0,-34} {1,-28} {2,9} {3,3}% {4,-8} {5} {6}" -f $r.Nombre, $r.Carpeta, $r.Tamano, $r.Recuperable, $r.Estado, $(if ($r.Papelera) { '[papelera]' } else { '' }), $r.Motivo) }
        if (@($res | Where-Object Nombre -eq 'Sigue aca.pdf').Count) { Falla "$($fs): mostró un archivo que no estaba borrado." }

        foreach ($x in $lista) {
            # En FAT32, los nombres cortos (8.3) pierden la primera letra al borrarse: "nota.txt" vuelve como "_ota.txt"
            $m = @($res | Where-Object { $_.Nombre -eq $x[1] -or ($fs -eq 'FAT32' -and $_.Nombre -eq ('_' + $x[1].Substring(1))) })
            if (-not $m.Count) { Falla "$($fs): no encontró '$($x[1])'."; continue }
            $r = $m[0]
            if ($r.Carpeta -ne "\$($x[0])") { Falla "$($fs): '$($x[1])' con carpeta '$($r.Carpeta)' (esperaba '\$($x[0])')." }
            if ($r.Tamano -ne $x[3]) { Falla "$($fs): '$($x[1])' con tamaño $($r.Tamano) (esperaba $($x[3]))." }
            if ($r.Recuperable -ne 100) { Falla "$($fs): '$($x[1])' dice $($r.Recuperable) % recuperable ($($r.Motivo))." }
            if ($x[2] -ne 'txt' -and $r.Estado -ne 'sano') { Falla "$($fs): '$($x[1])' con estado '$($r.Estado)' (esperaba 'sano')." }
            if ($x[4] -and -not $r.Papelera) { Falla "$($fs): '$($x[1])' venía de la papelera y no lo reconoció." }
            if ($x[4] -and $r.FechaBorrado -lt (Get-Date).AddMinutes(-30)) { Falla "$($fs): '$($x[1])' sin fecha de borrado de la papelera." }
            # Recuperar en otra carpeta (otro disco) y comparar con el original
            try {
                $otra = [McKay.Recupera]::Volver($L, $r.Clave)
                $otra.Nombre = $r.Nombre
                $dest = Join-Path $salida $x[1]
                $estado = [McKay.Recupera]::Copiar($otra, $dest)
                if ((Get-Hash $dest) -ne (Get-Hash (Join-Path $originales $x[1]))) { Falla "$($fs): '$($x[1])' recuperado NO es idéntico al original." }
                elseif ($x[2] -ne 'txt' -and $estado -ne 'sano') { Falla "$($fs): '$($x[1])' recuperado con estado '$estado'." }
                else { Bien "$($x[1]) recuperado idéntico" }
            } catch { Falla "$($fs): no se pudo recuperar '$($x[1])': $($_.Exception.Message)" }
        }

        # --- Filtros
        $f = New-Object McKay.RecFiltro; $f.Extensiones = [string[]]@('dwg')
        $s = @([McKay.Recupera]::Buscar($L, $f))
        if ($s.Count -ne 2 -or @($s | Where-Object { $_.Extension -ne 'dwg' }).Count) { Falla "$($fs): el filtro por tipo (dwg) devolvió $($s.Count)." } else { Bien 'filtro por tipo' }
        $f = New-Object McKay.RecFiltro; $f.Carpetas = [string[]]@('\Fotos')
        $s = @([McKay.Recupera]::Buscar($L, $f))
        if ($s.Count -ne 2) { Falla "$($fs): el filtro por carpeta (\Fotos) devolvió $($s.Count)." } else { Bien 'filtro por carpeta' }
        $f = New-Object McKay.RecFiltro; $f.Desde = (Get-Date).AddDays(1)
        $s = @([McKay.Recupera]::Buscar($L, $f))
        if ($s.Count) { Falla "$($fs): el filtro por fecha (mañana) devolvió $($s.Count)." } else { Bien 'filtro por fecha' }

        # --- No deja guardar en el mismo disco
        $r = @($res | Where-Object Nombre -eq 'Contrato.pdf')[0]
        try { [void][McKay.Recupera]::Copiar($r, "$($L):\Contrato recuperado.pdf"); Falla "$($fs): dejó guardar en el mismo disco." }
        catch { Bien 'no deja guardar en el mismo disco' }

        # --- Pisar todo lo borrado: llenar el disco y volver a buscar
        $libre = (Get-Volume -DriveLetter $L).SizeRemaining
        $relleno = New-Object byte[] (1MB)
        (New-Object System.Random 99).NextBytes($relleno)
        $st = [IO.File]::Create("$($L):\relleno.bin")
        try { for ($i = 0; $i -lt [Math]::Floor($libre / 1MB); $i++) { $st.Write($relleno, 0, $relleno.Length) } } catch {} finally { $st.Dispose() }
        Write-VolumeCache -DriveLetter $L -ErrorAction SilentlyContinue
        Dismount-DiscoPrueba -Ruta $vhd; Mount-DiscoPrueba -Ruta $vhd -Letra $L
        $res2 = @([McKay.Recupera]::Buscar($L, (New-Object McKay.RecFiltro)))
        # Nunca tiene que prometer algo falso: lo que dice "100 %" tiene que salir idéntico al original
        $pisados = @($res2 | Where-Object { $_.Recuperable -lt 100 }).Count
        foreach ($r in $res2) {
            Write-Host ("         {0,-34} {1,3}% {2,-8} {3}" -f $r.Nombre, $r.Recuperable, $r.Estado, $r.Motivo)
            if ($r.Recuperable -lt 100) { continue }
            $orig = Join-Path $originales $(if ($fs -eq 'FAT32' -and $r.Nombre -like '_*' -and -not (Test-Path (Join-Path $originales $r.Nombre))) { @(Get-ChildItem $originales | Where-Object { $_.Name.Substring(1) -eq $r.Nombre.Substring(1) })[0].Name } else { $r.Nombre })
            $dest = Join-Path $salida ("pisado-" + $r.Nombre)
            try { [void][McKay.Recupera]::Copiar($r, $dest) } catch { Falla "$($fs): no se pudo copiar '$($r.Nombre)' después de pisar: $($_.Exception.Message)"; continue }
            if ((Get-Hash $dest) -ne (Get-Hash $orig)) { Falla "$($fs): después de pisar el disco, prometió '$($r.Nombre)' entero y salió distinto." }
        }
        if (-not $pisados) { Falla "$($fs): después de llenar el disco, ningún archivo figura como pisado (el mapa de lugares ocupados no se está leyendo)." }
        else { Bien "después de pisar: $pisados marcados como pisados; lo que promete entero sale idéntico" }
    }
    catch { Falla "$($fs): $($_.Exception.Message) $($_.InvocationInfo.PositionMessage)" }
    finally { Remove-DiscoPrueba -Ruta $vhd }
}
# ===================== FAT32 en un pendrive grande =====================
# Windows, al borrar en FAT32, pone en cero la parte alta del primer lugar del archivo. En un disco chico no se nota;
# acá el archivo queda más allá del lugar 65.536 (como en cualquier pendrive de varios GB).
Write-Host '== FAT32 con los archivos lejos del principio (pendrive grande)'
$vhd = Join-Path $env:TEMP 'mckay-rec-fat-lejos.vhd'
try {
    $L = New-DiscoPrueba -Ruta $vhd -Formato FAT32 -TamanoMB 420 -Etiqueta 'LEJOS'
    $st = [IO.File]::Create("$($L):\relleno.bin"); $buf = New-Object byte[] (1MB)
    try { for ($i = 0; $i -lt 300; $i++) { $st.Write($buf, 0, $buf.Length) } } finally { $st.Dispose() }
    $lejos = @{ 'Foto lejos.jpg' = (New-Contenido -Ext jpg -Tamano 2100000 -Semilla 41); 'Apunte lejos.pdf' = (New-Contenido -Ext pdf -Tamano 480000 -Semilla 42) }
    foreach ($k in $lejos.Keys) { [IO.File]::WriteAllBytes("$($L):\$k", $lejos[$k]) }
    Write-VolumeCache -DriveLetter $L -ErrorAction SilentlyContinue
    foreach ($k in $lejos.Keys) { Remove-Item -LiteralPath "$($L):\$k" -Force }
    Dismount-DiscoPrueba -Ruta $vhd; Mount-DiscoPrueba -Ruta $vhd -Letra $L
    $res = @([McKay.Recupera]::Buscar($L, (New-Object McKay.RecFiltro)))
    foreach ($k in $lejos.Keys) {
        $r = @($res | Where-Object { $_.Nombre -eq $k })[0]
        if (-not $r) { Falla "FAT32 lejos: no encontró '$k'."; continue }
        Write-Host ("         {0} · {1} · {2}% · {3} · carpeta '{4}'" -f $r.Nombre, $r.Clave, $r.Recuperable, $r.Estado, $r.Carpeta)
        if ([long](($r.Clave -split ':')[1]) -le 65535) { Write-Host "::warning::FAT32 lejos: '$k' quedó antes del lugar 65.536; la prueba no cubre el caso." }
        if ($r.Carpeta -ne '\') { Falla "FAT32 lejos: '$k' en la raíz debería decir carpeta '\' (dice '$($r.Carpeta)')." }
        if ($r.Recuperable -ne 100 -or $r.Estado -ne 'sano') { Falla "FAT32 lejos: '$k' dice $($r.Recuperable) % ($($r.Estado)): $($r.Motivo)"; continue }
        $dest = Join-Path $salida "lejos-$k"
        [void][McKay.Recupera]::Copiar($r, $dest)
        if ([Convert]::ToBase64String([IO.File]::ReadAllBytes($dest)) -ne [Convert]::ToBase64String($lejos[$k])) { Falla "FAT32 lejos: '$k' recuperado no es idéntico." } else { Bien "$k (lejos del principio) recuperado idéntico" }
    }
}
catch { Falla "FAT32 lejos: $($_.Exception.Message) | $("$($_.ScriptStackTrace)" -replace "`r?`n", ' <- ')" }
finally { Remove-DiscoPrueba -Ruta $vhd }

# ===================== Búsqueda a fondo (por contenido), con el disco FORMATEADO =====================
# Archivos reales (fotos, PDF, Word, video, audio, plano), formateo rápido del disco (se pierden todos los nombres)
# y la búsqueda a fondo los tiene que encontrar idénticos al original.
Add-Type -AssemblyName System.Drawing
Add-Type -AssemblyName System.IO.Compression
Add-Type -AssemblyName System.IO.Compression.FileSystem
function New-Reales {
    $r = [ordered]@{}
    $rnd = New-Object System.Random 77
    $bmp = New-Object System.Drawing.Bitmap 320, 240
    for ($x = 0; $x -lt 320; $x += 2) { for ($y = 0; $y -lt 240; $y += 2) { $bmp.SetPixel($x, $y, [System.Drawing.Color]::FromArgb($rnd.Next(256), ($x * 3) % 256, ($y * 5) % 256)) } }
    foreach ($fmt in @(@('jpg', [System.Drawing.Imaging.ImageFormat]::Jpeg), @('png', [System.Drawing.Imaging.ImageFormat]::Png), @('gif', [System.Drawing.Imaging.ImageFormat]::Gif), @('bmp', [System.Drawing.Imaging.ImageFormat]::Bmp))) {
        $ms = New-Object IO.MemoryStream; $bmp.Save($ms, $fmt[1]); $r[$fmt[0]] = $ms.ToArray(); $ms.Dispose()
    }
    $bmp.Dispose()
    $relleno = New-Object byte[] 40000; $rnd.NextBytes($relleno)
    $txt = [Text.Encoding]::ASCII.GetString($relleno) -replace '%%EOF', 'xxxxx' -replace '%PDF', 'xxxx'
    $r['pdf'] = [Text.Encoding]::ASCII.GetBytes("%PDF-1.4`n1 0 obj<<>>endobj`n") + [Text.Encoding]::ASCII.GetBytes($txt) + [Text.Encoding]::ASCII.GetBytes("`ntrailer<<>>`n%%EOF`n")
    $ms = New-Object IO.MemoryStream
    $z = New-Object IO.Compression.ZipArchive($ms, [IO.Compression.ZipArchiveMode]::Create, $true)
    foreach ($e in @(@('[Content_Types].xml', '<Types/>'), @('word/document.xml', ('<w:document>' + ('hola ' * 4000) + '</w:document>')))) { $w = New-Object IO.StreamWriter($z.CreateEntry($e[0]).Open()); $w.Write($e[1]); $w.Dispose() }
    $s = $z.CreateEntry('word/media/x.bin', [IO.Compression.CompressionLevel]::NoCompression).Open(); $s.Write($relleno, 0, $relleno.Length); $s.Dispose()
    $z.Dispose(); $r['docx'] = $ms.ToArray(); $ms.Dispose()
    $be = { param([long]$v) [byte[]]@((($v -shr 24) -band 255), (($v -shr 16) -band 255), (($v -shr 8) -band 255), ($v -band 255)) }
    $mdat = New-Object byte[] 300000; $rnd.NextBytes($mdat); $moov = New-Object byte[] 120; $rnd.NextBytes($moov)
    $r['mp4'] = (& $be 24) + [Text.Encoding]::ASCII.GetBytes('ftypmp42') + [byte[]](0, 0, 0, 0) + [Text.Encoding]::ASCII.GetBytes('mp42isom') + (& $be (8 + $mdat.Length)) + [Text.Encoding]::ASCII.GetBytes('mdat') + $mdat + (& $be (8 + $moov.Length)) + [Text.Encoding]::ASCII.GetBytes('moov') + $moov
    $audio = New-Object byte[] 60000; $rnd.NextBytes($audio)
    $le = { param([long]$v, [int]$n) [byte[]](0..($n - 1) | ForEach-Object { ($v -shr (8 * $_)) -band 255 }) }
    $r['wav'] = [Text.Encoding]::ASCII.GetBytes('RIFF') + (& $le (36 + $audio.Length) 4) + [Text.Encoding]::ASCII.GetBytes('WAVEfmt ') + (& $le 16 4) + (& $le 1 2) + (& $le 1 2) + (& $le 8000 4) + (& $le 16000 4) + (& $le 2 2) + (& $le 16 2) + [Text.Encoding]::ASCII.GetBytes('data') + (& $le $audio.Length 4) + $audio
    $plano = New-Object byte[] 150000; $rnd.NextBytes($plano); $plano[$plano.Length - 1] = 7
    $r['dwg'] = [Text.Encoding]::ASCII.GetBytes('AC1032') + $plano
    $r
}
$reales = New-Reales
Write-Host ("   Archivos reales de prueba: " + (($reales.Keys | ForEach-Object { "$_ $($reales[$_].Length)" }) -join ', '))
foreach ($fs in 'FAT32', 'exFAT', 'NTFS') {
    Write-Host "== Búsqueda a fondo con el disco formateado ($fs)"
    $vhd = Join-Path $env:TEMP "mckay-tallar-$fs.vhd"
    try {
        $L = New-DiscoPrueba -Ruta $vhd -Formato $fs -TamanoMB 300 -Etiqueta 'FONDO'
        New-Item -ItemType Directory "$($L):\Fotos y cosas" -Force | Out-Null
        foreach ($k in $reales.Keys) { [IO.File]::WriteAllBytes("$($L):\Fotos y cosas\archivo.$k", $reales[$k]) }
        Write-VolumeCache -DriveLetter $L -ErrorAction SilentlyContinue
        Format-Volume -DriveLetter $L -FileSystem $fs -NewFileSystemLabel 'FORMATEADO' -Force -Confirm:$false | Out-Null
        Dismount-DiscoPrueba -Ruta $vhd; Mount-DiscoPrueba -Ruta $vhd -Letra $L
        if (Test-Path "$($L):\Fotos y cosas") { Falla "$($fs) a fondo: el formateo no borró la carpeta." }
        $t0 = Get-Date
        $tall = @([McKay.Recupera]::Tallar($L, (New-Object McKay.RecFiltro), [long[]]@()))
        Bien ("búsqueda a fondo: {0} encontrados en {1:N1} s" -f $tall.Count, ((Get-Date) - $t0).TotalSeconds)
        foreach ($k in $reales.Keys) {
            $m = @($tall | Where-Object { $_.Extension -eq $k -and $_.Tamano -eq $reales[$k].Length })
            if (-not $m.Count) { $otros = @($tall | Where-Object { $_.Extension -eq $k } | ForEach-Object { $_.Tamano }) -join ','; $msg = "$($fs) a fondo: no encontró el .$k (de $($reales[$k].Length) bytes; encontró: $otros)."; if ($fs -eq 'NTFS') { Write-Host "::warning::$msg (en NTFS el formateo escribe su tabla nueva y puede pisar algo)" } else { Falla $msg }; continue }
            $dest = Join-Path $salida "fondo-$fs.$k"
            Remove-Item $dest -Force -ErrorAction SilentlyContinue
            [void][McKay.Recupera]::Copiar($m[0], $dest)
            if ([Convert]::ToBase64String([IO.File]::ReadAllBytes($dest)) -ne [Convert]::ToBase64String($reales[$k])) { Falla "$($fs) a fondo: el .$k recuperado no es idéntico." } else { Bien ".$k encontrado por su contenido, idéntico" }
        }
        $f2 = New-Object McKay.RecFiltro; $f2.Extensiones = [string[]]@('jpg', 'png')
        $s2 = @([McKay.Recupera]::Tallar($L, $f2, [long[]]@()))
        if (@($s2 | Where-Object { $_.Extension -notin 'jpg', 'png' }).Count) { Falla "$($fs) a fondo: el filtro por tipo dejó pasar otros tipos." } else { Bien 'filtro por tipo en la búsqueda a fondo' }
    }
    catch { Falla "$($fs) a fondo: $($_.Exception.Message) | $("$($_.ScriptStackTrace)" -replace "`r?`n", ' <- ')" }
    finally { Remove-DiscoPrueba -Ruta $vhd }
}

# ===================== El módulo completo (lo que usa la ventana) =====================
Write-Host '== Módulo Recuperar archivos'
$mod = Join-Path $raiz 'app\modules\Recuperar.ps1'
$vhd = Join-Path $env:TEMP 'mckay-rec-modulo.vhd'
$destino = Join-Path $env:TEMP 'mckay-destino'
$escritorio = [Environment]::GetFolderPath('Desktop'); if (-not $escritorio) { $escritorio = Join-Path $env:USERPROFILE 'Desktop' }
New-Item -ItemType Directory -Path $escritorio -Force | Out-Null
$bak = Join-Path $escritorio 'Prueba McKay.bak'
function Nuevo-Sync { [hashtable]::Synchronized(@{ Log = (New-Object 'System.Collections.Concurrent.ConcurrentQueue[string]'); Paso = 0; Total = 1; Estado = ''; Items = $null; Resumen = $null; Error = $null; Cancelado = $false; Fase = '' }) }
try {
    Remove-Item $destino -Recurse -Force -ErrorAction SilentlyContinue; New-Item -ItemType Directory $destino -Force | Out-Null
    $L = New-DiscoPrueba -Ruta $vhd -Formato NTFS -TamanoMB 1024 -Etiqueta 'MODULO'
    $orig = @{}
    # Primero el archivo que va a quedar en la copia de Windows; los otros se crean después de la copia
    foreach ($x in @(, @('Copias', 'Solo en copia.png', 'png', 200000))) {
        New-Item -ItemType Directory -Path "$($L):\$($x[0])" -Force | Out-Null
        $b = New-Contenido -Ext $x[2] -Tamano $x[3] -Semilla ($x[3] % 997)
        [IO.File]::WriteAllBytes("$($L):\$($x[0])\$($x[1])", $b); $orig[$x[1]] = $b
    }
    [IO.File]::WriteAllBytes($bak, (New-Contenido -Ext dwg -Tamano 70000 -Semilla 3))
    Write-VolumeCache -DriveLetter $L -ErrorAction SilentlyContinue
    # Copia de Windows del disco (como un punto de restauración) y después se borra el archivo
    $hayCopia = $false
    try { $rc = (Get-WmiObject -List Win32_ShadowCopy).Create("$($L):\", 'ClientAccessible'); $hayCopia = ($rc.ReturnValue -eq 0) } catch {}
    if (-not $hayCopia) { Write-Host "::warning::No se pudo crear una copia de Windows en el disco de prueba: se salta esa parte." }
    foreach ($x in @(@('Fotos', 'Borrada.jpg', 'jpg', 500000), @('Papelera', 'En la papelera.pdf', 'pdf', 300000))) {
        New-Item -ItemType Directory -Path "$($L):\$($x[0])" -Force | Out-Null
        $b = New-Contenido -Ext $x[2] -Tamano $x[3] -Semilla ($x[3] % 997)
        [IO.File]::WriteAllBytes("$($L):\$($x[0])\$($x[1])", $b); $orig[$x[1]] = $b
    }
    Write-VolumeCache -DriveLetter $L -ErrorAction SilentlyContinue
    # Primero a la papelera y después lo demás (si no, Windows reusa el lugar en la tabla de lo recién borrado)
    Add-Type -AssemblyName Microsoft.VisualBasic
    [Microsoft.VisualBasic.FileIO.FileSystem]::DeleteFile("$($L):\Papelera\En la papelera.pdf", 'OnlyErrorDialogs', 'SendToRecycleBin')
    Remove-Item -LiteralPath "$($L):\Copias\Solo en copia.png" -Force
    Remove-Item -LiteralPath "$($L):\Fotos\Borrada.jpg" -Force
    Write-VolumeCache -DriveLetter $L -ErrorAction SilentlyContinue
    Start-Sleep -Seconds 2

    # 1. Las preguntas
    $s = Nuevo-Sync; & $mod -Modo Analizar -Ids @() -Sync $s
    $ids = @($s.Items | ForEach-Object { $_.Id })
    if ($s.Fase -ne 'Elegir' -or $ids -notcontains 'tipo:todo' -or $ids -notcontains 'cuando:nose' -or $ids -notcontains 'donde:nose' -or $ids -notcontains "disco:$L") { Falla "Módulo: las preguntas no salieron bien ($($ids -join ', '))." } else { Bien "preguntas: $($ids.Count) opciones" }

    # 2. Buscar
    # Con los datos de la persona como los manda la ventana (rutas con ":" adentro)
    $ctx = @("ctx:sid:$([Security.Principal.WindowsIdentity]::GetCurrent().User.Value)", "ctx:temp:$env:TEMP", "ctx:appdata:$env:APPDATA", "ctx:local:$env:LOCALAPPDATA", "ctx:carpeta:escritorio:$escritorio")
    $s = Nuevo-Sync; & $mod -Modo Analizar -Ids (@('tipo:todo', 'cuando:nose', 'donde:nose', "disco:$L") + $ctx) -Sync $s
    $lst = @($s.Items)
    foreach ($i in $lst) { Write-Host ("         [{0}] {1} · {2} · {3}" -f $i.Grupo, $i.Titulo, $i.Tamano, ($i.Id -split '\|')[0]) }
    $q = { param($Tit, $Pref) @($lst | Where-Object { $_.Titulo -eq $Tit -and $_.Id -like "$Pref*" })[0] }
    $iRec = & $q 'Borrada.jpg' 'rec|'
    $iPap = & $q 'En la papelera.pdf' 'papelera|'
    $iCop = & $q 'Prueba McKay.bak' 'copia|'
    $iVer = & $q 'Solo en copia.png' 'version|'
    if (-not $iRec) { Falla 'Módulo: no listó el archivo borrado del disco.' } elseif ($iRec.Grupo -ne 'Borrados que se pueden recuperar') { Falla "Módulo: el borrado quedó en '$($iRec.Grupo)'." } else { Bien 'borrado del disco' }
    if (-not $iPap) { Falla 'Módulo: no listó lo que sigue en la papelera.' } else { Bien 'papelera' }
    if (-not $iCop) { Falla 'Módulo: no listó la copia .bak de AutoCAD.' } else { Bien 'copia de AutoCAD' }
    if ($hayCopia) { if (-not $iVer) { Falla 'Módulo: no listó el archivo que está en la copia de Windows.' } else { Bien 'copia de Windows' }
        if (@($lst | Where-Object { $_.Titulo -eq 'Solo en copia.png' }).Count -gt 1) { Falla 'Módulo: el archivo de la copia de Windows aparece repetido.' } }
    if ($s.Fase -ne 'Resultados') { Falla "Módulo: la fase de resultados vino como '$($s.Fase)'." }
    $f2 = Nuevo-Sync; & $mod -Modo Analizar -Ids @('tipo:planos', 'cuando:nose', 'donde:nose', "disco:$L") -Sync $f2
    if (@($f2.Items | Where-Object { $_.Titulo -in 'Borrada.jpg', 'En la papelera.pdf' }).Count) { Falla 'Módulo: el filtro por tipo (planos) dejó pasar fotos o PDF.' } else { Bien 'filtro por tipo en el módulo' }

    # 3. Recuperar en otra carpeta
    $sel = @(@($iRec, $iPap, $iCop, $iVer) | Where-Object { $_ } | ForEach-Object { $_.Id })
    $s = Nuevo-Sync; & $mod -Modo Ejecutar -Ids ($sel + "destino:$destino") -Sync $s
    $carp = @(Get-ChildItem $destino -Directory)[0]
    if (-not $carp) { Falla 'Módulo: no creó la carpeta de recuperados.' }
    else {
        $hechos = @(Get-ChildItem $carp.FullName -File | ForEach-Object { $_.Name })
        Write-Host "         Recuperados: $($hechos -join ', ') · $($s.Resumen.Titulo)"
        foreach ($n in 'Borrada.jpg', 'En la papelera.pdf') { if ($hechos -notcontains $n) { Falla "Módulo: falta '$n' en lo recuperado." } elseif ([Convert]::ToBase64String([IO.File]::ReadAllBytes((Join-Path $carp.FullName $n))) -ne [Convert]::ToBase64String($orig[$n])) { Falla "Módulo: '$n' recuperado no es idéntico." } else { Bien "$n recuperado idéntico" } }
        if ($hechos -notcontains 'Prueba McKay.dwg') { Falla 'Módulo: la copia .bak no se guardó como .dwg.' } else { Bien 'la copia .bak quedó como .dwg' }
        if ($hayCopia) { if ($hechos -notcontains 'Solo en copia.png') { Falla 'Módulo: falta lo de la copia de Windows.' } elseif ([Convert]::ToBase64String([IO.File]::ReadAllBytes((Join-Path $carp.FullName 'Solo en copia.png'))) -ne [Convert]::ToBase64String($orig['Solo en copia.png'])) { Falla 'Módulo: lo de la copia de Windows no es idéntico.' } else { Bien 'copia de Windows recuperada idéntica' } }
        if (@($s.Resumen.Avisos).Count) { Falla "Módulo: avisos al recuperar: $(@($s.Resumen.Avisos) -join ' | ')" }
        if (@($s.Resumen.Hechos).Count -ne $sel.Count) { Falla "Módulo: dice que recuperó $(@($s.Resumen.Hechos).Count) de $($sel.Count) (la lista no podría anotarlos)." } else { Bien 'avisa qué recuperó, para anotarlo en la lista' }
    }
    # 3a. Seguir recuperando con la misma búsqueda (sin analizar de nuevo): el disco no cambió, tiene que salir igual
    if ($iRec) {
        $s3 = Nuevo-Sync; & $mod -Modo Ejecutar -Ids @($iRec.Id, "destino:$destino") -Sync $s3
        if ($s3.Error -or @($s3.Resumen.Hechos).Count -ne 1 -or @($s3.Resumen.Avisos).Count) { Falla "Módulo: no se pudo recuperar por segunda vez con la misma búsqueda ($($s3.Error) $(@($s3.Resumen.Avisos) -join ' | '))" } else { Bien 'se puede volver a recuperar con la misma búsqueda' }
    }
    # 3b. Historial de archivos de Windows (copia en un disco externo)
    $u = $env:USERNAME
    $dHis = "$($L):\FileHistory\$u\MIPC\Data\$($escritorio.Substring(0, 1))$($escritorio.Substring(2))"
    New-Item -ItemType Directory $dHis -Force | Out-Null
    $bHis = New-Contenido -Ext dwg -Tamano 90000 -Semilla 9
    [IO.File]::WriteAllBytes((Join-Path $dHis 'Plano viejo (2026_12_10 14_00_00 UTC).dwg'), $bHis)
    [IO.File]::WriteAllBytes((Join-Path $dHis 'Plano viejo (2026_12_01 10_00_00 UTC).dwg'), (New-Contenido -Ext dwg -Tamano 80000 -Semilla 8))
    $s = Nuevo-Sync; & $mod -Modo Analizar -Ids (@('tipo:planos', 'cuando:nose', 'donde:escritorio', "disco:$L", "ctx:usuario:$u") + $ctx) -Sync $s
    $iHis = @($s.Items | Where-Object { $_.Id -like 'historial|*' })
    if ($iHis.Count -ne 1 -or $iHis[0].Titulo -ne 'Plano viejo.dwg') { Falla "Módulo: el Historial de archivos dio $($iHis.Count) ($(@($iHis | ForEach-Object { $_.Titulo }) -join ', '))." }
    else {
        $s = Nuevo-Sync; & $mod -Modo Ejecutar -Ids @($iHis[0].Id, "destino:$destino") -Sync $s
        $hecho = @(Get-ChildItem $destino -Recurse -File -Filter 'Plano viejo.dwg' | Sort-Object LastWriteTime -Descending)[0]
        if (-not $hecho -or [Convert]::ToBase64String([IO.File]::ReadAllBytes($hecho.FullName)) -ne [Convert]::ToBase64String($bHis)) { Falla 'Módulo: el Historial de archivos no recuperó la versión más nueva con su nombre original.' } else { Bien 'Historial de archivos: la versión más nueva, con su nombre original' }
    }

    # 3c. Lo que abrió hace poco (Windows y AutoCAD), copias que siguen en la PC, carpeta de guardado de AutoCAD y la nube
    New-Item -ItemType Directory "$($L):\Obra TP" -Force | Out-Null
    [IO.File]::WriteAllBytes("$($L):\Obra TP\Plano borrado.dwg", (New-Contenido -Ext dwg -Tamano 50000 -Semilla 21))
    $dirRec = Join-Path $env:APPDATA 'Microsoft\Windows\Recent'; New-Item -ItemType Directory $dirRec -Force | Out-Null
    $lnkPrueba = Join-Path $dirRec 'Plano borrado McKay.lnk'
    $sc = (New-Object -ComObject WScript.Shell).CreateShortcut($lnkPrueba); $sc.TargetPath = "$($L):\Obra TP\Plano borrado.dwg"; $sc.Save()
    Remove-Item -LiteralPath "$($L):\Obra TP\Plano borrado.dwg" -Force
    $acad = 'HKCU:\Software\Autodesk\AutoCAD\R99.0\ACAD-9999:409'
    $dirSv = Join-Path $env:TEMP 'McKay guardado AutoCAD'; New-Item -ItemType Directory $dirSv -Force | Out-Null
    [IO.File]::WriteAllBytes((Join-Path $dirSv 'Plano_1_1_1234.sv$'), (New-Contenido -Ext dwg -Tamano 40000 -Semilla 22))
    New-Item -Path "$acad\Recent File List" -Force | Out-Null
    New-ItemProperty -Path "$acad\Recent File List" -Name 'File1' -Value "$($L):\Obra TP\Corte AutoCAD.dwg" -Force | Out-Null
    New-Item -Path "$acad\Profiles\<<Unnamed Profile>>\General" -Force | Out-Null
    New-ItemProperty -Path "$acad\Profiles\<<Unnamed Profile>>\General" -Name 'SavefilePath' -Value $dirSv -Force | Out-Null
    $dirViva = Join-Path $env:USERPROFILE 'McKay prueba copias'; New-Item -ItemType Directory $dirViva -Force | Out-Null
    [IO.File]::WriteAllBytes((Join-Path $dirViva 'Plano vivo.dwg'), (New-Contenido -Ext dwg -Tamano 30000 -Semilla 23))
    $dirDropbox = Join-Path $env:APPDATA 'Dropbox'; $habiaDropbox = Test-Path -LiteralPath $dirDropbox
    New-Item -ItemType Directory $dirDropbox -Force | Out-Null
    try {
        $reloj = [Diagnostics.Stopwatch]::StartNew()
        $s = Nuevo-Sync; & $mod -Modo Analizar -Ids (@('tipo:planos', 'cuando:nose', 'donde:nose', "disco:$L") + $ctx) -Sync $s
        Write-Host "         Búsqueda con planos: $($reloj.Elapsed.TotalSeconds.ToString('0.0')) s"
        $lst3 = @($s.Items)
        foreach ($i in @($lst3 | Where-Object { $_.Id -like 'info:reciente*' -or $_.Id -like 'nube:*' -or $_.Grupo -eq 'Copias que siguen en tu PC' -or $_.Titulo -like '*.sv$' })) { Write-Host ("         [{0}] {1} · {2}" -f $i.Grupo, $i.Titulo, $i.Detalle) }
        if (-not @($lst3 | Where-Object { $_.Id -eq "info:reciente|$($L):\Obra TP\Plano borrado.dwg" }).Count) { Falla 'Módulo: no mostró el plano abierto hace poco (lista de Windows) que ya no está.' } else { Bien 'lo que abrió hace poco (Windows)' }
        if (-not @($lst3 | Where-Object { $_.Id -eq "info:reciente|$($L):\Obra TP\Corte AutoCAD.dwg" }).Count) { Falla 'Módulo: no mostró el plano de la lista de recientes de AutoCAD.' } else { Bien 'lo que abrió hace poco (AutoCAD)' }
        $iViva = @($lst3 | Where-Object { $_.Id -eq "copia|$(Join-Path $dirViva 'Plano vivo.dwg')|" })[0]
        if (-not $iViva) { Falla 'Módulo: no encontró la copia que sigue en la PC.' } elseif ($iViva.Grupo -ne 'Copias que siguen en tu PC') { Falla "Módulo: la copia que sigue quedó en '$($iViva.Grupo)'." } else { Bien 'copias que siguen en la PC' }
        if (-not @($lst3 | Where-Object { $_.Titulo -eq 'Plano_1_1_1234.sv$' -and $_.Id -like 'copia|*' }).Count) { Falla 'Módulo: no buscó en la carpeta de guardado que eligió AutoCAD.' } else { Bien 'carpeta de guardado de AutoCAD' }
        $iNube = @($lst3 | Where-Object { $_.Id -eq 'nube:Dropbox' })[0]
        if (-not $iNube -or $iNube.Url -ne 'https://www.dropbox.com/deleted_files') { Falla 'Módulo: no ofreció la papelera de Dropbox.' } else { Bien 'papelera de la nube' }
        $s2 = Nuevo-Sync; & $mod -Modo Analizar -Ids (@('tipo:fotos', 'cuando:nose', 'donde:nose', "disco:$L") + $ctx) -Sync $s2
        if (@($s2.Items | Where-Object { $_.Grupo -eq 'Copias que siguen en tu PC' -or $_.Id -like 'info:reciente*' }).Count) { Falla 'Módulo: con fotos no tendría que listar copias de planos ni planos recientes.' } else { Bien 'lo nuevo respeta el tipo elegido' }
        if ($iViva) {
            $s = Nuevo-Sync; & $mod -Modo Ejecutar -Ids @($iViva.Id, "destino:$destino") -Sync $s
            $hecho = @(Get-ChildItem $destino -Recurse -File -Filter 'Plano vivo.dwg')[0]
            if (-not $hecho) { Falla 'Módulo: no copió la copia que sigue en la PC.' } else { Bien 'recupera la copia que sigue en la PC' }
        }
    }
    finally {
        Remove-Item -LiteralPath $lnkPrueba -Force -ErrorAction SilentlyContinue
        Remove-Item -LiteralPath 'HKCU:\Software\Autodesk\AutoCAD\R99.0' -Recurse -Force -ErrorAction SilentlyContinue
        Remove-Item -LiteralPath $dirSv, $dirViva -Recurse -Force -ErrorAction SilentlyContinue
        if (-not $habiaDropbox) { Remove-Item -LiteralPath $dirDropbox -Recurse -Force -ErrorAction SilentlyContinue }
    }

    # 4. Nunca en el mismo disco
    $s = Nuevo-Sync; & $mod -Modo Ejecutar -Ids @($iRec.Id, "destino:$($L):\") -Sync $s
    if (-not @($s.Resumen.Avisos | Where-Object { $_ -match 'mismo disco' }).Count) { Falla 'Módulo: dejó guardar en el mismo disco.' } else { Bien 'no deja guardar en el mismo disco' }
}
catch { Falla "Módulo: $($_.Exception.Message) | $("$($_.ScriptStackTrace)" -replace "`r?`n", ' <- ')" }
finally {
    Remove-Item -LiteralPath $bak -Force -ErrorAction SilentlyContinue
    try { Get-WmiObject Win32_ShadowCopy | Where-Object { $_.VolumeName -and (Get-WmiObject Win32_Volume | Where-Object { $_.DriveLetter -eq "$($L):" }).DeviceID -eq $_.VolumeName } | ForEach-Object { $_.Delete() } } catch {}
    Remove-DiscoPrueba -Ruta $vhd
}

# ===================== El módulo con la búsqueda a fondo (pendrive formateado) =====================
Write-Host '== Módulo: búsqueda a fondo en un pendrive formateado'
$vhd = Join-Path $env:TEMP 'mckay-modulo-fondo.vhd'
try {
    $L = New-DiscoPrueba -Ruta $vhd -Formato FAT32 -TamanoMB 200 -Etiqueta 'PENDRIVE'
    foreach ($k in 'jpg', 'pdf', 'docx') { [IO.File]::WriteAllBytes("$($L):\archivo.$k", $reales[$k]) }
    Format-Volume -DriveLetter $L -FileSystem FAT32 -Force -Confirm:$false | Out-Null
    Dismount-DiscoPrueba -Ruta $vhd; Mount-DiscoPrueba -Ruta $vhd -Letra $L
    $s = Nuevo-Sync; & $mod -Modo Analizar -Ids @('tipo:todo', 'cuando:nose', 'donde:nose', "disco:$L", 'opc:profundo') -Sync $s
    $fondo = @($s.Items | Where-Object { $_.Grupo -eq 'Encontrados por su contenido (sin el nombre original)' })
    Write-Host "         $(@($fondo | ForEach-Object { $_.Titulo }) -join ' · ')"
    if ($fondo.Count -lt 3) { Falla "Módulo a fondo: encontró $($fondo.Count) (esperaba 3)." }
    else {
        Remove-Item $destino -Recurse -Force -ErrorAction SilentlyContinue; New-Item -ItemType Directory $destino -Force | Out-Null
        $s = Nuevo-Sync; & $mod -Modo Ejecutar -Ids (@($fondo | ForEach-Object { $_.Id }) + "destino:$destino") -Sync $s
        foreach ($k in 'jpg', 'pdf', 'docx') {
            $h = @(Get-ChildItem $destino -Recurse -File -Filter "*.$k")[0]
            if (-not $h -or [Convert]::ToBase64String([IO.File]::ReadAllBytes($h.FullName)) -ne [Convert]::ToBase64String($reales[$k])) { Falla "Módulo a fondo: el .$k no salió idéntico." } else { Bien "módulo a fondo: $($h.Name) idéntico" }
        }
    }
}
catch { Falla "Módulo a fondo: $($_.Exception.Message) | $("$($_.ScriptStackTrace)" -replace "`r?`n", ' <- ')" }
finally { Remove-DiscoPrueba -Ruta $vhd }

Write-Host "Fallas: $script:fallas"
exit $script:fallas
