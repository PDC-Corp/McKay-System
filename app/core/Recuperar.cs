// MCKAY SYSTEM - Motor Aurora (el de "Recuperar archivos")
// ----------------------------------------------------------
// Lee el disco "en crudo" (solo lectura, nunca escribe en él) y encuentra los archivos
// borrados que todavía figuran en la lista interna del disco:
//   - NTFS (discos de Windows): recorre la tabla de archivos ($MFT). Cada archivo borrado
//     queda ahí con su nombre, su carpeta, sus fechas y los lugares del disco donde estaba.
//     El mapa de lugares ocupados ($Bitmap) dice si esos lugares ya se volvieron a usar.
//     Basado en ntfstool (command_undelete) © thewhiteninja, licencia MIT.
//   - FAT32 y exFAT (pendrives y tarjetas): recorre las carpetas buscando las entradas
//     marcadas como borradas. Código propio.
// También reconoce los archivos de la papelera vaciada ($R/$I) y devuelve su nombre original.
// Antes de mostrar un archivo, mira sus primeros bytes: si el disco ya los borró (SSD) o no
// coinciden con el tipo de archivo, lo avisa en vez de prometer algo que no va a andar.
// C# 5 (es lo que compila PowerShell 5.1).
using System;
using System.Collections.Generic;
using System.ComponentModel;
using System.IO;
using System.Runtime.InteropServices;
using System.Text;
using Microsoft.Win32.SafeHandles;

namespace McKay
{
    public class RecTramo
    {
        public long Inicio;   // byte del disco donde empieza
        public long Largo;    // bytes
        public bool Vacio;    // tramo "disperso": son ceros, no hay nada que leer
    }

    public class RecArchivo
    {
        public string Sistema = "";
        public string Unidad = "";
        public string Nombre = "";
        public string Carpeta = "";      // sin letra de unidad, ej. \Users\Juan\Desktop ("" = no se sabe)
        public long Tamano;
        public DateTime Fecha = DateTime.MinValue;       // la más nueva que se conoce (aproximada)
        public DateTime FechaBorrado = DateTime.MinValue; // exacta, solo si vino de la papelera
        public int Recuperable;          // 0 a 100
        public string Motivo = "";       // por qué no se puede (o qué tener en cuenta)
        public string Estado = "";       // sano | vacio | distinto | "" (no se pudo saber)
        public bool Papelera;
        public string Clave = "";        // para volver a encontrarlo al recuperar
        public List<RecTramo> Tramos = new List<RecTramo>();
        public byte[] Residente;         // archivos chiquitos que entran dentro de la tabla (NTFS)

        public string Extension
        {
            get { int p = Nombre.LastIndexOf('.'); return p >= 0 ? Nombre.Substring(p + 1).ToLowerInvariant() : ""; }
        }
    }

    public class RecFiltro
    {
        public string[] Extensiones;     // null o vacío = todos (en minúscula, sin punto)
        public DateTime Desde = DateTime.MinValue;
        public string[] Carpetas;        // prefijos (sin letra), null = cualquiera
        public long TamanoMin = 1;
        public bool IncluirSistema;
        public int Maximo = 3000;
    }

    // Lectura del disco en crudo, siempre alineada a 4 KB (Windows lo exige para \\.\X:)
    internal class RecLector : IDisposable
    {
        [DllImport("kernel32.dll", SetLastError = true, CharSet = CharSet.Unicode)]
        static extern SafeFileHandle CreateFile(string n, uint acceso, uint compartir, IntPtr seg, uint crear, uint flags, IntPtr plantilla);

        FileStream fs;
        byte[] tmp = new byte[1 << 20];
        public long Largo;

        public RecLector(string unidad)
        {
            SafeFileHandle h = CreateFile(@"\\.\" + unidad + ":", 0x80000000, 3, IntPtr.Zero, 3, 0, IntPtr.Zero);
            if (h.IsInvalid) throw new Win32Exception(Marshal.GetLastWin32Error());
            fs = new FileStream(h, FileAccess.Read, 4096, false);
            try { Largo = new DriveInfo(unidad).TotalSize; } catch { Largo = long.MaxValue; }
        }

        public void Leer(long pos, byte[] dest, int off, int cant)
        {
            while (cant > 0)
            {
                long ini = pos & ~4095L;
                int delta = (int)(pos - ini);
                int quiero = Math.Min(cant, tmp.Length - delta);
                int bloque = (delta + quiero + 4095) & ~4095;
                fs.Position = ini;
                int leidos = 0;
                while (leidos < bloque)
                {
                    int n = fs.Read(tmp, leidos, bloque - leidos);
                    if (n <= 0) break;
                    leidos += n;
                }
                if (leidos < delta + quiero) Array.Clear(tmp, leidos, delta + quiero - leidos);
                Buffer.BlockCopy(tmp, delta, dest, off, quiero);
                pos += quiero; off += quiero; cant -= quiero;
            }
        }

        public byte[] Leer(long pos, int cant) { byte[] b = new byte[cant]; Leer(pos, b, 0, cant); return b; }

        public void Dispose() { if (fs != null) fs.Dispose(); }
    }

    public static class Recupera
    {
        public static volatile int Progreso;     // 0 a 100, para la barra
        public static volatile bool Cancelar;

        static ushort U16(byte[] b, int p) { return BitConverter.ToUInt16(b, p); }
        static uint U32(byte[] b, int p) { return BitConverter.ToUInt32(b, p); }
        static long I64(byte[] b, int p) { return BitConverter.ToInt64(b, p); }

        static DateTime DeFiletime(long ft)
        {
            if (ft <= 0 || ft > 2650467743999999999L) return DateTime.MinValue;
            try { return DateTime.FromFileTimeUtc(ft).ToLocalTime(); } catch { return DateTime.MinValue; }
        }
        static DateTime DeDos(uint v)
        {
            try
            {
                int seg = (int)(v & 0x1F) * 2, min = (int)((v >> 5) & 0x3F), hora = (int)((v >> 11) & 0x1F);
                int dia = (int)((v >> 16) & 0x1F), mes = (int)((v >> 21) & 0xF), anio = (int)((v >> 25) & 0x7F) + 1980;
                if (dia < 1 || mes < 1 || mes > 12) return DateTime.MinValue;
                return new DateTime(anio, mes, dia, Math.Min(hora, 23), Math.Min(min, 59), Math.Min(seg, 59));
            }
            catch { return DateTime.MinValue; }
        }
        static DateTime Mayor(DateTime a, DateTime b) { return a > b ? a : b; }

        // ¿Qué sistema de archivos tiene la unidad?
        public static string Sistema(string unidad)
        {
            using (RecLector L = new RecLector(unidad)) { return SistemaDe(L.Leer(0, 512)); }
        }
        static string SistemaDe(byte[] b)
        {
            string oem = Encoding.ASCII.GetString(b, 3, 8);
            if (oem == "NTFS    ") return "NTFS";
            if (oem == "EXFAT   ") return "exFAT";
            if (Encoding.ASCII.GetString(b, 82, 5) == "FAT32") return "FAT32";
            return "";
        }

