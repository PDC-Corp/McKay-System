#requires -version 5.1
<#
    MCKAY SYSTEM - Idiomas
    ----------------------
    La app está escrita en castellano (rioplatense, con "vos"). Para otros idiomas, cada
    texto se traduce al mostrarse con Tr, buscándolo en app\idiomas\<idioma>.json:
        { "Texto en castellano": "Translated text", ... }
    Los textos que cambian (con números, nombres, rutas) se escriben como plantilla, con
    {0}, {1}... en el lugar de lo que cambia:
        "Tarda {0} minutos": "Takes {0} minutes"
    Si un texto no está traducido, se muestra en castellano (nunca queda vacío).
    El idioma sale de Ajustes (Idioma = auto, es, en o pt); "auto" usa el de Windows:
    castellano o portugués si Windows está en esos idiomas, y si no, inglés.
    Para las pruebas: MCKAY_IDIOMA fuerza un idioma y MCKAY_TEXTOS_FALTAN guarda en ese
    archivo los textos que se mostraron sin traducción.
#>

$McKayIdiomas = [ordered]@{ es = 'Español'; en = 'English'; pt = 'Português (Brasil)' }

function Get-IdiomaElegido {
    if ($env:MCKAY_IDIOMA -and $McKayIdiomas.Contains("$env:MCKAY_IDIOMA")) { return "$env:MCKAY_IDIOMA" }
    $elegido = 'auto'
    try {
        $f = Join-Path $McKayDatos 'ajustes.json'
        if (Test-Path -LiteralPath $f) { $j = Get-Content -LiteralPath $f -Raw -Encoding UTF8 | ConvertFrom-Json; if ($j.Idioma) { $elegido = "$($j.Idioma)" } }
    } catch {}
    if ($McKayIdiomas.Contains($elegido)) { return $elegido }
    $w = 'en'; try { $w = [Globalization.CultureInfo]::CurrentUICulture.TwoLetterISOLanguageName } catch {}
    if ($w -eq 'es' -or $w -eq 'pt') { return $w }
    return 'en'
}

$McKayIdioma = Get-IdiomaElegido
# Formato de los números según el idioma (1.234,5 en castellano y portugués; 1,234.5 en inglés)
$McKayEs = [Globalization.CultureInfo]::InvariantCulture
try { $McKayEs = [Globalization.CultureInfo]::GetCultureInfo(@{ es = 'es-AR'; en = 'en-US'; pt = 'pt-BR' }[$McKayIdioma]) } catch {}

# Distingue mayúsculas: "Completo" y "completo" pueden tener traducciones distintas
$script:TrTextos = New-Object 'System.Collections.Generic.Dictionary[string,string]'
$script:TrYa = New-Object System.Collections.Generic.HashSet[string]   # textos ya traducidos (no se vuelven a traducir)
$script:TrPlantillas = New-Object System.Collections.Generic.List[object]
$script:TrCache = New-Object 'System.Collections.Generic.Dictionary[string,string]'
$script:TrFaltan = $null
if ($McKayIdioma -ne 'es') {
    try {
        $archivo = Join-Path (Split-Path -Parent $PSScriptRoot) "idiomas\$McKayIdioma.json"
        # ConvertFrom-Json de PowerShell 5.1 falla con claves que solo cambian en mayúsculas: se lee con el lector de .NET
        Add-Type -AssemblyName System.Web.Extensions
        $ser = New-Object System.Web.Script.Serialization.JavaScriptSerializer
        $ser.MaxJsonLength = [int]::MaxValue
        $json = $ser.DeserializeObject([IO.File]::ReadAllText($archivo, [Text.Encoding]::UTF8))
        foreach ($p in $json.GetEnumerator()) {
            $p = [pscustomobject]@{ Name = [string]$p.Key; Value = [string]$p.Value }
            if ($p.Name.StartsWith('_')) { continue }
            $script:TrTextos[$p.Name] = "$($p.Value)"; [void]$script:TrYa.Add("$($p.Value)")
            if ($p.Name -match '\{\d(:n)?\}') {
                # "Tarda {0} minutos" -> ^Tarda (.+?) minutos$
                # {0} = cualquier texto; {0:n} = solo un número (así "{0:n} de {1:n}" no agarra "Copias de Windows")
                $re = '^' + ([regex]::Escape($p.Name) -replace '\\\{(\d):n\}', '(?<g$1>[\d.,]+)' -replace '\\\{(\d)\}', '(?<g$1>.+?)') + '$'
                try { $script:TrPlantillas.Add(@{ Re = New-Object regex($re, 'Singleline'); Fmt = "$($p.Value)"; Largo = $p.Name.Length; VariasOraciones = ($p.Name -cmatch '\.\s+[A-ZÁÉÍÓÚÑ¿¡{]') }) } catch {}
            }
        }
        # Las plantillas más largas (más específicas) se prueban primero
        $ord = @($script:TrPlantillas | Sort-Object { $_.Largo } -Descending)
        $script:TrPlantillas.Clear(); foreach ($o in $ord) { $script:TrPlantillas.Add($o) }
    } catch {
        # En las pruebas, que se vea si el archivo del idioma no se pudo leer
        if ($env:MCKAY_TEXTOS_FALTAN) { try { [IO.File]::AppendAllText($env:MCKAY_TEXTOS_FALTAN, "ERROR AL CARGAR EL IDIOMA: $($_.Exception.Message)`r`n", [Text.Encoding]::UTF8) } catch {} }
    }
    if ($env:MCKAY_TEXTOS_FALTAN) { $script:TrFaltan = New-Object System.Collections.Generic.HashSet[string] }
}

