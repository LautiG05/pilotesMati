/* ==========================================================================
 * renderer.js - Renderizador SVG de alta precision para PilotesGen Web
 * Reproduce Vista Longitudinal (1:25), Cortes A-A / B-B (1:20), espiral
 * helicoidal continua / estribos, cotas, niveles, burbujas, cuadros y
 * Lamina completa con rotulo.
 * ========================================================================== */
(function (global) {
  'use strict';

  const C = global.PGCore;

  function esc(s) {
    return String(s === null || s === undefined ? '' : s)
      .replace(/&/g, '&amp;')
      .replace(/</g, '&lt;')
      .replace(/>/g, '&gt;')
      .replace(/"/g, '&quot;')
      .replace(/'/g, '&#39;');
  }

  function themePalette(theme) {
    if (theme === 'light') {
      return {
        bg: '#f8fafc',
        grid: '#e2e8f0',
        concreteStroke: '#0f172a',
        projStroke: '#475569',
        longBar: '#dc2626',
        spiral: '#15803d',
        stirrup: '#1d4ed8',
        separator: '#9333ea',
        dim: '#0369a1',
        text: '#0f172a',
        subText: '#475569',
        ref: '#0284c7',
        axis: '#64748b',
        cut: '#334155',
        frame: '#0f172a',
        boxBg: '#ffffff',
        bubbleBg: '#ffffff',
        revColor: '#dc2626',
        hatchOpacity: 0.28,
        sheetBg: '#ffffff',
        sheetDesk: '#e2e8f0'
      };
    }
    return {
      bg: '#0d131a',
      grid: '#18222e',
      concreteStroke: '#e2e8f0',
      projStroke: '#94a3b8',
      longBar: '#ff4d4f',
      spiral: '#34d399',
      stirrup: '#60a5fa',
      separator: '#d946ef',
      dim: '#facc15',
      text: '#f1f5f9',
      subText: '#94a3b8',
      ref: '#38bdf8',
      axis: '#64748b',
      cut: '#cbd5e1',
      frame: '#cbd5e1',
      boxBg: '#111923',
      bubbleBg: '#0d131a',
      revColor: '#ff4d4f',
      hatchOpacity: 0.42,
      sheetBg: '#0b1016',
      sheetDesk: '#070a0e'
    };
  }

  function hatchDefs(pile, pal) {
    const pid = String(pile.id || 'P1').replace(/[^a-zA-Z0-9_-]/g, '_');
    const col = C.aciToHex(pile.hatch_color);
    const pat = String(pile.hatch_pattern || 'SOLID').toUpperCase();
    const op = pal.hatchOpacity;
    if (pat === 'ANSI31') {
      return {
        defs: `<pattern id="h_${pid}" width="8" height="8" patternUnits="userSpaceOnUse" patternTransform="rotate(45)">
          <rect width="8" height="8" fill="${col}" fill-opacity="${(op * 0.3).toFixed(2)}"/>
          <line x1="0" y1="0" x2="0" y2="8" stroke="${col}" stroke-opacity="${Math.min(1, op + 0.35).toFixed(2)}" stroke-width="1.3"/>
        </pattern>`,
        fill: `url(#h_${pid})`
      };
    }
    if (pat === 'AR-CONC') {
      return {
        defs: `<pattern id="h_${pid}" width="18" height="18" patternUnits="userSpaceOnUse">
          <rect width="18" height="18" fill="${col}" fill-opacity="${(op * 0.35).toFixed(2)}"/>
          <polygon points="3,4 6,2 5,6" fill="none" stroke="${col}" stroke-opacity="0.7" stroke-width="0.6"/>
          <polygon points="12,11 16,12 13,15" fill="none" stroke="${col}" stroke-opacity="0.7" stroke-width="0.6"/>
          <circle cx="11" cy="5" r="0.8" fill="${col}" fill-opacity="0.75"/>
          <circle cx="5" cy="13" r="0.7" fill="${col}" fill-opacity="0.75"/>
          <circle cx="15" cy="6" r="0.6" fill="${col}" fill-opacity="0.75"/>
        </pattern>`,
        fill: `url(#h_${pid})`
      };
    }
    return { defs: '', fill: col };
  }

  /* Convierte un pilote en SVG posicionado en un grupo con ancho/alto conocidos.
     Trabajamos en unidades visuales limpias (px) donde se mantiene fidelidad
     exacta de proporciones de seccion, pasos de espiral, cotas y cortes. */
  function buildPileGroup(pile, settings, pal, options) {
    const opts = options || {};
    const compact = !!opts.compact;

    const dCm = Math.max(5, C.toReal(pile.diameter_cm, 50));
    const lCm = Math.max(50, C.toReal(pile.length_cm, 1000));
    const covCm = Math.max(0, C.toReal(pile.cover_cm, 5));
    const topProjCm = Math.max(0, C.toReal(pile.top_proj_cm, 0));
    const headProtCm = Math.max(0, C.toReal(pile.head_prot_cm, 0));
    const embedBotCm = Math.max(0, C.toReal(pile.embed_bot_cm, 0));
    const botSetCm = Math.max(0, C.toReal(pile.bot_setback_cm, 0));
    const topAnchCm = Math.max(0, C.toReal(pile.top_anch_cm, 0));
    const topHookCm = Math.max(0, C.toReal(pile.top_hook_cm, 0));
    const botHookCm = Math.max(0, C.toReal(pile.bot_anch_cm, 0));
    const longTotalCm = Math.max(0, C.toReal(pile.long_total_cm, 0));
    const barQty = Math.max(0, C.toInt(pile.long_qty, 9));
    const barDiamMm = Math.max(1, C.toReal(pile.long_diam_mm, 12));
    const barMark = C.toInt(pile.long_mark, 1);
    const zones = C.parseZones(pile.zones_str);
    const endTurns = String(pile.trans_end_turns) === '1';
    const spiralDiamMm = zones.length ? C.toReal(zones[0].diam, 6) : 6;
    const hatchOn = String(pile.hatch_enabled) !== '0';
    const hatchInfo = hatchDefs(pile, pal);
    const patIsSolid = String(pile.hatch_pattern || 'SOLID').toUpperCase() === 'SOLID';
    const fillOpacity = patIsSolid ? pal.hatchOpacity : 1.0;

    const genLong = String(pile.gen_long) !== '0';
    const genAA = String(pile.gen_sec_aa) !== '0';
    const genBB = String(pile.gen_sec_bb) !== '0';
    const genSepBox = String(pile.gen_sep_box) !== '0' && String(pile.sep_enabled) === '1';
    const genQtyBox = String(pile.gen_qty_box) !== '0';
    const genDims = String(pile.gen_dims) !== '0';
    const genRefs = String(pile.gen_refs) !== '0';

    const scLong = C.parseScale(pile.scale_long, 25);
    const scSec = C.parseScale(pile.scale_sec, 20);
    const vStart = C.toInt(pile.view_num_start, 1);

    // Escala visual vertical equilibrada (pilote 1200cm -> ~480px en modo individual)
    const refLenCm = opts.fixedLenCm ? opts.fixedLenCm : Math.max(lCm + topProjCm, 400);
    const targetH = compact ? 380 : 490;
    const sy = targetH / refLenCm;
    // Leve realce horizontal en pilotes muy esbeltos para lectura nitida de espiral y barras
    const sx = sy * (compact ? 1.55 : 1.85);

    const dPx = dCm * sx;
    const lPx = lCm * sy;
    const covPx = covCm * sx;
    const topProjPx = topProjCm * sy;
    const headProtPx = headProtCm * sy;
    const embedBotPx = embedBotCm * sy;
    const botSetPx = botSetCm * sy;
    const topAnchPx = topAnchCm * sy;
    const barDPx = (barDiamMm / 10) * sx;
    const spiDPx = (spiralDiamMm / 10) * sx;

    const coreR = Math.max(dPx * 0.1, dPx / 2 - covPx);
    const barRingR = Math.max(dPx * 0.05, coreR - spiDPx / 2 - barDPx / 2);

    const cx = compact ? 130 : 210;
    const yBase = compact ? 470 : 620;
    const yTop = yBase - lPx;
    const yProj = yTop - topProjPx;
    const yBarBot = yBase - botSetPx;
    const yBarTop = longTotalCm > 0 ? yBarBot - longTotalCm * sy : yTop - topAnchPx;
    const xL = cx - dPx / 2;
    const xR = cx + dPx / 2;
    const xCL = cx - coreR;
    const xCR = cx + coreR;

    const fontFamily = 'Segoe UI, Arial, sans-serif';
    const fs = compact ? 9.5 : 11;
    const parts = [];
    if (hatchOn && hatchInfo.defs) {
      parts.push(`<defs>${hatchInfo.defs}</defs>`);
    }

    const dragPrefix = compact ? 'sh_' : '';
    const textOffs = C.parseTextOffsets(pile.text_offsets);
    const wrapDrag = (key, innerHtml) => {
      const fullKey = dragPrefix + key;
      const o = textOffs[fullKey];
      const tr = (o && (Math.abs(o.dx) > 0.05 || Math.abs(o.dy) > 0.05))
        ? ` transform="translate(${o.dx.toFixed(1)}, ${o.dy.toFixed(1)})"`
        : '';
      return `<g class="pg-draggable" data-drag-key="${esc(fullKey)}" data-pile-id="${esc(pile.id)}"${tr}>${innerHtml}</g>`;
    };

    // Helpers SVG de cota y burbuja
    const dimArrow = (x1, y1, x2, y2, text, side, offset, dragKey) => {
      if (!genDims) return;
      const isVert = Math.abs(x1 - x2) < 0.01;
      if (isVert) {
        const xd = x1 + offset;
        const ym = (y1 + y2) / 2;
        const dir = offset < 0 ? -1 : 1;
        parts.push(`<g class="pg-dim" stroke="${pal.dim}" fill="${pal.dim}">`);
        parts.push(`<line x1="${x1}" y1="${y1}" x2="${xd + dir * 4}" y2="${y1}" stroke-width="0.65" stroke-opacity="0.7"/>`);
        parts.push(`<line x1="${x2}" y1="${y2}" x2="${xd + dir * 4}" y2="${y2}" stroke-width="0.65" stroke-opacity="0.7"/>`);
        parts.push(`<line x1="${xd}" y1="${y1}" x2="${xd}" y2="${y2}" stroke-width="0.9"/>`);
        parts.push(`<polygon points="${xd},${y1} ${xd - 2.3},${y1 + 5.5} ${xd + 2.3},${y1 + 5.5}"/>`);
        parts.push(`<polygon points="${xd},${y2} ${xd - 2.3},${y2 - 5.5} ${xd + 2.3},${y2 - 5.5}"/>`);
        const tx = side === 'L' ? xd - 5 : xd + 5;
        const lbl = `<text x="${tx}" y="${ym}" transform="rotate(-90 ${tx} ${ym})" text-anchor="middle" stroke="none" font-family="${fontFamily}" font-size="${fs - 1}" font-weight="600">${esc(text)}</text>`;
        parts.push(dragKey ? wrapDrag(dragKey, lbl) : lbl);
        parts.push(`</g>`);
      } else {
        const yd = y1 + offset;
        const xm = (x1 + x2) / 2;
        parts.push(`<g class="pg-dim" stroke="${pal.dim}" fill="${pal.dim}">`);
        parts.push(`<line x1="${x1}" y1="${y1}" x2="${x1}" y2="${yd + 4}" stroke-width="0.65" stroke-opacity="0.7"/>`);
        parts.push(`<line x1="${x2}" y1="${y2}" x2="${x2}" y2="${yd + 4}" stroke-width="0.65" stroke-opacity="0.7"/>`);
        parts.push(`<line x1="${x1}" y1="${yd}" x2="${x2}" y2="${yd}" stroke-width="0.9"/>`);
        parts.push(`<polygon points="${x1},${yd} ${x1 + 5.5},${yd - 2.3} ${x1 + 5.5},${yd + 2.3}"/>`);
        parts.push(`<polygon points="${x2},${yd} ${x2 - 5.5},${yd - 2.3} ${x2 - 5.5},${yd + 2.3}"/>`);
        const lbl = `<text x="${xm}" y="${yd - 4}" text-anchor="middle" stroke="none" font-family="${fontFamily}" font-size="${fs - 0.5}" font-weight="600">${esc(text)}</text>`;
        parts.push(dragKey ? wrapDrag(dragKey, lbl) : lbl);
        parts.push(`</g>`);
      }
    };

    const drawBubbleSvg = (bx, by, r, txt) =>
      `<circle cx="${bx}" cy="${by}" r="${r}" fill="${pal.bubbleBg}" stroke="${pal.ref}" stroke-width="1.1"/>` +
      `<text x="${bx}" y="${by + r * 0.36}" text-anchor="middle" fill="${pal.ref}" font-family="${fontFamily}" font-size="${Math.max(8, r * 1.05)}" font-weight="700">${esc(txt)}</text>`;

    const drawBubble = (bx, by, r, txt) => {
      parts.push(drawBubbleSvg(bx, by, r, txt));
    };

    const drawCallout = (ax, ay, ex, ey, label, markNum, dir, dragKey) => {
      if (!genRefs) return;
      const dSign = dir === 'L' ? -1 : 1;
      const endX = ex + dSign * 14;
      const inner = [];
      inner.push(`<polyline points="${ax},${ay} ${ex},${ey} ${endX},${ey}" fill="none" stroke="${pal.ref}" stroke-width="0.85"/>`);
      inner.push(`<circle cx="${ax}" cy="${ay}" r="2.1" fill="${pal.ref}"/>`);
      let tx = endX + dSign * 5;
      if (markNum !== null && markNum !== undefined && String(markNum) !== '') {
        const br = compact ? 7.5 : 9;
        const bx = endX + dSign * (br + 1);
        inner.push(drawBubbleSvg(bx, ey, br, markNum));
        tx = bx + dSign * (br + 5);
      }
      const anchor = dSign === 1 ? 'start' : 'end';
      inner.push(`<text x="${tx}" y="${ey + 3.5}" text-anchor="${anchor}" fill="${pal.text}" font-family="${fontFamily}" font-size="${fs - 0.5}" font-weight="600">${esc(label)}</text>`);
      parts.push(dragKey ? wrapDrag(dragKey, inner.join('')) : inner.join(''));
    };

    const drawDatum = (x, y, label, dragKey) => {
      if (!label) return;
      const s = compact ? 6 : 7.5;
      const inner =
        `<polygon points="${x},${y} ${x - s},${y - s} ${x + s},${y - s}" fill="none" stroke="${pal.ref}" stroke-width="0.95"/>` +
        `<line x1="${x - s - 4}" y1="${y}" x2="${x + s + 4}" y2="${y}" stroke="${pal.ref}" stroke-width="0.8"/>` +
        `<text x="${x + s + 5}" y="${y - 2}" fill="${pal.text}" font-family="${fontFamily}" font-size="${fs - 1}" font-weight="600">${esc(label)}</text>`;
      parts.push(dragKey ? wrapDrag(dragKey, inner) : inner);
    };

    const drawViewTitle = (x, y, num, title, scaleStr, dragKey) => {
      const r = compact ? 9 : 11;
      const lineLen = Math.max(85, title.length * (compact ? 5.6 : 6.6));
      const inner =
        drawBubbleSvg(x, y, r, num) +
        `<line x1="${x + r + 4}" y1="${y}" x2="${x + r + 4 + lineLen}" y2="${y}" stroke="${pal.text}" stroke-width="1"/>` +
        `<text x="${x + r + 6}" y="${y - 4}" fill="${pal.text}" font-family="${fontFamily}" font-size="${compact ? 9.5 : 11}" font-weight="700">${esc(title)}</text>` +
        `<text x="${x + r + 6}" y="${y + (compact ? 11 : 12.5)}" fill="${pal.subText}" font-family="${fontFamily}" font-size="${compact ? 8.5 : 9.5}">${esc(scaleStr)}</text>`;
      parts.push(dragKey ? wrapDrag(dragKey, inner) : inner);
    };

    const drawCutMarker = (yCut, letter) => {
      const ext = compact ? 22 : 30;
      const rad = compact ? 8 : 9.5;
      const lx = xL - ext;
      const rx = xR + ext;
      parts.push(`<line x1="${lx}" y1="${yCut}" x2="${rx}" y2="${yCut}" stroke="${pal.cut}" stroke-width="0.9" stroke-dasharray="8,3,2,3"/>`);
      // Izquierda
      parts.push(`<polygon points="${lx - 1},${yCut} ${lx - 1},${yCut - rad} ${lx + 6},${yCut}" fill="${pal.ref}"/>`);
      drawBubble(lx - rad, yCut, rad, letter);
      // Derecha
      parts.push(`<polygon points="${rx + 1},${yCut} ${rx + 1},${yCut - rad} ${rx - 6},${yCut}" fill="${pal.ref}"/>`);
      drawBubble(rx + rad, yCut, rad, letter);
    };

    let vNum = vStart;

    // 1. VISTA LONGITUDINAL
    if (genLong) {
      // Hormigon + hatch
      if (hatchOn) {
        parts.push(`<rect x="${xL}" y="${yTop}" width="${dPx}" height="${lPx}" fill="${hatchInfo.fill}" fill-opacity="${fillOpacity}"/>`);
      }
      parts.push(`<rect x="${xL}" y="${yTop}" width="${dPx}" height="${lPx}" fill="none" stroke="${pal.concreteStroke}" stroke-width="1.5"/>`);

      // Proyeccion superior
      if (topProjPx > 0) {
        parts.push(`<polyline points="${xL},${yTop} ${xL},${yProj} ${xR},${yProj} ${xR},${yTop}" fill="none" stroke="${pal.projStroke}" stroke-width="1.15" stroke-dasharray="6,4"/>`);
        parts.push(`<line x1="${xL - dPx * 0.28}" y1="${yProj}" x2="${xR + dPx * 0.75}" y2="${yProj}" stroke="${pal.projStroke}" stroke-width="0.9" stroke-dasharray="6,4"/>`);
        if (pile.top_proj_label && !compact) {
          parts.push(wrapDrag('proj_lbl', `<text x="${xR + 10}" y="${yProj + topProjPx * 0.48 + 3}" fill="${pal.subText}" font-family="${fontFamily}" font-size="${fs - 2}" font-style="italic">${esc(pile.top_proj_label)}</text>`));
        }
      }

      // Proteccion cabeza y empotramiento inferior
      if (headProtPx > 0) {
        parts.push(`<line x1="${xL}" y1="${yTop + headProtPx}" x2="${xR}" y2="${yTop + headProtPx}" stroke="${pal.projStroke}" stroke-width="0.9" stroke-dasharray="4,3"/>`);
      }
      if (embedBotPx > 0) {
        parts.push(`<line x1="${xL}" y1="${yBase - embedBotPx}" x2="${xR}" y2="${yBase - embedBotPx}" stroke="${pal.projStroke}" stroke-width="0.9" stroke-dasharray="4,3"/>`);
      }

      // Eje central
      parts.push(`<line x1="${cx}" y1="${yProj - 14}" x2="${cx}" y2="${yBase + 14}" stroke="${pal.axis}" stroke-width="0.8" stroke-dasharray="10,4,2,4"/>`);

      // Armaduras longitudinales proyectadas
      if (barQty > 0) {
        const angs = C.sectionBarAngles(pile, 'A', barQty);
        angs.forEach((ang) => {
          const rad = ang * Math.PI / 180;
          const xb = cx + barRingR * Math.cos(rad);
          parts.push(`<line x1="${xb.toFixed(2)}" y1="${yBarTop.toFixed(2)}" x2="${xb.toFixed(2)}" y2="${yBarBot.toFixed(2)}" stroke="${pal.longBar}" stroke-width="1.35" stroke-opacity="0.88"/>`);
        });
        if (topHookCm > 0) {
          const hk = topHookCm * sx * 0.7;
          parts.push(`<line x1="${cx - barRingR}" y1="${yBarTop}" x2="${cx - barRingR + hk}" y2="${yBarTop}" stroke="${pal.longBar}" stroke-width="1.5"/>`);
          parts.push(`<line x1="${cx + barRingR}" y1="${yBarTop}" x2="${cx + barRingR - hk}" y2="${yBarTop}" stroke="${pal.longBar}" stroke-width="1.5"/>`);
        }
        if (botHookCm > 0) {
          const hk = botHookCm * sx * 0.7;
          parts.push(`<line x1="${cx - barRingR}" y1="${yBarBot}" x2="${cx - barRingR + hk}" y2="${yBarBot}" stroke="${pal.longBar}" stroke-width="1.5"/>`);
          parts.push(`<line x1="${cx + barRingR}" y1="${yBarBot}" x2="${cx + barRingR - hk}" y2="${yBarBot}" stroke="${pal.longBar}" stroke-width="1.5"/>`);
        }
      }

      // Armadura transversal por tramos (espiral continua o estribos)
      let yCur = yTop;
      zones.forEach((z, idx) => {
        const zLenPx = Math.max(0, z.length * sy);
        const zBot = Math.min(yBase, yCur + zLenPx);
        const pitchPx = Math.max(3.6, z.pitch * sy);
        if (zLenPx > 0.5) {
          if (z.type === 'ESPIRAL') {
            const pts = [];
            if (endTurns) {
              pts.push(`${xCL.toFixed(2)},${yCur.toFixed(2)}`);
              pts.push(`${xCR.toFixed(2)},${yCur.toFixed(2)}`);
            } else {
              pts.push(`${xCR.toFixed(2)},${yCur.toFixed(2)}`);
            }
            let ys = yCur;
            let dir = -1;
            while (ys + pitchPx * 0.5 < zBot) {
              ys += pitchPx * 0.5;
              pts.push(`${(dir === -1 ? xCL : xCR).toFixed(2)},${ys.toFixed(2)}`);
              dir = -dir;
            }
            pts.push(`${(dir === -1 ? xCL : xCR).toFixed(2)},${zBot.toFixed(2)}`);
            if (endTurns) {
              pts.push(`${(dir === -1 ? xCR : xCL).toFixed(2)},${zBot.toFixed(2)}`);
            }
            parts.push(`<polyline points="${pts.join(' ')}" fill="none" stroke="${pal.spiral}" stroke-width="1.05"/>`);
          } else {
            let ys = yCur;
            while (ys <= zBot + 0.1) {
              parts.push(`<line x1="${xCL}" y1="${ys.toFixed(2)}" x2="${xCR}" y2="${ys.toFixed(2)}" stroke="${pal.stirrup}" stroke-width="1.05"/>`);
              ys += pitchPx;
            }
          }
        }
        // Divisor de tramo
        if (idx < zones.length - 1) {
          parts.push(`<line x1="${xL - 8}" y1="${zBot}" x2="${xR + 8}" y2="${zBot}" stroke="${pal.cut}" stroke-width="0.7" stroke-dasharray="3,2"/>`);
        }
        // Cota y llamada de tramo
        const zMid = (yCur + zBot) / 2;
        if (!compact) {
          const zLabel = idx === 0
            ? C.fmtLenCm(z.length, settings) + ' (MIN.)'
            : 'L=' + C.fmtLenCm(z.length, settings);
          dimArrow(xR, yCur, xR, zBot, zLabel, 'R', 28, `dim_zone_${idx}`);
          drawCallout(
            xR - dPx * 0.14, zMid,
            xR + 58, zMid,
            `${z.type} Ø${C.fmtNum(z.diam, 0)} c/${C.fmtNum(z.pitch, 0)}`,
            z.mark, 'R', `zone_call_${idx}`
          );
        }
        yCur = zBot;
      });

      // Indicadores de separadores
      if (String(pile.sep_enabled) === '1' && String(pile.sep_draw_marks) === '1') {
        const sepSpac = C.toReal(pile.sep_spacing_cm, 120);
        if (sepSpac > 0) {
          const sepPx = sepSpac * sy;
          const rSep = Math.max(2.2, covPx * 0.45);
          for (let ys = yTop + sepPx * 0.5; ys < yBarBot - sepPx * 0.25; ys += sepPx) {
            parts.push(`<circle cx="${xCL}" cy="${ys.toFixed(2)}" r="${rSep.toFixed(2)}" fill="none" stroke="${pal.separator}" stroke-width="1"/>`);
            parts.push(`<circle cx="${xCR}" cy="${ys.toFixed(2)}" r="${rSep.toFixed(2)}" fill="none" stroke="${pal.separator}" stroke-width="1"/>`);
          }
        }
      }

      // Llamada armadura longitudinal
      if (!compact && barQty > 0) {
        let yBarLbl = zones.length > 1
          ? Math.min(yBarBot - 22, yTop + zones[0].length * sy + 30)
          : (yBarTop + yBarBot) / 2;
        if (yBarLbl < yTop + 16) yBarLbl = (yTop + yBase) / 2;
        drawCallout(xR - dPx * 0.22, yBarLbl, xR + 58, yBarLbl, `${barQty}Ø${C.fmtNum(barDiamMm, 0)}`, barMark, 'R', 'long_call');
      }

      // Marcas de corte A-A y B-B
      if (genAA) {
        const offAA = Math.max(1, Math.min(lCm - 1, C.toReal(pile.sec_aa_offset_cm, 50)));
        drawCutMarker(yTop + offAA * sy, 'A');
      }
      if (genBB) {
        const offBB = Math.max(1, Math.min(lCm - 1, C.toReal(pile.sec_bb_offset_cm, lCm / 2)));
        drawCutMarker(yTop + offBB * sy, 'B');
      }

      // Cotas principales
      dimArrow(xL, yTop, xL, yBase, 'L=' + C.fmtLenCm(lCm, settings), 'L', compact ? -28 : -44, 'dim_len');
      if (topProjPx > 0) {
        dimArrow(xL, yProj, xL, yTop, C.fmtNum(topProjCm, 0), 'L', compact ? -28 : -44, 'dim_proj');
      }
      if (topAnchCm > 0 && topProjPx > 0 && !compact) {
        dimArrow(xR, yBarTop, xR, yTop, C.fmtNum(topAnchCm, 0), 'R', 28, 'dim_top_anch');
      }
      if (botSetCm > 0) {
        dimArrow(xR, yBarBot, xR, yBase, C.fmtNum(botSetCm, 0), 'R', compact ? 22 : 28, 'dim_bot_set');
      }
      if (headProtCm > 0 && !compact) {
        dimArrow(xL, yTop, xL, yTop + headProtPx, 'PC=' + C.fmtNum(headProtCm, 0), 'L', -68, 'dim_head_prot');
      }
      if (embedBotCm > 0 && !compact) {
        dimArrow(xL, yBase - embedBotPx, xL, yBase, 'EMP=' + C.fmtNum(embedBotCm, 0), 'L', -68, 'dim_embed_bot');
      }
      dimArrow(xL, yBase, xR, yBase, C.fmtDiamCm(dCm, settings), 'B', compact ? 22 : 30, 'dim_diam');

      // Niveles (NTN / elevaciones)
      const pref = String(pile.elev_prefix || '').trim();
      const fmtElev = (v) => {
        const s = String(v || '').trim();
        if (!s) return '';
        return pref ? `${pref} ${s}` : s;
      };
      if (!compact) {
        drawDatum(xR + 28, yTop, fmtElev(pile.elev_top), 'datum_top');
        drawDatum(xR + 28, yBase, fmtElev(pile.elev_bot), 'datum_bot');
        if (topProjCm > 0 && String(pile.elev_top || '').trim() !== '') {
          const eTop = C.toReal(pile.elev_top, NaN);
          if (isFinite(eTop)) {
            const pVal = String(pile.elev_unit_mode || 'M').toUpperCase() === 'CM'
              ? C.fmtNum(eTop + topProjCm, 0)
              : (eTop + topProjCm / 100).toFixed(2);
            drawDatum(xR + 28, yProj, fmtElev(pVal), 'datum_proj');
          }
        }
      }

      // Revision opcional (Δ1)
      const revTag = String(pile.revision_tag || '').trim();
      if (revTag) {
        const rx = compact ? xR + 45 : xR + 150;
        const ry = Math.max(46, yProj - 14);
        let revHtml =
          `<polygon points="${rx},${ry - 13} ${rx - 12},${ry + 8} ${rx + 12},${ry + 8}" fill="none" stroke="${pal.revColor}" stroke-width="1.6"/>` +
          `<text x="${rx}" y="${ry + 4.5}" text-anchor="middle" fill="${pal.revColor}" font-family="${fontFamily}" font-size="10" font-weight="700">${esc(revTag)}</text>`;
        if (pile.revision_note && !compact) {
          revHtml += `<text x="${rx + 18}" y="${ry + 3}" fill="${pal.revColor}" font-family="${fontFamily}" font-size="${fs - 1.5}" font-weight="600">${esc(pile.revision_note)}</text>`;
        }
        parts.push(wrapDrag('rev_tag', revHtml));
      }

      // Titulo vista longitudinal
      drawViewTitle(
        compact ? 22 : xL - 60,
        yBase + (compact ? 62 : 76),
        vNum++,
        compact ? `PILOTE ${pile.id} (${C.fmtDiamCm(dCm, settings)})` : `VISTA LONGITUDINAL - PILOTES ${pile.id} (${C.fmtDiamCm(dCm, settings)})`,
        `ESC. 1:${C.fmtNum(scLong, 0)}`,
        'title_long'
      );
    }

    // 2. CUADRO DE SEPARADORES (arriba)
    if (genSepBox && !compact) {
      const bx = 42;
      const by = Math.max(20, Math.min(72, yProj - 98));
      const bw = 278;
      const bh = 64;
      const perLvl = pile.sep_per_level || '4';
      const spacM = (C.toReal(pile.sep_spacing_cm, 120) / 100).toFixed(2);
      const perPile = pile.sep_per_pile || '-';
      const sDiam = pile.sep_diam_cm ? `${pile.sep_diam_cm} cm` : '-';
      const sMark = String(pile.sep_mark || '').trim();
      const sNote = String(pile.sep_note || 'SEPARADORES').trim();
      parts.push(wrapDrag('sep_box',
        `<rect x="${bx}" y="${by}" width="${bw}" height="${bh}" fill="${pal.boxBg}" stroke="${pal.frame}" stroke-width="1"/>` +
        `<text x="${bx + 10}" y="${by + 18}" fill="${pal.text}" font-family="${fontFamily}" font-size="10.5" font-weight="600">- ${esc(perLvl)} ${esc(sNote)} CADA ${esc(spacM)} m.</text>` +
        `<text x="${bx + 10}" y="${by + 36}" fill="${pal.text}" font-family="${fontFamily}" font-size="10.5" font-weight="600">- ${esc(perPile)} ${esc(sNote)} POR PILOTE.</text>` +
        `<text x="${bx + 10}" y="${by + 54}" fill="${pal.subText}" font-family="${fontFamily}" font-size="10">- DIM./REF.: ${esc(sDiam)}${sMark ? ' (' + esc(sMark) + ')' : ''}</text>`
      ));
    }

    // 3. CUADRO DE CANTIDAD
    if (genQtyBox) {
      const qx = compact ? 155 : xR + 90;
      const qy = yBase + (compact ? 6 : 8);
      const qw = compact ? 112 : 142;
      const qh = compact ? 26 : 32;
      parts.push(wrapDrag('qty_box',
        `<rect x="${qx}" y="${qy}" width="${qw}" height="${qh}" fill="${pal.boxBg}" stroke="${pal.frame}" stroke-width="1.2"/>` +
        `<text x="${qx + qw / 2}" y="${qy + qh / 2 + 4}" text-anchor="middle" fill="${pal.text}" font-family="${fontFamily}" font-size="${compact ? 10 : 12.5}" font-weight="700">CANTIDAD: ${esc(pile.qty || '1')}</text>`
      ));
    }

    // 4. CORTES TRANSVERSALES A-A y B-B
    const drawSection = (secTag, sxCenter, syCenter) => {
      const secR = compact ? 38 : Math.min(82, Math.max(58, dCm * 1.18));
      const ratioCore = Math.max(0.2, (dCm - 2 * covCm) / dCm);
      const sCoreR = secR * ratioCore;
      const isDiffB = secTag === 'B' && String(pile.bb_diff_enabled) === '1';
      const sBarQty = isDiffB ? Math.max(0, C.toInt(pile.bb_long_qty, barQty)) : barQty;
      const sBarDiamMm = isDiffB ? Math.max(1, C.toReal(pile.bb_long_diam_mm, barDiamMm)) : barDiamMm;
      const sBarMark = isDiffB ? C.toInt(pile.bb_long_mark, 1) : barMark;
      const sExQty = isDiffB ? Math.max(0, C.toInt(pile.bb_extra_qty, 0)) : 0;
      const sExDiamMm = isDiffB ? Math.max(0, C.toReal(pile.bb_extra_diam_mm, 0)) : 0;
      const sExMark = isDiffB ? C.toInt(pile.bb_extra_mark, 4) : 4;

      const depthCm = secTag === 'B'
        ? C.toReal(pile.sec_bb_offset_cm, lCm / 2)
        : C.toReal(pile.sec_aa_offset_cm, 50);
      const zone = C.zoneAtDepth(zones, depthCm) || { type: 'ESPIRAL', diam: 6, pitch: 15, mark: 2 };
      const pxPerCmSec = (secR * 2) / dCm;
      const sBarR = Math.max(2.0, (sBarDiamMm / 20) * pxPerCmSec);
      const sRingR = Math.max(secR * 0.15, sCoreR - (zone.diam / 20) * pxPerCmSec - sBarR);

      // Hormigon + hatch
      if (hatchOn) {
        parts.push(`<circle cx="${sxCenter}" cy="${syCenter}" r="${secR}" fill="${hatchInfo.fill}" fill-opacity="${fillOpacity}"/>`);
      }
      parts.push(`<circle cx="${sxCenter}" cy="${syCenter}" r="${secR}" fill="none" stroke="${pal.concreteStroke}" stroke-width="1.5"/>`);

      // Ejes
      parts.push(`<line x1="${sxCenter - secR - 12}" y1="${syCenter}" x2="${sxCenter + secR + 12}" y2="${syCenter}" stroke="${pal.axis}" stroke-width="0.7" stroke-dasharray="6,3,1.5,3"/>`);
      parts.push(`<line x1="${sxCenter}" y1="${syCenter - secR - 12}" x2="${sxCenter}" y2="${syCenter + secR + 12}" stroke="${pal.axis}" stroke-width="0.7" stroke-dasharray="6,3,1.5,3"/>`);

      // Anillo transversal
      const ringCol = zone.type === 'ESPIRAL' ? pal.spiral : pal.stirrup;
      parts.push(`<circle cx="${sxCenter}" cy="${syCenter}" r="${sCoreR}" fill="none" stroke="${ringCol}" stroke-width="1.5"/>`);

      // Barras principales (y-up a SVG y-down: by = cy - r*sin(ang))
      if (sBarQty > 0) {
        const angs = C.sectionBarAngles(pile, secTag, sBarQty);
        angs.forEach((ang) => {
          const rad = ang * Math.PI / 180;
          const bx = sxCenter + sRingR * Math.cos(rad);
          const by = syCenter - sRingR * Math.sin(rad);
          parts.push(`<circle cx="${bx.toFixed(2)}" cy="${by.toFixed(2)}" r="${Math.max(2.4, sBarR).toFixed(2)}" fill="${pal.longBar}" stroke="${pal.concreteStroke}" stroke-width="0.4"/>`);
        });
      }

      // Barras adicionales opcionales en Corte B-B
      if (sExQty > 0 && sExDiamMm > 0) {
        const eR = Math.max(2.0, (sExDiamMm / 20) * pxPerCmSec);
        const eRingR = Math.max(secR * 0.1, sRingR - sBarR - eR - 1);
        const eAngs = C.uniformAngles(sExQty);
        eAngs.forEach((ang) => {
          const rad = (ang + 180 / sExQty) * Math.PI / 180;
          const bx = sxCenter + eRingR * Math.cos(rad);
          const by = syCenter - eRingR * Math.sin(rad);
          parts.push(`<circle cx="${bx.toFixed(2)}" cy="${by.toFixed(2)}" r="${Math.max(2.1, eR).toFixed(2)}" fill="${pal.ref}" stroke="${pal.concreteStroke}" stroke-width="0.4"/>`);
        });
      }

      // Cotas verticales izquierdas
      if (!compact) {
        const coreDCm = Math.max(0, dCm - 2 * covCm);
        const transWord = zone.type === 'ESPIRAL' ? 'Espiral ' : 'Estribo ';
        dimArrow(sxCenter, syCenter - sCoreR, sxCenter, syCenter + sCoreR, transWord + C.fmtDiamCm(coreDCm, settings), 'L', -secR - 22, `dim_sec_${secTag}_core`);
        dimArrow(sxCenter, syCenter - secR, sxCenter, syCenter + secR, C.fmtDiamCm(dCm, settings), 'L', -secR - 46, `dim_sec_${secTag}_diam`);

        // Llamadas
        drawCallout(
          sxCenter + sCoreR * 0.25, syCenter - sCoreR * 0.96,
          sxCenter + secR * 0.55, syCenter - secR - 22,
          `${zone.type} Ø${C.fmtNum(zone.diam, 0)} c/${C.fmtNum(zone.pitch, 0)}`,
          zone.mark, 'R', `sec_${secTag}_trans`
        );
        if (sBarQty > 0) {
          const radA = 10 * Math.PI / 180;
          drawCallout(
            sxCenter + sRingR * Math.cos(radA), syCenter - sRingR * Math.sin(radA),
            sxCenter + secR + 24, syCenter - sRingR * Math.sin(radA),
            `${sBarQty}Ø${C.fmtNum(sBarDiamMm, 0)}`,
            sBarMark, 'R', `sec_${secTag}_long`
          );
        }
        if (sExQty > 0 && sExDiamMm > 0) {
          drawCallout(
            sxCenter + sRingR * 0.45, syCenter + sRingR * 0.45,
            sxCenter + secR + 24, syCenter + secR * 0.65,
            `${sExQty}Ø${C.fmtNum(sExDiamMm, 0)} (adic.)`,
            sExMark, 'R', `sec_${secTag}_extra`
          );
        }
      } else {
        parts.push(wrapDrag(`sec_${secTag}_lbl`, `<text x="${sxCenter}" y="${syCenter + secR + 14}" text-anchor="middle" fill="${pal.subText}" font-family="${fontFamily}" font-size="8.5">${secTag}-${secTag}: ${sBarQty}Ø${C.fmtNum(sBarDiamMm, 0)}</text>`));
      }

      if (!compact) {
        drawViewTitle(
          sxCenter - secR - 6,
          syCenter + secR + 36,
          vNum++,
          `CORTE ${secTag}-${secTag}`,
          `ESC. 1:${C.fmtNum(scSec, 0)}`,
          `sec_${secTag}_title`
        );
      }
    };

    const secX = compact ? 226 : 590;
    if (genAA) drawSection('A', secX, compact ? 220 : 210);
    if (genBB) drawSection('B', secX, compact ? 360 : 475);

    const width = compact ? 290 : 880;
    const height = compact ? 555 : 735;

    return { svg: parts.join('\n'), width, height };
  }

  function renderSinglePile(pile, settings, opts) {
    const options = opts || {};
    const pal = themePalette(options.theme || 'dark');
    const res = buildPileGroup(pile, settings, pal, { compact: false });
    const showGrid = options.showGrid !== false;

    const gridDef = showGrid ? `
      <defs>
        <pattern id="pg_grid_sm" width="20" height="20" patternUnits="userSpaceOnUse">
          <path d="M 20 0 L 0 0 0 20" fill="none" stroke="${pal.grid}" stroke-width="0.6"/>
        </pattern>
        <pattern id="pg_grid_lg" width="100" height="100" patternUnits="userSpaceOnUse">
          <rect width="100" height="100" fill="url(#pg_grid_sm)"/>
          <path d="M 100 0 L 0 0 0 100" fill="none" stroke="${pal.grid}" stroke-width="1.2"/>
        </pattern>
      </defs>
      <rect width="${res.width}" height="${res.height}" fill="url(#pg_grid_lg)"/>
    ` : '';

    return `<svg id="pg-main-svg" xmlns="http://www.w3.org/2000/svg" width="${res.width}" height="${res.height}" viewBox="0 0 ${res.width} ${res.height}">
      <rect width="${res.width}" height="${res.height}" fill="${pal.bg}"/>
      ${gridDef}
      ${res.svg}
    </svg>`;
  }

  function renderSheet(piles, settings, opts) {
    const options = opts || {};
    const pal = themePalette(options.theme || 'dark');
    const selectedId = options.selectedId || '';
    const fontFamily = 'Segoe UI, Arial, sans-serif';

    const list = piles || [];
    const paper = C.paperSizeMm(settings);
    const ml = C.toReal(settings.margin_left_mm, 20);
    const mr = C.toReal(settings.margin_right_mm, 10);
    const mt = C.toReal(settings.margin_top_mm, 10);
    const mb = C.toReal(settings.margin_bottom_mm, 10);
    const addTb = String(settings.add_titleblock) === '1';
    const tbW = addTb ? C.toReal(settings.titleblock_w_mm, 105) : 0;

    // Ancho/alto en px manteniendo proporcion real de la lamina ISO
    const colW = 290;
    const cols = Math.max(1, list.length);
    const contentW = cols * colW + 40;
    const contentH = 590;
    const tbPx = addTb ? Math.max(190, Math.round(tbW * 2.2)) : 0;
    const mPadL = Math.max(24, Math.round(ml * 1.4));
    const mPadR = Math.max(16, Math.round(mr * 1.4));
    const mPadT = Math.max(16, Math.round(mt * 1.4));
    const mPadB = Math.max(16, Math.round(mb * 1.4));

    const innerW = contentW + tbPx;
    const innerH = contentH;
    const totalW = innerW + mPadL + mPadR;
    const totalH = innerH + mPadT + mPadB;

    const maxLenCm = list.reduce((acc, p) => Math.max(acc, C.toReal(p.length_cm, 0) + C.toReal(p.top_proj_cm, 0)), 600);

    const items = [];
    // Fondo escritorio + hoja
    items.push(`<rect width="${totalW}" height="${totalH}" fill="${pal.sheetDesk}"/>`);
    items.push(`<rect x="6" y="6" width="${totalW - 12}" height="${totalH - 12}" fill="${pal.sheetBg}" stroke="${pal.frame}" stroke-width="1.4"/>`);
    // Marco util
    items.push(`<rect x="${mPadL}" y="${mPadT}" width="${innerW}" height="${innerH}" fill="none" stroke="${pal.frame}" stroke-width="1.8"/>`);

    // Columnas por tipologia
    list.forEach((p, idx) => {
      const gx = mPadL + 20 + idx * colW;
      const gy = mPadT + 14;
      const isSel = String(p.id).toUpperCase() === String(selectedId).toUpperCase();
      const g = buildPileGroup(p, settings, pal, { compact: true, fixedLenCm: maxLenCm });
      const selStroke = isSel ? pal.ref : pal.grid;
      const selWidth = isSel ? 2.2 : 0.9;
      items.push(`<g class="pg-sheet-pile" data-pile-id="${esc(p.id)}" transform="translate(${gx}, ${gy})" style="cursor:pointer">`);
      items.push(`<rect x="2" y="2" width="${colW - 6}" height="${innerH - 28}" rx="4" fill="${isSel ? pal.ref : 'transparent'}" fill-opacity="${isSel ? 0.05 : 0}" stroke="${selStroke}" stroke-width="${selWidth}"/>`);
      items.push(g.svg);
      // Epigrafe de columna
      items.push(`<line x1="12" y1="${innerH - 64}" x2="${colW - 14}" y2="${innerH - 64}" stroke="${pal.grid}" stroke-width="1"/>`);
      items.push(`<text x="${colW / 2}" y="${innerH - 46}" text-anchor="middle" fill="${pal.text}" font-family="${fontFamily}" font-size="11.5" font-weight="700">${esc(p.id)} · Ø${esc(p.diameter_cm)} · L=${esc(p.length_cm)}cm</text>`);
      items.push(`<text x="${colW / 2}" y="${innerH - 32}" text-anchor="middle" fill="${pal.subText}" font-family="${fontFamily}" font-size="9.5">${esc(p.description || '')}</text>`);
      items.push(`</g>`);
    });

    // Rotulo derecho opcional
    if (addTb) {
      const tx = mPadL + contentW;
      const ty = mPadT;
      items.push(`<line x1="${tx}" y1="${ty}" x2="${tx}" y2="${ty + innerH}" stroke="${pal.frame}" stroke-width="1.6"/>`);
      const pad = 16;
      const cx = tx + tbPx / 2;
      const totalPiles = list.reduce((acc, p) => acc + Math.max(0, C.toInt(p.qty, 0)), 0);

      items.push(`<text x="${cx}" y="${ty + 34}" text-anchor="middle" fill="${pal.ref}" font-family="${fontFamily}" font-size="11" font-weight="700">PILOTESGEN WEB</text>`);
      items.push(`<line x1="${tx + 12}" y1="${ty + 46}" x2="${tx + tbPx - 12}" y2="${ty + 46}" stroke="${pal.grid}" stroke-width="1"/>`);

      items.push(`<text x="${tx + pad}" y="${ty + 72}" fill="${pal.subText}" font-family="${fontFamily}" font-size="8.5">OBRA / PROYECTO</text>`);
      items.push(`<text x="${tx + pad}" y="${ty + 90}" fill="${pal.text}" font-family="${fontFamily}" font-size="10.5" font-weight="700">${esc((settings.proj_name || '').slice(0, 28))}</text>`);
      items.push(`<text x="${tx + pad}" y="${ty + 106}" fill="${pal.subText}" font-family="${fontFamily}" font-size="9">${esc((settings.proj_name || '').slice(28, 56))}</text>`);

      items.push(`<line x1="${tx + 12}" y1="${ty + 122}" x2="${tx + tbPx - 12}" y2="${ty + 122}" stroke="${pal.grid}" stroke-width="1"/>`);
      items.push(`<text x="${tx + pad}" y="${ty + 146}" fill="${pal.subText}" font-family="${fontFamily}" font-size="8.5">PLANO</text>`);
      items.push(`<text x="${tx + pad}" y="${ty + 165}" fill="${pal.text}" font-family="${fontFamily}" font-size="12" font-weight="700">${esc(settings.proj_sub || 'DETALLE PILOTES')}</text>`);

      items.push(`<line x1="${tx + 12}" y1="${ty + 184}" x2="${tx + tbPx - 12}" y2="${ty + 184}" stroke="${pal.grid}" stroke-width="1"/>`);
      items.push(`<text x="${tx + pad}" y="${ty + 210}" fill="${pal.subText}" font-family="${fontFamily}" font-size="8.5">RESUMEN</text>`);
      items.push(`<text x="${tx + pad}" y="${ty + 228}" fill="${pal.text}" font-family="${fontFamily}" font-size="10.5">Tipologías: ${list.length}</text>`);
      items.push(`<text x="${tx + pad}" y="${ty + 246}" fill="${pal.text}" font-family="${fontFamily}" font-size="10.5">Total pilotes: ${totalPiles}</text>`);
      items.push(`<text x="${tx + pad}" y="${ty + 264}" fill="${pal.text}" font-family="${fontFamily}" font-size="10.5">Formato: ${esc(settings.paper_format || 'A1')} (${paper.w}×${paper.h}mm)</text>`);
      items.push(`<text x="${tx + pad}" y="${ty + 282}" fill="${pal.text}" font-family="${fontFamily}" font-size="10.5">Escalas: ${esc(settings.scale_long_def || '1:25')} / ${esc(settings.scale_sec_def || '1:20')}</text>`);

      items.push(`<line x1="${tx + 12}" y1="${ty + 306}" x2="${tx + tbPx - 12}" y2="${ty + 306}" stroke="${pal.grid}" stroke-width="1"/>`);
      items.push(`<text x="${tx + pad}" y="${ty + 332}" fill="${pal.subText}" font-family="${fontFamily}" font-size="8.5">NOTAS</text>`);
      const notes = String(settings.proj_notes || '');
      const chunks = notes.match(/.{1,30}(\s|$)/g) || [notes];
      chunks.slice(0, 4).forEach((ln, i) => {
        items.push(`<text x="${tx + pad}" y="${ty + 350 + i * 15}" fill="${pal.subText}" font-family="${fontFamily}" font-size="8.5">${esc(ln.trim())}</text>`);
      });

      // Pie de rotulo
      const py = ty + innerH - 110;
      items.push(`<line x1="${tx}" y1="${py}" x2="${tx + tbPx}" y2="${py}" stroke="${pal.frame}" stroke-width="1.2"/>`);
      items.push(`<text x="${tx + pad}" y="${py + 26}" fill="${pal.subText}" font-family="${fontFamily}" font-size="8.5">TRABAJO N°</text>`);
      items.push(`<text x="${tx + pad}" y="${py + 46}" fill="${pal.text}" font-family="${fontFamily}" font-size="14" font-weight="700">${esc(settings.proj_num || '—')}</text>`);
      items.push(`<text x="${tx + pad}" y="${py + 72}" fill="${pal.subText}" font-family="${fontFamily}" font-size="8.5">AUTOR</text>`);
      items.push(`<text x="${tx + pad}" y="${py + 90}" fill="${pal.text}" font-family="${fontFamily}" font-size="11" font-weight="600">${esc(settings.proj_author || '—')}</text>`);
      items.push(`<text x="${tx + tbPx - pad}" y="${py + 26}" text-anchor="end" fill="${pal.subText}" font-family="${fontFamily}" font-size="8.5">LAMINA</text>`);
      items.push(`<text x="${tx + tbPx - pad}" y="${py + 48}" text-anchor="end" fill="${pal.ref}" font-family="${fontFamily}" font-size="15" font-weight="700">${esc((settings.proj_sheet_pref || '02-E') + '01')}</text>`);
    }

    return `<svg id="pg-main-svg" xmlns="http://www.w3.org/2000/svg" width="${totalW}" height="${totalH}" viewBox="0 0 ${totalW} ${totalH}">
      ${items.join('\n')}
    </svg>`;
  }

  global.PGRenderer = {
    renderSinglePile,
    renderSheet
  };
})(window);
