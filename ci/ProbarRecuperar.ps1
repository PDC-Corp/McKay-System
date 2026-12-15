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
Write-Host "Fallas: $script:fallas"
exit $script:fallas
