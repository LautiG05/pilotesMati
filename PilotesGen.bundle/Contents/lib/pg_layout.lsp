;;; ==========================================================================
;;; pg_layout.lsp - Organizacion automatica de Layout / Paper Space
;;; Crea laminas (A4, A3, A2, A1, A0 o personalizado), configura ploteo,
;;; inserta marco y rotulo opcional (respetando plantillas), y genera
;;; Viewports bloqueados con escalas independientes (1:25, 1:20, etc.).
;;; ==========================================================================

;;; --- Crear u obtener un Layout sin alterar los demas layouts del usuario ---

(defun pg:get-or-create-layout (layoutName / layouts layObj)
  (setq layouts (vla-get-Layouts (pg:doc)))
  (setq layObj (vl-catch-all-apply 'vla-item (list layouts layoutName)))
  (if (vl-catch-all-error-p layObj)
    (setq layObj (vla-add layouts layoutName))
  )
  layObj
)

;;; Borra unicamente entidades creadas previamente por PILOTES_GEN en un Layout
(defun pg:clear-layout-pg-entities (layoutName / blk ent ed xd app)
  (setq blk (vla-get-Block (vla-item (vla-get-Layouts (pg:doc)) layoutName)))
  (vlax-for obj blk
    (setq ent (vlax-vla-object->ename obj))
    (setq xd (pg:get-entity-xdata ent))
    (if (and xd (member (nth 0 xd) '("LAYOUT_PG" "FRAME_PG" "VPORT_PG")))
      (vl-catch-all-apply 'vla-Delete (list obj))
    )
  )
  T
)

;;; Configurar tamano de papel, margenes, orientacion e impresora en un Layout
(defun pg:configure-layout-plot (layObj settings / sz w h fmt orient plotter ctb media)
  (setq sz      (pg:paper-size settings))
  (setq w       (car sz) h (cadr sz))
  (setq fmt     (pg:aget 'paper_format settings "A1"))
  (setq orient  (pg:aget 'paper_orient settings "H"))
  (setq plotter (pg:aget 'plotter_name settings "DWG To PDF.pc3"))
  (setq ctb     (pg:aget 'ctb_name settings "monochrome.ctb"))
  (setq media   (pg:paper-canonical-media fmt orient))

  (vl-catch-all-apply 'vla-put-ConfigName (list layObj plotter))
  (if (and media (/= media ""))
    (vl-catch-all-apply 'vla-put-CanonicalMediaName (list layObj media))
  )
  (if (/= ctb "")
    (vl-catch-all-apply 'vla-put-StyleSheet (list layObj ctb))
  )
  (vl-catch-all-apply 'vla-put-PaperUnits (list layObj acMillimeters))
  (vl-catch-all-apply 'vla-put-PlotType (list layObj acLayout))
  (vl-catch-all-apply 'vla-put-StandardScale (list layObj ac1_1))
  (vl-catch-all-apply 'vla-put-PlotRotation
    (list layObj (if (= (strcase orient) "V") ac90degrees ac0degrees)))
  (vl-catch-all-apply 'vla-RefreshPlotDeviceInfo (list layObj))
  T
)

;;; --- Primitivas en Paper Space (en mm reales de lamina) ---

(defun pg:ps-line (p1 p2 lay color tagKey / ps ent)
  (setq ps (vla-get-PaperSpace (pg:doc)))
  (setq ent (vla-AddLine ps
              (vlax-3d-point (car p1) (cadr p1) 0.0)
              (vlax-3d-point (car p2) (cadr p2) 0.0)))
  (vl-catch-all-apply 'vla-put-Layer (list ent lay))
  (if color (vl-catch-all-apply 'vla-put-Color (list ent color)))
  (pg:tag-entity (vlax-vla-object->ename ent) "LAYOUT_PG" "FRAME" tagKey p1)
  ent
)

(defun pg:ps-rect (x1 y1 x2 y2 lay color tagKey)
  (pg:ps-line (list x1 y1) (list x2 y1) lay color (strcat tagKey "_B"))
  (pg:ps-line (list x2 y1) (list x2 y2) lay color (strcat tagKey "_R"))
  (pg:ps-line (list x2 y2) (list x1 y2) lay color (strcat tagKey "_T"))
  (pg:ps-line (list x1 y2) (list x1 y1) lay color (strcat tagKey "_L"))
)

(defun pg:ps-text (pt str h just lay style tagKey / ps ent hAlign)
  (setq ps (vla-get-PaperSpace (pg:doc)))
  (setq ent (vla-AddText ps (pg:to-str str) (vlax-3d-point (car pt) (cadr pt) 0.0) (float h)))
  (vl-catch-all-apply 'vla-put-Layer (list ent lay))
  (if (and style (tblsearch "STYLE" style))
    (vl-catch-all-apply 'vla-put-StyleName (list ent style))
  )
  (setq hAlign
    (cond
      ((= just "MC") acAlignmentMiddleCenter)
      ((= just "ML") acAlignmentMiddleLeft)
      ((= just "MR") acAlignmentMiddleRight)
      ((= just "BC") acAlignmentBottomCenter)
      ((= just "TC") acAlignmentTopCenter)
      (T acAlignmentLeft)
    )
  )
  (if (/= hAlign acAlignmentLeft)
    (progn
      (vl-catch-all-apply 'vla-put-Alignment (list ent hAlign))
      (vl-catch-all-apply 'vla-put-TextAlignmentPoint (list ent (vlax-3d-point (car pt) (cadr pt) 0.0)))
    )
  )
  (pg:tag-entity (vlax-vla-object->ename ent) "FRAME_PG" "TEXT" tagKey pt)
  ent
)

;;; --- Rotulo tecnico derecho (estilo del PDF de referencia) ---

(defun pg:draw-titleblock (x0 y0 w h settings sheetNum /
                           layFrame layTxt style xR yT rowY)
  (setq layFrame (pg:ensure-layer 'FRAME settings))
  (setq layTxt   (pg:ensure-layer 'TEXT settings))
  (setq style    (pg:ensure-text-style settings))
  (setq xR (+ x0 w) yT (+ y0 h))

  (pg:ps-rect x0 y0 xR yT layFrame nil "TB_OUT")

  ;; Seccion superior: Revisiones
  (setq rowY (- yT 45.0))
  (pg:ps-line (list x0 rowY) (list xR rowY) layFrame nil "TB_REV_DIV")
  (pg:ps-text (list (+ x0 (* 0.5 w)) (- yT 5.0)) "REVISIONES" 2.6 "MC" layTxt style "TB_REV_HDR")
  (pg:ps-line (list x0 (- yT 9.0)) (list xR (- yT 9.0)) layFrame nil "TB_REV_H1")
  (pg:ps-line (list (+ x0 12.0) yT) (list (+ x0 12.0) rowY) layFrame nil "TB_REV_C1")
  (pg:ps-line (list (- xR 24.0) yT) (list (- xR 24.0) rowY) layFrame nil "TB_REV_C2")
  (pg:ps-text (list (+ x0 6.0) (- yT 13.0)) "REV" 2.0 "MC" layTxt style "TB_REV_CR")
  (pg:ps-text (list (+ x0 14.0) (- yT 13.0)) "DESCRIPCION" 2.0 "ML" layTxt style "TB_REV_CD")
  (pg:ps-text (list (- xR 12.0) (- yT 13.0)) "FECHA" 2.0 "MC" layTxt style "TB_REV_CF")

  ;; Proyecto
  (setq rowY (- rowY 40.0))
  (pg:ps-line (list x0 rowY) (list xR rowY) layFrame nil "TB_PROJ_DIV")
  (pg:ps-text (list (+ x0 (* 0.5 w)) (+ rowY 34.0)) "PROYECTO" 2.4 "MC" layTxt style "TB_PROJ_HDR")
  (pg:ps-text (list (+ x0 (* 0.5 w)) (+ rowY 18.0))
              (pg:aget 'proj_name settings "PROYECTO ESTRUCTURAL") 3.8 "MC" layTxt style "TB_PROJ_VAL")

  ;; Titulo
  (setq rowY (- rowY 42.0))
  (pg:ps-line (list x0 rowY) (list xR rowY) layFrame nil "TB_TIT_DIV")
  (pg:ps-text (list (+ x0 (* 0.5 w)) (+ rowY 36.0)) "TITULO" 2.4 "MC" layTxt style "TB_TIT_HDR")
  (pg:ps-text (list (+ x0 (* 0.5 w)) (+ rowY 19.0))
              (pg:aget 'proj_sub settings "DETALLE PILOTES") 4.2 "MC" layTxt style "TB_TIT_VAL")

  ;; Notas tecnicas
  (pg:ps-text (list (+ x0 4.0) (- rowY 6.0)) "ESPECIFICACIONES GENERALES:" 2.1 "ML" layTxt style "TB_NOTE_HDR")
  (pg:ps-text (list (+ x0 4.0) (- rowY 12.0))
              (substr (pg:aget 'proj_notes settings "") 1 48) 1.9 "ML" layTxt style "TB_NOTE_L1")
  (if (> (strlen (pg:aget 'proj_notes settings "")) 48)
    (pg:ps-text (list (+ x0 4.0) (- rowY 17.0))
                (substr (pg:aget 'proj_notes settings "") 49 48) 1.9 "ML" layTxt style "TB_NOTE_L2")
  )

  ;; Datos del proyecto y Numero de Lamina (abajo)
  (pg:ps-line (list x0 (+ y0 60.0)) (list xR (+ y0 60.0)) layFrame nil "TB_DAT_TOP")
  (pg:ps-text (list (+ x0 4.0) (+ y0 54.0))
              (strcat "TRABAJO N: " (pg:aget 'proj_num settings "")) 2.2 "ML" layTxt style "TB_DAT_N")
  (pg:ps-text (list (+ x0 4.0) (+ y0 47.0))
              (strcat "DIBUJO: " (pg:aget 'proj_author settings "")) 2.2 "ML" layTxt style "TB_DAT_A")
  (pg:ps-text (list (+ x0 4.0) (+ y0 40.0)) "ESCALA: INDICADA" 2.2 "ML" layTxt style "TB_DAT_E")

  (pg:ps-line (list x0 (+ y0 34.0)) (list xR (+ y0 34.0)) layFrame nil "TB_LAM_DIV")
  (pg:ps-text (list (+ x0 (* 0.5 w)) (+ y0 28.0)) "LAMINA N" 2.5 "MC" layTxt style "TB_LAM_HDR")
  (pg:ps-text (list (+ x0 (* 0.5 w)) (+ y0 13.0))
              (strcat (pg:aget 'proj_sheet_pref settings "02-E")
                      (if (< sheetNum 10) "0" "")
                      (itoa sheetNum))
              7.5 "MC" layTxt style "TB_LAM_VAL")
)

;;; --- Creacion de Viewport bloqueado con escala exacta ---
;;; msCenter = centro (x,y) en Model Space
;;; psCenter = centro (x,y) en Paper Space (mm)
;;; psW, psH = ancho y alto del viewport en Paper Space (mm)
;;; scaleDenom = denominador de escala (ej: 25.0 para 1:25)

(defun pg:create-locked-viewport (msCenter psCenter psW psH scaleDenom settings tagKey /
                                  ps layVp vp customScale msUnit factorToMm)
  (setq ps (vla-get-PaperSpace (pg:doc)))
  (setq layVp (pg:ensure-layer 'VPORT settings))
  (setq vp (vla-AddPViewport ps
             (vlax-3d-point (car psCenter) (cadr psCenter) 0.0)
             (float psW) (float psH)))
  (vl-catch-all-apply 'vla-put-Layer (list vp layVp))
  (vla-Display vp :vlax-true)

  ;; Factor exacto de CustomScale: mm en papel / unidad en Model Space
  (setq msUnit (pg:aget 'ms_unit settings "cm"))
  (setq factorToMm (pg:ms->mm-factor msUnit))
  (setq customScale (/ factorToMm (float scaleDenom)))

  ;; Fijar centro de vista usando Target o MSpace + ZOOM Center
  (vla-put-CustomScale vp customScale)
  (vla-put-Target vp (vlax-3d-point (car msCenter) (cadr msCenter) 0.0))
  ;; Fallback por active viewport para asegurar centrado exacto en todas las versiones
  (vl-catch-all-apply
    '(lambda ()
       (vla-put-MSpace (pg:doc) :vlax-true)
       (vla-put-ActivePViewport (pg:doc) vp)
       (vla-ZoomCenter (vlax-get-acad-object)
                       (vlax-3d-point (car msCenter) (cadr msCenter) 0.0)
                       (/ (float psH) customScale))
       (vla-put-MSpace (pg:doc) :vlax-false)
     )
  )
  ;; Reafirmar escala exacta y BLOQUEAR viewport contra cambios accidentales
  (vla-put-CustomScale vp customScale)
  (vla-put-DisplayLocked vp :vlax-true)
  (pg:tag-entity (vlax-vla-object->ename vp) "VPORT_PG" "VIEWPORT" tagKey psCenter)
  vp
)

;;; --- Generacion automatica de Layout(s) organizando multiples tipologias ---

(defun pg:generate-layouts (piles settings /
                            err sz paperW paperH ml mr mt mb tbW addTb
                            usableX0 usableY0 usableW usableH
                            layPref layFrame layTxt style
                            maxCols colIdx sheetNum sheetPiles
                            nSheets s pilesOnSheet nCols colW
                            xCol0 xCol1 capH msUnit factorToMm
                            p m scLong scSec longBB aaBB bbBB
                            vpLongW vpLongH vpSecW vpSecH
                            cxLong cyLong cxSec cyAA cyBB
                            layName layObj prevTab dCm desc idStr)
  (setq err (pg:validate-layout-settings settings))
  (if err
    (progn
      (princ (strcat "\n[PILOTES_GEN] Error de Layout: " err))
      nil
    )
    (progn
      (if (null piles)
        (progn
          (princ "\n[PILOTES_GEN] No hay tipologias de pilotes para organizar en Layout.")
          nil
        )
        (progn
          (pg:ensure-all-layers settings)
          (setq layFrame (pg:ensure-layer 'FRAME settings))
          (setq layTxt   (pg:ensure-layer 'TEXT settings))
          (setq style    (pg:ensure-text-style settings))

          (setq sz       (pg:paper-size settings))
          (setq paperW   (car sz) paperH (cadr sz))
          (setq ml       (pg:to-real (pg:aget 'margin_left_mm settings "20") 20.0))
          (setq mr       (pg:to-real (pg:aget 'margin_right_mm settings "10") 10.0))
          (setq mt       (pg:to-real (pg:aget 'margin_top_mm settings "10") 10.0))
          (setq mb       (pg:to-real (pg:aget 'margin_bottom_mm settings "10") 10.0))
          (setq addTb    (= (pg:aget 'add_titleblock settings "1") "1"))
          (setq tbW      (if addTb (pg:to-real (pg:aget 'titleblock_w_mm settings "105") 105.0) 0.0))
          (setq layPref  (pg:aget 'layout_prefix settings "PILOTES-"))

          (setq usableX0 ml)
          (setq usableY0 mb)
          (setq usableW  (- paperW ml mr tbW))
          (setq usableH  (- paperH mt mb))
          (setq capH     12.0)

          ;; Cantidad de columnas por lamina segun ancho util (aprox 220mm/tipologia en A1 como PDF)
          (setq maxCols (pg:max-val 1 (fix (/ usableW 210.0))))
          (if (> maxCols 4) (setq maxCols 4))

          (setq msUnit (pg:aget 'ms_unit settings "cm"))
          (setq factorToMm (pg:ms->mm-factor msUnit))
          (setq prevTab (getvar "CTAB"))

          ;; Partir lista de pilotes en grupos de maxCols por lamina
          (setq sheetNum 1)
          (while piles
            (setq pilesOnSheet nil colIdx 0)
            (while (and piles (< colIdx maxCols))
              (setq pilesOnSheet (append pilesOnSheet (list (car piles))))
              (setq piles (cdr piles))
              (setq colIdx (1+ colIdx))
            )

            (setq layName (strcat layPref
                                  (if (< sheetNum 10) "0" "")
                                  (itoa sheetNum)))
            (setq layObj (pg:get-or-create-layout layName))
            (setvar "CTAB" layName)
            (pg:clear-layout-pg-entities layName)
            (pg:configure-layout-plot layObj settings)

            ;; Marco exterior de lamina y franja inferior de descripciones
            (pg:ps-rect usableX0 usableY0 (+ usableX0 usableW) (+ usableY0 usableH) layFrame nil "FRAME_OUT")
            (pg:ps-line (list usableX0 (+ usableY0 capH))
                        (list (+ usableX0 usableW) (+ usableY0 capH))
                        layFrame nil "FRAME_CAP")

            ;; Rotulo tecnico derecho opcional
            (if addTb
              (pg:draw-titleblock (+ usableX0 usableW) usableY0 tbW usableH settings sheetNum)
            )

            ;; Columnas dentro de la lamina
            (setq nCols (length pilesOnSheet))
            (setq colW (/ usableW (float nCols)))
            (setq colIdx 0)

            (foreach p pilesOnSheet
              (setq xCol0 (+ usableX0 (* colIdx colW)))
              (setq xCol1 (+ xCol0 colW))
              (if (> colIdx 0)
                (pg:ps-line (list xCol0 usableY0) (list xCol0 (+ usableY0 usableH)) layFrame nil
                            (strcat "COL_DIV_" (itoa colIdx)))
              )

              ;; Metricas de esta tipologia en Model Space
              (setq m (pg:compute-pile-metrics
                        p settings
                        (list (pg:to-real (pg:aget 'pos_x p "0") 0.0)
                              (pg:to-real (pg:aget 'pos_y p "0") 0.0))))
              (setq scLong (pg:aget 'scLong m 25.0))
              (setq scSec  (pg:aget 'scSec  m 20.0))
              (setq longBB (pg:aget 'long_bb m))
              (setq aaBB   (pg:aget 'aa_bb m))
              (setq bbBB   (pg:aget 'bb_bb m))

              ;; Viewport de Vista Longitudinal (parte izquierda de la columna)
              (setq vpLongW (pg:min-val (* 0.56 colW)
                                        (* (- (nth 2 longBB) (nth 0 longBB)) (/ factorToMm scLong))))
              (setq vpLongH (pg:min-val (- usableH capH 16.0)
                                        (* (- (nth 3 longBB) (nth 1 longBB)) (/ factorToMm scLong))))
              (setq cxLong (+ xCol0 (* 0.30 colW)))
              (setq cyLong (+ usableY0 capH (* 0.5 (- usableH capH))))

              (if (= (pg:aget 'gen_long p "1") "1")
                (pg:create-locked-viewport
                  (list (* 0.5 (+ (nth 0 longBB) (nth 2 longBB)))
                        (* 0.5 (+ (nth 1 longBB) (nth 3 longBB))))
                  (list cxLong cyLong)
                  (pg:max-val 30.0 vpLongW)
                  (pg:max-val 40.0 vpLongH)
                  scLong settings
                  (strcat (pg:aget 'id p "P1") "_VP_LONG")
                )
              )

              ;; Viewports de Cortes A-A y B-B (apilados a la derecha de la columna)
              (setq vpSecW (pg:min-val (* 0.40 colW)
                                       (* (- (nth 2 aaBB) (nth 0 aaBB)) (/ factorToMm scSec))))
              (setq vpSecH (pg:min-val (* 0.38 (- usableH capH))
                                       (* (- (nth 3 aaBB) (nth 1 aaBB)) (/ factorToMm scSec))))
              (setq cxSec (+ xCol0 (* 0.77 colW)))
              (setq cyAA  (+ usableY0 capH (* 0.68 (- usableH capH))))
              (setq cyBB  (+ usableY0 capH (* 0.30 (- usableH capH))))

              (if (= (pg:aget 'gen_sec_aa p "1") "1")
                (pg:create-locked-viewport
                  (list (* 0.5 (+ (nth 0 aaBB) (nth 2 aaBB)))
                        (* 0.5 (+ (nth 1 aaBB) (nth 3 aaBB))))
                  (list cxSec cyAA)
                  (pg:max-val 25.0 vpSecW)
                  (pg:max-val 25.0 vpSecH)
                  scSec settings
                  (strcat (pg:aget 'id p "P1") "_VP_AA")
                )
              )

              (if (= (pg:aget 'gen_sec_bb p "1") "1")
                (pg:create-locked-viewport
                  (list (* 0.5 (+ (nth 0 bbBB) (nth 2 bbBB)))
                        (* 0.5 (+ (nth 1 bbBB) (nth 3 bbBB))))
                  (list cxSec cyBB)
                  (pg:max-val 25.0 vpSecW)
                  (pg:max-val 25.0 vpSecH)
                  scSec settings
                  (strcat (pg:aget 'id p "P1") "_VP_BB")
                )
              )

              ;; Epigrafe inferior de la columna (como el PDF)
              (setq idStr (pg:aget 'id p "P1"))
              (setq dCm   (pg:aget 'dCm m 50.0))
              (setq desc  (pg:aget 'description p ""))
              (pg:ps-text
                (list (+ xCol0 4.0) (+ usableY0 (* 0.5 capH)))
                (strcat "PILOTE " idStr " %%c=" (pg:fmt-num dCm 0) "cm"
                        (if (/= desc "") (strcat " - " desc) ""))
                3.0 "ML" layTxt style
                (strcat idStr "_CAP")
              )

              (setq colIdx (1+ colIdx))
            )

            (vl-catch-all-apply 'vla-ZoomExtents (list (vlax-get-acad-object)))
            (setq sheetNum (1+ sheetNum))
          )
          (if (and prevTab (/= prevTab ""))
            (vl-catch-all-apply 'setvar (list "CTAB" prevTab))
          )
          (1- sheetNum)
        )
      )
    )
  )
)

(princ)
