#requires -version 5.1
<#
    MCKAY SYSTEM - aplicación principal
    --------------------------------
    Copyright (c) 2026 PDC. Todos los derechos reservados. Licencia Orión 2.0
    (ver licencias\Licencia-Orion.txt): no se puede modificar ni redistribuir
    modificado sin autorización escrita de PDC.

    Ventana clara con estilo Windows 11 que reúne todos los módulos.
    Se abre desde el menú Inicio o con el comando de instalación:
        irm https://raw.githubusercontent.com/PDC-Corp/McKay-System/main/run.ps1 | iex
#>
param([switch]$SinElevar, [switch]$Lanzado, [switch]$Prueba, [switch]$PedirPermisos)   # -Prueba: arma la ventana, prueba las pantallas sin mostrarlas y sale (lo usan las pruebas automáticas)

$AppDir = $PSScriptRoot
. (Join-Path $AppDir 'core\Common.ps1')
. (Join-Path $AppDir 'core\Avisos.ps1')
. (Join-Path $AppDir 'core\Reporte.ps1')
. (Join-Path $AppDir 'ui\Temas.ps1')

Add-Type -AssemblyName PresentationFramework, PresentationCore, WindowsBase

# --- Pantalla de carga ----------------------------------------------------
# Aparece apenas abrís la app y se cierra cuando la ventana principal ya se ve.
# Si la app tiene que pedir permiso de administrador, la muestra este proceso
# y la cierra cuando el proceso con permisos avisa que su ventana está lista.
$NombreEventoListo = 'Local\McKay_VentanaLista'
$script:Splash = $null
# Ventana de la pantalla de carga: órbita sobre un planeta (dibujo propio, splash-fondo.jpg).
# Siempre oscura, con el tema que sea.
function New-SplashVentana {
    $fondo = Join-Path $AppDir 'splash-fondo.jpg'
    $x = @"
<Window xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation" xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml" Title="McKay System" Width="600" Height="360"
        WindowStyle="None" AllowsTransparency="True" Background="Transparent" ResizeMode="NoResize" Topmost="True"
        WindowStartupLocation="CenterScreen" ShowInTaskbar="False" FontFamily="Segoe UI Variable Text, Segoe UI">
  <Border Margin="20" CornerRadius="14" Background="#0A1020" BorderBrush="#2A3A55" BorderThickness="1" ClipToBounds="True">
    <Border.Effect><DropShadowEffect BlurRadius="30" ShadowDepth="5" Direction="270" Opacity="0.35"/></Border.Effect>
    <Grid>
      <Border x:Name="bdSplashFondo" CornerRadius="13"/>
      <Border CornerRadius="13">
        <Border.Background><LinearGradientBrush StartPoint="0,0" EndPoint="1,0"><GradientStop Color="#C0050A14" Offset="0"/><GradientStop Color="#60050A14" Offset="0.55"/><GradientStop Color="#00050A14" Offset="1"/></LinearGradientBrush></Border.Background>
      </Border>
      <Border Height="2" VerticalAlignment="Top" Margin="36,0,36,0" Background="#4A9BE8" Opacity="0.85"/>
      <Grid>
        <Grid.RowDefinitions><RowDefinition Height="*"/><RowDefinition Height="Auto"/></Grid.RowDefinitions>
        <StackPanel VerticalAlignment="Center" Margin="36,0,0,10">
          <Image x:Name="imgSplash" Width="58" Height="58" HorizontalAlignment="Left" RenderOptions.BitmapScalingMode="HighQuality"/>
          <TextBlock Text="McKay System" FontSize="30" FontWeight="SemiBold" FontFamily="Segoe UI Variable Display, Segoe UI" Foreground="#F2F6FC" Margin="0,16,0,0"/>
          <TextBlock Text="Diagnóstico y mantenimiento de Windows" FontSize="13" Foreground="#A9BCD8" Margin="0,4,0,0"/>
        </StackPanel>
        <StackPanel Grid.Row="1" Margin="36,0,36,24">
          <Grid Height="3">
            <Border CornerRadius="1.5" Background="#33FFFFFF"/>
            <Border x:Name="bdSplashBar" CornerRadius="1.5" HorizontalAlignment="Left" Width="20">
              <Border.Background><LinearGradientBrush StartPoint="0,0" EndPoint="1,0"><GradientStop Color="#245BE8" Offset="0"/><GradientStop Color="#4FE0FF" Offset="1"/></LinearGradientBrush></Border.Background>
            </Border>
          </Grid>
          <Grid Margin="0,9,0,0">
            <TextBlock x:Name="txtSplashPaso" Text="Abriendo..." FontSize="11.5" Foreground="#C9D6EA"/>
            <TextBlock Text="Versión $McKayVersion" FontSize="11" Foreground="#8296B4" HorizontalAlignment="Right"/>
          </Grid>
        </StackPanel>
      </Grid>
    </Grid>
  </Border>
</Window>
"@
    $w = [Windows.Markup.XamlReader]::Parse($x)
    function Get-Imagen([string]$Ruta) { [System.Windows.Media.Imaging.BitmapFrame]::Create((New-Object System.Uri($Ruta)), [System.Windows.Media.Imaging.BitmapCreateOptions]::None, [System.Windows.Media.Imaging.BitmapCacheOption]::OnLoad) }
    try {
        $ic = Join-Path $AppDir 'McKaySystem.ico'
        if (Test-Path $ic) { $w.Icon = Get-Imagen $ic }
        $lg = Join-Path $AppDir 'logo.png'
        if (Test-Path $lg) { $w.FindName('imgSplash').Source = Get-Imagen $lg }
        if (Test-Path $fondo) {
            $ib = New-Object System.Windows.Media.ImageBrush (Get-Imagen $fondo)
            $ib.Stretch = 'UniformToFill'
            $w.FindName('bdSplashFondo').Background = $ib
        }
    } catch {}
    $w
}
function Show-Splash {
    if ([Threading.Thread]::CurrentThread.ApartmentState -ne 'STA') { return }
    try {
        $w = New-SplashVentana
        $w.Show()
        $script:Splash = $w
        Set-Splash 'Abriendo...' 8
    } catch { $script:Splash = $null }
}
# Avanza la barra de la pantalla de carga y dice qué está haciendo
function Set-Splash { param([string]$Texto, [double]$Pct)
    $W = $script:Splash
    if (-not $W) { return }
    try {
        if ($Texto) { $W.FindName('txtSplashPaso').Text = $Texto }
        $bar = $W.FindName('bdSplashBar')
        $total = 488.0
        $a = New-Object System.Windows.Media.Animation.DoubleAnimation($bar.ActualWidth, [math]::Max(20, $total * [math]::Min(100, $Pct) / 100), (New-Object System.Windows.Duration([TimeSpan]::FromMilliseconds(260))))
        $bar.BeginAnimation([System.Windows.FrameworkElement]::WidthProperty, $a)
    } catch {}
    Update-Splash $W
}
# Deja que la pantalla de carga se dibuje (no hay un bucle de mensajes todavía)
function Update-Splash { param($W)
    if ($W) { try { $W.Dispatcher.Invoke([Action]{}, [Windows.Threading.DispatcherPriority]::ContextIdle) } catch {} }
}
function Close-Splash {
    if ($script:Splash) {
        $w = $script:Splash; $script:Splash = $null
        try {
            # Se desvanece en lugar de cortarse de golpe
            $a = New-Object System.Windows.Media.Animation.DoubleAnimation(1, 0, (New-Object System.Windows.Duration([TimeSpan]::FromMilliseconds(180))))
            $a.Add_Completed({ try { $w.Close() } catch {} }.GetNewClosure())
            $w.BeginAnimation([System.Windows.UIElement]::OpacityProperty, $a)
        } catch { try { $w.Close() } catch {} }
    }
}
# Avisa al proceso que pidió el permiso que ya puede cerrar su pantalla de carga
function Send-VentanaLista {
    if (-not $Lanzado) { return }
    try { $ev = [System.Threading.EventWaitHandle]::OpenExisting($NombreEventoListo); [void]$ev.Set(); $ev.Dispose() } catch {}
}

# --- Permisos de administrador y modo STA (WPF lo necesita) -------------
# Desde la 2.6 la ventana se abre SIN permisos de administrador: los pide recién al aplicar
# (core\Elevado.ps1). Este bloque queda para quien abre la app con -PedirPermisos.
if ($PedirPermisos -and -not (Test-Admin) -and -not $SinElevar -and -not $Prueba) {
    Show-Splash
    $evento = $null
    try { $evento = New-Object System.Threading.EventWaitHandle($false, [System.Threading.EventResetMode]::ManualReset, $NombreEventoListo) } catch {}
    try {
        $hijo = Start-PSOculto $PSCommandPath '-Lanzado' -Admin -Esperar
        if ($script:Splash -and $evento) {
            # La pantalla de carga queda hasta que la ventana con permisos aparece (o 45 s como mucho)
            Set-Splash 'Abriendo con permisos de administrador...' 30
            $hasta = (Get-Date).AddSeconds(45)
            while ((Get-Date) -lt $hasta) {
                Update-Splash $script:Splash
                if ($evento.WaitOne(80)) { break }
                $termino = $false; try { $termino = $hijo.HasExited } catch {}
                if ($termino) { break }
            }
        }
        if ($script:Splash) { try { $script:Splash.Close() } catch {}; $script:Splash = $null }
        exit
    } catch { $SinElevar = $true }   # dijo que no: seguimos con permisos limitados (la pantalla de carga sigue)
}
if ([Threading.Thread]::CurrentThread.ApartmentState -ne 'STA') {
    $null = Start-PSOculto $PSCommandPath '-SinElevar'
    exit
}

Add-Type -AssemblyName System.Windows.Forms
try { Add-Type -Namespace McKay -Name Dwm -MemberDefinition '[DllImport("dwmapi.dll")] public static extern int DwmSetWindowAttribute(System.IntPtr hwnd, int attr, ref int val, int size); [DllImport("shell32.dll")] public static extern int SetCurrentProcessExplicitAppUserModelID([MarshalAs(UnmanagedType.LPWStr)] string id);' } catch {}
# Identidad propia en Windows: la barra de tareas la muestra como "McKay System" (no como PowerShell),
# con su ícono, separada de otras ventanas de PowerShell, y al anclarla se ancla McKay System.
# Tiene que ir antes de mostrar cualquier ventana. Los accesos directos llevan el mismo Id (run.ps1).
$McKayAppId = 'McKaySystem.App'
try { [void][McKay.Dwm]::SetCurrentProcessExplicitAppUserModelID($McKayAppId) } catch {}
if (-not $script:Splash -and -not $Lanzado) { Show-Splash }

function Show-Error { param([string]$Texto)
    Close-Splash; Send-VentanaLista
    Write-McKayLog 'App' "ERROR: $Texto"
    [System.Windows.MessageBox]::Show($Texto, 'McKay System', 'OK', 'Error') | Out-Null
}

# --- Colores: los define ui\Temas.ps1 según el tema elegido en Ajustes ----------
# Colores de los íconos de las listas. La regla de toda la app:
#   verde = bien o hecho · ámbar = revisar · rojo = problema · pizarra/gris = información
#   el azul queda solo para botones, links y lo seleccionado (nunca para decir si algo está bien o mal)
# Azul y Violeta quedaron como nombres viejos: hoy son el tono "información" (pizarra), sin violeta.
$Tonos = @{
    Azul  = @($Pal.INFO, $Pal.INFOT); Verde = @($Pal.VERDE, $Pal.VERDET); Violeta = @($Pal.INFO, $Pal.INFOT)
    Gris  = @($Pal.MUTE, $Pal.GRAYT); Rojo = @($Pal.BAD, $Pal.BADT); Ambar = @($Pal.WARN, $Pal.WARNT)
    Aurora = @($Pal.AUR, $Pal.AURT)   # cobre del motor Aurora: solo en Recuperar archivos
}
# Puntaje: 70 o más bien (verde), 50 a 69 regular (ámbar), menos de 50 mal (rojo). Igual que el informe.
function ColorValorApp { param([int]$v) if ($v -ge 70) { $Pal.OK } elseif ($v -ge 50) { $Pal.WARN } else { $Pal.BAD } }
function FondoDeColor { param([string]$c) if ($c -eq $Pal.OK) { $Pal.OKT } elseif ($c -eq $Pal.WARN) { $Pal.WARNT } elseif ($c -eq $Pal.BAD) { $Pal.BADT } else { $Pal.GRAYT } }
function Glifo { param([string]$Hex) [string][char][Convert]::ToInt32($Hex, 16) }   # glifo de Segoe Fluent Icons

# --- Menú lateral ---------------------------------------------------------
$Menu = @(
    @{ K = 'Inicio';        I = 'E80F'; T = 'Inicio' }
    @{ K = 'Mantenimiento'; I = 'E945'; T = 'Mantenimiento completo' }
    @{ K = 'Asistente';     I = 'E897'; T = '¿Qué le pasa a mi PC?' }
    # Revisar: solo mide y muestra. Mantener y Reparar: en el mismo orden que el Mantenimiento completo
    @{ G = 'Revisar' }
    @{ K = 'Diag';          I = 'E95E'; T = 'Diagnóstico' }
    @{ K = 'Rendimiento';   I = 'EC4A'; T = 'Rendimiento' }
    @{ K = 'Red';           I = 'E701'; T = 'Internet y red' }
    @{ K = 'Espacio';       I = 'E8B7'; T = 'Qué ocupa el disco' }
    @{ G = 'Mantener' }
    @{ K = 'Seguridad';     I = 'EA18'; T = 'Seguridad' }
    @{ K = 'Actualizar';    I = 'E895'; T = 'Actualizar' }
    @{ K = 'Limpiar';       I = 'E74D'; T = 'Limpiar' }
    @{ K = 'Optimizar';     I = 'E9E9'; T = 'Optimizar' }
    @{ K = 'Desinstalar';   I = 'E7B8'; T = 'Desinstalar a fondo' }
    @{ G = 'Reparar' }
    @{ K = 'Reparar';       I = 'E90F'; T = 'Reparar Windows' }
    @{ K = 'Drivers';       I = 'EC7A'; T = 'Drivers' }
    @{ G = 'Herramientas' }
    @{ K = 'Historial';     I = 'E81C'; T = 'Historial de cambios' }
    @{ K = 'Recuperar';     I = 'E777'; T = 'Recuperar archivos' }
    @{ K = 'Ficha';         I = 'E8A5'; T = 'Ficha técnica' }
)
$NavTitulo = @{}; $NavIcono = @{}
foreach ($m in $Menu) { if ($m.K) { $NavTitulo[$m.K] = $m.T; $NavIcono[$m.K] = $m.I } }

# Ficha de cada sección (títulos, descripciones, qué revisa, cuánto tarda, palabras para el buscador)
. (Join-Path $AppDir 'ui\Secciones.ps1')

# Ítem de las listas de los módulos (casilla con aviso de cambio para que WPF la actualice)
if (-not ('McKay.Item' -as [type])) {
    Add-Type -TypeDefinition @'
namespace McKay {
    public class Item : System.ComponentModel.INotifyPropertyChanged {
        public string Id { get; set; }
        public string Grupo { get; set; }
        public string GrupoEs { get; set; }
        public string TituloEs { get; set; }
        public string DetalleEs { get; set; }
        public string Titulo { get; set; }
        public string Detalle { get; set; }
        public string Tamano { get; set; }
        public string Url { get; set; }
        public string VerCheck { get; set; }
        public string VerBoton { get; set; }
        public string TextoBoton { get; set; }
        public string Icono { get; set; }
        public string Tinta { get; set; }
        public string Fondo { get; set; }
        public object Imagen { get; set; }
        public double OrdenTam { get; set; }
        public long OrdenFecha { get; set; }
        public string Busca { get; set; }
        public bool Oculto { get; set; }
        private bool marcado;
        public bool Marcado {
            get { return marcado; }
            set { marcado = value; if (PropertyChanged != null) PropertyChanged(this, new System.ComponentModel.PropertyChangedEventArgs("Marcado")); }
        }
        public event System.ComponentModel.PropertyChangedEventHandler PropertyChanged;
    }
}
'@
}

# --- Menú lateral en XAML ---------------------------------------------------
$tplNav = '<RadioButton x:Name="nav@K" Tag="@K" Style="{StaticResource Nav}" GroupName="nav"><Grid><Grid.ColumnDefinitions><ColumnDefinition Width="28"/><ColumnDefinition Width="*"/><ColumnDefinition Width="Auto"/></Grid.ColumnDefinitions><TextBlock x:Name="ico@K" Style="{StaticResource Ico}" Text="&#x@I;" FontSize="15" Foreground="{{MUTE}}"/><TextBlock Grid.Column="1" Text="@T" VerticalAlignment="Center" TextTrimming="CharacterEllipsis"/><Border x:Name="bdgB@K" Grid.Column="2" Background="{{CHIP}}" CornerRadius="9" Padding="7,1" VerticalAlignment="Center" Visibility="Collapsed"><TextBlock x:Name="bdg@K" FontSize="11" FontWeight="SemiBold" Foreground="{{MUTE}}"/></Border></Grid></RadioButton>'
$navAjustes = $tplNav.Replace('@K', 'Acerca').Replace('@I', 'E713').Replace('@T', 'Ajustes')
$navXaml = foreach ($m in $Menu) {
    if ($m.G) { '<TextBlock Text="' + $m.G + '" Foreground="{{MUTE}}" FontSize="12" FontWeight="SemiBold" Margin="10,7,0,2"/>'; continue }
    $x = $tplNav.Replace('@K', $m.K).Replace('@I', $m.I).Replace('@T', $m.T)
    $x
}

# --- Ventana (XAML) -------------------------------------------------------
# El diseño de la ventana está en ui\Ventana.xaml. {{CLAVE}} son los colores del tema (ui\Temas.ps1),
# {{NAV}} el menú de la izquierda y {{NAVAJUSTES}} el botón de Ajustes; se reemplazan acá abajo.
$Xaml = [IO.File]::ReadAllText((Join-Path $AppDir 'ui\Ventana.xaml'), [Text.Encoding]::UTF8)

