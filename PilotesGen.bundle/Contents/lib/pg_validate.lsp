;;; ==========================================================================
;;; pg_validate.lsp - Validaciones geometricas y de coherencia de parametros
;;; NOTA: Este modulo NO realiza calculos estructurales ni verifica seguridad.
;;;       Solo comprueba coherencia geometrica para representar los datos.
;;; ==========================================================================

(defun pg:validate-pile (pile / errs warns d L cover barQty barDiam
                                  botSetback topAnch topProj headProt embedBot
                                  zones zLenSum zIdx z zType zDiam zPitch zLen
                                  effLongLen secAA secBB sepOn sepSpacing sepPerLvl
                                  bbDiff bbQty bbDiam bbExtraQty bbExtraDiam
                                  angAA angBB idStr qty coreD perim minClear)
  (setq errs  nil
        warns nil)

  (setq idStr      (pg:str-trim (pg:aget 'id pile "")))
  (setq qty        (pg:to-int   (pg:aget 'qty pile "1") 0))
  (setq d          (pg:to-real  (pg:aget 'diameter_cm pile "0") -1.0))
  (setq L          (pg:to-real  (pg:aget 'length_cm pile "0") -1.0))
  (setq cover      (pg:to-real  (pg:aget 'cover_cm pile "0") -1.0))
  (setq barQty     (pg:to-int   (pg:aget 'long_qty pile "0") 0))
  (setq barDiam    (pg:to-real  (pg:aget 'long_diam_mm pile "0") -1.0))
  (setq botSetback (pg:to-real  (pg:aget 'bot_setback_cm pile "0") -1.0))
  (setq topAnch    (pg:to-real  (pg:aget 'top_anch_cm pile "0") -1.0))
  (setq topProj    (pg:to-real  (pg:aget 'top_proj_cm pile "0") -1.0))
  (setq headProt   (pg:to-real  (pg:aget 'head_prot_cm pile "0") -1.0))
  (setq embedBot   (pg:to-real  (pg:aget 'embed_bot_cm pile "0") -1.0))
  (setq effLongLen (pg:to-real  (pg:aget 'long_total_cm pile "0") 0.0))
  (setq secAA      (pg:to-real  (pg:aget 'sec_aa_offset_cm pile "0") -1.0))
  (setq secBB      (pg:to-real  (pg:aget 'sec_bb_offset_cm pile "0") -1.0))
  (setq zones      (pg:str->zones (pg:aget 'zones_str pile "")))

  ;; 1. Identificacion y cantidad
  (if (= idStr "")
    (setq errs (cons "Identificacion del pilote vacia (ej: P1, P2, P3)." errs))
  )
  (if (<= qty 0)
    (setq errs (cons "La cantidad de pilotes debe ser mayor que 0." errs))
  )

  ;; 2. Geometria principal
  (if (<= d 0.0)
    (setq errs (cons "El diametro del pilote debe ser mayor que 0." errs))
  )
  (if (<= L 0.0)
    (setq errs (cons "La longitud total del pilote debe ser mayor que 0." errs))
  )
  (if (< topProj 0.0)
    (setq errs (cons "La proyeccion superior no puede ser negativa." errs))
  )
  (if (< headProt 0.0)
    (setq errs (cons "La longitud de proteccion de cabeza no puede ser negativa." errs))
  )
  (if (< embedBot 0.0)
    (setq errs (cons "La longitud de empotramiento inferior no puede ser negativa." errs))
  )
  (if (< botSetback 0.0)
    (setq errs (cons "El retiro inferior de armadura no puede ser negativo." errs))
  )
  (if (and (> L 0.0) (>= botSetback L))
    (setq errs (cons "El retiro inferior de armadura debe ser menor que la longitud total del pilote." errs))
  )
  (if (< topAnch 0.0)
    (setq errs (cons "La longitud de anclaje superior no puede ser negativa." errs))
  )
  (if (and (> topAnch 0.0) (> topProj 0.0) (> topAnch (+ topProj 1e-4)))
    (setq warns (cons "El anclaje superior excede la proyeccion superior ingresada." warns))
  )

  ;; 3. Recubrimiento y armadura longitudinal
  (if (< cover 0.0)
    (setq errs (cons "El recubrimiento de hormigon no puede ser negativo." errs))
  )
  (if (and (> d 0.0) (>= (* 2.0 cover) d))
    (setq errs (cons "El doble del recubrimiento supera o iguala el diametro del pilote." errs))
  )
  (if (< barQty 0)
    (setq errs (cons "La cantidad de barras longitudinales no puede ser negativa." errs))
  )
  (if (and (> barQty 0) (< barQty 3))
    (setq warns (cons "Se ingresaron menos de 3 barras longitudinales en seccion circular." warns))
  )
  (if (and (> barQty 0) (<= barDiam 0.0))
    (setq errs (cons "El diametro de las barras longitudinales debe ser mayor que 0." errs))
  )

  ;; Compatibilidad geometrica de barras dentro del nucleo
  (if (and (> d 0.0) (> cover 0.0) (> barQty 0) (> barDiam 0.0))
    (progn
      (setq coreD (- d (* 2.0 cover) (/ barDiam 10.0)))
      (if (<= coreD 0.0)
        (setq errs (cons "Las barras no caben dentro del diametro util (D - 2*rec)." errs))
        (progn
          (setq perim (* pi coreD))
          (setq minClear (- (/ perim (float barQty)) (/ barDiam 10.0)))
          (if (< minClear 0.0)
            (setq errs (cons "La cantidad y diametro de barras generan superposicion fisica en el perimetro." errs))
          )
        )
      )
    )
  )

  ;; Longitud de barras longitudinales
  (if (and (> effLongLen 0.0) (> L 0.0) (> effLongLen (+ L topAnch 1e-4)))
    (setq warns (cons "La longitud total de armadura supera (longitud del pilote + anclaje superior)." warns))
  )

  ;; Distribucion manual de angulos
  (if (= (strcase (pg:aget 'long_sec_mode pile "UNIFORME")) "MANUAL")
    (progn
      (setq angAA (pg:parse-angles (pg:aget 'long_angles_aa pile "")))
      (if (and (> barQty 0) (/= (length angAA) barQty))
        (setq warns (cons (strcat "Angulos manuales A-A (" (itoa (length angAA))
                                  ") no coinciden con cantidad de barras (" (itoa barQty)
                                  "); se usara distribucion uniforme.") warns))
      )
    )
  )

  ;; Corte B-B independiente
  (setq bbDiff (= (pg:aget 'bb_diff_enabled pile "0") "1"))
  (if bbDiff
    (progn
      (setq bbQty (pg:to-int (pg:aget 'bb_long_qty pile "0") 0))
      (setq bbDiam (pg:to-real (pg:aget 'bb_long_diam_mm pile "0") 0.0))
      (if (and (> bbQty 0) (<= bbDiam 0.0))
        (setq errs (cons "Corte B-B: el diametro de barras debe ser mayor que 0." errs))
      )
      (setq bbExtraQty (pg:to-int (pg:aget 'bb_extra_qty pile "0") 0))
      (setq bbExtraDiam (pg:to-real (pg:aget 'bb_extra_diam_mm pile "0") 0.0))
      (if (and (> bbExtraQty 0) (<= bbExtraDiam 0.0))
        (setq errs (cons "Corte B-B: el diametro de barras adicionales debe ser mayor que 0." errs))
      )
      (setq angBB (pg:parse-angles (pg:aget 'long_angles_bb pile "")))
      (if (and (= (strcase (pg:aget 'long_sec_mode pile "UNIFORME")) "MANUAL")
               (> bbQty 0)
               (> (length angBB) 0)
               (/= (length angBB) bbQty))
        (setq warns (cons "Angulos manuales B-B no coinciden con cantidad de barras B-B." warns))
      )
    )
  )

  ;; 4. Armadura transversal / tramos de espiral o estribos
  (setq zLenSum 0.0 zIdx 1)
  (foreach z zones
    (setq zType  (strcase (pg:aget 'type z "ESPIRAL")))
    (setq zDiam  (pg:aget 'diam z 0.0))
    (setq zPitch (pg:aget 'pitch z 0.0))
    (setq zLen   (pg:aget 'length z 0.0))
    (if (and (/= zType "ESPIRAL") (/= zType "ESTRIBOS") (/= zType "ESTRIBO"))
      (setq errs (cons (strcat "Tramo " (itoa zIdx) ": tipo invalido (use ESPIRAL o ESTRIBOS).") errs))
    )
    (if (<= zDiam 0.0)
      (setq errs (cons (strcat "Tramo " (itoa zIdx) ": diametro transversal debe ser mayor que 0.") errs))
    )
    (if (<= zPitch 0.0)
      (setq errs (cons (strcat "Tramo " (itoa zIdx) ": separacion entre espiras/estribos debe ser mayor que 0.") errs))
    )
    (if (<= zLen 0.0)
      (setq errs (cons (strcat "Tramo " (itoa zIdx) ": longitud de tramo debe ser mayor que 0.") errs))
    )
    (setq zLenSum (+ zLenSum zLen))
    (setq zIdx (1+ zIdx))
  )

  ;; Compatibilidad suma de tramos vs longitud del pilote
  (if (and (> L 0.0) (> (length zones) 0))
    (progn
      (if (> zLenSum (+ L 0.01))
        (setq errs (cons (strcat "La suma de los tramos transversales (" (pg:fmt-num zLenSum 1)
                                 " cm) supera la longitud total del pilote (" (pg:fmt-num L 1) " cm).") errs))
      )
      (if (> (+ zLenSum botSetback) (+ L 0.5))
        (setq errs (cons (strcat "Suma de tramos (" (pg:fmt-num zLenSum 1)
                                 " cm) + retiro inferior (" (pg:fmt-num botSetback 1)
                                 " cm) supera la longitud del pilote (" (pg:fmt-num L 1) " cm).") errs))
      )
      (if (< (+ zLenSum botSetback) (- L 1.0))
        (setq warns (cons (strcat "Queda un sector superior/intermedio de "
                                  (pg:fmt-num (- L zLenSum botSetback) 1)
                                  " cm sin tramo transversal definido.") warns))
      )
    )
  )

  ;; 5. Posiciones de cortes A-A y B-B
  (if (and (= (pg:aget 'gen_sec_aa pile "1") "1") (> L 0.0))
    (if (or (< secAA 0.0) (> secAA L))
      (setq warns (cons "Corte A-A fuera de la longitud del pilote; se ajustara visualmente." warns))
    )
  )
  (if (and (= (pg:aget 'gen_sec_bb pile "1") "1") (> L 0.0))
    (if (or (< secBB 0.0) (> secBB L))
      (setq warns (cons "Corte B-B fuera de la longitud del pilote; se ajustara visualmente." warns))
    )
  )

  ;; 6. Separadores
  (setq sepOn (= (pg:aget 'sep_enabled pile "1") "1"))
  (if sepOn
    (progn
      (setq sepSpacing (pg:to-real (pg:aget 'sep_spacing_cm pile "0") -1.0))
      (setq sepPerLvl  (pg:to-int  (pg:aget 'sep_per_level pile "0") 0))
      (if (<= sepSpacing 0.0)
        (setq warns (cons "Separacion vertical entre separadores <= 0; verifique el valor." warns))
      )
      (if (<= sepPerLvl 0)
        (setq warns (cons "Cantidad de separadores por nivel <= 0." warns))
      )
    )
  )

  ;; 7. Escalas
  (if (<= (pg:parse-scale (pg:aget 'scale_long pile "1:25") 0.0) 0.0)
    (setq errs (cons "Escala de vista longitudinal invalida (ej: 1:25)." errs))
  )
  (if (<= (pg:parse-scale (pg:aget 'scale_sec pile "1:20") 0.0) 0.0)
    (setq errs (cons "Escala de cortes transversales invalida (ej: 1:20)." errs))
  )

  (list (cons 'errors (reverse errs))
        (cons 'warnings (reverse warns))
        (cons 'ok (null errs)))
)

(defun pg:format-validation (vres / errs warns msg)
  (setq errs (pg:aget 'errors vres nil))
  (setq warns (pg:aget 'warnings vres nil))
  (setq msg "")
  (if errs
    (progn
      (setq msg (strcat msg "ERRORES DE VALIDACION:\n"))
      (foreach e errs (setq msg (strcat msg "  - " e "\n")))
    )
  )
  (if warns
    (progn
      (if (/= msg "") (setq msg (strcat msg "\n")))
      (setq msg (strcat msg "ADVERTENCIAS:\n"))
      (foreach w warns (setq msg (strcat msg "  * " w "\n")))
    )
  )
  msg
)

;;; Valida la coherencia de la configuracion global de lamina
(defun pg:validate-layout-settings (settings / sz w h ml mr mt mb tb)
  (setq sz (pg:paper-size settings))
  (setq w (car sz) h (cadr sz))
  (setq ml (pg:to-real (pg:aget 'margin_left_mm settings "20") 20.0))
  (setq mr (pg:to-real (pg:aget 'margin_right_mm settings "10") 10.0))
  (setq mt (pg:to-real (pg:aget 'margin_top_mm settings "10") 10.0))
  (setq mb (pg:to-real (pg:aget 'margin_bottom_mm settings "10") 10.0))
  (setq tb (if (= (pg:aget 'add_titleblock settings "1") "1")
             (pg:to-real (pg:aget 'titleblock_w_mm settings "105") 105.0)
             0.0))
  (cond
    ((or (<= w 50.0) (<= h 50.0))
     "El formato de lamina debe ser mayor a 50x50 mm.")
    ((<= (- w ml mr tb) 40.0)
     "El ancho util de lamina es demasiado pequeno para margenes y rotulo.")
    ((<= (- h mt mb) 40.0)
     "El alto util de lamina es demasiado pequeno para los margenes.")
    (T nil)
  )
)

(princ)