        // Busca los archivos borrados de una unidad (por ejemplo "C")
        public static List<RecArchivo> Buscar(string unidad, RecFiltro f)
        {
            Progreso = 0; Cancelar = false;
            if (f == null) f = new RecFiltro();
            List<RecArchivo> res;
            using (RecLector L = new RecLector(unidad))
            {
                byte[] boot = L.Leer(0, 512);
                string fs = SistemaDe(boot);
                if (fs == "NTFS") res = new RecNtfs(L, boot, unidad).Buscar(f);
                else if (fs == "FAT32") res = new RecFat(L, boot, unidad).Buscar(f);
                else if (fs == "exFAT") res = new RecExFat(L, boot, unidad).Buscar(f);
                else throw new NotSupportedException("Este disco usa un formato que no se puede revisar.");
                res.Sort(delegate (RecArchivo a, RecArchivo b) { return b.Fecha.CompareTo(a.Fecha); });
                if (res.Count > f.Maximo) res.RemoveRange(f.Maximo, res.Count - f.Maximo);
                // Mira los primeros bytes de cada uno: ¿sigue ahí el contenido?
                foreach (RecArchivo a in res) { if (Cancelar) break; RevisarCabecera(L, a); }
            }
            Progreso = 100;
            return res;
        }

        // Vuelve a encontrar un archivo por su clave (al recuperar no se depende de la búsqueda anterior)
        public static RecArchivo Volver(string unidad, string clave)
        {
            using (RecLector L = new RecLector(unidad))
            {
                byte[] boot = L.Leer(0, 512);
                string[] p = clave.Split(':');
                RecArchivo a;
                if (p[0] == "ntfs") a = new RecNtfs(L, boot, unidad).Uno(long.Parse(p[1]));
                else if (p[0] == "fat") a = new RecFat(L, boot, unidad).Uno(uint.Parse(p[1]), long.Parse(p[2]));
                else if (p[0] == "exfat") a = new RecExFat(L, boot, unidad).Uno(uint.Parse(p[1]), long.Parse(p[2]), p[3] == "1");
                else throw new ArgumentException("Clave desconocida: " + clave);
                if (a == null) throw new InvalidOperationException("El archivo ya no figura en el disco (se volvió a usar ese lugar).");
                return a;
            }
        }

        // Copia el archivo recuperado a 'destino' (un archivo en OTRO disco). Devuelve el estado: sano | distinto | vacio | ""
        public static string Copiar(RecArchivo a, string destino)
        {
            string raizOrigen = (a.Unidad + ":\\").ToUpperInvariant();
            string raizDestino = Path.GetPathRoot(Path.GetFullPath(destino)).ToUpperInvariant();
            if (raizOrigen == raizDestino) throw new InvalidOperationException("No se puede guardar en el mismo disco donde estaba: podría pisar justo lo que se quiere recuperar.");
            using (FileStream o = new FileStream(destino, FileMode.CreateNew, FileAccess.Write))
            {
                if (a.Residente != null) o.Write(a.Residente, 0, (int)Math.Min(a.Residente.Length, a.Tamano));
                else
                {
                    using (RecLector L = new RecLector(a.Unidad))
                    {
                        byte[] buf = new byte[1 << 20];
                        long falta = a.Tamano;
                        foreach (RecTramo t in a.Tramos)
                        {
                            long resto = Math.Min(t.Largo, falta);
                            long pos = t.Inicio;
                            while (resto > 0)
                            {
                                int n = (int)Math.Min(buf.Length, resto);
                                if (t.Vacio) Array.Clear(buf, 0, n); else L.Leer(pos, buf, 0, n);
                                o.Write(buf, 0, n);
                                pos += n; resto -= n; falta -= n;
                            }
                            if (falta <= 0) break;
                        }
                    }
                }
            }
            byte[] cab = new byte[4096];
            int leidos;
            using (FileStream i = File.OpenRead(destino)) { leidos = i.Read(cab, 0, cab.Length); }
            return Juzgar(cab, leidos, a.Extension);
        }

        static void RevisarCabecera(RecLector L, RecArchivo a)
        {
            // Si el lugar figura como usado, igual se mira: a veces el comienzo del original sigue ahí
            // (el lugar se marcó pero todavía no se escribió encima) y algo se puede rescatar
            bool intento = a.Recuperable <= 0 && a.Residente == null && a.Tramos.Count > 0 && a.Motivo.Contains("ocupó ese lugar");
            if (a.Recuperable <= 0 && !intento) return;
            byte[] cab;
            int n;
            if (a.Residente != null) { cab = a.Residente; n = (int)Math.Min(a.Residente.Length, Math.Min(4096, a.Tamano)); }
            else
            {
                RecTramo t = null;
                foreach (RecTramo x in a.Tramos) { t = x; break; }
                if (t == null || t.Vacio) return;
                n = (int)Math.Min(4096, Math.Min(a.Tamano, t.Largo));
                cab = new byte[n];
                try { L.Leer(t.Inicio, cab, 0, n); } catch { return; }
            }
            a.Estado = Juzgar(cab, n, a.Extension);
            if (intento)
            {
                if (a.Estado == "sano")
                {
                    a.Recuperable = 5;
                    a.Motivo = "El lugar figura como usado por otro archivo, pero el comienzo del original sigue ahí. Se puede intentar: en fotos y PDF a veces se rescata una parte.";
                }
                else a.Estado = "";
                return;
            }
            if (a.Estado == "vacio")
            {
                a.Recuperable = 0;
                a.Motivo = "El disco ya borró el contenido (pasa en los discos SSD): solo quedó el nombre.";
            }
            else if (a.Estado == "distinto")
            {
                a.Recuperable = Math.Min(a.Recuperable, 30);
                a.Motivo = "El comienzo del archivo no es el de un " + a.Extension.ToUpperInvariant() + ": otro archivo usó ese lugar. Probablemente no abra.";
            }
        }

        // Firma de cada tipo: cómo empiezan los archivos (ideas de Foremost, dominio público)
        static bool Empieza(byte[] b, int n, int off, params byte[] firma)
        {
            if (n < off + firma.Length) return false;
            for (int i = 0; i < firma.Length; i++) if (b[off + i] != firma[i]) return false;
            return true;
        }
        static bool EmpiezaTexto(byte[] b, int n, int off, string t) { return Empieza(b, n, off, Encoding.ASCII.GetBytes(t)); }

