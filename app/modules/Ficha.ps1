#requires -version 5.1
<#
    MCKAY SYSTEM - Ficha técnica del equipo
    ------------------------------------
    Arma una página para imprimir o mandar, ideal para vender o comprar una PC
    usada o para cambiar partes: arriba un resumen de compatibilidad (qué RAM
    comprar, qué discos entran, zócalo, ranuras, Wi-Fi, requisitos de Windows 11)
    y después el detalle: modelo, procesador, placa madre y chipset, cada memoria
    RAM (formato, voltaje, marca, modelo, ranura), discos y particiones, ranuras
    de expansión, puertos USB, placa de video, pantalla, red, sonido, batería
    (solo en notebooks, con la evolución de su capacidad), licencia de Windows
    y el último puntaje.
    Analizar: muestra qué incluir. Ejecutar: genera la ficha y la abre.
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

$Inv = [Globalization.CultureInfo]::InvariantCulture
function HE { param($t) [System.Net.WebUtility]::HtmlEncode("$t") }

# ¿Es una notebook? (un UPS enchufado a una PC de escritorio también aparece como "batería")
function Test-Portatil {
    $cs0 = Get-CimInstance Win32_ComputerSystem
    if ([int]$cs0.PCSystemType -eq 2) { return $true }
    $ch = @((Get-CimInstance Win32_SystemEnclosure | Select-Object -First 1).ChassisTypes)
    return [bool](@($ch | Where-Object { [int]$_ -in 8, 9, 10, 11, 12, 14, 18, 21, 30, 31, 32 }).Count)
}

if ($Modo -eq 'Analizar') {
    Paso 'Preparando la ficha' 1
    $bat = @(if (Test-Portatil) { Get-CimInstance Win32_Battery })
    Add-Item -Id 'equipo' -Grupo 'Qué incluir' -Titulo 'Resumen para cambiar partes y el detalle de cada componente' -Detalle 'Siempre va. Qué memoria RAM comprar y cuánta entra, qué discos tiene, el zócalo del procesador, la placa madre, las ranuras, los puertos, la placa de video, la pantalla, el Wi-Fi y el sonido.' -Marcado $true
    Add-Item -Id 'discos' -Grupo 'Qué incluir' -Titulo 'Discos: marca, modelo, tipo, salud, desgaste, temperatura y horas de uso' -Detalle 'Lo primero que mira alguien que compra una PC usada.' -Marcado $true
    if ($bat.Count) { Add-Item -Id 'bateria' -Grupo 'Qué incluir' -Titulo 'Batería: capacidad real, ciclos y evolución' -Detalle 'Con un gráfico de cómo fue perdiendo capacidad (según el registro de Windows).' -Marcado $true }
    Add-Item -Id 'puntaje' -Grupo 'Qué incluir' -Titulo 'Último puntaje de salud de McKay System' -Detalle $(if (@(Get-Historial -Max 1).Count) { 'Del último diagnóstico.' } else { 'Todavía no hay diagnósticos: corré uno antes para incluirlo.' }) -Marcado ([bool]@(Get-Historial -Max 1).Count)
    Add-Item -Id 'licencia' -Grupo 'Qué incluir' -Titulo 'Estado de la licencia de Windows' -Detalle 'Si Windows está activado y qué tipo de licencia es (no muestra la clave).' -Marcado $true
    Add-Item -Id 'serie' -Grupo 'Datos privados' -Titulo 'Incluir el número de serie' -Detalle 'Sirve para que el comprador verifique la garantía. No lo marques si vas a publicar la ficha.' -Marcado $false
    Publish-Items
    return
}

# ===================== EJECUTAR =====================
Paso 'Leyendo el hardware' 3
$cs = Get-CimInstance Win32_ComputerSystem; $bios = Get-CimInstance Win32_BIOS; $bb = Get-CimInstance Win32_BaseBoard
$os = Get-CimInstance Win32_OperatingSystem; $cv = Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion'
$cpu = Get-CimInstance Win32_Processor | Select-Object -First 1
$mods = @(Get-CimInstance Win32_PhysicalMemory)
$arr = Get-CimInstance Win32_PhysicalMemoryArray | Select-Object -First 1
$tipos = @{ 20 = 'DDR'; 21 = 'DDR2'; 24 = 'DDR3'; 26 = 'DDR4'; 29 = 'LPDDR3'; 30 = 'LPDDR4'; 34 = 'DDR5'; 35 = 'LPDDR5' }
$gb = { param($b) [math]::Round([double]$b / 1GB) }

# Secciones de la ficha: cada una es una tabla de "dato | valor"
$Secciones = [ordered]@{}
$SeccionActual = 'Equipo'
function Seccion { param($T) $script:SeccionActual = $T; if (-not $Secciones.Contains($T)) { $Secciones[$T] = New-Object System.Collections.Generic.List[string] } }
function Fila { param($Clave, $Valor) if ("$Valor".Trim()) { Seccion $script:SeccionActual; $Secciones[$script:SeccionActual].Add("<tr><th>$(HE $Clave)</th><td>$(HE $Valor)</td></tr>") } }
function Limpio { param($T)
    $v = ("$T" -replace '\s+', ' ').Trim()
    # Valores de relleno que dejan algunos fabricantes: mejor no mostrar nada
    if ($v -match '^(?i)(none|unknown|not specified|not available|n/?a|to be filled by o\.?e\.?m\.?|default string|system product name|0+)$') { return '' }
    $v
}
$tablasExtra = New-Object System.Text.StringBuilder

