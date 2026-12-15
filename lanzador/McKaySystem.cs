// MCKAY SYSTEM - "McKay System.exe": lanzador e instalador
// Copyright (c) 2026 Juan. Todos los derechos reservados. Licencia Orión 1.0.
//
// Un solo archivo con tres usos:
//  1. Dentro de la carpeta de la app (al lado de McKaySystem.ps1): abre la app sin ninguna
//     consola. PowerShell arranca sin ventana propia, así Windows Terminal no se abre.
//  2. "--ps <script> [--esperar] [argumentos]": corre otro script de la app sin consola
//     (lo usan el ayudante con permisos, el desinstalador y el volver a la versión anterior).
//  3. Suelto (bajado de la página) o con "--instalar": instala o actualiza McKay System.
//     Baja la última versión publicada, comprueba su huella SHA256, la copia en
//     %LOCALAPPDATA%\McKaySystem\app (la versión que estaba queda en app.anterior), crea los
//     accesos directos y la registra en Configuración > Aplicaciones. No ejecuta nada bajado
//     hasta haber comprobado la huella. "--instalar --esperar <pid>" espera a que se cierre la
//     app que pidió la actualización.
//     El cambio de versión nunca queda a medias: la versión nueva se prepara al lado (app.nueva)
//     y después se cambian las carpetas de nombre. Si Windows no deja (algo sigue usando la app),
//     la versión que estaba queda intacta y se vuelve a abrir.
//
// Se compila en GitHub (csc de .NET Framework 4, que trae todo Windows 10 y 11):
//   csc /target:winexe /win32icon:app\McKaySystem.ico /r:System.IO.Compression.dll
//       /r:System.IO.Compression.FileSystem.dll /out:"app\McKay System.exe" lanzador\McKaySystem.cs

using System;
using System.Diagnostics;
using System.Drawing;
using System.IO;
using System.IO.Compression;
using System.Net;
using System.Runtime.InteropServices;
using System.Security.Cryptography;
using System.Text;
using System.Threading;
using System.Windows.Forms;
using Microsoft.Win32;

[assembly: System.Reflection.AssemblyTitle("McKay System")]
[assembly: System.Reflection.AssemblyProduct("McKay System")]
[assembly: System.Reflection.AssemblyDescription("Diagnóstico y mantenimiento de Windows")]
[assembly: System.Reflection.AssemblyCompany("Juan")]
[assembly: System.Reflection.AssemblyCopyright("Copyright (c) 2026 Juan. Licencia Orión 1.0")]

namespace McKay
{
    static class Programa
    {
        const string Repo = "PDC-Corp/McKay-System";
        const string NombreExe = "McKay System.exe";