        public static string Juzgar(byte[] b, int n, string ext)
        {
            if (n <= 0) return "";
            bool ceros = true;
            for (int i = 0; i < n; i++) if (b[i] != 0) { ceros = false; break; }
            if (ceros) return "vacio";
            bool? ok = null;
            switch (ext)
            {
                case "jpg": case "jpeg": case "jfif": ok = Empieza(b, n, 0, 0xFF, 0xD8, 0xFF); break;
                case "png": ok = Empieza(b, n, 0, 0x89, 0x50, 0x4E, 0x47); break;
                case "gif": ok = EmpiezaTexto(b, n, 0, "GIF8"); break;
                case "bmp": ok = EmpiezaTexto(b, n, 0, "BM"); break;
                case "tif": case "tiff": ok = Empieza(b, n, 0, 0x49, 0x49, 0x2A, 0x00) || Empieza(b, n, 0, 0x4D, 0x4D, 0x00, 0x2A); break;
                case "webp": case "avi": case "wav": ok = EmpiezaTexto(b, n, 0, "RIFF"); break;
                case "psd": ok = EmpiezaTexto(b, n, 0, "8BPS"); break;
                case "pdf": ok = EmpiezaTexto(b, n, 0, "%PDF"); break;
                case "docx": case "xlsx": case "pptx": case "zip": case "odt": case "ods": case "odp": case "epub": case "jar": case "apk": case "skp": case "dwfx":
                    ok = Empieza(b, n, 0, 0x50, 0x4B, 0x03, 0x04); break;
                case "doc": case "xls": case "ppt": case "msg": case "pub": case "vsd": case "rvt": case "max":
                    ok = Empieza(b, n, 0, 0xD0, 0xCF, 0x11, 0xE0); break;
                case "dwg": ok = EmpiezaTexto(b, n, 0, "AC10"); break;
                case "rar": ok = EmpiezaTexto(b, n, 0, "Rar!"); break;
                case "7z": ok = Empieza(b, n, 0, 0x37, 0x7A, 0xBC, 0xAF, 0x27, 0x1C); break;
                case "mp4": case "m4a": case "m4v": case "mov": case "3gp": case "heic": case "heif": case "avif":
                    ok = EmpiezaTexto(b, n, 4, "ftyp") || EmpiezaTexto(b, n, 4, "moov") || EmpiezaTexto(b, n, 4, "mdat") || EmpiezaTexto(b, n, 4, "wide") || EmpiezaTexto(b, n, 4, "free"); break;
                case "mkv": case "webm": ok = Empieza(b, n, 0, 0x1A, 0x45, 0xDF, 0xA3); break;
                case "wmv": case "wma": case "asf": ok = Empieza(b, n, 0, 0x30, 0x26, 0xB2, 0x75); break;
                case "mp3": ok = EmpiezaTexto(b, n, 0, "ID3") || (n > 1 && b[0] == 0xFF && (b[1] & 0xE0) == 0xE0); break;
                case "flac": ok = EmpiezaTexto(b, n, 0, "fLaC"); break;
                case "ogg": ok = EmpiezaTexto(b, n, 0, "OggS"); break;
                case "exe": case "dll": ok = EmpiezaTexto(b, n, 0, "MZ"); break;
                case "cr2": case "nef": case "arw": case "dng": ok = Empieza(b, n, 0, 0x49, 0x49, 0x2A, 0x00) || Empieza(b, n, 0, 0x4D, 0x4D, 0x00, 0x2A); break;
            }
            if (ok == null) return "";
            return ok.Value ? "sano" : "distinto";
        }

        // ¿Pasa el filtro? (lo que se sabe antes de armar la carpeta)
        internal static bool PasaBasico(RecArchivo a, RecFiltro f)
        {
            if (a.Tamano < f.TamanoMin) return false;
            if (a.Nombre.Length == 0) return false;
            if (f.Extensiones != null && f.Extensiones.Length > 0 && Array.IndexOf(f.Extensiones, a.Extension) < 0) return false;
            if (f.Desde > DateTime.MinValue && Mayor(a.Fecha, a.FechaBorrado) < f.Desde) return false;
            return true;
        }

        static readonly string[] Sistema_ = { @"\windows\", @"\program files", @"\programdata\", @"\$recycle.bin\", @"\system volume information\", @"\$extend\", @"\recovery\", @"\msocache\", @"\appdata\", @"\$windows.~", @"\$winreagent\", @"\inetpub\" };
        internal static bool PasaCarpeta(RecArchivo a, RecFiltro f)
        {
            string c = (a.Carpeta + "\\").ToLowerInvariant();
            if (!f.IncluirSistema)
            {
                foreach (string s in Sistema_) if (c.Contains(s)) return false;
                if (a.Nombre.StartsWith("~") || a.Nombre.StartsWith("$") || a.Nombre.EndsWith(".tmp", StringComparison.OrdinalIgnoreCase)) return false;
            }
            if (f.Carpetas != null && f.Carpetas.Length > 0)
            {
                bool alguna = false;
                foreach (string p in f.Carpetas) if (c.StartsWith(p.TrimEnd('\\').ToLowerInvariant() + "\\")) { alguna = true; break; }
                if (!alguna) return false;
            }
            return true;
        }

        // Datos de la papelera ($I...): ruta original, fecha de borrado y tamaño
        internal static bool LeerIndicePapelera(byte[] d, out string ruta, out DateTime fecha)
        {
            ruta = ""; fecha = DateTime.MinValue;
            if (d == null || d.Length < 28) return false;
            long ver = I64(d, 0);
            fecha = DeFiletime(I64(d, 16));
            string s;
            if (ver == 2)
            {
                int largo = (int)U32(d, 24);
                if (largo <= 0 || 28 + largo * 2 > d.Length) return false;
                s = Encoding.Unicode.GetString(d, 28, largo * 2);
            }
            else if (ver == 1)
            {
                if (d.Length < 24 + 4) return false;
                s = Encoding.Unicode.GetString(d, 24, Math.Min(520, d.Length - 24));
            }
            else return false;
            int z = s.IndexOf('\0');
            ruta = z >= 0 ? s.Substring(0, z) : s;
            return ruta.Length > 2;
        }

        // Un archivo $I... de la papelera (sin vaciar): de dónde vino, cuándo se borró y cuánto pesa
        public static RecArchivo LeerIndice(string rutaI)
        {
            byte[] d = File.ReadAllBytes(rutaI);
            string ruta; DateTime fb;
            if (!LeerIndicePapelera(d, out ruta, out fb)) return null;
            RecArchivo a = new RecArchivo { Papelera = true, FechaBorrado = fb, Fecha = fb, Recuperable = 100 };
            a.Nombre = Path.GetFileName(ruta);
            a.Carpeta = Path.GetDirectoryName(ruta) ?? "";
            a.Tamano = d.Length >= 16 ? I64(d, 8) : 0;
            return a;
        }

        internal static DateTime FechaDos(uint v) { return DeDos(v); }
        internal static DateTime FechaFt(long v) { return DeFiletime(v); }
        internal static DateTime Max(DateTime a, DateTime b) { return Mayor(a, b); }
    }

    // ============================== NTFS ==============================
    internal class RecNtfs
    {
        RecLector L; string unidad;
        int bps; long cluster; int tamRec; long totalClusters;
        List<RecTramo> mft = new List<RecTramo>();
        long tamMft;
        byte[] bitmap;

        class Carpeta { public string Nombre; public long Padre; public ushort SecPadre; }

        public RecNtfs(RecLector l, byte[] boot, string u)
        {
            L = l; unidad = u;
            bps = BitConverter.ToUInt16(boot, 11);
            int spc = boot[13]; if (spc > 128) spc = 1 << (256 - spc);
            cluster = (long)bps * spc;
            long lcnMft = BitConverter.ToInt64(boot, 0x30);
            sbyte cpr = (sbyte)boot[0x40];
            tamRec = cpr > 0 ? (int)(cpr * cluster) : 1 << (-cpr);
            totalClusters = BitConverter.ToInt64(boot, 0x28) / spc;
            if (bps < 256 || cluster <= 0 || tamRec < 256 || tamRec > 65536) throw new InvalidDataException("El disco NTFS no se pudo leer (datos de arranque raros).");
            // Registro 0 = la propia tabla ($MFT): sus tramos dicen dónde está el resto
            byte[] r0 = L.Leer(lcnMft * cluster, tamRec);
            if (!Arreglar(r0)) throw new InvalidDataException("No se pudo leer la tabla de archivos del disco.");
            int pData = BuscarAtributo(r0, 0x80);
            if (pData < 0 || r0[pData + 8] == 0) throw new InvalidDataException("No se pudo leer la tabla de archivos del disco.");
            mft = Tramos(r0, pData);
            if (mft == null) throw new InvalidDataException("No se pudo leer la tabla de archivos del disco.");
            tamMft = BitConverter.ToInt64(r0, pData + 0x30);
            // En discos grandes la tabla puede estar partida en muchos pedazos y sus tramos no entran en el
            // registro 0: siguen en otros registros, anotados en una lista de atributos ($ATTRIBUTE_LIST)
            SumarTramosExtra(r0);
            long cubierto = 0;
            foreach (RecTramo t in mft) cubierto += t.Largo;
            if (cubierto < tamMft) tamMft = cubierto;   // nunca leer más allá de lo que se sabe dónde está (sin inventar)
            // Registro 6 = mapa de lugares ocupados ($Bitmap)
            byte[] r6 = LeerRegistro(6);
            int pB = r6 == null ? -1 : BuscarAtributo(r6, 0x80);
            if (pB >= 0 && r6[pB + 8] != 0)
            {
                long largo = BitConverter.ToInt64(r6, pB + 0x30);
                bitmap = new byte[largo];
                LeerDeTramos(Tramos(r6, pB), 0, bitmap, 0, (int)largo);
            }
        }