# Resumen de arriba: lo que hace falta saber para cambiar o sumar partes
$Resumen = New-Object System.Collections.Generic.List[string]
function Res { param($Clave, $Valor, $Nota = '')
    if (-not "$Valor".Trim()) { return }
    $n = if ("$Nota".Trim()) { "<br><small>$(HE $Nota)</small>" } else { '' }
    $Resumen.Add("<tr><th>$(HE $Clave)</th><td>$(HE $Valor)$n</td></tr>")
}
$portatil = Test-Portatil
$Formatos = @{ 8 = 'DIMM'; 12 = 'SO-DIMM' }
# Modo de arranque del firmware (UEFI o BIOS heredado): lo dice Windows sin pedir permisos
$firm = ''
try {
    if (-not ('McKayFirmware' -as [type])) { Add-Type -TypeDefinition 'using System; using System.Runtime.InteropServices; public static class McKayFirmware { [DllImport("kernel32.dll")] public static extern bool GetFirmwareType(ref uint tipo); }' }
    $ft = [uint32]0
    if ([McKayFirmware]::GetFirmwareType([ref]$ft)) { $firm = switch ([int]$ft) { 1 { 'BIOS heredado (Legacy)' } 2 { 'UEFI' } default { '' } } }
} catch {}
# Arranque seguro y TPM sin pedir permisos de administrador (la ficha no los pide)
$secBoot = $null
try { $sbv = (Get-ItemProperty 'HKLM:\SYSTEM\CurrentControlSet\Control\SecureBoot\State' -ErrorAction Stop).UEFISecureBootEnabled; if ($null -ne $sbv) { $secBoot = ([int]$sbv -eq 1) } } catch {}
if ($null -eq $secBoot) { try { $secBoot = Confirm-SecureBootUEFI -ErrorAction Stop } catch {} }
$tpmVer = ''
try { $tpm = Get-CimInstance -Namespace 'root\cimv2\security\microsofttpm' -ClassName Win32_Tpm -ErrorAction Stop; if ($tpm) { $tpmVer = ("$($tpm.SpecVersion)" -split ',')[0].Trim() } } catch {}
if (-not $tpmVer) { $tp = @(Get-PnpDevice -Class SecurityDevices -PresentOnly -ErrorAction SilentlyContinue | Where-Object { $_.FriendlyName -match '(?i)trusted platform module\s*([\d.]+)' } | Select-Object -First 1); if ($tp.Count -and $tp[0].FriendlyName -match '(?i)module\s*([\d.]+)') { $tpmVer = $matches[1] } }

# Marcas de memoria RAM: el chip de la memoria dice el fabricante con un código (JEDEC) o con el nombre
$MarcasRamCodigo = @{ 'CE' = 'Samsung'; 'AD' = 'SK hynix'; '2C' = 'Micron'; '9B' = 'Crucial'; '98' = 'Kingston'; '9E' = 'Corsair'; 'CD' = 'G.Skill'; 'CB' = 'ADATA'; 'EF' = 'Team Group'; '43' = 'Ramaxel'; 'FE' = 'Elpida'; '0B' = 'Nanya'; '51' = 'Qimonda'; '4F' = 'Transcend'; 'C1' = 'Infineon'; '7A' = 'Apacer'; '25' = 'Kingmax' }
$MarcasRamModelo = [ordered]@{ '^M[34]\d{2}' = 'Samsung'; '^HM[ACT]' = 'SK hynix'; '^CT\d' = 'Crucial'; '^MT[AC]?\d' = 'Micron'; '^(KF|KVR|KHX|HX|KCP|ACR)' = 'Kingston'; '^CM[KWTHDS]' = 'Corsair'; '^F[345]-' = 'G.Skill'; '^A[DX][45]' = 'ADATA'; '^T(F|ED|LZ|LRD)' = 'Team Group'; '^RM[SU]' = 'Ramaxel'; '^PSD|^PV' = 'Patriot'; '^NT\d' = 'Nanya' }
function Get-MarcaRam { param($M)
    $fab = Limpio $M.Manufacturer
    $pn = Limpio $M.PartNumber
    if ($fab -and $fab -notmatch '^(?i)[0-9a-f]{4,}$' -and $fab -notmatch '^(?i)(unknown|undefined|manufacturer\d*|0+)$') { return $fab }
    if ($fab -match '^(?i)[0-9a-f]{4}') { $cod = $fab.Substring(2, 2).ToUpper(); if ($MarcasRamCodigo.ContainsKey($cod)) { return $MarcasRamCodigo[$cod] } }
    foreach ($k in $MarcasRamModelo.Keys) { if ($pn -match $k) { return $MarcasRamModelo[$k] } }
    return 'no informa'
}
# Marcas de discos según el modelo
$MarcasDisco = [ordered]@{ 'samsung|^mz' = 'Samsung'; 'wdc|western digital|^wd' = 'Western Digital'; 'seagate|^st\d' = 'Seagate'; 'kingston|^sa400|^skc|^snv|^sedc' = 'Kingston'; 'crucial|^ct\d' = 'Crucial'; 'sk ?hynix|^hfm|^hfs|^bc\d|^pc\d{3}' = 'SK hynix'; 'toshiba|kioxia|^kbg|^thnsn|^mq\d|^dt\d' = 'Toshiba / Kioxia'; 'intel|^ssdpe' = 'Intel'; 'micron|^mtfd' = 'Micron'; 'adata|xpg' = 'ADATA'; 'sandisk' = 'SanDisk'; 'lexar' = 'Lexar'; 'hitachi|hgst' = 'Hitachi'; 'teamgroup|team ' = 'Team Group'; 'netac' = 'Netac'; 'pny' = 'PNY'; 'transcend' = 'Transcend'; 'liteon|lite-on' = 'Lite-On'; 'phison' = 'Phison' }
function Get-MarcaDisco { param([string]$Modelo) foreach ($k in $MarcasDisco.Keys) { if ($Modelo -match "(?i)$k") { return $MarcasDisco[$k] } }; return '' }
# Fabricantes de pantallas (código de 3 letras del monitor)
$MarcasPantalla = @{ AUO = 'AU Optronics'; BOE = 'BOE'; SDC = 'Samsung'; SAM = 'Samsung'; LGD = 'LG Display'; GSM = 'LG'; CMN = 'Chi Mei / Innolux'; INX = 'Innolux'; SHP = 'Sharp'; DEL = 'Dell'; LEN = 'Lenovo'; HWP = 'HP'; ACR = 'Acer'; AUS = 'ASUS'; AOC = 'AOC'; BNQ = 'BenQ'; PHL = 'Philips'; VSC = 'ViewSonic'; MSI = 'MSI'; HKC = 'HKC'; IVO = 'InfoVision'; NCP = 'Nanjing CEC'; CSO = 'CSOT'; APP = 'Apple' }
function ConvertFrom-Uint16 { param($A) (-join (@($A) | Where-Object { $_ -gt 0 } | ForEach-Object { [char]$_ })).Trim() }

