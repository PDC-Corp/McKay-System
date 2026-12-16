#requires -version 5.1
<#
    MCKAY SYSTEM - Pruebas automáticas
    ----------------------------------
    Las corre GitHub en una máquina Windows con PowerShell 5.1 cada vez que se
    sube un cambio. Si algo falla, la versión no se publica.
      1. Lee todos los .ps1 con el analizador de PowerShell (errores de sintaxis).
      2. Compila el código C# de core\.
      3. Arma la ventana y prueba cada pantalla con datos de ejemplo (McKaySystem.ps1 -Prueba).
      4. Corre cada módulo en modo Analizar (solo mira, no cambia nada) y busca
         errores de programación.
    Los problemas salen como anotaciones (::error / ::warning) en GitHub.
#>
$ErrorActionPreference = 'Continue'
$raiz = Split-Path -Parent $PSScriptRoot
$app = Join-Path $raiz 'app'
$fallas = 0
$okMods = New-Object System.Collections.Generic.List[string]

Write-Host '== 1. Sintaxis'
foreach ($f in @(Get-ChildItem $raiz -Recurse -Filter *.ps1 | Where-Object { $_.FullName -notmatch '\\\.git\\' })) {
    $tok = $null; $err = $null
    [void][System.Management.Automation.Language.Parser]::ParseFile($f.FullName, [ref]$tok, [ref]$err)
    foreach ($e in @($err)) { Write-Host "::error file=$($f.FullName.Substring($raiz.Length + 1)),line=$($e.Extent.StartLineNumber)::$($e.Message)"; $fallas++ }
}

Write-Host '== 2. C#'
foreach ($cs in @(Get-ChildItem (Join-Path $app 'core') -Filter *.cs)) {
    try { Add-Type -Path $cs.FullName -ErrorAction Stop; Write-Host "   OK $($cs.Name)" }
    catch { Write-Host "::error file=app/core/$($cs.Name)::$($_.Exception.Message)"; $fallas++ }
}
# El lanzador "McKay System.exe" (se compila igual que al publicar)
$csc = Join-Path $env:WINDIR 'Microsoft.NET\Framework64\v4.0.30319\csc.exe'
$raiz = Split-Path -Parent $app
$salida = & $csc /nologo /target:winexe /win32icon:"$app\McKaySystem.ico" /r:System.Windows.Forms.dll /r:System.Drawing.dll /r:System.IO.Compression.dll /r:System.IO.Compression.FileSystem.dll "/out:$env:TEMP\McKay-prueba.exe" "$raiz\lanzador\McKaySystem.cs" 2>&1
if ($LASTEXITCODE) { Write-Host "::error file=lanzador/McKaySystem.cs::No compila: $($salida -join ' ')"; $fallas++ } else { Write-Host '   OK McKay System.exe' }

Write-Host '== 3. Interfaz (con cada tema de colores)'
$env:MCKAY_IDIOMA = 'es'   # el Windows de las pruebas está en inglés: las pruebas de siempre van en castellano
foreach ($tema in 'Daedalus', 'Oscuro', 'Claro') {
    Write-Host "   Tema $tema"
    $env:MCKAY_TEMA = $tema
    $p = Start-Process powershell.exe -ArgumentList "-NoProfile -ExecutionPolicy Bypass -Sta -File `"$app\McKaySystem.ps1`" -Prueba" -NoNewWindow -PassThru
    $null = $p.Handle   # sin esto, ExitCode queda vacío
    if (-not $p.WaitForExit(180000)) { try { $p.Kill() } catch {}; Write-Host "::error::La interfaz ($tema) no terminó en 3 minutos."; $fallas++ }
    elseif ($p.ExitCode -ne 0) { Write-Host "::error::La prueba de la interfaz ($tema) falló (código $($p.ExitCode))."; $fallas++ }
}
$env:MCKAY_TEMA = $null

Write-Host '== 3b. Interfaz en otros idiomas (y textos que todavía no tienen traducción)'
foreach ($idi in 'en', 'pt') {
    $env:MCKAY_IDIOMA = $idi; $env:MCKAY_TEMA = 'Daedalus'
    $env:MCKAY_TEXTOS_FALTAN = Join-Path $env:TEMP "faltan-$idi.txt"
    Remove-Item $env:MCKAY_TEXTOS_FALTAN -ErrorAction SilentlyContinue
    $p = Start-Process powershell.exe -ArgumentList "-NoProfile -ExecutionPolicy Bypass -Sta -File `"$app\McKaySystem.ps1`" -Prueba" -NoNewWindow -PassThru
    $null = $p.Handle
    if (-not $p.WaitForExit(180000)) { try { $p.Kill() } catch {}; Write-Host "::error::La interfaz en '$idi' no terminó en 3 minutos."; $fallas++ }
    elseif ($p.ExitCode -ne 0) { Write-Host "::error::La prueba de la interfaz en '$idi' falló (código $($p.ExitCode))."; $fallas++ }
    $faltan = @(if (Test-Path $env:MCKAY_TEXTOS_FALTAN) { Get-Content $env:MCKAY_TEXTOS_FALTAN -Encoding UTF8 | Where-Object { $_ } | Sort-Object -Unique })
    Write-Host "   $idi`: $($faltan.Count) textos sin traducir"
    foreach ($x in $faltan) { Write-Host "FALTA($idi): $x" }
}
$env:MCKAY_IDIOMA = 'es'; $env:MCKAY_TEXTOS_FALTAN = $null; $env:MCKAY_TEMA = $null