        void SumarTramosExtra(byte[] r0)
        {
            int pl = BuscarAtributo(r0, 0x20);
            if (pl < 0) return;
            byte[] lista;
            if (r0[pl + 8] == 0)
            {
                int c = pl + BitConverter.ToUInt16(r0, pl + 0x14);
                int vlen = (int)BitConverter.ToUInt32(r0, pl + 0x10);
                if (c + vlen > r0.Length) return;
                lista = new byte[vlen];
                Buffer.BlockCopy(r0, c, lista, 0, vlen);
            }
            else
            {
                List<RecTramo> tl = Tramos(r0, pl);
                long largo = BitConverter.ToInt64(r0, pl + 0x30);
                if (tl == null || largo <= 0 || largo > (16 << 20)) return;
                lista = new byte[largo];
                LeerDeTramos(tl, 0, lista, 0, (int)largo);
            }
            // Entradas del $DATA de la tabla que están en otros registros, en orden de VCN
            List<long[]> extra = new List<long[]>();
            for (int o = 0; o + 0x1A <= lista.Length; )
            {
                uint tipo = BitConverter.ToUInt32(lista, o);
                int largoE = BitConverter.ToUInt16(lista, o + 4);
                if (largoE < 0x1A || o + largoE > lista.Length) break;
                long vcn = BitConverter.ToInt64(lista, o + 8);
                long reg = BitConverter.ToInt64(lista, o + 0x10) & 0xFFFFFFFFFFFFL;
                if (tipo == 0x80 && lista[o + 6] == 0 && vcn > 0 && reg != 0) extra.Add(new long[] { vcn, reg });
                o += largoE;
            }
            extra.Sort(delegate (long[] a, long[] b) { return a[0].CompareTo(b[0]); });
            foreach (long[] e in extra)
            {
                byte[] r = new byte[tamRec];
                long cubierto = 0;
                foreach (RecTramo t in mft) cubierto += t.Largo;
                if ((e[1] + 1) * tamRec > cubierto) break;
                LeerDeTramos(mft, e[1] * tamRec, r, 0, tamRec);
                if (!Arreglar(r)) break;
                int pd = BuscarAtributo(r, 0x80);
                if (pd < 0 || r[pd + 8] == 0 || BitConverter.ToInt64(r, pd + 0x10) != e[0]) break;
                List<RecTramo> ts = Tramos(r, pd);
                if (ts == null) break;
                mft.AddRange(ts);
            }
        }

        // Corrige los últimos 2 bytes de cada sector ("fixup"); false si el registro está roto
        bool Arreglar(byte[] r)
        {
            if (r.Length < 48 || r[0] != 'F' || r[1] != 'I' || r[2] != 'L' || r[3] != 'E') return false;
            int uOff = BitConverter.ToUInt16(r, 4), uN = BitConverter.ToUInt16(r, 6);
            if (uOff + uN * 2 > r.Length || uN == 0) return false;
            int sector = r.Length / Math.Max(1, uN - 1);
            for (int i = 1; i < uN; i++)
            {
                int p = i * sector - 2;
                if (p + 2 > r.Length) break;
                if (r[p] != r[uOff] || r[p + 1] != r[uOff + 1]) return false;
                r[p] = r[uOff + i * 2]; r[p + 1] = r[uOff + i * 2 + 1];
            }
            return true;
        }

        int BuscarAtributo(byte[] r, uint tipo)
        {
            int p = BitConverter.ToUInt16(r, 0x14);
            while (p + 16 <= r.Length)
            {
                uint t = BitConverter.ToUInt32(r, p);
                if (t == 0xFFFFFFFF) break;
                int largo = (int)BitConverter.ToUInt32(r, p + 4);
                if (largo < 16 || p + largo > r.Length) break;
                if (t == tipo && r[p + 9] == 0) return p;   // solo el contenido principal (sin nombre)
                p += largo;
            }
            return -1;
        }

        List<RecTramo> Tramos(byte[] r, int p)
        {
            List<RecTramo> l = new List<RecTramo>();
            int largoAttr = (int)BitConverter.ToUInt32(r, p + 4);
            int o = p + BitConverter.ToUInt16(r, p + 0x20);
            int fin = p + largoAttr;
            long lcn = 0;
            while (o < fin && r[o] != 0)
            {
                int ls = r[o] & 0xF, os = r[o] >> 4;
                o++;
                if (ls == 0 || ls > 8 || os > 8 || o + ls + os > fin) return null;
                long cant = 0;
                for (int i = ls - 1; i >= 0; i--) cant = (cant << 8) | r[o + i];
                o += ls;
                if (os == 0) { l.Add(new RecTramo { Largo = cant * cluster, Vacio = true }); continue; }
                long d = (sbyte)r[o + os - 1];
                for (int i = os - 2; i >= 0; i--) d = (d << 8) | r[o + i];
                o += os;
                lcn += d;
                if (lcn < 0 || cant <= 0 || lcn + cant > totalClusters) return null;
                l.Add(new RecTramo { Inicio = lcn * cluster, Largo = cant * cluster });
            }
            return l;
        }

        void LeerDeTramos(List<RecTramo> ts, long pos, byte[] dest, int off, int cant)
        {
            long base_ = 0;
            foreach (RecTramo t in ts)
            {
                if (cant <= 0) break;
                if (pos < base_ + t.Largo)
                {
                    long dentro = pos - base_;
                    int n = (int)Math.Min(cant, t.Largo - dentro);
                    if (t.Vacio) Array.Clear(dest, off, n); else L.Leer(t.Inicio + dentro, dest, off, n);
                    pos += n; off += n; cant -= n;
                }
                base_ += t.Largo;
            }
            if (cant > 0) Array.Clear(dest, off, cant);   // lo que no está en ningún tramo: ceros, nunca datos viejos
        }

        byte[] LeerRegistro(long n)
        {
            if ((n + 1) * tamRec > tamMft) return null;
            byte[] r = new byte[tamRec];
            LeerDeTramos(mft, n * tamRec, r, 0, tamRec);
            return Arreglar(r) ? r : null;
        }

        bool Ocupado(long c) { return bitmap == null || c >= (long)bitmap.Length * 8 || (bitmap[c >> 3] & (1 << (int)(c & 7))) != 0; }

