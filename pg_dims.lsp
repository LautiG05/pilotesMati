;;; ==========================================================================
;;; pg_dims.lsp - Cotas, niveles, referencias numeradas y cuadros automaticos
;;; Todos los textos y cotas son 100% editables en AutoCAD.
;;; Soporta preservacion de desplazamientos manuales (offs) al actualizar.
;;; ==========================================================================

;;; --- Insercion de bloque con atributo (ej: PG_MARK_BUBBLE, PG_DATUM_TRI, PG_REV_TRI) ---

(defun pg:mk-block-ref (blkName pt scaleVal attrTag attrVal lay pileId role key offs /
                        delta pUse ent attEnt blkObj atts)
  (setq delta (pg:lookup-offset offs role key))
  (setq pUse (pg:pt-add pt (car delta) (cadr delta)))
  (if (tblsearch "BLOCK" blkName)
    (progn
      (setq ent
        (vl-catch-all-apply
          'vla-InsertBlock
          (list (vla-get-ModelSpace (pg:doc))
                (vlax-3d-point (car pUse) (cadr pUse) 0.0)
                blkName
                (float scaleVal) (float scaleVal) (float scaleVal)
                0.0)))
      (if (not (vl-catch-all-error-p ent))
        (progn
          (vl-catch-all-apply 'vla-put-Layer (list ent lay))
          (if (and attrTag attrVal (= (vla-get-HasAttributes ent) :vlax-true))
            (foreach a (vlax-invoke ent 'GetAttributes)
              (if (= (strcase (vla-get-TagString a)) (strcase attrTag))
                (vla-put-TextString a (pg:to-str attrVal))
              )
            )
          )
          (setq ent (vlax-vla-object->ename ent))
          (pg:tag-entity ent pileId role key pt)
          ent
        )
        nil
      )
    )
    nil
  )
)

;;; --- Texto con offset manual preservado ---

(defun pg:mk-text-off (pt str h rot just lay style pileId role key offs / delta pUse ent)
  (setq delta (pg:lookup-offset offs role key))
  (setq pUse (pg:pt-add pt (car delta) (cadr delta)))
  (setq ent (pg:mk-text-simple pUse str h rot just lay style pileId role key))
  ;; Re-etiquetar con el punto base original (pt) para preservar el offset en ediciones sucesivas
  (if ent (pg:tag-entity ent pileId role key pt))
  ent
)

;;; --- Cota lineal nativa editable en Model Space (ActiveX AddDimAligned) ---
;;; Sobreescribe texto de cota solo si se pide un texto especifico (ej: "L=1200cm", "%%c50")

(defun pg:mk-dim (p1 p2 dimLinePt textOverride dimStyle lay pileId role key offs /
                  ms delta pDim ent)
  (setq ms (vla-get-ModelSpace (pg:doc)))
  (setq delta (pg:lookup-offset offs "DIM" key))
  (setq pDim (pg:pt-add dimLinePt (car delta) (cadr delta)))
  (setq ent
    (vl-catch-all-apply
      'vla-AddDimAligned
      (list ms
            (vlax-3d-point (car p1) (cadr p1) 0.0)
            (vlax-3d-point (car p2) (cadr p2) 0.0)
            (vlax-3d-point (car pDim) (cadr pDim) 0.0))))
  (if (not (vl-catch-all-error-p ent))
    (progn
      (vl-catch-all-apply 'vla-put-Layer (list ent lay))
      (if (and dimStyle (tblsearch "DIMSTYLE" dimStyle))
        (vl-catch-all-apply 'vla-put-StyleName (list ent dimStyle))
      )
      (if (and textOverride (/= textOverride ""))
        (vl-catch-all-apply 'vla-put-TextOverride (list ent textOverride))
      )
      (setq ent (vlax-vla-object->ename ent))
      (pg:tag-entity ent pileId "DIM" key dimLinePt)
      ent
    )
    nil
  )
)

;;; --- Llamada con directriz simple (linea + quiebre horizontal + texto + marca circular) ---

(defun pg:mk-callout (anchorPt elbowPt textSide label1 label2 markNum
                      txtH settings pileId key offs /
                      layRef layTxt txtStyle dir endX endPt bubbleR bubblePt txtPt)
  (setq layRef   (pg:ensure-layer 'REF settings))
  (setq layTxt   (pg:ensure-layer 'TEXT settings))
  (setq txtStyle (pg:ensure-text-style settings))
  (setq dir      (if (= (strcase textSide) "L") -1.0 1.0))
  (setq endX     (+ (car elbowPt) (* dir (* 2.5 txtH))))
  (setq endPt    (list endX (cadr elbowPt)))
  (setq bubbleR  (* 0.85 txtH))

  ;; Linea de llamada (leader limpio y editable)
  (pg:mk-lwpoly
    (list anchorPt elbowPt endPt)
    nil 0.0 layRef nil nil pileId "REF" (strcat key "_LDR")
  )
  ;; Pequeno punto/flecha en el origen
  (pg:mk-circle anchorPt (* 0.22 txtH) layRef nil pileId "REF" (strcat key "_DOT"))

  (if markNum
    (progn
      (setq bubblePt (list (+ endX (* dir (* 1.4 bubbleR))) (cadr elbowPt)))
      (pg:mk-block-ref "PG_MARK_BUBBLE" bubblePt bubbleR "MARK" (itoa markNum)
                       layRef pileId "REF" (strcat key "_MRK") offs)
      (setq txtPt (list (+ (car bubblePt) (* dir (* 1.5 bubbleR))) (cadr elbowPt)))
    )
    (setq txtPt (list (+ endX (* dir (* 0.4 txtH))) (cadr elbowPt)))
  )

  (if (and label2 (/= label2 ""))
    (progn
      (pg:mk-text-off (pg:pt-add txtPt 0.0 (* 0.65 txtH)) label1 txtH 0.0
                      (if (= dir 1.0) "ML" "MR") layTxt txtStyle pileId "TEXT" (strcat key "_T1") offs)
      (pg:mk-text-off (pg:pt-add txtPt 0.0 (* -0.65 txtH)) label2 txtH 0.0
                      (if (= dir 1.0) "ML" "MR") layTxt txtStyle pileId "TEXT" (strcat key "_T2") offs)
    )
    (pg:mk-text-off txtPt label1 txtH 0.0
                    (if (= dir 1.0) "ML" "MR") layTxt txtStyle pileId "TEXT" (strcat key "_T1") offs)
  )
)

;;; --- Formateo inteligente de longitud segun unidad configurada ---

(defun pg:fmt-len-cm (valCm settings / u)
  (setq u (strcase (pg:aget 'len_unit settings "CM")))
  (cond
    ((= u "M")  (strcat (pg:fmt-num (/ valCm 100.0) 2) "m"))
    ((= u "MM") (strcat (pg:fmt-num (* valCm 10.0) 0) "mm"))
    (T          (strcat (pg:fmt-num valCm 0) "cm"))
  )
)

(defun pg:fmt-diam-cm (valCm settings / u)
  (setq u (strcase (pg:aget 'dim_unit settings "CM")))
  (cond
    ((= u "MM") (strcat "%%c" (pg:fmt-num (* valCm 10.0) 0)))
    ((= u "M")  (strcat "%%c" (pg:fmt-num (/ valCm 100.0) 2)))
    (T          (strcat "%%c" (pg:fmt-num valCm 0)))
  )
)

;;; --- Anotaciones y cotas de la Vista Longitudinal ---

(defun pg:annotate-longitudinal (pile settings m offs /
                                 pileId cx yBot yTop yProjTop yBarBot yBarTop
                                 d l dCm lCm topProj botSetbackCm topAnchCm topProjCm
                                 scLong dsLong txtH layDim layTxt layRef txtStyle
                                 xL xR xDimL xDimR zones zIdx yCur z zLen zBottom
                                 zType zDiam zPitch zMark zMid yBarLbl elevTop elevBot
                                 elevPref elevTopNum elevBotNum projElevStr projLbl
                                 longQty longDiamMm longMark datumSc xDatum
                                 headProtCm embedBotCm revTag revNote)
  (setq pileId       (pg:aget 'id pile "P1"))
  (setq cx           (pg:aget 'cx m))
  (setq yBot         (pg:aget 'yBot m))
  (setq yTop         (pg:aget 'yTop m))
  (setq yProjTop     (pg:aget 'yProjTop m))
  (setq yBarBot      (pg:aget 'yBarBot m))
  (setq yBarTop      (pg:aget 'yBarTop m))
  (setq d            (pg:aget 'd m))
  (setq l            (pg:aget 'l m))
  (setq dCm          (pg:aget 'dCm m))
  (setq lCm          (pg:aget 'lCm m))
  (setq topProj      (pg:aget 'topProj m))
  (setq topProjCm    (pg:aget 'topProjCm m))
  (setq botSetbackCm (pg:aget 'botSetbackCm m))
  (setq topAnchCm    (pg:aget 'topAnchCm m))
  (setq headProtCm   (pg:aget 'headProtCm m))
  (setq embedBotCm   (pg:aget 'embedBotCm m))
  (setq scLong       (pg:aget 'scLong m 25.0))
  (setq dsLong       (pg:ensure-dim-style settings scLong))
  (setq txtH         (pg:aget 'txtLongH m))
  (setq layDim       (pg:ensure-layer 'DIM settings))
  (setq layTxt       (pg:ensure-layer 'TEXT settings))
  (setq layRef       (pg:ensure-layer 'REF settings))
  (setq txtStyle     (pg:ensure-text-style settings))
  (setq xL           (- cx (* 0.5 d)))
  (setq xR           (+ cx (* 0.5 d)))
  (setq xDimL        (- xL (* 3.8 txtH)))
  (setq xDimR        (+ xR (* 3.2 txtH)))
  (setq zones        (pg:aget 'zones m nil))

  ;; 1. Cota general de longitud total (izquierda)
  (pg:mk-dim (list xL yBot) (list xL yTop) (list xDimL (* 0.5 (+ yBot yTop)))
             (strcat "L=" (pg:fmt-len-cm lCm settings))
             dsLong layDim pileId "DIM" "LONG_TOTAL" offs)

  ;; 2. Cota de proyeccion superior (izquierda arriba)
  (if (> topProj 0.0)
    (pg:mk-dim (list xL yTop) (list xL yProjTop) (list xDimL (* 0.5 (+ yTop yProjTop)))
               (pg:fmt-num topProjCm 0)
               dsLong layDim pileId "DIM" "TOP_PROJ" offs)
  )

  ;; 3. Cota de anclaje superior de armadura (derecha arriba)
  (if (and (> topAnchCm 0.0) (> topProj 0.0))
    (pg:mk-dim (list xR yTop) (list xR yBarTop) (list xDimR (* 0.5 (+ yTop yBarTop)))
               (pg:fmt-num topAnchCm 0)
               dsLong layDim pileId "DIM" "TOP_ANCH" offs)
  )

  ;; 4. Cota de diametro del pilote (abajo)
  (pg:mk-dim (list xL yBot) (list xR yBot) (list cx (- yBot (* 3.2 txtH)))
             (pg:fmt-diam-cm dCm settings)
             dsLong layDim pileId "DIM" "DIAM_BOT" offs)

  ;; 5. Cotas parciales de cada tramo transversal + llamadas de espiral/estribos
  (setq yCur yTop zIdx 1)
  (foreach z zones
    (setq zType   (strcase (pg:aget 'type z "ESPIRAL")))
    (setq zDiam   (pg:aget 'diam z 6.0))
    (setq zPitch  (pg:aget 'pitch z 15.0))
    (setq zLen    (pg:cm->ms (pg:to-real (pg:aget 'length z 100.0) 100.0) settings))
    (setq zMark   (pg:aget 'mark z 2))
    (setq zBottom (pg:max-val yBot (- yCur zLen)))
    (setq zMid    (* 0.5 (+ yCur zBottom)))

    ;; Cota derecha del tramo
    (pg:mk-dim
      (list xR zBottom) (list xR yCur)
      (list xDimR zMid)
      (if (= zIdx 1)
        (strcat (pg:fmt-len-cm (pg:aget 'length z 100.0) settings) " (MIN.)")
        (strcat "L=" (pg:fmt-len-cm (pg:aget 'length z 100.0) settings))
      )
      dsLong layDim pileId "DIM" (strcat "ZONE_DIM_" (itoa zIdx)) offs
    )

    ;; Llamada de armadura transversal
    (if (= (pg:aget 'gen_refs pile "1") "1")
      (pg:mk-callout
        (list (- xR (* 0.15 d)) zMid)
        (list (+ xDimR (* 2.0 txtH)) zMid)
        "R"
        (strcat zType " " (pg:symbol-phi) (pg:fmt-num zDiam 0) "c/" (pg:fmt-num zPitch 0))
        ""
        zMark
        txtH settings pileId (strcat "ZONE_REF_" (itoa zIdx)) offs
      )
    )

    (setq yCur zBottom)
    (setq zIdx (1+ zIdx))
  )

  ;; 6. Cota de retiro inferior (zona sin armadura longitudinal o recubrimiento fondo)
  (if (> botSetbackCm 0.0)
    (pg:mk-dim (list xR yBot) (list xR yBarBot) (list xDimR (* 0.5 (+ yBot yBarBot)))
               (pg:fmt-num botSetbackCm 0)
               dsLong layDim pileId "DIM" "BOT_SETBACK" offs)
  )

  ;; 7. Cota de proteccion de cabeza / empotramiento si fueron definidos
  (if (> headProtCm 0.0)
    (pg:mk-dim (list xL (- yTop (pg:cm->ms headProtCm settings))) (list xL yTop)
               (list (- xDimL (* 2.8 txtH)) (- yTop (* 0.5 (pg:cm->ms headProtCm settings))))
               (strcat "PC=" (pg:fmt-num headProtCm 0))
               dsLong layDim pileId "DIM" "HEAD_PROT" offs)
  )
  (if (> embedBotCm 0.0)
    (pg:mk-dim (list xL yBot) (list xL (+ yBot (pg:cm->ms embedBotCm settings)))
               (list (- xDimL (* 2.8 txtH)) (+ yBot (* 0.5 (pg:cm->ms embedBotCm settings))))
               (strcat "EMP=" (pg:fmt-num embedBotCm 0))
               dsLong layDim pileId "DIM" "EMBED_BOT" offs)
  )

  ;; 8. Llamada de armadura longitudinal
  (setq longQty    (pg:aget 'barQty m 0))
  (setq longDiamMm (pg:aget 'barDiamMm m 12.0))
  (setq longMark   (pg:to-int (pg:aget 'long_mark pile "1") 1))
  (if (and (> longQty 0) (= (pg:aget 'gen_refs pile "1") "1"))
    (progn
      ;; Ubicar entre tramos para evitar superposicion con llamadas de espiral
      (setq yBarLbl (if (> (length zones) 1)
                      (- yTop (pg:cm->ms (pg:aget 'length (car zones) 100.0) settings) (* 0.35 (pg:max-val (* 0.2 l) (* 4.0 txtH))))
                      (* 0.5 (+ yBarBot yBarTop))))
      (if (< yBarLbl (+ yBarBot (* 2.0 txtH)))
        (setq yBarLbl (* 0.5 (+ yBarBot yBarTop)))
      )
      (pg:mk-callout
        (list (- xR (* 0.22 d)) yBarLbl)
        (list (+ xDimR (* 2.0 txtH)) yBarLbl)
        "R"
        (strcat (itoa longQty) (pg:symbol-phi) (pg:fmt-num longDiamMm 0))
        ""
        longMark
        txtH settings pileId "LONG_REF" offs
      )
    )
  )

  ;; 9. Simbolos y textos de nivel (cota superior, proyeccion e inferior)
  (setq elevTop  (pg:aget 'elev_top pile ""))
  (setq elevBot  (pg:aget 'elev_bot pile ""))
  (setq elevPref (pg:aget 'elev_prefix pile ""))
  (setq datumSc  (* 1.25 txtH))
  (setq xDatum   (+ xR (* 1.5 datumSc)))

  (if (/= (pg:str-trim elevTop) "")
    (progn
      (pg:mk-block-ref "PG_DATUM_TRI" (list xDatum yTop) datumSc nil nil layRef pileId "DATUM" "TOP_TRI" offs)
      (pg:mk-text-off (list (+ xDatum (* 0.2 datumSc)) (+ yTop (* 0.7 datumSc)))
                      (if (/= elevPref "") (strcat elevPref " " elevTop) elevTop)
                      (* 0.85 txtH) 0.0 "BL" layTxt txtStyle pileId "TEXT" "ELEV_TOP" offs)
    )
  )
  (if (/= (pg:str-trim elevBot) "")
    (progn
      (pg:mk-block-ref "PG_DATUM_TRI" (list xDatum yBot) datumSc nil nil layRef pileId "DATUM" "BOT_TRI" offs)
      (pg:mk-text-off (list (+ xDatum (* 0.2 datumSc)) (+ yBot (* 0.7 datumSc)))
                      (if (/= elevPref "") (strcat elevPref " " elevBot) elevBot)
                      (* 0.85 txtH) 0.0 "BL" layTxt txtStyle pileId "TEXT" "ELEV_BOT" offs)
    )
  )
  (if (> topProj 0.0)
    (progn
      (setq elevTopNum (pg:to-real elevTop nil))
      (setq projLbl (pg:aget 'top_proj_label pile ""))
      (if (and elevTopNum (/= (pg:str-trim elevTop) ""))
        (progn
          (setq projElevStr
            (if (= (strcase (pg:aget 'elev_unit_mode pile "M")) "CM")
              (pg:fmt-num (+ elevTopNum topProjCm) 0)
              (rtos (+ elevTopNum (/ topProjCm 100.0)) 2 2)
            )
          )
          (pg:mk-block-ref "PG_DATUM_TRI" (list xDatum yProjTop) datumSc nil nil layRef pileId "DATUM" "PROJ_TRI" offs)
          (pg:mk-text-off (list (+ xDatum (* 0.2 datumSc)) (+ yProjTop (* 0.7 datumSc)))
                          (if (/= elevPref "") (strcat elevPref " " projElevStr) projElevStr)
                          (* 0.85 txtH) 0.0 "BL" layTxt txtStyle pileId "TEXT" "ELEV_PROJ" offs)
        )
      )
      (if (/= (pg:str-trim projLbl) "")
        (pg:mk-text-off (list (+ xR (* 0.6 txtH)) (- yProjTop (* 0.45 topProj)))
                        projLbl (* 0.78 txtH) 0.0 "ML" layTxt txtStyle pileId "TEXT" "PROJ_LBL" offs)
      )
    )
  )

  ;; 10. Triangulo opcional de revision (como el Δ1 rojo en el PDF)
  (setq revTag (pg:str-trim (pg:aget 'revision_tag pile "")))
  (setq revNote (pg:str-trim (pg:aget 'revision_note pile "")))
  (if (/= revTag "")
    (progn
      (pg:mk-block-ref "PG_REV_TRI"
                       (list (+ xDimR (* 8.0 txtH)) (+ yProjTop (* 3.0 txtH)))
                       (* 1.1 txtH) "REV" revTag layRef pileId "REF" "REV_TRI" offs)
      (if (/= revNote "")
        (pg:mk-text-off (list (+ xDimR (* 10.0 txtH)) (+ yProjTop (* 3.0 txtH)))
                        revNote (* 0.8 txtH) 0.0 "ML" layTxt txtStyle pileId "TEXT" "REV_NOTE" offs)
      )
    )
  )
)

;;; --- Anotaciones y cotas de Cortes Transversales A-A y B-B ---

(defun pg:annotate-section (pile settings m secTag centerPt secInfo offs /
                            pileId cx cy d r coreR dCm coreDCm scSec dsSec txtH
                            layDim layTxt layRef txtStyle xDimL
                            barQty barDiamMm barMark extraQty extraDiamMm extraMark
                            zType zDiam zPitch zMark barRingR anchorAng ax ay)
  (setq pileId      (pg:aget 'id pile "P1"))
  (setq cx          (car centerPt))
  (setq cy          (cadr centerPt))
  (setq d           (pg:aget 'd m))
  (setq r           (* 0.5 d))
  (setq coreR       (pg:aget 'coreR m))
  (setq dCm         (pg:aget 'dCm m))
  (setq coreDCm     (- dCm (* 2.0 (pg:aget 'covCm m))))
  (setq scSec       (pg:aget 'scSec m 20.0))
  (setq dsSec       (pg:ensure-dim-style settings scSec))
  (setq txtH        (pg:aget 'txtSecH m))
  (setq layDim      (pg:ensure-layer 'DIM settings))
  (setq layTxt      (pg:ensure-layer 'TEXT settings))
  (setq layRef      (pg:ensure-layer 'REF settings))
  (setq txtStyle    (pg:ensure-text-style settings))
  (setq xDimL       (- cx r (* 3.2 txtH)))

  (setq barQty      (pg:aget 'barQty secInfo 0))
  (setq barDiamMm   (pg:aget 'barDiamMm secInfo 12.0))
  (setq barMark     (pg:aget 'barMark secInfo 1))
  (setq extraQty    (pg:aget 'extraQty secInfo 0))
  (setq extraDiamMm (pg:aget 'extraDiamMm secInfo 0.0))
  (setq extraMark   (pg:aget 'extraMark secInfo 4))
  (setq zType       (pg:aget 'zType secInfo "ESPIRAL"))
  (setq zDiam       (pg:aget 'zDiam secInfo 6.0))
  (setq zPitch      (pg:aget 'zPitch secInfo 15.0))
  (setq zMark       (pg:aget 'zMark secInfo 2))
  (setq barRingR    (pg:aget 'barRingR secInfo (* 0.8 r)))

  ;; 1. Cotas verticales a la izquierda: diametro total + diametro espiral/estribo
  (if (= (pg:aget 'gen_dims pile "1") "1")
    (progn
      (pg:mk-dim (list cx (- cy coreR)) (list cx (+ cy coreR))
                 (list xDimL cy)
                 (strcat (if (= zType "ESPIRAL") "Espiral " "Estribo ") (pg:fmt-diam-cm coreDCm settings))
                 dsSec layDim pileId "DIM" (strcat "SEC_" secTag "_DCORE") offs)
      (pg:mk-dim (list cx (- cy r)) (list cx (+ cy r))
                 (list (- xDimL (* 3.2 txtH)) cy)
                 (pg:fmt-diam-cm dCm settings)
                 dsSec layDim pileId "DIM" (strcat "SEC_" secTag "_DTOT") offs)
    )
  )

  ;; 2. Llamada de armadura transversal (superior)
  (if (= (pg:aget 'gen_refs pile "1") "1")
    (progn
      (pg:mk-callout
        (list (+ cx (* 0.25 coreR)) (+ cy (* 0.96 coreR)))
        (list (+ cx (* 0.55 r)) (+ cy r (* 2.2 txtH)))
        "R"
        (strcat zType " " (pg:symbol-phi) (pg:fmt-num zDiam 0) "c/" (pg:fmt-num zPitch 0))
        ""
        zMark
        txtH settings pileId (strcat "SEC_" secTag "_ZREF") offs
      )

      ;; 3. Llamada de barras longitudinales (derecha)
      (if (> barQty 0)
        (progn
          (setq anchorAng (pg:deg->rad 10.0))
          (setq ax (+ cx (* barRingR (cos anchorAng))))
          (setq ay (+ cy (* barRingR (sin anchorAng))))
          (pg:mk-callout
            (list ax ay)
            (list (+ cx r (* 2.2 txtH)) ay)
            "R"
            (strcat (itoa barQty) (pg:symbol-phi) (pg:fmt-num barDiamMm 0))
            ""
            barMark
            txtH settings pileId (strcat "SEC_" secTag "_BREF") offs
          )
        )
      )

      ;; 4. Llamada de barras adicionales (si Corte B-B tiene grupo adicional)
      (if (and (> extraQty 0) (> extraDiamMm 0.0))
        (pg:mk-callout
          (list (+ cx (* 0.5 barRingR)) (- cy (* 0.5 barRingR)))
          (list (+ cx r (* 2.2 txtH)) (- cy (* 0.7 r)))
          "R"
          (strcat (itoa extraQty) (pg:symbol-phi) (pg:fmt-num extraDiamMm 0))
          ""
          extraMark
          txtH settings pileId (strcat "SEC_" secTag "_EREF") offs
        )
      )
    )
  )
)

;;; --- Titulos de vistas (con numero en burbuja), cuadro de separadores, cantidad y pie ---

(defun pg:annotate-pile-titles-and-boxes (pile settings m offs /
                                          pileId desc qty dCm cx yBot yTop yProjTop
                                          d secX secY_AA secY_BB txtLongH txtSecH
                                          scLong scSec layTxt layRef layFrame txtStyle
                                          vNum tLongPos tAAPos tBBPos
                                          sepOn sepBox sepPerLvl sepSpac sepPerPile sepDiam sepMark sepNote
                                          boxW boxH bx by qtyStr qx qy)
  (setq pileId   (pg:aget 'id pile "P1"))
  (setq desc     (pg:aget 'description pile ""))
  (setq qty      (pg:aget 'qty pile "1"))
  (setq dCm      (pg:aget 'dCm m))
  (setq cx       (pg:aget 'cx m))
  (setq yBot     (pg:aget 'yBot m))
  (setq yTop     (pg:aget 'yTop m))
  (setq yProjTop (pg:aget 'yProjTop m))
  (setq d        (pg:aget 'd m))
  (setq secX     (pg:aget 'secX m))
  (setq secY_AA  (pg:aget 'secY_AA m))
  (setq secY_BB  (pg:aget 'secY_BB m))
  (setq txtLongH (pg:aget 'txtLongH m))
  (setq txtSecH  (pg:aget 'txtSecH m))
  (setq scLong   (pg:aget 'scLong m 25.0))
  (setq scSec    (pg:aget 'scSec m 20.0))
  (setq vNum     (pg:to-int (pg:aget 'view_num_start pile "1") 1))

  (setq layTxt   (pg:ensure-layer 'TEXT settings))
  (setq layRef   (pg:ensure-layer 'REF settings))
  (setq layFrame (pg:ensure-layer 'FRAME settings))
  (setq txtStyle (pg:ensure-text-style settings))

  ;; Titulo de Vista Longitudinal
  (if (= (pg:aget 'gen_long pile "1") "1")
    (progn
      (setq tLongPos (list (- cx (* 0.5 d) (* 2.5 txtLongH)) (- yBot (* 9.5 txtLongH))))
      (pg:draw-view-title tLongPos vNum
                          (strcat "VISTA LONGITUDINAL - PILOTES " pileId " (" (pg:symbol-phi) (pg:fmt-num dCm 0) ")")
                          (strcat "ESC. " (pg:fmt-scale scLong))
                          txtLongH layTxt layRef txtStyle pileId "TITLE_LONG" offs)
      (setq vNum (1+ vNum))
    )
  )

  ;; Titulo de Corte A-A
  (if (= (pg:aget 'gen_sec_aa pile "1") "1")
    (progn
      (setq tAAPos (list (- secX (* 0.5 d) (* 1.0 txtSecH)) (- secY_AA (* 0.5 d) (* 4.2 txtSecH))))
      (pg:draw-view-title tAAPos vNum
                          "CORTE A-A"
                          (strcat "ESC. " (pg:fmt-scale scSec))
                          txtSecH layTxt layRef txtStyle pileId "TITLE_AA" offs)
      (setq vNum (1+ vNum))
    )
  )

  ;; Titulo de Corte B-B
  (if (= (pg:aget 'gen_sec_bb pile "1") "1")
    (progn
      (setq tBBPos (list (- secX (* 0.5 d) (* 1.0 txtSecH)) (- secY_BB (* 0.5 d) (* 4.2 txtSecH))))
      (pg:draw-view-title tBBPos vNum
                          "CORTE B-B"
                          (strcat "ESC. " (pg:fmt-scale scSec))
                          txtSecH layTxt layRef txtStyle pileId "TITLE_BB" offs)
    )
  )

  ;; Cuadro de CANTIDAD (estilo PDF: rectangulo simple debajo a la derecha del pilote)
  (if (= (pg:aget 'gen_qty_box pile "1") "1")
    (progn
      (setq qtyStr (strcat "CANTIDAD: " qty))
      (setq boxW (* 10.5 txtLongH))
      (setq boxH (* 2.6 txtLongH))
      (setq qx (+ cx (* 0.5 d) (* 6.0 txtLongH)))
      (setq qy (- yBot (* 2.2 txtLongH)))
      (pg:mk-lwpoly
        (list (list qx qy) (list (+ qx boxW) qy) (list (+ qx boxW) (+ qy boxH)) (list qx (+ qy boxH)))
        T 0.0 layFrame nil nil pileId "QTYBOX" "QTY_RECT"
      )
      (pg:mk-text-off
        (list (+ qx (* 0.5 boxW)) (+ qy (* 0.5 boxH)))
        qtyStr (* 1.05 txtLongH) 0.0 "MC" layTxt txtStyle pileId "QTYBOX" "QTY_TXT" offs
      )
    )
  )

  ;; Cuadro de SEPARADORES (arriba, como en el PDF)
  (setq sepOn  (= (pg:aget 'sep_enabled pile "1") "1"))
  (setq sepBox (= (pg:aget 'gen_sep_box pile "1") "1"))
  (if (and sepOn sepBox)
    (progn
      (setq sepPerLvl  (pg:aget 'sep_per_level pile "4"))
      (setq sepSpac    (pg:to-real (pg:aget 'sep_spacing_cm pile "120") 120.0))
      (setq sepPerPile (pg:aget 'sep_per_pile pile ""))
      (setq sepDiam    (pg:aget 'sep_diam_cm pile ""))
      (setq sepMark    (pg:str-trim (pg:aget 'sep_mark pile "")))
      (setq sepNote    (pg:str-trim (pg:aget 'sep_note pile "SEPARADORES")))
      (setq boxW (* 22.0 txtLongH))
      (setq boxH (* 5.8 txtLongH))
      (setq bx (- cx (* 0.5 d) (* 2.0 txtLongH)))
      (setq by (+ yProjTop (* 6.0 txtLongH)))
      (pg:mk-lwpoly
        (list (list bx by) (list (+ bx boxW) by) (list (+ bx boxW) (+ by boxH)) (list bx (+ by boxH)))
        T 0.0 layFrame nil nil pileId "SEPBOX" "SEP_RECT"
      )
      (pg:mk-text-off
        (list (+ bx (* 1.0 txtLongH)) (+ by (* 4.4 txtLongH)))
        (strcat "- " sepPerLvl " " sepNote " CADA " (rtos (/ sepSpac 100.0) 2 2) " m.")
        (* 0.85 txtLongH) 0.0 "ML" layTxt txtStyle pileId "SEPBOX" "SEP_L1" offs
      )
      (pg:mk-text-off
        (list (+ bx (* 1.0 txtLongH)) (+ by (* 2.9 txtLongH)))
        (strcat "- " (if (/= sepPerPile "") sepPerPile "-") " " sepNote " POR PILOTE.")
        (* 0.85 txtLongH) 0.0 "ML" layTxt txtStyle pileId "SEPBOX" "SEP_L2" offs
      )
      (pg:mk-text-off
        (list (+ bx (* 1.0 txtLongH)) (+ by (* 1.4 txtLongH)))
        (strcat "- DIM./REF.: " (if (/= sepDiam "") (strcat sepDiam "cm") "-")
                (if (/= sepMark "") (strcat "  (" sepMark ")") ""))
        (* 0.85 txtLongH) 0.0 "ML" layTxt txtStyle pileId "SEPBOX" "SEP_L3" offs
      )
    )
  )
)

;;; Titulo de vista con burbuja numerada, linea subrayada y escala (identico al estilo del PDF)
(defun pg:draw-view-title (pt viewNum titleStr scaleStr txtH layTxt layRef txtStyle pileId key offs /
                           rad lineLen pL pR)
  (setq rad (* 1.35 txtH))
  (setq lineLen (* (pg:max-val 10.0 (* 0.68 (float (strlen titleStr)))) txtH))
  (setq pL (list (+ (car pt) (* 1.4 rad)) (cadr pt)))
  (setq pR (list (+ (car pL) lineLen) (cadr pt)))

  (pg:mk-block-ref "PG_MARK_BUBBLE" pt rad "MARK" (itoa viewNum) layRef pileId "TITLE" (strcat key "_NUM") offs)
  (pg:mk-line pL pR layTxt nil pileId "TITLE" (strcat key "_LINE"))
  (pg:mk-text-off (list (+ (car pL) (* 0.4 txtH)) (+ (cadr pt) (* 0.55 txtH)))
                  titleStr (* 1.15 txtH) 0.0 "BL" layTxt txtStyle pileId "TITLE" (strcat key "_TXT") offs)
  (pg:mk-text-off (list (+ (car pL) (* 0.4 txtH)) (- (cadr pt) (* 0.55 txtH)))
                  scaleStr (* 0.90 txtH) 0.0 "TL" layTxt txtStyle pileId "TITLE" (strcat key "_ESC") offs)
)

(princ)
