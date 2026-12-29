// Pruebas del panel con Node (sin abrir Electron): zones.ini, cola de órdenes, archivos que se empaquetan y traducciones.
// Uso:  node panel/panel.test.js
const assert = require('assert');
const fs = require('fs');
const os = require('os');
const path = require('path');
const ini = require('./ini');
const { queueCommand } = require('./commands');
const read = (f) => fs.readFileSync(path.join(__dirname, f), 'utf8');

// 1) zones.ini: se cambia lo pedido y lo demás queda igual
const text = '; nota\r\n[Watcher]\r\nEnabled=1\r\n\r\n[Snap]\r\nKey=Alt\r\n';
assert.strictEqual(ini.setIniValue(text, 'Watcher', 'Enabled', '0'), text.replace('Enabled=1', 'Enabled=0'));
assert.strictEqual(ini.setIniValue('[A]\nx=1\n\n[B]\ny=2\n', 'A', 'z', '3'), '[A]\nx=1\nz=3\n\n[B]\ny=2\n');
assert.strictEqual(ini.parseIni(ini.setIniValue('[A]\nx=1\n', 'C', 'z', '3')).C.z, '3');
assert.strictEqual(ini.removeIniKey('[A]\nx=1\ny=2\n', 'A', 'x'), '[A]\ny=2\n');
assert.strictEqual(ini.parseIni(ini.removeIniSection('[A]\nx=1\n[B]\ny=2\n', 'A')).A, undefined);
console.log('1) zones.ini: ok');

// 2) Dos órdenes seguidas no se pisan y salen en orden
const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'zonely-panel-'));
const sent = Array.from({ length: 200 }, (_, i) => `dimlevel ${i}`);
for (const line of sent) queueCommand(dir, line);
const files = fs.readdirSync(dir).sort();
assert.deepStrictEqual(files.map((f) => fs.readFileSync(path.join(dir, f), 'utf8').trim()), sent);
assert.ok(files.every((f) => /^cmd-\d{17}\.txt$/.test(f)));
fs.rmSync(dir, { recursive: true, force: true });
console.log('2) cola de órdenes: ok');

// 3) Todo lo que se carga está en la lista de archivos que se empaquetan (si falta uno, la app instalada no abre)
const packed = require('./package.json').build.files;
const used = [...read('index.html').matchAll(/<script src="([^"]+)"/g)].map((m) => m[1]);
for (const f of ['main.js', 'updater.js']) for (const m of read(f).matchAll(/require\('\.\/([^']+)'\)/g)) used.push(`${m[1]}.js`);
for (const f of new Set(used)) assert.ok(packed.includes(f), `${f} no está en build.files de package.json`);
console.log('3) archivos empaquetados: ok');

// 4) Cada opción de Ajustes tiene su clave en el panel, y cada traducción sus seis idiomas
const main = read('main.js');
for (const key of ['halves', 'restore', 'animate', 'menubar', 'autoupdate', 'snap', 'watcher', 'taskbar', 'cursorlock']) assert.ok(new RegExp(`\\b${key}: \\['`).test(main), key);
const { LOCALES } = require('./locales');
for (const [lang, table] of Object.entries(LOCALES)) for (const s of ['Respetar la barra de tareas', 'Bloquear el ratón en el juego', 'Animar al colocar']) assert.ok(lang === 'es' || table[s], `${lang}: ${s}`);
console.log('4) ajustes y traducciones: ok');