        // Arma el archivo borrado desde su registro (null si no es un archivo borrado utilizable)
        RecArchivo Armar(byte[] r, long n, out long padre, out ushort secPadre)
        {
            padre = -1; secPadre = 0;
            int flags = BitConverter.ToUInt16(r, 0x16);
            if ((flags & 1) != 0 || (flags & 2) != 0) return null;           // en uso, o es carpeta
            if ((BitConverter.ToInt64(r, 0x20) & 0xFFFFFFFFFFFFL) != 0) return null;  // registro de extensión
            RecArchivo a = new RecArchivo { Sistema = "NTFS", Unidad = unidad, Clave = "ntfs:" + n };
            int elegido = -1, ns = -1;
            DateTime f = DateTime.MinValue;
            bool lista = false;
            int p = BitConverter.ToUInt16(r, 0x14);
            while (p + 16 <= r.Length)
            {
                uint t = BitConverter.ToUInt32(r, p);
                if (t == 0xFFFFFFFF) break;
                int largo = (int)BitConverter.ToUInt32(r, p + 4);
                if (largo < 16 || p + largo > r.Length) break;
                if (t == 0x20) lista = true;
                if (r[p + 8] == 0)
                {
                    int c = p + BitConverter.ToUInt16(r, p + 0x14);
                    if (t == 0x10 && c + 32 <= r.Length)
                    {
                        for (int k = 0; k < 4; k++) f = Recupera.Max(f, Recupera.FechaFt(BitConverter.ToInt64(r, c + k * 8)));
                    }
                    else if (t == 0x30 && c + 0x42 <= r.Length)
                    {
                        int nl = r[c + 0x40], esp = r[c + 0x41];
                        if (c + 0x42 + nl * 2 <= r.Length && (elegido < 0 || (ns == 2 && esp != 2)))
                        {
                            elegido = c; ns = esp;
                        }
                    }
                }
                p += largo;
            }
            if (elegido < 0) return null;
            a.Nombre = Encoding.Unicode.GetString(r, elegido + 0x42, r[elegido + 0x40] * 2);
            padre = BitConverter.ToInt64(r, elegido) & 0xFFFFFFFFFFFFL;
            secPadre = BitConverter.ToUInt16(r, elegido + 6);
            a.Fecha = f;
            int pd = BuscarAtributo(r, 0x80);
            if (pd < 0) { a.Recuperable = 0; a.Motivo = lista ? "El archivo estaba muy partido por el disco y no se puede armar." : "No quedó el contenido."; return a; }
            int fl = BitConverter.ToUInt16(r, pd + 0x0C);
            if (r[pd + 8] == 0)
            {
                int c = pd + BitConverter.ToUInt16(r, pd + 0x14);
                int vlen = (int)BitConverter.ToUInt32(r, pd + 0x10);
                if (c + vlen > r.Length) return null;
                a.Residente = new byte[vlen];
                Buffer.BlockCopy(r, c, a.Residente, 0, vlen);
                a.Tamano = vlen;
                a.Recuperable = 100;
                return a;
            }
            a.Tamano = BitConverter.ToInt64(r, pd + 0x30);
            if ((fl & 0x4000) != 0) { a.Recuperable = 0; a.Motivo = "Estaba cifrado por Windows: no se puede recuperar."; return a; }
            if ((fl & 0x0001) != 0) { a.Recuperable = 0; a.Motivo = "Estaba comprimido por Windows: no se puede recuperar."; return a; }
            if (BitConverter.ToInt64(r, pd + 0x10) != 0) { a.Recuperable = 0; a.Motivo = "El archivo estaba muy partido por el disco y no se puede armar."; return a; }
            List<RecTramo> ts = Tramos(r, pd);
            if (ts == null) { a.Recuperable = 0; a.Motivo = "La información de dónde estaba quedó dañada."; return a; }
            a.Tramos = ts;
            long total = 0, necesarios = 0, reusados = 0;
            foreach (RecTramo t in ts)
            {
                total += t.Largo;
                if (t.Vacio) continue;
                long c0 = t.Inicio / cluster, cn = t.Largo / cluster;
                for (long c = c0; c < c0 + cn; c++) { necesarios++; if (Ocupado(c)) reusados++; }
            }
            if (a.Tamano > total)
            {
                a.Recuperable = 0; a.Motivo = "La información de dónde estaba quedó dañada."; return a;
            }
            a.Recuperable = necesarios == 0 ? 100 : (int)Math.Floor(100.0 * (necesarios - reusados) / necesarios);
            if (a.Recuperable < 100) a.Motivo = a.Recuperable == 0 ? "Otro archivo ya ocupó ese lugar del disco." : "Otro archivo ocupó parte de ese lugar: se recupera incompleto.";
            return a;
        }

        public RecArchivo Uno(long n)
        {
            byte[] r = LeerRegistro(n);
            if (r == null) return null;
            long padre; ushort sp;
            RecArchivo a = Armar(r, n, out padre, out sp);
            return a;
        }