Write-Host '== 4. Módulos (Analizar)'
$perfil = $env:USERPROFILE
$casos = @(
    @('Diagnostico', '', 900),
    @('Asistente', '', 120),
    @('Asistente', 'sintoma:lenta,sintoma:internet,sintoma:sonido,sintoma:calor,sintoma:cuelga,sintoma:pantallazo,sintoma:arranque,sintoma:espacio,sintoma:bateria', 600),
    @('Espacio', '', 60),
    @('Espacio', "carpeta:$perfil", 600),
    @('Limpiar', '', 300),
    @('Optimizar', '', 300),
    @('Seguridad', '', 300),
    @('Actualizar', '', 300),
    @('Drivers', '', 300),
    @('Reparar', '', 300),
    @('Rendimiento', '', 300),
    @('Red', '', 300),
    @('Desinstalar', '', 300),
    @('Ficha', '', 120),
    @('Ficha', 'equipo,discos,licencia,puntaje', 180, 'Ejecutar'),
    @('Historial', '', 120),
    @('Recuperar', '', 60),
    @('Mantenimiento', '', 600)
)
foreach ($c in $casos) {
    $nombre = "$($c[0])$(if ($c.Count -gt 3) { " ($($c[3]))" } elseif ($c[1]) { ' (con elección)' })"
    $ini = Get-Date
    $arg = "-NoProfile -ExecutionPolicy Bypass -File `"$PSScriptRoot\Modulo.ps1`" -Modulo $($c[0])"
    if ($c[1]) { $arg += " -Ids `"$($c[1])`"" }
    if ($c.Count -gt 3) { $arg += " -Modo $($c[3])" }
    $p = Start-Process powershell.exe -ArgumentList $arg -NoNewWindow -PassThru
    $null = $p.Handle
    if (-not $p.WaitForExit($c[2] * 1000)) { try { $p.Kill() } catch {}; Write-Host "::warning::$nombre no terminó en $($c[2]) s (se cortó)."; continue }
    $seg = [int]((Get-Date) - $ini).TotalSeconds
    if ($p.ExitCode -ne 0) { Write-Host "::error::$nombre falló (código $($p.ExitCode), $seg s)."; $fallas++ } else { Write-Host "   OK $nombre ($seg s)"; $okMods.Add("$nombre $seg s") }
}