# --- Equipo ---
Seccion 'Equipo'
$modelo = ("{0} {1}" -f $cs.Manufacturer, $cs.Model).Trim()
if ($modelo -match 'System Product Name|To be filled|Default string') { $modelo = ("PC armada · placa {0} {1}" -f $bb.Manufacturer, $bb.Product).Trim() }
Fila 'Equipo' $modelo
Fila 'Tipo' $(switch ([int]$cs.PCSystemType) { 1 { 'PC de escritorio' } 2 { 'Notebook' } 3 { 'Estación de trabajo' } 8 { 'Tablet' } default { '' } })
if ('serie' -in $Ids) { Fila 'Número de serie' $bios.SerialNumber }
Fila 'Windows' ("{0} {1} (compilación {2})" -f $os.Caption, $cv.DisplayVersion, $os.BuildNumber)
if ('licencia' -in $Ids) {
    $lic = Get-CimInstance SoftwareLicensingProduct -Filter "ApplicationID='55c92734-d682-4d71-983e-d6ec3f16059f' AND PartialProductKey IS NOT NULL" | Where-Object { $_.Name -match 'Windows' } | Select-Object -First 1
    if ($lic) {
        $canal = if ($lic.Description -match 'OEM') { 'OEM (viene con el equipo)' } elseif ($lic.Description -match 'RETAIL') { 'Retail (comprada aparte, se puede pasar a otra PC)' } elseif ($lic.Description -match 'VOLUME') { 'Por volumen (de empresa)' } else { "$($lic.Description)" }
        Fila 'Licencia de Windows' ("{0} · {1}" -f $(if ($lic.LicenseStatus -eq 1) { 'Activado' } else { 'NO activado' }), $canal)
    }
}

# --- Procesador ---
Seccion 'Procesador'
Fila 'Modelo' (Limpio $cpu.Name)
Fila 'Fabricante' $(switch -Regex ("$($cpu.Manufacturer)") { 'Intel' { 'Intel' } 'AMD' { 'AMD' } 'Qualcomm' { 'Qualcomm' } default { Limpio $cpu.Manufacturer } })
Fila 'Arquitectura' $(switch ([int]$cpu.Architecture) { 9 { '64 bits (x64)' } 12 { 'ARM de 64 bits' } 0 { '32 bits (x86)' } default { '' } })
Fila 'Núcleos e hilos' ("{0} núcleos / {1} hilos" -f $cpu.NumberOfCores, $cpu.NumberOfLogicalProcessors)
if ($cpu.MaxClockSpeed) { Fila 'Velocidad (según Windows)' ("{0:N2} GHz" -f ($cpu.MaxClockSpeed / 1000)) }
$cache = @(); if ($cpu.L2CacheSize) { $cache += "L2 {0:N1} MB" -f ($cpu.L2CacheSize / 1024) }; if ($cpu.L3CacheSize) { $cache += "L3 {0:N0} MB" -f ($cpu.L3CacheSize / 1024) }
Fila 'Caché' ($cache -join ' · ')
Fila 'Zócalo' (Limpio $cpu.SocketDesignation)
Fila 'Virtualización' $(if ($cpu.VirtualizationFirmwareEnabled) { 'Activada en el BIOS' } elseif ($null -ne $cpu.VirtualizationFirmwareEnabled) { 'Desactivada en el BIOS' } else { '' })

# --- Placa madre ---
Seccion 'Placa madre y BIOS'
Fila 'Fabricante' (Limpio $bb.Manufacturer)
Fila 'Modelo' ((@((Limpio $bb.Product), (Limpio $bb.Version)) | Where-Object { $_ -and $_ -notmatch '(?i)^(to be filled|default string|not applicable|none)$' }) -join ' · ')
Fila 'BIOS' ("{0} del {1:dd/MM/yyyy}" -f (Limpio $bios.SMBIOSBIOSVersion), $bios.ReleaseDate)
$lpc = @(Get-PnpDevice -PresentOnly -ErrorAction SilentlyContinue | Where-Object { $_.FriendlyName -match '(?i)\b(LPC|eSPI)\b' } | Select-Object -First 1)
$chipset = if ($lpc.Count) { ((Limpio $lpc[0].FriendlyName) -replace '(?i)\s*(LPC|eSPI)(/(LPC|eSPI))?\s*(Controller|Interface)?.*$', '' -replace '\(R\)|\(TM\)', '').Trim() } else { '' }
Fila 'Chipset' $chipset
Fila 'Modo de arranque' $firm
Fila 'Arranque seguro' $(if ($secBoot -eq $true) { 'Activado' } elseif ($secBoot -eq $false) { 'Desactivado' } else { '' })
Fila 'TPM (chip de seguridad)' $(if ($tpmVer) { "Versión $tpmVer" } else { '' })