        public List<RecArchivo> Buscar(RecFiltro f)
        {
            long total = tamMft / tamRec;
            ushort[] sec = new ushort[total];
            byte[] estado = new byte[total];            // 1 en uso, 2 carpeta
            Dictionary<long, Carpeta> carpetas = new Dictionary<long, Carpeta>();
            List<RecArchivo> cand = new List<RecArchivo>();
            List<long> padres = new List<long>();
            List<ushort> secs = new List<ushort>();
            Dictionary<string, string> indicesRuta = new Dictionary<string, string>(StringComparer.OrdinalIgnoreCase);
            Dictionary<string, DateTime> indicesFecha = new Dictionary<string, DateTime>(StringComparer.OrdinalIgnoreCase);

            int porBloque = Math.Max(1, (4 << 20) / tamRec);
            byte[] bloque = new byte[porBloque * tamRec];
            byte[] r = new byte[tamRec];
            for (long ini = 0; ini < total; ini += porBloque)
            {
                if (Recupera.Cancelar) break;
                int cant = (int)Math.Min(porBloque, total - ini);
                LeerDeTramos(mft, ini * tamRec, bloque, 0, cant * tamRec);
                for (int k = 0; k < cant; k++)
                {
                    long n = ini + k;
                    Buffer.BlockCopy(bloque, k * tamRec, r, 0, tamRec);
                    if (!Arreglar(r)) continue;
                    int flags = BitConverter.ToUInt16(r, 0x16);
                    sec[n] = BitConverter.ToUInt16(r, 0x10);
                    estado[n] = (byte)(((flags & 1) != 0 ? 1 : 0) | ((flags & 2) != 0 ? 2 : 0));
                    if ((flags & 2) != 0)
                    {
                        int pf = -1, nsx = -1;
                        int p = BitConverter.ToUInt16(r, 0x14);
                        while (p + 16 <= r.Length)
                        {
                            uint t = BitConverter.ToUInt32(r, p);
                            if (t == 0xFFFFFFFF) break;
                            int largo = (int)BitConverter.ToUInt32(r, p + 4);
                            if (largo < 16 || p + largo > r.Length) break;
                            if (t == 0x30 && r[p + 8] == 0)
                            {
                                int c = p + BitConverter.ToUInt16(r, p + 0x14);
                                if (c + 0x42 <= r.Length && (pf < 0 || (nsx == 2 && r[c + 0x41] != 2))) { pf = c; nsx = r[c + 0x41]; }
                            }
                            p += largo;
                        }
                        if (pf >= 0 && pf + 0x42 + r[pf + 0x40] * 2 <= r.Length)
                            carpetas[n] = new Carpeta { Nombre = Encoding.Unicode.GetString(r, pf + 0x42, r[pf + 0x40] * 2), Padre = BitConverter.ToInt64(r, pf) & 0xFFFFFFFFFFFFL, SecPadre = BitConverter.ToUInt16(r, pf + 6) };
                        continue;
                    }
                    if ((flags & 1) != 0 || n < 24) continue;
                    long padre; ushort sp;
                    RecArchivo a = Armar(r, n, out padre, out sp);
                    if (a == null) continue;
                    // Índices de la papelera ($I...): de ahí sale el nombre original de los $R...
                    if (a.Nombre.StartsWith("$I", StringComparison.OrdinalIgnoreCase) && a.Residente != null)
                    {
                        string ruta; DateTime fb;
                        if (Recupera.LeerIndicePapelera(a.Residente, out ruta, out fb)) { string key = padre + "|" + a.Nombre.Substring(2); indicesRuta[key] = ruta; indicesFecha[key] = fb; }
                        continue;
                    }
                    if (!a.Nombre.StartsWith("$R", StringComparison.OrdinalIgnoreCase) && !Recupera.PasaBasico(a, f)) continue;
                    cand.Add(a); padres.Add(padre); secs.Add(sp);
                }
                Recupera.Progreso = (int)(90 * (ini + cant) / Math.Max(1, total));
            }

            List<RecArchivo> res = new List<RecArchivo>();
            Dictionary<long, string> cache = new Dictionary<long, string>();
            for (int i = 0; i < cand.Count; i++)
            {
                RecArchivo a = cand[i];
                string orig = null; DateTime fb = DateTime.MinValue;
                a.Carpeta = Ruta(padres[i], secs[i], carpetas, sec, estado, cache, indicesRuta, indicesFecha, ref orig, ref fb);
                if (a.Nombre.StartsWith("$R", StringComparison.OrdinalIgnoreCase))
                {
                    string key = padres[i] + "|" + a.Nombre.Substring(2);
                    if (indicesRuta.ContainsKey(key)) { orig = indicesRuta[key]; fb = indicesFecha[key]; a.Nombre = Path.GetFileName(orig); a.Carpeta = Sinletra(Path.GetDirectoryName(orig)); }
                }
                if (orig != null) { a.Papelera = true; a.FechaBorrado = fb; a.Fecha = Recupera.Max(a.Fecha, fb); }
                if (a.Nombre.StartsWith("$R", StringComparison.OrdinalIgnoreCase) && !a.Papelera)
                {
                    // Vino de la papelera, pero ya no quedó el dato del nombre original
                    a.Papelera = true; a.Nombre = "Archivo de la papelera " + a.Nombre.Substring(2); a.Carpeta = "";
                }
                if (!Recupera.PasaBasico(a, f) || !Recupera.PasaCarpeta(a, f)) continue;
                res.Add(a);
            }
            return res;
        }

        static string Sinletra(string r)
        {
            if (r == null) return "";
            if (r.Length >= 2 && r[1] == ':') r = r.Substring(2);
            return r;
        }

        // Ruta de la carpeta: sube por los padres. Si pasa por una carpeta de la papelera ($R...), usa la ruta original.
        string Ruta(long padre, ushort secPadre, Dictionary<long, Carpeta> carpetas, ushort[] sec, byte[] estado, Dictionary<long, string> cache,
                    Dictionary<string, string> indRuta, Dictionary<string, DateTime> indFecha, ref string orig, ref DateTime fb)
        {
            List<string> partes = new List<string>();
            long n = padre; ushort sp = secPadre;
            for (int vuelta = 0; vuelta < 64; vuelta++)
            {
                if (n == 5) break;
                if (n < 0 || n >= sec.Length || !carpetas.ContainsKey(n) || (estado[n] & 2) == 0 || (sp != 0 && sec[n] != sp && sec[n] != sp + 1))
                    return "";   // la carpeta ya no existe ni quedó rastro
                Carpeta c = carpetas[n];
                if (c.Nombre.StartsWith("$R", StringComparison.OrdinalIgnoreCase))
                {
                    string key = c.Padre + "|" + c.Nombre.Substring(2);
                    if (indRuta.ContainsKey(key))
                    {
                        orig = indRuta[key]; fb = indFecha[key];
                        string resto = partes.Count > 0 ? "\\" + string.Join("\\", partes.ToArray()) : "";
                        return Sinletra(orig) + resto;
                    }
                }
                partes.Insert(0, c.Nombre);
                n = c.Padre; sp = c.SecPadre;
            }
            return "\\" + string.Join("\\", partes.ToArray());
        }
    }

    // ============================== FAT32 ==============================
    internal class RecFat
    {
        RecLector L; string unidad;
        long cluster, inicioDatos; uint raiz, maxCluster;
        uint[] fat;
        HashSet<uint> vistos = new HashSet<uint>();

        public RecFat(RecLector l, byte[] b, string u)
        {
            L = l; unidad = u;
            int bps = BitConverter.ToUInt16(b, 11), spc = b[13], reservados = BitConverter.ToUInt16(b, 14), nFats = b[16];
            uint tamFat = BitConverter.ToUInt32(b, 0x24);
            long sectores = BitConverter.ToUInt16(b, 19); if (sectores == 0) sectores = BitConverter.ToUInt32(b, 32);
            raiz = BitConverter.ToUInt32(b, 0x2C);
            cluster = (long)bps * spc;
            if (bps < 256 || spc == 0 || tamFat == 0) throw new InvalidDataException("El disco FAT32 no se pudo leer.");
            inicioDatos = ((long)reservados + (long)nFats * tamFat) * bps;
            maxCluster = (uint)((sectores * bps - inicioDatos) / cluster) + 1;
            byte[] fb = L.Leer((long)reservados * bps, (int)Math.Min((long)tamFat * bps, ((long)maxCluster + 1) * 4 + 4096));
            fat = new uint[fb.Length / 4];
            for (int i = 0; i < fat.Length; i++) fat[i] = BitConverter.ToUInt32(fb, i * 4) & 0x0FFFFFFF;
        }

        long Pos(uint c) { return inicioDatos + (long)(c - 2) * cluster; }
        bool Libre(uint c) { return c < fat.Length && fat[c] == 0; }
        bool Valido(uint c) { return c >= 2 && c <= maxCluster; }

        public RecArchivo Uno(uint c, long tam)
        {
            RecArchivo a = new RecArchivo { Sistema = "FAT32", Unidad = unidad, Tamano = tam };
            Contiguo(a, c);
            return a;
        }

        void Contiguo(RecArchivo a, uint c)
        {
            a.Clave = "fat:" + c + ":" + a.Tamano;
            if (!Valido(c)) { a.Recuperable = 0; a.Motivo = "No quedó dónde estaba."; return; }
            long n = (a.Tamano + cluster - 1) / cluster;
            if (c + n - 1 > maxCluster) n = maxCluster - c + 1;
            long libres = 0;
            for (uint k = c; k < c + n; k++) if (Libre(k)) libres++;
            a.Tramos.Add(new RecTramo { Inicio = Pos(c), Largo = n * cluster });
            a.Recuperable = n == 0 ? 0 : (int)Math.Floor(100.0 * libres / n);
            if (a.Recuperable < 100) a.Motivo = a.Recuperable == 0 ? "Otro archivo ya ocupó ese lugar del disco." : "Otro archivo ocupó parte de ese lugar: se recupera incompleto.";
            else if (n > 1) a.Motivo = "En pendrives y tarjetas se arma suponiendo que el archivo estaba todo junto (lo más común).";
        }

