/* ==========================================================================
 * app.js - Controlador principal de PilotesGen Web
 * Gestiona estado, presets .pgd (server + import/export), pan/zoom SVG,
 * editor de 5 pestañas, tramos transversales, validacion en vivo y DXF.
 * ========================================================================== */
(function () {
  'use strict';

  const C = window.PGCore;
  const R = window.PGRenderer;
  const D = window.PGDxf;

  const state = {
    settings: C.defaultSettings(),
    piles: [C.defaultPile('P1')],
    selectedIndex: 0,
    viewMode: 'single', // 'single' | 'sheet'
    theme: 'dark',      // 'dark' | 'light'
    showGrid: true,
    activePreset: 'ejemplo_18201.pgd',
    serverOnline: false,
    zoom: 1,
    panX: 0,
    panY: 0,
    dragging: false,
    dragStartX: 0,
    dragStartY: 0,
    dragMoved: false,
    textDrag: null,
    suppressSheetClick: false
  };

  const $ = (sel) => document.querySelector(sel);
  const $$ = (sel) => Array.from(document.querySelectorAll(sel));

  let toastTimer = null;
  function toast(msg) {
    const el = $('#toast');
    el.textContent = msg;
    el.classList.add('show');
    clearTimeout(toastTimer);
    toastTimer = setTimeout(() => el.classList.remove('show'), 2800);
  }

  function currentPile() {
    if (!state.piles.length) return null;
    state.selectedIndex = Math.max(0, Math.min(state.piles.length - 1, state.selectedIndex));
    return state.piles[state.selectedIndex];
  }

  function downloadText(filename, text, mime) {
    const blob = new Blob([text], { type: mime || 'text/plain;charset=utf-8' });
    const url = URL.createObjectURL(blob);
    const a = document.createElement('a');
    a.href = url;
    a.download = filename;
    document.body.appendChild(a);
    a.click();
    a.remove();
    URL.revokeObjectURL(url);
  }

  function escHtml(s) {
    return String(s === null || s === undefined ? '' : s)
      .replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/>/g, '&gt;').replace(/"/g, '&quot;');
  }

  /* --- Render lista izquierda --- */
  function renderPileList() {
    const listEl = $('#pile-list');
    const q = ($('#search-piles').value || '').trim().toLowerCase();
    let totalQty = 0;
    const html = [];

    state.piles.forEach((p, idx) => {
      totalQty += Math.max(0, C.toInt(p.qty, 0));
      const matches = !q ||
        String(p.id || '').toLowerCase().includes(q) ||
        String(p.description || '').toLowerCase().includes(q);
      if (!matches) return;

      const v = C.validatePile(p);
      const badgeCls = !v.ok ? 'badge-err' : (v.warnings.length ? 'badge-warn' : 'badge-ok');
      const badgeTxt = !v.ok ? `${v.errors.length} err` : (v.warnings.length ? `${v.warnings.length} adv` : `×${p.qty || 1}`);
      const sel = idx === state.selectedIndex ? 'selected' : '';
      const hex = C.aciToHex(p.hatch_color);
      html.push(`<div class="pile-item ${sel}" data-idx="${idx}">
        <span class="pile-swatch" style="background:${hex}"></span>
        <div class="pile-info">
          <div class="pile-top">
            <span class="pile-id">${escHtml(p.id)}</span>
            <span class="badge ${badgeCls}">${escHtml(badgeTxt)}</span>
          </div>
          <div class="pile-meta">Ø${escHtml(p.diameter_cm)} · L=${escHtml(p.length_cm)}cm · ${escHtml(p.long_qty)}Ø${escHtml(p.long_diam_mm)}</div>
        </div>
      </div>`);
    });

    listEl.innerHTML = html.join('') || '<div style="padding:12px;color:var(--text-muted);font-size:12px">Sin coincidencias</div>';
    $('#pile-count-badge').textContent = String(state.piles.length);
    $('#summary-types').textContent = `${state.piles.length} tipología${state.piles.length === 1 ? '' : 's'}`;
    $('#summary-total').textContent = `${totalQty} pilotes`;

    listEl.querySelectorAll('.pile-item').forEach((el) => {
      el.addEventListener('click', () => {
        state.selectedIndex = Number(el.dataset.idx);
        syncAll();
        if (state.viewMode === 'single') fitView();
      });
    });
  }

  /* --- Render editor de 5 pestañas --- */
  function syncEditor() {
    const p = currentPile();
    if (!p) return;

    $('#editor-title').textContent = `Pilote ${p.id}`;
    $('#editor-swatch').style.background = C.aciToHex(p.hatch_color);

    const v = C.validatePile(p);
    const badge = $('#editor-val-badge');
    if (!v.ok) {
      badge.className = 'badge badge-err';
      badge.textContent = `${v.errors.length} ERROR${v.errors.length > 1 ? 'ES' : ''}`;
    } else if (v.warnings.length) {
      badge.className = 'badge badge-warn';
      badge.textContent = `${v.warnings.length} ADV.`;
    } else {
      badge.className = 'badge badge-ok';
      badge.textContent = 'OK';
    }

    $$('[data-key]').forEach((el) => {
      const k = el.dataset.key;
      if (document.activeElement === el && el.type !== 'checkbox' && el.tagName !== 'SELECT') return;
      if (el.type === 'checkbox') {
        el.checked = String(p[k]) === '1';
      } else {
        el.value = p[k] !== undefined && p[k] !== null ? p[k] : '';
      }
    });

    // ACI swatches
    const grid = $('#aci-grid');
    if (!grid.children.length) {
      grid.innerHTML = C.ACI_COLORS.map((c) =>
        `<div class="aci-chip" data-aci="${c.aci}" title="ACI ${c.aci} - ${c.name}" style="background:${c.hex}"></div>`
      ).join('');
      grid.querySelectorAll('.aci-chip').forEach((chip) => {
        chip.addEventListener('click', () => {
          const pile = currentPile();
          if (!pile) return;
          pile.hatch_color = chip.dataset.aci;
          syncAll();
        });
      });
    }
    const curAci = String(C.toInt(p.hatch_color, 4));
    grid.querySelectorAll('.aci-chip').forEach((chip) => {
      chip.classList.toggle('selected', chip.dataset.aci === curAci);
    });

    renderZonesEditor(p);
    renderValidationBar(p, v);
  }

  function renderZonesEditor(p) {
    const zones = C.parseZones(p.zones_str);
    const box = $('#zones-editor');
    box.innerHTML = zones.map((z, idx) => `
      <div class="zone-card" data-zidx="${idx}">
        <div class="zone-card-head">
          <span>Tramo ${idx + 1}</span>
          <div style="display:flex;gap:4px">
            <button class="btn btn-sm z-up" ${idx === 0 ? 'disabled' : ''} title="Subir">↑</button>
            <button class="btn btn-sm z-down" ${idx === zones.length - 1 ? 'disabled' : ''} title="Bajar">↓</button>
            <button class="btn btn-sm btn-danger z-del" title="Eliminar tramo">✕</button>
          </div>
        </div>
        <div class="form-grid">
          <div class="field">
            <label>Tipo</label>
            <select class="z-field" data-zprop="type">
              <option value="ESPIRAL" ${z.type === 'ESPIRAL' ? 'selected' : ''}>ESPIRAL</option>
              <option value="ESTRIBOS" ${z.type !== 'ESPIRAL' ? 'selected' : ''}>ESTRIBOS</option>
            </select>
          </div>
          <div class="field">
            <label>Ø (mm)</label>
            <input class="z-field" data-zprop="diam" type="number" min="4" step="1" value="${escHtml(z.diam)}">
          </div>
          <div class="field">
            <label>Paso (cm)</label>
            <input class="z-field" data-zprop="pitch" type="number" min="1" step="1" value="${escHtml(z.pitch)}">
          </div>
          <div class="field">
            <label>Longitud (cm)</label>
            <input class="z-field" data-zprop="length" type="number" min="1" step="5" value="${escHtml(z.length)}">
          </div>
          <div class="field">
            <label>Marca</label>
            <input class="z-field" data-zprop="mark" type="number" min="1" step="1" value="${escHtml(z.mark)}">
          </div>
          <div class="field">
            <label>Etiqueta</label>
            <input class="z-field" data-zprop="label" type="text" value="${escHtml(z.label)}">
          </div>
        </div>
      </div>
    `).join('');

    const saveZones = () => {
      p.zones_str = C.serializeZones(zones);
      renderPileList();
      renderCanvas();
      const v = C.validatePile(p);
      renderZoneProgress(p, zones, v);
      renderValidationBar(p, v);
    };

    box.querySelectorAll('.zone-card').forEach((card) => {
      const idx = Number(card.dataset.zidx);
      card.querySelectorAll('.z-field').forEach((inp) => {
        inp.addEventListener('input', () => {
          const prop = inp.dataset.zprop;
          zones[idx][prop] = (prop === 'type' || prop === 'label') ? inp.value : C.toReal(inp.value, 0);
          saveZones();
        });
      });
      card.querySelector('.z-del').addEventListener('click', () => {
        zones.splice(idx, 1);
        p.zones_str = C.serializeZones(zones);
        syncAll();
      });
      card.querySelector('.z-up').addEventListener('click', () => {
        if (idx === 0) return;
        const tmp = zones[idx - 1]; zones[idx - 1] = zones[idx]; zones[idx] = tmp;
        p.zones_str = C.serializeZones(zones);
        syncAll();
      });
      card.querySelector('.z-down').addEventListener('click', () => {
        if (idx >= zones.length - 1) return;
        const tmp = zones[idx + 1]; zones[idx + 1] = zones[idx]; zones[idx] = tmp;
        p.zones_str = C.serializeZones(zones);
        syncAll();
      });
    });

    renderZoneProgress(p, zones, C.validatePile(p));
  }

  function renderZoneProgress(p, zones, v) {
    const L = Math.max(1, C.toReal(p.length_cm, 1000));
    const bs = Math.max(0, C.toReal(p.bot_setback_cm, 0));
    const sum = v.zLenSum || 0;
    const total = sum + bs;
    const pct = Math.min(100, Math.round((total / L) * 100));
    let cls = '';
    if (total > L + 0.5) cls = 'err';
    else if (total < L - 1.0) cls = 'warn';
    $('#zone-progress').innerHTML = `
      <div style="display:flex;justify-content:space-between">
        <span>Cobertura: ${C.fmtNum(sum, 0)} + ${C.fmtNum(bs, 0)} retiro</span>
        <strong>${C.fmtNum(total, 0)} / ${C.fmtNum(L, 0)} cm (${pct}%)</strong>
      </div>
      <div class="progress-track"><div class="progress-fill ${cls}" style="width:${pct}%"></div></div>
    `;
  }

  function renderValidationBar(p, v) {
    const bar = $('#validation-bar');
    const layoutErr = C.validateLayout(state.settings);
    const errs = v.errors.slice();
    if (layoutErr) errs.push('Lámina: ' + layoutErr);

    if (!errs.length && !v.warnings.length) {
      bar.innerHTML = `<div class="val-head"><span class="val-ok">✓ ${escHtml(p.id)}: Geometría coherente (0 errores, 0 advertencias)</span><span class="val-note">Solo validación geométrica (no realiza cálculo estructural)</span></div>`;
      return;
    }
    const items = [];
    errs.forEach((e) => items.push(`<li class="val-err">${escHtml(e)}</li>`));
    v.warnings.forEach((w) => items.push(`<li class="val-warn">${escHtml(w)}</li>`));
    bar.innerHTML = `
      <div class="val-head">
        <span class="${errs.length ? 'val-err' : 'val-warn'}">${errs.length ? '✕' : '⚠'} ${escHtml(p.id)}: ${errs.length} error(es), ${v.warnings.length} advertencia(s)</span>
        <span class="val-note">Solo validación geométrica (no realiza cálculo estructural)</span>
      </div>
      <ul class="val-list">${items.join('')}</ul>
    `;
  }

  /* --- Render canvas SVG --- */
  function renderCanvas() {
    const stage = $('#canvas-stage');
    const p = currentPile();
    if (state.viewMode === 'sheet') {
      stage.innerHTML = R.renderSheet(state.piles, state.settings, {
        theme: state.theme,
        selectedId: p ? p.id : ''
      });
      stage.querySelectorAll('.pg-sheet-pile').forEach((g) => {
        g.addEventListener('click', (ev) => {
          if (state.dragMoved || state.suppressSheetClick) {
            state.suppressSheetClick = false;
            return;
          }
          ev.stopPropagation();
          const pid = g.getAttribute('data-pile-id');
          const idx = state.piles.findIndex((x) => String(x.id).toUpperCase() === String(pid).toUpperCase());
          if (idx >= 0) {
            state.selectedIndex = idx;
            syncAll();
          }
        });
      });
    } else if (p) {
      stage.innerHTML = R.renderSinglePile(p, state.settings, {
        theme: state.theme,
        showGrid: state.showGrid
      });
    }
    bindDraggableTexts();
    applyTransform();
  }

  /* --- Arrastre interactivo de textos, cotas, niveles y cuadros --- */
  function findPileById(pid) {
    if (!pid) return currentPile();
    const target = String(pid).toUpperCase();
    return state.piles.find((x) => String(x.id).toUpperCase() === target) || currentPile();
  }

  function svgScreenScale() {
    const svg = $('#pg-main-svg');
    if (svg && typeof svg.getScreenCTM === 'function') {
      const ctm = svg.getScreenCTM();
      if (ctm && ctm.a > 0 && ctm.d > 0) {
        return { sx: ctm.a, sy: ctm.d };
      }
    }
    const z = Math.max(0.05, state.zoom || 1);
    return { sx: z, sy: z };
  }

  function bindDraggableTexts() {
    const stage = $('#canvas-stage');
    stage.querySelectorAll('.pg-draggable').forEach((el) => {
      el.addEventListener('mousedown', (e) => {
        if (e.button !== 0) return;
        e.stopPropagation();
        e.preventDefault();
        const key = el.getAttribute('data-drag-key');
        const pid = el.getAttribute('data-pile-id');
        const pile = findPileById(pid);
        if (!pile || !key) return;
        const map = C.parseTextOffsets(pile.text_offsets);
        const orig = map[key] || { dx: 0, dy: 0 };
        const scale = svgScreenScale();
        state.textDrag = {
          el,
          pile,
          key,
          map,
          startX: e.clientX,
          startY: e.clientY,
          origDx: orig.dx,
          origDy: orig.dy,
          curDx: orig.dx,
          curDy: orig.dy,
          sx: scale.sx,
          sy: scale.sy,
          moved: false
        };
        el.classList.add('is-dragging');
      });

      el.addEventListener('dblclick', (e) => {
        e.stopPropagation();
        e.preventDefault();
        const key = el.getAttribute('data-drag-key');
        const pid = el.getAttribute('data-pile-id');
        const pile = findPileById(pid);
        if (!pile || !key) return;
        const map = C.parseTextOffsets(pile.text_offsets);
        if (!map[key]) return;
        delete map[key];
        pile.text_offsets = C.serializeTextOffsets(map);
        el.removeAttribute('transform');
        toast('Etiqueta restaurada a su posición original');
      });
    });
  }

  function applyTransform() {
    const stage = $('#canvas-stage');
    stage.style.transform = `translate(${state.panX}px, ${state.panY}px) scale(${state.zoom})`;
    $('#zoom-label').textContent = Math.round(state.zoom * 100) + '%';
  }

  function fitView() {
    const vp = $('#canvas-viewport');
    const svg = $('#pg-main-svg');
    if (!svg) return;
    const vw = vp.clientWidth || 800;
    const vh = vp.clientHeight || 600;
    const sw = Number(svg.getAttribute('width')) || 880;
    const sh = Number(svg.getAttribute('height')) || 720;
    const scale = Math.min((vw - 28) / sw, (vh - 28) / sh, 1.8);
    state.zoom = Math.max(0.15, scale);
    state.panX = (vw - sw * state.zoom) / 2;
    state.panY = (vh - sh * state.zoom) / 2;
    applyTransform();
  }

  function syncAll() {
    renderPileList();
    syncEditor();
    renderCanvas();
  }

  /* --- Eventos del editor --- */
  function bindEditorInputs() {
    $$('[data-key]').forEach((el) => {
      const evName = (el.type === 'checkbox' || el.tagName === 'SELECT') ? 'change' : 'input';
      el.addEventListener(evName, () => {
        const p = currentPile();
        if (!p) return;
        const k = el.dataset.key;
        p[k] = el.type === 'checkbox' ? (el.checked ? '1' : '0') : el.value;
        if (k === 'id') {
          p.id = String(el.value || '').toUpperCase();
          $('#editor-title').textContent = `Pilote ${p.id}`;
        }
        renderPileList();
        renderCanvas();
        const v = C.validatePile(p);
        const badge = $('#editor-val-badge');
        if (!v.ok) { badge.className = 'badge badge-err'; badge.textContent = `${v.errors.length} ERROR${v.errors.length > 1 ? 'ES' : ''}`; }
        else if (v.warnings.length) { badge.className = 'badge badge-warn'; badge.textContent = `${v.warnings.length} ADV.`; }
        else { badge.className = 'badge badge-ok'; badge.textContent = 'OK'; }
        renderZoneProgress(p, C.parseZones(p.zones_str), v);
        renderValidationBar(p, v);
      });
    });

    $$('.tab-btn').forEach((btn) => {
      btn.addEventListener('click', () => {
        $$('.tab-btn').forEach((b) => b.classList.remove('active'));
        $$('.tab-pane').forEach((p) => p.classList.remove('active'));
        btn.classList.add('active');
        $(`.tab-pane[data-pane="${btn.dataset.tab}"]`).classList.add('active');
      });
    });

    $('#btn-add-zone').addEventListener('click', () => {
      const p = currentPile();
      if (!p) return;
      const zones = C.parseZones(p.zones_str);
      zones.push({ type: 'ESPIRAL', diam: 6, pitch: 20, length: 100, mark: zones.length + 2, label: 'NUEVO TRAMO' });
      p.zones_str = C.serializeZones(zones);
      syncAll();
    });
  }

  /* --- Pan & Zoom --- */
  function bindCanvasControls() {
    const vp = $('#canvas-viewport');
    vp.addEventListener('wheel', (e) => {
      e.preventDefault();
      const rect = vp.getBoundingClientRect();
      const mx = e.clientX - rect.left;
      const my = e.clientY - rect.top;
      const factor = e.deltaY < 0 ? 1.14 : 1 / 1.14;
      const newZoom = Math.max(0.12, Math.min(4.5, state.zoom * factor));
      state.panX = mx - (mx - state.panX) * (newZoom / state.zoom);
      state.panY = my - (my - state.panY) * (newZoom / state.zoom);
      state.zoom = newZoom;
      applyTransform();
    }, { passive: false });

    vp.addEventListener('mousedown', (e) => {
      if (e.button !== 0) return;
      state.dragging = true;
      state.dragMoved = false;
      state.dragStartX = e.clientX - state.panX;
      state.dragStartY = e.clientY - state.panY;
      vp.classList.add('dragging');
    });
    window.addEventListener('mousemove', (e) => {
      if (state.textDrag) {
        const td = state.textDrag;
        const pxDx = e.clientX - td.startX;
        const pxDy = e.clientY - td.startY;
        if (Math.abs(pxDx) > 2 || Math.abs(pxDy) > 2) td.moved = true;
        td.curDx = td.origDx + pxDx / td.sx;
        td.curDy = td.origDy + pxDy / td.sy;
        td.el.setAttribute('transform', `translate(${td.curDx.toFixed(1)}, ${td.curDy.toFixed(1)})`);
        return;
      }
      if (!state.dragging) return;
      const nx = e.clientX - state.dragStartX;
      const ny = e.clientY - state.dragStartY;
      if (Math.abs(nx - state.panX) > 3 || Math.abs(ny - state.panY) > 3) {
        state.dragMoved = true;
      }
      state.panX = nx;
      state.panY = ny;
      applyTransform();
    });
    window.addEventListener('mouseup', () => {
      if (state.textDrag) {
        const td = state.textDrag;
        td.el.classList.remove('is-dragging');
        if (td.moved) {
          if (Math.abs(td.curDx) > 0.05 || Math.abs(td.curDy) > 0.05) {
            td.map[td.key] = { dx: td.curDx, dy: td.curDy };
          } else {
            delete td.map[td.key];
          }
          td.pile.text_offsets = C.serializeTextOffsets(td.map);
          state.suppressSheetClick = true;
          setTimeout(() => { state.suppressSheetClick = false; }, 120);
        }
        state.textDrag = null;
      }
      state.dragging = false;
      vp.classList.remove('dragging');
    });

    $('#btn-zoom-in').addEventListener('click', () => { state.zoom = Math.min(4.5, state.zoom * 1.2); applyTransform(); });
    $('#btn-zoom-out').addEventListener('click', () => { state.zoom = Math.max(0.12, state.zoom / 1.2); applyTransform(); });
    $('#btn-zoom-fit').addEventListener('click', fitView);

    $('#btn-reset-text').addEventListener('click', () => {
      const p = currentPile();
      if (!p) return;
      const map = C.parseTextOffsets(p.text_offsets);
      const prefix = state.viewMode === 'sheet' ? 'sh_' : '';
      let removed = 0;
      Object.keys(map).forEach((k) => {
        const inSheet = k.startsWith('sh_');
        if ((prefix && inSheet) || (!prefix && !inSheet)) {
          delete map[k];
          removed++;
        }
      });
      if (!removed && Object.keys(map).length) {
        p.text_offsets = '';
        removed = 1;
      } else {
        p.text_offsets = C.serializeTextOffsets(map);
      }
      renderCanvas();
      toast(removed ? `Etiquetas de ${p.id} restauradas` : `${p.id} no tiene textos movidos`);
    });

    $('#btn-mode-single').addEventListener('click', () => {
      state.viewMode = 'single';
      $('#btn-mode-single').classList.add('active');
      $('#btn-mode-sheet').classList.remove('active');
      renderCanvas();
      fitView();
    });
    $('#btn-mode-sheet').addEventListener('click', () => {
      state.viewMode = 'sheet';
      $('#btn-mode-sheet').classList.add('active');
      $('#btn-mode-single').classList.remove('active');
      renderCanvas();
      fitView();
    });

    $('#btn-toggle-grid').addEventListener('click', (e) => {
      state.showGrid = !state.showGrid;
      e.currentTarget.classList.toggle('active', state.showGrid);
      renderCanvas();
    });

    $('#btn-toggle-theme').addEventListener('click', (e) => {
      state.theme = state.theme === 'dark' ? 'light' : 'dark';
      e.currentTarget.textContent = state.theme === 'dark' ? 'Tema claro' : 'Tema oscuro';
      $('#canvas-viewport').style.background = state.theme === 'dark' ? '#0a0f15' : '#cbd5e1';
      renderCanvas();
    });
  }

  /* --- CRUD Tipologías --- */
  function nextPileId() {
    const used = new Set(state.piles.map((p) => String(p.id).toUpperCase()));
    let n = 1;
    while (used.has('P' + n)) n++;
    return 'P' + n;
  }

  function bindCrudAndExports() {
    $('#search-piles').addEventListener('input', renderPileList);

    $('#btn-new-pile').addEventListener('click', () => {
      const id = nextPileId();
      const np = C.defaultPile(id);
      np.pos_x = String(state.piles.length * C.toReal(state.settings.pile_spacing_cm, 320));
      state.piles.push(np);
      state.selectedIndex = state.piles.length - 1;
      syncAll();
      fitView();
      toast(`Tipología ${id} creada`);
    });

    $('#btn-dup-pile').addEventListener('click', () => {
      const p = currentPile();
      if (!p) return;
      const copy = Object.assign({}, p);
      copy.id = nextPileId();
      copy.pos_x = String(state.piles.length * C.toReal(state.settings.pile_spacing_cm, 320));
      state.piles.push(copy);
      state.selectedIndex = state.piles.length - 1;
      syncAll();
      fitView();
      toast(`Duplicado como ${copy.id}`);
    });

    $('#btn-del-pile').addEventListener('click', () => {
      const p = currentPile();
      if (!p) return;
      if (state.piles.length === 1) {
        toast('Debe quedar al menos una tipología.');
        return;
      }
      if (!confirm(`¿Eliminar tipología ${p.id}?`)) return;
      state.piles.splice(state.selectedIndex, 1);
      state.selectedIndex = Math.max(0, state.selectedIndex - 1);
      syncAll();
      fitView();
      toast(`Tipología ${p.id} eliminada`);
    });

    // Exportar / Importar .pgd
    $('#btn-export-pgd').addEventListener('click', () => {
      const text = C.serializePgd(state.settings, state.piles);
      downloadText(state.activePreset || 'pilotes_proyecto.pgd', text, 'text/plain;charset=utf-8');
      toast('Descargado .pgd compatible con AutoCAD');
    });

    $('#btn-import-pgd').addEventListener('click', () => $('#file-import-pgd').click());
    $('#file-import-pgd').addEventListener('change', (e) => {
      const file = e.target.files && e.target.files[0];
      if (!file) return;
      const reader = new FileReader();
      reader.onload = () => {
        const parsed = C.parsePgd(String(reader.result || ''));
        if (!parsed.piles.length) {
          toast('El archivo no contiene tipologías [PILE:...].');
          return;
        }
        state.settings = parsed.settings;
        state.piles = parsed.piles;
        state.selectedIndex = 0;
        state.activePreset = file.name;
        syncAll();
        fitView();
        toast(`Importado ${file.name} (${parsed.piles.length} tipologías)`);
      };
      reader.readAsText(file, 'utf-8');
      e.target.value = '';
    });

    // Guardar en servidor local (directo a PilotesGen.bundle/Contents/presets/)
    $('#btn-save-server').addEventListener('click', async () => {
      const name = prompt('Nombre del preset .pgd (se guarda en presets/ para AutoCAD):', state.activePreset || 'proyecto_web.pgd');
      if (!name) return;
      const fname = name.toLowerCase().endsWith('.pgd') ? name : name + '.pgd';
      const body = C.serializePgd(state.settings, state.piles);
      if (!state.serverOnline) {
        downloadText(fname, body, 'text/plain;charset=utf-8');
        toast('Servidor offline: descargado ' + fname);
        return;
      }
      try {
        const res = await fetch('/api/presets/' + encodeURIComponent(fname), {
          method: 'POST',
          headers: { 'Content-Type': 'text/plain; charset=utf-8' },
          body
        });
        const data = await res.json();
        if (!res.ok || !data.ok) throw new Error(data.error || 'Error guardando preset');
        state.activePreset = data.name;
        await refreshPresetList(data.name);
        toast(`Guardado en presets/${data.name} (listo para AutoCAD)`);
      } catch (err) {
        toast('Error: ' + err.message);
      }
    });

    // Exportar DXF
    $('#btn-export-dxf').addEventListener('click', () => {
      const dxf = D.exportDxf(state.piles, state.settings);
      const base = (state.activePreset || 'pilotes').replace(/\.pgd$/i, '');
      downloadText(`${base}.dxf`, dxf, 'application/dxf');
      toast(`DXF exportado: ${base}.dxf`);
    });

    // Exportar imagen en formato JPG de alta resolucion
    $('#btn-export-jpg').addEventListener('click', () => {
      const svg = $('#pg-main-svg');
      if (!svg) return;
      const w = Math.max(1, Number(svg.getAttribute('width')) || 880);
      const h = Math.max(1, Number(svg.getAttribute('height')) || 735);
      const maxDim = Math.max(w, h);
      const scale = Math.max(1, Math.min(2.5, 4096 / maxDim));
      const outW = Math.round(w * scale);
      const outH = Math.round(h * scale);

      const clone = svg.cloneNode(true);
      clone.setAttribute('xmlns', 'http://www.w3.org/2000/svg');
      clone.setAttribute('width', String(w));
      clone.setAttribute('height', String(h));
      clone.querySelectorAll('.is-dragging').forEach((el) => el.classList.remove('is-dragging'));

      const svgXml = '<?xml version="1.0" encoding="UTF-8"?>\n' +
        new XMLSerializer().serializeToString(clone);
      const svgBlob = new Blob([svgXml], { type: 'image/svg+xml;charset=utf-8' });
      const svgUrl = URL.createObjectURL(svgBlob);

      const p = currentPile();
      const fname = state.viewMode === 'sheet'
        ? 'lamina_pilotes.jpg'
        : `pilote_${p ? p.id : 'P1'}.jpg`;
      const bgFill = state.theme === 'light'
        ? (state.viewMode === 'sheet' ? '#e2e8f0' : '#f8fafc')
        : (state.viewMode === 'sheet' ? '#070a0e' : '#0d131a');

      const img = new Image();
      img.onload = () => {
        try {
          const canvas = document.createElement('canvas');
          canvas.width = outW;
          canvas.height = outH;
          const ctx = canvas.getContext('2d');
          ctx.fillStyle = bgFill;
          ctx.fillRect(0, 0, outW, outH);
          ctx.drawImage(img, 0, 0, outW, outH);

          const triggerDownload = (href) => {
            const a = document.createElement('a');
            a.href = href;
            a.download = fname;
            document.body.appendChild(a);
            a.click();
            a.remove();
          };

          if (typeof canvas.toBlob === 'function') {
            canvas.toBlob((blob) => {
              if (!blob) {
                triggerDownload(canvas.toDataURL('image/jpeg', 0.93));
              } else {
                const jpgUrl = URL.createObjectURL(blob);
                triggerDownload(jpgUrl);
                setTimeout(() => URL.revokeObjectURL(jpgUrl), 1000);
              }
              toast(`JPG exportado: ${fname} (${outW}×${outH}px)`);
            }, 'image/jpeg', 0.93);
          } else {
            triggerDownload(canvas.toDataURL('image/jpeg', 0.93));
            toast(`JPG exportado: ${fname} (${outW}×${outH}px)`);
          }
        } catch (err) {
          toast('Error generando JPG: ' + err.message);
        } finally {
          URL.revokeObjectURL(svgUrl);
        }
      };
      img.onerror = () => {
        URL.revokeObjectURL(svgUrl);
        toast('No se pudo convertir el plano a JPG en este navegador.');
      };
      img.src = svgUrl;
    });

    // Selector de preset del servidor
    $('#preset-select').addEventListener('change', async (e) => {
      const fname = e.target.value;
      if (fname) await loadPresetFromServer(fname);
    });
  }

  /* --- Modal de Configuración Global --- */
  function bindSettingsModal() {
    const modal = $('#settings-modal');
    const open = () => {
      $$('[data-skey]').forEach((el) => {
        const k = el.dataset.skey;
        if (el.type === 'checkbox') el.checked = String(state.settings[k]) === '1';
        else el.value = state.settings[k] !== undefined ? state.settings[k] : '';
      });
      modal.classList.add('open');
    };
    const close = () => {
      $$('[data-skey]').forEach((el) => {
        const k = el.dataset.skey;
        state.settings[k] = el.type === 'checkbox' ? (el.checked ? '1' : '0') : el.value;
      });
      modal.classList.remove('open');
      syncAll();
      fitView();
    };
    $('#btn-settings').addEventListener('click', open);
    $('#btn-close-settings').addEventListener('click', () => modal.classList.remove('open'));
    $('#btn-apply-settings').addEventListener('click', close);
    modal.addEventListener('click', (e) => { if (e.target === modal) modal.classList.remove('open'); });

    const cadModal = $('#autocad-modal');
    if (cadModal) {
      const closeCad = () => cadModal.classList.remove('open');
      $('#btn-autocad-info').addEventListener('click', () => cadModal.classList.add('open'));
      $('#btn-close-autocad').addEventListener('click', closeCad);
      $('#btn-ok-autocad').addEventListener('click', closeCad);
      cadModal.addEventListener('click', (e) => { if (e.target === cadModal) closeCad(); });
    }
  }

  /* --- Comunicación con servidor local --- */
  async function refreshPresetList(selectedName) {
    const sel = $('#preset-select');
    const res = await fetch('/api/presets');
    const data = await res.json();
    const items = data.presets || [];
    sel.innerHTML = items.map((it) =>
      `<option value="${escHtml(it.name)}">${escHtml(it.name)}</option>`
    ).join('') || '<option value="">(sin presets)</option>';
    if (selectedName && items.some((i) => i.name === selectedName)) {
      sel.value = selectedName;
    }
    return items;
  }

  async function loadPresetFromServer(name) {
    const res = await fetch('/api/presets/' + encodeURIComponent(name));
    if (!res.ok) throw new Error('No se pudo leer ' + name);
    const text = await res.text();
    const parsed = C.parsePgd(text);
    state.settings = parsed.settings;
    state.piles = parsed.piles.length ? parsed.piles : [C.defaultPile('P1')];
    state.selectedIndex = 0;
    state.activePreset = name;
    syncAll();
    fitView();
  }

  async function initServer() {
    const dot = $('#server-dot');
    const lbl = $('#server-label');
    try {
      const h = await fetch('/api/health');
      if (!h.ok) throw new Error('HTTP ' + h.status);
      state.serverOnline = true;
      dot.classList.remove('offline');
      lbl.textContent = 'Sincronizado con presets/';
      const items = await refreshPresetList('ejemplo_18201.pgd');
      const target = items.some((i) => i.name === 'ejemplo_18201.pgd')
        ? 'ejemplo_18201.pgd'
        : (items[0] ? items[0].name : null);
      if (target) {
        await loadPresetFromServer(target);
        toast(`Cargado ${target} (${state.piles.length} tipologías)`);
      } else {
        syncAll();
        fitView();
      }
    } catch (_) {
      state.serverOnline = false;
      dot.classList.add('offline');
      lbl.textContent = 'Modo web (sin servidor local)';
      const fallbackUrls = [
        './presets/ejemplo_18201.pgd',
        '../PilotesGen.bundle/Contents/presets/ejemplo_18201.pgd'
      ];
      let loadedExample = false;
      for (const url of fallbackUrls) {
        try {
          const res = await fetch(url);
          if (!res.ok) continue;
          const text = await res.text();
          const parsed = C.parsePgd(text);
          if (parsed.piles.length) {
            state.settings = parsed.settings;
            state.piles = parsed.piles;
            state.selectedIndex = 0;
            state.activePreset = 'ejemplo_18201.pgd';
            $('#preset-select').innerHTML = '<option value="">ejemplo_18201.pgd (modo web)</option>';
            loadedExample = true;
            break;
          }
        } catch (__) { /* probar siguiente ruta */ }
      }
      if (!loadedExample) {
        $('#preset-select').innerHTML = '<option value="">Modo local</option>';
      }
      syncAll();
      fitView();
      if (loadedExample) {
        toast(`Cargado ejemplo_18201.pgd (${state.piles.length} tipologías)`);
      }
    }
  }

  /* --- Arranque --- */
  bindEditorInputs();
  bindCanvasControls();
  bindCrudAndExports();
  bindSettingsModal();
  window.addEventListener('resize', fitView);
  initServer();
})();
