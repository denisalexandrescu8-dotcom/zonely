// Lectura y escritura de zones.ini como texto (conserva comentarios y orden). Sin Electron: se prueba con Node.
const fs = require('fs');

// Escribe un archivo a través de un temporal: nunca se lee a medias. Windows no deja sustituirlo mientras otro programa lo tiene
// abierto (el motor lo lee a menudo, unos milisegundos), así que se insiste hasta medio segundo antes de dar error.
function writeFileSafe(file, text) {
  const tmp = file + '.tmp';
  fs.writeFileSync(tmp, text, 'utf8');
  for (let left = 25; ; left--) {
    try { return fs.renameSync(tmp, file); } catch (e) {
      if (!left || !['EPERM', 'EACCES', 'EBUSY'].includes(e.code)) throw e;
      Atomics.wait(new Int32Array(new SharedArrayBuffer(4)), 0, 0, 20);
    }
  }
}

function parseIni(text) {
  const out = {};
  let section = null;
  for (const raw of text.split(/\r?\n/)) {
    const line = raw.trim();
    if (!line || line.startsWith(';')) continue;
    const m = line.match(/^\[(.+)\]$/);
    if (m) { section = m[1]; out[section] = {}; continue; }
    const kv = line.match(/^([^=]+)=(.*)$/);
    if (kv && section) out[section][kv[1].trim()] = kv[2].trim();
  }
  return out;
}

function setIniValue(text, section, key, value) {
  const eol = text.includes('\r\n') ? '\r\n' : '\n';
  const lines = text.split(/\r?\n/);
  let secStart = -1, secEnd = lines.length, done = false;
  for (let i = 0; i < lines.length; i++) {
    const t = lines[i].trim();
    const m = t.match(/^\[(.+)\]$/);
    if (m) {
      if (secStart >= 0) { secEnd = i; break; }
      if (m[1] === section) secStart = i;
      continue;
    }
    if (secStart >= 0 && !t.startsWith(';') && t.includes('=') && t.split('=')[0].trim() === key) {
      lines[i] = `${key}=${value}`;
      done = true;
    }
  }
  if (!done) {
    if (secStart < 0) { lines.push('', `[${section}]`, `${key}=${value}`); }
    else {
      let at = secEnd;
      while (at > secStart + 1 && lines[at - 1].trim() === '') at--;   // tras la última línea con contenido
      lines.splice(at, 0, `${key}=${value}`);
    }
  }
  return lines.join(eol);
}

function removeIniKey(text, section, key) {
  const eol = text.includes('\r\n') ? '\r\n' : '\n';
  const lines = text.split(/\r?\n/);
  let inSec = false;
  return lines.filter((raw) => {
    const t = raw.trim();
    const m = t.match(/^\[(.+)\]$/);
    if (m) { inSec = m[1] === section; return true; }
    return !(inSec && !t.startsWith(';') && t.includes('=') && t.split('=')[0].trim() === key);
  }).join(eol);
}

function removeIniSection(text, section) {
  const eol = text.includes('\r\n') ? '\r\n' : '\n';
  const out = [];
  let skip = false;
  for (const raw of text.split(/\r?\n/)) {
    const m = raw.trim().match(/^\[(.+)\]$/);
    if (m) skip = m[1] === section;
    if (!skip) out.push(raw);
  }
  return out.join(eol);
}

// Cambia el nombre de una sección en su sitio: sus claves, sus comentarios y el orden no se tocan.
function renameIniSection(text, from, to) {
  return text.replace(/^([ \t]*)\[(.+)\]([ \t]*)(?=\r?$)/gm, (line, before, name, after) => (name === from ? `${before}[${to}]${after}` : line));
}

function appendSection(text, section, lines) {
  const eol = text.includes('\r\n') ? '\r\n' : '\n';
  return text.replace(/\s*$/, '') + eol + eol + `[${section}]` + eol + lines.join(eol) + eol;
}

module.exports = { writeFileSafe, parseIni, setIniValue, removeIniKey, removeIniSection, renameIniSection, appendSection };
