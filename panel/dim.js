// Capa oscura: elegir zonas y opacidad.
let dimSaveTimer = null;
let dimKey = '';

function paintDim() {
  const zones = config.profiles.find((p) => p.id === state.profile)?.zones ?? {};
  const ids = zones.B ? ZONE_IDS.filter((id) => zones[id]) : [];              // sin zonas no hay nada que atenuar
  const on = (state.dim || '').split('+').filter((id) => ids.includes(id));   // el atajo puede atenuar varias: «A+C»
  const key = JSON.stringify([ids, on, state.engineUp]);
  if (key !== dimKey) {
    dimKey = key;
    const button = (label, name, pressed, value) => {
      const b = document.createElement('button');
      b.textContent = label;
      b.setAttribute('aria-label', name);
      b.classList.toggle('on', pressed);
      b.setAttribute('aria-pressed', String(pressed));
      b.disabled = !state.engineUp || !ids.length;
      b.onclick = () => window.zones.send({ type: 'dim', value }).then(() => setTimeout(refresh, 300));
      return b;
    };
    for (const box of ['dim-seg', 'quick-dim'])                               // en Ajustes y, con solo la letra, en Zonas
      $(box).replaceChildren(button(t('Apagada'), t('Apagada'), !on.length, 'off'), ...ids.map((id) => {
        const next = ids.filter((x) => (x === id) !== on.includes(x));        // cada zona se enciende o se apaga por separado
        const name = t('Zona {zone}', { zone: id });
        return button(box === 'quick-dim' ? id : name, name, on.includes(id), next.join('+') || 'off');
      }));
  }
  const slider = $('dim-level');
  slider.disabled = !state.engineUp;
  if (document.activeElement !== slider && state.dimLevel !== undefined) {
    slider.value = state.dimLevel;
    $('dim-val').textContent = `${state.dimLevel}%`;
  }
}

$('dim-level').addEventListener('input', (e) => {
  const v = Number(e.target.value);
  $('dim-val').textContent = `${v}%`;
  window.zones.send({ type: 'dimlevel', value: String(v) });       // en vivo
  clearTimeout(dimSaveTimer);
  dimSaveTimer = setTimeout(() => window.zones.setDim(v), 400);     // y se guarda en zones.ini al soltar
});

const prevPaint = window.onPanelPaint;
window.onPanelPaint = () => { prevPaint?.(); paintDim(); };