# --- Memoria RAM ---
Seccion 'Memoria RAM'
$totalRam = & $gb (($mods | Measure-Object Capacity -Sum).Sum)
$ranuras = if ($arr.MemoryDevices) { [int]$arr.MemoryDevices } else { $mods.Count }
$tipoRam = if ($mods.Count) { "$($tipos[[int]$mods[0].SMBIOSMemoryType])" } else { '' }
$soldada = $tipoRam -like 'LPDDR*'
$formatoRam = if ($soldada) { 'soldada a la placa' } elseif ($mods.Count -and $Formatos.ContainsKey([int]$mods[0].FormFactor)) { $Formatos[[int]$mods[0].FormFactor] } else { '' }
$velRam = if ($mods.Count) { [int](@($mods | ForEach-Object { [int]$_.Speed }) | Measure-Object -Maximum).Maximum } else { 0 }
Fila 'Total' ("{0} GB {1} · {2} de {3} ranuras ocupadas" -f $totalRam, $tipoRam, $mods.Count, $ranuras)
Fila 'Formato' $(switch ($formatoRam) { 'DIMM' { 'DIMM (el de las PC de escritorio)' } 'SO-DIMM' { 'SO-DIMM (el de las notebooks, más corto)' } 'soldada a la placa' { 'Soldada a la placa: no se puede cambiar ni ampliar' } default { '' } })
$maxKB = [double]("0$($arr.MaxCapacityEx)"); if (-not $maxKB) { $maxKB = [double]("0$($arr.MaxCapacity)") }
$maxGB = if ($maxKB -ge 4MB) { [math]::Round($maxKB / 1MB) } else { 0 }
if ($maxGB) { Fila 'Máximo que acepta la placa' ("{0:N0} GB (según el fabricante)" -f $maxGB) }
if ($ranuras -gt $mods.Count) { Fila 'Para ampliar' $(if (($ranuras - $mods.Count) -eq 1) { 'Queda 1 ranura libre' } else { "Quedan $($ranuras - $mods.Count) ranuras libres" }) }
elseif ($mods.Count) { Fila 'Para ampliar' 'No quedan ranuras libres: para tener más, hay que cambiar una memoria por otra más grande' }
if ($mods.Count) {
    [void]$tablasExtra.Append('<h3>Cada memoria</h3><table class="t"><tr><th>Ranura</th><th>Capacidad</th><th>Tipo y velocidad</th><th>Formato y voltaje</th><th>Marca</th><th>Modelo</th></tr>')
    foreach ($m in $mods) {
        $vel = if ($m.ConfiguredClockSpeed -and $m.Speed -and $m.ConfiguredClockSpeed -ne $m.Speed) { "{0} MHz (anda a {1})" -f $m.Speed, $m.ConfiguredClockSpeed } elseif ($m.Speed) { "$($m.Speed) MHz" } else { '' }
        $fv = (@($(if ($Formatos.ContainsKey([int]$m.FormFactor)) { $Formatos[[int]$m.FormFactor] }), $(if ([int]$m.ConfiguredVoltage -gt 0) { ('{0:N2} V' -f ([int]$m.ConfiguredVoltage / 1000)).Replace('.', ',') })) | Where-Object { $_ }) -join ' · '
        [void]$tablasExtra.Append(("<tr><td>{0}</td><td>{1} GB</td><td>{2} {3}</td><td>{4}</td><td>{5}</td><td>{6}</td></tr>" -f (HE (Limpio $m.DeviceLocator)), (& $gb $m.Capacity), (HE $tipos[[int]$m.SMBIOSMemoryType]), (HE $vel), (HE $fv), (HE (Get-MarcaRam $m)), (HE (Limpio $m.PartNumber))))
    }
    [void]$tablasExtra.Append('</table>')
}
$ramHtml = $tablasExtra.ToString(); [void]$tablasExtra.Clear()

# --- Video y pantalla ---
Seccion 'Video y pantalla'
$listaGpu = New-Object System.Collections.Generic.List[string]
$hayDedicada = $false
$claseVideo = 'HKLM:\SYSTEM\CurrentControlSet\Control\Class\{4d36e968-e325-11ce-bfc1-08002be10318}'
foreach ($v in @(Get-CimInstance Win32_VideoController | Where-Object { $_.Name -notmatch '(?i)remote|virtual|basic display|mirage|parsec|meta' })) {
    $vram = 0.0
    foreach ($k in @(Get-ChildItem $claseVideo -ErrorAction SilentlyContinue | Where-Object { $_.PSChildName -match '^\d{4}$' })) {
        $p = Get-ItemProperty $k.PSPath -ErrorAction SilentlyContinue
        if ("$($p.DriverDesc)" -ne "$($v.Name)") { continue }
        $q = $p.'HardwareInformation.qwMemorySize'
        if ($q) { $vram = [double]$q } elseif ($p.'HardwareInformation.MemorySize' -is [byte[]]) { $vram = [double][BitConverter]::ToUInt32($p.'HardwareInformation.MemorySize', 0) } elseif ($p.'HardwareInformation.MemorySize') { $vram = [double]$p.'HardwareInformation.MemorySize' }
        break
    }
    if (-not $vram -and $v.AdapterRAM) { $vram = [double][uint32]$v.AdapterRAM }
    $txtVram = if ($vram -ge 512MB) { " · {0:N0} GB de memoria propia" -f ($vram / 1GB) } elseif ($v.Name -match '(?i)intel|uhd|iris|radeon\(tm\) graphics|vega') { ' · usa parte de la RAM (integrada)' } else { '' }
    $drv = if ($v.DriverVersion) { " · driver {0} del {1:dd/MM/yyyy}" -f $v.DriverVersion, $v.DriverDate } else { '' }
    Fila 'Placa de video' ("{0}{1}{2}" -f (Limpio $v.Name), $txtVram, $drv)
    $integrada = ($v.Name -match '(?i)intel.*(uhd|iris|hd graphics|arc graphics)|radeon\(tm\) (graphics|vega)|vega \d+ graphics|adreno') -or ($vram -lt 512MB)
    if (-not $integrada) { $hayDedicada = $true }
    $listaGpu.Add(("{0} ({1})" -f (Limpio $v.Name), $(if ($integrada) { 'integrada' } else { 'dedicada' + $(if ($vram -ge 512MB) { ', {0:N0} GB' -f ($vram / 1GB) } else { '' }) })))
    if ($v.CurrentHorizontalResolution) { Fila 'Resolución actual' ("{0} x {1} a {2} Hz" -f $v.CurrentHorizontalResolution, $v.CurrentVerticalResolution, $v.CurrentRefreshRate) }
}
$monIds = @(Get-CimInstance -Namespace root/wmi -ClassName WmiMonitorID -ErrorAction SilentlyContinue)
$tamanos = @(Get-CimInstance -Namespace root/wmi -ClassName WmiMonitorBasicDisplayParams -ErrorAction SilentlyContinue)
for ($i = 0; $i -lt [math]::Max($monIds.Count, $tamanos.Count); $i++) {
    $nom = ''; $fab = ''
    if ($i -lt $monIds.Count) { $nom = ConvertFrom-Uint16 $monIds[$i].UserFriendlyName; $cod = ConvertFrom-Uint16 $monIds[$i].ManufacturerName; $fab = if ($MarcasPantalla.ContainsKey($cod)) { $MarcasPantalla[$cod] } else { $cod } }
    $pul = ''
    if ($i -lt $tamanos.Count -and $tamanos[$i].MaxHorizontalImageSize) { $pul = "aprox. {0:N1} pulgadas" -f ([math]::Sqrt([math]::Pow($tamanos[$i].MaxHorizontalImageSize, 2) + [math]::Pow($tamanos[$i].MaxVerticalImageSize, 2)) / 2.54) }
    $txt = (@($pul, $(if ($fab) { "panel $fab" } else { '' }), $nom) | Where-Object { $_ }) -join ' · '
    Fila $(if ($i -eq 0) { 'Pantalla' } else { "Pantalla $($i + 1)" }) $txt
}