        static string PowerShell
        {
            get { return Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.System), @"WindowsPowerShell\v1.0\powershell.exe"); }
        }

        [STAThread]
        static int Main(string[] args)
        {
            string aqui = AppDomain.CurrentDomain.BaseDirectory;
            bool hayApp = File.Exists(Path.Combine(aqui, "McKaySystem.ps1"));

            if (args.Length > 0 && args[0] == "--instalar")
            {
                int pid = 0;
                if (args.Length > 2 && args[1] == "--esperar") int.TryParse(args[2], out pid);
                return Instalar(true, pid);
            }
            if (args.Length > 1 && args[0] == "--ps")
            {
                bool esperar = args.Length > 2 && args[2] == "--esperar";
                int desde = esperar ? 3 : 2;
                string resto = Unir(args, desde);
                return Correr(args[1], resto, esperar);
            }
            if (!hayApp) return Instalar(false, 0);
            return Correr(Path.Combine(aqui, "McKaySystem.ps1"), Unir(args, 0), false);
        }

        static string Unir(string[] a, int desde)
        {
            var sb = new StringBuilder();
            for (int i = desde; i < a.Length; i++)
            {
                string s = a[i];
                if (sb.Length > 0) sb.Append(' ');
                if (s.Length == 0 || s.IndexOfAny(new[] { ' ', '\t', '"' }) >= 0) sb.Append('"').Append(s.Replace("\"", "\\\"")).Append('"');
                else sb.Append(s);
            }
            return sb.ToString();
        }

        // Corre un script de PowerShell sin consola. Con "esperar", devuelve su código de salida.
        static int Correr(string script, string argumentos, bool esperar)
        {
            var psi = new ProcessStartInfo(PowerShell,
                "-NoProfile -ExecutionPolicy Bypass -Sta -WindowStyle Hidden -File \"" + script + "\" " + argumentos);
            psi.UseShellExecute = false;
            psi.CreateNoWindow = true;
            psi.WorkingDirectory = Path.GetDirectoryName(script);
            try
            {
                using (var p = Process.Start(psi))
                {
                    if (!esperar) return 0;
                    p.WaitForExit();
                    return p.ExitCode;
                }
            }
            catch (Exception e)
            {
                MessageBox.Show("No se pudo abrir McKay System:\n" + e.Message, "McKay System", MessageBoxButtons.OK, MessageBoxIcon.Error);
                return 1;
            }
        }

        // ---------------------------------------------------------------- Instalador
        static int Instalar(bool pedido, int esperarPid)
        {
            string baseDir = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), "McKaySystem");
            string yo = Application.ExecutablePath;
            // Nunca "pararse" adentro de la carpeta de la app: Windows no deja cambiarla mientras
            // un programa la tiene como carpeta de trabajo (por eso las actualizaciones quedaban a medias)
            try { Environment.CurrentDirectory = Path.GetTempPath(); } catch { }

            // Si corre desde la carpeta que va a reemplazar, se copia a TEMP y sigue desde ahí
            if (yo.StartsWith(Path.Combine(baseDir, "app"), StringComparison.OrdinalIgnoreCase))
            {
                try
                {
                    string copia = Path.Combine(Path.GetTempPath(), "McKay-System-Instalador.exe");
                    File.Copy(yo, copia, true);
                    Process.Start(new ProcessStartInfo(copia, "--instalar --esperar " + (esperarPid > 0 ? esperarPid : Process.GetCurrentProcess().Id)) { WorkingDirectory = Path.GetTempPath(), UseShellExecute = false });
                    return 0;
                }
                catch (Exception e)
                {
                    MessageBox.Show("No se pudo preparar la actualización:\n" + e.Message, "McKay System", MessageBoxButtons.OK, MessageBoxIcon.Error);
                    return 1;
                }
            }

            Application.EnableVisualStyles();
            Application.SetCompatibleTextRenderingDefault(false);
            var v = new Ventana(baseDir, esperarPid);
            Application.Run(v);
            return v.Resultado;
        }

        class Ventana : Form
        {
            readonly string baseDir;
            readonly int esperarPid;
            readonly Label titulo = new Label(), estado = new Label();
            readonly ProgressBar barra = new ProgressBar();
            readonly Button boton = new Button();
            public int Resultado = 1;
            bool terminado;
            static readonly bool Prueba = Environment.GetEnvironmentVariable("MCKAY_PRUEBA_INSTALADOR") == "1";

            static readonly Color Fondo = Color.FromArgb(0x1B, 0x20, 0x26), Tarjeta = Color.FromArgb(0x25, 0x2C, 0x33),
                                  Texto = Color.FromArgb(0xE6, 0xEA, 0xEE), Suave = Color.FromArgb(0x9C, 0xA6, 0xB0),
                                  Azul = Color.FromArgb(0x4A, 0x9B, 0xE8);

            public Ventana(string b, int pid)
            {
                baseDir = b; esperarPid = pid;
                Text = "Instalar McKay System";
                try { Icon = Icon.ExtractAssociatedIcon(Application.ExecutablePath); } catch { }
                FormBorderStyle = FormBorderStyle.FixedDialog; MaximizeBox = false; MinimizeBox = true;
                StartPosition = FormStartPosition.CenterScreen;
                ClientSize = new Size(480, 210);
                BackColor = Fondo; ForeColor = Texto;
                Font = new Font("Segoe UI", 10f);

                var linea = new Panel { BackColor = Azul, Height = 2, Dock = DockStyle.Top };
                var logo = new PictureBox { Left = 28, Top = 30, Width = 48, Height = 48, SizeMode = PictureBoxSizeMode.Zoom };
                try { logo.Image = Icon.ExtractAssociatedIcon(Application.ExecutablePath).ToBitmap(); } catch { }
                titulo.SetBounds(90, 30, 360, 30); titulo.Font = new Font("Segoe UI Semibold", 15f); titulo.Text = "McKay System";
                estado.SetBounds(90, 62, 362, 44); estado.ForeColor = Suave; estado.Text = "Preparando la instalación...";
                barra.SetBounds(28, 118, 424, 8); barra.Style = ProgressBarStyle.Marquee; barra.MarqueeAnimationSpeed = 30;
                boton.SetBounds(332, 150, 120, 36); boton.Text = "Cancelar"; boton.FlatStyle = FlatStyle.Flat;
                boton.BackColor = Tarjeta; boton.ForeColor = Texto; boton.FlatAppearance.BorderColor = Color.FromArgb(0x46, 0x50, 0x5B);
                boton.Click += (s, e) => Close();
                Controls.AddRange(new Control[] { linea, logo, titulo, estado, barra, boton });
                Shown += (s, e) => new Thread(Trabajar) { IsBackground = true }.Start();
                FormClosing += (s, e) => { if (!terminado) Resultado = 1; };
            }

            void Estado(string t, int pct = -1)
            {
                BeginInvoke((Action)(() =>
                {
                    estado.Text = t;
                    if (pct < 0) { barra.Style = ProgressBarStyle.Marquee; }
                    else { barra.Style = ProgressBarStyle.Continuous; barra.Value = Math.Max(0, Math.Min(100, pct)); }
                }));
            }

            void Fin(bool ok, string t)
            {
                BeginInvoke((Action)(() =>
                {
                    terminado = true; Resultado = ok ? 0 : 1;
                    estado.Text = t; estado.ForeColor = ok ? Color.FromArgb(0x3C, 0xC4, 0x8E) : Color.FromArgb(0xF2, 0x75, 0x6A);
                    barra.Style = ProgressBarStyle.Continuous; barra.Value = ok ? 100 : 0;
                    boton.Text = "Cerrar";
                    if (ok || Prueba) { var t2 = new System.Windows.Forms.Timer { Interval = 1500 }; t2.Tick += (s, e) => Close(); t2.Start(); }
                }));
            }

            void Trabajar()
            {
                string zip = Path.Combine(Path.GetTempPath(), "mckay_" + Guid.NewGuid().ToString("N").Substring(0, 10) + ".zip");
                string tmp = zip.Substring(0, zip.Length - 4);
                try
                {
                    ServicePointManager.SecurityProtocol = (SecurityProtocolType)3072;   // TLS 1.2
                    // Hasta la 3.0 la carpeta se llamaba TallerPC
                    string viejo = Path.Combine(Path.GetDirectoryName(baseDir), "TallerPC");
                    if (Directory.Exists(viejo) && !Directory.Exists(baseDir)) { try { Directory.Move(viejo, baseDir); } catch { } }
                    string destino = Path.Combine(baseDir, "app");

                    string url = "https://github.com/" + Repo + "/releases/latest/download/McKay-System.zip";
                    Estado("Descargando la última versión...", 0);
                    using (var wc = new WebClient())
                    {
                        wc.Headers.Add("User-Agent", "McKay-System-Instalador");
                        var listo = new ManualResetEvent(false); Exception err = null;
                        wc.DownloadProgressChanged += (s, e) => Estado("Descargando la última versión... " + e.ProgressPercentage + " %", e.ProgressPercentage);
                        wc.DownloadFileCompleted += (s, e) => { err = e.Error; listo.Set(); };
                        wc.DownloadFileAsync(new Uri(url), zip);
                        listo.WaitOne();
                        if (err != null) throw new Exception("No se pudo descargar. Revisá la conexión a internet.");
                    }
                    Estado("Comprobando que la descarga llegó entera...");
                    string esperada;
                    using (var wc = new WebClient()) { wc.Headers.Add("User-Agent", "McKay-System-Instalador"); esperada = wc.DownloadString(url + ".sha256").Trim().Split(' ', '\t')[0].ToLowerInvariant(); }
                    string real;
                    using (var sha = SHA256.Create()) using (var f = File.OpenRead(zip))
                        real = BitConverter.ToString(sha.ComputeHash(f)).Replace("-", "").ToLowerInvariant();
                    if (real != esperada) throw new Exception("La descarga llegó dañada (la huella no coincide). Volvé a intentar.");

                    Estado("Instalando...");
                    ZipFile.ExtractToDirectory(zip, tmp);
                    string origen = Path.Combine(tmp, "app");
                    if (!File.Exists(Path.Combine(origen, "McKaySystem.ps1"))) throw new Exception("La descarga no tiene los archivos esperados.");

                    // 1. La versión nueva se prepara al lado, sin tocar la que está instalada
                    Directory.CreateDirectory(baseDir);
                    Limpiar(baseDir);
                    string nueva = Path.Combine(baseDir, "app.nueva");
                    Copiar(origen, nueva);
                    foreach (string f in Directory.GetFiles(nueva, "*", SearchOption.AllDirectories)) DeleteFile(f + ":Zone.Identifier");

                    // 2. Espera a que se cierre la app que pidió la actualización (y su ayudante con permisos)
                    Estado("Esperando que se cierre McKay System...");
                    if (esperarPid > 0)
                    {
                        try { using (var p = Process.GetProcessById(esperarPid)) p.WaitForExit(30000); } catch { }
                    }
                    Thread.Sleep(1500);

                    // 3. Cambio de carpetas: app -> app.anterior y app.nueva -> app. Son cambios de nombre:
                    //    o salen bien o no cambia nada, así nunca queda una app a medio borrar.
                    Estado("Instalando...");
                    string anterior = Path.Combine(baseDir, "app.anterior");
                    bool habia = Directory.Exists(destino);
                    if (habia)
                    {
                        if (Directory.Exists(anterior))
                        {
                            try { Directory.Delete(anterior, true); }
                            catch { try { Directory.Move(anterior, Path.Combine(baseDir, "app.borrar-" + Guid.NewGuid().ToString("N").Substring(0, 8))); } catch { } }
                        }
                        bool movida = false;
                        for (int i = 0; i < 60 && !movida; i++)
                        {
                            try { Directory.Move(destino, anterior); movida = true; }
                            catch
                            {
                                if (i == 6) Estado("McKay System todavía se está cerrando... (si lo abriste de nuevo, cerralo)");
                                Thread.Sleep(500);
                            }
                        }
                        if (!movida)
                        {
                            try { Directory.Delete(nueva, true); } catch { }
                            AbrirApp(destino);
                            throw new Exception("No se pudo actualizar porque McKay System seguía abierto. Tu versión sigue funcionando igual: cerrala y probá de nuevo.");
                        }
                    }
                    try { Directory.Move(nueva, destino); }
                    catch (Exception e)
                    {
                        // Si falla el último paso, se deja todo como estaba
                        if (habia) { try { Directory.Move(anterior, destino); } catch { } }
                        AbrirApp(destino);
                        throw new Exception("No se pudo terminar de instalar (" + e.Message + "). Tu versión sigue funcionando igual.");
                    }

                    Estado("Creando los accesos directos...");
                    string exe = Path.Combine(destino, NombreExe);
                    string ico = Path.Combine(destino, "McKaySystem.ico");
                    foreach (var carpeta in new[] { Environment.GetFolderPath(Environment.SpecialFolder.Programs), Environment.GetFolderPath(Environment.SpecialFolder.DesktopDirectory) })
                    {
                        if (string.IsNullOrEmpty(carpeta)) continue;
                        try { File.Delete(Path.Combine(carpeta, "Taller PC.lnk")); } catch { }
                        try { Acceso(Path.Combine(carpeta, "McKay System.lnk"), exe, destino, ico); } catch { }
                    }
                    Registrar(destino, exe, ico);

                    Estado("Abriendo McKay System...");
                    AbrirApp(destino);
                    Fin(true, "Listo: McKay System quedó instalado.");
                }
                catch (Exception e) { Fin(false, e.Message); }
                finally
                {
                    try { File.Delete(zip); } catch { }
                    try { if (Directory.Exists(tmp)) Directory.Delete(tmp, true); } catch { }
                }
            }

            // Abre la app (la nueva, o la que ya estaba si no se pudo actualizar)
            static void AbrirApp(string carpeta)
            {
                if (Prueba) return;   // las pruebas automáticas no abren la app
                try
                {
                    string exe = Path.Combine(carpeta, NombreExe);
                    if (File.Exists(exe)) Process.Start(new ProcessStartInfo(exe) { WorkingDirectory = carpeta, UseShellExecute = true });
                }
                catch { }
            }

            // Restos de actualizaciones anteriores que no se pudieron borrar en su momento
            static void Limpiar(string baseDir)
            {
                foreach (string d in Directory.GetDirectories(baseDir))
                {
                    string n = Path.GetFileName(d);
                    if (n == "app.nueva" || n.StartsWith("app.borrar-", StringComparison.OrdinalIgnoreCase)) { try { Directory.Delete(d, true); } catch { } }
                }
                if (Directory.Exists(Path.Combine(baseDir, "app.nueva"))) throw new Exception("Quedó una instalación anterior a medio terminar y no se pudo limpiar. Reiniciá la PC y volvé a intentar.");
            }

            void Registrar(string destino, string exe, string ico)
            {
                try
                {
                    Registry.CurrentUser.DeleteSubKeyTree(@"Software\Microsoft\Windows\CurrentVersion\Uninstall\TallerPC", false);
                    using (var k = Registry.CurrentUser.CreateSubKey(@"Software\Microsoft\Windows\CurrentVersion\Uninstall\McKaySystem"))
                    {
                        string ver = "";
                        try { ver = File.ReadAllText(Path.Combine(destino, "version.txt")).Trim(); } catch { }
                        long bytes = 0;
                        foreach (string f in Directory.GetFiles(destino, "*", SearchOption.AllDirectories)) bytes += new FileInfo(f).Length;
                        k.SetValue("DisplayName", "McKay System");
                        k.SetValue("DisplayVersion", ver);
                        k.SetValue("Publisher", "Juan (McKay System)");
                        k.SetValue("DisplayIcon", ico);
                        k.SetValue("InstallLocation", baseDir);
                        k.SetValue("UninstallString", "\"" + exe + "\" --ps \"" + Path.Combine(destino, @"core\Desinstalar.ps1") + "\"");
                        k.SetValue("URLInfoAbout", "https://pdc-corp.github.io/McKay-System/");
                        k.SetValue("HelpLink", "https://github.com/" + Repo);
                        k.SetValue("Comments", "Diagnóstico y mantenimiento de Windows");
                        k.SetValue("InstallDate", DateTime.Now.ToString("yyyyMMdd"));
                        k.SetValue("NoModify", 1, RegistryValueKind.DWord);
                        k.SetValue("NoRepair", 1, RegistryValueKind.DWord);
                        k.SetValue("EstimatedSize", (int)(bytes / 1024), RegistryValueKind.DWord);
                    }
                }
                catch { }
            }
        }

        static void Copiar(string de, string a)
        {
            Directory.CreateDirectory(a);
            foreach (string d in Directory.GetDirectories(de, "*", SearchOption.AllDirectories))
                Directory.CreateDirectory(a + d.Substring(de.Length));
            foreach (string f in Directory.GetFiles(de, "*", SearchOption.AllDirectories))
                File.Copy(f, a + f.Substring(de.Length), true);
        }

        [DllImport("kernel32.dll", CharSet = CharSet.Unicode, SetLastError = true)]
        static extern bool DeleteFile(string ruta);

        // Acceso directo con el mismo Id de app que usa la ventana, para que la barra de tareas la agrupe bien
        static void Acceso(string lnk, string destino, string carpeta, string ico)
        {
            Type t = Type.GetTypeFromProgID("WScript.Shell");
            object sh = Activator.CreateInstance(t);
            object sc = t.InvokeMember("CreateShortcut", System.Reflection.BindingFlags.InvokeMethod, null, sh, new object[] { lnk });
            Type ts = sc.GetType();
            Action<string, object> poner = (n, v) => ts.InvokeMember(n, System.Reflection.BindingFlags.SetProperty, null, sc, new[] { v });
            poner("TargetPath", destino);
            poner("WorkingDirectory", carpeta);
            poner("IconLocation", ico);
            poner("Description", "McKay System: diagnóstico y mantenimiento de Windows");
            ts.InvokeMember("Save", System.Reflection.BindingFlags.InvokeMethod, null, sc, null);
            Marshal.ReleaseComObject(sc); Marshal.ReleaseComObject(sh);
            try { AppId.Poner(lnk, "McKaySystem.App"); } catch { }
        }
    }

    static class AppId
    {
        [StructLayout(LayoutKind.Sequential, Pack = 4)] struct Clave { public Guid fmtid; public uint pid; }
        [StructLayout(LayoutKind.Explicit)] struct Valor { [FieldOffset(0)] public ushort vt; [FieldOffset(8)] public IntPtr p; [FieldOffset(16)] public IntPtr p2; }
        [ComImport, InterfaceType(ComInterfaceType.InterfaceIsIUnknown), Guid("886D8EEB-8CF2-4446-8D02-CDBA1DBDCF99")]
        interface IPropertyStore { void GetCount(out uint c); void GetAt(uint i, out Clave k); void GetValue(ref Clave k, out Valor v); void SetValue(ref Clave k, ref Valor v); void Commit(); }
        [ComImport, InterfaceType(ComInterfaceType.InterfaceIsIUnknown), Guid("0000010b-0000-0000-C000-000000000046")]
        interface IPersistFile
        {
            void GetClassID(out Guid g); [PreserveSig] int IsDirty();
            void Load([MarshalAs(UnmanagedType.LPWStr)] string f, uint modo);
            void Save([MarshalAs(UnmanagedType.LPWStr)] string f, [MarshalAs(UnmanagedType.Bool)] bool recordar);
            void SaveCompleted([MarshalAs(UnmanagedType.LPWStr)] string f);
            void GetCurFile([MarshalAs(UnmanagedType.LPWStr)] out string f);
        }
        [ComImport, Guid("00021401-0000-0000-C000-000000000046")] class CShellLink { }
        public static void Poner(string lnk, string id)
        {
            object o = new CShellLink();
            try
            {
                var pf = (IPersistFile)o; pf.Load(lnk, 2);
                var ps = (IPropertyStore)o;
                var k = new Clave { fmtid = new Guid("9F4C2855-9F79-4B39-A8D0-E1D42DE1D5F3"), pid = 5 };
                var v = new Valor { vt = 31, p = Marshal.StringToCoTaskMemUni(id) };
                try { ps.SetValue(ref k, ref v); ps.Commit(); } finally { Marshal.FreeCoTaskMem(v.p); }
                pf.Save(lnk, true);
            }
            finally { Marshal.ReleaseComObject(o); }
        }
    }
}