try {
    $Xaml = $Xaml.Replace('{{NAV}}', ($navXaml -join "`n")).Replace('{{NAVAJUSTES}}', $navAjustes)
    foreach ($k in $Pal.Keys) { $Xaml = $Xaml.Replace("{{$k}}", $Pal[$k]) }
    $Xaml = Convert-XamlIdioma $Xaml
    $Win = [Windows.Markup.XamlReader]::Parse($Xaml)
} catch {
    # Si la ventana no se puede crear, la app no llega a mostrar el aviso de versión nueva.
    # Por eso se busca acá: si en GitHub hay otra versión, se ofrece instalarla en el momento.
    $fallo = $_.Exception.Message
    Close-Splash; Send-VentanaLista
    Write-McKayLog 'App' "ERROR al crear la ventana: $fallo"
    $remota = ''
    if (-not $McKayStore) { try {
        [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
        $remota = "$(Invoke-RestMethod "https://raw.githubusercontent.com/$McKayRepo/main/app/version.txt?t=$([DateTime]::Now.Ticks)" -TimeoutSec 10 -UseBasicParsing)".Trim()
    } catch {} }
    if ($remota -match '^\d+(\.\d+)+$' -and $remota -ne $McKayVersion) {
        $r = [System.Windows.MessageBox]::Show("McKay System no pudo abrirse, pero ya hay una versión nueva ($remota) que puede arreglarlo.`n`n¿Instalarla ahora? Tarda unos segundos y se abre sola.", 'McKay System', 'YesNo', 'Warning')
        if ($r -eq 'Yes') {
            $exe = Join-Path $AppDir 'McKay System.exe'
            if (Test-Path -LiteralPath $exe) { Start-Process -FilePath $exe -ArgumentList '--instalar' }
            else { Start-Process powershell.exe -ArgumentList "-NoProfile -ExecutionPolicy Bypass -Command `"irm https://raw.githubusercontent.com/$McKayRepo/main/run.ps1 | iex`"" }
        }
    } else {
        [System.Windows.MessageBox]::Show("No se pudo crear la ventana: $fallo", 'McKay System', 'OK', 'Error') | Out-Null
    }
    exit 1
}
Set-Splash 'Preparando las secciones...' 45

# Referencias a los controles con nombre (los de las plantillas quedan en $null: no se usan)
$nombres = ([regex]::Matches($Xaml, 'x:Name="([^"]+)"') | ForEach-Object { $_.Groups[1].Value }) | Select-Object -Unique
foreach ($n in $nombres) { if ($n -notlike 't_*' -and $n -notlike 'PART_*') { Set-Variable -Name $n -Value $Win.FindName($n) -Scope Script } }

$Brush = New-Object System.Windows.Media.BrushConverter
$Inv   = [Globalization.CultureInfo]::InvariantCulture
$Es    = $Inv
try { $Es = [Globalization.CultureInfo]::GetCultureInfo('es-AR') } catch {}
function Pincel { param([string]$Hex) $Brush.ConvertFromString($Hex) }

# --- Utilidades de la interfaz -------------------------------------------
# Arco del puntaje: $Tam = lado del círculo, $Grosor = grosor del trazo
function Set-Arco { param($Trazo, [int]$Valor, [double]$Tam, [double]$Grosor)
    $c  = $Tam / 2; $r = ($Tam - $Grosor) / 2
    $a  = [math]::Min([math]::Max($Valor, 0.5), 99.9) / 100 * 2 * [math]::PI
    $x1 = $c + $r * [math]::Sin($a); $y1 = $c - $r * [math]::Cos($a)
    $gr = if ($a -gt [math]::PI) { 1 } else { 0 }
    $d  = [string]::Format($Inv, 'M {0:0.##},{1:0.##} A {2:0.##},{2:0.##} 0 {3} 1 {4:0.##},{5:0.##}', $c, ($c - $r), $r, $gr, $x1, $y1)
    $Trazo.Data   = [System.Windows.Media.Geometry]::Parse($d)
    $Trazo.Stroke = Pincel (ColorValorApp $Valor)
}

# Cuadro de confirmación propio. $AlAceptar se ejecuta si tocan el botón principal.
# Los datos que necesite se dejan en $script:DlgDatos (los scriptblocks no guardan variables locales).
$script:DlgAccion = $null; $script:DlgDatos = $null
function Show-Dialogo { param([string]$Titulo, [string]$Texto = '', [string[]]$Lista = @(), [string]$Si = 'Aceptar', [string]$No = 'Cancelar', [string]$Icono = 'E946', [string]$Tono = 'Azul', [scriptblock]$AlAceptar = $null)
    if ($McKayIdioma -ne 'es') { $Titulo = Tr $Titulo; $Texto = Tr $Texto; $Si = Tr $Si; $No = Tr $No; $Lista = @($Lista | ForEach-Object { Tr $_ }) }
    $txtDlgTit.Text = Tr ($Titulo)
    $txtDlgTxt.Text = Tr ($Texto); $txtDlgTxt.Visibility = if ($Texto) { 'Visible' } else { 'Collapsed' }
    $lstDlg.ItemsSource = Convert-ListaIdioma @($Lista); $lstDlg.Visibility = if (@($Lista).Count) { 'Visible' } else { 'Collapsed' }
    $btnDlgSi.Content = $Si
    $btnDlgNo.Content = $No; $btnDlgNo.Visibility = if ($No) { 'Visible' } else { 'Collapsed' }
    $txtDlgIco.Text = Glifo $Icono
    $txtDlgIco.Foreground = Pincel $Tonos[$Tono][0]; $bdDlgIco.Background = Pincel $Tonos[$Tono][1]
    $script:DlgAccion = $AlAceptar
    $ovDlg.Visibility = 'Visible'
    [void]$btnDlgSi.Focus()
}
function Close-Dialogo { $ovDlg.Visibility = 'Collapsed' }

# Cuándo se usó un módulo por última vez (según el registro de acciones)
$NombreLog = @{ Ficha = 'Ficha técnica' }
function Get-UltimaVez { param([string]$Clave)
    $nom = if ($NombreLog.ContainsKey($Clave)) { $NombreLog[$Clave] } else { $Clave }
    $archivos = @(Get-ChildItem (Join-Path $McKayDatos 'logs') -Filter '*.log' -ErrorAction SilentlyContinue | Sort-Object Name -Descending | Select-Object -First 2)
    foreach ($a in $archivos) {
        $lineas = @(Get-Content $a.FullName -Encoding UTF8 -ErrorAction SilentlyContinue | Where-Object { $_.Contains("[$nom]") -and $_ -notmatch 'Cancelado|ERROR|iniciado \(' })
        if (-not $lineas.Count) { continue }
        $l = $lineas[-1]
        $fecha = $null; try { $fecha = [datetime]::ParseExact($l.Substring(0, 19), 'yyyy-MM-dd HH:mm:ss', $Inv) } catch {}
        if (-not $fecha) { continue }
        $dias = ((Get-Date).Date - $fecha.Date).Days
        $cuando = if ($dias -eq 0) { "hoy a las $($fecha.ToString('HH:mm'))" } elseif ($dias -eq 1) { "ayer a las $($fecha.ToString('HH:mm'))" } elseif ($dias -lt 30) { "hace $dias días" } else { "el $($fecha.ToString('dd/MM/yyyy'))" }
        $que = if ($l -match 'Análisis: (\d+) ítem') { " · encontró $(Plural ([int]$matches[1]) 'cosa' 'cosas')" } else { '' }
        return "Última vez: $cuando$que"
    }
    return 'Todavía no lo usaste en esta PC'
}

# Ícono real de un programa (del .exe o .ico que dice su instalador). Se guarda en memoria.
Add-Type -AssemblyName System.Drawing
$script:CacheIconos = @{}
function Get-IconoPrograma { param([string]$Ruta)
    if (-not $Ruta) { return $null }
    $r = [Environment]::ExpandEnvironmentVariables($Ruta.Trim())
    if ($r -match '^"?([^",]+)"?\s*(,\s*-?\d+)?$') { $r = $matches[1].Trim() }
    if ($script:CacheIconos.ContainsKey($r)) { return $script:CacheIconos[$r] }
    $img = $null
    try {
        if ($r -match '^[A-Za-z]:\\' -and (Test-Path -LiteralPath $r -PathType Leaf)) {
            if ($r -match '(?i)\.(ico|png)$') {
                $img = [System.Windows.Media.Imaging.BitmapFrame]::Create((New-Object System.Uri($r)), [System.Windows.Media.Imaging.BitmapCreateOptions]::None, [System.Windows.Media.Imaging.BitmapCacheOption]::OnLoad)
            } elseif ($r -match '(?i)\.(exe|dll)$') {
                $ic = [System.Drawing.Icon]::ExtractAssociatedIcon($r)
                if ($ic) {
                    $img = [System.Windows.Interop.Imaging]::CreateBitmapSourceFromHIcon($ic.Handle, [System.Windows.Int32Rect]::Empty, [System.Windows.Media.Imaging.BitmapSizeOptions]::FromEmptyOptions())
                    $img.Freeze(); $ic.Dispose()
                }
            }
        }
    } catch { $img = $null }
    $script:CacheIconos[$r] = $img
    return $img
}

# Buscador y orden de la lista (por ahora en Desinstalar a fondo)
$script:GrupoSintoma = @{}
$script:Orden = 'az'; $script:FiltroQ = ''; $script:Tipo = 'todos'; $script:VerOcultos = $false
$script:ModTablero = $false; $script:ModTiles = $false
# Al escribir en el buscador, espera un instante a que termines la palabra antes de filtrar
$script:TimerFiltro = New-Object System.Windows.Threading.DispatcherTimer
$script:TimerFiltro.Interval = [TimeSpan]::FromMilliseconds(250)
$script:TimerFiltro.Add_Tick({ $script:TimerFiltro.Stop(); if ($bxModFiltro.Visibility -eq 'Visible') { Update-FiltroOrden } })
function Update-FiltroOrden {
    $q = "$($txtModFiltro.Text)".Trim()
    $txtModFiltroPh.Visibility = if ($q) { 'Collapsed' } else { 'Visible' }
    $script:FiltroQ = if ($q) { (Get-SinAcentos $q).ToLower() } else { '' }
    # El filtro se arma una sola vez en una lista nueva (no fila por fila dentro de la vista):
    # con miles de archivos encontrados, buscar u ordenar no traba la ventana
    $vis = New-Object System.Collections.Generic.List[object]
    foreach ($o in $script:ModItems) {
        $id = "$($o.Id)"
        if ($script:Tipo -eq 'app' -and -not $id.StartsWith('app:')) { continue }
        if ($script:Tipo -eq 'prog' -and $id.StartsWith('app:')) { continue }
        if ($o.Oculto -and -not $script:VerOcultos) { continue }
        if ($script:FiltroQ -and -not "$($o.Busca)".Contains($script:FiltroQ)) { continue }
        $vis.Add($o)
    }
    $lstMod.ItemsSource = $vis.ToArray()
    $v = $lstMod.Items
    $v.SortDescriptions.Clear(); $v.GroupDescriptions.Clear()
    switch ($script:Orden) {
        'tam'   { $v.SortDescriptions.Add((New-Object System.ComponentModel.SortDescription('OrdenTam', [System.ComponentModel.ListSortDirection]::Descending))) }
        'nuevo' { $v.SortDescriptions.Add((New-Object System.ComponentModel.SortDescription('OrdenFecha', [System.ComponentModel.ListSortDirection]::Descending))) }
        'viejo' { $v.SortDescriptions.Add((New-Object System.ComponentModel.SortDescription('OrdenFecha', [System.ComponentModel.ListSortDirection]::Ascending))) }
        default { $v.GroupDescriptions.Add((New-Object System.Windows.Data.PropertyGroupDescription 'Grupo')) }
    }
    foreach ($b in $btnOrdAz, $btnOrdTam, $btnOrdNuevo, $btnOrdViejo) { $b.FontWeight = if ("$($b.Tag)" -eq $script:Orden) { [System.Windows.FontWeights]::Bold } else { [System.Windows.FontWeights]::Normal } }
    foreach ($b in $btnTipoTodos, $btnTipoProg, $btnTipoStore) { $b.FontWeight = if ("$($b.Tag)" -eq $script:Tipo) { [System.Windows.FontWeights]::Bold } else { [System.Windows.FontWeights]::Normal } }
    $nOc = 0; foreach ($o in $script:ModItems) { if ($o.Oculto) { $nOc++ } }
    $btnVerOcultos.Visibility = if ($nOc) { 'Visible' } else { 'Collapsed' }
    $btnVerOcultos.Content = if ($script:ModActual -eq 'Recuperar') { if ($script:VerOcultos) { "Esconder los que ya no se pueden recuperar ($nOc)" } else { "Ver también los que ya no se pueden recuperar ($nOc)" } }
        elseif ($script:VerOcultos) { "Esconder los ocultos ($nOc)" } else { "Mostrar también los ocultos ($nOc)" }
    $btnVerOcultos.Content = Tr ([string]$btnVerOcultos.Content)
}

# Barra de progreso hecha con dos columnas proporcionales (lleno / vacío)
function Set-Barra { param($A, $B, [double]$Pct)
    $p = [math]::Min(100, [math]::Max(0, $Pct))
    $A.Width = New-Object System.Windows.GridLength($p, [System.Windows.GridUnitType]::Star)
    $B.Width = New-Object System.Windows.GridLength((100 - $p), [System.Windows.GridUnitType]::Star)
}
# Los anchos van como texto ("84*"): WPF no puede leer un GridLength que llega por enlace de datos
# y dejaba todas las barras al 50 %.
function New-Proporcion { param([double]$Pct)
    $p = [math]::Min(100, [math]::Max(0, $Pct))
    $ci = [Globalization.CultureInfo]::InvariantCulture
    @(("{0}*" -f $p.ToString($ci)), ("{0}*" -f (100 - $p).ToString($ci)))
}

function Format-Bytes { param([double]$Bytes)
    if ($Bytes -ge 1GB) { [string]::Format($McKayEs, '{0:N1} GB', $Bytes / 1GB) } elseif ($Bytes -ge 1MB) { [string]::Format($McKayEs, '{0:N0} MB', $Bytes / 1MB) } elseif ($Bytes -gt 0) { [string]::Format($McKayEs, '{0:N0} KB', [math]::Max(1, $Bytes / 1KB)) } else { '0 MB' }
}
# "1,2 GB" / "860 MB" (como los escribe Format-Tamano en esta misma PC) a bytes
function ConvertTo-Bytes { param([string]$Texto)
    if ($Texto -notmatch '([\d\.,\s]+)\s*(KB|MB|GB|TB)\b') { return 0 }
    $num = ($matches[1] -replace '\s', ''); $uni = $matches[2].ToUpper(); $v = 0.0
    if (-not [double]::TryParse($num, [Globalization.NumberStyles]::Number, $McKayEs, [ref]$v)) { return 0 }
    switch ($uni) { 'KB' { $v * 1KB } 'MB' { $v * 1MB } 'GB' { $v * 1GB } 'TB' { $v * 1TB } }
}

function Format-FechaCorta { param([string]$Texto)
    try {
        $f = [datetime]::ParseExact($Texto, 'yyyy-MM-dd HH:mm', $Inv)
        if ($f.Date -eq (Get-Date).Date) { return 'hoy, ' + $f.ToString('HH:mm') }
        if ($f.Date -eq (Get-Date).Date.AddDays(-1)) { return 'ayer, ' + $f.ToString('HH:mm') }
        return $f.ToString('dd/MM/yyyy')
    } catch { return $Texto }
}

function Get-TituloPuntaje { param([int]$v)
    if ($v -ge 85) { 'Tu PC está muy bien' } elseif ($v -ge 70) { 'Tu PC está bien' } elseif ($v -ge 50) { 'Tu PC necesita atención' } else { 'Tu PC tiene problemas' }
}

# Módulos que no necesitan confirmación (no cambian nada en la PC)
$ModSinConfirmar = @('Ficha')
# Mediciones que se muestran como tablero (número grande) en lugar de en la lista
$Tableros = @{
    Red = [ordered]@{ 'info:bajada' = @('E896', 'Bajada'); 'info:subida' = @('E898', 'Subida'); 'info:internet' = @('E701', 'Ping a internet'); 'info:router' = @('E701', 'Ping al router') }
    Rendimiento = [ordered]@{ 'info:cpu1' = @('E770', 'Procesador (1 núcleo)'); 'info:cpuN' = @('E770', 'Procesador (todos)'); 'info:mem' = @('E770', 'Memoria RAM'); 'info:disco' = @('EDA2', 'Disco') }
}

# Íconos de los síntomas de "¿Qué le pasa a mi PC?" (glifo de Segoe Fluent Icons y color)
$IconosSintoma = @{
    lenta = @('EC4A', 'Azul'); internet = @('E701', 'Azul'); sonido = @('E767', 'Violeta'); calor = @('E706', 'Ambar')
    cuelga = @('E783', 'Rojo'); pantallazo = @('E7BA', 'Rojo'); arranque = @('E7E8', 'Azul'); espacio = @('EDA2', 'Azul'); bateria = @('E83F', 'Ambar')
}

# Ícono y colores de un grupo de la lista según de qué se trata (las reglas están en ui\Secciones.ps1)
$script:GruposGenericos = New-Object System.Collections.Generic.HashSet[string]
function Get-EstiloGrupo { param([string]$Grupo, [string]$Clave)
    $g = $Grupo.ToLower(); $script:EstiloGenerico = $false
    foreach ($fase in 'seccion', 'general') {
        foreach ($r in $ReglasGrupo) {
            $vale = if ($fase -eq 'seccion') { $r[0] -eq $Clave -or ($r[0] -eq '!Historial' -and $Clave -ne 'Historial') } else { $r[0] -eq '*' }
            if ($vale -and $g -match $r[1]) { return @((Glifo $r[2]), $Tonos[$r[3]]) }
        }
        if ($fase -eq 'seccion' -and $DefectoGrupo.ContainsKey($Clave)) { $d = $DefectoGrupo[$Clave]; return @((Glifo $d[0]), $Tonos[$d[1]]) }
    }
    $script:EstiloGenerico = $true
    $ico = if ($NavIcono.ContainsKey($Clave)) { Glifo $NavIcono[$Clave] } else { Glifo 'E946' }
    return @($ico, $Tonos.Azul)
}

# Fila de "qué hacer" a partir de un hallazgo del diagnóstico
function New-Hallazgo { param($P)
    $niv = "$($P.Nivel)"
    $e = switch ($niv) {
        'FALLA'   { @('Urgente', (Glifo 'E7BA'), $Pal.BAD, $Pal.BADT) }
        'REVISAR' { @('Revisar', (Glifo 'E7BA'), $Pal.WARN, $Pal.WARNT) }
        'MEJORA'  { @('Mejora', (Glifo 'E945'), $Tonos.Azul[0], $Tonos.Azul[1]) }
        default   { @('Info', (Glifo 'E946'), $Pal.MUTE, $Pal.GRAYT) }
    }
    $mod = "$($P.Modulo)"
    if ("$($P.Componente)" -match '^Windows Update') { $mod = 'ms-settings:windowsupdate' }
    $det = if ($P.Accion) { "$(Tr "$($P.Detalle)") · $(Tr "$($P.Accion)")" } else { "$($P.Detalle)" }
    [pscustomobject]@{
        Componente = "$($P.Componente)"; Detalle = $det; Etiqueta = $e[0]; Icono = $e[1]; Tinta = $e[2]; Fondo = $e[3]
        Boton   = $(if ($mod -like 'ms-settings:*') { 'Abrir ajustes' } elseif ($NavTitulo.ContainsKey($mod)) { if ($NavTitulo[$mod].Length -le 12) { "Ir a $($NavTitulo[$mod])" } else { $NavTitulo[$mod] } } else { 'Ver informe' })
        Destino = $(if ($mod -like 'ms-settings:*' -or $NavTitulo.ContainsKey($mod)) { $mod } else { 'INFORME' })
    }
}

function Open-Archivo { param([string]$Ruta)
    if ($Ruta -and (Test-Path $Ruta)) { Start-Process $Ruta } else { Show-Error "No se encontró el archivo:`n$Ruta" }
}
function Open-Destino { param([string]$U)
    if (-not $U) { return }
    if ($U -like 'mckay:*') { Go-To $U.Substring(6) }
    elseif ($U -match '^(https?|ms-[\w-]+|windowsdefender):') { Start-Process $U }
    elseif (Test-Path -LiteralPath $U -PathType Container) { Start-Process explorer.exe "`"$U`"" }
    elseif (Test-Path -LiteralPath $U) { Start-Process explorer.exe "/select,`"$U`"" }
}

function Set-Badge { param([string]$Clave, [string]$Texto)
    $b = $Win.FindName("bdgB$Clave"); $t = $Win.FindName("bdg$Clave")
    if (-not $b) { return }
    if ($Texto) { $t.Text = Tr ($Texto); $b.Visibility = 'Visible' } else { $b.Visibility = 'Collapsed' }
    if ($Clave -eq 'Limpiar' -and $Texto -ne 'en curso') { Update-Disco }
}

function Set-NavActivo { param([string]$Clave)
    $icoAcerca.Foreground = if ($Clave -eq 'Acerca') { Pincel $Pal.ACC } else { Pincel $Pal.MUTE }
    foreach ($m in $Menu) {
        if (-not $m.K) { continue }
        $i = $Win.FindName("ico$($m.K)")
        if ($i) { $i.Foreground = if ($m.K -eq $Clave) { Pincel $Pal.ACC } else { Pincel $Pal.MUTE } }
    }
}

# Aparición suave de una sección (opacidad y un leve desplazamiento hacia arriba)
function Show-Aparecer { param($El)
    try {
        $dur = New-Object System.Windows.Duration([TimeSpan]::FromMilliseconds(190))
        $ease = New-Object System.Windows.Media.Animation.CubicEase; $ease.EasingMode = 'EaseOut'
        $a = New-Object System.Windows.Media.Animation.DoubleAnimation(0, 1, $dur); $a.EasingFunction = $ease
        $El.BeginAnimation([System.Windows.UIElement]::OpacityProperty, $a)
        $tt = New-Object System.Windows.Media.TranslateTransform
        $El.RenderTransform = $tt
        $b = New-Object System.Windows.Media.Animation.DoubleAnimation(8, 0, $dur); $b.EasingFunction = $ease
        $tt.BeginAnimation([System.Windows.Media.TranslateTransform]::YProperty, $b)
    } catch {}
}
# El puntaje sube de 0 a su valor (número y arco) la primera vez que se muestra
function Start-ContarPuntaje { param([int]$Hasta)
    if ($script:TimerCuenta) { $script:TimerCuenta.Stop() }
    $script:CuentaHasta = $Hasta; $script:CuentaIni = Get-Date
    $t = New-Object System.Windows.Threading.DispatcherTimer
    $t.Interval = [TimeSpan]::FromMilliseconds(16)
    $t.Add_Tick({
        $p = ((Get-Date) - $script:CuentaIni).TotalMilliseconds / 750
        if ($p -ge 1) { $v = $script:CuentaHasta; $script:TimerCuenta.Stop() } else { $v = [int][math]::Round($script:CuentaHasta * (1 - [math]::Pow(1 - $p, 3))) }
        $txtScore.Text = Tr ("$v")
        Set-Arco $arcInicio ([math]::Max(1, $v)) 84 7
        $arcInicio.Stroke = Pincel (ColorValorApp $script:CuentaHasta)
    })
    $script:TimerCuenta = $t
    $txtScore.Text = Tr ('0')
    $t.Start()
}

function Show-Pagina { param([string]$Clave)
    if ($script:TrabajoMod -and $ModInfo.ContainsKey($Clave) -and $Clave -ne $script:ModActual) {
        Show-Dialogo -Titulo "Esperá a que termine $($ModInfo[$script:ModActual].T)" -Texto 'Cuando termine, vas a poder abrir otra sección.' -Si 'Entendido' -No '' -Icono 'E916'
        $Win.FindName("nav$($script:ModActual)").IsChecked = $true
        return
    }
    if ($script:TrabajoMod -and $Clave -ne $script:ModActual) { Write-McKayLog 'App' "Se abrió $Clave mientras $($script:ModActual) sigue trabajando" }
    foreach ($p in $pgInicio, $pgDiag, $pgAcerca, $pgModulo) { $p.Visibility = 'Collapsed' }
    if ($Clave -ne 'Acerca' -and $navAcerca.IsChecked) { $navAcerca.IsChecked = $false }
    Set-NavActivo $Clave
    if ($ModInfo.ContainsKey($Clave)) { Show-Modulo $Clave; Show-Aparecer $pgModulo; return }
    switch ($Clave) {
        'Diag'   { $pgDiag.Visibility = 'Visible'; Update-Manual; Show-Aparecer $pgDiag }
        'Acerca' {
            $pgAcerca.Visibility = 'Visible'; Show-Aparecer $pgAcerca
            if (-not $navAcerca.IsChecked) { $navAcerca.IsChecked = $true }
        }
        default  { $pgInicio.Visibility = 'Visible'; Update-Disco; Show-Aparecer $pgInicio }
    }
}

function Go-To { param([string]$Clave)
    $rb = $Win.FindName("nav$Clave")
    if ($rb) { if ($rb.IsChecked) { Show-Pagina $Clave } else { $rb.IsChecked = $true } }
    else { Show-Pagina $Clave }
}

function Update-Manual {
    $m = Get-PruebasManuales
    $txtManual.Text = if ($m) { "Hechas $(Format-Fecha "$($m.Fecha)"): el próximo diagnóstico las incluye." }
                      else { 'Parlantes, micrófono, cámara, pantalla, teclado, touchpad, cargador y USB. Se abren en una ventana aparte.' }
    $txtManual.Text = Tr ([string]$txtManual.Text)
}

function Update-Disco {
    try {
        $d = New-Object System.IO.DriveInfo ($env:SystemDrive.TrimEnd(':'))
        $txtDiscoLibre.Text = Tr (Format-Bytes $d.AvailableFreeSpace)
        $txtDiscoTotal.Text = Tr ('de ' + (Format-Bytes $d.TotalSize))
        Set-Barra $cDiscoA $cDiscoB (100 * ($d.TotalSize - $d.AvailableFreeSpace) / [math]::Max([double]1, [double]$d.TotalSize))
    } catch {}
    $b = $Win.FindName('bdgBLimpiar')
    $txtDiscoLink.Text = Tr $(if ($b -and $b.Visibility -eq 'Visible') { "$($bdgLimpiar.Text) se pueden liberar" } else { 'Ver qué se puede limpiar' })
}

# Llena Inicio y Diagnóstico con el último diagnóstico guardado
# Mini gráfico del puntaje en los últimos diagnósticos (tarjeta "Cómo viene tu PC")
function Show-Evolucion { param($Hist)
    $cvEvo.Children.Clear()
    $h = @($Hist); [array]::Reverse($h)   # del más viejo al más nuevo
    if ($h.Count -lt 2) {
        $cvEvo.Visibility = 'Collapsed'; $gdEvoEje.Visibility = 'Collapsed'; $txtEvoDelta.Text = ''
        return
    }
    $cvEvo.Visibility = 'Visible'; $gdEvoEje.Visibility = 'Visible'
    $ancho = 248.0; $alto = 64.0; $m = 7.0
    $y = { param([int]$v) $m + ($alto - 2 * $m) * (1 - [math]::Max(0, [math]::Min(100, $v)) / 100.0) }
    $dx = ($ancho - 2 * $m) / ($h.Count - 1)
    # Líneas guía en 50 y 70 (donde cambia el color)
    foreach ($g in 50, 70) {
        $ln = New-Object System.Windows.Shapes.Line
        $ln.X1 = 0; $ln.X2 = $ancho; $ln.Y1 = & $y $g; $ln.Y2 = $ln.Y1
        $ln.Stroke = Pincel $Pal.HOV; $ln.StrokeThickness = 1; $ln.StrokeDashArray = [System.Windows.Media.DoubleCollection]::Parse('3 3')
        [void]$cvEvo.Children.Add($ln)
    }
    $pl = New-Object System.Windows.Shapes.Polyline
    $pl.Stroke = Pincel $Pal.CHART; $pl.StrokeThickness = 2; $pl.StrokeLineJoin = 'Round'
    for ($i = 0; $i -lt $h.Count; $i++) { [void]$pl.Points.Add((New-Object System.Windows.Point(($m + $i * $dx), (& $y ([int]$h[$i].Total))))) }
    [void]$cvEvo.Children.Add($pl)
    for ($i = 0; $i -lt $h.Count; $i++) {
        $v = [int]$h[$i].Total
        $ult = ($i -eq $h.Count - 1)
        $d = if ($ult) { 10.0 } else { 7.0 }
        $el = New-Object System.Windows.Shapes.Ellipse
        $el.Width = $d; $el.Height = $d; $el.Fill = Pincel (ColorValorApp $v); $el.Stroke = Pincel $Pal.SRF; $el.StrokeThickness = 1.5
        $el.ToolTip = Tr ("$v de 100 · $(Format-FechaCorta "$($h[$i].Fecha)")")
        [System.Windows.Controls.Canvas]::SetLeft($el, $m + $i * $dx - $d / 2)
        [System.Windows.Controls.Canvas]::SetTop($el, (& $y $v) - $d / 2)
        [void]$cvEvo.Children.Add($el)
    }
    $dif = [int]$h[-1].Total - [int]$h[-2].Total
    $txtEvoDelta.Text = Tr $(if ($dif -gt 0) { "+$dif desde el anterior" } elseif ($dif -lt 0) { "$dif desde el anterior" } else { 'Igual que el anterior' })
    $txtEvoDelta.Foreground = Pincel $(if ($dif -gt 0) { $Pal.OK } elseif ($dif -lt 0) { $Pal.BAD } else { $Pal.MUTE })
    $txtEvoDesde.Text = Tr (Format-FechaCorta "$($h[0].Fecha)")
    $txtEvoHasta.Text = Tr (Format-FechaCorta "$($h[-1].Fecha)")
}

. (Join-Path $AppDir 'ui\Inicio.ps1')

function Update-Inicio {
    $hist = @(Get-Historial -Max 10)
    $bxAdmin.Visibility = if (Test-Admin) { 'Collapsed' } else { 'Visible' }
    Update-Disco
    $lstUltimos.ItemsSource = Convert-ListaIdioma @(Get-UltimasAcciones)
    Update-Sugerencia
    if (-not $hist.Count) {
        $bxVacio.Visibility = 'Visible'; $gdResumen.Visibility = 'Collapsed'
        $bxDiagVacio.Visibility = 'Visible'; $gdDiagRes.Visibility = 'Collapsed'
        $btnDiagInforme.IsEnabled = $false
        return
    }
    $bxVacio.Visibility = 'Collapsed'; $gdResumen.Visibility = 'Visible'
    $bxDiagVacio.Visibility = 'Collapsed'; $gdDiagRes.Visibility = 'Visible'

    $u = $hist[0]
    $total = [int]$u.Total
    $prios = @(Get-PriosVigentes $u)
    $cosas = if ($prios.Count -eq 0) { 'Nada para mejorar' } elseif ($prios.Count -eq 1) { '1 cosa para mejorar' } else { "$($prios.Count) cosas para mejorar" }
    $cuando = Format-FechaCorta "$($u.Fecha)"

    # Inicio
    Set-Arco $arcInicio $total 84 7
    if ($script:PuntajeMostrado -ne "$($u.Fecha)") { $script:PuntajeMostrado = "$($u.Fecha)"; Start-ContarPuntaje $total } else { $txtScore.Text = Tr ("$total") }
    $txtScoreTit.Text = Tr (Get-TituloPuntaje $total)
    $txtScoreSub.Text = Tr ("$cosas. Diagnóstico de $cuando.")
    $cats = @($u.Categorias | Where-Object { $_ } | ForEach-Object {
        $pr = New-Proporcion ([int]$_.Valor)
        [pscustomobject]@{ Nombre = "$($_.Nombre)"; Valor = [int]$_.Valor; Color = (ColorValorApp ([int]$_.Valor)); Lleno = $pr[0]; Vacio = $pr[1] }
    })
    $lstCats.ItemsSource = Convert-ListaIdioma $cats
    $todo = @($prios | Where-Object { "$($_.Componente)" -ne $script:SugComp } | Select-Object -First 4 | ForEach-Object { New-Hallazgo $_ })
    $lstTodo.ItemsSource = Convert-ListaIdioma $todo
    $txtTodoVacio.Visibility = if ($todo.Count) { 'Collapsed' } else { 'Visible' }
    $lstHist.ItemsSource = Convert-ListaIdioma @($hist | Select-Object -Skip 1 -First 3 | ForEach-Object {
        [pscustomobject]@{ Titulo = "$($_.Total) de 100 · $($_.Estado)"; Fecha = (Format-FechaCorta "$($_.Fecha)"); Html = "$($_.Html)"; Color = (ColorValorApp ([int]$_.Total)) }
    })
    $txtHistVacio.Visibility = if ($hist.Count -gt 1) { 'Collapsed' } else { 'Visible' }
    Show-Evolucion @($hist | Select-Object -First 8)
    Update-Cambios $hist


    # Diagnóstico
    $txtDiagScore.Text = Tr ("$total")
    Set-Arco $arcDiag $total 92 7
    $txtDiagTit.Text = Tr (Get-TituloPuntaje $total)
    $txtDiagDelta.Text = if ($hist.Count -gt 1) {
        $dif = $total - [int]$hist[1].Total
        if ($dif -gt 0) { "$dif $(if ($dif -eq 1) { 'punto' } else { 'puntos' }) más que el anterior" } elseif ($dif -lt 0) { "$(-$dif) $(if ($dif -eq -1) { 'punto' } else { 'puntos' }) menos que el anterior" } else { 'Igual que el anterior' }
    } else { "Diagnóstico de $cuando" }
    $txtDiagDelta.Text = Tr ([string]$txtDiagDelta.Text)
    $hb = @($hist | Select-Object -First 6)
    [array]::Reverse($hb)
    $ultimo = $hb.Count - 1
    $barras = New-Object System.Collections.Generic.List[object]
    $i = 0
    foreach ($h in $hb) {
        $t = [int]$h.Total
        $fe = "$($h.Fecha)"
        $col = ColorValorApp $t
        $barras.Add([pscustomobject]@{
            Puntos = "$t"
            Color = $col
            Fondo = $(if ($i -eq $ultimo) { FondoDeColor $col } else { $Pal.GRAYT })
            Etiqueta = $(if ($fe.Length -ge 16) { $fe.Substring(8, 2) + '/' + $fe.Substring(5, 2) + ' ' + $fe.Substring(11, 5) } elseif ($fe.Length -ge 10) { $fe.Substring(8, 2) + '/' + $fe.Substring(5, 2) } else { '' })
        })
        $i++
    }
    $lstHistBar.ItemsSource = Convert-ListaIdioma $barras.ToArray()
    $lstHistBar.Visibility = if ($barras.Count -ge 2) { 'Visible' } else { 'Collapsed' }
    $iconoCat = @{ Hardware = 'E770'; Windows = 'E713'; Seguridad = 'EA18'; Rendimiento = 'EC4A' }
    $lstDiagCats.ItemsSource = Convert-ListaIdioma @($cats | ForEach-Object {
        $tono = FondoDeColor $_.Color
        [pscustomobject]@{ Nombre = $_.Nombre; Valor = $_.Valor; Color = $_.Color; Lleno = $_.Lleno; Vacio = $_.Vacio; Tinta = $_.Color; Fondo = $tono; Icono = (Glifo $(if ($iconoCat.ContainsKey($_.Nombre)) { $iconoCat[$_.Nombre] } else { 'E946' })) }
    })
    $lstDiag.ItemsSource = Convert-ListaIdioma @($prios | ForEach-Object { New-Hallazgo $_ })
    $txtDiagCuenta.Text = Tr ("$cosas · diagnóstico de $cuando")

    $script:UltimoHtml = "$($u.Html)"
    $script:UltimoTxt  = "$($u.Txt)"
    $btnDiagInforme.IsEnabled = [bool]$script:UltimoHtml
    if (-not $script:Trabajo) { $txtIniciar.Text = Tr ('Diagnosticar de nuevo') }
}

# --- Diagnóstico en segundo plano ----------------------------------------
$script:Sync = $null
$script:Trabajo = $null
$Timer = New-Object System.Windows.Threading.DispatcherTimer
$Timer.Interval = [TimeSpan]::FromMilliseconds(250)

function Start-Diagnostico {
    if ($script:TrabajoMod) { Show-Dialogo -Titulo 'Esperá a que termine' -Texto 'Hay una sección trabajando. Cuando termine, vas a poder empezar el diagnóstico.' -Si 'Entendido' -No '' -Icono 'E916'; return }
    if ($script:Trabajo) { return }
    $btnIniciar.IsEnabled = $false; $txtIniciar.Text = Tr ('Diagnosticando...')
    $rbNormal.IsEnabled = $false; $rbCompleto.IsEnabled = $false; $chkAnon.IsEnabled = $false
    $bxProgreso.Visibility = 'Visible'; $bxFin.Visibility = 'Collapsed'
    $txtLog.Clear(); Set-Barra $cDiagA $cDiagB 0; $txtPaso.Text = Tr ('Preparando...'); $txtDiagTiempo.Text = ''

    $script:Sync = [hashtable]::Synchronized(@{
        Log = New-Object 'System.Collections.Concurrent.ConcurrentQueue[string]'
        Paso = 0; Total = 17; Estado = 'Preparando'
        Resultado = $null; Archivos = $null; Error = $null; Terminado = $false
    })
    $iss = [initialsessionstate]::CreateDefault()
    $iss.ExecutionPolicy = 'Bypass'
    $rs = [runspacefactory]::CreateRunspace($iss)
    $rs.ApartmentState = 'STA'
    $rs.Open()
    $ps = [powershell]::Create()
    $ps.Runspace = $rs
    [void]$ps.AddScript({
        param($Ruta, $Completo, $Anon, $Sync)
        # Los números que muestra el módulo, como se escriben acá (370,1 GB). Los datos guardados usan la invariante.
        try { [Threading.Thread]::CurrentThread.CurrentCulture = [Globalization.CultureInfo]::GetCultureInfo('es-AR') } catch {}
        try { & $Ruta -Completo:$Completo -Anonimizar:$Anon -Sync $Sync | Out-Null }
        catch { $Sync.Error = '{0} | {1} | {2}' -f $_.Exception.Message, ("$($_.InvocationInfo.PositionMessage)" -replace '\s+', ' '), ($_.ScriptStackTrace -replace '\s+', ' ') }
        finally { $Sync.Terminado = $true }
    })
    [void]$ps.AddArgument((Join-Path $AppDir 'modules\Diagnostico.ps1'))
    [void]$ps.AddArgument([bool]$rbCompleto.IsChecked)
    [void]$ps.AddArgument([bool]$chkAnon.IsChecked)
    [void]$ps.AddArgument($script:Sync)
    $script:Trabajo = @{ PS = $ps; RS = $rs; H = $ps.BeginInvoke(); Inicio = Get-Date }
    Write-McKayLog 'App' ('Diagnóstico iniciado (modo {0})' -f $(if ($rbCompleto.IsChecked) { 'completo' } else { 'normal' }))
    $Timer.Start()
}

function Complete-Diagnostico {
    try { [void]$script:Trabajo.PS.EndInvoke($script:Trabajo.H) } catch {}
    try { $script:Trabajo.PS.Dispose(); $script:Trabajo.RS.Close() } catch {}
    $script:Trabajo = $null
    $btnIniciar.IsEnabled = $true; $txtIniciar.Text = Tr ('Diagnosticar de nuevo')
    $rbNormal.IsEnabled = $true; $rbCompleto.IsEnabled = $true; $chkAnon.IsEnabled = $true
    $bxProgreso.Visibility = 'Collapsed'
    $s = $script:Sync
    if ($s.Archivos) {
        $p = $s.Resultado.Puntaje
        $bdFinIco.Background = Pincel $Pal.OKT; $txtFinIco.Foreground = Pincel $Pal.OK; $txtFinIco.Text = Glifo 'E73E'
        $txtFin.Text = Tr ("Listo: $($p.Total) de 100")
        $txtFinSub.Text = Tr ("$($p.Veredicto)")
        $script:UltimoHtml = $s.Archivos.Html
        $script:UltimoTxt  = $s.Archivos.Txt
        $wpFin.Visibility = 'Visible'
        if (-not $Win.IsActive) { Show-Aviso -Titulo "Diagnóstico terminado: $($p.Total)/100" -Texto "$($p.Estado). $($p.Veredicto)" -Abrir $s.Archivos.Html }
    } else {
        $bdFinIco.Background = Pincel $Pal.BADT; $txtFinIco.Foreground = Pincel $Pal.BAD; $txtFinIco.Text = Glifo 'E7BA'
        $txtFin.Text = Tr ('El diagnóstico no pudo terminar')
        $txtFinSub.Text = Tr ("Detalle: $($s.Error)`nEl registro completo está en Acerca de (arriba a la derecha) > Ver registro de acciones.")
        $wpFin.Visibility = 'Collapsed'
        Write-McKayLog 'App' "Diagnóstico con error: $($s.Error)"
    }
    $bxFin.Visibility = 'Visible'
    Update-Inicio
}

$Timer.Add_Tick({
    $s = $script:Sync
    if (-not $s) { return }
    $linea = $null
    $sb = New-Object System.Text.StringBuilder
    while ($s.Log.TryDequeue([ref]$linea)) { [void]$sb.AppendLine($linea) }
    if ($sb.Length) { $txtLog.AppendText($sb.ToString()); $txtLog.ScrollToEnd() }
    Set-Barra $cDiagA $cDiagB ([math]::Min(99, 100 * $s.Paso / [math]::Max(1, $s.Total)))
    $seg = [int]((Get-Date) - $script:Trabajo.Inicio).TotalSeconds
    $txtPaso.Text = Tr ('{0} · paso {1} de {2}' -f $s.Estado, $s.Paso, $s.Total)
    $txtDiagTiempo.Text = Tr ('{0}:{1:00}' -f [math]::Floor($seg / 60), ($seg % 60))
    if ($s.Terminado) { $Timer.Stop(); Complete-Diagnostico }
})

# --- Módulos (analizar / elegir / aplicar) -----------------------------------
$script:ModActual = ''
$script:ModFase = ''
$script:ModEstado = ''
$script:TrabajoMod = $null
$script:SyncMod = $null
$script:ModItems = @()
$script:AnchoOk = $true
# Último análisis de cada sección: al volver a ella se muestra de nuevo, mientras no quede viejo
$script:Guardado = @{}
$MinutosAnalisis = 30
$script:UltimoTic = Get-Date; $script:UltimaSuspension = [datetime]::MinValue
# Si el reloj de la app estuvo parado un rato, la PC se suspendió (o hibernó) en el medio
$TimerSueno = New-Object System.Windows.Threading.DispatcherTimer
$TimerSueno.Interval = [TimeSpan]::FromSeconds(20)
$TimerSueno.Add_Tick({
    $ahora = Get-Date
    if (($ahora - $script:UltimoTic).TotalSeconds -gt 90) { $script:UltimaSuspension = $ahora; Write-McKayLog 'App' 'La PC volvió de suspenderse: los análisis anteriores quedan viejos' }
    $script:UltimoTic = $ahora
})
$TimerSueno.Start()
# ¿El análisis guardado sigue sirviendo? No, si pasó más de media hora o la PC se suspendió después.
# Recuperar archivos no vence: solo lee el disco, y al recuperar cada archivo se vuelve a revisar en el disco
# (si ya no está o algo lo pisó, se dice en ese momento). Así se puede dejar buscando de noche y recuperar de a poco.
function Test-AnalisisViejo { param($G, [string]$Clave = '')
    if (-not $G) { return $true }
    if ($Clave -eq 'Recuperar') { return $false }
    (((Get-Date) - $G.Fecha).TotalMinutes -gt $MinutosAnalisis) -or ($script:UltimaSuspension -gt $G.Fecha)
}
function Get-HaceCuanto { param([datetime]$F)
    $min = [int][math]::Floor(((Get-Date) - $F).TotalMinutes)
    if ($min -lt 1) { 'recién' } elseif ($min -eq 1) { 'hace 1 minuto' } elseif ($min -lt 60) { "hace $min minutos" } elseif ($F.Date -eq (Get-Date).Date) { "hoy a las $($F.ToString('HH:mm'))" } elseif ($F.Date -eq (Get-Date).Date.AddDays(-1)) { "ayer a las $($F.ToString('HH:mm'))" } else { "el $($F.ToString('dd/MM')) a las $($F.ToString('HH:mm'))" }
}
$TimerMod = New-Object System.Windows.Threading.DispatcherTimer
$TimerMod.Interval = [TimeSpan]::FromMilliseconds(250)

# Qué se ve en la página del módulo: inicio (sin analizar), lista, trabajando o fin
function Set-ModEstado { param([string]$E)
    $script:ModEstado = $E
    $bxModInicio.Visibility = if ($E -eq 'inicio') { 'Visible' } else { 'Collapsed' }
    # En la pantalla de inicio del módulo ya está "Analizar ahora": el botón de arriba aparece después
    $btnModAnalizar.Visibility = if ($E -eq 'inicio') { 'Collapsed' } else { 'Visible' }
    $hay = @($script:ModItems).Count -gt 0
    $bxModResumen.Visibility = if ($E -eq 'lista' -and -not $script:ModTablero -and -not $script:ModTiles -and -not $script:ModEspacio) { 'Visible' } else { 'Collapsed' }
    if ($E -ne 'lista') { $bxEspacio.Visibility = 'Collapsed'; $script:ModEspacio = $false }
    $lstTablero.Visibility = if ($E -eq 'lista' -and $script:ModTablero) { 'Visible' } else { 'Collapsed' }
    $bxModTiles.Visibility = if ($E -eq 'lista' -and $script:ModTiles) { 'Visible' } else { 'Collapsed' }
    $bxModLista.Visibility = if ($E -eq 'lista' -and $hay -and -not $script:ModTiles) { 'Visible' } else { 'Collapsed' }
    $bxModProg.Visibility = if ($E -eq 'trabajando') { 'Visible' } else { 'Collapsed' }
    $bxModFin.Visibility = if ($E -eq 'fin') { 'Visible' } else { 'Collapsed' }
    $btnModLog.Visibility = if ($E -eq 'trabajando' -or $E -eq 'fin') { 'Visible' } else { 'Collapsed' }
    if ($E -ne 'trabajando' -and $E -ne 'fin') { $txtModLog.Visibility = 'Collapsed'; $txtModLogBtn.Text = Tr ('Ver detalle técnico') }
    if ($E -ne 'lista') { $bxModPie.Visibility = 'Collapsed'; $spModHace.Visibility = 'Collapsed' }
    Update-Detalle
}

# Al volver a una sección: si el último análisis sigue sirviendo, se muestra igual que como quedó
function Restore-Analisis { param([string]$Clave)
    $script:AvisoViejo = $false
    $g = $script:Guardado[$Clave]
    if (-not $g) { return }
    if (Test-AnalisisViejo $g $Clave) {
        [void]$script:Guardado.Remove($Clave)
        $txtModUltima.Text = Tr ("El último análisis ($(Get-HaceCuanto $g.Fecha)) quedó viejo$(if ($script:UltimaSuspension -gt $g.Fecha) { ': la PC se suspendió después' } else { '' }). Analizá de nuevo para ver cómo está la PC ahora.")
        $script:AvisoViejo = $true
        Write-McKayLog 'App' "$Clave`: el análisis anterior quedó viejo, se pide analizar de nuevo"
        return
    }
    try {
        Show-ResultadoAnalisis @{ Items = $g.Items; Fase = $g.Fase }
        if ($null -ne $g.Marcas) {
            $script:EnLote = $true
            foreach ($i in $script:ModItems) { if ($i.VerCheck -eq 'Visible') { $i.Marcado = ($g.Marcas -contains $i.Id) } }
            $script:EnLote = $false
            Update-Seleccion
        }
        $txtModHace.Text = if ($Clave -eq 'Recuperar' -and $g.Fase -eq 'Resultados') { Tr ("Es la búsqueda de $(Get-HaceCuanto $g.Fecha). Cada archivo se vuelve a revisar en el disco al recuperarlo.") } else { Tr ("Es el análisis de $(Get-HaceCuanto $g.Fecha). Si cambiaste algo en la PC, tocá «Analizar de nuevo».") }
        $spModHace.Visibility = 'Visible'
    } catch {
        $script:EnLote = $false
        [void]$script:Guardado.Remove($Clave)
        Write-McKayLog 'App' "$Clave`: no se pudo mostrar el análisis anterior: $($_.Exception.Message)"
        Set-ModEstado 'inicio'
    }
}

function Show-Modulo { param([string]$Clave)
    if ($Clave -ne $script:ModActual) {
        # Lo que estaba marcado en la sección de la que se va, para dejarlo igual al volver
        $ant = $script:ModActual
        if ($ant -and $script:Guardado.ContainsKey($ant) -and $script:ModEstado -eq 'lista') { $script:Guardado[$ant].Marcas = @($script:ModItems | Where-Object { $_.Marcado } | ForEach-Object { $_.Id }) }
        $script:ModActual = $Clave
        $txtModTit.Text = Tr ($ModInfo[$Clave].T)
        $txtModSub.Text = Tr $(if ($ModSub.ContainsKey($Clave)) { $ModSub[$Clave] } else { '' })
        $txtModDesc.Text = Tr $(if ($ModCorto.ContainsKey($Clave)) { $ModCorto[$Clave] } else { $ModInfo[$Clave].D })
        $txtModIniIco.Text = Tr $(if ($NavIcono.ContainsKey($Clave)) { Glifo $NavIcono[$Clave] } else { Glifo 'E946' })
        $bxAurora.Visibility = if ($Clave -eq 'Recuperar') { 'Visible' } else { 'Collapsed' }
        # Detalles cobre del motor Aurora (solo en Recuperar archivos): filo del resumen y casillas marcadas de la lista
        $bxModResumen.Style = $Win.FindResource($(if ($Clave -eq 'Recuperar') { 'CardAurora' } else { 'Card' }))
        $lstMod.Resources['ChkOn'] = Pincel $(if ($Clave -eq 'Recuperar') { $Pal.AUR } else { $Pal.ACC })
        $txtDetNota.Text = Tr $(if ($ModNota.ContainsKey($Clave)) { $ModNota[$Clave] } else { 'Nada se aplica hasta que toques el botón de abajo.' })
        $txtModAnalizar.Text = Tr ('Analizar')
        $lstModRevisa.ItemsSource = Convert-ListaIdioma @(if ($ModRevisa.ContainsKey($Clave)) { foreach ($r in $ModRevisa[$Clave]) { [pscustomobject]@{ Ico = (Glifo $r[0]); T = $r[1] } } })
        $txtModDura.Text = Tr $(if ($ModDura.ContainsKey($Clave)) { $ModDura[$Clave] } else { '' })
        $txtModRevisaEtq.Visibility = if ($ModRevisa.ContainsKey($Clave)) { 'Visible' } else { 'Collapsed' }
        $btnModTodos.Visibility = if ($Clave -in 'Desinstalar', 'Asistente', 'Recuperar') { 'Collapsed' } else { 'Visible' }
        $lstMod.ItemsSource = $null
        $script:ModItems = @()
        $script:ModFase = ''
        $script:ModTablero = $false; $script:ModTiles = $false
        $bxModFiltro.Visibility = 'Collapsed'
        Set-ModEstado 'inicio'
        Restore-Analisis $Clave
    }
    elseif ($script:TrabajoMod -or $script:ModEstado -eq 'fin') { Write-McKayLog 'App' "Volvió a $Clave (estado: $($script:ModEstado))" }
    $pgModulo.Visibility = 'Visible'
    Update-AvisoAdmin
    if ($script:ModEstado -eq 'inicio' -and -not $script:AvisoViejo) { $txtModUltima.Text = Tr (Get-UltimaVez $Clave) }
    $script:AvisoViejo = $false
    if (($Clave -eq 'Asistente' -or $Clave -eq 'Espacio' -or $Clave -eq 'Recuperar') -and -not $script:TrabajoMod -and $script:ModEstado -eq 'inicio') { Start-Modulo 'Analizar' }
}

. (Join-Path $AppDir 'ui\Espacio.ps1')

# Recalcula el resumen, el texto del botón y el pie cada vez que cambia una casilla
function Update-Seleccion {
    # Un solo recorrido, sin tuberías: con miles de elementos (Recuperar) cada casilla responde al instante
    $eleg = New-Object System.Collections.Generic.List[object]; $marc = New-Object System.Collections.Generic.List[object]
    $bytes = 0.0
    foreach ($i in $script:ModItems) {
        if ($i.VerCheck -ne 'Visible' -or ($i.Oculto -and -not $script:VerOcultos)) { continue }
        $eleg.Add($i)
        if ($i.Marcado) { $marc.Add($i); $bytes += [double]$i.OrdenTam }
    }
    $n = $marc.Count
    $script:ModBytes = $bytes; $script:ModMarcados = $n

    $txtModSel.Text = Tr $(if ($eleg.Count) { "$n de $($eleg.Count) marcados" } else { '' })
    $btnModAplicar.IsEnabled = ($n -gt 0)
    $bxModPie.Visibility = if ($script:ModEstado -eq 'lista' -and $eleg.Count) { 'Visible' } else { 'Collapsed' }

    $totales = if ($script:ModActual -eq 'Espacio') { @($script:ModItems | Where-Object { $_.Id -like 'info:total:*' }) } else { @() }
    if ($script:ModActual -eq 'Espacio' -and $totales.Count) {
        $b = 0.0; foreach ($i in $totales) { $b += ConvertTo-Bytes $i.Tamano }
        $txtModResLbl.Text = Tr ('Ocupado en lo que revisaste'); $txtModResNum.Text = Tr (Format-Bytes $b)
        $txtModResSub.Text = Tr ('Tocá cada cosa para ver qué es y abrila para decidir vos.')
    } elseif (-not @($script:ModItems).Count) {
        $txtModResLbl.Text = Tr ('Resultado'); $txtModResNum.Text = Tr ('Todo en orden'); $txtModResSub.Text = Tr ('No hay nada para aplicar.')
    } elseif (-not $eleg.Count) {
        $txtModResLbl.Text = Tr ('Resultado'); $txtModResNum.Text = Tr ('Solo para leer'); $txtModResSub.Text = Tr ('No hay nada para aplicar: revisá la lista de abajo.')
    } elseif ($script:ModEspacio) {
        $txtModResLbl.Text = Tr ('Para borrar'); $txtModResNum.Text = Tr (Format-Bytes $bytes); $txtModResSub.Text = ''
        $txtModAplicar.Text = Tr $(if ($n) { "Borrar $(Format-Bytes $bytes)" } else { 'Borrar lo marcado' })
    } elseif ($script:ModFase -eq 'Elegir' -and $script:ModActual -eq 'Recuperar') {
        $resp = @($marc | Where-Object { $_.Id -like 'tipo:*' -and $_.Id -ne 'tipo:todo' })
        $txtModResLbl.Text = Tr ('Vas a buscar')
        $txtModResNum.Text = Tr $(if (-not $resp.Count) { 'De todo' } elseif ($resp.Count -eq 1) { ($resp[0].Titulo -split ' ')[0] } else { "$($resp.Count) tipos" })
        $faltanRec = @(Get-RecFaltan)
        $txtModResSub.Text = Tr $(if (-not @($marc | Where-Object { $_.Id -like 'disco:*' }).Count) { 'Elegí al menos un disco.' } else { Get-EstimacionRecuperar @($marc | ForEach-Object { $_.Id }) })
        if ($faltanRec.Count) { $txtModSel.Text = (Tr 'Falta elegir:') + ' ' + (@($faltanRec | ForEach-Object { Tr $_ }) -join ' · ') }
        $btnModAplicar.IsEnabled = $true
        $txtModAplicar.Text = Tr ('Buscar')
    } elseif ($script:ModFase -eq 'Elegir' -and $script:ModActual -eq 'Espacio') {
        $txtModResLbl.Text = Tr ('Elegidos'); $txtModResNum.Text = Tr ("$n"); $txtModResSub.Text = Tr ('Un disco entero tarda de 1 a 5 minutos.')
        $txtModAplicar.Text = Tr ('Revisar lo marcado')
    } elseif ($script:ModFase -eq 'Elegir') {
        $txtModResLbl.Text = Tr ('Elegidos'); $txtModResNum.Text = Tr ("$n"); $txtModResSub.Text = Tr ("de $($eleg.Count). Después vas a ver qué se hace con cada uno.")
        $txtModAplicar.Text = Tr ('Revisar lo marcado')
    } elseif ($script:ModActual -eq 'Limpiar') {
        $txtModResLbl.Text = Tr ('Podés liberar'); $txtModResNum.Text = Tr (Format-Bytes $bytes)
        try {
            $d = New-Object System.IO.DriveInfo ($env:SystemDrive.TrimEnd(':'))
            $txtModResSub.Text = Tr ("Disco C: $(Format-Bytes $d.AvailableFreeSpace) libres → $(Format-Bytes ($d.AvailableFreeSpace + $bytes))")
        } catch { $txtModResSub.Text = '' }
        $txtModAplicar.Text = Tr $(if ($n) { "Limpiar $(Format-Bytes $bytes)" } else { 'Limpiar' })
    } elseif ($script:ModActual -eq 'Actualizar') {
        $seg = @($marc | Where-Object { $_.GrupoEs -match '(?i)segur|soporte' }).Count
        $txtModResLbl.Text = Tr ('Para actualizar'); $txtModResNum.Text = Tr ("$n")
        $txtModResSub.Text = Tr $(if ($seg) { "$seg con fallas de seguridad o sin soporte" } else { "de $($eleg.Count) encontrados" })
        $txtModAplicar.Text = Tr $(if ($n -eq 1) { 'Actualizar 1' } else { "Actualizar $n" })
    } else {
        $txtModResLbl.Text = Tr $(if ($ModResumen.ContainsKey($script:ModActual)) { $ModResumen[$script:ModActual] } else { 'Marcados para aplicar' })
        $txtModResNum.Text = Tr ("$n")
        $txtModResSub.Text = Tr $(if ($bytes -gt 0) { "de $($eleg.Count) · $(Format-Bytes $bytes)" } elseif ($script:ModActual -eq 'Ficha') { "de $($eleg.Count) secciones" } elseif ($script:ModActual -eq 'Recuperar') { "de $($eleg.Count) encontrados" } else { "de $($eleg.Count) que se pueden aplicar" })
        $verbo = if ($ModVerbo.ContainsKey($script:ModActual)) { $ModVerbo[$script:ModActual] } else { 'Aplicar' }
        $txtModAplicar.Text = Tr $(if ($script:ModActual -in $ModSinConfirmar) { $verbo } else { "$verbo ($n)" })
    }
    Update-Detalle
}

# Panel derecho con el elemento elegido de la lista
function Update-Detalle {
    $ver = ($script:ModEstado -eq 'lista') -and (@($script:ModItems).Count -gt 0) -and $script:AnchoOk -and -not $script:ModTiles
    $bxModDet.Visibility = if ($ver) { 'Visible' } else { 'Collapsed' }
    if (-not $ver) { return }
    $it = $lstMod.SelectedItem
    if (-not $it) {
        $spDetVacio.Visibility = 'Visible'; $spDet.Visibility = 'Collapsed'
        $nVis = 0; $nAp = 0; $nMa = 0
        foreach ($o in $script:ModItems) {
            if ($o.Oculto -and -not $script:VerOcultos) { continue }
            $nVis++
            if ($o.VerCheck -eq 'Visible') { $nAp++; if ($o.Marcado) { $nMa++ } }
        }
        $nLe = $nVis - $nAp
        $partes = @(); if ($nAp) { $partes += "$nMa de $nAp marcados para aplicar" }; if ($nLe) { $partes += "$nLe para leer" }
        $txtDetVacioSub.Text = Tr ("Tocá un elemento de la lista para ver qué es y qué pasa si lo aplicás.`n`nEn esta lista: $($partes -join ' y ').")
        return
    }
    $spDetVacio.Visibility = 'Collapsed'; $spDet.Visibility = 'Visible'
    $txtDetIco.Text = Tr ($it.Icono)
    $txtDetIco.Foreground = Pincel $it.Tinta
    $bdDetIco.Background = Pincel $it.Fondo
    $txtDetTit.Text = Tr ($it.Titulo)
    $txtDetGrupo.Text = Tr $(if ($it.Tamano) { "$($it.Grupo) · $($it.Tamano)" } else { $it.Grupo })
    $txtDetDet.Text = Tr $(if ($it.Detalle) { $it.Detalle } else { 'Sin más detalle.' })
    if ($it.VerCheck -ne 'Visible') { $txtDetEstado.Text = Tr ('Para leer'); $txtDetEstado.Foreground = Pincel $Pal.MUTE; $bdDetEstado.Background = Pincel $Pal.GRAYT }
    elseif ($it.Marcado) { $txtDetEstado.Text = Tr ('Se va a aplicar'); $txtDetEstado.Foreground = Pincel $Pal.OK; $bdDetEstado.Background = Pincel $Pal.OKT }
    else { $txtDetEstado.Text = Tr ('No se toca'); $txtDetEstado.Foreground = Pincel $Pal.MUTE; $bdDetEstado.Background = Pincel $Pal.GRAYT }
    $btnDetAbrir.Visibility = if ($it.Url) { 'Visible' } else { 'Collapsed' }
    $btnDetAbrir.Tag = $it.Url
}

function Set-ModFin { param([string]$Tipo, [string]$Titulo, [string]$Texto, [bool]$Reinicio = $false)
    switch ($Tipo) {
        'ok'     { $bdModFinIco.Background = Pincel $Pal.OKT; $txtModFinIco.Foreground = Pincel $Pal.OK; $txtModFinIco.Text = Glifo 'E73E' }
        'cancel' { $bdModFinIco.Background = Pincel $Pal.GRAYT; $txtModFinIco.Foreground = Pincel $Pal.MUTE; $txtModFinIco.Text = Glifo 'E711' }
        'aviso'  { $bdModFinIco.Background = Pincel $Pal.WARNT; $txtModFinIco.Foreground = Pincel $Pal.WARN; $txtModFinIco.Text = Glifo 'E7BA' }
        default  { $bdModFinIco.Background = Pincel $Pal.BADT; $txtModFinIco.Foreground = Pincel $Pal.BAD; $txtModFinIco.Text = Glifo 'E7BA' }
    }
    $txtModFin.Text = Tr ($Titulo)
    $txtModFinSub.Text = Tr ($Texto + $(if ($Reinicio) { "`n`nHace falta reiniciar la PC para terminar." } else { '' }))
    $btnModReiniciar.Visibility = if ($Reinicio) { 'Visible' } else { 'Collapsed' }
    $btnModComoAdmin.Visibility = 'Collapsed'
    $btnModOtra.Content = Tr $(if ($script:ModActual -eq 'Recuperar' -and $script:Guardado.ContainsKey('Recuperar') -and $script:Guardado['Recuperar'].Fase -eq 'Resultados') { 'Recuperar otra cosa' } else { 'Analizar de nuevo' })
    # Si algo salió mal (o se cortó), se puede reportar desde acá con lo que mostró la app
    $btnModReportar.Visibility = if ($Tipo -ne 'ok') { 'Visible' } else { 'Collapsed' }
    $script:FinMostrado = "$Titulo`n$Texto".Trim()
    Set-ModEstado 'fin'
}

function Start-Modulo { param([string]$Modo, [string[]]$Ids = @(), [string[]]$Desmarcados = @())
    if ($script:Trabajo) { Show-Dialogo -Titulo 'Esperá a que termine el diagnóstico' -Texto 'Cuando termine, vas a poder seguir.' -Si 'Entendido' -No '' -Icono 'E916'; return }
    if ($script:TrabajoMod) { return }
    $btnModAnalizar.IsEnabled = $false; $btnModAplicar.IsEnabled = $false
    if ($script:ModActual -eq 'Recuperar') { Set-SinSuspender $true }   # la búsqueda a fondo puede durar horas
    $enCurso = @{ Espacio = 'Borrando'; Historial = 'Deshaciendo'; Ficha = 'Generando la ficha'; Desinstalar = 'Desinstalando'; Limpiar = 'Limpiando'; Actualizar = 'Actualizando'; Optimizar = 'Optimizando'; Seguridad = 'Arreglando'; Reparar = 'Reparando'; Drivers = 'Instalando drivers'; Mantenimiento = 'Haciendo el mantenimiento' }
    $bdModBarra.Background = if ($script:ModActual -eq 'Recuperar') { Pincel $Pal.AUR } else { Pincel $Pal.ACC }
    $txtModProgTit.Text = Tr $(if ($script:ModActual -eq 'Recuperar' -and @($Ids).Count) { if ($Modo -eq 'Ejecutar') { 'Recuperando con el motor Aurora' } else { 'El motor Aurora está buscando tus archivos' } } elseif ($Modo -eq 'Ejecutar') { if ($enCurso.ContainsKey($script:ModActual)) { $enCurso[$script:ModActual] } else { 'Aplicando lo marcado' } } elseif (@($Ids).Count) { 'Preparando la revisión' } else { 'Analizando' })
    $txtModLog.Clear(); Set-Barra $cModA $cModB 0; $txtModPaso.Text = Tr ('Preparando...'); $txtModTiempo.Text = ''
    Set-ModEstado 'trabajando'
    # En el menú se ve qué sección está trabajando, para volver a ella desde cualquier página
    $bA = $Win.FindName("bdgB$($script:ModActual)")
    $script:BadgeAntes = if ($bA -and $bA.Visibility -eq 'Visible') { "$($Win.FindName("bdg$($script:ModActual)").Text)" } else { '' }
    Set-Badge $script:ModActual 'en curso'
    $script:SyncMod = [hashtable]::Synchronized(@{
        Log = New-Object 'System.Collections.Concurrent.ConcurrentQueue[string]'
        Paso = 0; Total = 1; Estado = 'Preparando'; Modo = $Modo
        Items = $null; Resumen = $null; Error = $null; Terminado = $false; Cancelado = $false; PidExterno = 0; Fase = ''; DirElevado = ''
    })
    # Aplicar siempre pide permisos (salvo la ficha); algunas revisiones también, porque Windows solo se las muestra a un administrador
    $elevar = -not (Test-Admin) -and (($Modo -eq 'Ejecutar' -and $script:ModActual -ne 'Ficha') -or ($Modo -eq 'Analizar' -and $script:ModActual -in 'Limpiar', 'Reparar', 'Seguridad', 'Mantenimiento', 'Rendimiento') -or ($Modo -eq 'Analizar' -and $script:ModActual -eq 'Recuperar' -and @($Ids).Count))
    if ($elevar) { $txtModPaso.Text = Tr ('Windows te va a pedir permiso de administrador...') }
    $btnModCancelar.IsEnabled = $true
    $iss = [initialsessionstate]::CreateDefault()
    $iss.ExecutionPolicy = 'Bypass'
    $rs = [runspacefactory]::CreateRunspace($iss)
    $rs.ApartmentState = 'STA'
    $rs.Open()
    $ps = [powershell]::Create()
    $ps.Runspace = $rs
    [void]$ps.AddScript({
        param($Ruta, $Modo, $Ids, $Desm, $Sync, $Elevar, $Ayudante, $Ses)
        try { [Threading.Thread]::CurrentThread.CurrentCulture = [Globalization.CultureInfo]::GetCultureInfo('es-AR') } catch {}
        if ($Elevar) {
            # Lo corre core\Elevado.ps1 con permisos (Windows pregunta una sola vez: el mismo ayudante sirve para los
            # trabajos siguientes); acá solo se pasa su progreso a la ventana
            try {
                . (Join-Path (Split-Path -Parent $Ayudante) 'ElevadoCliente.ps1')
                Invoke-ConPermisos -Ruta $Ruta -Modo $Modo -Ids $Ids -Desm $Desm -Sync $Sync -Ses $Ses -Ayudante $Ayudante
            }
            catch { $Sync.Error = '{0} | {1}' -f $_.Exception.Message, ("$($_.InvocationInfo.PositionMessage)" -replace '\s+', ' ') }
            finally { $Sync.Terminado = $true }
            return
        }
        try { & $Ruta -Modo $Modo -Ids $Ids -Desmarcados $Desm -Sync $Sync | Out-Null }
        catch { $Sync.Error = '{0} | {1}' -f $_.Exception.Message, ("$($_.InvocationInfo.PositionMessage)" -replace '\s+', ' ') }
        finally { $Sync.Terminado = $true }
    })
    [void]$ps.AddArgument((Join-Path $AppDir ('modules\' + $ModInfo[$script:ModActual].S)))
    [void]$ps.AddArgument($Modo)
    [void]$ps.AddArgument([string[]]@($Ids))
    [void]$ps.AddArgument([string[]]@($Desmarcados))
    [void]$ps.AddArgument($script:SyncMod)
    [void]$ps.AddArgument([bool]$elevar)
    [void]$ps.AddArgument((Join-Path $AppDir 'core\Elevado.ps1'))
    [void]$ps.AddArgument($script:SesionElev)
    $script:TrabajoMod = @{ PS = $ps; RS = $rs; H = $ps.BeginInvoke(); Inicio = Get-Date }
    Write-McKayLog $script:ModActual ("{0} iniciado ({1})" -f $Modo, (Plural @($Ids).Count 'ítem' 'ítems'))
    $TimerMod.Start()
}

# Ayudante con permisos compartido: Windows pide permiso una sola vez y sirve para los trabajos siguientes
# Cómo abrir la app como administrador cuando Windows no deja pedir permisos desde adentro
$TextoComoAdmin = "Para usarla:`n1. Cerrá McKay System.`n2. Buscalo en el menú Inicio, hacé clic derecho y elegí «Ejecutar como administrador» (puede estar dentro de «Más»).`n3. Volvé a esta sección y tocá el botón de nuevo.`n`nSi Windows te pide una contraseña, es la de una cuenta de administrador de esta PC."
$script:SesionElev = [hashtable]::Synchronized(@{ Dir = ''; N = 0 })

# --- Ícono en el escritorio (versión de Microsoft Store: la Store no lo crea sola) -----------------------
$IconoEscritorio = Join-Path ([Environment]::GetFolderPath('Desktop')) 'McKay System.lnk'
# Identificador de la app de la Store (nombre del paquete + editor + app), sacado de la carpeta donde está instalada
function Get-AumidStore {
    $partes = (Split-Path -Leaf (Split-Path -Parent $McKayAppDir)) -split '_'
    if ($partes.Count -ge 5 -and $partes[0] -and $partes[-1]) { return "$($partes[0])_$($partes[-1])!McKaySystem" }
    $p = Get-AppxPackage -Name 'juangates.McKaySystem' -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($p) { return "$($p.PackageFamilyName)!McKaySystem" }
    return ''
}
function New-IconoEscritorio {
    $aumid = Get-AumidStore
    if (-not $aumid) { throw 'No se encontró McKay System entre las apps instaladas.' }
    $sh = New-Object -ComObject WScript.Shell
    $sc = $sh.CreateShortcut($IconoEscritorio)
    $sc.TargetPath = Join-Path $env:windir 'explorer.exe'
    $sc.Arguments = "shell:AppsFolder\$aumid"
    $sc.IconLocation = (Join-Path $McKayAppDir 'McKaySystem.ico') + ',0'
    $sc.Description = 'McKay System: diagnóstico y mantenimiento de Windows'
    $sc.Save()
    Write-McKayLog 'App' 'Ícono creado en el escritorio'
}
# La Store instala cada versión en otra carpeta: el dibujo del ícono se actualiza para que no quede en blanco
function Update-IconoEscritorio {
    if (-not $McKayStore -or -not (Test-Path -LiteralPath $IconoEscritorio)) { return }
    try {
        $sc = (New-Object -ComObject WScript.Shell).CreateShortcut($IconoEscritorio)
        $ico = (Join-Path $McKayAppDir 'McKaySystem.ico') + ',0'
        if ($sc.Arguments -like 'shell:AppsFolder*' -and $sc.IconLocation -ne $ico) { $sc.IconLocation = $ico; $sc.Save() }
    } catch {}
}
# Se ofrece una sola vez, la primera vez que se abre (nunca se crea sin preguntar)
function Show-OfertaIcono {
    if (-not $McKayStore) { return }
    $a = Get-AjustesApp
    if ($a.IconoPreguntado -or (Test-Path -LiteralPath $IconoEscritorio)) { return }
    $a | Add-Member -NotePropertyName IconoPreguntado -NotePropertyValue $true -Force; Save-AjustesApp $a
    Show-Dialogo -Titulo '¿Querés un ícono en el escritorio?' -Texto 'Así abrís McKay System más rápido. Si ahora no, lo podés crear cuando quieras desde Acerca de › Ajustes.' -Si 'Crear ícono' -No 'No, gracias' -Icono 'E8FC' -Tono 'Verde' -AlAceptar {
        try { New-IconoEscritorio } catch { Show-Dialogo -Titulo 'No se pudo crear el ícono' -Texto "Podés usar el menú Inicio: buscá «McKay System» y, con clic derecho, «Anclar a Inicio» o «Anclar a la barra de tareas».`n`nDetalle: $($_.Exception.Message)" -Si 'Entendido' -No '' -Icono 'E7BA' -Tono 'Ambar' }
    }
}
$gridIconoEsc.Visibility = if ($McKayStore) { 'Visible' } else { 'Collapsed' }
$btnIconoEsc.Add_Click({
    try { New-IconoEscritorio; $txtAjGuardado.Text = Tr ('Listo: el ícono quedó en tu escritorio.') }
    catch { $txtAjGuardado.Text = Tr ("No se pudo crear el ícono: $($_.Exception.Message)") }
})
try { Update-IconoEscritorio } catch {}

# --- Guía de bienvenida (la primera vez que se abre la app) -------------------------------------
$Bienvenida = @(
    @{ I = 'E770'; T = 'Te damos la bienvenida a McKay System'; X = 'Revisa tu PC, te explica en palabras simples qué tiene y te ayuda a mantenerla en forma. Nada cambia sin tu permiso.' }
    @{ I = 'E95E'; T = 'Sabé cómo está tu PC'; X = 'Diagnóstico revisa el hardware, los discos, Windows y la seguridad, y te da un puntaje de 0 a 100 con lo que conviene hacer primero.' }
    @{ I = 'E897'; T = '¿Algo anda mal?'; X = 'En «¿Qué le pasa a mi PC?» elegís el síntoma (anda lenta, no hay internet, no se escucha) y revisa solo eso, de lo más simple a lo más profundo.' }
    @{ I = 'E73A'; T = 'Primero mirás, después decidís'; X = 'Cada sección analiza y te muestra una lista. Tocá cualquier ítem para ver qué es y qué pasa si lo aplicás. Lo que podría ser tuyo viene sin marcar, y todo se deshace desde el Historial de cambios.' }
    @{ I = 'E945'; T = 'Todo de una vez, cuando quieras'; X = 'Mantenimiento completo revisa seguridad, actualizaciones, limpieza, Windows y drivers juntos y deja marcado solo lo recomendado. Abajo a la izquierda están los Ajustes, con los colores y la ayuda.' }
)
$script:BvPaso = 0
function Show-PasoBienvenida {
    $n = $script:BvPaso; $p = $Bienvenida[$n]
    $txtBvIco.Text = Glifo $p.I; $txtBvTit.Text = Tr ($p.T); $txtBvTxt.Text = Tr ($p.X)
    $txtBvPaso.Text = Tr ("$($n + 1) de $($Bienvenida.Count)")
    $spBvPuntos.Children.Clear()
    for ($i = 0; $i -lt $Bienvenida.Count; $i++) {
        $d = New-Object System.Windows.Controls.Border
        $d.Height = 8; $d.Width = if ($i -eq $n) { 22 } else { 8 }; $d.CornerRadius = New-Object System.Windows.CornerRadius(4)
        $d.Margin = New-Object System.Windows.Thickness(3, 0, 3, 0)
        $d.Background = if ($i -eq $n) { Pincel $Pal.ACC } else { Pincel $Pal.LINE }
        [void]$spBvPuntos.Children.Add($d)
    }
    $btnBvAtras.Visibility = if ($n -gt 0) { 'Visible' } else { 'Collapsed' }
    $ult = $n -eq $Bienvenida.Count - 1
    $btnBvSig.Content = Tr $(if ($ult) { 'Empezar' } else { 'Siguiente' })
    $btnBvSaltar.Visibility = if ($ult) { 'Hidden' } else { 'Visible' }
}
function Show-Bienvenida { $script:BvPaso = 0; Show-PasoBienvenida; $ovBienvenida.Visibility = 'Visible'; [void]$btnBvSig.Focus() }
function Close-Bienvenida {
    $ovBienvenida.Visibility = 'Collapsed'
    $a = Get-AjustesApp
    if (-not $a.GuiaVista) {
        $a | Add-Member -NotePropertyName GuiaVista -NotePropertyValue $true -Force; Save-AjustesApp $a
        try { Show-OfertaIcono } catch {}   # en la versión de la Store, después se ofrece el ícono del escritorio
    }
}
$btnBvSig.Add_Click({ if ($script:BvPaso -lt $Bienvenida.Count - 1) { $script:BvPaso++; Show-PasoBienvenida } else { Close-Bienvenida } })
$btnBvAtras.Add_Click({ if ($script:BvPaso -gt 0) { $script:BvPaso--; Show-PasoBienvenida } })
$btnBvSaltar.Add_Click({ Close-Bienvenida })
$btnVerGuia.Add_Click({ Show-Bienvenida })
$btnSoporteWeb.Add_Click({ Start-Process ($McKayWeb.TrimEnd('/') + '/soporte.html') })
# Licencia que hay que aceptar. Si algún día la licencia cambia de forma importante, se cambia este texto
# y se vuelve a pedir una vez a todos.
$McKayTerminos = 'Orion-2.0'
function Test-TerminosAceptados { "$((Get-AjustesApp).TerminosAceptados)" -eq $McKayTerminos }
$btnTerAceptar.Add_Click({
    $a = Get-AjustesApp
    $a | Add-Member -NotePropertyName TerminosAceptados -NotePropertyValue $McKayTerminos -Force
    $a | Add-Member -NotePropertyName TerminosFecha -NotePropertyValue ((Get-Date).ToString('yyyy-MM-dd HH:mm')) -Force
    Save-AjustesApp $a
    Write-McKayLog 'App' "Licencia aceptada ($McKayTerminos)"
    $ovTerminos.Visibility = 'Collapsed'
    if (-not $Prueba) { Show-AlAbrir }
})
$btnTerSalir.Add_Click({ $Win.Close() })
$btnTerLeer.Add_Click({ Show-Licencia })
# Primero la licencia (si todavía no la aceptó); después, solo la primera vez, la guía (y el ícono); si no, las novedades
function Show-AlAbrir {
    if (-not (Test-TerminosAceptados)) { $ovTerminos.Visibility = 'Visible'; [void]$btnTerAceptar.Focus(); return }
    $a = Get-AjustesApp
    $nueva = -not "$($a.UltimaVersionVista)" -and -not $a.GuiaVista   # recién instalada (nunca se abrió)
    if ($nueva) { [void](Show-Novedades); Show-Bienvenida; return }
    # A quien ya la usaba no se le muestra la guía al actualizar (está en Ajustes por si la quiere ver)
    if (-not $a.GuiaVista) { $a | Add-Member -NotePropertyName GuiaVista -NotePropertyValue $true -Force; Save-AjustesApp $a }
    $hubo = Show-Novedades
    if (-not $hubo) { try { Show-OfertaIcono } catch {} }
}

# --- Abrir como administrador: guía con dibujos y aviso en las secciones que lo necesitan --------------
# El aviso aparece recién cuando ya se sabe que en esta PC la app no puede pedir permisos sola
$script:SinElevacion = [bool](Get-AjustesApp).SinElevacion
function Set-SinElevacion {
    if ($script:SinElevacion) { return }
    $script:SinElevacion = $true
    $a = Get-AjustesApp; $a | Add-Member -NotePropertyName SinElevacion -NotePropertyValue $true -Force; Save-AjustesApp $a
}
function Update-AvisoAdmin {
    $ver = $script:SinElevacion -and -not (Test-Admin) -and $script:ModActual -and $script:ModActual -ne 'Ficha'
    $bxModAdmin.Visibility = if ($ver) { 'Visible' } else { 'Collapsed' }
}
function Show-GuiaAdmin {
    $btnAdminCerrarApp.IsEnabled = -not ($script:TrabajoMod -or $script:Trabajo)
    $txtAdminEstado.Text = Tr $(if ($btnAdminCerrarApp.IsEnabled) { 'Cuando la abras así, todas las secciones funcionan sin volver a pedir permiso.' } else { 'Hay algo trabajando: cuando termine, cerrá la app y seguí estos pasos.' })
    $ovAdmin.Visibility = 'Visible'
    [void]$btnAdminListo.Focus()
}
$btnAdminListo.Add_Click({ $ovAdmin.Visibility = 'Collapsed' })
$btnAdminCerrarApp.Add_Click({ Write-McKayLog 'App' 'Se cerró para abrirla como administrador'; $script:CerrarYa = $true; $Win.Close() })
$btnModAdminVer.Add_Click({ Show-GuiaAdmin })
$btnModComoAdmin.Add_Click({ Show-GuiaAdmin })

# Muestra la lista de un análisis (recién hecho, o el último guardado al volver a la sección)
function Show-ResultadoAnalisis { param($s)
    # Agrupar respetando el orden en que el módulo mandó los grupos
    $ordenGrupos = New-Object System.Collections.Generic.List[string]
    foreach ($i in @($s.Items)) { if (-not $ordenGrupos.Contains("$($i.Grupo)")) { $ordenGrupos.Add("$($i.Grupo)") } }
    $todosItems = @($s.Items)
    $ordenados = New-Object System.Collections.Generic.List[object]
    foreach ($og in $ordenGrupos) { foreach ($i in $todosItems) { if ("$($i.Grupo)" -eq $og) { $ordenados.Add($i) } } }
    $lista = New-Object System.Collections.Generic.List[object]
    $cacheEst = @{}
    foreach ($i in $ordenados) {
        $it = New-Object McKay.Item
        $it.Id = "$($i.Id)"; $it.Grupo = "$($i.Grupo)"; $it.Titulo = "$($i.Titulo)"; $it.Detalle = "$($i.Detalle)"; $it.Tamano = "$($i.Tamano)"; $it.Url = "$($i.Url)"
        $esLink = [bool]$it.Url
        $esInfo = $it.Id -like 'info:*'
        $it.VerBoton = if ($esLink) { 'Visible' } else { 'Collapsed' }
        $it.TextoBoton = if ($it.Url -like 'mckay:*' -and $NavTitulo.ContainsKey($it.Url.Substring(6))) { "Ir a $($NavTitulo[$it.Url.Substring(6)])" } else { 'Abrir' }
        $esBorrable = $it.Id -like 'del:*'       # Qué ocupa el disco: tiene casilla y también botón Abrir
        $it.VerCheck = if ($esInfo -or ($esLink -and -not $esBorrable)) { 'Hidden' } else { 'Visible' }
        $it.Marcado = [bool]$i.Marcado -and -not $esInfo -and ($esBorrable -or -not $esLink)
        # El estilo depende solo del grupo: se calcula una vez por grupo, no por cada elemento
        $kEst = "$($script:ModActual)|$($it.Grupo)"
        if ($cacheEst.ContainsKey($kEst)) { $est = $cacheEst[$kEst][0]; $script:EstiloGenerico = $cacheEst[$kEst][1] }
        else { $est = Get-EstiloGrupo $it.Grupo $script:ModActual; $cacheEst[$kEst] = @($est, $script:EstiloGenerico) }
        if ($script:EstiloGenerico -and $Prueba) { [void]$script:GruposGenericos.Add("$($script:ModActual): $($it.Grupo)") }
        $it.Icono = $est[0]; $it.Tinta = $est[1][0]; $it.Fondo = $est[1][1]
        # Cada síntoma de "¿Qué le pasa a mi PC?" con su propio ícono
        # Resultados de "¿Qué le pasa a mi PC?": el grupo lleva el ícono de su síntoma
        if ($script:ModActual -eq 'Asistente' -and $it.Id -notlike 'sintoma:*' -and $script:GrupoSintoma.ContainsKey($it.Grupo)) {
            $is = $IconosSintoma[$script:GrupoSintoma[$it.Grupo]]
            $it.Icono = Glifo $is[0]; $it.Tinta = $Tonos[$is[1]][0]; $it.Fondo = $Tonos[$is[1]][1]
        }
        if ($it.Id -like 'sintoma:*' -and $IconosSintoma.ContainsKey($it.Id.Substring(8))) {
            $script:GrupoSintoma[$it.Titulo] = $it.Id.Substring(8)
            $is = $IconosSintoma[$it.Id.Substring(8)]
            $it.Icono = Glifo $is[0]; $it.Tinta = $Tonos[$is[1]][0]; $it.Fondo = $Tonos[$is[1]][1]
        }
        # Ícono real del programa y claves para ordenar
        if ($i.Imagen) { $img = Get-IconoPrograma "$($i.Imagen)"; if ($img) { $it.Imagen = $img; $it.Icono = ''; $it.Fondo = 'Transparent' } }
        $it.OrdenTam = ConvertTo-Bytes $it.Tamano
        $it.OrdenFecha = if ($i.Fecha) { [long]$i.Fecha } else { 0 }
        $it.Oculto = [bool]$i.Oculto
        # Lo que se muestra va en el idioma elegido; el castellano queda guardado para la lógica de la app
        $it.GrupoEs = $it.Grupo; $it.TituloEs = $it.Titulo; $it.DetalleEs = $it.Detalle
        # El nombre de un archivo encontrado por Recuperar es un dato: no se traduce
        $esDato = "$($it.Id)" -match '^(rec|papelera|copia|version)\|'
        if ($McKayIdioma -ne 'es') { $it.Grupo = Tr $it.Grupo; if (-not $esDato) { $it.Titulo = Tr $it.Titulo }; $it.Detalle = Tr $it.Detalle; $it.Tamano = Tr $it.Tamano; $it.TextoBoton = Tr $it.TextoBoton }
        $lista.Add($it)
    }
    # Mediciones como tablero (Internet y red, Rendimiento)
    $script:ModTablero = $false
    $lstTablero.ItemsSource = $null
    if ($Tableros.ContainsKey($script:ModActual)) {
        $tab = $Tableros[$script:ModActual]
        $tarjetas = New-Object System.Collections.Generic.List[object]
        foreach ($k in $tab.Keys) {
            $m = $lista | Where-Object { $_.Id -eq $k } | Select-Object -First 1
            if (-not $m -or -not $m.Tamano) { continue }
            $sub = ''; $col = $Pal.MUTE
            if ($m.DetalleEs -match '(\d+\s*%\s*(mejor|peor)[^.]*anterior)') { $sub = $matches[1]; $col = if ($matches[2] -eq 'mejor') { $Pal.OK } else { $Pal.BAD } }
            elseif ($m.DetalleEs -match '(?i)(igual que la vez anterior)') { $sub = $matches[1] }
            elseif ($m.TituloEs -match '([\d.,]+) % perdidos') { if ($matches[1] -match '^0([.,]0+)?$') { $sub = 'Sin paquetes perdidos'; $col = $Pal.OK } else { $sub = "$($matches[1]) % de paquetes perdidos"; $col = $Pal.WARN } }
            elseif ($k -in 'info:cpu1', 'info:disco') { $sub = (($m.Detalle -split '(?<=\.)\s')[0]).TrimEnd('.'); if ($sub.Length -gt 60) { $sub = $sub.Substring(0, 57) + '...' } }
            else { $sub = 'Primera medición: la próxima se compara' }
            $tarjetas.Add([pscustomobject]@{ Ico = (Glifo $tab[$k][0]); Etiqueta = (Tr $tab[$k][1]); Valor = $m.Tamano; Sub = (Tr $sub); Color = $col; Det = "$($m.Titulo). $($m.Detalle)" })
            [void]$lista.Remove($m)
        }
        if ($tarjetas.Count) { $lstTablero.ItemsSource = Convert-ListaIdioma $tarjetas.ToArray(); $script:ModTablero = $true }
    }
    $script:ModItems = $lista.ToArray()
    $lstMod.ItemsSource = $script:ModItems
    $lstMod.Items.Filter = $null
    $lstMod.Items.SortDescriptions.Clear()
    $lstMod.Items.GroupDescriptions.Clear()
    $lstMod.Items.GroupDescriptions.Add((New-Object System.Windows.Data.PropertyGroupDescription 'Grupo'))
    # Asistente: los síntomas se eligen con tarjetas grandes
    $script:ModTiles = ($script:ModActual -eq 'Asistente' -and "$($s.Fase)" -eq 'Elegir' -and @($script:ModItems | Where-Object { $_.Id -like 'sintoma:*' }).Count)
    $lstTiles.ItemsSource = if ($script:ModTiles) { @($script:ModItems | Where-Object { $_.Id -like 'sintoma:*' }) } else { $null }
    $script:EspTab = ''; $script:EspDisco = 'todos'
    Show-EspacioPanel
    # Buscador y orden para listas de programas
    $conFiltro = ($script:ModActual -eq 'Desinstalar' -and "$($s.Fase)" -eq 'Elegir') -or ($script:ModActual -eq 'Recuperar' -and "$($s.Fase)" -eq 'Resultados')
    $bxModFiltro.Visibility = if ($conFiltro) { 'Visible' } else { 'Collapsed' }
    $spModTipo.Visibility = if ($script:ModActual -eq 'Desinstalar') { 'Visible' } else { 'Collapsed' }
    $txtModFiltroPh.Text = Tr $(if ($script:ModActual -eq 'Recuperar') { 'Buscar por nombre' } else { 'Buscar un programa' })
    if ($conFiltro) {
        # Texto de búsqueda sin acentos, calculado una sola vez por programa
        foreach ($it in $script:ModItems) { $it.Busca = (Get-SinAcentos "$($it.Titulo) $($it.Detalle)").ToLower() }
        $script:Orden = 'az'; $script:Tipo = 'todos'; $script:VerOcultos = $false; $txtModFiltro.Text = ''; $script:TimerFiltro.Stop(); Update-FiltroOrden
    }
    $script:ModFase = "$($s.Fase)"
    if ($script:ModActual -eq 'Recuperar') {
        $verTodo = if ("$($s.Fase)" -eq 'Resultados') { 'Visible' } else { 'Collapsed' }
        $btnModTodos.Visibility = $verTodo; $btnModNinguno.Visibility = $verTodo
    } else { $btnModNinguno.Visibility = 'Visible' }
    $txtModAnalizar.Text = Tr $(if ($script:ModActual -eq 'Recuperar' -and $s.Fase -eq 'Resultados') { 'Buscar otra cosa' } elseif ($s.Fase -eq 'Elegir') { 'Empezar de nuevo' } else { 'Analizar de nuevo' })
    $txtModAplicar.Text = Tr ('Aplicar lo marcado')
    Set-ModEstado 'lista'
    Update-Seleccion
    if ($script:ModActual -eq 'Limpiar') { Set-Badge 'Limpiar' $(if ($script:ModBytes -gt 0) { Format-Bytes $script:ModBytes } else { '' }) }
    if ($script:ModActual -eq 'Actualizar') { Set-Badge 'Actualizar' $(if ($script:ModMarcados -gt 0) { "$($script:ModMarcados)" } else { '' }) }
}

function Complete-Modulo {
    Set-Badge $script:ModActual $script:BadgeAntes
    try {
        $dur = [int]((Get-Date) - $script:TrabajoMod.Inicio).TotalSeconds
        Write-McKayLog $script:ModActual ("{0} terminó a los {1} s (último paso: {2})" -f $script:SyncMod.Modo, $dur, $script:SyncMod.Estado)
    } catch {}
    try { [void]$script:TrabajoMod.PS.EndInvoke($script:TrabajoMod.H) } catch {}
    try { $script:TrabajoMod.PS.Dispose(); $script:TrabajoMod.RS.Close() } catch {}
    $script:TrabajoMod = $null
    $btnModAnalizar.IsEnabled = $true
    $s = $script:SyncMod
    # Después de aplicar, lo que se había analizado ya no vale (menos en Recuperar archivos: recuperar no cambia
    # el disco revisado, así que la lista sigue sirviendo para recuperar otra cosa)
    if ($s.Modo -eq 'Ejecutar') {
        if ($script:ModActual -eq 'Recuperar' -and $script:Guardado.ContainsKey('Recuperar')) { Set-RecHechos $s }
        else { [void]$script:Guardado.Remove($script:ModActual) }
    }
    if ($script:ModActual -eq 'Recuperar') { Set-SinSuspender $false }
    Set-Barra $cModA $cModB 100
    if ($s.Cancelado) {
        Set-ModFin 'cancel' 'Cancelado' 'Se detuvo a pedido tuyo. Lo que ya se había hecho queda hecho (está en el detalle técnico); lo que faltaba no se tocó.'
        Write-McKayLog $script:ModActual 'Cancelado por el usuario'
        return
    }
    if ("$($s.Error)" -eq 'PERMISO_NEGADO') {
        Set-ModFin 'cancel' 'No se dio el permiso' 'Windows pidió permiso de administrador y se canceló, así que no se hizo nada. Cuando quieras, volvé a tocar el botón.'
        Write-McKayLog $script:ModActual 'Permiso de administrador cancelado'
        return
    }
    if ("$($s.Error)" -like 'SIN_ELEVACION*') {
        # Windows no dejó pedir permisos (según cómo está configurada la PC): se explica cómo abrir la app como administrador
        Set-ModFin 'aviso' 'Hay que abrir McKay System como administrador' "Esta parte necesita permisos de administrador, y en esta PC Windows no deja que la app los pida sola (depende de cómo está configurado Windows, o de la versión de Microsoft Store). Se arregla abriendo la app como administrador: tocá el botón de abajo y te mostramos cómo, paso a paso."
        $btnModComoAdmin.Visibility = 'Visible'
        Set-SinElevacion; Update-AvisoAdmin
        Write-McKayLog $script:ModActual "Windows no dejó pedir permisos: $($s.Error)"
        return
    }
    if ($s.Error) {
        if (-not (Test-Admin) -and "$($s.Error)" -match '(?i)requires elevation|requiere elevaci|access is denied|acceso denegado|administrator|administrador') {
            Set-ModFin 'error' 'Esto necesita permisos de administrador' "McKay System está abierto sin permisos, y esta parte los necesita para funcionar. Tocá el botón de abajo y te mostramos cómo abrirla como administrador."
            $btnModComoAdmin.Visibility = 'Visible'
        } else {
            Set-ModFin 'error' 'Algo salió mal' "Detalle: $($s.Error)"
        }
        Write-McKayLog $script:ModActual "ERROR: $($s.Error)"
        return
    }
    if ($s.Modo -eq 'Analizar') {
        Show-ResultadoAnalisis $s
        # Se guarda para mostrarlo de nuevo si la persona se va a otra sección y vuelve
        $script:Guardado[$script:ModActual] = @{ Items = @($s.Items); Fase = "$($s.Fase)"; Fecha = Get-Date; Marcas = $null }
        $spModHace.Visibility = 'Collapsed'
    } else {
        $r = $s.Resumen
        $tit = if ($r) { "$($r.Titulo)" } else { 'Terminado' }
        $txt = if ($r) { "$($r.Texto)" } else { '' }
        $avisosFin = @(); if ($r -and $r.Avisos) { $avisosFin = @($r.Avisos) }
        if ($avisosFin.Count) {
            # Algo no se pudo: se dice en el título, con ícono amarillo, y se lista qué y por qué
            $tit = "$tit, pero $(if ($avisosFin.Count -eq 1) { '1 cosa no se pudo hacer' } else { "$($avisosFin.Count) cosas no se pudieron hacer" })"
            $txt = ("No se pudo:`n" + (($avisosFin | ForEach-Object { "  • $_" }) -join "`n") + "`n`n" + $txt).Trim()
            Set-ModFin 'aviso' $tit $txt ([bool]$r.Reinicio)
        } else {
            Set-ModFin 'ok' $tit $txt ([bool]($r -and $r.Reinicio))
        }
        if ($script:ModActual -eq 'Limpiar') { Set-Badge 'Limpiar' '' }
        if ($script:ModActual -eq 'Actualizar') { Set-Badge 'Actualizar' '' }
        if ($script:ModActual -eq 'Recuperar' -and $script:RecDestino) {
            # Se abre la carpeta con lo recuperado
            $ult = @(Get-ChildItem -LiteralPath $script:RecDestino -Directory -Filter 'Recuperado por McKay*' -ErrorAction SilentlyContinue | Sort-Object LastWriteTime -Descending)[0]
            if ($ult) { try { Start-Process explorer.exe -ArgumentList "`"$($ult.FullName)`"" } catch {} }
        }
        if (-not $Win.IsActive -and $r) { Show-Aviso -Titulo "McKay System: $tit" -Texto (($txt -split "`n")[0]) }
    }
}

$TimerMod.Add_Tick({
    $s = $script:SyncMod
    if (-not $s) { return }
    $linea = $null
    $sb = New-Object System.Text.StringBuilder
    while ($s.Log.TryDequeue([ref]$linea)) { [void]$sb.AppendLine($linea) }
    if ($sb.Length) { $txtModLog.AppendText($sb.ToString()); $txtModLog.ScrollToEnd() }
    Set-Barra $cModA $cModB ([math]::Min(99, 100 * $s.Paso / [math]::Max(1, $s.Total)))
    $seg = [int]((Get-Date) - $script:TrabajoMod.Inicio).TotalSeconds
    $txtModPaso.Text = Tr ('{0} · paso {1} de {2}' -f $s.Estado, $s.Paso, $s.Total)
    $txtModTiempo.Text = Tr $(if ($script:ModActual -eq 'Recuperar' -and $s.Paso -gt 0) { 'Lleva {0}:{1:00}. El motor Aurora está haciendo todo lo posible: puede tardar, y podés seguir usando la PC (sin guardar nada en ese disco).' -f [math]::Floor($seg / 60), ($seg % 60) } else { 'Lleva {0}:{1:00}. Podés seguir usando la PC: te avisamos cuando termine.' -f [math]::Floor($seg / 60), ($seg % 60) })
    if ($s.Terminado) {
        $TimerMod.Stop()
        $afuera = ($pgModulo.Visibility -ne 'Visible')
        Complete-Modulo
        if ($afuera) { Show-AvisoTermino }
    }
})
# Si la persona se fue a otra página mientras trabajaba, se le avisa que terminó
function Show-AvisoTermino {
    $nom = $ModInfo[$script:ModActual].T
    if (-not $Win.IsActive) { try { Show-Aviso -Titulo "McKay System: terminó $nom" -Texto "$($txtModFin.Text)" } catch {} }
    if ($ovDlg.Visibility -eq 'Visible' -or $ovRep.Visibility -eq 'Visible' -or $ovLic.Visibility -eq 'Visible') { return }
    $tit = if ($script:ModEstado -eq 'fin') { "$nom`: $($txtModFin.Text)" } else { "Terminó $nom" }
    Show-Dialogo -Titulo $tit -Texto 'Mientras tanto estabas en otra parte de la app.' -Si 'Ver el resultado' -No 'Después' -Icono 'E73E' -Tono 'Verde' -AlAceptar { Go-To $script:ModActual }
}

$btnModCancelar.Add_Click({
    if (-not $script:TrabajoMod) { return }
    Show-Dialogo -Titulo '¿Cancelar?' -Texto 'Lo que ya se hizo queda hecho; el paso que está corriendo se corta.' -Si 'Sí, cancelar' -No 'Seguir' -Icono 'E711' -Tono 'Ambar' -AlAceptar { Stop-ModuloActual 'botón Cancelar' }
})
function Stop-ModuloActual { param([string]$Origen = 'botón Cancelar')
    if (-not $script:TrabajoMod) { return }
    Write-McKayLog $script:ModActual "Se pidió cancelar ($Origen) en: $($script:SyncMod.Estado)"
    $btnModCancelar.IsEnabled = $false
    $txtModPaso.Text = Tr ('Cancelando...')
    $script:SyncMod.Cancelado = $true
    if ($script:SyncMod.DirElevado) { return }       # el ayudante con permisos ve el pedido y corta solo
    $idExt = [int]$script:SyncMod.PidExterno
    if ($idExt) { Stop-Process -Id $idExt -Force -ErrorAction SilentlyContinue }
    try { [void]$script:TrabajoMod.PS.BeginStop($null, $null) } catch {}
}
$btnModAnalizar.Add_Click({ Start-Modulo 'Analizar' })
$btnModEmpezar.Add_Click({ Start-Modulo 'Analizar' })
$btnModOtra.Add_Click({
    # Recuperar archivos: vuelve a la misma lista para seguir recuperando, sin buscar de nuevo
    if ($script:ModActual -eq 'Recuperar' -and $script:Guardado.ContainsKey('Recuperar') -and $script:Guardado['Recuperar'].Fase -eq 'Resultados') {
        Restore-Analisis 'Recuperar'
        if ($script:ModEstado -eq 'lista') { return }
    }
    Start-Modulo 'Analizar'
})
$btnModInicio.Add_Click({ Go-To 'Inicio' })
$btnModDiag.Add_Click({ Go-To 'Diag' })
$script:EnLote = $false
$btnModTodos.Add_Click({
    $script:EnLote = $true
    if ($script:ModActual -eq 'Recuperar') {
        # Solo lo que se ve en la lista (respeta el buscador) y se puede recuperar; nunca lo escondido
        foreach ($i in @($lstMod.ItemsSource)) { if ($i -and $i.VerCheck -eq 'Visible' -and -not $i.Oculto) { $i.Marcado = $true } }
    } else {
        foreach ($i in $script:ModItems) { if ($i.VerCheck -eq 'Visible') { $i.Marcado = $true } }
    }
    $script:EnLote = $false; Update-Seleccion
})
$btnModNinguno.Add_Click({ $script:EnLote = $true; foreach ($i in $script:ModItems) { $i.Marcado = $false }; $script:EnLote = $false; Update-Seleccion })
$btnModLog.Add_Click({
    if ($txtModLog.Visibility -eq 'Visible') { $txtModLog.Visibility = 'Collapsed'; $txtModLogBtn.Text = Tr ('Ver detalle técnico') }
    else { $txtModLog.Visibility = 'Visible'; $txtModLogBtn.Text = Tr ('Ocultar detalle técnico'); $txtModLog.ScrollToEnd() }
})
# Recuperar archivos: elegir dónde guardar. Lo que se rescata del disco va SIEMPRE a otro disco.
function Start-RecuperarMarcados { param([string[]]$Ids)
    $origen = @($Ids | Where-Object { $_ -like 'rec|*' } | ForEach-Object { ($_ -split '\|')[1].ToUpper() } | Select-Object -Unique)
    $otros = @([IO.DriveInfo]::GetDrives() | Where-Object { $_.IsReady -and $_.DriveType -in 'Fixed', 'Removable' -and $origen -notcontains $_.Name.Substring(0, 1).ToUpper() })
    if ($origen.Count -and -not $otros.Count) {
        Show-Dialogo -Titulo 'Conectá un pendrive o un disco externo' -Texto "Lo que se rescata del disco $($origen -join ', '): no se puede guardar en ese mismo disco, porque podría pisar justo lo que querés recuperar.`n`nConectá un pendrive o un disco externo (con espacio libre) y volvé a tocar «Recuperar»." -Si 'Entendido' -No '' -Icono 'E88E' -Tono 'Ambar'
        return
    }
    $dlg = New-Object System.Windows.Forms.FolderBrowserDialog
    $dlg.Description = if ($origen.Count) { "Elegí dónde guardar lo recuperado: tiene que ser OTRO disco o un pendrive (no $($origen -join ', '):)." } else { 'Elegí dónde guardar lo recuperado.' }
    $dlg.ShowNewFolderButton = $true
    if ($otros.Count) { $dlg.SelectedPath = $otros[0].RootDirectory.FullName }
    if ($dlg.ShowDialog() -ne [System.Windows.Forms.DialogResult]::OK -or -not $dlg.SelectedPath) { return }
    $raiz = [IO.Path]::GetPathRoot($dlg.SelectedPath).Substring(0, 1).ToUpper()
    if ($origen -contains $raiz) {
        Show-Dialogo -Titulo 'Elegí otro disco' -Texto "Esa carpeta está en el disco $($raiz): y algunos archivos se rescatan de ahí. Guardarlos en el mismo disco puede pisar justo lo que querés recuperar. Elegí otro disco o un pendrive." -Si 'Entendido' -No '' -Icono 'E7BA' -Tono 'Ambar'
        return
    }
    $script:RecDestino = $dlg.SelectedPath
    Start-Modulo 'Ejecutar' (@($Ids) + "destino:$($dlg.SelectedPath)")
}
$btnModAplicar.Add_Click({
    # Nada se aplica en base a un análisis viejo: si pasó mucho tiempo o la PC se suspendió, se vuelve a analizar
    $g = $script:Guardado[$script:ModActual]
    if ($g -and (Test-AnalisisViejo $g $script:ModActual)) {
        $porque = if ($script:UltimaSuspension -gt $g.Fecha) { 'La PC se suspendió después de analizar' } else { "El análisis es de $(Get-HaceCuanto $g.Fecha)" }
        Show-Dialogo -Titulo 'Primero hay que analizar de nuevo' -Texto "$porque, y desde entonces la PC pudo cambiar. Para no tocar nada en base a información vieja, se vuelve a analizar y después elegís de nuevo." -Si 'Analizar de nuevo' -No 'Cancelar' -Icono 'E72C' -Tono 'Ambar' -AlAceptar { [void]$script:Guardado.Remove($script:ModActual); Start-Modulo 'Analizar' }
        return
    }
    if ($script:ModFase -eq 'Elegir' -and $script:ModActual -eq 'Recuperar') {
        $faltanRec = @(Get-RecFaltan)
        if ($faltanRec.Count) {
            # Lleva la lista a la primera pregunta sin responder
            $prim = @($script:ModItems | Where-Object { "$($_.GrupoEs)" -eq $faltanRec[0] -or "$($_.Grupo)" -eq $faltanRec[0] })[0]
            if ($prim) { try { $lstMod.ScrollIntoView($prim) } catch {} }
            $cual = (@($faltanRec | ForEach-Object { "«$(Tr $_)»" }) -join ', ')
            Show-Dialogo -Titulo 'Falta responder una pregunta' -Texto "Elegí una opción en $cual. Si no estás seguro, marcá «No sé»." -Si 'Entendido' -No '' -Icono 'E946' -Tono 'Ambar'
            return
        }
    }
    if ($script:ModFase -eq 'Elegir') {
        $ele = @($script:ModItems | Where-Object { $_.Marcado } | ForEach-Object { $_.Id })
        if ($ele.Count -and $script:ModActual -eq 'Recuperar') { $ele += @(Get-ContextoRecuperar) }
        if ($ele.Count) { Start-Modulo 'Analizar' $ele }
        return
    }
    $sel = @($script:ModItems | Where-Object { $_.VerCheck -eq 'Visible' -and $_.Marcado })
    $des = @($script:ModItems | Where-Object { $_.VerCheck -eq 'Visible' -and -not $_.Marcado })
    if (-not $sel.Count) { return }
    if ($script:ModActual -eq 'Recuperar') { Start-RecuperarMarcados @($sel | ForEach-Object { $_.Id }); return }
    $script:DlgDatos = @(@($sel | ForEach-Object { $_.Id }), @($des | ForEach-Object { $_.Id }))
    if ($script:ModActual -in $ModSinConfirmar) { Start-Modulo 'Ejecutar' $script:DlgDatos[0] $script:DlgDatos[1]; return }
    $lista = @($sel | Select-Object -First 12 | ForEach-Object { $_.Titulo })
    if ($sel.Count -gt 12) { $lista += "y $($sel.Count - 12) más" }
    $verbo = if ($ModVerbo.ContainsKey($script:ModActual)) { $ModVerbo[$script:ModActual] } else { 'Aplicar' }
    Show-Dialogo -Titulo "¿$verbo esto? ($($sel.Count))" -Texto 'Todo queda anotado en el registro de acciones.' -Lista $lista -Si $verbo -No 'Cancelar' -Icono 'E73E' -Tono 'Verde' -AlAceptar { Start-Modulo 'Ejecutar' $script:DlgDatos[0] $script:DlgDatos[1] }
})
$btnModReiniciar.Add_Click({
    Show-Dialogo -Titulo '¿Reiniciar la PC ahora?' -Texto 'Guardá lo que tengas abierto antes: se cierra todo.' -Si 'Reiniciar' -No 'Ahora no' -Icono 'E7E8' -Tono 'Ambar' -AlAceptar { Write-McKayLog 'App' 'Reinicio pedido por el usuario'; Restart-Computer -Force }
})
# Las casillas también se pueden cambiar sin clic (teclado, lectores de pantalla): el resumen se actualiza igual
$cambioCasilla = [System.Windows.RoutedEventHandler]{ param($s, $e)
    if ($e.OriginalSource -is [System.Windows.Controls.CheckBox] -and -not $script:EnLote) {
        if ($script:ModActual -eq 'Recuperar' -and $script:ModFase -eq 'Elegir' -and $e.RoutedEvent.Name -eq 'Checked') { Set-RecExclusivo $e.OriginalSource.DataContext }
        Update-Seleccion
    }
}
# Recuperar archivos: cuánto puede tardar la búsqueda, según los discos elegidos y su espacio libre.
# La búsqueda a fondo lee todo el espacio libre: pendrive ~30 MB/s, disco ~120 MB/s (se muestra un rango).
# Minutos en palabras: "40 minutos", "1 hora", "1 hora y media", "3 horas" (redondea a la media hora)
function Format-Duracion { param([double]$Min)
    if ($Min -lt 60) { $m = if ($Min -gt 15) { [math]::Round($Min / 5) * 5 } else { [math]::Max(1, [math]::Round($Min)) }; return "$m minutos" }
    $mh = [math]::Round($Min / 30)   # medias horas
    $h = [math]::Floor($mh / 2); $media = ($mh % 2) -eq 1
    $base = if ($h -eq 1) { '1 hora' } else { "$h horas" }
    if ($media) { "$base y media" } else { $base }
}
function Get-EstimacionRecuperar { param([string[]]$Ids)
    if (-not ($Ids -contains 'opc:profundo')) { return 'Tarda de unos segundos a pocos minutos. Recuperar lo encontrado, en general, unos segundos.' }
    if (-not $script:RecDiscos) { $script:RecDiscos = @(Get-CimInstance Win32_LogicalDisk -ErrorAction SilentlyContinue | Where-Object { $_.DriveType -in 2, 3 }) }
    $letras = @($Ids | Where-Object { $_ -like 'disco:*' } | ForEach-Object { $_.Substring(6) })
    $ds = if ($letras -contains 'todos') { $script:RecDiscos } else { @($script:RecDiscos | Where-Object { $letras -contains $_.DeviceID.TrimEnd(':') }) }
    $seg = 0.0
    foreach ($d in $ds) { $seg += [double]$d.FreeSpace / $(if ($d.DriveType -eq 2) { 30MB } else { 120MB }) }
    $min = [math]::Max(1, [math]::Round($seg * 0.6 / 60)); $max = [math]::Max(2, [math]::Round($seg * 1.6 / 60))
    $a = Format-Duracion $min; $b = Format-Duracion $max
    $txt = if ($max -lt 60) { "unos $min a $max minutos" } elseif ($a -eq $b) { "alrededor de $a" } else { "entre $a y $b" }
    "Con la búsqueda a fondo puede tardar $txt. Podés seguir usando la PC y cancelarla cuando quieras."
}
# Recuperar archivos: en cada pregunta, «No sé» y las opciones concretas no van juntas
# Recuperar archivos: qué preguntas quedaron sin responder (cada una necesita al menos una opción, aunque sea «No sé»)
# Recuperar archivos: lo que ya se recuperó queda en la lista, desmarcado y con la hora, para seguir con otra cosa
function Set-RecHechos { param($S)
    $g = $script:Guardado['Recuperar']
    $hechos = @(); if ($S.Resumen -and $S.Resumen.Hechos) { $hechos = @($S.Resumen.Hechos) }
    $hora = (Get-Date).ToString('HH:mm')
    if ($hechos.Count) {
        $set = New-Object 'System.Collections.Generic.HashSet[string]'
        foreach ($h in $hechos) { [void]$set.Add("$h") }
        foreach ($i in @($g.Items)) {
            if ($i -and $set.Contains("$($i.Id)")) {
                $det = "$($i.Detalle)" -replace '^Ya lo recuperaste a las \d\d:\d\d\. ', ''
                $i.Detalle = "Ya lo recuperaste a las $hora. $det"
            }
        }
    }
    $g.Marcas = @()
}
# Recuperar archivos: mientras busca o recupera, que Windows no suspenda la PC (la pantalla sí se puede apagar)
if (-not ('McKay.Energia' -as [type])) {
    Add-Type -Namespace McKay -Name Energia -MemberDefinition '[DllImport("kernel32.dll")] public static extern uint SetThreadExecutionState(uint esFlags);'
}
function Set-SinSuspender { param([bool]$Activo)
    # ES_CONTINUOUS (0x80000000) + ES_SYSTEM_REQUIRED (0x1); solo ES_CONTINUOUS lo vuelve a la normalidad
    try { [void][McKay.Energia]::SetThreadExecutionState($(if ($Activo) { [uint32]2147483649 } else { [uint32]2147483648 })) } catch {}
}
function Get-RecFaltan {
    $faltan = New-Object System.Collections.Generic.List[string]
    foreach ($pre in 'tipo', 'cuando', 'donde', 'disco') {
        $hay = $false; $grupo = ''
        foreach ($o in $script:ModItems) {
            if (-not "$($o.Id)".StartsWith("$($pre):")) { continue }
            if (-not $grupo) { $grupo = if ($o.GrupoEs) { "$($o.GrupoEs)" } else { "$($o.Grupo)" } }
            if ($o.Marcado) { $hay = $true; break }
        }
        if ($grupo -and -not $hay) { $faltan.Add($grupo) }
    }
    $faltan.ToArray()
}
function Set-RecExclusivo { param($It)
    if (-not $It -or -not $It.Marcado) { return }
    $nose = "$($It.Id)" -match ':(todo|nose|todos)$'
    $script:EnLote = $true
    foreach ($o in $script:ModItems) {
        if ($o -eq $It -or $o.Grupo -ne $It.Grupo -or "$($o.Id)" -like 'opc:*') { continue }
        $oNose = "$($o.Id)" -match ':(todo|nose|todos)$'
        # «¿Cuándo lo borraste?» se responde con una sola opción (los períodos se pisan entre sí)
        if ($nose -or $oNose -or "$($It.Id)".StartsWith('cuando:')) { $o.Marcado = $false }
    }
    $script:EnLote = $false
}
$lstMod.AddHandler([System.Windows.Controls.Primitives.ToggleButton]::CheckedEvent, $cambioCasilla)
$lstMod.AddHandler([System.Windows.Controls.Primitives.ToggleButton]::UncheckedEvent, $cambioCasilla)
$lstMod.AddHandler([System.Windows.Controls.Primitives.ButtonBase]::ClickEvent, [System.Windows.RoutedEventHandler]{
    param($s, $e)
    $src = $e.OriginalSource
    if ($src -is [System.Windows.Controls.CheckBox]) { Update-Seleccion; return }
    Open-Destino "$($src.Tag)"
})
$lstMod.Add_SelectionChanged({ Update-Detalle })
$btnDetAbrir.Add_Click({ Open-Destino "$($btnDetAbrir.Tag)" })
$btnDlgSi.Add_Click({ Close-Dialogo; $a = $script:DlgAccion; $script:DlgAccion = $null; if ($a) { & $a } })
$btnDlgNo.Add_Click({ Close-Dialogo; $script:DlgAccion = $null })
$Win.Add_PreviewKeyDown({
    param($s, $e)
    if ($ovRep.Visibility -eq 'Visible' -and $ovDlg.Visibility -ne 'Visible' -and $e.Key -eq 'Escape') { $e.Handled = $true; $ovRep.Visibility = 'Collapsed' }
    if ($ovLic.Visibility -eq 'Visible' -and $e.Key -eq 'Escape') { $e.Handled = $true; $ovLic.Visibility = 'Collapsed' }
})
$Win.Add_PreviewKeyDown({
    param($s, $e)
    if ($ovDlg.Visibility -ne 'Visible') { return }
    if ($e.Key -eq 'Escape') { $e.Handled = $true; if ($btnDlgNo.Visibility -eq 'Visible') { $btnDlgNo.RaiseEvent((New-Object System.Windows.RoutedEventArgs([System.Windows.Controls.Primitives.ButtonBase]::ClickEvent))) } else { Close-Dialogo } }
})
# Buscador y orden
$txtModFiltro.Add_TextChanged({ $txtModFiltroPh.Visibility = if ("$($txtModFiltro.Text)".Trim()) { 'Collapsed' } else { 'Visible' }; $script:TimerFiltro.Stop(); $script:TimerFiltro.Start() })
foreach ($b in $btnOrdAz, $btnOrdTam, $btnOrdNuevo, $btnOrdViejo) { $b.Add_Click({ param($s) $script:Orden = "$($s.Tag)"; Update-FiltroOrden }) }
foreach ($b in $btnTipoTodos, $btnTipoProg, $btnTipoStore) { $b.Add_Click({ param($s) $script:Tipo = "$($s.Tag)"; Update-FiltroOrden }) }
$btnVerOcultos.Add_Click({
    if ($script:VerOcultos) {
        # Al esconderlos, se desmarcan: que no quede nada elegido que no se ve
        $script:EnLote = $true; foreach ($i in $script:ModItems) { if ($i.Oculto) { $i.Marcado = $false } }; $script:EnLote = $false
        $script:VerOcultos = $false; Update-FiltroOrden; Update-Seleccion; return
    }
    if ($script:ModActual -eq 'Recuperar') { $script:VerOcultos = $true; Update-FiltroOrden; Update-Seleccion; return }
    Show-Dialogo -Titulo '¿Mostrar los ocultos?' -Texto 'Son partes que Windows no muestra porque las usan otros programas o el propio Windows: componentes internos, drivers, Visual C++, .NET y paneles del hardware. Si quitás uno que hace falta, puede dejar de andar otro programa, el sonido, la pantalla o el touchpad. Aparecen marcados como OCULTO y sus restos vienen sin marcar.' -Si 'Mostrarlos' -No 'Cancelar' -Icono 'E7BA' -Tono 'Ambar' -AlAceptar { $script:VerOcultos = $true; Update-FiltroOrden; Update-Seleccion }
})
# Tarjetas del asistente: al tocar una, se actualiza el resumen
$cambioTarjeta = [System.Windows.RoutedEventHandler]{ Update-Seleccion }
$lstTiles.AddHandler([System.Windows.Controls.Primitives.ToggleButton]::CheckedEvent, $cambioTarjeta)
$lstTiles.AddHandler([System.Windows.Controls.Primitives.ToggleButton]::UncheckedEvent, $cambioTarjeta)

# --- Buscador de la barra de arriba ---------------------------------------------
function Get-SinAcentos { param([string]$T)
    # Saca los acentos de una sola vez (letra por letra era lento con miles de archivos)
    [regex]::Replace($T.ToLower().Normalize([Text.NormalizationForm]::FormD), '\p{Mn}', '')
}
$Busqueda = New-Object System.Collections.Generic.List[object]
foreach ($m in $Menu) {
    if (-not $m.K) { continue }
    $sub = if ($ModSub.ContainsKey($m.K)) { $ModSub[$m.K] } elseif ($m.K -eq 'Diag') { 'Puntaje de salud y qué hacer primero.' } else { 'Resumen de tu PC.' }
    $Busqueda.Add([pscustomobject]@{ Clave = $m.K; Titulo = $m.T; Sub = $sub; Icono = (Glifo $m.I); Texto = (Get-SinAcentos ($m.T + ' ' + $Claves[$m.K] + $(if ($McKayIdioma -ne 'es') { ' ' + (Tr $m.T) + ' ' + (Tr $Claves[$m.K]) }))) })
}
$Busqueda.Add([pscustomobject]@{ Clave = 'Acerca'; Titulo = 'Ajustes'; Sub = 'Colores, saludo, versión, actualizaciones, tus datos y licencias.'; Icono = (Glifo 'E713'); Texto = (Get-SinAcentos ('ajustes acerca de version actualizar mckay system taller pc registro datos configuracion licencias creditos' + $(if ($McKayIdioma -ne 'es') { ' ' + (Tr 'Ajustes') + ' ' + (Tr 'ajustes acerca de version actualizar mckay system taller pc registro datos configuracion licencias creditos') }))) })

function Update-Busqueda {
    $q = Get-SinAcentos $txtBuscar.Text.Trim()
    $txtBuscarPh.Visibility = if ($txtBuscar.Text) { 'Collapsed' } else { 'Visible' }
    if (-not $q) { $popBuscar.IsOpen = $false; return }
    $palabras = @($q -split '\s+' | Where-Object { $_.Length -ge 2 })
    $res = @($Busqueda | ForEach-Object {
        $p = 0
        foreach ($w in $palabras) { if ($_.Texto.Contains($w)) { $p++ } }
        if ((Get-SinAcentos $_.Titulo).StartsWith($q) -or (Get-SinAcentos (Tr $_.Titulo)).StartsWith($q)) { $p += 3 }
        if ($p) { [pscustomobject]@{ P = $p; I = $_ } }
    } | Sort-Object P -Descending | Select-Object -First 6 | ForEach-Object { $_.I })
    if (-not $res.Count) {
        $res = @([pscustomobject]@{ Clave = 'Asistente'; Titulo = '¿Qué le pasa a mi PC?'; Sub = 'No encontramos eso: contale el problema al asistente.'; Icono = (Glifo 'E897'); Texto = '' })
    }
    $lstBuscar.ItemsSource = Convert-ListaIdioma $res
    $lstBuscar.SelectedIndex = 0
    $popBuscar.IsOpen = $true
}
function Invoke-Busqueda { param($Item)
    if (-not $Item) { return }
    $popBuscar.IsOpen = $false
    $txtBuscar.Text = ''
    [System.Windows.Input.Keyboard]::ClearFocus()
    Go-To $Item.Clave
}
$txtBuscar.Add_TextChanged({ Update-Busqueda })
$txtBuscar.Add_PreviewKeyDown({
    param($s, $e)
    $k = "$($e.Key)"
    if ($k -eq 'Down' -and $popBuscar.IsOpen) { $lstBuscar.SelectedIndex = [math]::Min($lstBuscar.SelectedIndex + 1, $lstBuscar.Items.Count - 1); $e.Handled = $true }
    elseif ($k -eq 'Up' -and $popBuscar.IsOpen) { $lstBuscar.SelectedIndex = [math]::Max($lstBuscar.SelectedIndex - 1, 0); $e.Handled = $true }
    elseif ($k -eq 'Return' -or $k -eq 'Enter') { if ($popBuscar.IsOpen) { Invoke-Busqueda $lstBuscar.SelectedItem }; $e.Handled = $true }
    elseif ($k -eq 'Escape') { $popBuscar.IsOpen = $false; $txtBuscar.Text = ''; [System.Windows.Input.Keyboard]::ClearFocus(); $e.Handled = $true }
})
$lstBuscar.Add_PreviewMouseLeftButtonUp({
    param($s, $e)
    $d = $e.OriginalSource
    while ($d -and -not ($d -is [System.Windows.Controls.ListBoxItem])) { $d = [System.Windows.Media.VisualTreeHelper]::GetParent($d) }
    if ($d) { Invoke-Busqueda $d.DataContext }
})
$Win.Add_PreviewKeyDown({
    param($s, $e)
    $ctrl = ([System.Windows.Input.Keyboard]::Modifiers -band [System.Windows.Input.ModifierKeys]::Control) -ne 0
    if ($ctrl -and "$($e.Key)" -eq 'K') { [void]$txtBuscar.Focus(); $txtBuscar.SelectAll(); $e.Handled = $true }
})

# --- Barra de título -----------------------------------------------------------
$btnMin.Add_Click({ $Win.WindowState = 'Minimized' })
$btnMax.Add_Click({ $Win.WindowState = if ($Win.WindowState -eq 'Maximized') { 'Normal' } else { 'Maximized' } })
$btnCerrar.Add_Click({ $Win.Close() })
$btnAcerca.Add_Click({ Show-Pagina 'Acerca' })
$Win.Add_StateChanged({
    # Maximizada, Windows deja unos píxeles fuera de la pantalla: se compensan con un margen
    if ($Win.WindowState -eq 'Maximized') { $raiz.Margin = New-Object System.Windows.Thickness(7); $txtMaxIco.Text = Glifo 'E923'; $btnMax.ToolTip = Tr ('Restaurar') }
    else { $raiz.Margin = New-Object System.Windows.Thickness(0); $txtMaxIco.Text = Glifo 'E922'; $btnMax.ToolTip = Tr ('Maximizar') }
})
$Win.Add_SizeChanged({
    $ok = $Win.ActualWidth -ge 1100
    if ($ok -ne $script:AnchoOk) { $script:AnchoOk = $ok; Update-Detalle }
})

# --- Eventos de las páginas ------------------------------------------------------
foreach ($m in $Menu) { if ($m.K) { $Win.FindName("nav$($m.K)").Add_Checked({ Show-Pagina $this.Tag }) } }
$navAcerca.Add_Checked({ Show-Pagina 'Acerca' })
$btnEquipo.Add_Click({ Go-To 'Ficha' })

$btnAnalizarVacio.Add_Click({ Go-To 'Diag'; Start-Diagnostico })
$btnMantener.Add_Click({
    Go-To 'Mantenimiento'
    if ($script:ModActual -eq 'Mantenimiento' -and -not $script:TrabajoMod -and $script:ModEstado -eq 'inicio') { Start-Modulo 'Analizar' }
})
$btnDiscoLimpiar.Add_Click({ Go-To 'Limpiar' })

$btnIniciar.Add_Click({ Start-Diagnostico })
$btnDiagInforme.Add_Click({ Open-Archivo $script:UltimoHtml })
$btnVerInforme.Add_Click({ Open-Archivo $script:UltimoHtml })
$btnCarpeta.Add_Click({ Start-Process explorer.exe (Join-Path $McKayDatos 'informes') })
$btnCopiarIA.Add_Click({
    try {
        [System.Windows.Clipboard]::SetText([IO.File]::ReadAllText($script:UltimoTxt))
        $btnCopiarIA.Content = Tr ('Copiado: pegalo en Claude o ChatGPT')
    } catch { Show-Error "No se pudo copiar el informe: $($_.Exception.Message)" }
})
$btnDiagLog.Add_Click({
    if ($txtLog.Visibility -eq 'Visible') { $txtLog.Visibility = 'Collapsed'; $txtDiagLogBtn.Text = Tr ('Ver detalle técnico') }
    else { $txtLog.Visibility = 'Visible'; $txtDiagLogBtn.Text = Tr ('Ocultar detalle técnico'); $txtLog.ScrollToEnd() }
})
$btnManual.Add_Click({
    $ruta = Join-Path $AppDir 'modules\PruebasManuales.ps1'
    Start-Process powershell.exe -ArgumentList "-NoProfile -ExecutionPolicy Bypass -File `"$ruta`""
})

# Botones dentro de las listas (un solo manejador por lista)
$manejarHallazgo = [System.Windows.RoutedEventHandler]{
    param($s, $e)
    $dest = "$($e.OriginalSource.Tag)"
    if (-not $dest) { return }
    if ($dest -eq 'INFORME') { Open-Archivo $script:UltimoHtml } elseif ($dest -like 'ms-settings:*') { Start-Process $dest } else { Go-To $dest }
}
$lstTodo.AddHandler([System.Windows.Controls.Primitives.ButtonBase]::ClickEvent, $manejarHallazgo)
$lstDiag.AddHandler([System.Windows.Controls.Primitives.ButtonBase]::ClickEvent, $manejarHallazgo)
$lstHist.AddHandler([System.Windows.Controls.Primitives.ButtonBase]::ClickEvent, [System.Windows.RoutedEventHandler]{
    param($s, $e)
    Open-Archivo "$($e.OriginalSource.Tag)"
})

# Acerca de
$txtVersion.Text = Tr ("Versión $McKayVersion · Windows 10 y 11 · © 2026 PDC")
$txtDatos.Text = Tr ("Los informes, el historial y el registro de acciones se guardan solo en esta PC, en $McKayDatos.")
$btnDatos.Add_Click({ Start-Process explorer.exe $McKayDatos })
$btnLogs.Add_Click({ Start-Process explorer.exe (Join-Path $McKayDatos 'logs') })
$btnWeb.Add_Click({ Start-Process $McKayWeb })
$btnPrivacidad.Add_Click({ Start-Process ($McKayWeb.TrimEnd('/') + '/privacidad.html') })

# --- Rueda del mouse: pasos cortos y movimiento suave ------------------------------
# WPF movía de a tres filas enteras por cada giro y, con filas altas, la lista saltaba de golpe.
# Ahora cada giro mueve unos 40 píxeles y el movimiento se reparte en varios cuadros.
$script:Rueda = @{ SV = $null; Meta = 0.0 }
$PasoRueda = 40.0
$TimerRueda = New-Object System.Windows.Threading.DispatcherTimer
$TimerRueda.Interval = [TimeSpan]::FromMilliseconds(15)
$TimerRueda.Add_Tick({
    $r = $script:Rueda; $sv = $r.SV
    if (-not $sv) { $TimerRueda.Stop(); return }
    $act = $sv.VerticalOffset; $dif = $r.Meta - $act
    if ([math]::Abs($dif) -lt 0.75) { $sv.ScrollToVerticalOffset($r.Meta); $r.SV = $null; $TimerRueda.Stop(); return }
    $sv.ScrollToVerticalOffset($act + $dif * 0.3)
})
# La lista que tiene que moverse: la más cercana al mouse que todavía pueda ir para ese lado
function Get-ScrollRueda { param($Origen, [int]$Delta)
    $d = $Origen
    while ($d) {
        if ($d -is [System.Windows.Controls.ScrollViewer] -and $d.ScrollableHeight -gt 0) {
            $puede = if ($Delta -gt 0) { $d.VerticalOffset -gt 0.5 } else { $d.VerticalOffset -lt $d.ScrollableHeight - 0.5 }
            if ($puede) { return $d }
        }
        $p = $null
        if ($d -is [System.Windows.Media.Visual]) { $p = [System.Windows.Media.VisualTreeHelper]::GetParent($d) }
        if (-not $p -and ($d -is [System.Windows.FrameworkElement] -or $d -is [System.Windows.FrameworkContentElement])) { $p = $d.Parent }
        $d = $p
    }
    $null
}
$Win.Add_PreviewMouseWheel({ param($s, $e)
    try {
        $sv = Get-ScrollRueda $e.OriginalSource $e.Delta
        # Sin lista para mover, o una que cuenta de a filas: lo maneja WPF como siempre
        if (-not $sv -or $sv.CanContentScroll) { return }
        $r = $script:Rueda
        $desde = if ($r.SV -eq $sv) { $r.Meta } else { $sv.VerticalOffset }
        $r.SV = $sv
        $r.Meta = [math]::Max(0.0, [math]::Min($sv.ScrollableHeight, $desde - ($e.Delta / 120.0) * $PasoRueda))
        $e.Handled = $true
        if (-not $TimerRueda.IsEnabled) { $TimerRueda.Start() }
    } catch {}
})

# --- Reportar un problema ---------------------------------------------------------
# Con el buzón activado, el reporte va directo a soporte (correo opcional, capturas o textos adjuntos).
# Sin buzón, o si no responde (sin internet), se abre el correo de la persona como antes.
$script:RepSeccion = ''; $script:RepExtra = ''; $script:RepEnvio = $null
$script:RepAdj = New-Object System.Collections.Generic.List[string]
function Show-Reporte { param([string]$Seccion = '', [string]$Extra = '')
    $script:RepSeccion = $Seccion; $script:RepExtra = $Extra
    $txtRepDesc.Text = ''; $txtRepCorreo.Text = ''
    $script:RepAdj.Clear(); Update-RepAdjuntos
    $txtRepVista.Visibility = 'Collapsed'; $txtRepVistaBtn.Text = Tr ('Ver todo lo que se envía')
    $txtRepEstado.Visibility = 'Collapsed'
    $directo = [bool]$McKayBuzon
    $spRepDirecto.Visibility = if ($directo) { 'Visible' } else { 'Collapsed' }
    $btnRepEnviar.Content = Tr $(if ($directo) { 'Enviar' } else { 'Mandar por correo' })
    $txtRepSub.Text = Tr $(if ($directo) { 'Contá qué pasó y tocá Enviar: le llega directo a soporte de McKay System. Nada se manda solo.' } else { "Contá qué pasó. Se abre tu correo con el mensaje listo para mandar a $McKaySoporte, así que nada se envía solo." })
    $btnRepEnviar.IsEnabled = $true; $btnRepAdjuntar.IsEnabled = $true; $btnRepCancelar.IsEnabled = $true
    $ovRep.Visibility = 'Visible'
    [void]$txtRepDesc.Focus()
}
function Get-ReporteActual { New-McKayReporte -Descripcion $txtRepDesc.Text -Seccion $script:RepSeccion -Extra $script:RepExtra }
function Set-RepEstado { param([string]$Texto, [string]$Color)
    $Texto = Tr $Texto
    $txtRepEstado.Text = Tr ($Texto); $txtRepEstado.Foreground = Pincel $Color; $txtRepEstado.Visibility = 'Visible'
}
# La lista de adjuntos, cada uno con su botón para quitarlo
function Update-RepAdjuntos {
    $spRepAdj.Children.Clear()
    foreach ($a in @($script:RepAdj)) {
        $g = New-Object System.Windows.Controls.Grid
        $g.Margin = New-Object System.Windows.Thickness(0, 4, 0, 0)
        foreach ($w in @([System.Windows.GridLength]::Auto, (New-Object System.Windows.GridLength(1, [System.Windows.GridUnitType]::Star)), [System.Windows.GridLength]::Auto)) { $c = New-Object System.Windows.Controls.ColumnDefinition; $c.Width = $w; $g.ColumnDefinitions.Add($c) }
        $ico = New-Object System.Windows.Controls.TextBlock
        $ico.Style = $Win.FindResource('Ico'); $ico.Text = Glifo $(if ([IO.Path]::GetExtension($a) -in '.txt', '.log') { 'E8A5' } else { 'EB9F' }); $ico.FontSize = 14; $ico.Foreground = Pincel $Pal.MUTE; $ico.Margin = New-Object System.Windows.Thickness(0, 0, 8, 0); $ico.VerticalAlignment = 'Center'
        $nom = New-Object System.Windows.Controls.TextBlock
        $tam = 0; try { $tam = (Get-Item -LiteralPath $a).Length } catch {}
        $nom.Text = Tr ('{0} ({1})' -f [IO.Path]::GetFileName($a), $(if ($tam -ge 1MB) { '{0:N1} MB' -f ($tam / 1MB) } else { '{0:N0} KB' -f [math]::Max(1, $tam / 1KB) }))
        $nom.FontSize = 12.5; $nom.TextTrimming = 'CharacterEllipsis'; $nom.VerticalAlignment = 'Center'
        [System.Windows.Controls.Grid]::SetColumn($nom, 1)
        $b = New-Object System.Windows.Controls.Button
        $b.Style = $Win.FindResource('BtnLink'); $b.Content = Tr ('Quitar'); $b.Tag = $a; $b.Margin = New-Object System.Windows.Thickness(8, 0, 0, 0)
        $b.Add_Click({ param($s, $e) [void]$script:RepAdj.Remove("$($s.Tag)"); Update-RepAdjuntos })
        [System.Windows.Controls.Grid]::SetColumn($b, 2)
        [void]$g.Children.Add($ico); [void]$g.Children.Add($nom); [void]$g.Children.Add($b)
        [void]$spRepAdj.Children.Add($g)
    }
}
$btnReportar.Add_Click({ Show-Reporte })
$btnModReportar.Add_Click({ Show-Reporte -Seccion "$($ModInfo[$script:ModActual].T)" -Extra "$($script:FinMostrado)" })
$btnRepCancelar.Add_Click({ $ovRep.Visibility = 'Collapsed' })
$btnRepVista.Add_Click({
    if ($txtRepVista.Visibility -eq 'Visible') { $txtRepVista.Visibility = 'Collapsed'; $txtRepVistaBtn.Text = Tr ('Ver todo lo que se envía') }
    else { $txtRepVista.Text = Get-ReporteActual; $txtRepVista.Visibility = 'Visible'; $txtRepVistaBtn.Text = Tr ('Ocultar'); $txtRepVista.ScrollToHome() }
})
$txtRepDesc.Add_TextChanged({ if ($txtRepVista.Visibility -eq 'Visible') { $txtRepVista.Text = Get-ReporteActual } })
$btnRepCopiar.Add_Click({
    try { [System.Windows.Clipboard]::SetText((Get-ReporteActual)); Set-RepEstado "Copiado. Pegalo en un correo a $McKaySoporte." $Pal.OK }
    catch { Set-RepEstado 'No se pudo copiar. Probá de nuevo.' $Pal.WARN }
})
$btnRepAdjuntar.Add_Click({
    if ($script:RepAdj.Count -ge $RepAdjMax) { Set-RepEstado "Ya hay $RepAdjMax adjuntos, que es el máximo. Quitá uno para sumar otro." $Pal.WARN; return }
    $dlg = New-Object Microsoft.Win32.OpenFileDialog
    $dlg.Title = 'Elegí una captura o un archivo de texto'
    $dlg.Filter = 'Capturas y archivos de texto (*.png; *.jpg; *.txt; *.log)|*.png;*.jpg;*.jpeg;*.txt;*.log'
    $dlg.Multiselect = $true
    if (-not $dlg.ShowDialog($Win)) { return }
    $avisos = New-Object System.Collections.Generic.List[string]
    foreach ($f in $dlg.FileNames) {
        if ($script:RepAdj -contains $f) { continue }
        if ($script:RepAdj.Count -ge $RepAdjMax) { $avisos.Add("Se sumaron los primeros ${RepAdjMax}: es el máximo."); break }
        $r = Test-AdjuntoReporte $f
        if (-not $r.Ok) { $avisos.Add("«$($r.Nombre)»: $($r.Motivo)"); continue }
        $total = $r.Bytes; foreach ($x in $script:RepAdj) { try { $total += (Get-Item -LiteralPath $x).Length } catch {} }
        if ($total -gt $RepAdjMaxTotal) { $avisos.Add("«$($r.Nombre)»: entre todos los adjuntos no pueden pasar de 8 MB."); continue }
        $script:RepAdj.Add($f)
    }
    Update-RepAdjuntos
    if ($avisos.Count) { Set-RepEstado ($avisos -join "`n") $Pal.WARN } else { $txtRepEstado.Visibility = 'Collapsed' }
})
# Plan B (y el camino de siempre si el buzón no está activado): el correo de la persona
function Send-ReportePorCorreo { param([string]$Motivo = '')
    $texto = Get-ReporteActual
    $archivo = Save-McKayReporte $texto
    $script:RepCorreo = Get-CorreoReporte -Descripcion $txtRepDesc.Text -Seccion $script:RepSeccion -Archivo $archivo
    $script:RepArchivo = $archivo
    $abrio = Open-CorreoReporte -Asunto $script:RepCorreo.Asunto -Cuerpo $script:RepCorreo.Cuerpo
    $ovRep.Visibility = 'Collapsed'
    Write-McKayLog 'App' "Reporte de problema preparado para el correo$(if ($abrio) { '' } else { ' (no se pudo abrir el correo)' })"
    $adj = if ($archivo) { "Adjuntale el archivo «$(Split-Path -Leaf $archivo)», que quedó en tu Escritorio$(if ($script:RepAdj.Count) { ', y las capturas o archivos que elegiste' })" } else { '' }
    $adj = if ($adj) { "$adj, y tocá Enviar." } else { 'Tocá Enviar.' }
    $antes = if ($Motivo) { "$Motivo`n`n" } else { '' }
    if ($abrio) {
        Show-Dialogo -Titulo 'Ya casi: revisá tu correo' -Texto "${antes}Se abrió un correo para $McKaySoporte con el reporte escrito. $adj`n`n¿No se abrió nada, o usás Gmail en el navegador? Tocá «Abrir Gmail»." -Si 'Abrir Gmail' -No 'Listo' -Icono 'E715' -Tono 'Verde' -AlAceptar { Open-GmailReporte -Asunto $script:RepCorreo.Asunto -Cuerpo $script:RepCorreo.Cuerpo }
    } else {
        try { [System.Windows.Clipboard]::SetText($texto) } catch {}
        Show-Dialogo -Titulo 'No hay un programa de correo' -Texto "${antes}Copiamos el reporte. Mandalo desde tu correo a ${McKaySoporte}: pegalo, o adjuntá el archivo que quedó en tu Escritorio." -Si 'Abrir Gmail' -No 'Listo' -Icono 'E715' -Tono 'Ambar' -AlAceptar { Open-GmailReporte -Asunto $script:RepCorreo.Asunto -Cuerpo $script:RepCorreo.Cuerpo }
    }
}
# Límite desde esta PC: 3 reportes por hora (el buzón además tiene su propio límite para todos)
function Get-ReportesRecientes {
    $f = Join-Path $McKayDatos 'reportes.txt'
    if (-not (Test-Path -LiteralPath $f)) { return @() }
    $hace = (Get-Date).AddHours(-1).Ticks
    @(Get-Content -LiteralPath $f -ErrorAction SilentlyContinue | ForEach-Object { $v = 0L; if ([long]::TryParse("$_".Trim(), [ref]$v)) { $v } } | Where-Object { $_ -gt $hace })
}
function Add-ReporteEnviado {
    try {
        if (-not (Test-Path $McKayDatos)) { New-Item -ItemType Directory -Path $McKayDatos -Force | Out-Null }
        $l = @(Get-ReportesRecientes) + @((Get-Date).Ticks)
        [IO.File]::WriteAllLines((Join-Path $McKayDatos 'reportes.txt'), [string[]]($l | ForEach-Object { "$_" }))
    } catch {}
}
# El envío corre aparte; este reloj mira cuándo termina (o lo corta al minuto y medio)
$TimerRep = New-Object System.Windows.Threading.DispatcherTimer
$TimerRep.Interval = [TimeSpan]::FromMilliseconds(300)
$TimerRep.Add_Tick({
    $envio = $script:RepEnvio
    if (-not $envio) { $TimerRep.Stop(); return }
    $vencido = ((Get-Date) - $envio.Inicio).TotalSeconds -gt 90
    if (-not $envio.H.IsCompleted -and -not $vencido) { return }
    $TimerRep.Stop(); $script:RepEnvio = $null
    $r = $null
    if ($envio.H.IsCompleted) { try { $r = @($envio.PS.EndInvoke($envio.H)) | Select-Object -Last 1 } catch {} }
    else { try { [void]$envio.PS.BeginStop($null, $null) } catch {} }
    try { if ($envio.H.IsCompleted) { $envio.PS.Dispose() } } catch {}
    $btnRepEnviar.IsEnabled = $true; $btnRepAdjuntar.IsEnabled = $true; $btnRepCancelar.IsEnabled = $true
    if ($r -and $r.Ok) {
        Write-McKayLog 'App' "Reporte de problema enviado a soporte ($($script:RepAdj.Count) adjuntos)"
        Add-ReporteEnviado
        $ovRep.Visibility = 'Collapsed'
        $resp = if ("$($txtRepCorreo.Text)".Trim()) { 'Si hace falta, te respondemos a tu correo.' } else { 'Como no dejaste correo, no te podemos responder, pero el reporte sirve igual para arreglar el problema.' }
        Show-Dialogo -Titulo '¡Listo, gracias!' -Texto "El reporte llegó a soporte de McKay System. $resp" -Si 'Listo' -No '' -Icono 'E73E' -Tono 'Verde'
        return
    }
    $motivo = if ($vencido) { 'tardó demasiado' } elseif ($r) { "$($r.Error)" } else { 'sin respuesta' }
    Write-McKayLog 'App' "No se pudo enviar el reporte al buzón: $motivo"
    if ($r -and "$($r.Error)" -eq 'muchos') {
        Set-RepEstado "Ahora llegaron demasiados reportes juntos. Probá de nuevo en un rato, o tocá «Copiar el reporte» y mandalo a $McKaySoporte." $Pal.WARN
        return
    }
    Send-ReportePorCorreo -Motivo 'No se pudo mandar el reporte desde la app (¿hay internet?), así que lo mandamos desde tu correo.'
})
$btnRepEnviar.Add_Click({
    if ($script:RepEnvio) { return }
    if (-not "$($txtRepDesc.Text)".Trim()) { Set-RepEstado 'Contá en una línea qué pasó, así se entiende el reporte.' $Pal.WARN; [void]$txtRepDesc.Focus(); return }
    if (-not $McKayBuzon) { Send-ReportePorCorreo; return }
    if (@(Get-ReportesRecientes).Count -ge 3) { Set-RepEstado "Ya mandaste varios reportes en la última hora. Probá de nuevo más tarde, o tocá «Copiar el reporte» y mandalo a $McKaySoporte." $Pal.WARN; return }
    $correo = "$($txtRepCorreo.Text)".Trim()
    if ($correo -and $correo -notmatch '^[^\s@<>,;]+@[^\s@<>,;]+\.[^\s@<>,;]+$') { Set-RepEstado 'Ese correo no parece estar bien escrito. Corregilo o dejalo vacío.' $Pal.WARN; [void]$txtRepCorreo.Focus(); return }
    # Los adjuntos se revisan de nuevo justo antes de mandar (pudieron cambiar mientras tanto)
    foreach ($a in @($script:RepAdj)) { $r = Test-AdjuntoReporte $a; if (-not $r.Ok) { Set-RepEstado "«$($r.Nombre)»: $($r.Motivo) Quitalo para poder enviar." $Pal.WARN; return } }
    try { $json = New-EnvioReporte -Descripcion $txtRepDesc.Text -Correo $correo -Seccion $script:RepSeccion -Extra $script:RepExtra -Adjuntos @($script:RepAdj) }
    catch { Set-RepEstado "No se pudo preparar el reporte: $($_.Exception.Message)" $Pal.WARN; return }
    $btnRepEnviar.IsEnabled = $false; $btnRepAdjuntar.IsEnabled = $false; $btnRepCancelar.IsEnabled = $false
    Set-RepEstado 'Enviando...' $Pal.MUTE
    $ps = [powershell]::Create()
    [void]$ps.AddScript($EnviarAlBuzon.ToString()).AddArgument($McKayBuzon).AddArgument($json)
    $script:RepEnvio = @{ PS = $ps; H = $ps.BeginInvoke(); Inicio = Get-Date }
    $TimerRep.Start()
})
function Show-Licencia {
    $f = Join-Path $AppDir 'licencias\Licencia-Orion.txt'
    $t = $null; try { if (Test-Path -LiteralPath $f) { $t = [IO.File]::ReadAllText($f, [Text.Encoding]::UTF8) } } catch {}
    if (-not $t) { $t = "McKay System · © 2026 PDC. Todos los derechos reservados.`r`nLicencia Orión 2.0: licencia de uso. McKay System es gratuito y está hecho para ayudar; el programa sigue siendo de PDC.`r`n`r`nMcKay System no recopila datos personales." }
    # Después de la licencia de McKay System: el motor Aurora y los componentes de terceros, con sus avisos
    $mit = ''; try { $mit = [IO.File]::ReadAllText((Join-Path $AppDir 'licencias\MIT-ntfstool.txt'), [Text.Encoding]::UTF8).Trim() } catch {}
    $sep = "`r`n`r`n" + ('─' * 40) + "`r`n`r`n"
    # En inglés o portugués: primero la traducción de cortesía y después el texto oficial en castellano
    $fTr = Join-Path $AppDir ("licencias\Licencia-Orion.$McKayIdioma.txt")
    if ($McKayIdioma -ne 'es' -and (Test-Path -LiteralPath $fTr)) {
        try { $t = [IO.File]::ReadAllText($fTr, [Text.Encoding]::UTF8).Trim() + $sep + (Tr 'TEXTO OFICIAL (EN CASTELLANO)') + "`r`n`r`n" + $t.Trim() } catch {}
    }
    $t = $t.Trim() + $sep + (Tr @"
MOTOR AURORA

Recuperar archivos funciona con el motor Aurora, desarrollado por PDC para McKay System y cubierto por la Licencia Orión 2.0. Solo lee los discos: nunca escribe en el disco que revisa, y lo recuperado se guarda siempre en otro disco o en un pendrive. Busca en la papelera, en las copias automáticas de los programas, en las copias de Windows y en el propio disco, incluso por el contenido de los archivos cuando ya no queda su nombre.
"@) + $sep + (Tr @"
COMPONENTES DE TERCEROS

McKay System incluye partes basadas en el trabajo de otras personas. Sus licencias permiten usarlas así, siempre que se mantengan estos avisos:

• Desinstalar a fondo: la búsqueda de restos de programas está adaptada de Bulk Crap Uninstaller, © Marcin Szeniak, con licencia Apache 2.0. El texto completo de esa licencia está en la carpeta "licencias" de la app (Apache-2.0.txt).

• Motor Aurora: la búsqueda de archivos borrados en discos NTFS está basada en ntfstool, © 2022 thewhiteninja, con licencia MIT (texto completo más abajo).

• Motor Aurora: la forma de reconocer cada tipo de archivo por cómo empieza sigue la idea de Foremost, creado por la Oficina de Investigaciones Especiales de la Fuerza Aérea de EE. UU. y liberado al dominio público.

• Windows y Microsoft Store son marcas de Microsoft. McKay System no está afiliado a Microsoft.
"@) + $(if ($mit) { $sep + (Tr 'LICENCIA MIT DE NTFSTOOL') + "`r`n`r`n" + $mit } else { '' })
    $txtLicTexto.Text = $t.Trim()
    $txtLicVer.Text = Tr ("Versión $McKayVersion · © 2026 PDC · Licencia Orión 2.0 · Gratuito y hecho para ayudar")
    $ovLic.Visibility = 'Visible'
    $txtLicTexto.ScrollToHome(); [void]$btnLicCerrar.Focus()
}
$btnLicencias.Add_Click({ Show-Licencia })
$btnLicCerrar.Add_Click({ $ovLic.Visibility = 'Collapsed' })
. (Join-Path $AppDir 'ui\Version.ps1')
if ($McKayStore) {
    # Desde Microsoft Store: la Store actualiza sola; no se busca en GitHub ni se cambia de versión a mano
    $txtAct.Text = Tr ('Instalada desde Microsoft Store: las versiones nuevas llegan solas por la Store.')
    foreach ($b in $btnBuscarAct, $btnInstalarAct, $btnVolverVer) { $b.Visibility = 'Collapsed' }
}

$btnBuscarAct.Add_Click({
    $txtAct.Text = Tr ('Buscando una versión nueva...')
    try {
        [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
        $rem = Get-VersionPublicada
        if ([version]$rem -gt [version]$McKayVersion) {
            $txtAct.Text = Tr ("Hay una versión nueva: $rem (tenés la $McKayVersion).")
            $btnInstalarAct.Visibility = 'Visible'
        } else { $txtAct.Text = Tr ("Tenés la última versión ($McKayVersion).") }
    } catch { $txtAct.Text = Tr ('No se pudo buscar actualizaciones. ¿Hay conexión a internet?') }
})
# Vuelve a abrir la app con permisos de administrador. Si no se puede (dijeron que no en el aviso de
# Windows, o Windows no deja hacerlo), la app sigue abierta y se explica por qué.
function Restart-ConPermisos {
    if ($script:TrabajoMod -or $script:Trabajo) {
        Show-Dialogo -Titulo 'Esperá a que termine' -Texto 'Hay algo trabajando. Cuando termine, podés reabrir con permisos.' -Si 'Entendido' -No '' -Icono 'E916'
        return
    }
    try {
        $p = Start-PSOculto $PSCommandPath '' -Admin
        Write-McKayLog 'App' "Pidió reabrir con permisos de administrador"
        $Win.Close()
    } catch {
        Write-McKayLog 'App' "No se pudo reabrir con permisos: $($_.Exception.Message)"
        if ($McKayStore) {
            # En la versión de la Store Windows no deja pedir permisos desde adentro: se muestra cómo hacerlo a mano
            Set-SinElevacion; Update-AvisoAdmin; Show-GuiaAdmin
            return
        } else {
            $texto = "Windows no dejó abrirla con permisos de administrador. Si cancelaste el aviso de Windows (UAC), tocá el botón de nuevo y aceptalo. Mientras tanto, la app sigue abierta como estaba."
        }
        Show-Dialogo -Titulo 'No se pudo abrir con permisos' -Texto $texto -Si 'Entendido' -No '' -Icono 'E7BA' -Tono 'Ambar'
    }
}
$btnReabrirAdmin.Add_Click({ Restart-ConPermisos })

function Start-Actualizacion {
    # 1) Con "McKay System.exe": se actualiza en su ventanita, sin consola.
    # 2) Si no está o Windows no deja abrirlo: baja el instalador (run.ps1) y lo corre como archivo.
    # 3) Si nada de eso se puede (antivirus, permisos): ofrece bajar la versión nueva desde la página.
    $exe = Join-Path $AppDir 'McKay System.exe'
    try {
        # Se le pasa el número de este proceso para que espere a que la app se cierre, y se lo arranca
        # fuera de la carpeta de la app (si no, Windows no deja reemplazarla)
        if (Test-Path -LiteralPath $exe) { Start-Process -FilePath $exe -ArgumentList "--instalar --esperar $PID" -WorkingDirectory $env:TEMP -ErrorAction Stop; $script:CerrarYa = $true; $Win.Close(); return }
    } catch { Write-McKayLog 'App' "No se pudo abrir el instalador: $($_.Exception.Message)" }
    try {
        [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
        $run = Join-Path $env:TEMP 'McKay-actualizar.ps1'
        Invoke-WebRequest "https://raw.githubusercontent.com/$McKayRepo/main/run.ps1" -OutFile $run -UseBasicParsing -TimeoutSec 20 -ErrorAction Stop
        Start-Process powershell.exe -WorkingDirectory $env:TEMP -ErrorAction Stop -ArgumentList "-NoProfile -ExecutionPolicy Bypass -File `"$run`" -EsperarProceso $PID"
        $script:CerrarYa = $true; $Win.Close(); return
    } catch { Write-McKayLog 'App' "No se pudo actualizar desde la app: $($_.Exception.Message)" }
    Show-Dialogo -Titulo 'No se pudo actualizar desde la app' -Texto 'Windows o el antivirus no dejaron abrir el instalador. Bajá la versión nueva desde la página: es un solo archivo, lo abrís y se instala encima sin perder nada.' -Si 'Abrir la descarga' -No 'Ahora no' -Icono 'E896' -Tono 'Ambar' -AlAceptar {
        Start-Process ($McKayWeb + '#descargar')
    }
}
$btnInstalarAct.Add_Click({ Start-Actualizacion })
$btnNuevaVerAct.Add_Click({ Start-Actualizacion })
$btnNuevaVerLuego.Add_Click({ $bxNuevaVer.Visibility = 'Collapsed' })

# Al abrir, se fija en GitHub si hay una versión nueva (de fondo: la ventana no espera).
# Si la hay, muestra un aviso en Inicio; nunca actualiza sin que toques "Actualizar".
function Start-ChequeoVersion {
    $ps = [PowerShell]::Create()
    [void]$ps.AddScript({
        param($Repo)
        [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
        try { "$((Invoke-RestMethod "https://api.github.com/repos/$Repo/releases/latest" -UseBasicParsing -TimeoutSec 10).tag_name)".Trim().TrimStart('v') }
        catch { try { "$(Invoke-RestMethod "https://raw.githubusercontent.com/$Repo/main/app/version.txt" -UseBasicParsing -TimeoutSec 10)".Trim() } catch { '' } }
    }).AddArgument($McKayRepo)
    $script:ChequeoVer = [pscustomobject]@{ PS = $ps; H = $ps.BeginInvoke(); Inicio = Get-Date }
    $script:TimerVer = New-Object System.Windows.Threading.DispatcherTimer
    $script:TimerVer.Interval = [TimeSpan]::FromMilliseconds(700)
    $script:TimerVer.Add_Tick({
        $c = $script:ChequeoVer
        if (-not $c.H.IsCompleted) {
            if (((Get-Date) - $c.Inicio).TotalSeconds -gt 30) { $script:TimerVer.Stop(); try { $c.PS.Stop(); $c.PS.Dispose() } catch {} }
            return
        }
        $script:TimerVer.Stop()
        $rem = ''
        try { $rem = "$(@($c.PS.EndInvoke($c.H)) | Select-Object -Last 1)".Trim() } catch {}
        try { $c.PS.Dispose() } catch {}
        $vNueva = $null; $vActual = $null
        if (-not [version]::TryParse($rem, [ref]$vNueva) -or -not [version]::TryParse($McKayVersion, [ref]$vActual)) { return }
        if ($vNueva -gt $vActual) {
            $txtNuevaVer.Text = Tr ("Hay una versión nueva de McKay System: la $rem (tenés la $McKayVersion). Se instala en menos de un minuto y no se pierde nada.")
            $bxNuevaVer.Visibility = 'Visible'
            $txtAct.Text = Tr ("Hay una versión nueva: $rem (tenés la $McKayVersion).")
            $btnInstalarAct.Visibility = 'Visible'
            Write-McKayLog 'App' "Versión nueva disponible: $rem"
        }
    })
    $script:TimerVer.Start()
}

$Win.Add_Activated({ if ($pgDiag.Visibility -eq 'Visible') { Update-Manual } })
$script:CerrarYa = $false
$Win.Add_Closing({
    param($s, $e)
    if ($script:CerrarYa) { return }
    if ($script:TrabajoMod -or $script:Trabajo) {
        $e.Cancel = $true
        $que = if ($script:TrabajoMod) { "$($ModInfo[$script:ModActual].T) todavía está trabajando" } else { 'El diagnóstico todavía está corriendo' }
        Show-Dialogo -Titulo "¿Cerrar igual?" -Texto "$que. Cerrar a la mitad puede dejar algo sin terminar." -Si 'Cerrar igual' -No 'Esperar' -Icono 'E7BA' -Tono 'Ambar' -AlAceptar {
            $script:CerrarYa = $true
            if ($script:TrabajoMod) { Write-McKayLog $script:ModActual 'Cortado al cerrar la ventana' }
            try { if ($script:TrabajoMod) { [void]$script:TrabajoMod.PS.BeginStop($null, $null) } } catch {}
            try { if ($script:Trabajo) { [void]$script:Trabajo.PS.BeginStop($null, $null) } } catch {}
            $Win.Close()
        }
    }
})

# Que la ventana entre siempre en la pantalla (en notebooks con zoom de Windows al 125-150 %
# el alto útil puede ser de unos 670 px)
$area = [System.Windows.SystemParameters]::WorkArea
$Win.MinWidth  = [math]::Min($Win.MinWidth,  $area.Width - 16)
$Win.MinHeight = [math]::Min($Win.MinHeight, $area.Height - 16)
$Win.Width  = [math]::Min($Win.Width,  $area.Width - 24)
$Win.Height = [math]::Min($Win.Height, $area.Height - 24)
$Win.WindowStartupLocation = 'Manual'
$Win.Left = $area.Left + [math]::Max(0, ($area.Width - $Win.Width) / 2)
$Win.Top  = $area.Top + [math]::Max(0, ($area.Height - $Win.Height) / 2)
$script:AnchoOk = $Win.Width -ge 1100

# Ícono de la ventana y de la barra de tareas, y el logo de la barra de título y de Acerca
try {
    $ico = Join-Path $AppDir 'McKaySystem.ico'
    if (Test-Path $ico) { $Win.Icon = [System.Windows.Media.Imaging.BitmapFrame]::Create((New-Object System.Uri($ico)), [System.Windows.Media.Imaging.BitmapCreateOptions]::None, [System.Windows.Media.Imaging.BitmapCacheOption]::OnLoad) }
} catch {}
try {
    $lg = Join-Path $AppDir 'logo.png'
    if (Test-Path $lg) {
        $bmpLogo = New-Object System.Windows.Media.Imaging.BitmapImage
        $bmpLogo.BeginInit(); $bmpLogo.UriSource = New-Object System.Uri($lg); $bmpLogo.CacheOption = [System.Windows.Media.Imaging.BitmapCacheOption]::OnLoad; $bmpLogo.EndInit(); $bmpLogo.Freeze()
        $imgLogoBarra.Source = $bmpLogo
        if ($imgLogoAcerca) { $imgLogoAcerca.Source = $bmpLogo }
        if ($imgLogoLic) { $imgLogoLic.Source = $bmpLogo }
    }
} catch {}

$Win.Add_ContentRendered({ Close-Splash; Send-VentanaLista; Start-Vivo; if (-not $Prueba) { Show-AlAbrir } })
$Win.Add_Closed({
    $script:Vivo.Fin = $true; try { $script:VivoTimer.Stop() } catch {}
    try { . (Join-Path $AppDir 'core\ElevadoCliente.ps1'); Stop-AyudanteConPermisos $script:SesionElev } catch {}
})

$Win.Add_SourceInitialized({
    # Esquinas redondeadas de Windows 11 (en Windows 10 no hace nada)
    try { $h = (New-Object System.Windows.Interop.WindowInteropHelper($Win)).Handle; $v = 2; [void][McKay.Dwm]::DwmSetWindowAttribute($h, 33, [ref]$v, 4) } catch {}
    Set-BarraTitulo $Win
})

# --- Arranque ----------------------------------------------------------------
try {
    $cs = Get-CimInstance Win32_ComputerSystem
    # Tarjeta del equipo: el modelo (lo que la gente reconoce) y debajo Windows y la RAM
    $pcModelo = (("{0} {1}" -f $cs.Manufacturer, $cs.Model).Trim() -replace '(?i)^(System manufacturer|To be filled by O\.E\.M\.)\s*', '' -replace '(?i)\s+(Inc\.?|Corporation|Co\.,? Ltd\.?)(?=\s)', '' -replace '(?i)^(System Product Name|To be filled by O\.E\.M\.)$', '').Trim()
    $txtPcNombre.Text = Tr $(if ($pcModelo) { $pcModelo } else { 'Esta PC' })
    $pcOs = $null; try { $pcOs = Get-CimInstance Win32_OperatingSystem -ErrorAction Stop } catch {}
    $pcWin = if ($pcOs) { ("$($pcOs.Caption)" -replace '(?i)^Microsoft\s+', '' -replace '(?i)\s+(Home|Pro|Education|Enterprise|Single Language|N|for Workstations|IoT|LTSC|S)\b.*$', '').Trim() } else { 'Windows' }
    $pcRam = [math]::Round([double]$cs.TotalPhysicalMemory / 1GB)
    $txtPcModelo.Text = Tr $(if ($pcRam -gt 0) { "$pcWin · $pcRam GB RAM" } else { $pcWin })
    $btnEquipo.ToolTip = Tr ("Nombre de la PC: $env:COMPUTERNAME. Tocá para ver la ficha técnica.")
    if (@(Get-CimInstance Win32_Battery -ErrorAction SilentlyContinue).Count) { $txtPcIco.Text = Glifo 'E7F8' }
} catch { $txtPcNombre.Text = Tr ('Esta PC'); $txtPcModelo.Text = Tr ("$env:COMPUTERNAME") }
# Nombre para el saludo: el que la persona eligió en Ajustes o, si no eligió, el de su cuenta de Windows.
# Si la cuenta tiene un nombre genérico ("Usuario", "Admin", la marca de la PC...), saluda sin nombre.
function Get-NombreWindows {
    $n = ''
    try {
        $cu = Get-CimInstance Win32_UserAccount -Filter "Name='$($env:USERNAME)' AND LocalAccount=True" -ErrorAction Stop | Select-Object -First 1
        if ($cu.FullName) { $n = "$($cu.FullName)".Trim() }
    } catch {}
    if (-not $n) {
        # Cuentas de Microsoft: Windows guarda el nombre que muestra en la pantalla de inicio de sesión
        try {
            $lu = Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Authentication\LogonUI' -ErrorAction Stop
            if ("$($lu.LastLoggedOnSAMUser)" -like "*\$env:USERNAME" -and $lu.LastLoggedOnDisplayName) { $n = "$($lu.LastLoggedOnDisplayName)".Trim() }
        } catch {}
    }
    if (-not $n) { $n = "$env:USERNAME" }
    $n = ($n -split '\s+')[0]
    if ($n -match '@') { $n = ($n -split '@')[0] }
    $n = $n -replace '[\d_\.]+$', ''        # "juan2004" -> "juan"
    $generico = '^(user|usuario|usuaria|admin|administrador|administrator|owner|propietario|dueño|default|invitado|guest|pc|windows|cliente|test|prueba|dell|hp|lenovo|asus|acer|msi|samsung|toshiba|sony|bangho|exo|positivo|compaq|huawei)\d*$'
    if ($n -match $generico -or $n -notmatch '^[\p{L}][\p{L}\.''\-]{1,24}$') { return '' }
    $n.Substring(0, 1).ToUpper() + $n.Substring(1)
}
function Get-TextoSaludo { param([string]$Elegido)
    $e = "$Elegido".Trim()
    $nom = if ($e -eq '-') { '' } elseif ($e) { $e } else { $script:NombreWindows }
    if ($nom) { "$($script:Saludo), $nom" } else { $script:Saludo }
}
$hora = (Get-Date).Hour
$script:Saludo = if ($hora -lt 6) { 'Buenas noches' } elseif ($hora -lt 13) { 'Buen día' } elseif ($hora -lt 20) { 'Buenas tardes' } else { 'Buenas noches' }
$script:NombreWindows = Get-NombreWindows
$txtSaludo.Text = Tr (Get-TextoSaludo "$((Get-AjustesApp).Nombre)")
$txtSaludo.Add_MouseLeftButtonUp({ Show-Pagina 'Acerca'; [void]$txtAjNombre.Focus(); $txtAjNombre.SelectAll() })
$fh = switch ($McKayIdioma) { 'en' { (Get-Date).ToString('dddd, MMMM d', $McKayEs) } 'pt' { (Get-Date).ToString("dddd, d 'de' MMMM", $McKayEs) } default { (Get-Date).ToString("dddd d 'de' MMMM", $Es) } }
$txtFechaHoy.Text = Tr ($fh.Substring(0, 1).ToUpper() + $fh.Substring(1))

if (-not $McKayPortatil) { Remove-TareaVieja }
Set-Splash 'Leyendo tu último diagnóstico...' 75
Update-Inicio
Set-Splash 'Listo' 100
Update-Manual
$aj = Get-AjustesApp
switch ("$($aj.Abrir)") { 'Diag' { $navDiag.IsChecked = $true } 'Asistente' { $navAsistente.IsChecked = $true } default { $navInicio.IsChecked = $true } }
# Ajustes: cargar y guardar solos
$txtAjNombre.Text = Tr ("$($aj.Nombre)")
$chkAjAvisos.IsChecked = [bool]$aj.Avisos
switch ("$($aj.Abrir)") { 'Diag' { $rbAbrirDiag.IsChecked = $true } 'Asistente' { $rbAbrirAsis.IsChecked = $true } default { $rbAbrirInicio.IsChecked = $true } }
function Save-AjustesDesdeVentana {
    $a = Get-AjustesApp
    $a.Nombre = "$($txtAjNombre.Text)".Trim()
    $a.Avisos = [bool]$chkAjAvisos.IsChecked
    $a.Abrir = if ($rbAbrirDiag.IsChecked) { 'Diag' } elseif ($rbAbrirAsis.IsChecked) { 'Asistente' } else { 'Inicio' }
    Save-AjustesApp $a
    $txtSaludo.Text = Tr (Get-TextoSaludo $a.Nombre)
    $txtAjGuardado.Text = Tr ('Guardado.')
}
$txtAjNombre.Add_LostFocus({ Save-AjustesDesdeVentana })
$txtAjNombre.Add_KeyDown({ param($s, $e) if ("$($e.Key)" -eq 'Return') { Save-AjustesDesdeVentana } })
foreach ($c in $chkAjAvisos, $rbAbrirInicio, $rbAbrirDiag, $rbAbrirAsis) { $c.Add_Click({ Save-AjustesDesdeVentana }) }
# Colores: se guardan y se ven al volver a abrir la app (la ventana se arma con los colores al abrir)
switch ($TemaActual) { 'Oscuro' { $rbTemaOscuro.IsChecked = $true } 'Claro' { $rbTemaClaro.IsChecked = $true } default { $rbTemaDaedalus.IsChecked = $true } }
function Set-TemaElegido { param([string]$Tema)
    $a = Get-AjustesApp
    $guardado = "$($a.Tema)"; if ($guardado -in '', 'Azul', 'Dedalo') { $guardado = 'Daedalus' }   # el tema de fábrica cambió de nombre en la 3.6.5
    if ($guardado -eq $Tema) { return }
    $a | Add-Member -NotePropertyName Tema -NotePropertyValue $Tema -Force
    Save-AjustesApp $a
    Write-McKayLog 'App' "Colores: $Tema"
    if ($Tema -eq $TemaActual) { $txtAjGuardado.Text = Tr ('Guardado.'); return }
    if ($script:TrabajoMod -or $script:Trabajo) { $txtAjGuardado.Text = Tr ('Guardado. Los colores nuevos se ven la próxima vez que abras McKay System.'); return }
    $txtAjGuardado.Text = Tr ('Guardado. Los colores nuevos se ven al volver a abrir McKay System.')
    Show-Dialogo -Titulo "¿Reabrir con los colores $(@{ Claro = 'claros'; Oscuro = 'oscuros'; Daedalus = 'Daedalus' }[$Tema])?" -Texto 'McKay System se cierra y se vuelve a abrir en unos segundos.' -Si 'Reabrir ahora' -No 'Más tarde' -Icono 'E790' -AlAceptar {
        $script:CerrarYa = $true
        $null = Start-PSOculto (Join-Path $AppDir 'McKaySystem.ps1')
        $Win.Close()
    }
}
# Idioma: Automático (el de Windows), Español, English o Português. Se aplica al volver a abrir la app.
switch ("$((Get-AjustesApp).Idioma)") { 'es' { $rbIdiEs.IsChecked = $true } 'en' { $rbIdiEn.IsChecked = $true } 'pt' { $rbIdiPt.IsChecked = $true } default { $rbIdiAuto.IsChecked = $true } }
function Set-IdiomaElegido { param([string]$Idioma)
    $a = Get-AjustesApp
    if ("$($a.Idioma)" -eq $Idioma -or (-not "$($a.Idioma)" -and $Idioma -eq 'auto')) { return }
    $a | Add-Member -NotePropertyName Idioma -NotePropertyValue $Idioma -Force
    Save-AjustesApp $a
    Write-McKayLog 'App' "Idioma: $Idioma"
    $txtAjGuardado.Text = Tr ('Guardado. El idioma nuevo se ve al volver a abrir McKay System.')
    if ($script:TrabajoMod -or $script:Trabajo) { return }
    Show-Dialogo -Titulo '¿Reabrir McKay System en el idioma elegido?' -Texto 'McKay System se cierra y se vuelve a abrir en unos segundos.' -Si 'Reabrir ahora' -No 'Más tarde' -Icono 'E774' -AlAceptar {
        $script:CerrarYa = $true
        $null = Start-PSOculto (Join-Path $AppDir 'McKaySystem.ps1')
        $Win.Close()
    }
}
$rbIdiAuto.Add_Click({ Set-IdiomaElegido 'auto' })
$rbIdiEs.Add_Click({ Set-IdiomaElegido 'es' })
$rbIdiEn.Add_Click({ Set-IdiomaElegido 'en' })
$rbIdiPt.Add_Click({ Set-IdiomaElegido 'pt' })
$rbTemaClaro.Add_Click({ Set-TemaElegido 'Claro' })
$rbTemaOscuro.Add_Click({ Set-TemaElegido 'Oscuro' })
$rbTemaDaedalus.Add_Click({ Set-TemaElegido 'Daedalus' })
# Qué hay de nuevo: una vez, después de actualizar
function Show-Novedades {
    $a = Get-AjustesApp
    if ("$($a.UltimaVersionVista)" -eq $McKayVersion) { return }
    $primera = -not "$($a.UltimaVersionVista)"
    $a.UltimaVersionVista = $McKayVersion; Save-AjustesApp $a
    if ($primera) { return $false }      # recién instalada: no hay nada "nuevo" que contar
    try {
        $nov = @(Get-Content (Join-Path $AppDir 'novedades.json') -Raw -Encoding UTF8 | ConvertFrom-Json | ForEach-Object { $_ }) | Where-Object { $_.Version -eq $McKayVersion } | Select-Object -First 1
        if ($nov) { Show-Dialogo -Titulo "Qué hay de nuevo en la $McKayVersion" -Lista @($nov.Cambios) -Si 'Entendido' -No '' -Icono 'E789' -Tono 'Verde'; return $true }
    } catch {}
    return $false
}
Write-McKayLog 'App' "McKay System $McKayVersion abierto (admin: $(Test-Admin))"
if (-not $Prueba -and -not $McKayStore) { try { Start-ChequeoVersion } catch {} }

if ($Prueba) { . (Join-Path $AppDir 'ui\Prueba.ps1'); exit $PruebaCodigo }

$app = New-Object System.Windows.Application
$app.ShutdownMode = 'OnMainWindowClose'
try { [void]$app.Run($Win) } catch { Show-Error $_.Exception.Message }
