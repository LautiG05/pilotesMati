/* ==========================================================================
 * core.js - Modelo de datos, parser/serializador .pgd, colores ACI y
 * validador geometrico fiel a pg_config.lsp / pg_utils.lsp / pg_validate.lsp
 * ========================================================================== */
(function (global) {
  'use strict';

  const ACI_COLORS = [
    { aci: 4,   name: 'Cian',          hex: '#00ffff' },
    { aci: 1,   name: 'Rojo',          hex: '#ff3b3b' },
    { aci: 3,   name: 'Verde',         hex: '#22c55e' },
    { aci: 8,   name: 'Gris claro',    hex: '#a1a1aa' },
    { aci: 5,   name: 'Azul',          hex: '#3b82f6' },
    { aci: 161, name: 'Lavanda',       hex: '#8b9dff' },
    { aci: 2,   name: 'Amarillo',      hex: '#facc15' },
    { aci: 64,  name: 'Oliva',         hex: '#99aa22' },
    { aci: 30,  name: 'Naranja',       hex: '#ff922b' },
    { aci: 6,   name: 'Magenta',       hex: '#e845e8' },
    { aci: 212, name: 'Violeta',       hex: '#b197fc' },
    { aci: 9,   name: 'Gris suave',    hex: '#cbd5e1' },
    { aci: 254, name: 'Gris muy claro',hex: '#e2e8f0' },
    { aci: 7,   name: 'Blanco/Negro',  hex: '#f8fafc' }
  ];

  const PAPER_FORMATS = {
    A4: { w: 297, h: 210 },
    A3: { w: 420, h: 297 },
    A2: { w: 594, h: 420 },
    A1: { w: 841, h: 594 },
    A0: { w: 1189, h: 841 },
    PERSONALIZADO: { w: 841, h: 594 }
  };

  const LAYER_SPECS = [
    { role: 'CONCRETE',   suffix: 'HORMIGON',         aci: 7, ltype: 'Continuous' },
    { role: 'HATCH',      suffix: 'HORMIGON-HATCH',   aci: 8, ltype: 'Continuous' },
    { role: 'PROJECTION', suffix: 'PROYECCION',       aci: 8, ltype: 'DASHED'     },
    { role: 'LONGBAR',    suffix: 'ARM-LONGITUDINAL', aci: 1, ltype: 'Continuous' },
    { role: 'SPIRAL',     suffix: 'ARM-ESPIRAL',      aci: 3, ltype: 'Continuous' },
    { role: 'STIRRUP',    suffix: 'ARM-ESTRIBOS',     aci: 5, ltype: 'Continuous' },
    { role: 'SEPARATOR',  suffix: 'SEPARADORES',      aci: 6, ltype: 'Continuous' },
    { role: 'DIM',        suffix: 'COTAS',            aci: 2, ltype: 'Continuous' },
    { role: 'TEXT',       suffix: 'TEXTOS',           aci: 7, ltype: 'Continuous' },
    { role: 'REF',        suffix: 'REFERENCIAS',      aci: 4, ltype: 'Continuous' },
    { role: 'AXIS',       suffix: 'EJES',             aci: 8, ltype: 'CENTER'     },
    { role: 'CUTLINE',    suffix: 'CORTES',           aci: 7, ltype: 'DASHDOT'    },
    { role: 'FRAME',      suffix: 'MARCO-LAMINA',     aci: 7, ltype: 'Continuous' }
  ];

  function defaultSettings() {
    return {
      ms_unit: 'cm',
      dim_unit: 'cm',
      len_unit: 'cm',
      bar_unit: 'mm',
      layer_prefix: 'PIL-',
      respect_template: '1',
      keep_manual_offs: '1',
      pile_spacing_cm: '320',
      origin_x: '0',
      origin_y: '0',
      text_style: 'PILOTES_TXT',
      text_font: 'arial.ttf',
      text_h_mm: '2.2',
      title_h_mm: '3.2',
      dim_style: 'PILOTES_DIM',
      dim_arrow_mm: '1.8',
      dim_txt_mm: '2.0',
      scale_long_def: '1:25',
      scale_sec_def: '1:20',
      paper_format: 'A1',
      paper_orient: 'H',
      paper_w_mm: '841',
      paper_h_mm: '594',
      margin_left_mm: '20',
      margin_right_mm: '10',
      margin_top_mm: '10',
      margin_bottom_mm: '10',
      titleblock_w_mm: '105',
      add_titleblock: '1',
      plotter_name: 'DWG To PDF.pc3',
      ctb_name: 'monochrome.ctb',
      layout_prefix: 'PILOTES-',
      proj_name: 'PROYECTO ESTRUCTURAL',
      proj_sub: 'DETALLE DE PILOTES',
      proj_num: '',
      proj_author: '',
      proj_sheet_pref: '02-E',
      proj_notes: 'ACERO: ADN-420 / HORMIGON: H-25 / RECUBRIMIENTO: SEGUN ESPECIFICACION',
      lw_concrete: '35',
      lw_longbar: '40',
      lw_spiral: '20',
      lw_dim: '13',
      lw_axis: '13',
      lw_text: '18'
    };
  }

  function defaultPile(id) {
    return {
      id: id || 'P1',
      description: 'TIPOLOGIA DE PILOTE',
      qty: '1',
      diameter_cm: '50',
      length_cm: '1000',
      elev_top: '100.00',
      elev_bot: '90.00',
      elev_prefix: '',
      elev_unit_mode: 'M',
      head_prot_cm: '0',
      top_proj_cm: '80',
      top_proj_label: 'PROYECCION CABEZAL',
      embed_bot_cm: '0',
      bot_setback_cm: '60',
      top_anch_cm: '60',
      top_hook_cm: '0',
      bot_anch_cm: '0',
      long_qty: '9',
      long_diam_mm: '12',
      long_total_cm: '0',
      cover_cm: '5',
      long_mark: '1',
      long_sec_mode: 'UNIFORME',
      long_angles_aa: '',
      long_angles_bb: '',
      bb_diff_enabled: '0',
      bb_long_qty: '9',
      bb_long_diam_mm: '12',
      bb_long_mark: '1',
      bb_extra_qty: '0',
      bb_extra_diam_mm: '12',
      bb_extra_mark: '4',
      zones_str: 'ESPIRAL|6|10|100|2|ZONA SUP;ESPIRAL|6|20|840|3|ZONA INF',
      trans_end_turns: '1',
      sec_aa_offset_cm: '50',
      sec_bb_offset_cm: '500',
      sep_enabled: '1',
      sep_per_level: '4',
      sep_spacing_cm: '120',
      sep_per_pile: '32',
      sep_diam_cm: '5',
      sep_mark: '',
      sep_note: 'SEPARADORES',
      sep_draw_marks: '1',
      gen_long: '1',
      gen_sec_aa: '1',
      gen_sec_bb: '1',
      gen_sep_box: '1',
      gen_qty_box: '1',
      gen_dims: '1',
      gen_refs: '1',
      hatch_color: '4',
      hatch_enabled: '1',
      hatch_pattern: 'SOLID',
      scale_long: '1:25',
      scale_sec: '1:20',
      view_num_start: '1',
      pos_x: '0',
      pos_y: '0',
      revision_tag: '',
      revision_note: '',
      sheet_index: '1',
      text_offsets: ''
    };
  }

  function toReal(v, def) {
    if (typeof v === 'number' && isFinite(v)) return v;
    if (v === null || v === undefined) return def;
    const s = String(v).trim().replace(',', '.');
    if (s === '') return def;
    const n = Number(s);
    return isFinite(n) ? n : def;
  }

  function toInt(v, def) {
    const r = toReal(v, NaN);
    if (!isFinite(r)) return def;
    return Math.round(r);
  }

  function fmtNum(v, dec) {
    const d = dec === undefined ? 2 : dec;
    const n = toReal(v, 0);
    let s = n.toFixed(d);
    if (s.includes('.')) {
      s = s.replace(/0+$/, '').replace(/\.$/, '');
    }
    return s;
  }

  function parseScale(str, def) {
    const fallback = def === undefined ? 25 : def;
    if (!str) return fallback;
    const s = String(str).trim();
    if (s.includes(':')) {
      const d = toReal(s.split(':')[1], fallback);
      return d > 0 ? d : fallback;
    }
    const d = toReal(s, fallback);
    return d > 0 ? d : fallback;
  }

  function aciToHex(aci) {
    const n = toInt(aci, 4);
    const found = ACI_COLORS.find((c) => c.aci === n);
    return found ? found.hex : '#00ffff';
  }

  function layerName(role, settings) {
    const pref = (settings && settings.layer_prefix) ? settings.layer_prefix : 'PIL-';
    const spec = LAYER_SPECS.find((l) => l.role === role);
    return pref + (spec ? spec.suffix : 'GENERAL');
  }

  function unitFactorToMs(fromUnit, msUnit) {
    const m = { MM: 0.001, CM: 0.01, M: 1.0 };
    const fFrom = m[String(fromUnit || 'CM').toUpperCase()] || 0.01;
    const fMs = m[String(msUnit || 'CM').toUpperCase()] || 0.01;
    return fFrom / fMs;
  }

  function fmtLenCm(valCm, settings) {
    const u = String((settings && settings.len_unit) || 'cm').toUpperCase();
    const v = toReal(valCm, 0);
    if (u === 'M') return fmtNum(v / 100, 2) + 'm';
    if (u === 'MM') return fmtNum(v * 10, 0) + 'mm';
    return fmtNum(v, 0) + 'cm';
  }

  function fmtDiamCm(valCm, settings) {
    const u = String((settings && settings.dim_unit) || 'cm').toUpperCase();
    const v = toReal(valCm, 0);
    if (u === 'MM') return 'Ø' + fmtNum(v * 10, 0);
    if (u === 'M') return 'Ø' + fmtNum(v / 100, 2);
    return 'Ø' + fmtNum(v, 0);
  }

  function paperSizeMm(settings) {
    const fmt = String((settings && settings.paper_format) || 'A1').toUpperCase();
    const orient = String((settings && settings.paper_orient) || 'H').toUpperCase();
    let w = 841, h = 594;
    if (fmt === 'PERSONALIZADO') {
      w = toReal(settings.paper_w_mm, 841);
      h = toReal(settings.paper_h_mm, 594);
    } else if (PAPER_FORMATS[fmt]) {
      w = PAPER_FORMATS[fmt].w;
      h = PAPER_FORMATS[fmt].h;
    }
    if (orient === 'V') return w > h ? { w: h, h: w } : { w, h };
    return w < h ? { w: h, h: w } : { w, h };
  }

  function parseAngles(str) {
    if (!str || !String(str).trim()) return [];
    return String(str)
      .replace(/;/g, ',')
      .split(',')
      .map((p) => toReal(p, NaN))
      .filter((n) => isFinite(n));
  }

  function uniformAngles(n) {
    const count = toInt(n, 0);
    if (count <= 0) return [];
    const step = 360 / count;
    const out = [];
    for (let i = 0; i < count; i++) {
      out.push((90 + i * step + 360) % 360);
    }
    return out;
  }

  function sectionBarAngles(pile, secTag, barQty) {
    const mode = String(pile.long_sec_mode || 'UNIFORME').toUpperCase();
    if (mode === 'MANUAL') {
      let raw = String(secTag).toUpperCase() === 'B' ? pile.long_angles_bb : pile.long_angles_aa;
      if (String(secTag).toUpperCase() === 'B' && !String(raw || '').trim()) {
        raw = pile.long_angles_aa;
      }
      const angs = parseAngles(raw);
      if (angs.length === barQty) return angs;
    }
    return uniformAngles(barQty);
  }

  function parseZones(str) {
    if (!str || !String(str).trim()) return [];
    const out = [];
    for (const item of String(str).split(';')) {
      if (!item.trim()) continue;
      const f = item.split('|');
      if (f.length >= 4) {
        out.push({
          type: String(f[0] || 'ESPIRAL').trim().toUpperCase(),
          diam: toReal(f[1], 6),
          pitch: toReal(f[2], 15),
          length: toReal(f[3], 100),
          mark: f.length >= 5 ? toInt(f[4], 2) : 2,
          label: f.length >= 6 ? String(f[5] || '') : ''
        });
      }
    }
    return out;
  }

  function serializeZones(zones) {
    return (zones || [])
      .map((z) => [
        String(z.type || 'ESPIRAL').toUpperCase(),
        fmtNum(z.diam, 2),
        fmtNum(z.pitch, 2),
        fmtNum(z.length, 2),
        toInt(z.mark, 2),
        String(z.label || '').replace(/;/g, ' ').replace(/\|/g, ' ')
      ].join('|'))
      .join(';');
  }

  function zoneAtDepth(zones, depthCm) {
    if (!zones || !zones.length) return null;
    let cur = 0;
    let picked = zones[0];
    for (const z of zones) {
      const len = toReal(z.length, 0);
      if (depthCm >= cur - 0.01 && depthCm <= cur + len + 0.01) {
        picked = z;
      }
      cur += len;
    }
    return picked;
  }

  function escapePgdVal(v) {
    return String(v === null || v === undefined ? '' : v)
      .replace(/\\/g, '\\\\')
      .replace(/\n/g, '\\n')
      .replace(/\r/g, '');
  }

  function unescapePgdVal(s) {
    let out = '';
    for (let i = 0; i < s.length; i++) {
      if (s[i] === '\\' && i + 1 < s.length) {
        const nxt = s[i + 1];
        out += nxt === 'n' ? '\n' : nxt;
        i++;
      } else {
        out += s[i];
      }
    }
    return out;
  }

  function parsePgd(text) {
    const settings = defaultSettings();
    const piles = [];
    let section = null;
    let curPile = null;

    const lines = String(text || '').replace(/\r/g, '').split('\n');
    for (const raw of lines) {
      const trimmed = raw.trim();
      if (!trimmed || trimmed.startsWith(';')) continue;
      if (trimmed.toUpperCase() === '[SETTINGS]') {
        section = 'SETTINGS';
        continue;
      }
      const mPile = trimmed.match(/^\[PILE:(.+)\]$/i);
      if (mPile) {
        if (curPile) piles.push(curPile);
        curPile = defaultPile(mPile[1].trim().toUpperCase());
        section = 'PILE';
        continue;
      }
      const eq = raw.indexOf('=');
      if (eq > 0) {
        const key = raw.slice(0, eq).trim();
        const val = unescapePgdVal(raw.slice(eq + 1));
        if (section === 'SETTINGS') {
          settings[key] = val;
        } else if (section === 'PILE' && curPile) {
          curPile[key] = val;
        }
      }
    }
    if (curPile) piles.push(curPile);
    return { settings, piles };
  }

  function serializePgd(settings, piles) {
    const out = [];
    out.push('; PILOTES_GEN PRESET FILE v1.0');
    out.push('; Exportado desde PilotesGen Web (100% compatible con AutoCAD PilotesGen.bundle)');
    out.push('[SETTINGS]');
    const fullSettings = Object.assign(defaultSettings(), settings || {});
    for (const k of Object.keys(fullSettings)) {
      out.push(k + '=' + escapePgdVal(fullSettings[k]));
    }
    const spacing = toReal(fullSettings.pile_spacing_cm, 320);
    (piles || []).forEach((p, idx) => {
      const full = Object.assign(defaultPile(p.id || ('P' + (idx + 1))), p);
      const id = String(full.id || ('P' + (idx + 1))).trim().toUpperCase();
      full.id = id;
      if (full.pos_x === undefined || full.pos_x === '') full.pos_x = String(idx * spacing);
      if (full.pos_y === undefined || full.pos_y === '') full.pos_y = '0';
      out.push('');
      out.push('[PILE:' + id + ']');
      for (const k of Object.keys(full)) {
        out.push(k + '=' + escapePgdVal(full[k]));
      }
    });
    return out.join('\n') + '\n';
  }

  function parseTextOffsets(str) {
    const out = {};
    if (!str || !String(str).trim()) return out;
    for (const entry of String(str).split(';')) {
      const trimmed = entry.trim();
      if (!trimmed) continue;
      const col = trimmed.indexOf(':');
      if (col <= 0) continue;
      const key = trimmed.slice(0, col).trim();
      const coords = trimmed.slice(col + 1).split(',');
      if (coords.length < 2) continue;
      const dx = toReal(coords[0], 0);
      const dy = toReal(coords[1], 0);
      if (Math.abs(dx) > 0.05 || Math.abs(dy) > 0.05) {
        out[key] = { dx, dy };
      }
    }
    return out;
  }

  function serializeTextOffsets(map) {
    const parts = [];
    Object.keys(map || {}).sort().forEach((k) => {
      const o = map[k];
      if (!o) return;
      const dx = toReal(o.dx, 0);
      const dy = toReal(o.dy, 0);
      if (Math.abs(dx) > 0.05 || Math.abs(dy) > 0.05) {
        parts.push(k.replace(/[;:]/g, '_') + ':' + dx.toFixed(1) + ',' + dy.toFixed(1));
      }
    });
    return parts.join(';');
  }

  function validatePile(pile) {
    const errors = [];
    const warnings = [];
    const idStr = String(pile.id || '').trim();
    const qty = toInt(pile.qty, 0);
    const d = toReal(pile.diameter_cm, -1);
    const L = toReal(pile.length_cm, -1);
    const cover = toReal(pile.cover_cm, -1);
    const barQty = toInt(pile.long_qty, 0);
    const barDiam = toReal(pile.long_diam_mm, -1);
    const botSetback = toReal(pile.bot_setback_cm, -1);
    const topAnch = toReal(pile.top_anch_cm, -1);
    const topProj = toReal(pile.top_proj_cm, -1);
    const headProt = toReal(pile.head_prot_cm, -1);
    const embedBot = toReal(pile.embed_bot_cm, -1);
    const effLongLen = toReal(pile.long_total_cm, 0);
    const secAA = toReal(pile.sec_aa_offset_cm, -1);
    const secBB = toReal(pile.sec_bb_offset_cm, -1);
    const zones = parseZones(pile.zones_str);

    if (!idStr) errors.push('Identificación del pilote vacía (ej: P1, P2, P3).');
    if (qty <= 0) errors.push('La cantidad de pilotes debe ser mayor que 0.');
    if (d <= 0) errors.push('El diámetro del pilote debe ser mayor que 0.');
    if (L <= 0) errors.push('La longitud total del pilote debe ser mayor que 0.');
    if (topProj < 0) errors.push('La proyección superior no puede ser negativa.');
    if (headProt < 0) errors.push('La longitud de protección de cabeza no puede ser negativa.');
    if (embedBot < 0) errors.push('La longitud de empotramiento inferior no puede ser negativa.');
    if (botSetback < 0) errors.push('El retiro inferior de armadura no puede ser negativo.');
    if (L > 0 && botSetback >= L) errors.push('El retiro inferior debe ser menor que la longitud total.');
    if (topAnch < 0) errors.push('La longitud de anclaje superior no puede ser negativa.');
    if (topAnch > 0 && topProj > 0 && topAnch > topProj + 1e-4) {
      warnings.push('El anclaje superior excede la proyección superior ingresada.');
    }

    if (cover < 0) errors.push('El recubrimiento de hormigón no puede ser negativo.');
    if (d > 0 && 2 * cover >= d) errors.push('El doble del recubrimiento supera o iguala el diámetro.');
    if (barQty < 0) errors.push('La cantidad de barras longitudinales no puede ser negativa.');
    if (barQty > 0 && barQty < 3) warnings.push('Se ingresaron menos de 3 barras longitudinales en sección circular.');
    if (barQty > 0 && barDiam <= 0) errors.push('El diámetro de las barras longitudinales debe ser mayor que 0.');

    if (d > 0 && cover >= 0 && barQty > 0 && barDiam > 0) {
      const coreD = d - 2 * cover - barDiam / 10;
      if (coreD <= 0) {
        errors.push('Las barras no caben dentro del diámetro útil (D - 2×rec).');
      } else {
        const minClear = (Math.PI * coreD) / barQty - barDiam / 10;
        if (minClear < 0) {
          errors.push('Superposición física de barras en el perímetro (luz libre ' + fmtNum(minClear, 2) + ' cm).');
        }
      }
    }

    if (effLongLen > 0 && L > 0 && effLongLen > L + Math.max(0, topAnch) + 1e-4) {
      warnings.push('La longitud total de armadura supera (L + anclaje superior).');
    }

    if (String(pile.long_sec_mode || 'UNIFORME').toUpperCase() === 'MANUAL') {
      const angAA = parseAngles(pile.long_angles_aa);
      if (barQty > 0 && angAA.length !== barQty) {
        warnings.push('Ángulos manuales A-A (' + angAA.length + ') ≠ barras (' + barQty + '); se usará distribución uniforme.');
      }
    }

    if (String(pile.bb_diff_enabled) === '1') {
      const bbQty = toInt(pile.bb_long_qty, 0);
      const bbDiam = toReal(pile.bb_long_diam_mm, 0);
      if (bbQty > 0 && bbDiam <= 0) errors.push('Corte B-B: el diámetro de barras debe ser mayor que 0.');
      const exQty = toInt(pile.bb_extra_qty, 0);
      const exDiam = toReal(pile.bb_extra_diam_mm, 0);
      if (exQty > 0 && exDiam <= 0) errors.push('Corte B-B: el diámetro de barras adicionales debe ser mayor que 0.');
      const angBB = parseAngles(pile.long_angles_bb);
      if (String(pile.long_sec_mode || 'UNIFORME').toUpperCase() === 'MANUAL' && bbQty > 0 && angBB.length > 0 && angBB.length !== bbQty) {
        warnings.push('Ángulos manuales B-B no coinciden con cantidad de barras B-B.');
      }
    }

    let zLenSum = 0;
    zones.forEach((z, idx) => {
      const num = idx + 1;
      if (z.type !== 'ESPIRAL' && z.type !== 'ESTRIBOS' && z.type !== 'ESTRIBO') {
        errors.push('Tramo ' + num + ': tipo inválido (use ESPIRAL o ESTRIBOS).');
      }
      if (z.diam <= 0) errors.push('Tramo ' + num + ': diámetro transversal debe ser mayor que 0.');
      if (z.pitch <= 0) errors.push('Tramo ' + num + ': paso/separación debe ser mayor que 0.');
      if (z.length <= 0) errors.push('Tramo ' + num + ': longitud debe ser mayor que 0.');
      zLenSum += Math.max(0, z.length);
    });

    if (L > 0 && zones.length > 0) {
      if (zLenSum > L + 0.01) {
        errors.push('La suma de tramos (' + fmtNum(zLenSum, 1) + ' cm) supera L (' + fmtNum(L, 1) + ' cm).');
      }
      if (zLenSum + Math.max(0, botSetback) > L + 0.5) {
        errors.push('Suma de tramos (' + fmtNum(zLenSum, 1) + ' cm) + retiro inf. (' + fmtNum(botSetback, 1) + ' cm) supera L (' + fmtNum(L, 1) + ' cm).');
      }
      if (zLenSum + Math.max(0, botSetback) < L - 1.0) {
        warnings.push('Quedan ' + fmtNum(L - zLenSum - Math.max(0, botSetback), 1) + ' cm sin tramo transversal definido.');
      }
    }

    if (String(pile.gen_sec_aa) === '1' && L > 0 && (secAA < 0 || secAA > L)) {
      warnings.push('Corte A-A fuera de la longitud del pilote; se ajustará visualmente.');
    }
    if (String(pile.gen_sec_bb) === '1' && L > 0 && (secBB < 0 || secBB > L)) {
      warnings.push('Corte B-B fuera de la longitud del pilote; se ajustará visualmente.');
    }

    if (String(pile.sep_enabled) === '1') {
      if (toReal(pile.sep_spacing_cm, -1) <= 0) warnings.push('Separación vertical entre separadores <= 0.');
      if (toInt(pile.sep_per_level, 0) <= 0) warnings.push('Cantidad de separadores por nivel <= 0.');
    }

    if (parseScale(pile.scale_long, 0) <= 0) errors.push('Escala longitudinal inválida (ej: 1:25).');
    if (parseScale(pile.scale_sec, 0) <= 0) errors.push('Escala de cortes inválida (ej: 1:20).');

    return { errors, warnings, ok: errors.length === 0, zLenSum };
  }

  function validateLayout(settings) {
    const sz = paperSizeMm(settings);
    const ml = toReal(settings.margin_left_mm, 20);
    const mr = toReal(settings.margin_right_mm, 10);
    const mt = toReal(settings.margin_top_mm, 10);
    const mb = toReal(settings.margin_bottom_mm, 10);
    const tb = String(settings.add_titleblock) === '1' ? toReal(settings.titleblock_w_mm, 105) : 0;
    if (sz.w <= 50 || sz.h <= 50) return 'El formato de lámina debe ser mayor a 50×50 mm.';
    if (sz.w - ml - mr - tb <= 40) return 'El ancho útil de lámina es demasiado pequeño para márgenes y rótulo.';
    if (sz.h - mt - mb <= 40) return 'El alto útil de lámina es demasiado pequeño para los márgenes.';
    return null;
  }

  global.PGCore = {
    ACI_COLORS,
    PAPER_FORMATS,
    LAYER_SPECS,
    defaultSettings,
    defaultPile,
    toReal,
    toInt,
    fmtNum,
    parseScale,
    aciToHex,
    layerName,
    unitFactorToMs,
    fmtLenCm,
    fmtDiamCm,
    paperSizeMm,
    parseAngles,
    uniformAngles,
    sectionBarAngles,
    parseZones,
    serializeZones,
    zoneAtDepth,
    parsePgd,
    serializePgd,
    parseTextOffsets,
    serializeTextOffsets,
    validatePile,
    validateLayout
  };
})(window);