        byte[] LeerCarpeta(uint c, bool borrada)
        {
            List<byte> l = new List<byte>();
            int vueltas = 0;
            while (Valido(c) && vueltas++ < 4096)
            {
                if (!vistos.Add(c)) break;
                l.AddRange(L.Leer(Pos(c), (int)cluster));
                if (borrada) { if (vueltas >= 4) break; c++; if (!Libre(c)) break; continue; }
                uint sig = fat[c];
                if (sig >= 0x0FFFFFF8 || sig < 2) break;
                c = sig;
            }
            return l.ToArray();
        }

        uint ElegirInicio(uint bajo, RecArchivo a)
        {
            uint mejor = bajo; int puntos = -1;
            long n = Math.Max(1, (a.Tamano + cluster - 1) / cluster);
            for (uint k = 0; k <= (maxCluster >> 16); k++)
            {
                uint c = bajo + (k << 16);
                if (!Valido(c)) continue;
                long fin = Math.Min((long)c + n - 1, (long)maxCluster), libres = 0;
                for (long x = c; x <= fin; x++) if (Libre((uint)x)) libres++;
                int p = (int)(100 * libres / n);
                int cant = (int)Math.Min(4096, Math.Min(a.Tamano, cluster));
                byte[] cab = new byte[cant];
                try { L.Leer(Pos(c), cab, 0, cant); } catch { continue; }
                string j = Recupera.Juzgar(cab, cant, a.Extension);
                if (j == "sano") p += 200; else if (j == "distinto" || j == "vacio") p -= 50;
                if (p > puntos) { puntos = p; mejor = c; }
            }
            return mejor;
        }

        static byte Suma(byte[] n)
        {
            byte s = 0;
            for (int i = 0; i < 11; i++) s = (byte)(((s & 1) << 7) + (s >> 1) + n[i]);
            return s;
        }

        public List<RecArchivo> Buscar(RecFiltro f)
        {
            List<RecArchivo> res = new List<RecArchivo>();
            Recorrer(raiz, "", false, 0, f, res);
            return res;
        }

        void Recorrer(uint c, string ruta, bool borrada, int prof, RecFiltro f, List<RecArchivo> res)
        {
            if (prof > 24 || Recupera.Cancelar) return;
            byte[] d = LeerCarpeta(c, borrada);
            List<byte[]> largos = new List<byte[]>();
            for (int o = 0; o + 32 <= d.Length; o += 32)
            {
                byte b0 = d[o];
                if (b0 == 0) break;
                byte attr = d[o + 11];
                if (attr == 0x0F) { byte[] e = new byte[32]; Buffer.BlockCopy(d, o, e, 0, 32); largos.Add(e); continue; }
                bool del = b0 == 0xE5;
                if (b0 == '.' || (attr & 0x08) != 0) { largos.Clear(); continue; }
                byte[] corto = new byte[11];
                Buffer.BlockCopy(d, o, corto, 0, 11);
                string nombre = NombreLargo(largos, corto, del);
                largos.Clear();
                if (nombre == null)
                {
                    string b = Encoding.ASCII.GetString(corto, 0, 8).TrimEnd(), x = Encoding.ASCII.GetString(corto, 8, 3).TrimEnd();
                    if ((d[o + 12] & 0x08) != 0) b = b.ToLowerInvariant();   // Windows guarda "en minúscula" aparte
                    if ((d[o + 12] & 0x10) != 0) x = x.ToLowerInvariant();
                    if (del) b = "_" + b.Substring(Math.Min(1, b.Length));   // la primera letra se pierde al borrar
                    nombre = x.Length > 0 ? b + "." + x : b;
                }
                uint cl = ((uint)BitConverter.ToUInt16(d, o + 20) << 16) | BitConverter.ToUInt16(d, o + 26);
                long tam = BitConverter.ToUInt32(d, o + 28);
                string sub = ruta + "\\" + nombre;
                if ((attr & 0x10) != 0)
                {
                    if (!del && !borrada) Recorrer(cl, sub, false, prof + 1, f, res);
                    else if (Valido(cl) && Libre(cl)) Recorrer(cl, sub, true, prof + 1, f, res);
                    continue;
                }
                if (!del && !borrada) continue;
                if (tam == 0) continue;
                RecArchivo a = new RecArchivo { Sistema = "FAT32", Unidad = unidad, Nombre = nombre, Carpeta = ruta, Tamano = tam };
                a.Fecha = Recupera.Max(Recupera.FechaDos(((uint)BitConverter.ToUInt16(d, o + 24) << 16) | BitConverter.ToUInt16(d, o + 22)),
                                       Recupera.FechaDos(((uint)BitConverter.ToUInt16(d, o + 16) << 16) | BitConverter.ToUInt16(d, o + 14)));
                if (a.Carpeta.Length == 0) a.Carpeta = "\\";
                if (!Recupera.PasaBasico(a, f) || !Recupera.PasaCarpeta(a, f)) continue;
                // Windows, al borrar en FAT32, pone en cero la parte alta del número del primer lugar del archivo.
                // En pendrives grandes eso apunta a otro lado: se prueban las posibilidades y se elige la que
                // está libre y empieza como ese tipo de archivo.
                if (del && (cl >> 16) == 0 && maxCluster > 0xFFFF) cl = ElegirInicio(cl, a);
                Contiguo(a, cl);
                res.Add(a);
            }
        }

        // Nombre largo (las entradas extra que guardan el nombre completo). En los borrados se perdió
        // la primera letra del nombre corto: se averigua probando cuál da la misma suma de control.
        static string NombreLargo(List<byte[]> partes, byte[] corto, bool borrado)
        {
            if (partes.Count == 0) return null;
            byte suma = partes[partes.Count - 1][13];
            foreach (byte[] p in partes) if (p[13] != suma) return null;
            if (borrado)
            {
                bool ok = false;
                for (int ch = 0x20; ch < 0x7F && !ok; ch++) { corto[0] = (byte)ch; if (Suma(corto) == suma) ok = true; }
                if (!ok) return null;
            }
            else if (Suma(corto) != suma) return null;
            StringBuilder sb = new StringBuilder();
            for (int i = partes.Count - 1; i >= 0; i--)
            {
                byte[] p = partes[i];
                foreach (int off in new int[] { 1, 3, 5, 7, 9, 14, 16, 18, 20, 22, 24, 28, 30 })
                {
                    char c = (char)BitConverter.ToUInt16(p, off);
                    if (c == '\0' || c == '\uFFFF') { i = -1; break; }
                    sb.Append(c);
                }
                if (i < 0) break;
            }
            string s = sb.ToString();
            return s.Length > 0 ? s : null;
        }
    }

    // ============================== exFAT ==============================
    internal class RecExFat
    {
        RecLector L; string unidad;
        long cluster, inicioDatos; uint raiz, cantClusters;
        uint[] fat;
        byte[] bitmap;
        HashSet<uint> vistos = new HashSet<uint>();