Write-Host '== 5. Ayudante con permisos (varios trabajos con un solo arranque)'
try {
    . (Join-Path $app 'core\ElevadoCliente.ps1')
    $ayu = Join-Path $app 'core\Elevado.ps1'
    $global:Lanzamientos = 0
    $lanzar = { param($Ayu, $Dir, $Padre, $Clave) $global:Lanzamientos++; Start-Process powershell.exe -WindowStyle Hidden -PassThru -ArgumentList "-NoProfile -ExecutionPolicy Bypass -Sta -File `"$Ayu`" -Dir `"$Dir`" -Padre $Padre -Clave $Clave" }
    $ses = [hashtable]::Synchronized(@{ Dir = ''; N = 0 })
    function Nuevo-Sync { [hashtable]::Synchronized(@{ Log = (New-Object 'System.Collections.Concurrent.ConcurrentQueue[string]'); Paso = 0; Total = 1; Estado = ''; Items = $null; Resumen = $null; Error = $null; Cancelado = $false; DirElevado = ''; Fase = '' }) }
    $mod = Join-Path $app 'modules\Historial.ps1'
    $s1 = Nuevo-Sync; Invoke-ConPermisos -Ruta $mod -Modo 'Analizar' -Ids @() -Desm @() -Sync $s1 -Ses $ses -Ayudante $ayu -Lanzar $lanzar
    $dir1 = $ses.Dir
    $s2 = Nuevo-Sync; Invoke-ConPermisos -Ruta $mod -Modo 'Analizar' -Ids @() -Desm @() -Sync $s2 -Ses $ses -Ayudante $ayu -Lanzar $lanzar
    $s3 = Nuevo-Sync; Invoke-ConPermisos -Ruta (Join-Path $raiz 'ci\Probar.ps1') -Modo 'Analizar' -Ids @() -Desm @() -Sync $s3 -Ses $ses -Ayudante $ayu -Lanzar $lanzar
    $mal = @()
    if ($s1.Error) { $mal += "el primer trabajo falló: $($s1.Error)" }
    if ($s2.Error) { $mal += "el segundo trabajo falló: $($s2.Error)" }
    if ($global:Lanzamientos -ne 1) { $mal += "el ayudante se lanzó $($global:Lanzamientos) veces (debía ser 1)" }
    if ($ses.Dir -ne $dir1 -or [int]$ses.N -lt 3) { $mal += 'los pedidos no usaron la misma sesión' }
    if (-not $s3.Error) { $mal += 'el ayudante aceptó correr un script que no es un módulo' }
    # Un pedido peligroso, aunque venga firmado: borrar la carpeta de Windows o guardar lo recuperado adentro de ella
    $s4 = Nuevo-Sync; Invoke-ConPermisos -Ruta (Join-Path $app 'modules\Limpiar.ps1') -Modo 'Ejecutar' -Ids @("resto:$env:windir") -Desm @() -Sync $s4 -Ses $ses -Ayudante $ayu -Lanzar $lanzar
    if ("$($s4.Error)" -notlike '*rechazado*') { $mal += "el ayudante aceptó tocar la carpeta de Windows (dio: $($s4.Error))" }
    $s5 = Nuevo-Sync; Invoke-ConPermisos -Ruta (Join-Path $app 'modules\Recuperar.ps1') -Modo 'Ejecutar' -Ids @("destino:$env:windir\Temp\x") -Desm @() -Sync $s5 -Ses $ses -Ayudante $ayu -Lanzar $lanzar
    if ("$($s5.Error)" -notlike '*rechazado*') { $mal += "el ayudante aceptó guardar archivos dentro de Windows (dio: $($s5.Error))" }
    # Un pedido falso, puesto por otro programa sin la clave: se tiene que rechazar sin correr nada
    $nF = [int]$ses.N + 1
    [IO.File]::WriteAllText((Join-Path $ses.Dir "pedido.$nF.json"), (ConvertTo-Json @{ Ruta = $mod; Modo = 'Analizar'; Ids = @(); Desmarcados = @() }))
    $t = Get-Date; while (-not (Test-Path (Join-Path $ses.Dir "fin.$nF")) -and ((Get-Date) - $t).TotalSeconds -lt 20) { Start-Sleep -Milliseconds 200 }
    $rF = $null; try { $rF = Get-Content (Join-Path $ses.Dir "resultado.$nF.json") -Raw | ConvertFrom-Json } catch {}
    if ("$($rF.Error)" -notlike '*rechazado*') { $mal += "el ayudante aceptó un pedido sin firma (dio: $($rF.Error))" }
    $ses.N = $nF
    Stop-AyudanteConPermisos $ses
    $t = Get-Date; while ((Test-Path -LiteralPath $dir1) -and ((Get-Date) - $t).TotalSeconds -lt 20) { Start-Sleep -Milliseconds 300 }
    if (Test-Path -LiteralPath $dir1) { $mal += 'el ayudante no se cerró al pedírselo' }
    if ($mal) { foreach ($m in $mal) { Write-Host "::error::Ayudante con permisos: $m"; $fallas++ } } else { Write-Host '   OK dos trabajos con un solo arranque, rechaza lo que no es un módulo, los pedidos sin firma y los peligrosos, y se cierra' }
}
catch { Write-Host "::error::Ayudante con permisos: $($_.Exception.Message)"; $fallas++ }

Write-Host '== 5b. Cuando Windows no deja pedir permisos'
try {
    $sesX = [hashtable]::Synchronized(@{ Dir = ''; N = 0 })
    $sA = Nuevo-Sync; Invoke-ConPermisos -Ruta $mod -Modo 'Analizar' -Ids @() -Desm @() -Sync $sA -Ses $sesX -Ayudante $ayu -Lanzar { throw 'Bloqueado por una directiva' }
    $sB = Nuevo-Sync; Invoke-ConPermisos -Ruta $mod -Modo 'Analizar' -Ids @() -Desm @() -Sync $sB -Ses $sesX -Ayudante $ayu -Lanzar { Start-Sleep -Milliseconds 1500; throw (New-Object ComponentModel.Win32Exception 1223) }
    $sC = Nuevo-Sync; Invoke-ConPermisos -Ruta $mod -Modo 'Analizar' -Ids @() -Desm @() -Sync $sC -Ses $sesX -Ayudante $ayu -Lanzar { throw (New-Object ComponentModel.Win32Exception 1223) }
    $mal = @()
    if ("$($sA.Error)" -notlike 'SIN_ELEVACION*') { $mal += "un error al lanzar debía avisar que abra como administrador (dio: $($sA.Error))" }
    if ("$($sB.Error)" -ne 'PERMISO_NEGADO') { $mal += "cancelar el aviso de Windows debía decir que no se dio el permiso (dio: $($sB.Error))" }
    if ("$($sC.Error)" -notlike 'SIN_ELEVACION*') { $mal += "un rechazo instantáneo de Windows debía avisar que abra como administrador (dio: $($sC.Error))" }
    if ($mal) { foreach ($m in $mal) { Write-Host "::error::Sin permisos: $m"; $fallas++ } } else { Write-Host '   OK distingue "cancelaste el aviso" de "esta PC no deja pedir permisos"' }
}
catch { Write-Host "::error::Sin permisos: $($_.Exception.Message)"; $fallas++ }

Write-Host '== 6. Actualizar desde la app sin que quede a medias'
try {
    $baseI = Join-Path $env:LOCALAPPDATA 'McKaySystem'; $destI = Join-Path $baseI 'app'
    function Nueva-Instalacion {
        foreach ($d in 'app', 'app.anterior', 'app.nueva') { Remove-Item (Join-Path $baseI $d) -Recurse -Force -ErrorAction SilentlyContinue }
        New-Item -ItemType Directory $destI -Force | Out-Null
        Copy-Item "$app\*" $destI -Recurse -Force
        Copy-Item "$env:TEMP\McKay-prueba.exe" (Join-Path $destI 'McKay System.exe') -Force
        [IO.File]::WriteAllText((Join-Path $destI 'version.txt'), '0.0.1')
    }
    # La "app abierta" es un PowerShell parado adentro de su carpeta, como la app de verdad
    function Actualizar-Con-AppAbierta { param([int]$Segundos, [int]$Espera)
        $abierta = Start-Process powershell.exe -WorkingDirectory $destI -ArgumentList "-NoProfile -Command Start-Sleep -Seconds $Segundos" -PassThru -WindowStyle Hidden
        $env:MCKAY_PRUEBA_INSTALADOR = '1'
        $inst = Start-Process -FilePath (Join-Path $destI 'McKay System.exe') -ArgumentList "--instalar --esperar $($abierta.Id)" -WorkingDirectory $destI -PassThru
        $env:MCKAY_PRUEBA_INSTALADOR = $null
        $t = Get-Date
        do { Start-Sleep -Seconds 2; $vivos = @(Get-Process -Name 'McKay-System-Instalador' -ErrorAction SilentlyContinue) } while ($vivos.Count -and ((Get-Date) - $t).TotalSeconds -lt $Espera)
        foreach ($v in $vivos) { try { $v.Kill() } catch {} }
        try { $abierta.Kill() } catch {}
    }
    $mal = @()
    # a) La app se cierra a los pocos segundos: tiene que quedar la versión nueva y la vieja en app.anterior
    Nueva-Instalacion
    Actualizar-Con-AppAbierta -Segundos 4 -Espera 180
    $vNueva = "$(Get-Content (Join-Path $destI 'version.txt') -Raw -ErrorAction SilentlyContinue)".Trim()
    $vAnt = "$(Get-Content (Join-Path $baseI 'app.anterior\version.txt') -Raw -ErrorAction SilentlyContinue)".Trim()
    if (-not $vNueva -or $vNueva -eq '0.0.1' -or -not (Test-Path (Join-Path $destI 'McKaySystem.ps1')) -or -not (Test-Path (Join-Path $destI 'McKay System.exe'))) { $mal += "no quedó instalada la versión nueva (quedó: '$vNueva')" }
    if ($vAnt -ne '0.0.1') { $mal += "la versión que estaba no quedó en app.anterior (quedó: '$vAnt')" }
    if (Test-Path (Join-Path $baseI 'app.nueva')) { $mal += 'quedó la carpeta app.nueva' }
    # b) La app no se cierra nunca: no se tiene que tocar la instalación que estaba
    Nueva-Instalacion
    Actualizar-Con-AppAbierta -Segundos 240 -Espera 200
    $v2 = "$(Get-Content (Join-Path $destI 'version.txt') -Raw -ErrorAction SilentlyContinue)".Trim()
    $n2 = @(Get-ChildItem $destI -Recurse -File -ErrorAction SilentlyContinue).Count; $n0 = @(Get-ChildItem $app -Recurse -File).Count
    if ($v2 -ne '0.0.1' -or $n2 -lt $n0) { $mal += "con la app abierta, la instalación quedó cambiada o a medias (versión '$v2', $n2 de $n0 archivos)" }
    if ($mal) { foreach ($m in $mal) { Write-Host "::error::Actualizar: $m"; $fallas++ } } else { Write-Host "   OK se actualiza a la $vNueva sin dejar nada a medias, y con la app abierta no toca nada" }
}
catch { Write-Host "::error::Actualizar: $($_.Exception.Message)"; $fallas++ }

Write-Host "::notice::Módulos sin errores: $($okMods -join ' · ')"
# Capturas de pantalla (si se pidieron) también quedan en el registro, para revisarlas sin publicar
if ($env:MCKAY_CAPTURA -and (Test-Path $env:MCKAY_CAPTURA)) {
    foreach ($png in @(Get-ChildItem $env:MCKAY_CAPTURA -Filter 'colores-daedalus*.png')) { Write-Host ("CAPTURA64:$($png.BaseName):" + [Convert]::ToBase64String([IO.File]::ReadAllBytes($png.FullName))) }
}
# La ficha técnica de prueba queda en el registro (en base64) para poder revisar cómo se ve
$fichaP = if ($env:MCKAY_SIN_ABRIR_DIR) { Join-Path $env:MCKAY_SIN_ABRIR_DIR 'ficha.html' } else { '' }
if ($fichaP -and (Test-Path -LiteralPath $fichaP)) { Write-Host ('FICHA64:' + [Convert]::ToBase64String([IO.File]::ReadAllBytes($fichaP))) }
Write-Host ''
Write-Host '== 7. Recuperar archivos (discos virtuales)'
$p = Start-Process powershell.exe -ArgumentList "-NoProfile -ExecutionPolicy Bypass -File `"$PSScriptRoot\ProbarRecuperar.ps1`"" -NoNewWindow -PassThru
$null = $p.Handle
if (-not $p.WaitForExit(900000)) { try { $p.Kill() } catch {}; Write-Host '::error::Recuperar archivos: la prueba no terminó en 15 minutos.'; $fallas++ }
elseif ($p.ExitCode -ne 0) { Write-Host "::error::Recuperar archivos: $($p.ExitCode) fallas."; $fallas += $p.ExitCode } else { Write-Host '   OK encuentra, filtra y recupera idéntico en NTFS, FAT32 y exFAT' }

Write-Host "Total: $fallas $(if ($fallas -eq 1) { 'falla' } else { 'fallas' })"
exit $(if ($fallas) { 1 } else { 0 })
