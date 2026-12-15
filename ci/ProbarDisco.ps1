#requires -version 5.1
# Prueba rápida: ¿se pueden crear discos virtuales y leerlos "en crudo"?
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'Disco.ps1')
$fallas = 0
foreach ($fs in 'NTFS', 'FAT32', 'exFAT') {
    $vhd = Join-Path $env:TEMP "mckay-$fs.vhd"
    try {
        $l = New-DiscoPrueba -Ruta $vhd -Formato $fs -TamanoMB 200
        $vol = Get-Volume -DriveLetter $l
        Set-Content "$($l):\hola.txt" -Value ('hola ' * 2000)
        Remove-Item "$($l):\hola.txt" -Force
        $h = [System.IO.File]::Open("\\.\$($l):", 'Open', 'Read', 'ReadWrite')
        $b = New-Object byte[] 512; $n = $h.Read($b, 0, 512); $h.Dispose()
        $oem = [Text.Encoding]::ASCII.GetString($b, 3, 8)
        Write-Host "   OK $fs en $($l): ($($vol.FileSystem), $([math]::Round($vol.Size/1MB)) MB) lectura cruda $n bytes, OEM '$oem'"
        $trim = (fsutil behavior query DisableDeleteNotify) -join ' '
        Write-Host "      $trim"
    } catch { Write-Host "::error::Disco virtual $($fs): $($_.Exception.Message)"; $fallas++ }
    finally { Remove-DiscoPrueba -Ruta $vhd }
}
exit $fallas