# --- Red, sonido y otros ---
Seccion 'Red, sonido y conexiones'
# Qué Wi-Fi soporta (el estándar 802.11 se escribe igual en cualquier idioma de Windows)
$wifiStd = ''
try {
    $radios = [regex]::Matches(((netsh.exe wlan show drivers) -join ' '), '802\.11(be|ax|ac|n)\b') | ForEach-Object { $_.Groups[1].Value }
    if ($radios -contains 'be') { $wifiStd = 'Wi-Fi 7 (802.11be)' } elseif ($radios -contains 'ax') { $wifiStd = 'Wi-Fi 6 (802.11ax)' } elseif ($radios -contains 'ac') { $wifiStd = 'Wi-Fi 5 (802.11ac)' } elseif ($radios -contains 'n') { $wifiStd = 'Wi-Fi 4 (802.11n)' }
} catch {}
$wifiNom = ''
foreach ($a in @(Get-NetAdapter -Physical -ErrorAction SilentlyContinue | Sort-Object Name)) {
    $tipo = if ("$($a.PhysicalMediaType)" -match '802\.11' -or $a.InterfaceDescription -match '(?i)wi-?fi|wireless|wlan|802\.11') { 'Wi-Fi' } elseif ($a.InterfaceDescription -match '(?i)bluetooth') { 'Bluetooth (red)' } else { 'Cable de red' }
    if ($tipo -eq 'Bluetooth (red)') { continue }
    $vel = if ($a.Status -eq 'Up' -and $a.LinkSpeed) { " · conectado a $($a.LinkSpeed)" } else { '' }
    if ($tipo -eq 'Wi-Fi') { if (-not $wifiNom) { $wifiNom = Limpio $a.InterfaceDescription }; $vel = $(if ($wifiStd) { " · $wifiStd" } else { '' }) + $vel }
    Fila $tipo ("{0}{1}" -f (Limpio $a.InterfaceDescription), $vel)
}
$bt = @(Get-PnpDevice -Class Bluetooth -PresentOnly -ErrorAction SilentlyContinue | Where-Object { $_.FriendlyName -match '(?i)adapter|radio|wireless|bluetooth' -and $_.FriendlyName -notmatch '(?i)enumerator|le |rfcomm|avrcp|service|protocol|device \(|transport' } | Select-Object -First 1)
if ($bt.Count) { Fila 'Bluetooth' (Limpio $bt[0].FriendlyName) }
foreach ($snd in @(Get-CimInstance Win32_SoundDevice -ErrorAction SilentlyContinue | Where-Object { $_.Name -notmatch '(?i)virtual|steam streaming|nvidia virtual|oculus|voicemeeter' } | Select-Object -First 3)) { Fila 'Sonido' (Limpio $snd.Name) }
$cam = @(Get-PnpDevice -Class Camera, Image -PresentOnly -ErrorAction SilentlyContinue | Where-Object { $_.FriendlyName -notmatch '(?i)virtual|obs' } | Sort-Object FriendlyName -Unique | Select-Object -First 2)
foreach ($c in $cam) { Fila 'Cámara' (Limpio $c.FriendlyName) }

# --- Puertos USB ---
Seccion 'Puertos'
$usbCtl = @(Get-CimInstance Win32_USBController -ErrorAction SilentlyContinue | ForEach-Object { "$($_.Name)" })
$pnpTodo = @(Get-PnpDevice -PresentOnly -ErrorAction SilentlyContinue | ForEach-Object { "$($_.FriendlyName)" })
$hayUsb3 = [bool](@($usbCtl | Where-Object { $_ -match '(?i)xhci|extensible|usb ?3' }).Count)
$hayTb = [bool](@($pnpTodo | Where-Object { $_ -match '(?i)thunderbolt|usb4' }).Count)
$usbTxt = if ($usbCtl.Count) { if ($hayUsb3) { 'USB 3 (rápido) y USB 2' } else { 'Solo USB 2' } } else { '' }
Fila 'USB' $usbTxt
if ($hayTb) { Fila 'Thunderbolt / USB4' 'Sí (sirve para monitores, discos externos rápidos y bases de conexión)' }

# --- Almacenamiento: controladoras y unidades ---
Seccion 'Almacenamiento'
$ctl = @(@(Get-CimInstance Win32_SCSIController -ErrorAction SilentlyContinue) + @(Get-CimInstance Win32_IDEController -ErrorAction SilentlyContinue) | ForEach-Object { Limpio $_.Name } | Where-Object { $_ -match '(?i)nvm|sata|ahci|raid|rst|storage|ide' -and $_ -notmatch '(?i)virtual|storage spaces|microsoft storage' } | Sort-Object -Unique)
foreach ($c in $ctl) { Fila 'Controladora' $c }
foreach ($vol in @(Get-Volume -ErrorAction SilentlyContinue | Where-Object { $_.DriveLetter -and $_.DriveType -eq 'Fixed' -and $_.Size -gt 0 } | Sort-Object DriveLetter)) {
    $et = if ("$($vol.FileSystemLabel)".Trim()) { " «$(Limpio $vol.FileSystemLabel)»" } else { '' }
    Fila "Unidad $($vol.DriveLetter):" ("{0:N0} GB, {1:N0} GB libres · {2}{3}" -f ($vol.Size / 1GB), ($vol.SizeRemaining / 1GB), $vol.FileSystem, $et)
}
$fisicosR = @(Get-PhysicalDisk -ErrorAction SilentlyContinue | Where-Object { "$($_.BusType)" -ne 'USB' } | Sort-Object DeviceId)
$discosRes = @(foreach ($d in $fisicosR) {
    $tipoR = if ("$($d.BusType)" -eq 'NVMe') { 'SSD NVMe (M.2)' } elseif ("$($d.MediaType)" -eq 'SSD') { 'SSD SATA' } elseif ("$($d.MediaType)" -eq 'HDD') { 'Disco rígido SATA' } else { "Disco $($d.BusType)".Trim() }
    "{0} de {1} GB" -f $tipoR, (& $gb $d.Size)
})
$hayNvme = [bool](@($fisicosR | Where-Object { "$($_.BusType)" -eq 'NVMe' }).Count) -or [bool](@($ctl | Where-Object { $_ -match '(?i)nvm' }).Count)
$haySata = [bool](@($fisicosR | Where-Object { "$($_.BusType)" -in 'SATA', 'ATA' }).Count) -or [bool](@($ctl | Where-Object { $_ -match '(?i)sata|ahci' }).Count)

