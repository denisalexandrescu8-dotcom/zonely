// Cola de órdenes para el motor: cada orden va en su propio archivo (ipc/cmd-<orden de llegada>.txt), así dos órdenes seguidas
// no se pisan. El motor las lee por orden de nombre y borra cada una. Sin Electron: se prueba con Node.
const fs = require('fs');
const path = require('path');

let last = 0;
function queueCommand(dir, line) {
  fs.mkdirSync(dir, { recursive: true });
  last = Math.max(Date.now() * 1000, last + 1);                 // siempre creciente, aunque lleguen varias en el mismo milisegundo
  const name = `cmd-${String(last).padStart(17, '0')}`;
  const tmp = path.join(dir, `${name}.tmp`);
  fs.writeFileSync(tmp, line + '\n');
  fs.renameSync(tmp, path.join(dir, `${name}.txt`));            // el motor nunca la lee a medias
}

module.exports = { queueCommand };