# Traduce un texto en castellano al idioma elegido (o lo devuelve igual)
function Tr { param([AllowNull()][AllowEmptyString()][string]$Texto)
    if ($McKayIdioma -eq 'es' -or [string]::IsNullOrWhiteSpace($Texto)) { return $Texto }
    if ($script:TrCache.ContainsKey($Texto)) { return $script:TrCache[$Texto] }
    if ($script:TrYa.Contains($Texto)) { return $Texto }
    $r = $null
    if ($script:TrTextos.ContainsKey($Texto)) { $r = $script:TrTextos[$Texto] }
    else {
        $t = $Texto.Trim()
        if ($t -ne $Texto -and $script:TrTextos.ContainsKey($t)) { $r = $Texto.Replace($t, $script:TrTextos[$t]) }
    }
    if ($null -eq $r) {
        foreach ($p in $script:TrPlantillas) {
            $m = $p.Re.Match($Texto)
            if (-not $m.Success) { continue }
            # Una plantilla de una sola oración no puede tragarse varias ("Estaba en {0}." con "Estaba en X. Lo borraste...")
            if (-not $p.VariasOraciones) {
                $cruza = $false
                for ($i = 0; $i -lt 10; $i++) { $g = $m.Groups["g$i"]; if ($g.Success -and $g.Value -cmatch '\.\s+[A-ZÁÉÍÓÚÑ¿¡]') { $cruza = $true; break } }
                if ($cruza) { continue }
            }
            $r = $p.Fmt
            for ($i = 0; $i -lt 10; $i++) {
                $g = $m.Groups["g$i"]
                if ($g.Success) { $v = $g.Value; if ($v -match '[A-Za-zÁÉÍÓÚáéíóúñÑ]{2}' -and $v.Length -lt $Texto.Length) { $v = Tr $v }; $r = $r.Replace("{$i}", $v) }
            }
            break
        }
    }
    if ($null -eq $r -and -not $Texto.Contains("`n") -and $Texto -match '\.\s+\S') {
        # Varias oraciones armadas juntas ("Estaba en X. Lo borraste el ... Se puede recuperar entero."): cada una por separado
        $oraciones = [regex]::Split($Texto, '(?<=\.)\s+')
        if ($oraciones.Count -gt 1) {
            $tr = @($oraciones | ForEach-Object { Tr $_ })
            if (($tr -join ' ') -ne ($oraciones -join ' ')) { $r = $tr -join ' ' }
        }
    }
    if ($null -eq $r -and $Texto.Contains("`n")) {
        # Texto de varias líneas: cada línea por separado
        $lineas = $Texto -split "(`r?`n)"
        $r = ($lineas | ForEach-Object { if ($_ -match '^\r?\n$') { $_ } else { Tr $_ } }) -join ''
    }
    if ($null -eq $r) {
        $r = $Texto
        if ($null -ne $script:TrFaltan -and $Texto -match '[A-Za-zÁÉÍÓÚáéíóúñÑ]{3}') {
            if ($script:TrFaltan.Add($Texto)) { try { [IO.File]::AppendAllText($env:MCKAY_TEXTOS_FALTAN, ($Texto -replace "`r?`n", '\n') + "`r`n", [Text.Encoding]::UTF8) } catch {} }
        }
    }
    if ($script:TrCache.Count -gt 5000) { $script:TrCache.Clear() }
    $script:TrCache[$Texto] = $r; if ($r -ne $Texto) { [void]$script:TrYa.Add($r) }
    return $r
}

