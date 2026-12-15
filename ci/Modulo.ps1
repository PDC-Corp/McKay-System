#requires -version 5.1
# Corre un módulo en modo Analizar y falla si aparece un error de programación.
param([string]$Modulo, [string]$Ids = '', [string]$Modo = 'Analizar')
$app = Join-Path (Split-Path -Parent $PSScriptRoot) 'app'
$ruta = Join-Path $app "modules\$Modulo.ps1"
$lista = @($Ids -split ',' | Where-Object { $_ })
$Error.Clear()
try {
    if ($Modulo -eq 'Diagnostico') { & $ruta | Out-Null }
    else { & $ruta -Modo $Modo -Ids $lista | Out-Null }
} catch {
    $Error.Insert(0, $_)
    # Si el módulo se cortó entero, se avisa con el motivo y la línea (antes pasaba en silencio)
    $ii = $_.InvocationInfo
    Write-Host ("::error::[$Modulo] se cortó: {0} ({1}:{2}: {3})" -f $_.Exception.Message, $(if ($ii.ScriptName) { Split-Path $ii.ScriptName -Leaf } else { '?' }), $ii.ScriptLineNumber, "$($ii.Line)".Trim())
    Write-Host ("::error::[$Modulo] dónde: " + ("$($_.ScriptStackTrace)" -replace "`r?`n", ' <- '))
    exit 1
}
$graves = 0
foreach ($e in @($Error)) {
    $ex = $e.Exception; if (-not $ex) { continue }
    $donde = if ($e.InvocationInfo -and $e.InvocationInfo.ScriptName) { "$(Split-Path $e.InvocationInfo.ScriptName -Leaf):$($e.InvocationInfo.ScriptLineNumber)" } else { '' }
    $nuestro = $donde -and $e.InvocationInfo.ScriptName -like "$app*"
    $grave = $nuestro -and ($ex -is [System.Management.Automation.MethodException] -or $ex -is [System.Management.Automation.PSInvalidCastException] -or
             $ex -is [System.Management.Automation.ParameterBindingException] -or $ex -is [System.Management.Automation.ArgumentTransformationMetadataException] -or
             $ex.Message -match 'Cannot convert|Unable to find type|The term .+ is not recognized as the name of a cmdlet, function')
    if ($grave) { Write-Host "::error file=app/$($e.InvocationInfo.ScriptName.Substring($app.Length + 1) -replace '\\', '/'),line=$($e.InvocationInfo.ScriptLineNumber)::[$Modulo] $($ex.Message)"; $graves++ }
}
exit $(if ($graves) { 1 } else { 0 })
