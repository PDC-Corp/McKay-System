#requires -version 5.1
# MCKAY SYSTEM - Inicio: en vivo, sugerencia, protección, último mantenimiento y qué cambió
# Se carga con punto (dot-source) desde McKaySystem.ps1: usa sus variables y controles.

# =====================================================================
#  INICIO EN VIVO: procesador, RAM, internet, encendida, batería, lo que
#  más consume, protección y salud del disco. Lo mide un runspace aparte
#  (para no trabar la ventana) y un temporizador de 2 s lo muestra.
# =====================================================================
# Lectura y escritura de cada programa (para la columna Disco)
try { Add-Type -TypeDefinition @'
using System;
using System.Runtime.InteropServices;
namespace McKay {
    public static class ProcIo {
        [StructLayout(LayoutKind.Sequential)]
        struct IO_COUNTERS { public ulong ReadOps; public ulong WriteOps; public ulong OtherOps; public ulong ReadBytes; public ulong WriteBytes; public ulong OtherBytes; }
        [DllImport("kernel32.dll", SetLastError = true)] static extern IntPtr OpenProcess(uint acceso, bool heredar, int pid);
        [DllImport("kernel32.dll", SetLastError = true)] static extern bool GetProcessIoCounters(IntPtr h, out IO_COUNTERS c);
        [DllImport("kernel32.dll", SetLastError = true)] static extern bool CloseHandle(IntPtr h);
        // Bytes leídos + escritos desde que arrancó el proceso (lo que el Administrador de tareas usa para "Disco"); -1 si no se puede leer
        public static double Bytes(int pid) {
            IntPtr h = OpenProcess(0x1000, false, pid);
            if (h == IntPtr.Zero) return -1;
            try { IO_COUNTERS c; if (!GetProcessIoCounters(h, out c)) return -1; return (double)c.ReadBytes + (double)c.WriteBytes; }
            finally { CloseHandle(h); }
        }
    }
}
'@ } catch {}
$script:Vivo = [hashtable]::Synchronized(@{ Activo = $true; Fin = $false; Cpu = -1; RamUsada = 0.0; RamTotal = 0.0; Dsk = -1; DskBytes = -1.0; Baja = -1.0; Sube = -1.0; Arranque = $null; Top = @(); Prot = $null; ProtVer = 0; Disco = $null })
# Últimas 30 mediciones (1 minuto) para los gráficos chicos de Procesador, Memoria y Disco
$script:VivoHist = @{ Cpu = New-Object System.Collections.Generic.List[double]; Ram = New-Object System.Collections.Generic.List[double]; Dsk = New-Object System.Collections.Generic.List[double] }
$script:VivoOrden = 'Ram'
$script:VivoScript = {
    param($V)
    $ErrorActionPreference = 'SilentlyContinue'
    $nucleos = [math]::Max(1, [Environment]::ProcessorCount)
    $prevNet = $null; $prevT = $null; $prevCpu = @{}; $prevIo = @{}; $prevCpuT = $null; $vuelta = 0; $desc = @{}
    $hayIo = [bool]('McKay.ProcIo' -as [type])
    while (-not $V.Fin) {
        if (-not $V.Activo) { Start-Sleep -Milliseconds 700; continue }
        try { $V.Cpu = [int](Get-CimInstance Win32_PerfFormattedData_PerfOS_Processor -Filter "Name='_Total'" -ErrorAction Stop).PercentProcessorTime } catch {}
        # Disco: qué parte del tiempo está trabajando (lo mismo que muestra el Administrador de tareas) y cuánto mueve
        try {
            $pd = Get-CimInstance Win32_PerfFormattedData_PerfDisk_PhysicalDisk -Filter "Name='_Total'" -ErrorAction Stop
            $V.Dsk = [int][math]::Max(0, [math]::Min(100, 100 - [double]$pd.PercentIdleTime)); $V.DskBytes = [double]$pd.DiskBytesPersec
        } catch {}
        try {
            $os = Get-CimInstance Win32_OperatingSystem -ErrorAction Stop
            $V.RamTotal = [double]$os.TotalVisibleMemorySize * 1024; $V.RamUsada = $V.RamTotal - [double]$os.FreePhysicalMemory * 1024
            if (-not $V.Arranque) { $V.Arranque = $os.LastBootUpTime }
        } catch {}
        try {
            $rx = 0.0; $tx = 0.0
            foreach ($n in [System.Net.NetworkInformation.NetworkInterface]::GetAllNetworkInterfaces()) {
                if ("$($n.OperationalStatus)" -ne 'Up' -or "$($n.NetworkInterfaceType)" -match 'Loopback|Tunnel') { continue }
                $st = $n.GetIPv4Statistics(); $rx += [double]$st.BytesReceived; $tx += [double]$st.BytesSent
            }
            $ahora = [DateTime]::UtcNow
            if ($prevNet) { $dt = ($ahora - $prevT).TotalSeconds; if ($dt -gt 0) { $V.Baja = [math]::Max([double]0, ($rx - $prevNet[0]) * 8 / $dt); $V.Sube = [math]::Max([double]0, ($tx - $prevNet[1]) * 8 / $dt) } }
            $prevNet = @($rx, $tx); $prevT = $ahora
        } catch {}
        # Lo que más consume (cada 4 s): RAM sumada por programa y % de procesador entre dos mediciones
        if ($vuelta % 2 -eq 0) {
            try {
                $ahora = [DateTime]::UtcNow
                $g = @{}
                foreach ($pr in [System.Diagnostics.Process]::GetProcesses()) {
                    if ($pr.Id -eq $PID -or $pr.Id -le 4 -or $pr.ProcessName -in 'Idle', 'System', 'Registry', 'Memory Compression', 'svchost', 'csrss', 'dwm', 'lsass', 'services', 'wininit', 'smss', 'fontdrvhost') { continue }
                    $k = $pr.ProcessName
                    if (-not $g.ContainsKey($k)) { $g[$k] = @{ Ram = 0.0; Cpu = 0.0; Io = 0.0; N = 0; Ruta = '' } }
                    $g[$k].Ram += [double]$pr.WorkingSet64; $g[$k].N++
                    if ($hayIo) { $io = [McKay.ProcIo]::Bytes($pr.Id); if ($io -ge 0) { $g[$k].Io += $io } }
                    try { $g[$k].Cpu += $pr.TotalProcessorTime.TotalSeconds } catch {}
                    if (-not $g[$k].Ruta -and -not $desc.ContainsKey($k)) { try { $g[$k].Ruta = $pr.MainModule.FileName } catch {} }
                }
                $dt = if ($prevCpuT) { ($ahora - $prevCpuT).TotalSeconds } else { 0 }
                $lista = foreach ($k in $g.Keys) {
                    $pc = if ($dt -gt 0 -and $prevCpu.ContainsKey($k)) { [math]::Max([double]0, ($g[$k].Cpu - $prevCpu[$k]) / $dt / $nucleos * 100) } else { 0.0 }
                    $ds = if ($dt -gt 0 -and $prevIo.ContainsKey($k)) { [math]::Max([double]0, ($g[$k].Io - $prevIo[$k]) / $dt) } else { 0.0 }
                    if (-not $desc.ContainsKey($k)) {
                        $d = ''
                        if ($g[$k].Ruta) { try { $d = "$([Diagnostics.FileVersionInfo]::GetVersionInfo($g[$k].Ruta).FileDescription)".Trim() } catch {} }
                        $desc[$k] = if ($d -and $d.Length -le 40) { $d } else { $k }
                    }
                    [pscustomobject]@{ Nombre = $desc[$k]; Ram = $g[$k].Ram; Cpu = $pc; Disco = $ds; N = $g[$k].N }
                }
                $prevCpu = @{}; $prevIo = @{}; foreach ($k in $g.Keys) { $prevCpu[$k] = $g[$k].Cpu; $prevIo[$k] = $g[$k].Io }; $prevCpuT = $ahora
                # Se guardan los que más gastan en cada cosa; la pantalla elige el orden
                $V.Top = @(@($lista | Sort-Object Ram -Descending | Select-Object -First 8) + @($lista | Sort-Object Cpu -Descending | Select-Object -First 8) + @($lista | Sort-Object Disco -Descending | Select-Object -First 8) | Sort-Object Nombre -Unique)
            } catch {}
        }
        # Protección y salud del disco: al empezar y cada 5 minutos
        if ($vuelta % 150 -eq 0) {
            try {
                $p = @{ Rt = $null; Edad = $null; OtroAV = ''; Firewall = $null; Reinicio = $false }
                try { $mp = Get-MpComputerStatus -ErrorAction Stop; if ("$($mp.AMRunningMode)" -match 'Normal|^$') { $p.Rt = [bool]$mp.RealTimeProtectionEnabled; $p.Edad = [int]$mp.AntivirusSignatureAge } } catch {}
                try { $p.OtroAV = (@(Get-CimInstance -Namespace root/SecurityCenter2 -ClassName AntiVirusProduct -ErrorAction Stop | Where-Object { "$($_.displayName)" -notmatch 'Defender' } | ForEach-Object { "$($_.displayName)" }) -join ', ') } catch {}
                try { $perf = @(Get-NetFirewallProfile -ErrorAction Stop); $p.Firewall = (@($perf | Where-Object { "$($_.Enabled)" -eq 'True' }).Count -eq $perf.Count) } catch {}
                $p.Reinicio = (Test-Path 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\WindowsUpdate\Auto Update\RebootRequired') -or (Test-Path 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Component Based Servicing\RebootPending')
                $V.Prot = [pscustomobject]$p
            } catch {}
            try {
                $part = Get-Partition -DriveLetter ($env:SystemDrive.TrimEnd(':')) -ErrorAction Stop
                $pd = Get-PhysicalDisk -ErrorAction Stop | Where-Object { "$($_.DeviceId)" -eq "$($part.DiskNumber)" } | Select-Object -First 1
                $rc = $null; try { $rc = $pd | Get-StorageReliabilityCounter -ErrorAction Stop } catch {}
                $V.Disco = [pscustomobject]@{ Salud = "$($pd.HealthStatus)"; Tipo = "$($pd.MediaType)"; Bus = "$($pd.BusType)"; Desgaste = $(if ($rc) { $rc.Wear } else { $null }); Temp = $(if ($rc) { $rc.Temperature } else { $null }) }
            } catch {}
            $V.ProtVer++
        }
        $vuelta++
        Start-Sleep -Milliseconds 2000
    }
}
function Start-Vivo {
    try {
        $rs = [runspacefactory]::CreateRunspace(); $rs.ApartmentState = 'MTA'; $rs.Open()
        $ps = [powershell]::Create(); $ps.Runspace = $rs
        [void]$ps.AddScript($script:VivoScript).AddArgument($script:Vivo)
        $script:VivoPS = $ps; [void]$ps.BeginInvoke()
    } catch {}
    $t = New-Object System.Windows.Threading.DispatcherTimer
    $t.Interval = [TimeSpan]::FromSeconds(2)
    $t.Add_Tick({ Update-Vivo })
    $script:VivoTimer = $t; $t.Start()
}
function Format-Velocidad { param([double]$Bits)
    if ($Bits -lt 0) { return '…' }
    if ($Bits -ge 1e6) { [string]::Format($McKayEs, '{0:N1} Mb/s', $Bits / 1e6) } else { [string]::Format($McKayEs, '{0:N0} kb/s', $Bits / 1e3) }
}
# Gráfico chico del último minuto: agrega la medición y redibuja la línea (verde, ámbar o rojo según el valor actual)
function Set-GraficoVivo { param([string]$K, [double]$Pct)
    $h = $script:VivoHist[$K]
    $h.Add([math]::Max([double]0, [math]::Min([double]100, $Pct))); while ($h.Count -gt 30) { $h.RemoveAt(0) }
    Show-GraficoVivo $K
}
function Show-GraficoVivo { param([string]$K)
    $h = $script:VivoHist[$K]; if (-not $h.Count) { return }
    $Pct = $h[$h.Count - 1]
    $gr = Get-Variable -Name "grVivo$K" -ValueOnly; $pl = Get-Variable -Name "plVivo$K" -ValueOnly; $pg = Get-Variable -Name "pgVivo$K" -ValueOnly
    $w = [double]$gr.ActualWidth; $alto = [double]$gr.ActualHeight
    if ($w -le 0 -or $alto -le 0) { return }
    $paso = $w / 29
    $linea = New-Object System.Windows.Media.PointCollection
    $area = New-Object System.Windows.Media.PointCollection
    $x0 = $w - ($h.Count - 1) * $paso
    $area.Add((New-Object System.Windows.Point($x0, $alto)))
    for ($i = 0; $i -lt $h.Count; $i++) {
        $pt = New-Object System.Windows.Point(($x0 + $i * $paso), (($alto - 2) - $h[$i] / 100 * ($alto - 4) + 1))
        $linea.Add($pt); $area.Add($pt)
    }
    $area.Add((New-Object System.Windows.Point($w, $alto)))
    $pl.Points = $linea; $pg.Points = $area
    $col = Pincel $(if ($Pct -ge 90) { $Pal.BAD } elseif ($Pct -ge 75) { $Pal.WARN } else { $Pal.OK })
    $pl.Stroke = $col; $pg.Fill = $col
}
# Fondo de una celda de la tabla: más amarillo cuanto más gasta (como el Administrador de tareas)
function Get-CalorVivo { param([double]$Nivel)
    $n = [math]::Max([double]0, [math]::Min([double]1, $Nivel))
    if ($n -lt 0.05) { return [System.Windows.Media.Brushes]::Transparent }
    $c = Pincel $Pal.WARN; $c = $c.Clone(); $c.Opacity = 0.07 + 0.23 * $n; $c.Freeze(); $c
}
function Update-TopProc {
    $V = $script:Vivo; $todos = @($V.Top)
    if (-not $todos.Count) { return }
    $orden = $script:VivoOrden
    $top = @($todos | Sort-Object $orden -Descending | Select-Object -First 5)
    $ramT = if ($V.RamTotal -gt 0) { $V.RamTotal } else { 8GB }
    $lstTopProc.ItemsSource = Convert-ListaIdioma @($top | ForEach-Object {
        [pscustomobject]@{
            Nombre = "$($_.Nombre)"; Cant = $(if ($_.N -gt 1) { "($($_.N))" } else { '' })
            TCpu = [string]::Format($McKayEs, '{0:N0} %', $_.Cpu); FCpu = Get-CalorVivo ($_.Cpu / 40)
            TRam = Format-Bytes $_.Ram; FRam = Get-CalorVivo ($_.Ram / ($ramT * 0.2))
            TDisco = $(if ($_.Disco -ge 1MB) { [string]::Format($McKayEs, '{0:N1} MB/s', $_.Disco / 1MB) } elseif ($_.Disco -ge 1KB) { [string]::Format($McKayEs, '{0:N0} KB/s', $_.Disco / 1KB) } else { '0 MB/s' }); FDisco = Get-CalorVivo ($_.Disco / 20MB)
        }
    })
    $txtTopProc.Visibility = 'Collapsed'
    foreach ($k in 'Cpu', 'Ram', 'Disco') {
        $btn = Get-Variable -Name "btnVivoOrd$k" -ValueOnly
        $nom = @{ Cpu = 'Procesador'; Ram = 'Memoria'; Disco = 'Disco' }[$k]
        $btn.Content = Tr $(if ($k -eq $orden) { "$nom ▾" } else { $nom })
        $btn.FontWeight = if ($k -eq $orden) { 'SemiBold' } else { 'Normal' }
    }
}
foreach ($k in 'Cpu', 'Ram', 'Dsk') { (Get-Variable -Name "grVivo$k" -ValueOnly).Tag = $k; (Get-Variable -Name "grVivo$k" -ValueOnly).Add_SizeChanged({ param($s, $e) Show-GraficoVivo "$($s.Tag)" }) }
foreach ($k in 'Cpu', 'Ram', 'Disco') { (Get-Variable -Name "btnVivoOrd$k" -ValueOnly).Add_Click({ param($s, $e) $script:VivoOrden = "$($s.Tag)"; Update-TopProc }) }
$btnVivoTaskmgr.Add_Click({ try { Start-Process taskmgr.exe } catch {} })
function Update-Vivo {
    $V = $script:Vivo
    $V.Activo = ($pgInicio.Visibility -eq 'Visible' -and $Win.WindowState -ne 'Minimized')
    if (-not $V.Activo) { return }
    if ($V.Cpu -ge 0) { $txtVivoCpu.Text = Tr ("$($V.Cpu) %"); $txtVivoCpuSub.Text = Tr ('último minuto'); Set-GraficoVivo 'Cpu' $V.Cpu }
    if ($V.RamTotal -gt 0) {
        $pRam = 100 * $V.RamUsada / $V.RamTotal
        $txtVivoRam.Text = Tr ([string]::Format($McKayEs, '{0:N1} de {1:N0} GB', $V.RamUsada / 1GB, $V.RamTotal / 1GB))
        $txtVivoRamSub.Text = Tr ([string]::Format($McKayEs, '{0:N0} % en uso', $pRam))
        Set-GraficoVivo 'Ram' $pRam
    }
    if ($V.Dsk -ge 0) {
        $txtVivoDsk.Text = Tr ("$($V.Dsk) %")
        $txtVivoDskSub.Text = Tr $(if ($V.DskBytes -ge 1MB) { [string]::Format($McKayEs, '{0:N1} MB/s', $V.DskBytes / 1MB) } else { 'tranquilo' })
        Set-GraficoVivo 'Dsk' $V.Dsk
    }
    $txtVivoRed.Text = Tr ("↓ $(Format-Velocidad $V.Baja)"); $txtVivoRedSub.Text = Tr ("↑ $(Format-Velocidad $V.Sube)")
    if ($V.Arranque) {
        $up = (Get-Date) - [datetime]$V.Arranque
        $txtVivoUp.Text = Tr $(if ($up.TotalDays -ge 1) { Plural ([math]::Floor($up.TotalDays)) 'día' 'días' } elseif ($up.TotalHours -ge 1) { Plural ([math]::Floor($up.TotalHours)) 'hora' 'horas' } else { "$([math]::Max(1, [math]::Floor($up.TotalMinutes))) min" })
        $txtVivoUpSub.Text = Tr $(if ($up.TotalDays -ge 7) { 'conviene reiniciar' } else { 'desde el último reinicio' })
        $txtVivoUpSub.Foreground = Pincel $(if ($up.TotalDays -ge 7) { $Pal.WARN } else { $Pal.MUTE })
        $script:DiasEncendida = $up.TotalDays
    }
    try {
        $pw = [System.Windows.Forms.SystemInformation]::PowerStatus
        if ([int]($pw.BatteryChargeStatus -band [System.Windows.Forms.BatteryChargeStatus]::NoSystemBattery) -ne 0 -or "$($pw.BatteryChargeStatus)" -eq 'Unknown') { $ccVivoBat.Visibility = 'Collapsed' }
        else {
            $ccVivoBat.Visibility = 'Visible'
            $pct = [int][math]::Round($pw.BatteryLifePercent * 100)
            $txtVivoBat.Text = Tr ("$pct %")
            $txtVivoBatSub.Text = if ("$($pw.PowerLineStatus)" -eq 'Online') { if ($pct -ge 99) { 'enchufada, completa' } else { 'cargando' } }
                elseif ($pw.BatteryLifeRemaining -gt 0) { $m = [int]($pw.BatteryLifeRemaining / 60); "quedan ~$(if ($m -ge 60) { "$([math]::Floor($m / 60)) h $($m % 60) min" } else { "$m min" })" }
                else { 'a batería' }
            $txtVivoBatSub.Text = Tr ([string]$txtVivoBatSub.Text)
        }
    } catch { $ccVivoBat.Visibility = 'Collapsed' }
    Update-TopProc
    if ($V.ProtVer -ne $script:ProtVista) { $script:ProtVista = $V.ProtVer; Update-Proteccion; Update-DiscoSalud; Update-Sugerencia }
}
function Update-Proteccion {
    $p = $script:Vivo.Prot
    if (-not $p) { return }
    $filas = New-Object System.Collections.Generic.List[object]
    $mal = $false
    function Fila { param($T, $S, [string]$Estado) $filas.Add([pscustomobject]@{ Texto = $T; Sub = $S; SubVis = $(if ($S) { 'Visible' } else { 'Collapsed' }); Color = (Pincel $(switch ($Estado) { 'ok' { $Pal.OK } 'mal' { $Pal.BAD } 'rev' { $Pal.WARN } default { $Pal.SOFT } })); Valor = ''; ColorValor = (Pincel $Pal.MUTE) }) }
    if ($null -ne $p.Rt) {
        if ($p.Rt) { Fila 'Antivirus activo (Microsoft Defender)' $(if ($null -ne $p.Edad -and $p.Edad -gt 3) { "La lista de virus tiene $($p.Edad) días: conviene actualizarla." } else { 'Lista de virus al día.' }) $(if ($null -ne $p.Edad -and $p.Edad -gt 3) { 'rev' } else { 'ok' }); if ($p.Edad -gt 3) { $mal = $true } }
        else { Fila 'La protección en tiempo real está apagada' 'Defender no está revisando lo que abrís.' 'mal'; $mal = $true }
    } elseif ($p.OtroAV) { Fila "Antivirus activo: $($p.OtroAV)" 'Defender queda en espera porque usás otro antivirus.' 'ok' }
    else { Fila 'No se pudo ver el estado del antivirus' '' 'info' }
    if ($null -ne $p.Firewall) { if ($p.Firewall) { Fila 'Firewall activado' '' 'ok' } else { Fila 'El firewall está apagado en alguna red' '' 'mal'; $mal = $true } }
    if ($p.Reinicio) { Fila 'Windows necesita reiniciar' 'Para terminar de instalar actualizaciones.' 'rev' } else { Fila 'Sin reinicios pendientes' '' 'ok' }
    $lstProteccion.ItemsSource = Convert-ListaIdioma $filas.ToArray()
    $btnProteccion.Visibility = if ($mal) { 'Visible' } else { 'Collapsed' }
}
function Update-DiscoSalud {
    $d = $script:Vivo.Disco
    if (-not $d) { $txtDiscoSalud.Visibility = 'Collapsed'; return }
    $partes = @()
    $tipo = if ($d.Bus -eq 'NVMe') { 'SSD NVMe' } elseif ($d.Tipo -eq 'SSD') { 'SSD' } elseif ($d.Tipo -eq 'HDD') { 'Disco rígido' } else { 'Disco' }
    $salud = switch ($d.Salud) { 'Healthy' { 'salud buena' } 'Warning' { 'salud: revisar' } 'Unhealthy' { 'salud: falla' } default { '' } }
    $partes += "$tipo$(if ($salud) { ", $salud" })"
    if ($null -ne $d.Desgaste -and $d.Tipo -eq 'SSD' -or $d.Bus -eq 'NVMe') { if ($null -ne $d.Desgaste) { $partes += "desgaste $($d.Desgaste) %" } }
    if ($d.Temp -gt 0) { $partes += "$($d.Temp) °C" }
    $txtDiscoSalud.Text = Tr ($partes -join ' · ')
    $txtDiscoSalud.Foreground = Pincel $(if ($d.Salud -eq 'Unhealthy') { $Pal.BAD } elseif ($d.Salud -eq 'Warning' -or $d.Desgaste -ge 80) { $Pal.WARN } else { $Pal.MUTE })
    $txtDiscoSalud.Visibility = 'Visible'
}
# Lo último que hizo cada sección (sale del registro de acciones)
function Get-UltimasAcciones {
    $res = New-Object System.Collections.Generic.List[object]
    $lineas = @()
    foreach ($a in @(Get-ChildItem (Join-Path $McKayDatos 'logs') -Filter '*.log' -ErrorAction SilentlyContinue | Sort-Object Name -Descending | Select-Object -First 3)) { $lineas += @(Get-Content $a.FullName -Encoding UTF8 -ErrorAction SilentlyContinue) }
    $buscar = @(
        @('Limpieza', '[Limpiar] Liberaste', 'Limpiar'),
        @('Optimización', '[Optimizar] Ejecutar iniciado', 'Optimizar'),
        @('Actualización de programas', '[Actualizar] Ejecutar iniciado', 'Actualizar'),
        @('Revisión de seguridad', '[Seguridad] Análisis', 'Seguridad')
    )
    foreach ($b in $buscar) {
        $l = @($lineas | Where-Object { $_.Contains($b[1]) } | Sort-Object | Select-Object -Last 1)
        $fecha = $null
        if ($l.Count) { try { $fecha = [datetime]::ParseExact($l[0].Substring(0, 19), 'yyyy-MM-dd HH:mm:ss', $Inv) } catch {} }
        if ($fecha) {
            $dias = ((Get-Date).Date - $fecha.Date).Days
            $cuando = if ($dias -eq 0) { 'hoy' } elseif ($dias -eq 1) { 'ayer' } elseif ($dias -lt 60) { "hace $dias días" } else { "hace $([math]::Floor($dias / 30)) meses" }
            $sub = if ($b[0] -eq 'Limpieza' -and $l[0] -match 'Liberaste ([\d\.,]+ [KMGT]?B)') { "liberó $($matches[1])" } else { '' }
            $res.Add([pscustomobject]@{ Texto = $b[0]; Sub = $sub; SubVis = $(if ($sub) { 'Visible' } else { 'Collapsed' }); Valor = $cuando; Dias = $dias; Color = (Pincel $(if ($dias -gt 45) { $Pal.WARN } else { $Pal.OK })); ColorValor = (Pincel $(if ($dias -gt 45) { $Pal.WARN } else { $Pal.MUTE })) })
        } else {
            $res.Add([pscustomobject]@{ Texto = $b[0]; Sub = 'todavía no la hiciste en esta PC'; SubVis = 'Visible'; Valor = ''; Dias = 9999; Color = (Pincel $Pal.SOFT); ColorValor = (Pincel $Pal.MUTE) })
        }
    }
    $res.ToArray()
}
# Qué cambió entre los dos últimos diagnósticos
function Update-Cambios { param($Hist)
    $filas = New-Object System.Collections.Generic.List[object]
    if (@($Hist).Count -ge 2) {
        $a = $Hist[1]; $b = $Hist[0]
        $antes = @{}; foreach ($c in @($a.Categorias | Where-Object { $_ })) { $antes["$($c.Nombre)"] = [int]$c.Valor }
        foreach ($c in @($b.Categorias | Where-Object { $_ })) {
            $n = "$($c.Nombre)"; if (-not $antes.ContainsKey($n)) { continue }
            $d = [int]$c.Valor - $antes[$n]
            if ($d -ne 0) { $filas.Add([pscustomobject]@{ Texto = $n; Sub = ''; SubVis = 'Collapsed'; Valor = "$($antes[$n]) → $([int]$c.Valor) $(if ($d -gt 0) { '↑' } else { '↓' })"; Color = (Pincel $(if ($d -gt 0) { $Pal.OK } else { $Pal.WARN })); ColorValor = (Pincel $(if ($d -gt 0) { $Pal.OK } else { $Pal.WARN })) }) }
        }
        $pa = @($a.Prioridades | Where-Object { $_ } | ForEach-Object { "$($_.Componente)" })
        $pb = @($b.Prioridades | Where-Object { $_ } | ForEach-Object { "$($_.Componente)" })
        foreach ($x in @($pa | Where-Object { $_ -notin $pb } | Select-Object -First 2)) { $filas.Add([pscustomobject]@{ Texto = "Se arregló: $x"; Sub = ''; SubVis = 'Collapsed'; Valor = '✓'; Color = (Pincel $Pal.OK); ColorValor = (Pincel $Pal.OK) }) }
        foreach ($x in @($pb | Where-Object { $_ -notin $pa } | Select-Object -First 2)) { $filas.Add([pscustomobject]@{ Texto = "Nuevo: $x"; Sub = ''; SubVis = 'Collapsed'; Valor = 'revisar'; Color = (Pincel $Pal.WARN); ColorValor = (Pincel $Pal.WARN) }) }
    }
    $lstCambios.ItemsSource = Convert-ListaIdioma @($filas | Select-Object -First 5)
    $txtCambiosTit.Visibility = if ($filas.Count) { 'Visible' } else { 'Collapsed' }
}
# Una sola sugerencia, la más útil para hacer ahora
# La batería gastada pasó a ser solo un dato (2.0.2): diagnósticos viejos que la marcaban como alarma no la muestran
function Get-PriosVigentes { param($H) @($H.Prioridades | Where-Object { $_ -and -not ("$($_.Componente)" -eq 'Batería' -and "$($_.Nivel)" -in 'FALLA', 'REVISAR') }) }
function Update-Sugerencia {
    $hist = @(Get-Historial -Max 1)
    $prios = if ($hist.Count) { @(Get-PriosVigentes $hist[0]) } else { @() }
    $sug = $null; $script:SugComp = ''
    $falla = $prios | Where-Object { "$($_.Nivel)" -eq 'FALLA' } | Select-Object -First 1
    $p = $script:Vivo.Prot
    $libre = 1.0; try { $di = New-Object System.IO.DriveInfo ($env:SystemDrive.TrimEnd(':')); $libre = $di.AvailableFreeSpace / [double]$di.TotalSize } catch {}
    $ult = @(Get-UltimasAcciones)
    $limp = $ult | Where-Object { $_.Texto -eq 'Limpieza' } | Select-Object -First 1
    if ($falla) {
        $h = New-Hallazgo $falla
        $sug = @('mal', 'E7BA', "$($falla.Componente)", "$($falla.Detalle)", $h.Boton, "hallazgo:$($h.Destino)")
        $script:SugComp = "$($falla.Componente)"
    } elseif ($p -and $p.Reinicio) {
        $sug = @('rev', 'E777', 'Windows necesita reiniciar', 'Hay actualizaciones esperando un reinicio para terminar de instalarse. Guardá lo que estés haciendo antes.', 'Reiniciar ahora', 'reiniciar')
    } elseif ($p -and ($p.Rt -eq $false -or $p.Firewall -eq $false)) {
        $sug = @('mal', 'EA18', 'Hay una protección de Windows apagada', 'El antivirus o el firewall no están funcionando del todo.', 'Ir a Seguridad', 'Seguridad')
    } elseif ($libre -lt 0.10) {
        $sug = @('rev', 'EDA2', "Te queda poco espacio en $env:SystemDrive", "Menos del 10 % libre: Windows se pone lento y no puede actualizarse.", 'Ver qué ocupa', 'Espacio')
    } elseif ($script:DiasEncendida -ge 7) {
        $sug = @('rev', 'E777', "Hace $([math]::Floor($script:DiasEncendida)) días que no reiniciás", 'Reiniciar (no apagar) libera memoria y termina actualizaciones pendientes.', 'Reiniciar ahora', 'reiniciar')
    } elseif (-not $hist.Count) {
        $sug = @('info', 'E95E', 'Todavía no analizaste esta PC', 'El diagnóstico tarda unos minutos y solo mira: no cambia nada.', 'Diagnosticar', 'diagnosticar')
    } elseif (((Get-Date) - (Get-FechaHist $hist[0])).TotalDays -gt 30) {
        $sug = @('info', 'E95E', "Hace $([math]::Floor(((Get-Date) - (Get-FechaHist $hist[0])).TotalDays)) días del último diagnóstico", 'Conviene repetirlo una vez por mes para ver cómo viene la PC.', 'Diagnosticar', 'diagnosticar')
    } elseif ($limp -and $limp.Dias -gt 30) {
        $sug = @('info', 'E74D', $(if ($limp.Dias -ge 9999) { 'Todavía no limpiaste esta PC' } else { "Hace $($limp.Dias) días que no limpiás" }), 'Temporales, cachés y restos de programas se van juntando solos.', 'Ir a Limpiar', 'Limpiar')
    } else {
        $rev = $prios | Where-Object { "$($_.Nivel)" -eq 'REVISAR' } | Select-Object -First 1
        if ($rev) { $h = New-Hallazgo $rev; $sug = @('rev', 'E7BA', "$($rev.Componente)", "$($rev.Detalle)", $h.Boton, "hallazgo:$($h.Destino)"); $script:SugComp = "$($rev.Componente)" }
    }
    if (-not $sug) {
        $sug = @('ok', 'E73E', 'Tu PC está en orden', 'No hay nada urgente para hacer. Si querés, el mantenimiento completo revisa todo junto.', 'Mantenimiento completo', 'Mantenimiento')
    }
    $tinta = switch ($sug[0]) { 'mal' { $Pal.BAD } 'rev' { $Pal.WARN } 'ok' { $Pal.OK } default { $Tonos.Azul[0] } }
    $fondo = switch ($sug[0]) { 'mal' { $Pal.BADT } 'rev' { $Pal.WARNT } 'ok' { $Pal.OKT } default { $Tonos.Azul[1] } }
    $bxSugerencia.BorderBrush = Pincel $tinta; $bdSugIco.Background = Pincel $fondo; $txtSugIco.Foreground = Pincel $tinta
    $txtSugIco.Text = Glifo $sug[1]; $txtSugTit.Text = Tr ($sug[2]); $txtSugSub.Text = Tr ($sug[3])
    $btnSugerencia.Content = Tr "$($sug[4])"; $btnSugerencia.Tag = $sug[5]
    # Con diagnóstico va en la columna derecha, debajo de "Tu último mantenimiento";
    # sin diagnóstico, abajo a la derecha de la página
    $destino = if (@($hist).Count) { $spInicioDer } else { $spInicio }
    if ($bxSugerencia.Parent -ne $destino) {
        try { [void]$bxSugerencia.Parent.Children.Remove($bxSugerencia); [void]$destino.Children.Add($bxSugerencia) } catch {}
    }
    $bxSugerencia.Width = if ($destino -eq $spInicio) { 292 } else { [double]::NaN }
    $bxSugerencia.HorizontalAlignment = if ($destino -eq $spInicio) { 'Right' } else { 'Stretch' }
    $bxSugerencia.Visibility = 'Visible'
}
function Get-FechaHist { param($H)
    $f = [datetime]::MinValue
    if ([datetime]::TryParse("$($H.Fecha)", $Inv, [Globalization.DateTimeStyles]::None, [ref]$f)) { return $f }
    return (Get-Date)
}
$btnSugerencia.Add_Click({
    $t = "$($this.Tag)"
    switch -Wildcard ($t) {
        'reiniciar' { Show-Dialogo -Titulo '¿Reiniciar la PC ahora?' -Texto 'Guardá lo que tengas abierto. Se reinicia enseguida.' -Si 'Reiniciar' -No 'Ahora no' -Icono 'E777' -Tono 'Ambar' -AlAceptar { Start-Process shutdown.exe -ArgumentList '/r /t 5' -WindowStyle Hidden } }
        'diagnosticar' { Go-To 'Diag' }
        'hallazgo:*' { $d = $t.Substring(9); if ($d -eq 'INFORME') { Open-Archivo $script:UltimoHtml } elseif ($d -like 'ms-settings:*') { Start-Process $d } else { Go-To $d } }
        default { Go-To $t }
    }
})
$btnProteccion.Add_Click({ Go-To 'Seguridad' })

