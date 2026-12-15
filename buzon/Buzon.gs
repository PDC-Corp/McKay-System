/*
  McKay System - Buzón de reportes
  --------------------------------
  Recibe los reportes de problemas (desde la app y desde la página de soporte)
  y los manda por correo a la cuenta de Google que lo publica (la de soporte).

  Qué deja pasar, para que no llegue nada peligroso:
  - Hasta 3 adjuntos, de hasta 4 MB cada uno y 8 MB en total.
  - Solo imágenes PNG o JPG y archivos de texto (.txt y .log).
  - Revisa el contenido, no solo el nombre: una imagen tiene que empezar como
    imagen de verdad, y un texto no puede tener bytes de programa.
  - Como mucho 20 reportes por hora y 60 por día (así nadie puede llenar el correo).

  Cómo activarlo: ver COMO-ACTIVARLO.md en esta misma carpeta.
*/

const MAX_ADJUNTOS = 3;
const MAX_BYTES = 4 * 1024 * 1024;
const MAX_TOTAL = 8 * 1024 * 1024;
const MAX_POR_HORA = 20;
const MAX_POR_DIA = 60;
const TIPOS = { png: 'image/png', jpg: 'image/jpeg', jpeg: 'image/jpeg', txt: 'text/plain', log: 'text/plain' };
// A dónde llegan los reportes (el mismo correo que figura en la página de soporte)
const DESTINO = 'mckaysystem.soporte@gmail.com';

function doPost(e) {
  try {
    const d = JSON.parse((e && e.postData && e.postData.contents) || '{}');
    if (d.sitio_web) return respuesta({ ok: true });            // campo trampa: solo lo llenan los robots
    const descripcion = texto(d.descripcion, 5000);
    if (!descripcion) return respuesta({ ok: false, error: 'vacio' });
    if (!hayLugar()) return respuesta({ ok: false, error: 'muchos' });

    const correo = texto(d.correo, 200);
    const correoValido = /^[^\s@<>,;]+@[^\s@<>,;]+\.[^\s@<>,;]+$/.test(correo);

    const adjuntos = [];
    const rechazados = [];
    let total = 0;
    (Array.isArray(d.adjuntos) ? d.adjuntos : []).slice(0, MAX_ADJUNTOS).forEach(function (a) {
      const nombre = texto(a && a.nombre, 80).replace(/[^\w.\- ]/g, '_') || 'archivo';
      const ext = (nombre.split('.').pop() || '').toLowerCase();
      let bytes = [];
      try { bytes = Utilities.base64Decode(String((a && a.datos) || '')); } catch (x) { bytes = []; }
      if (!TIPOS[ext] || !bytes.length || bytes.length > MAX_BYTES || total + bytes.length > MAX_TOTAL || !contenidoValido(ext, bytes)) {
        rechazados.push(nombre);
        return;
      }
      total += bytes.length;
      adjuntos.push(Utilities.newBlob(bytes, TIPOS[ext], nombre));
    });
    const reporte = texto(d.reporte, 200000);
    if (reporte) adjuntos.push(Utilities.newBlob(reporte, 'text/plain', 'reporte-completo.txt'));

    const origen = d.origen === 'web' ? 'página de soporte' : 'app';
    const asunto = ('Reporte McKay System ' + texto(d.version, 20) + (d.seccion ? ' - ' + texto(d.seccion, 60) : '') + ' (' + origen + ')').replace(/\s+/g, ' ').trim();
    let cuerpo = 'Qué pasó:\n' + descripcion + '\n\n';
    cuerpo += correoValido ? 'Correo para responder: ' + correo + ' (tocá Responder)\n' : 'No dejó correo para responder.\n';
    const equipo = texto(d.equipo, 3000);
    if (equipo) cuerpo += '\nEquipo:\n' + equipo + '\n';
    if (rechazados.length) cuerpo += '\nAdjuntos rechazados por seguridad: ' + rechazados.join(', ') + '\n';
    if (reporte) cuerpo += '\nEl reporte completo va adjunto (reporte-completo.txt).\n';

    const opciones = { name: 'McKay System', attachments: adjuntos };
    if (correoValido) opciones.replyTo = correo;
    MailApp.sendEmail(DESTINO, asunto.slice(0, 200), cuerpo, opciones);
    return respuesta({ ok: true, rechazados: rechazados.length });
  } catch (err) {
    console.error(err);
    // El detalle queda anotado en la app que mandó el reporte, para saber qué pasó
    return respuesta({ ok: false, error: 'interno', detalle: String((err && err.message) || err).slice(0, 300) });
  }
}

// PRUEBA: elegí esta función arriba y tocá "Ejecutar". Te manda un reporte de prueba a vos mismo
// y, si falta algún permiso, Google lo pide en ese momento. Abajo se ve el resultado.
function probarCorreo() {
  const r = doPost({ postData: { contents: JSON.stringify({ descripcion: 'Reporte de prueba desde el editor de Apps Script.', version: 'prueba', reporte: 'Si te llegó este correo, el buzón anda.' }) } });
  console.log(r.getContent());
}

// Para probar en el navegador que el buzón está publicado
function doGet() {
  return respuesta({ ok: true, servicio: 'Buzón de reportes de McKay System' });
}

// Una imagen tiene que empezar como imagen; un texto no puede tener bytes 0 ni ser un programa (MZ)
function contenidoValido(ext, b) {
  const u = function (i) { return (b[i] + 256) % 256; };
  if (ext === 'png') return b.length > 8 && u(0) === 0x89 && u(1) === 0x50 && u(2) === 0x4E && u(3) === 0x47;
  if (ext === 'jpg' || ext === 'jpeg') return b.length > 3 && u(0) === 0xFF && u(1) === 0xD8 && u(2) === 0xFF;
  if (u(0) === 0x4D && u(1) === 0x5A) return false;
  const hasta = Math.min(b.length, 65536);
  for (let i = 0; i < hasta; i++) if (b[i] === 0 && !(i < 2 && (u(0) === 0xFF || u(0) === 0xFE))) return false;
  return true;
}

// Límite de reportes por hora y por día
function hayLugar() {
  const cerrojo = LockService.getScriptLock();
  cerrojo.waitLock(10000);
  try {
    // Se guarda en las propiedades del script (la caché de Google dura como mucho 6 horas)
    const props = PropertiesService.getScriptProperties();
    const ahora = Date.now();
    const kHora = 'h' + Math.floor(ahora / 3600000);
    const kDia = 'd' + Math.floor(ahora / 86400000);
    const nHora = Number(props.getProperty(kHora) || 0);
    const nDia = Number(props.getProperty(kDia) || 0);
    if (nHora >= MAX_POR_HORA || nDia >= MAX_POR_DIA) return false;
    const todo = props.getProperties();
    Object.keys(todo).forEach(function (k) { if (k !== kHora && k !== kDia) props.deleteProperty(k); });
    props.setProperty(kHora, String(nHora + 1));
    props.setProperty(kDia, String(nDia + 1));
    return true;
  } finally {
    cerrojo.releaseLock();
  }
}

function texto(v, max) {
  return String(v == null ? '' : v).trim().slice(0, max);
}

function respuesta(o) {
  return ContentService.createTextOutput(JSON.stringify(o)).setMimeType(ContentService.MimeType.JSON);
}
