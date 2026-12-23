/* ==========================================================================
 * dxf.js - Exportador DXF ASCII (R12 / AC1009) 100% compatible con AutoCAD,
 * LibreCAD, QCAD, BricsCAD y Autodesk TrueView.
 * Dibuja en Model Space 1:1 usando las capas y colores de pg_config.lsp.
 * ========================================================================== */
(function (global) {
  'use strict';

  const C = global.PGCore;

  function fmt(n) {
    return Number(n || 0).toFixed(4);
  }

  function dxfTextClean(str) {
    return String(str === null || str === undefined ? '' : str)
      .replace(/Ø/g, '%%c')
      .replace(/°/g, '%%d')
      .replace(/±/g, '%%p')
      .replace(/[ÁÀÄÂ]/g, 'A').replace(/[áàäâ]/g, 'a')
      .replace(/[ÉÈËÊ]/g, 'E').replace(/[éèëê]/g, 'e')
      .replace(/[ÍÌÏÎ]/g, 'I').replace(/[íìïî]/g, 'i')
      .replace(/[ÓÒÖÔ]/g, 'O').replace(/[óòöô]/g, 'o')
      .replace(/[ÚÙÜÛ]/g, 'U').replace(/[úùüû]/g, 'u')
      .replace(/Ñ/g, 'N').replace(/ñ/g, 'n')
      .replace(/[^\x20-\x7E]/g, '?');
  }

  function exportDxf(piles, settings) {
    const out = [];
    const push = (code, val) => { out.push(String(code), String(val)); };

    const msUnit = String((settings && settings.ms_unit) || 'cm');
    const cm2ms = (v) => C.toReal(v, 0) * C.unitFactorToMs('cm', msUnit);
    const mm2ms = (v) => C.toReal(v, 0) * C.unitFactorToMs('mm', msUnit);

    const lay = (role) => C.layerName(role, settings);

    // Primitivas
    const addLine = (x1, y1, x2, y2, layer, color, ltype) => {
      push(0, 'LINE');
      push(8, layer);
      if (color) push(62, color);
      if (ltype) push(6, ltype);
      push(10, fmt(x1)); push(20, fmt(y1)); push(30, '0.0');
      push(11, fmt(x2)); push(21, fmt(y2)); push(31, '0.0');
    };

    const addCircle = (cx, cy, r, layer, color) => {
      push(0, 'CIRCLE');
      push(8, layer);
      if (color) push(62, color);
      push(10, fmt(cx)); push(20, fmt(cy)); push(30, '0.0');
      push(40, fmt(r));
    };

    const addPoly = (pts, closed, layer, color, ltype) => {
      if (!pts || pts.length < 2) return;
      push(0, 'POLYLINE');
      push(8, layer);
      if (color) push(62, color);
      if (ltype) push(6, ltype);
      push(66, 1);
      push(70, closed ? 1 : 0);
      push(10, '0.0'); push(20, '0.0'); push(30, '0.0');
      for (const p of pts) {
        push(0, 'VERTEX');
        push(8, layer);
        push(10, fmt(p[0])); push(20, fmt(p[1])); push(30, '0.0');
      }
      push(0, 'SEQEND');
      push(8, layer);
    };

    const addText = (x, y, h, text, layer, color, rot) => {
      push(0, 'TEXT');
      push(8, layer);
      if (color) push(62, color);
      push(10, fmt(x)); push(20, fmt(y)); push(30, '0.0');
      push(40, fmt(h));
      push(1, dxfTextClean(text));
      if (rot) push(50, fmt(rot));
    };

    // HEADER
    push(0, 'SECTION');
    push(2, 'HEADER');
    push(9, '$ACADVER'); push(1, 'AC1009');
    push(9, '$INSUNITS'); push(70, msUnit === 'm' ? 6 : msUnit === 'mm' ? 4 : 5);
    push(0, 'ENDSEC');

    // TABLES (LTYPE + LAYER)
    push(0, 'SECTION');
    push(2, 'TABLES');

    push(0, 'TABLE'); push(2, 'LTYPE'); push(70, 4);
    const ltypes = [
      { name: 'CONTINUOUS', desc: 'Solid line', pattern: [] },
      { name: 'DASHED', desc: '__ __ __', pattern: [6.0, -3.0] },
      { name: 'CENTER', desc: '____ _ ____', pattern: [12.0, -3.0, 2.0, -3.0] },
      { name: 'DASHDOT', desc: '__ . __ .', pattern: [8.0, -2.5, 0.5, -2.5] }
    ];
    for (const lt of ltypes) {
      push(0, 'LTYPE'); push(2, lt.name); push(70, 0); push(3, lt.desc);
      push(72, 65); push(73, lt.pattern.length);
      const total = lt.pattern.reduce((a, b) => a + Math.abs(b), 0);
      push(40, fmt(total));
      for (const seg of lt.pattern) push(49, fmt(seg));
    }
    push(0, 'ENDTAB');

    push(0, 'TABLE'); push(2, 'LAYER'); push(70, C.LAYER_SPECS.length + 1);
    push(0, 'LAYER'); push(2, '0'); push(70, 0); push(62, 7); push(6, 'CONTINUOUS');
    for (const spec of C.LAYER_SPECS) {
      push(0, 'LAYER');
      push(2, lay(spec.role));
      push(70, 0);
      push(62, spec.aci);
      push(6, spec.ltype.toUpperCase());
    }
    push(0, 'ENDTAB');
    push(0, 'ENDSEC');

    // ENTITIES
    push(0, 'SECTION');
    push(2, 'ENTITIES');

    const spacing = cm2ms(C.toReal(settings.pile_spacing_cm, 320));
    const ox = C.toReal(settings.origin_x, 0);
    const oy = C.toReal(settings.origin_y, 0);

    (piles || []).forEach((pile, idx) => {
      const cx = ox + idx * spacing;
      const yBot = oy;
      const d = cm2ms(C.toReal(pile.diameter_cm, 50));
      const l = cm2ms(C.toReal(pile.length_cm, 1000));
      const cov = cm2ms(C.toReal(pile.cover_cm, 5));
      const topProj = cm2ms(C.toReal(pile.top_proj_cm, 0));
      const botSet = cm2ms(C.toReal(pile.bot_setback_cm, 0));
      const topAnch = cm2ms(C.toReal(pile.top_anch_cm, 0));
      const longTot = cm2ms(C.toReal(pile.long_total_cm, 0));
      const barQty = C.toInt(pile.long_qty, 9);
      const barD = mm2ms(C.toReal(pile.long_diam_mm, 12));
      const zones = C.parseZones(pile.zones_str);
      const spiD = mm2ms(zones.length ? C.toReal(zones[0].diam, 6) : 6);
      const endTurns = String(pile.trans_end_turns) === '1';
      const scLong = C.parseScale(pile.scale_long, 25);
      const scSec = C.parseScale(pile.scale_sec, 20);
      const txtH = mm2ms(C.toReal(settings.text_h_mm, 2.2) * scLong);
      const txtSecH = mm2ms(C.toReal(settings.text_h_mm, 2.2) * scSec);

      const coreR = Math.max(d * 0.1, d / 2 - cov);
      const barRingR = Math.max(d * 0.05, coreR - spiD / 2 - barD / 2);
      const yTop = yBot + l;
      const yProj = yTop + topProj;
      const yBarBot = yBot + botSet;
      const yBarTop = longTot > 0 ? yBarBot + longTot : yTop + topAnch;
      const xL = cx - d / 2;
      const xR = cx + d / 2;
      const xCL = cx - coreR;
      const xCR = cx + coreR;
      const hatchCol = C.toInt(pile.hatch_color, 4);

      // Hormigon longitudinal
      addPoly([[xL, yBot], [xR, yBot], [xR, yTop], [xL, yTop]], true, lay('CONCRETE'), hatchCol);
      if (topProj > 0) {
        addPoly([[xL, yTop], [xL, yProj], [xR, yProj], [xR, yTop]], false, lay('PROJECTION'), null, 'DASHED');
        addLine(xL - d * 0.25, yProj, xR + d * 0.85, yProj, lay('PROJECTION'), null, 'DASHED');
      }

      // Eje
      addLine(cx, yBot - d * 0.3, cx, yProj + d * 0.3, lay('AXIS'), null, 'CENTER');

      // Barras longitudinales
      if (barQty > 0) {
        C.sectionBarAngles(pile, 'A', barQty).forEach((ang) => {
          const xb = cx + barRingR * Math.cos(ang * Math.PI / 180);
          addLine(xb, yBarBot, xb, yBarTop, lay('LONGBAR'));
        });
      }

      // Zonas transversales
      let yCur = yTop;
      zones.forEach((z, zIdx) => {
        const zLen = cm2ms(z.length);
        const zPitch = cm2ms(z.pitch);
        const zBottom = Math.max(yBot, yCur - zLen);
        if (zPitch > 0 && yCur - zBottom > 1e-4) {
          if (z.type === 'ESPIRAL') {
            const pts = endTurns ? [[xCL, yCur], [xCR, yCur]] : [[xCR, yCur]];
            let ys = yCur;
            let dir = -1;
            while (ys - zPitch * 0.5 > zBottom) {
              ys -= zPitch * 0.5;
              pts.push([dir === -1 ? xCL : xCR, ys]);
              dir = -dir;
            }
            pts.push([dir === -1 ? xCL : xCR, zBottom]);
            if (endTurns) pts.push([dir === -1 ? xCR : xCL, zBottom]);
            addPoly(pts, false, lay('SPIRAL'));
          } else {
            for (let ys = yCur; ys >= zBottom - 1e-4; ys -= zPitch) {
              addLine(xCL, ys, xCR, ys, lay('STIRRUP'));
            }
          }
        }
        if (zIdx < zones.length - 1) {
          addLine(xL - d * 0.12, zBottom, xR + d * 0.12, zBottom, lay('CUTLINE'), null, 'DASHDOT');
        }
        addText(xR + txtH * 3.5, (yCur + zBottom) / 2, txtH * 0.9,
          `${z.type} Ø${C.fmtNum(z.diam, 0)} c/${C.fmtNum(z.pitch, 0)} (L=${C.fmtLenCm(z.length, settings)})`,
          lay('TEXT'));
        yCur = zBottom;
      });

      // Cotas textuales / lineas de referencia
      addText(xL - txtH * 10, (yBot + yTop) / 2, txtH, `L=${C.fmtLenCm(pile.length_cm, settings)}`, lay('DIM'), null, 90);
      addText(cx - d * 0.4, yBot - txtH * 3.5, txtH, C.fmtDiamCm(pile.diameter_cm, settings), lay('DIM'));
      addText(xL - txtH * 2, yBot - txtH * 9, txtH * 1.1,
        `PILOTE ${pile.id} (${C.fmtDiamCm(pile.diameter_cm, settings)}) - CANT: ${pile.qty}`, lay('TEXT'));
      addText(xL - txtH * 2, yBot - txtH * 11, txtH * 0.85,
        `ESC. 1:${C.fmtNum(scLong, 0)} / ${pile.description || ''}`, lay('TEXT'));

      // Cortes A-A y B-B a la derecha
      const secX = cx + d / 2 + txtH * 24;
      const drawDxfSection = (tag, cySec) => {
        const isDiffB = tag === 'B' && String(pile.bb_diff_enabled) === '1';
        const sbq = isDiffB ? C.toInt(pile.bb_long_qty, barQty) : barQty;
        const sbd = mm2ms(isDiffB ? C.toReal(pile.bb_long_diam_mm, pile.long_diam_mm) : C.toReal(pile.long_diam_mm, 12));
        const depthCm = tag === 'B' ? C.toReal(pile.sec_bb_offset_cm, 500) : C.toReal(pile.sec_aa_offset_cm, 50);
        const z = C.zoneAtDepth(zones, depthCm) || { type: 'ESPIRAL', diam: 6, pitch: 15 };
        const sRing = Math.max(d * 0.05, coreR - mm2ms(z.diam) / 2 - sbd / 2);

        addCircle(secX, cySec, d / 2, lay('CONCRETE'), hatchCol);
        addCircle(secX, cySec, coreR, lay(z.type === 'ESPIRAL' ? 'SPIRAL' : 'STIRRUP'));
        addLine(secX - d * 0.6, cySec, secX + d * 0.6, cySec, lay('AXIS'), null, 'CENTER');
        addLine(secX, cySec - d * 0.6, secX, cySec + d * 0.6, lay('AXIS'), null, 'CENTER');

        if (sbq > 0) {
          C.sectionBarAngles(pile, tag, sbq).forEach((ang) => {
            const rad = ang * Math.PI / 180;
            addCircle(secX + sRing * Math.cos(rad), cySec + sRing * Math.sin(rad), sbd / 2, lay('LONGBAR'));
          });
        }
        addText(secX - d * 0.5, cySec - d * 0.5 - txtSecH * 2.5, txtSecH, `CORTE ${tag}-${tag} ESC. 1:${C.fmtNum(scSec, 0)}`, lay('TEXT'));
        addText(secX - d * 0.5, cySec - d * 0.5 - txtSecH * 4.2, txtSecH * 0.85,
          `${sbq}Ø${C.fmtNum(isDiffB ? pile.bb_long_diam_mm : pile.long_diam_mm, 0)} / ${z.type} Ø${C.fmtNum(z.diam, 0)} c/${C.fmtNum(z.pitch, 0)}`, lay('TEXT'));
      };

      if (String(pile.gen_sec_aa) !== '0') drawDxfSection('A', yTop - Math.min(l * 0.2, cm2ms(140)));
      if (String(pile.gen_sec_bb) !== '0') drawDxfSection('B', Math.max(yBot + d, yTop - Math.min(l * 0.2, cm2ms(140)) - Math.max(d * 2.8, cm2ms(200))));
    });

    push(0, 'ENDSEC');
    push(0, 'EOF');
    return out.join('\r\n') + '\r\n';
  }

  global.PGDxf = { exportDxf };
})(window);