# Traduce los textos visibles de un XAML (Text, Content, ToolTip, Header, Tag de ayuda) antes de crear la ventana
function Convert-XamlIdioma { param([string]$Xaml)
    if ($McKayIdioma -eq 'es') { return $Xaml }
    $ev = {
        param($m)
        $crudo = $m.Groups[3].Value
        if ($crudo -match '^\{' -or $crudo -match '^&#x[0-9A-Fa-f]+;$' -or $crudo -notmatch '[A-Za-zÁÉÍÓÚáéíóúñÑ]') { return $m.Value }
        $texto = [Net.WebUtility]::HtmlDecode($crudo)
        $tr = Tr $texto
        if ($tr -eq $texto) { return $m.Value }
        $enc = [Security.SecurityElement]::Escape($tr) -replace "`n", '&#10;'
        return $m.Groups[1].Value + $m.Groups[2].Value + $enc + $m.Groups[2].Value
    }
    [regex]::Replace($Xaml, '(\s(?:Text|Content|ToolTip|Header|PlaceholderText)=)(")([^"]*)"', [System.Text.RegularExpressions.MatchEvaluator]$ev)
}

# Traduce los textos de una lista que se muestra (objetos con Titulo, Texto, Sub, Nombre, etc.) y la devuelve
function Convert-ListaIdioma { param($Lista)
    $arr = @($Lista)
    if ($McKayIdioma -ne 'es') {
        foreach ($o in $arr) {
            if ($null -eq $o -or $o -is [string] -or $o -is [ValueType]) { continue }
            foreach ($n in 'Titulo', 'Texto', 'Sub', 'Nombre', 'T', 'Etiqueta', 'Estado', 'Veredicto', 'Det', 'Valor', 'Fecha', 'Detalle', 'Grupo', 'Accion', 'Cuando', 'Componente', 'Boton') {
                $p = $o.PSObject.Properties[$n]
                if ($p -and $p.Value -is [string] -and $p.IsSettable) { try { $p.Value = Tr $p.Value } catch {} }
            }
        }
    }
    return ,$arr
}

# Traduce el texto visible de una página HTML (informe y ficha). Deja igual estilos y scripts.
function Convert-HtmlIdioma { param([string]$Html)
    if ($McKayIdioma -eq 'es' -or -not $Html) { return $Html }
    $Html = $Html.Replace('<html lang="es"', '<html lang="' + $McKayIdioma + '"')
    $ev = [System.Text.RegularExpressions.MatchEvaluator] {
        param($m)
        if ($m.Groups[1].Success) { return $m.Value }
        $d = [System.Net.WebUtility]::HtmlDecode($m.Groups[3].Value)
        $nucleo = $d.Trim()
        if ($nucleo -notmatch '[A-Za-zÁÉÍÓÚáéíóúñÑ]{2}') { return $m.Value }
        $t = Tr $nucleo
        if ($t -eq $nucleo) { return $m.Value }
        return '>' + [System.Net.WebUtility]::HtmlEncode($d.Replace($nucleo, $t)) + '<'
    }
    [regex]::Replace($Html, '(?s)(<(style|script|textarea)\b[^>]*>.*?</\2>)|>([^<]+)<', $ev)
}

# Traduce un texto de varias líneas respetando la sangría de cada una
function Convert-TextoIdioma { param([string]$Texto)
    if ($McKayIdioma -eq 'es' -or -not $Texto) { return $Texto }
    $partes = $Texto -split "(`r?`n)"
    ($partes | ForEach-Object {
        if ($_ -match '^\r?\n$' -or -not $_.Trim()) { $_ }
        else { $sang = $_.Substring(0, $_.Length - $_.TrimStart().Length); $sang + (Tr $_.Trim()) }
    }) -join ''
}
