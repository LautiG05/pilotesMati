;;; ==========================================================================
;;; pg_geometry.lsp - Motor geometrico 1:1 para Model Space
;;; Genera Vista Longitudinal, Corte A-A, Corte B-B, armaduras longitudinales,
;;; espirales continuas / estribos por tramos, separadores y hatches por tipologia.
;;; Todo se crea mediante entmakex (rapido, independiente de idioma y OSNAP).
;;; ==========================================================================

;;; --- Primitivas DXF limpias y etiquetadas con XData ---

(defun pg:mk-line (p1 p2 lay color pileId role key / ent)
  (setq ent
    (entmakex
      (append
        (list '(0 . "LINE")
              '(100 . "AcDbEntity")
              (cons 8 lay))
        (if color (list (cons 62 color)) nil)
        (list '(100 . "AcDbLine")
              (cons 10 (pg:pt3 (car p1) (cadr p1) 0.0))
              (cons 11 (pg:pt3 (car p2) (cadr p2) 0.0)))
      )
    )
  )
  (if ent (pg:tag-entity ent pileId role key p1))
  ent
)

(defun pg:mk-lwpoly (pts closed width lay color lt pileId role key / dxf ent)
  (setq dxf
    (append
      (list '(0 . "LWPOLYLINE")
            '(100 . "AcDbEntity")
            (cons 8 lay))
      (if color (list (cons 62 color)) nil)
      (if lt (list (cons 6 lt)) nil)
      (list '(100 . "AcDbPolyline")
            (cons 90 (length pts))
            (cons 70 (if closed 1 0))
            (cons 43 (if width (float width) 0.0)))
    )
  )
  (foreach p pts
    (setq dxf (append dxf (list (cons 10 (list (float (car p)) (float (cadr p)))))))
  )
  (setq ent (entmakex dxf))
  (if (and ent pts) (pg:tag-entity ent pileId role key (car pts)))
  ent
)

(defun pg:mk-circle (center rad lay color pileId role key / ent)
  (setq ent
    (entmakex
      (append
        (list '(0 . "CIRCLE")
              '(100 . "AcDbEntity")
              (cons 8 lay))
        (if color (list (cons 62 color)) nil)
        (list '(100 . "AcDbCircle")
              (cons 10 (pg:pt3 (car center) (cadr center) 0.0))
              (cons 40 (float rad)))
      )
    )
  )
  (if ent (pg:tag-entity ent pileId role key center))
  ent
)