        public RecExFat(RecLector l, byte[] b, string u)
        {
            L = l; unidad = u;
            int bps = 1 << b[0x6C], spc = 1 << b[0x6D];
            cluster = (long)bps * spc;
            long fatOff = BitConverter.ToUInt32(b, 0x50), fatLen = BitConverter.ToUInt32(b, 0x54);
            inicioDatos = (long)BitConverter.ToUInt32(b, 0x58) * bps;
            cantClusters = BitConverter.ToUInt32(b, 0x5C);
            raiz = BitConverter.ToUInt32(b, 0x60);
            byte[] fb = L.Leer(fatOff * bps, (int)Math.Min(fatLen * bps, ((long)cantClusters + 2) * 4 + 4096));
            fat = new uint[fb.Length / 4];
            for (int i = 0; i < fat.Length; i++) fat[i] = BitConverter.ToUInt32(fb, i * 4);
            // El mapa de lugares ocupados está anotado en la carpeta raíz (entrada 0x81)
            byte[] d = LeerCadena(raiz, 0, false);
            for (int o = 0; o + 32 <= d.Length; o += 32)
            {
                if (d[o] == 0) break;
                if (d[o] == 0x81)
                {
                    uint c = BitConverter.ToUInt32(d, o + 20);
                    long largo = BitConverter.ToInt64(d, o + 24);
                    vistos.Remove(c);
                    bitmap = LeerCadena(c, largo, false);
                    break;
                }
            }
            vistos.Clear();
        }

        long Pos(uint c) { return inicioDatos + (long)(c - 2) * cluster; }
        bool Valido(uint c) { return c >= 2 && c < cantClusters + 2; }
        bool Libre(uint c) { long i = c - 2; return bitmap != null && i >= 0 && (i >> 3) < bitmap.Length && (bitmap[i >> 3] & (1 << (int)(i & 7))) == 0; }

        byte[] LeerCadena(uint c, long largo, bool contiguo)
        {
            List<byte> l = new List<byte>();
            long falta = largo > 0 ? largo : long.MaxValue;
            int vueltas = 0;
            while (Valido(c) && falta > 0 && vueltas++ < 65536)
            {
                if (!vistos.Add(c)) break;
                l.AddRange(L.Leer(Pos(c), (int)cluster));
                falta -= cluster;
                if (contiguo) { c++; continue; }
                uint sig = c < fat.Length ? fat[c] : 0xFFFFFFFF;
                if (sig >= 0xFFFFFFF7 || sig < 2) break;
                c = sig;
            }
            byte[] r = l.ToArray();
            if (largo > 0 && r.Length > largo) Array.Resize(ref r, (int)largo);
            return r;
        }

        public RecArchivo Uno(uint c, long tam, bool contiguo)
        {
            RecArchivo a = new RecArchivo { Sistema = "exFAT", Unidad = unidad, Tamano = tam };
            Lugar(a, c, contiguo);
            return a;
        }

        void Lugar(RecArchivo a, uint c, bool contiguo)
        {
            a.Clave = "exfat:" + c + ":" + a.Tamano + ":" + (contiguo ? "1" : "0");
            if (!Valido(c)) { a.Recuperable = 0; a.Motivo = "No quedó dónde estaba."; return; }
            long n = (a.Tamano + cluster - 1) / cluster;
            List<uint> cs = new List<uint>();
            if (!contiguo)
            {
                // Si la cadena quedó anotada y coincide con el tamaño, se usa; si no, se supone todo junto
                uint x = c;
                for (long k = 0; k < n && Valido(x); k++) { cs.Add(x); uint s = x < fat.Length ? fat[x] : 0; if (k < n - 1 && (s < 2 || s >= 0xFFFFFFF7)) break; x = s; }
                if (cs.Count != n) cs.Clear();
            }
            if (cs.Count == 0) for (long k = 0; k < n && Valido((uint)(c + k)); k++) cs.Add((uint)(c + k));
            long libres = 0;
            foreach (uint x in cs)
            {
                if (Libre(x)) libres++;
                RecTramo u = a.Tramos.Count > 0 ? a.Tramos[a.Tramos.Count - 1] : null;
                if (u != null && u.Inicio + u.Largo == Pos(x)) u.Largo += cluster; else a.Tramos.Add(new RecTramo { Inicio = Pos(x), Largo = cluster });
            }
            a.Recuperable = n == 0 ? 0 : (int)Math.Floor(100.0 * libres / n);
            if (a.Recuperable < 100) a.Motivo = a.Recuperable == 0 ? "Otro archivo ya ocupó ese lugar del disco." : "Otro archivo ocupó parte de ese lugar: se recupera incompleto.";
        }

        public List<RecArchivo> Buscar(RecFiltro f)
        {
            List<RecArchivo> res = new List<RecArchivo>();
            Recorrer(raiz, 0, false, "", false, 0, f, res);
            return res;
        }

        void Recorrer(uint c, long largo, bool contiguo, string ruta, bool borrada, int prof, RecFiltro f, List<RecArchivo> res)
        {
            if (prof > 24 || Recupera.Cancelar) return;
            byte[] d = LeerCadena(c, largo, contiguo);
            for (int o = 0; o + 32 <= d.Length; o += 32)
            {
                byte t = d[o];
                if (t == 0) break;
                if ((t & 0x7F) != 0x05) continue;
                bool del = (t & 0x80) == 0;
                int sec = d[o + 1];
                if (sec < 2 || o + 32 * (sec + 1) > d.Length) continue;
                int s = o + 32;
                if ((d[s] & 0x7F) != 0x40) continue;
                if (!del && (d[s] & 0x80) == 0) continue;
                int attr = BitConverter.ToUInt16(d, o + 4);
                int flags = d[s + 1], nl = d[s + 3];
                uint primero = BitConverter.ToUInt32(d, s + 20);
                long tam = BitConverter.ToInt64(d, s + 24);
                StringBuilder sb = new StringBuilder();
                for (int k = 2; k <= sec && sb.Length < nl; k++)
                {
                    int e = o + 32 * k;
                    if ((d[e] & 0x7F) != 0x41) break;
                    for (int j = 0; j < 15 && sb.Length < nl; j++) sb.Append((char)BitConverter.ToUInt16(d, e + 2 + j * 2));
                }
                string nombre = sb.ToString();
                o += 32 * sec;
                if (nombre.Length == 0) continue;
                bool cont = (flags & 2) != 0;
                string sub = ruta + "\\" + nombre;
                if ((attr & 0x10) != 0)
                {
                    if (!del && !borrada) Recorrer(primero, tam, cont, sub, false, prof + 1, f, res);
                    else if (Valido(primero) && Libre(primero)) Recorrer(primero, tam, true, sub, true, prof + 1, f, res);
                    continue;
                }
                if (!del && !borrada) continue;
                if (tam <= 0) continue;
                RecArchivo a = new RecArchivo { Sistema = "exFAT", Unidad = unidad, Nombre = nombre, Carpeta = ruta.Length == 0 ? "\\" : ruta, Tamano = tam };
                a.Fecha = Recupera.Max(Recupera.FechaDos(BitConverter.ToUInt32(d, o - 32 * sec + 8)), Recupera.FechaDos(BitConverter.ToUInt32(d, o - 32 * sec + 12)));
                if (!Recupera.PasaBasico(a, f) || !Recupera.PasaCarpeta(a, f)) continue;
                Lugar(a, primero, cont);
                res.Add(a);
            }
        }
    }
}