# --- Ranuras de expansión (solo PC de escritorio: en notebooks no hay) ---
$ranurasExp = @()
if (-not $portatil) {
    $ranurasExp = @(Get-CimInstance Win32_SystemSlot -ErrorAction SilentlyContinue | Where-Object { "$($_.SlotDesignation)".Trim() })
    if ($ranurasExp.Count) {
        Seccion 'Ranuras de expansión'
        foreach ($r in $ranurasExp) {
            $uso = switch ([int]$r.CurrentUsage) { 3 { 'Libre' } 4 { 'En uso' } default { 'La placa no lo informa' } }
            Fila (Limpio $r.SlotDesignation) $uso
        }
    }
}

$discosHtml = ''
if ('discos' -in $Ids) {
    Paso 'Revisando los discos' 3
    $sb = New-Object System.Text.StringBuilder
    $fisicos = @(Get-PhysicalDisk | Sort-Object DeviceId)
    foreach ($d in $fisicos) {
        $rc = $d | Get-StorageReliabilityCounter -ErrorAction SilentlyContinue
        $salud = switch ("$($d.HealthStatus)") { 'Healthy' { 'Sana' } 'Warning' { 'Con advertencias' } 'Unhealthy' { 'Con fallas' } default { "$($d.HealthStatus)" } }
        $horas = if ($rc.PowerOnHours) { "{0:N0} h (≈ {1:N1} años encendido)" -f $rc.PowerOnHours, ($rc.PowerOnHours / 8760) } else { 'no informa' }
        $desg = if ($null -ne $rc.Wear) { "$($rc.Wear) %" } else { 'no informa' }
        $temp = if ($rc.Temperature) { "$($rc.Temperature) °C" } else { 'no informa' }
        $serieD = if ('serie' -in $Ids) { " · serie $(Limpio $d.SerialNumber)" } else { '' }
        $tipoD = if ("$($d.MediaType)" -eq 'SSD' -and "$($d.BusType)" -eq 'NVMe') { 'SSD NVMe (el más rápido)' } elseif ("$($d.MediaType)" -eq 'SSD') { "SSD $($d.BusType)" } elseif ("$($d.MediaType)" -eq 'HDD') { "Disco rígido (HDD) $($d.BusType)" } else { "$($d.MediaType) $($d.BusType)".Trim() }
        if ("$($d.BusType)" -eq 'USB') { $tipoD = "Externo por USB ($($d.MediaType))" }
        $marca = Get-MarcaDisco "$($d.FriendlyName) $($d.Model)"
        $nombre = if ($marca -and "$($d.FriendlyName)" -notmatch [regex]::Escape(($marca -split ' ')[0])) { "$marca $(Limpio $d.FriendlyName)" } else { Limpio $d.FriendlyName }
        [void]$sb.Append(("<tr><td><b>{0}</b><br><small>{1} · {2} GB{3}</small></td><td>{4}</td><td>{5}</td><td>{6}</td><td>{7}</td></tr>" -f (HE $nombre), (HE $tipoD), (& $gb $d.Size), (HE $serieD), $salud, $desg, $temp, $horas))
    }
    $discosHtml = "<h2>Discos ($($fisicos.Count))</h2><table class=`"t`"><tr><th>Disco</th><th>Salud</th><th>Desgaste</th><th>Temperatura</th><th>Uso</th></tr>$($sb.ToString())</table>"
}

$bateriaHtml = ''
if ('bateria' -in $Ids) {
    Paso 'Leyendo el historial de la batería' 3
    $xmlPath = Join-Path $env:TEMP ("mckay_bat_{0}.xml" -f (Get-Random))
    [void](Invoke-Externo 'powercfg.exe' "/batteryreport /xml /output `"$xmlPath`"" -Silencioso)
    $br = $null
    if (Test-Path $xmlPath) { try { [xml]$br = Get-Content $xmlPath -Raw -Encoding UTF8 } catch {}; Remove-Item $xmlPath -Force }
    $b0 = if ($br) { @($br.BatteryReport.Batteries.Battery)[0] } else { $null }
    if ($b0) {
        $dis = [double]$b0.DesignCapacity; $full = [double]$b0.FullChargeCapacity
        $pct = if ($dis) { [math]::Round($full / $dis * 100) } else { 0 }
        $estado = if ($pct -ge 80) { 'Buena' } elseif ($pct -ge 60) { 'Desgaste moderado' } elseif ($pct -ge 30) { 'Muy gastada: conviene cambiarla' } else { 'Agotada' }
        $color = if ($pct -ge 80) { '#0f7b0f' } elseif ($pct -ge 60) { '#9d5d00' } else { '#c42b1c' }
        $ciclos = if ([int]$b0.CycleCount -gt 0) { $b0.CycleCount } else { 'no informa' }
        # Evolución de la capacidad (un punto por mes)
        $hist = @($br.BatteryReport.History.HistoryEntry | Where-Object { $_.FullChargeCapacity -and $_.DesignCapacity } | ForEach-Object {
            [pscustomobject]@{ Fecha = [datetime]$_.LocalStartDate; Pct = [double]$_.FullChargeCapacity / [double]$_.DesignCapacity * 100 } })
        $porMes = @($hist | Group-Object { $_.Fecha.ToString('yyyy-MM') } | Sort-Object Name | ForEach-Object { $_.Group | Select-Object -Last 1 })
        $svg = ''
        if ($porMes.Count -ge 2) {
            $W = 640; $H = 180; $ml = 34; $mb = 24; $mt = 10
            $dx = ($W - $ml - 10) / ($porMes.Count - 1)
            $pts = New-Object System.Collections.Generic.List[string]
            for ($i = 0; $i -lt $porMes.Count; $i++) {
                $y = $mt + ($H - $mt - $mb) * (1 - [math]::Min(100, $porMes[$i].Pct) / 100)
                $pts.Add([string]::Format($Inv, '{0:0.0},{1:0.0}', $ml + $i * $dx, $y))
            }
            $ejes = ''
            foreach ($g in 0, 50, 100) { $yg = $mt + ($H - $mt - $mb) * (1 - $g / 100); $ejes += [string]::Format($Inv, '<line x1="{0}" x2="{1}" y1="{2:0.0}" y2="{2:0.0}" class="g"/><text x="0" y="{3:0.0}">{4}%</text>', $ml, $W - 10, $yg, $yg + 4, $g) }
            $etiq = [string]::Format($Inv, '<text x="{0}" y="{1}">{2}</text><text x="{3}" y="{1}" text-anchor="end">{4}</text>', $ml, $H - 4, $porMes[0].Fecha.ToString('MM/yyyy'), $W - 10, $porMes[-1].Fecha.ToString('MM/yyyy'))
            $svg = "<svg viewBox=`"0 0 $W $H`" class=`"chart`" role=`"img`" aria-label=`"Capacidad de la batería por mes`">$ejes<polyline points=`"$($pts.ToArray() -join ' ')`" fill=`"none`" stroke=`"$color`" stroke-width=`"3`"/>$etiq</svg>"
        }
        $bateriaHtml = "<h2>Batería</h2><div class=`"bat`"><div class=`"big`" style=`"color:$color`">$pct %</div><div><b>$estado</b><br>Capacidad real {0:N0} mWh de {1:N0} mWh de fábrica · ciclos de carga: $ciclos<br><small>Química $(HE $b0.Chemistry) · fabricante $(HE $b0.Manufacturer)</small></div></div>$svg" -f $full, $dis
    } else { $bateriaHtml = '<h2>Batería</h2><p>No se pudo leer el informe de batería de Windows.</p>' }
}