;;; Circulo relleno (DONUT) exacto mediante LWPOLYLINE cerrada con ancho constante = diametro
(defun pg:mk-solid-bar (center diam lay color pileId role key / r ent)
  (setq r (* 0.25 (float diam)))
  (setq ent
    (entmakex
      (append
        (list '(0 . "LWPOLYLINE")
              '(100 . "AcDbEntity")
              (cons 8 lay))
        (if color (list (cons 62 color)) nil)
        (list '(100 . "AcDbPolyline")
              '(90 . 2)
              '(70 . 1)
              (cons 43 (* 0.5 (float diam)))
              (cons 10 (list (- (car center) r) (cadr center)))
              '(42 . 1.0)
              (cons 10 (list (+ (car center) r) (cadr center)))
              '(42 . 1.0))
      )
    )
  )
  (if ent (pg:tag-entity ent pileId role key center))
  ent
)

(defun pg:mk-solid-tri (p1 p2 p3 lay color pileId role key / ent)
  (setq ent
    (entmakex
      (append
        (list '(0 . "SOLID")
              '(100 . "AcDbEntity")
              (cons 8 lay))
        (if color (list (cons 62 color)) nil)
        (list '(100 . "AcDbTrace")
              (cons 10 (pg:pt3 (car p1) (cadr p1) 0.0))
              (cons 11 (pg:pt3 (car p2) (cadr p2) 0.0))
              (cons 12 (pg:pt3 (car p3) (cadr p3) 0.0))
              (cons 13 (pg:pt3 (car p3) (cadr p3) 0.0)))
      )
    )
  )
  (if ent (pg:tag-entity ent pileId role key p1))
  ent
)

;;; Crea hatch solid o de patron a partir de un contorno cerrado (entidad LWPOLYLINE o CIRCLE)
(defun pg:mk-hatch (boundaryEnt patternName scaleVal lay color pileId role key / ms obj ht)
  (if (and boundaryEnt (not (vl-catch-all-error-p boundaryEnt)))
    (progn
      (setq ms (vla-get-ModelSpace (pg:doc)))
      (setq ht (vl-catch-all-apply
                 'vla-AddHatch
                 (list ms acHatchPatternTypePreDefined patternName :vlax-false)))
      (if (not (vl-catch-all-error-p ht))
        (progn
          (vl-catch-all-apply 'vla-put-Layer (list ht lay))
          (if color (vl-catch-all-apply 'vla-put-Color (list ht color)))
          (if (/= (strcase patternName) "SOLID")
            (vl-catch-all-apply 'vla-put-PatternScale (list ht (float scaleVal)))
          )
          (vl-catch-all-apply
            'vla-AppendOuterLoop
            (list ht (vlax-make-variant
                       (vlax-safearray-fill
                         (vlax-make-safearray vlax-vbObject '(0 . 0))
                         (list (vlax-ename->vla-object boundaryEnt))))))
          (vl-catch-all-apply 'vla-Evaluate (list ht))
          (pg:tag-entity (vlax-vla-object->ename ht) pileId role key '(0.0 0.0))
          (vlax-vla-object->ename ht)
        )
        nil
      )
    )
    nil
  )
)

;;; --- Resolucion de zona transversal correspondiente a una profundidad ---

(defun pg:zone-at-depth (zones depthCm / cur z len)
  (setq cur 0.0)
  (if (null zones)
    nil
    (progn
      (setq z (car zones))
      (foreach item zones
        (setq len (pg:aget 'length item 0.0))
        (if (and (>= depthCm (- cur 0.01)) (<= depthCm (+ cur len 0.01)))
          (setq z item)
        )
        (setq cur (+ cur len))
      )
      z
    )
  )
)

;;; --- Calculo de angulos de barras longitudinales para A-A o B-B ---

(defun pg:section-bar-angles (pile secTag barQty / mode rawStr angs)
  (setq mode (strcase (pg:aget 'long_sec_mode pile "UNIFORME")))
  (if (= mode "MANUAL")
    (progn
      (setq rawStr
        (if (= (strcase secTag) "B")
          (pg:aget 'long_angles_bb pile "")
          (pg:aget 'long_angles_aa pile "")
        )
      )
      (if (and (= (strcase secTag) "B") (= (pg:str-trim rawStr) ""))
        (setq rawStr (pg:aget 'long_angles_aa pile ""))
      )
      (setq angs (pg:parse-angles rawStr))
      (if (and angs (= (length angs) barQty))
        angs
        (pg:uniform-angles barQty)
      )
    )
    (pg:uniform-angles barQty)
  )
)

;;; --- Calculo del layout interno de una tipologia (en unidades de Model Space) ---
;;; Devuelve alist con todas las coordenadas clave y bounding boxes de vistas.

(defun pg:compute-pile-metrics (pile settings origin /
                                ox oy dCm lCm covCm topProjCm headProtCm embedBotCm
                                botSetbackCm topAnchCm topHookCm botAnchCm longTotalCm
                                barDiamMm barQty spiralDiamMm zones
                                scLong scSec d l cov topProj headProt embedBot
                                botSetback topAnch topHook botAnch barD spiralD
                                coreD coreR barRingR cx yBot yTop yProjTop yBarBot yBarTop
                                txtLongH txtSecH gapSec secX secY_AA secY_BB
                                secRadAA secSpan)
  (setq ox (float (car origin)))
  (setq oy (float (cadr origin)))

  (setq dCm          (pg:to-real (pg:aget 'diameter_cm pile "50") 50.0))
  (setq lCm          (pg:to-real (pg:aget 'length_cm pile "1000") 1000.0))
  (setq covCm        (pg:to-real (pg:aget 'cover_cm pile "5") 5.0))
  (setq topProjCm    (pg:to-real (pg:aget 'top_proj_cm pile "80") 80.0))
  (setq headProtCm   (pg:to-real (pg:aget 'head_prot_cm pile "0") 0.0))
  (setq embedBotCm   (pg:to-real (pg:aget 'embed_bot_cm pile "0") 0.0))
  (setq botSetbackCm (pg:to-real (pg:aget 'bot_setback_cm pile "60") 60.0))
  (setq topAnchCm    (pg:to-real (pg:aget 'top_anch_cm pile "60") 60.0))
  (setq topHookCm    (pg:to-real (pg:aget 'top_hook_cm pile "0") 0.0))
  (setq botAnchCm    (pg:to-real (pg:aget 'bot_anch_cm pile "0") 0.0))
  (setq longTotalCm  (pg:to-real (pg:aget 'long_total_cm pile "0") 0.0))
  (setq barQty       (pg:to-int  (pg:aget 'long_qty pile "9") 9))
  (setq barDiamMm    (pg:to-real (pg:aget 'long_diam_mm pile "12") 12.0))
  (setq zones        (pg:str->zones (pg:aget 'zones_str pile "")))
  (setq spiralDiamMm (if zones (pg:aget 'diam (car zones) 6.0) 6.0))

  (setq scLong (pg:parse-scale (pg:aget 'scale_long pile "1:25") 25.0))
  (setq scSec  (pg:parse-scale (pg:aget 'scale_sec  pile "1:20") 20.0))

  ;; Convertir a unidades de Model Space (1:1 real)
  (setq d          (pg:cm->ms dCm settings))
  (setq l          (pg:cm->ms lCm settings))
  (setq cov        (pg:cm->ms covCm settings))
  (setq topProj    (pg:cm->ms topProjCm settings))
  (setq headProt   (pg:cm->ms headProtCm settings))
  (setq embedBot   (pg:cm->ms embedBotCm settings))
  (setq botSetback (pg:cm->ms botSetbackCm settings))
  (setq topAnch    (pg:cm->ms topAnchCm settings))
  (setq topHook    (pg:cm->ms topHookCm settings))
  (setq botAnch    (pg:cm->ms botAnchCm settings))
  (setq barD       (pg:mm->ms barDiamMm settings))
  (setq spiralD    (pg:mm->ms spiralDiamMm settings))

  (setq coreD    (pg:max-val (* 0.1 d) (- d (* 2.0 cov))))
  (setq coreR    (* 0.5 coreD))
  (setq barRingR (pg:max-val (* 0.05 d) (- coreR (* 0.5 spiralD) (* 0.5 barD))))

  ;; Coordenadas principales de la Vista Longitudinal
  (setq cx       ox)
  (setq yBot     oy)
  (setq yTop     (+ yBot l))
  (setq yProjTop (+ yTop topProj))
  (setq yBarBot  (+ yBot botSetback))
  (setq yBarTop
    (if (> longTotalCm 0.0)
      (+ yBarBot (pg:cm->ms longTotalCm settings))
      (+ yTop topAnch)
    )
  )

  ;; Alturas de texto en Model Space (derivadas de altura papel mm * escala)
  (setq txtLongH (pg:mm->ms (* (pg:to-real (pg:aget 'text_h_mm settings "2.2") 2.2) scLong) settings))
  (setq txtSecH  (pg:mm->ms (* (pg:to-real (pg:aget 'text_h_mm settings "2.2") 2.2) scSec)  settings))

  ;; Posicion limpia de Cortes A-A y B-B a la derecha de la Vista Longitudinal
  ;; Espacio horizontal generoso para cotas derechas + llamadas de armadura
  (setq secRadAA (* 0.5 d))
  (setq gapSec   (+ (* 22.0 txtLongH) (* 8.0 txtSecH) secRadAA))
  (setq secX     (+ cx (* 0.5 d) gapSec))
  (setq secSpan  (+ d (* 12.0 txtSecH)))
  (setq secY_AA  (- yTop (pg:min-val (* 0.15 l) (pg:cm->ms 140.0 settings))))
  (setq secY_BB  (- secY_AA (pg:max-val secSpan (pg:cm->ms 200.0 settings))))
  ;; Asegurar que Corte B-B quede sobre la base del pilote en pilotes cortos
  (if (< (- secY_BB secRadAA) yBot)
    (progn
      (setq secY_BB (+ yBot secRadAA (* 4.0 txtSecH)))
      (setq secY_AA (+ secY_BB (pg:max-val secSpan (pg:cm->ms 165.0 settings))))
    )
  )

  (list
    (cons 'cx cx) (cons 'yBot yBot) (cons 'yTop yTop) (cons 'yProjTop yProjTop)
    (cons 'yBarBot yBarBot) (cons 'yBarTop yBarTop)
    (cons 'd d) (cons 'l l) (cons 'cov cov) (cons 'topProj topProj)
    (cons 'headProt headProt) (cons 'embedBot embedBot)
    (cons 'botSetback botSetback) (cons 'topAnch topAnch)
    (cons 'topHook topHook) (cons 'botAnch botAnch)
    (cons 'barD barD) (cons 'spiralD spiralD)
    (cons 'coreD coreD) (cons 'coreR coreR) (cons 'barRingR barRingR)
    (cons 'dCm dCm) (cons 'lCm lCm) (cons 'covCm covCm)
    (cons 'topProjCm topProjCm) (cons 'headProtCm headProtCm)
    (cons 'embedBotCm embedBotCm) (cons 'botSetbackCm botSetbackCm)
    (cons 'topAnchCm topAnchCm)
    (cons 'barQty barQty) (cons 'barDiamMm barDiamMm) (cons 'spiralDiamMm spiralDiamMm)
    (cons 'zones zones)
    (cons 'scLong scLong) (cons 'scSec scSec)
    (cons 'txtLongH txtLongH) (cons 'txtSecH txtSecH)
    (cons 'secX secX) (cons 'secY_AA secY_AA) (cons 'secY_BB secY_BB)
    ;; Bounding boxes aproximados para Viewports y empaquetado sin solapes
    (cons 'long_bb (list
                     (- cx (* 0.5 d) (* 16.0 txtLongH))
                     (- yBot (* 16.0 txtLongH))
                     (+ cx (* 0.5 d) (* 20.0 txtLongH))
                     (+ yProjTop (* 14.0 txtLongH))))
    (cons 'aa_bb   (list
                     (- secX secRadAA (* 10.0 txtSecH))
                     (- secY_AA secRadAA (* 10.0 txtSecH))
                     (+ secX secRadAA (* 14.0 txtSecH))
                     (+ secY_AA secRadAA (* 8.0 txtSecH))))
    (cons 'bb_bb   (list
                     (- secX secRadAA (* 10.0 txtSecH))
                     (- secY_BB secRadAA (* 10.0 txtSecH))
                     (+ secX secRadAA (* 14.0 txtSecH))
                     (+ secY_BB secRadAA (* 8.0 txtSecH))))
  )
)

;;; --- Dibujo de Vista Longitudinal ---

(defun pg:draw-longitudinal (pile settings m /
                             pileId cx yBot yTop yProjTop yBarBot yBarTop
                             d l cov coreR barRingR barD topProj headProt embedBot
                             topHook botHook zones endTurns barQty hatchOn hatchCol hatchPat
                             layConc layHatch layProj layBar laySpi layStr laySep layAxis layCut
                             xL xR xCoreL xCoreR concEnt projEnt
                             yCur zIdx z zType zDiam zPitch zLen zBottom zLay
                             pts yStep dir nSteps i
                             sepOn sepDraw sepSpac ySep angs xOffs xBar
                             secAAoff secBBoff yCutAA yCutBB)
  (setq pileId   (pg:aget 'id pile "P1"))
  (setq cx       (pg:aget 'cx m 0.0))
  (setq yBot     (pg:aget 'yBot m 0.0))
  (setq yTop     (pg:aget 'yTop m 0.0))
  (setq yProjTop (pg:aget 'yProjTop m 0.0))
  (setq yBarBot  (pg:aget 'yBarBot m 0.0))
  (setq yBarTop  (pg:aget 'yBarTop m 0.0))
  (setq d        (pg:aget 'd m 50.0))
  (setq l        (pg:aget 'l m 1000.0))
  (setq cov      (pg:aget 'cov m 5.0))
  (setq coreR    (pg:aget 'coreR m 20.0))
  (setq barRingR (pg:aget 'barRingR m 19.0))
  (setq barD     (pg:aget 'barD m 1.2))
  (setq topProj  (pg:aget 'topProj m 0.0))
  (setq headProt (pg:aget 'headProt m 0.0))
  (setq embedBot (pg:aget 'embedBot m 0.0))
  (setq topHook  (pg:aget 'topHook m 0.0))
  (setq botHook  (pg:aget 'botAnch m 0.0))
  (setq zones    (pg:aget 'zones m nil))
  (setq endTurns (= (pg:aget 'trans_end_turns pile "1") "1"))
  (setq barQty   (pg:aget 'barQty m 0))
  (setq hatchOn  (= (pg:aget 'hatch_enabled pile "1") "1"))
  (setq hatchCol (pg:to-int (pg:aget 'hatch_color pile "4") 4))
  (setq hatchPat (pg:aget 'hatch_pattern pile "SOLID"))

  (setq layConc  (pg:ensure-layer 'CONCRETE settings))
  (setq layHatch (pg:ensure-layer 'HATCH settings))
  (setq layProj  (pg:ensure-layer 'PROJECTION settings))
  (setq layBar   (pg:ensure-layer 'LONGBAR settings))
  (setq laySpi   (pg:ensure-layer 'SPIRAL settings))
  (setq layStr   (pg:ensure-layer 'STIRRUP settings))
  (setq laySep   (pg:ensure-layer 'SEPARATOR settings))
  (setq layAxis  (pg:ensure-layer 'AXIS settings))
  (setq layCut   (pg:ensure-layer 'CUTLINE settings))

  (setq xL (- cx (* 0.5 d)))
  (setq xR (+ cx (* 0.5 d)))
  (setq xCoreL (- cx coreR))
  (setq xCoreR (+ cx coreR))

  ;; 1. Contorno exterior de hormigon + Hatch de color por tipologia
  (setq concEnt
    (pg:mk-lwpoly
      (list (list xL yBot) (list xR yBot) (list xR yTop) (list xL yTop))
      T 0.0 layConc nil nil pileId "CONCRETE" "LONG_OUTLINE"
    )
  )
  (if hatchOn
    (pg:mk-hatch
      concEnt
      hatchPat
      (if (= (strcase hatchPat) "SOLID") 1.0 (* 0.4 d))
      layHatch
      hatchCol
      pileId "HATCH" "LONG_HATCH"
    )
  )
  ;; Redibujar contorno por encima visualmente (re-entmake o dejar orden)
  (pg:mk-lwpoly
    (list (list xL yBot) (list xR yBot) (list xR yTop) (list xL yTop))
    T 0.0 layConc nil nil pileId "CONCRETE" "LONG_BORDER"
  )

  ;; 2. Proyeccion superior (viga anillo / cabezal / fuste / tabique)
  (if (> topProj 0.0)
    (progn
      (pg:mk-lwpoly
        (list (list xL yTop) (list xL yProjTop) (list xR yProjTop) (list xR yTop))
        nil 0.0 layProj nil "DASHED" pileId "PROJECTION" "TOP_PROJ"
      )
      ;; Linea superior de nivel de proyeccion ligeramente extendida
      (pg:mk-line
        (list (- xL (* 0.25 d)) yProjTop)
        (list (+ xR (* 0.85 d)) yProjTop)
        layProj nil pileId "PROJECTION" "TOP_PROJ_LINE"
      )
    )
  )

  ;; 3. Proteccion de cabeza (si corresponde)
  (if (> headProt 0.0)
    (pg:mk-line
      (list xL (- yTop headProt))
      (list xR (- yTop headProt))
      layProj nil pileId "PROJECTION" "HEAD_PROT_LINE"
    )
  )

  ;; 4. Empotramiento inferior (si corresponde)
  (if (> embedBot 0.0)
    (pg:mk-line
      (list xL (+ yBot embedBot))
      (list xR (+ yBot embedBot))
      layProj nil pileId "PROJECTION" "EMBED_BOT_LINE"
    )
  )

  ;; 5. Eje central
  (pg:mk-line
    (list cx (- yBot (* 0.30 d)))
    (list cx (+ yProjTop (* 0.30 d)))
    layAxis nil pileId "AXIS" "LONG_AXIS"
  )

  ;; 6. Armaduras longitudinales proyectadas en alzado
  (if (> barQty 0)
    (progn
      (setq angs (pg:section-bar-angles pile "A" barQty))
      (setq xOffs nil)
      ;; Recolectamos posiciones unicas en X proyectadas desde la seccion circular
      (foreach ang angs
        (setq xBar (+ cx (* barRingR (cos (pg:deg->rad ang)))))
        (setq xOffs (cons xBar xOffs))
      )
      ;; Siempre dibujar al menos las 2 barras extremas con claridad + interiores
      (setq i 0)
      (foreach xb xOffs
        (setq i (1+ i))
        (pg:mk-line
          (list xb yBarBot)
          (list xb yBarTop)
          layBar nil pileId "LONGBAR" (strcat "LBAR_" (itoa i))
        )
      )
      ;; Ganchos / dobleces superiores si topHook > 0
      (if (> topHook 0.0)
        (progn
          (pg:mk-line
            (list (- cx barRingR) yBarTop)
            (list (- cx barRingR (- topHook)) yBarTop)
            layBar nil pileId "LONGBAR" "LBAR_HOOK_TL"
          )
          (pg:mk-line
            (list (+ cx barRingR) yBarTop)
            (list (+ cx barRingR topHook) yBarTop)
            layBar nil pileId "LONGBAR" "LBAR_HOOK_TR"
          )
        )
      )
      ;; Ganchos / dobleces inferiores si botHook > 0
      (if (> botHook 0.0)
        (progn
          (pg:mk-line
            (list (- cx barRingR) yBarBot)
            (list (- cx barRingR (- botHook)) yBarBot)
            layBar nil pileId "LONGBAR" "LBAR_HOOK_BL"
          )
          (pg:mk-line
            (list (+ cx barRingR) yBarBot)
            (list (+ cx barRingR botHook) yBarBot)
            layBar nil pileId "LONGBAR" "LBAR_HOOK_BR"
          )
        )
      )
    )
  )

  ;; 7. Armadura transversal por tramos (Espiral continua o Estribos)
  (setq yCur yTop zIdx 1)
  (foreach z zones
    (setq zType  (strcase (pg:aget 'type z "ESPIRAL")))
    (setq zPitch (pg:cm->ms (pg:to-real (pg:aget 'pitch z 15.0) 15.0) settings))
    (setq zLen   (pg:cm->ms (pg:to-real (pg:aget 'length z 100.0) 100.0) settings))
    (setq zBottom (pg:max-val yBot (- yCur zLen)))
    (setq zLay   (if (= zType "ESPIRAL") laySpi layStr))

    (if (and (> zPitch 0.0) (> (- yCur zBottom) 1e-4))
      (if (= zType "ESPIRAL")
        ;; Espiral continua: trayectoria helicoidal proyectada en zigzag continuo
        (progn
          (setq pts nil)
          (if endTurns
            (setq pts (list (list xCoreL yCur) (list xCoreR yCur)))
            (setq pts (list (list xCoreR yCur)))
          )
          (setq yStep yCur dir -1)
          (while (> (- yStep (* 0.5 zPitch)) zBottom)
            (setq yStep (- yStep (* 0.5 zPitch)))
            (if (< yStep zBottom) (setq yStep zBottom))
            (setq pts (append pts (list (list (if (= dir -1) xCoreL xCoreR) yStep))))
            (setq dir (- dir))
          )
          ;; Ultima llegada exacta al extremo inferior del tramo
          (if (> (abs (- (cadr (last pts)) zBottom)) 1e-4)
            (setq pts (append pts (list (list (if (= dir -1) xCoreL xCoreR) zBottom))))
          )
          (if endTurns
            (setq pts (append pts (list (list (if (= dir -1) xCoreR xCoreL) zBottom))))
          )
          (pg:mk-lwpoly pts nil 0.0 zLay nil nil pileId "SPIRAL" (strcat "ZONE_" (itoa zIdx)))
        )
        ;; Estribos horizontales discretos
        (progn
          (setq yStep yCur i 1)
          (while (>= yStep (- zBottom 1e-4))
            (pg:mk-line
              (list xCoreL yStep)
              (list xCoreR yStep)
              zLay nil pileId "STIRRUP" (strcat "Z" (itoa zIdx) "_S" (itoa i))
            )
            (setq yStep (- yStep zPitch))
            (setq i (1+ i))
          )
        )
      )
    )
    ;; Separador visual horizontal en cambio de tramo
    (if (< zIdx (length zones))
      (pg:mk-line
        (list (- xL (* 0.12 d)) zBottom)
        (list (+ xR (* 0.12 d)) zBottom)
        layCut nil pileId "CUTLINE" (strcat "ZDIV_" (itoa zIdx))
      )
    )
    (setq yCur zBottom)
    (setq zIdx (1+ zIdx))
  )

  ;; 8. Indicadores de separadores a lo largo de la armadura
  (setq sepOn (= (pg:aget 'sep_enabled pile "1") "1"))
  (setq sepDraw (= (pg:aget 'sep_draw_marks pile "1") "1"))
  (if (and sepOn sepDraw)
    (progn
      (setq sepSpac (pg:cm->ms (pg:to-real (pg:aget 'sep_spacing_cm pile "120") 120.0) settings))
      (if (> sepSpac 0.0)
        (progn
          (setq ySep (- yTop (* 0.5 sepSpac)) i 1)
          (while (> ySep (+ yBarBot (* 0.25 sepSpac)))
            (pg:mk-circle (list xCoreL ySep) (* 0.5 cov) laySep nil pileId "SEPARATOR" (strcat "SEPL_" (itoa i)))
            (pg:mk-circle (list xCoreR ySep) (* 0.5 cov) laySep nil pileId "SEPARATOR" (strcat "SEPR_" (itoa i)))
            (setq ySep (- ySep sepSpac))
            (setq i (1+ i))
          )
        )
      )
    )
  )

  ;; 9. Lineas de corte A-A y B-B en Vista Longitudinal
  (if (= (pg:aget 'gen_sec_aa pile "1") "1")
    (progn
      (setq secAAoff (pg:clamp (pg:to-real (pg:aget 'sec_aa_offset_cm pile "50") 50.0) 1.0 (pg:aget 'lCm m 1000.0)))
      (setq yCutAA (- yTop (pg:cm->ms secAAoff settings)))
      (pg:draw-cut-marker cx yCutAA d "A" settings pileId "CUT_AA" (pg:aget 'scLong m 25.0))
    )
  )
  (if (= (pg:aget 'gen_sec_bb pile "1") "1")
    (progn
      (setq secBBoff (pg:clamp (pg:to-real (pg:aget 'sec_bb_offset_cm pile "500") 500.0) 1.0 (pg:aget 'lCm m 1000.0)))
      (setq yCutBB (- yTop (pg:cm->ms secBBoff settings)))
      (pg:draw-cut-marker cx yCutBB d "B" settings pileId "CUT_BB" (pg:aget 'scLong m 25.0))
    )
  )
  T
)

;;; Dibuja linea de corte con burbujas circulares y flechas triangulares (estilo PDF)
(defun pg:draw-cut-marker (cx y d letter settings pileId key scLong /
                           layCut layRef layTxt txtStyle txtH ext rad xL xR)
  (setq layCut   (pg:ensure-layer 'CUTLINE settings))
  (setq layRef   (pg:ensure-layer 'REF settings))
  (setq layTxt   (pg:ensure-layer 'TEXT settings))
  (setq txtStyle (pg:ensure-text-style settings))
  (if (or (null scLong) (<= scLong 0.0))
    (setq scLong (pg:parse-scale (pg:aget 'scale_long_def settings "1:25") 25.0))
  )
  (setq txtH     (pg:mm->ms (* 1.9 scLong) settings))
  (setq ext      (* 0.65 d))
  (setq rad      (* 0.85 txtH))
  (setq xL       (- cx (* 0.5 d) ext))
  (setq xR       (+ cx (* 0.5 d) ext))

  ;; Linea de corte dashdot
  (pg:mk-lwpoly (list (list xL y) (list xR y)) nil 0.0 layCut nil "DASHDOT" pileId "CUTLINE" (strcat key "_LINE"))

  ;; Burbuja izquierda + flecha hacia arriba/corte
  (pg:mk-circle (list (- xL rad) y) rad layRef nil pileId "CUTLINE" (strcat key "_CL"))
  (pg:mk-solid-tri
    (list (- xL (* 0.15 rad)) y)
    (list (- xL (* 0.15 rad)) (+ y (* 0.85 rad)))
    (list (+ xL (* 0.45 rad)) y)
    layRef nil pileId "CUTLINE" (strcat key "_TL")
  )
  (pg:mk-text-simple (list (- xL rad) y) letter txtH 0.0 "MC" layTxt txtStyle pileId "CUTLINE" (strcat key "_TXTL"))

  ;; Burbuja derecha + flecha hacia corte
  (pg:mk-circle (list (+ xR rad) y) rad layRef nil pileId "CUTLINE" (strcat key "_CR"))
  (pg:mk-solid-tri
    (list (+ xR (* 0.15 rad)) y)
    (list (+ xR (* 0.15 rad)) (+ y (* 0.85 rad)))
    (list (- xR (* 0.45 rad)) y)
    layRef nil pileId "CUTLINE" (strcat key "_TR")
  )
  (pg:mk-text-simple (list (+ xR rad) y) letter txtH 0.0 "MC" layTxt txtStyle pileId "CUTLINE" (strcat key "_TXTR"))
)

;;; --- Dibujo de Corte Transversal (A-A o B-B) ---

(defun pg:draw-section (pile settings m secTag centerPt /
                        pileId cx cy d r coreR barRingR barD
                        barQty barDiamMm barMark extraQty extraDiamMm extraMark
                        depthCm zone zType zDiam zPitch zMark
                        hatchOn hatchCol hatchPat
                        layConc layHatch laySpi layStr layBar layAxis
                        concEnt angs i ang bx by extraAngs)
  (setq pileId   (pg:aget 'id pile "P1"))
  (setq cx       (car centerPt))
  (setq cy       (cadr centerPt))
  (setq d        (pg:aget 'd m 50.0))
  (setq r        (* 0.5 d))
  (setq coreR    (pg:aget 'coreR m 20.0))
  (setq hatchOn  (= (pg:aget 'hatch_enabled pile "1") "1"))
  (setq hatchCol (pg:to-int (pg:aget 'hatch_color pile "4") 4))
  (setq hatchPat (pg:aget 'hatch_pattern pile "SOLID"))

  (setq layConc  (pg:ensure-layer 'CONCRETE settings))
  (setq layHatch (pg:ensure-layer 'HATCH settings))
  (setq laySpi   (pg:ensure-layer 'SPIRAL settings))
  (setq layStr   (pg:ensure-layer 'STIRRUP settings))
  (setq layBar   (pg:ensure-layer 'LONGBAR settings))
  (setq layAxis  (pg:ensure-layer 'AXIS settings))

  ;; Determinar configuracion de barras (B-B puede ser independiente de A-A)
  (if (and (= (strcase secTag) "B") (= (pg:aget 'bb_diff_enabled pile "0") "1"))
    (progn
      (setq barQty      (pg:to-int  (pg:aget 'bb_long_qty pile "9") 9))
      (setq barDiamMm   (pg:to-real (pg:aget 'bb_long_diam_mm pile "12") 12.0))
      (setq barMark     (pg:to-int  (pg:aget 'bb_long_mark pile "1") 1))
      (setq extraQty    (pg:to-int  (pg:aget 'bb_extra_qty pile "0") 0))
      (setq extraDiamMm (pg:to-real (pg:aget 'bb_extra_diam_mm pile "12") 12.0))
      (setq extraMark   (pg:to-int  (pg:aget 'bb_extra_mark pile "4") 4))
    )
    (progn
      (setq barQty      (pg:aget 'barQty m 9))
      (setq barDiamMm   (pg:aget 'barDiamMm m 12.0))
      (setq barMark     (pg:to-int (pg:aget 'long_mark pile "1") 1))
      (setq extraQty    0)
      (setq extraDiamMm 0.0)
      (setq extraMark   4)
    )
  )

  ;; Resolver zona transversal segun profundidad de corte A-A o B-B
  (setq depthCm
    (if (= (strcase secTag) "B")
      (pg:to-real (pg:aget 'sec_bb_offset_cm pile "500") 500.0)
      (pg:to-real (pg:aget 'sec_aa_offset_cm pile "50") 50.0)
    )
  )
  (setq zone   (pg:zone-at-depth (pg:aget 'zones m nil) depthCm))
  (setq zType  (if zone (strcase (pg:aget 'type zone "ESPIRAL")) "ESPIRAL"))
  (setq zDiam  (if zone (pg:aget 'diam zone 6.0) 6.0))
  (setq zPitch (if zone (pg:aget 'pitch zone 15.0) 15.0))
  (setq zMark  (if zone (pg:aget 'mark zone 2) 2))

  (setq barD     (pg:mm->ms barDiamMm settings))
  (setq barRingR (pg:max-val (* 0.05 d) (- coreR (* 0.5 (pg:mm->ms zDiam settings)) (* 0.5 barD))))

  ;; 1. Circulo exterior de hormigon + hatch por tipologia
  (setq concEnt (pg:mk-circle centerPt r layConc nil pileId "CONCRETE" (strcat "SEC_" secTag "_OUT")))
  (if hatchOn
    (pg:mk-hatch
      concEnt
      hatchPat
      (if (= (strcase hatchPat) "SOLID") 1.0 (* 0.35 d))
      layHatch
      hatchCol
      pileId "HATCH" (strcat "SEC_" secTag "_HATCH")
    )
  )
  (pg:mk-circle centerPt r layConc nil pileId "CONCRETE" (strcat "SEC_" secTag "_BORDER"))

  ;; 2. Ejes ortogonales sutiles
  (pg:mk-line (list (- cx (* 1.12 r)) cy) (list (+ cx (* 1.12 r)) cy) layAxis nil pileId "AXIS" (strcat "SEC_" secTag "_AXH"))
  (pg:mk-line (list cx (- cy (* 1.12 r))) (list cx (+ cy (* 1.12 r))) layAxis nil pileId "AXIS" (strcat "SEC_" secTag "_AXV"))

  ;; 3. Circulo de armadura transversal (espiral / estribo)
  (pg:mk-circle
    centerPt coreR
    (if (= zType "ESPIRAL") laySpi layStr)
    nil pileId (if (= zType "ESPIRAL") "SPIRAL" "STIRRUP")
    (strcat "SEC_" secTag "_TRANS")
  )

  ;; 4. Barras longitudinales principales distribuidas en el perimetro
  (if (> barQty 0)
    (progn
      (setq angs (pg:section-bar-angles pile secTag barQty))
      (setq i 1)
      (foreach ang angs
        (setq bx (+ cx (* barRingR (cos (pg:deg->rad ang)))))
        (setq by (+ cy (* barRingR (sin (pg:deg->rad ang)))))
        (pg:mk-solid-bar (list bx by) barD layBar nil pileId "LONGBAR" (strcat "SEC_" secTag "_BAR_" (itoa i)))
        (setq i (1+ i))
      )
    )
  )

  ;; 5. Barras adicionales opcionales en Corte B-B (si fueron configuradas)
  (if (and (> extraQty 0) (> extraDiamMm 0.0))
    (progn
      (setq extraAngs (pg:uniform-angles extraQty))
      (setq i 1)
      (foreach ang extraAngs
        ;; Desfasadas medio paso para no superponer visualmente con las principales
        (setq ang (+ ang (/ 180.0 (float extraQty))))
        (setq bx (+ cx (* (- barRingR (* 0.5 barD) (* 0.5 (pg:mm->ms extraDiamMm settings))) (cos (pg:deg->rad ang)))))
        (setq by (+ cy (* (- barRingR (* 0.5 barD) (* 0.5 (pg:mm->ms extraDiamMm settings))) (sin (pg:deg->rad ang)))))
        (pg:mk-solid-bar (list bx by) (pg:mm->ms extraDiamMm settings) layBar nil pileId "LONGBAR" (strcat "SEC_" secTag "_EX_" (itoa i)))
        (setq i (1+ i))
      )
    )
  )

  ;; Devolver informacion util para las cotas y llamadas de la seccion
  (list
    (cons 'barQty barQty)
    (cons 'barDiamMm barDiamMm)
    (cons 'barMark barMark)
    (cons 'extraQty extraQty)
    (cons 'extraDiamMm extraDiamMm)
    (cons 'extraMark extraMark)
    (cons 'zType zType)
    (cons 'zDiam zDiam)
    (cons 'zPitch zPitch)
    (cons 'zMark zMark)
    (cons 'barRingR barRingR)
  )
)

;;; --- Auxiliar de texto simple (usado por pg_geometry y pg_dims) ---

(defun pg:mk-text-simple (pt str h rot just lay style pileId role key / hCode vCode dxf ent)
  (setq hCode 0 vCode 0)
  (cond
    ((= just "MC") (setq hCode 1 vCode 2))
    ((= just "ML") (setq hCode 0 vCode 2))
    ((= just "MR") (setq hCode 2 vCode 2))
    ((= just "BC") (setq hCode 1 vCode 1))
    ((= just "TC") (setq hCode 1 vCode 3))
    ((= just "BL") (setq hCode 0 vCode 1))
    ((= just "TL") (setq hCode 0 vCode 3))
    (T (setq hCode 0 vCode 0))
  )
  (setq dxf
    (list
      '(0 . "TEXT")
      '(100 . "AcDbEntity")
      (cons 8 lay)
      '(100 . "AcDbText")
      (cons 10 (pg:pt3 (car pt) (cadr pt) 0.0))
      (cons 40 (float h))
      (cons 1 (pg:to-str str))
      (cons 50 (pg:deg->rad (if rot rot 0.0)))
      (cons 7 style)
      (cons 72 hCode)
      (cons 11 (pg:pt3 (car pt) (cadr pt) 0.0))
      '(100 . "AcDbText")
      (cons 73 vCode)
    )
  )
  (setq ent (entmakex dxf))
  (if ent (pg:tag-entity ent pileId role key pt))
  ent
)

;;; --- Funcion maestra: genera o actualiza parametricamente una tipologia ---

(defun pg:generate-pile (pile settings customOrigin /
                         id exists offs origin m secAAInfo secBBInfo
                         keepOffs vStart)
  (setq id (strcase (pg:str-trim (pg:aget 'id pile "P1"))))
  (setq keepOffs (= (pg:aget 'keep_manual_offs settings "1") "1"))

  ;; Capturar desplazamientos manuales previos si el pilote ya existia
  (setq exists (pg:get-pile-entities id))
  (if (and exists keepOffs)
    (progn
      (setq offs (pg:capture-manual-offsets id))
      (if offs (pg:save-offsets id offs))
    )
    (setq offs (if keepOffs (pg:load-offsets id) nil))
  )

  ;; Borrar unicamente las entidades de ESTA tipologia (no afecta otras ni Layouts)
  (if exists (pg:delete-pile-entities id))

  ;; Asegurar capas, estilos y bloques (respetando plantilla)
  (pg:ensure-all-layers settings)
  (pg:ensure-text-style settings)
  (pg:ensure-blocks settings)

  ;; Determinar punto de insercion en Model Space
  (if customOrigin
    (progn
      (setq origin customOrigin)
      (setq pile (pg:aset 'pos_x (rtos (car origin) 2 4) pile))
      (setq pile (pg:aset 'pos_y (rtos (cadr origin) 2 4) pile))
    )
    (setq origin (list (pg:to-real (pg:aget 'pos_x pile "0") 0.0)
                       (pg:to-real (pg:aget 'pos_y pile "0") 0.0)))
  )

  ;; Persistir registro parametrico en NOD
  (pg:save-pile pile)

  ;; Calcular geometria 1:1
  (setq m (pg:compute-pile-metrics pile settings origin))

  ;; Dibujar Vista Longitudinal
  (if (= (pg:aget 'gen_long pile "1") "1")
    (progn
      (pg:draw-longitudinal pile settings m)
      (if (= (pg:aget 'gen_dims pile "1") "1")
        (pg:annotate-longitudinal pile settings m offs)
      )
    )
  )

  ;; Dibujar Corte A-A
  (if (= (pg:aget 'gen_sec_aa pile "1") "1")
    (progn
      (setq secAAInfo
        (pg:draw-section pile settings m "A"
          (list (pg:aget 'secX m) (pg:aget 'secY_AA m))))
      (if (or (= (pg:aget 'gen_dims pile "1") "1")
              (= (pg:aget 'gen_refs pile "1") "1"))
        (pg:annotate-section pile settings m "A"
          (list (pg:aget 'secX m) (pg:aget 'secY_AA m)) secAAInfo offs)
      )
    )
  )

  ;; Dibujar Corte B-B
  (if (= (pg:aget 'gen_sec_bb pile "1") "1")
    (progn
      (setq secBBInfo
        (pg:draw-section pile settings m "B"
          (list (pg:aget 'secX m) (pg:aget 'secY_BB m))))
      (if (or (= (pg:aget 'gen_dims pile "1") "1")
              (= (pg:aget 'gen_refs pile "1") "1"))
        (pg:annotate-section pile settings m "B"
          (list (pg:aget 'secX m) (pg:aget 'secY_BB m)) secBBInfo offs)
      )
    )
  )

  ;; Titulos de vistas, cuadro de separadores, cuadro de cantidad y pie de columna
  (pg:annotate-pile-titles-and-boxes pile settings m offs)

  m
)

(princ)
