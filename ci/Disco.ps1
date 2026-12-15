#requires -version 5.1
<#
    MCKAY SYSTEM - Discos virtuales de prueba para "Recuperar archivos"
    -------------------------------------------------------------------
    Crea un disco virtual (VHD) chico con Windows (diskpart), le pone una letra,
    lo formatea y devuelve la letra. Sirve para probar la recuperación sin tocar
    ningún disco real. Necesita permisos de administrador (GitHub los tiene).
#>

function New-DiscoPrueba {
    param(
        [Parameter(Mandatory)][string]$Ruta,
        [ValidateSet('NTFS', 'FAT32', 'exFAT')][string]$Formato = 'NTFS',
        [int]$TamanoMB = 200,
        [string]$Etiqueta = 'PRUEBA'
    )
    if (Test-Path $Ruta) { Remove-DiscoPrueba -Ruta $Ruta }
    $libres = @([char[]](70..90) | ForEach-Object { [string]$_ } | Where-Object { -not (Test-Path "$($_):\") })
    if (-not $libres) { throw 'No hay letras libres para el disco de prueba.' }
    $letra = $libres[-1]
    $guion = Join-Path $env:TEMP ("mckay-diskpart-" + [guid]::NewGuid().ToString('N') + '.txt')
    @(
        "create vdisk file=`"$Ruta`" maximum=$TamanoMB type=fixed"
        "select vdisk file=`"$Ruta`""
        'attach vdisk'
        'create partition primary'
        "format fs=$Formato label=$Etiqueta quick"
        "assign letter=$letra"
    ) | Set-Content -Path $guion -Encoding ASCII
    $salida = & diskpart.exe /s $guion 2>&1
    Remove-Item $guion -Force -ErrorAction SilentlyContinue
    for ($i = 0; $i -lt 20 -and -not (Test-Path "$($letra):\"); $i++) { Start-Sleep -Milliseconds 500 }
    if (-not (Test-Path "$($letra):\")) { throw "No se pudo crear el disco de prueba ($Formato): $($salida -join ' ')" }
    return $letra
}

function Dismount-DiscoPrueba {
    param([Parameter(Mandatory)][string]$Ruta)
    $guion = Join-Path $env:TEMP ("mckay-diskpart-" + [guid]::NewGuid().ToString('N') + '.txt')
    @("select vdisk file=`"$Ruta`"", 'detach vdisk') | Set-Content -Path $guion -Encoding ASCII
    $null = & diskpart.exe /s $guion 2>&1
    Remove-Item $guion -Force -ErrorAction SilentlyContinue
}

function Mount-DiscoPrueba {
    param([Parameter(Mandatory)][string]$Ruta, [Parameter(Mandatory)][string]$Letra)
    $guion = Join-Path $env:TEMP ("mckay-diskpart-" + [guid]::NewGuid().ToString('N') + '.txt')
    @("select vdisk file=`"$Ruta`"", 'attach vdisk', 'select partition 1', "assign letter=$Letra") | Set-Content -Path $guion -Encoding ASCII
    $null = & diskpart.exe /s $guion 2>&1
    Remove-Item $guion -Force -ErrorAction SilentlyContinue
    for ($i = 0; $i -lt 20 -and -not (Test-Path "$($Letra):\"); $i++) { Start-Sleep -Milliseconds 500 }
}

function Remove-DiscoPrueba {
    param([Parameter(Mandatory)][string]$Ruta)
    Dismount-DiscoPrueba -Ruta $Ruta
    Remove-Item $Ruta -Force -ErrorAction SilentlyContinue
}