$puntajeHtml = ''
if ('puntaje' -in $Ids) {
    $u = @(Get-Historial -Max 1) | Select-Object -First 1
    if ($u) { $puntajeHtml = "<h2>Salud general</h2><p class=`"score`"><b>$($u.Total)/100</b> ($(HE $u.Estado)) según el diagnóstico de McKay System hecho $(HE (Format-Fecha "$($u.Fecha)")). $(HE $u.Veredicto)</p>" }
}

# --- Resumen para cambiar o sumar partes ---
Res 'Tipo de equipo' $(if ($portatil) { 'Notebook' } else { 'PC de escritorio' }) $(if ($portatil) { 'En una notebook normalmente se pueden cambiar la memoria RAM (si no está soldada), el disco, la batería y la placa Wi-Fi. El procesador y la placa de video vienen soldados.' } else { 'En una PC de escritorio se puede cambiar casi todo; lo importante es que cada parte nueva sea compatible con la placa madre.' })
Res 'Procesador' ((@((Limpio $cpu.Name), $(if ((Limpio $cpu.SocketDesignation) -and -not $portatil) { "zócalo $(Limpio $cpu.SocketDesignation)" })) | Where-Object { $_ }) -join ' · ') $(if ($portatil) { '' } else { 'Para cambiarlo, el nuevo tiene que ser del mismo zócalo y estar en la lista de procesadores compatibles de tu placa (está en la página del fabricante de la placa).' })
if (-not $portatil) { Res 'Placa madre' ((@((Limpio $bb.Manufacturer), (Limpio $bb.Product), $(if ($chipset) { "chipset $chipset" })) | Where-Object { $_ -and $_ -notmatch '(?i)^(to be filled|default string)' }) -join ' · ') 'Con este modelo buscás en la web del fabricante qué procesadores, memorias y discos acepta.' }
if ($mods.Count) {
    $ramTxt = (@("$totalRam GB $tipoRam", $formatoRam, $(if ($velRam) { "$velRam MHz" }), "$($mods.Count) de $ranuras ranuras ocupadas", $(if ($maxGB) { "hasta $maxGB GB en total" })) | Where-Object { $_ }) -join ' · '
    $porRanura = if ($maxGB -and $ranuras) { [math]::Floor($maxGB / $ranuras) } else { 0 }
    $queRam = ((@($tipoRam, $formatoRam) | Where-Object { $_ }) -join ' ')
    $ramNota = if ($soldada) { 'La memoria viene soldada a la placa: no se puede ampliar.' }
        elseif ($ranuras -gt $mods.Count) { "Para sumar memoria: un módulo $(if ($queRam) { "$queRam " })$(if ($porRanura) { "de hasta $porRanura GB" })$(if ($velRam) { ", idealmente de $velRam MHz como el que ya tenés" }). Si ponés uno igual al actual, anda más rápido (doble canal)." -replace '\s+,', ',' -replace '\s{2,}', ' ' }
        else {
            $det = (@($queRam, $(if ($porRanura) { "hasta $porRanura GB cada uno" })) | Where-Object { $_ }) -join ', '
            "No quedan ranuras libres: para tener más, hay que cambiar módulos por otros más grandes$(if ($det) { " ($det)" })."
        }
    Res 'Memoria RAM' $ramTxt $ramNota
}
if ($discosRes.Count) {
    $dNota = @()
    if ($hayNvme) { $dNota += 'Tiene conexión M.2 NVMe: es la más rápida para un SSD nuevo.' }
    if ($haySata) { $dNota += $(if ($portatil) { 'Tiene conexión SATA: entra un SSD SATA de 2,5".' } else { 'Tiene conexiones SATA: entran SSD de 2,5" y discos de 3,5".' }) }
    $dNota += 'Si queda un lugar libre para otro disco no se puede leer desde Windows: mirá el manual del equipo.'
    Res 'Discos' ($discosRes -join ' · ') ($dNota -join ' ')
}
if ($listaGpu.Count) {
    $pcie16 = @($ranurasExp | Where-Object { "$($_.SlotDesignation)" -match '(?i)x16|pcie?x?16|pcie_?1\b|PEG' })
    $gNota = if ($portatil) { '' } elseif ($pcie16.Count) { 'Para poner una placa de video nueva hace falta una ranura PCI Express x16 (esta placa la tiene) y una fuente con la potencia que pida la placa.' } else { 'Para poner una placa de video nueva hace falta una ranura PCI Express x16 en la placa y una fuente con la potencia que pida la placa.' }
    Res 'Placa de video' ($listaGpu -join ' · ') $gNota
}
if (-not $portatil -and $ranurasExp.Count) {
    $libres = @($ranurasExp | Where-Object { [int]$_.CurrentUsage -eq 3 }).Count
    Res 'Ranuras de expansión' ("{0} en total{1}" -f $ranurasExp.Count, $(if ($libres) { ", $libres libres" } else { '' })) 'Según lo que informa la placa: algunas no lo informan bien.'
}
if ($wifiNom) { Res 'Wi-Fi' ((@($wifiStd, $wifiNom) | Where-Object { $_ }) -join ' · ') $(if ($wifiStd -match 'Wi-Fi [45]') { 'Una placa Wi-Fi 6 es más rápida y estable con routers nuevos. En notebooks suele ser una plaquita M.2 que se puede cambiar.' } else { '' }) }
Res 'Puertos USB' $usbTxt $(if ($hayTb) { 'También tiene Thunderbolt / USB4.' } else { '' })
if (-not $portatil) { Res 'Fuente de alimentación' 'No se puede leer desde Windows' 'Mirá la etiqueta de la fuente: la potencia (en W) importa si vas a sumar una placa de video más grande.' }
if ([int]$os.BuildNumber -lt 22000) {
    $falta = @()
    if (-not ($tpmVer -like '2*')) { $falta += 'TPM 2.0' }
    if ($firm -and $firm -ne 'UEFI') { $falta += 'arranque UEFI' }
    if ($totalRam -lt 4) { $falta += '4 GB de RAM' }
    $sis = Get-Volume -DriveLetter ($env:SystemDrive.TrimEnd(':')) -ErrorAction SilentlyContinue
    if ($sis -and $sis.Size -lt 60GB) { $falta += 'disco de 64 GB' }
    Res 'Windows 11' $(if ($falta.Count) { "Le falta: $($falta -join ', ')" } else { 'Cumple TPM 2.0, UEFI, memoria y disco' }) 'El procesador también tiene que estar en la lista de Microsoft: eso hay que revisarlo aparte.'
}
$resumenHtml = if ($Resumen.Count) { "<h2>Resumen para cambiar o sumar partes</h2><table class=`"f res`">$($Resumen.ToArray() -join '')</table>" } else { '' }

$css = @'
body{font:15px/1.5 "Segoe UI",system-ui,sans-serif;color:#1a1a1a;background:#fff;margin:0}
.w{max-width:860px;margin:0 auto;padding:32px 24px}
h1{font:600 30px "Segoe UI Variable Display","Segoe UI",sans-serif;margin:0}
.sub{color:#5c5c5c;margin:4px 0 22px}
h2{font-size:18px;margin:26px 0 8px;border-bottom:2px solid #005fb8;padding-bottom:4px}
table{width:100%;border-collapse:collapse}
th,td{text-align:left;padding:7px 8px;border-bottom:1px solid #e5e5e5;vertical-align:top}
.f th{width:26%;color:#5c5c5c;font-weight:600}
.t th{background:#f3f3f3}
h3{font:600 14px "Segoe UI",sans-serif;margin:14px 0 6px}
small{color:#5c5c5c}
.bat{display:flex;gap:20px;align-items:center}
.big{font:600 44px "Segoe UI Variable Display","Segoe UI",sans-serif}
.chart{width:100%;height:auto;margin-top:10px}.chart text{font-size:12px;fill:#5c5c5c}.chart .g{stroke:#e5e5e5}
.score b{font-size:22px;color:#005fb8}
.res{background:#f3f8fd;border-radius:8px}.res th{width:22%}.res small{display:block;margin-top:2px}
.pie{margin-top:30px;color:#5c5c5c;font-size:13px}
.marca{display:flex;align-items:center;gap:9px;margin-bottom:10px;font-weight:600;color:#3a4250}
.marca .logo{flex:none;border-radius:7px}
button{font:600 14px "Segoe UI",sans-serif;background:#005fb8;color:#fff;border:0;border-radius:4px;padding:9px 16px;cursor:pointer}
@media print{button{display:none}.w{padding:0}}
'@
$html = "<!DOCTYPE html><html lang=`"es`"><head><meta charset=`"utf-8`"><meta name=`"viewport`" content=`"width=device-width, initial-scale=1`"><title>Ficha técnica - $(HE $modelo)</title><style>$css</style></head><body><div class=`"w`">" +
    "<div class=`"marca`">$McKayLogoSvg McKay System</div><h1>Ficha técnica</h1><p class=`"sub`">$(HE $modelo) · generada el $(Get-Date -Format 'dd/MM/yyyy') con McKay System <button onclick=`"window.print()`">Imprimir o guardar como PDF</button></p>$resumenHtml" +
    (($Secciones.Keys | Where-Object { $Secciones[$_].Count -or $_ -eq 'Memoria RAM' } | ForEach-Object { "<h2>$(HE $_)</h2><table class=`"f`">$($Secciones[$_].ToArray() -join '')</table>" + $(if ($_ -eq 'Memoria RAM') { $ramHtml } else { '' }) }) -join '') + "$discosHtml$bateriaHtml$puntajeHtml" +
    "<p class=`"pie`">Datos leídos directamente del equipo. La salud de discos y batería es la que informan sus propios chips.</p></div></body></html>"

$dest = Join-Path $McKayDatos ('informes\Ficha_tecnica_{0:yyyy-MM-dd_HHmm}.html' -f (Get-Date))
[IO.File]::WriteAllText($dest, $html, (New-Object System.Text.UTF8Encoding($true)))
if ($env:MCKAY_SIN_ABRIR -ne '1') { try { Start-Process $dest } catch {} }
else { try { $copia = Join-Path $env:MCKAY_SIN_ABRIR_DIR 'ficha.html'; if ($env:MCKAY_SIN_ABRIR_DIR) { New-Item -ItemType Directory $env:MCKAY_SIN_ABRIR_DIR -Force | Out-Null; Copy-Item $dest $copia -Force } } catch {} }   # las pruebas automáticas no abren el navegador
Write-McKayLog 'Ficha técnica' "Generada: $dest"
Set-Resumen -Titulo 'Ficha técnica lista' -Texto "Se abrió en el navegador. Desde ahí la podés imprimir o guardar como PDF con el botón de arriba.`nQuedó guardada en: $dest"
