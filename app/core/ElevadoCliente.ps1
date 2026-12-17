#requires -version 5.1
<#
    MCKAY SYSTEM - Lado de la ventana del ayudante con permisos
    ----------------------------------------------------------
    Si ya hay un ayudante con permisos andando (core\Elevado.ps1), le manda el
    pedido y espera el resultado: Windows no vuelve a pedir permiso. Si no hay,
    lo lanza con "Ejecutar como administrador" (Windows pide permiso una vez).
    $Ses guarda la carpeta y el número de pedido entre un trabajo y el siguiente.
#>

# ¿El ayudante sigue vivo? Renueva el archivo "latido" varias veces por segundo.
function Test-AyudanteVivo { param([string]$Dir)
    if (-not $Dir) { return $false }
    $l = Join-Path $Dir 'latido'
    if (-not (Test-Path -LiteralPath $l)) { return $false }
    if (Test-Path -LiteralPath (Join-Path $Dir 'salir')) { return $false }
    try { return (((Get-Date) - (Get-Item -LiteralPath $l -Force).LastWriteTime).TotalSeconds -lt 6) } catch { return $false }
}

# Clave al azar para firmar los pedidos de esta sesión (el ayudante rechaza los que no la traen)
function New-ClaveAyudante { $b = New-Object byte[] 32; $r = New-Object System.Security.Cryptography.RNGCryptoServiceProvider; try { $r.GetBytes($b) } finally { $r.Dispose() }; [Convert]::ToBase64String($b) }
function Get-FirmaPedido { param([byte[]]$Datos, [string]$Clave)
    $h = New-Object System.Security.Cryptography.HMACSHA256 (,[Convert]::FromBase64String($Clave))
    try { [Convert]::ToBase64String($h.ComputeHash($Datos)) } finally { $h.Dispose() }
}
# Lanza el ayudante con permisos. Devuelve el proceso.
function Start-AyudanteConPermisos { param([string]$Ayudante, [string]$Dir, [int]$Padre, [string]$Clave)
    $exeApp = Join-Path (Split-Path -Parent (Split-Path -Parent $Ayudante)) 'McKay System.exe'
    if (Test-Path -LiteralPath $exeApp) { Start-Process -FilePath $exeApp -Verb RunAs -PassThru -ErrorAction Stop -ArgumentList "--ps `"$Ayudante`" --esperar -Dir `"$Dir`" -Padre $Padre -Clave $Clave" }
    else { Start-Process powershell.exe -Verb RunAs -WindowStyle Hidden -PassThru -ErrorAction Stop -ArgumentList "-NoProfile -ExecutionPolicy Bypass -Sta -WindowStyle Hidden -File `"$Ayudante`" -Dir `"$Dir`" -Padre $Padre -Clave $Clave" }
}

# Pide un trabajo al ayudante y va pasando su progreso a $Sync. $Lanzar reemplaza el lanzamiento (las pruebas).
function Invoke-ConPermisos { param([string]$Ruta, [string]$Modo, [string[]]$Ids, [string[]]$Desm, $Sync, $Ses, [string]$Ayudante, [scriptblock]$Lanzar)
    $utf8 = New-Object System.Text.UTF8Encoding($false)
    $inicio = Get-Date
    if (-not (Test-AyudanteVivo $Ses.Dir)) {
        $dir = Join-Path $env:TEMP ('mckay_' + [guid]::NewGuid().ToString('N').Substring(0, 12))
        New-Item -ItemType Directory -Path $dir -Force | Out-Null
        $lanzo = Get-Date
        $clave = New-ClaveAyudante
        try {
            if ($Lanzar) { [void](& $Lanzar $Ayudante $dir $PID $clave) } else { [void](Start-AyudanteConPermisos $Ayudante $dir $PID $clave) }
        }
        catch {
            Remove-Item $dir -Recurse -Force -ErrorAction SilentlyContinue
            $ex = $_.Exception; $cancelo = $false
            for ($x = $ex; $x; $x = $x.InnerException) { if ($x -is [ComponentModel.Win32Exception] -and $x.NativeErrorCode -eq 1223) { $cancelo = $true } }
            if (-not $cancelo -and "$($ex.Message)" -match '(?i)cancel') { $cancelo = $true }
            # Si "se canceló" en menos de un segundo, nadie llegó a ver el aviso: Windows lo rechazó solo
            # (está configurado para no pedir permisos). Cualquier otro error también es que Windows no deja.
            if ($cancelo -and ((Get-Date) - $lanzo).TotalSeconds -ge 1.2) { $Sync.Error = 'PERMISO_NEGADO' }
            else { $Sync.Error = 'SIN_ELEVACION|' + "$($ex.Message)" }
            return
        }
        $Ses.Dir = $dir; $Ses.N = 0; $Ses.Clave = $clave
        $Sync.Log.Enqueue('   Trabajando con permisos de administrador.')
        $inicio = Get-Date
    }
    $dir = $Ses.Dir
    $Ses.N = [int]$Ses.N + 1; $n = [int]$Ses.N
    $Sync.DirElevado = $dir
    $tmp = Join-Path $dir "pedido.$n.tmp"
    $datos = $utf8.GetBytes((ConvertTo-Json @{ Ruta = $Ruta; Modo = $Modo; Ids = @($Ids); Desmarcados = @($Desm) } -Depth 3))
    [IO.File]::WriteAllText((Join-Path $dir "pedido.$n.firma"), (Get-FirmaPedido $datos "$($Ses.Clave)"))
    [IO.File]::WriteAllBytes($tmp, $datos)
    Move-Item -LiteralPath $tmp -Destination (Join-Path $dir "pedido.$n.json") -Force
    $fin = Join-Path $dir "fin.$n"; $log = Join-Path $dir "log.$n.txt"; $pos = 0L; $resto = ''
    $leer = {
        if (-not (Test-Path $log)) { return }
        try {
            $fs = New-Object IO.FileStream($log, [IO.FileMode]::Open, [IO.FileAccess]::Read, [IO.FileShare]::ReadWrite)
            try {
                if ($fs.Length -gt $pos) {
                    [void]$fs.Seek($pos, 'Begin'); $buf = New-Object byte[] ($fs.Length - $pos); $k = $fs.Read($buf, 0, $buf.Length); $pos = $pos + $k
                    $txt = $resto + $utf8.GetString($buf, 0, $k)
                    $partes = $txt -split "`r?`n"; $resto = $partes[-1]
                    if ($partes.Count -gt 1) { foreach ($l in $partes[0..($partes.Count - 2)]) { $Sync.Log.Enqueue($l) } }
                }
            } finally { $fs.Dispose() }
        } catch {}
    }
    while (-not (Test-Path $fin)) {
        # El ayudante arrancó pero sin permisos (pasa si el control de cuentas de Windows está apagado en una cuenta común)
        if (Test-Path -LiteralPath (Join-Path $dir 'sin_permisos')) {
            $Sync.Error = 'SIN_ELEVACION|Windows abrió el ayudante sin permisos de administrador.'
            $Ses.Dir = ''; Remove-Item -LiteralPath $dir -Recurse -Force -ErrorAction SilentlyContinue
            return
        }
        if ($Sync.Cancelado -and -not (Test-Path (Join-Path $dir "cancelar.$n"))) { [IO.File]::WriteAllText((Join-Path $dir "cancelar.$n"), '1') }
        . $leer
        try { $e = Get-Content (Join-Path $dir "estado.$n.json") -Raw -ErrorAction Stop | ConvertFrom-Json; $Sync.Paso = [int]$e.Paso; $Sync.Total = [int]$e.Total; $Sync.Estado = "$($e.Estado)" } catch {}
        # Si el ayudante dejó de latir (o nunca empezó) no hay nada que esperar
        $latido = Join-Path $dir 'latido'
        $muerto = if (Test-Path -LiteralPath $latido) { -not (Test-AyudanteVivo $dir) } else { ((Get-Date) - $inicio).TotalSeconds -gt 40 }
        if ($muerto) {
            Start-Sleep -Milliseconds 800
            if (-not (Test-Path $fin)) {
                # Si nunca dio señales de vida, Windows (o un antivirus) no lo dejó arrancar con permisos
                $Sync.Error = if (Test-Path -LiteralPath $latido) { 'El proceso con permisos se cerró antes de terminar.' } else { 'SIN_ELEVACION|El ayudante con permisos no llegó a arrancar.' }
                break
            }
        }
        Start-Sleep -Milliseconds 350
    }
    . $leer
    if ($resto) { $Sync.Log.Enqueue($resto) }
    $r = $null; try { $r = Get-Content (Join-Path $dir "resultado.$n.json") -Raw -Encoding UTF8 -ErrorAction Stop | ConvertFrom-Json } catch {}
    if ($r) {
        if ($r.Error -and -not $Sync.Error) { $Sync.Error = "$($r.Error)" }
        if ($r.Resumen) { $Sync.Resumen = [pscustomobject]@{ Titulo = "$($r.Resumen.Titulo)"; Texto = "$($r.Resumen.Texto)"; Reinicio = [bool]$r.Resumen.Reinicio; Avisos = @($r.Resumen.Avisos | Where-Object { $_ }); Hechos = @($r.Resumen.Hechos | Where-Object { $_ }) } }
        if ($r.Items) { $Sync.Items = @($r.Items | Where-Object { $_ }) }
        if ($r.Fase) { $Sync.Fase = "$($r.Fase)" }
    }
}

# Le avisa al ayudante que ya no hace falta (al cerrar la ventana)
function Stop-AyudanteConPermisos { param($Ses)
    try { if ($Ses.Dir -and (Test-Path -LiteralPath $Ses.Dir)) { [IO.File]::WriteAllText((Join-Path $Ses.Dir 'salir'), '1') } } catch {}
}
