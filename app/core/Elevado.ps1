#requires -version 5.1
<#
    MCKAY SYSTEM - Ayudante con permisos de administrador
    ----------------------------------------------------
    La ventana de McKay System se abre SIN permisos. Cuando algo los necesita
    (aplicar cambios, o revisar cosas que Windows solo muestra a un
    administrador), la ventana lanza este script con "Ejecutar como
    administrador" (Windows pide permiso una sola vez) y le va pasando los
    pedidos en una carpeta temporal, numerados:
        pedido.N.json     módulo, modo, ids y desmarcados
    Por cada pedido este script corre el módulo y va dejando:
        log.N.txt         las líneas del detalle técnico
        estado.N.json     paso actual (para la barra de progreso)
        resultado.N.json  resumen, ítems, fase y error
        fin.N             listo
    Si la ventana deja un archivo "cancelar.N", corta lo que esté haciendo.
    Después de cada pedido espera el siguiente, así Windows no vuelve a pedir
    permiso para analizar y después limpiar. Se cierra solo cuando la ventana
    deja un archivo "salir", cuando la ventana se cierra, o si pasan 10 minutos
    sin pedidos. "latido" se renueva todo el tiempo: la ventana lo usa para
    saber si este ayudante sigue vivo.
    Solo corre módulos de la propia carpeta de la app (modules\*.ps1).
#>
param([Parameter(Mandatory)][string]$Dir, [int]$Padre = 0)
$ErrorActionPreference = 'SilentlyContinue'
$utf8 = New-Object System.Text.UTF8Encoding($false)
$AppDir = Split-Path -Parent $PSScriptRoot
$EsperaMax = 600
function Write-Archivo { param([string]$Nombre, [string]$Texto) try { [IO.File]::WriteAllText((Join-Path $Dir $Nombre), $Texto, $utf8) } catch {} }
function Latir { Write-Archivo 'latido' ([string][DateTime]::UtcNow.Ticks) }

function Servir-Pedido { param([int]$N)
    try {
        $ped = Get-Content (Join-Path $Dir "pedido.$N.json") -Raw -Encoding UTF8 | ConvertFrom-Json
        $ruta = [IO.Path]::GetFullPath("$($ped.Ruta)")
        $mods = (Join-Path $AppDir 'modules').TrimEnd('\') + '\'
        if (-not $ruta.StartsWith($mods, [StringComparison]::OrdinalIgnoreCase) -or $ruta -notlike '*.ps1' -or -not (Test-Path -LiteralPath $ruta)) { throw 'El pedido no es de un módulo de McKay System.' }
        $sync = [hashtable]::Synchronized(@{
            Log = New-Object 'System.Collections.Concurrent.ConcurrentQueue[string]'
            Paso = 0; Total = 1; Estado = 'Preparando'; Modo = "$($ped.Modo)"
            Items = $null; Resumen = $null; Error = $null; Terminado = $false; Cancelado = $false; PidExterno = 0; Fase = ''
        })
        $iss = [initialsessionstate]::CreateDefault(); $iss.ExecutionPolicy = 'Bypass'
        $rs = [runspacefactory]::CreateRunspace($iss); $rs.ApartmentState = 'STA'; $rs.Open()
        $ps = [powershell]::Create(); $ps.Runspace = $rs
        [void]$ps.AddScript({
            param($Ruta, $Modo, $Ids, $Desm, $Sync)
            try { [Threading.Thread]::CurrentThread.CurrentCulture = [Globalization.CultureInfo]::GetCultureInfo('es-AR') } catch {}
            try { & $Ruta -Modo $Modo -Ids $Ids -Desmarcados $Desm -Sync $Sync | Out-Null }
            catch { $Sync.Error = '{0} | {1}' -f $_.Exception.Message, ("$($_.InvocationInfo.PositionMessage)" -replace '\s+', ' ') }
            finally { $Sync.Terminado = $true }
        })
        [void]$ps.AddArgument($ruta); [void]$ps.AddArgument("$($ped.Modo)")
        [void]$ps.AddArgument([string[]]@($ped.Ids | Where-Object { $_ })); [void]$ps.AddArgument([string[]]@($ped.Desmarcados | Where-Object { $_ }))
        [void]$ps.AddArgument($sync)
        $h = $ps.BeginInvoke()
        $log = Join-Path $Dir "log.$N.txt"
        $vaciar = {
            $l = $null; $sb = New-Object System.Text.StringBuilder
            while ($sync.Log.TryDequeue([ref]$l)) { [void]$sb.AppendLine($l) }
            if ($sb.Length) { [IO.File]::AppendAllText($log, $sb.ToString(), $utf8) }
            Write-Archivo "estado.$N.json" (ConvertTo-Json @{ Paso = $sync.Paso; Total = $sync.Total; Estado = "$($sync.Estado)" } -Compress)
        }
        $cortado = $false
        while (-not $h.IsCompleted) {
            Latir
            & $vaciar
            if (-not $cortado -and (Test-Path (Join-Path $Dir "cancelar.$N"))) {
                $cortado = $true; $sync.Cancelado = $true
                if ([int]$sync.PidExterno) { Stop-Process -Id ([int]$sync.PidExterno) -Force -ErrorAction SilentlyContinue }
                [void]$ps.BeginStop($null, $null)
            }
            Start-Sleep -Milliseconds 300
        }
        try { [void]$ps.EndInvoke($h) } catch {}
        & $vaciar
        Write-Archivo "resultado.$N.json" (ConvertTo-Json @{ Resumen = $sync.Resumen; Items = @($sync.Items); Fase = "$($sync.Fase)"; Error = $sync.Error; Cancelado = $cortado } -Depth 6)
        try { $ps.Dispose(); $rs.Close() } catch {}
    } catch {
        Write-Archivo "resultado.$N.json" (ConvertTo-Json @{ Error = "El ayudante con permisos falló: $($_.Exception.Message)" } -Compress)
    }
    Write-Archivo "fin.$N" 'ok'
}

# Si Windows lo abrió sin permisos (control de cuentas apagado en una cuenta común), avisa y se va:
# la ventana le dice a la persona que abra McKay System como administrador
$yo = New-Object Security.Principal.WindowsPrincipal([Security.Principal.WindowsIdentity]::GetCurrent())
if (-not $yo.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) { Write-Archivo 'sin_permisos' '1'; exit 3 }

Latir
$n = 0
try {
    while ($true) {
        $n++
        $pedido = Join-Path $Dir "pedido.$n.json"
        $quieto = [Diagnostics.Stopwatch]::StartNew()
        while (-not (Test-Path -LiteralPath $pedido)) {
            Latir
            if (Test-Path -LiteralPath (Join-Path $Dir 'salir')) { break }
            if ($Padre -and -not (Get-Process -Id $Padre -ErrorAction SilentlyContinue)) { break }
            if ($quieto.Elapsed.TotalSeconds -gt $EsperaMax) { break }
            Start-Sleep -Milliseconds 300
        }
        if (-not (Test-Path -LiteralPath $pedido)) { break }
        Servir-Pedido $n
    }
}
finally {
    Start-Sleep -Milliseconds 1500
    Remove-Item -LiteralPath $Dir -Recurse -Force -ErrorAction SilentlyContinue
}
