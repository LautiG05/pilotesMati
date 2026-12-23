;;; ==========================================================================
;;; pg_ui.lsp - Controlador de interfaz grafica DCL
;;; Soporta: Crear, Modificar, Duplicar, Eliminar, Previsualizar en vivo,
;;; Generar multiples tipologias, Importar/Exportar .pgd, Layout y DXF.
;;; ==========================================================================

;;; --- Localizar archivo PilotesGen.dcl ---

(defun pg:dcl-path (/ p)
  (setq p (if (and *PG_ROOT_DIR* (/= *PG_ROOT_DIR* ""))
            (strcat *PG_ROOT_DIR* "\\PilotesGen.dcl")
            (findfile "PilotesGen.dcl")))
  (if (and p (findfile p))
    p
    (findfile "PilotesGen.dcl")
  )
)

(defun pg:popup-fill (key items curVal / idx found i)
  (start_list key)
  (mapcar 'add_list items)
  (end_list)
  (setq idx 0 found 0)
  (foreach it items
    (if (= (strcase it) (strcase (pg:to-str curVal)))
      (setq found idx)
    )
    (setq idx (1+ idx))
  )
  (set_tile key (itoa found))
)

(defun pg:popup-get (key items / i)
  (setq i (pg:to-int (get_tile key) 0))
  (if (and (>= i 0) (< i (length items)))
    (nth i items)
    (car items)
  )
)

;;; --- Resumen de una linea para el listbox principal ---

(defun pg:pile-summary-line (p / id d l q bq bd desc)
  (setq id   (pg:aget 'id p "P?"))
  (setq d    (pg:aget 'diameter_cm p "50"))
  (setq l    (pg:aget 'length_cm p "1000"))
  (setq bq   (pg:aget 'long_qty p "0"))
  (setq bd   (pg:aget 'long_diam_mm p "12"))
  (setq q    (pg:aget 'qty p "1"))
  (setq desc (pg:aget 'description p ""))
  (strcat
    (substr (strcat id "      ") 1 5)
    " Ø" (substr (strcat d "    ") 1 4)
    " L=" (substr (strcat l "      ") 1 5)
    " " bq "Ø" bd
    "  x" q
    (if (/= desc "") (strcat "  " (substr desc 1 18)) "")
  )
)

;;; --- Helpers para lectura/escritura de pestanas ---

(defun pg:ui-set-tiles (pile keys)
  (foreach k keys
    (set_tile (vl-symbol-name k) (pg:to-str (pg:aget k pile "")))
  )
)

(defun pg:ui-read-tiles (pile keys)
  (foreach k keys
    (setq pile (pg:aset k (get_tile (vl-symbol-name k)) pile))
  )
  pile
)

(defun pg:ui-load-zone-tiles (zones / i z pref)
  (setq i 1)
  (while (<= i 4)
    (setq pref (strcat "z" (itoa i) "_"))
    (setq z (if (<= i (length zones)) (nth (1- i) zones) nil))
    (pg:popup-fill (strcat pref "type") '("ESPIRAL" "ESTRIBOS")
                   (if z (pg:aget 'type z "ESPIRAL") "ESPIRAL"))
    (set_tile (strcat pref "diam")  (if z (pg:fmt-num (pg:aget 'diam z 6.0) 1) "6"))
    (set_tile (strcat pref "pitch") (if z (pg:fmt-num (pg:aget 'pitch z 15.0) 1) "15"))
    (set_tile (strcat pref "len")   (if z (pg:fmt-num (pg:aget 'length z 0.0) 1) "0"))
    (set_tile (strcat pref "mark")  (if z (itoa (pg:aget 'mark z (+ i 1))) (itoa (+ i 1))))
    (setq i (1+ i))
  )
  (pg:ui-update-zsum)
)

(defun pg:ui-read-zone-tiles (/ i pref zType zDiam zPitch zLen zMark out)
  (setq i 1 out nil)
  (while (<= i 4)
    (setq pref   (strcat "z" (itoa i) "_"))
    (setq zType  (pg:popup-get (strcat pref "type") '("ESPIRAL" "ESTRIBOS")))
    (setq zDiam  (pg:to-real (get_tile (strcat pref "diam")) 6.0))
    (setq zPitch (pg:to-real (get_tile (strcat pref "pitch")) 15.0))
    (setq zLen   (pg:to-real (get_tile (strcat pref "len")) 0.0))
    (setq zMark  (pg:to-int  (get_tile (strcat pref "mark")) (+ i 1)))
    (if (> zLen 0.0)
      (setq out (cons (pg:make-zone zType zDiam zPitch zLen zMark "") out))
    )
    (setq i (1+ i))
  )
  (pg:zones->str (reverse out))
)

(defun pg:ui-update-zsum (/ s i)
  (setq s 0.0 i 1)
  (while (<= i 4)
    (setq s (+ s (pg:max-val 0.0 (pg:to-real (get_tile (strcat "z" (itoa i) "_len")) 0.0))))
    (setq i (1+ i))
  )
  (set_tile "lbl_zsum" (strcat "Suma de tramos definidos: " (pg:fmt-num s 1) " cm"))
)

;;; --- Editor multipestana con retorno de accion ---
;;; action codes:
;;;   0 = Cancelar
;;;   1 = Guardar y Generar/Actualizar en plano
;;;   2 = Solo guardar en DWG
;;;   11..15 = Cambiar a pestana 1..5

(defun pg:edit-pile-dialog (pile settings / dclId dclPath tab loop pileWork res
                                            geomKeys longKeys sepKeys gfxKeys
                                            colorLabels colorIdx selAci hatchList
                                            zones vres msg savePileAndReturn)
  (setq dclPath (pg:dcl-path))
  (if (not dclPath)
    (progn (alert "No se encontro PilotesGen.dcl.") nil)
    (progn
      (setq dclId (load_dialog dclPath))
      (if (< dclId 0)
        (progn (alert "Error al cargar PilotesGen.dcl.") nil)
        (progn
          (setq pileWork pile
                tab 1
                loop T
                res nil)
          (setq geomKeys '(id description qty diameter_cm length_cm elev_top elev_bot
                           elev_prefix head_prot_cm top_proj_cm top_proj_label embed_bot_cm))
          (setq longKeys '(long_qty long_diam_mm long_mark cover_cm long_total_cm
                           top_anch_cm top_hook_cm bot_setback_cm bot_anch_cm
                           long_angles_aa bb_diff_enabled bb_long_qty bb_long_diam_mm
                           bb_long_mark bb_extra_qty bb_extra_diam_mm bb_extra_mark long_angles_bb))
          (setq sepKeys  '(sep_enabled sep_per_level sep_spacing_cm sep_per_pile
                           sep_diam_cm sep_mark sep_note sep_draw_marks gen_sep_box))
          (setq gfxKeys  '(gen_long gen_sec_aa gen_sec_bb gen_dims gen_refs gen_qty_box
                           hatch_enabled scale_long scale_sec view_num_start
                           revision_tag revision_note))
          (setq colorLabels (mapcar 'car (pg:aci-colors)))
          (setq hatchList '("SOLID" "ANSI31" "AR-CONC" "ANSI32" "DOTS"))

          (defun pg:_capture-tab (tNum p)
            (cond
              ((= tNum 1)
               (setq p (pg:ui-read-tiles p geomKeys))
               (setq p (pg:aset 'elev_unit_mode (pg:popup-get "elev_unit_mode" '("M" "CM")) p))
              )
              ((= tNum 2)
               (setq p (pg:ui-read-tiles p longKeys))
               (setq p (pg:aset 'long_sec_mode (pg:popup-get "long_sec_mode" '("UNIFORME" "MANUAL")) p))
              )
              ((= tNum 3)
               (setq p (pg:aset 'zones_str (pg:ui-read-zone-tiles) p))
               (setq p (pg:aset 'trans_end_turns (get_tile "trans_end_turns") p))
               (setq p (pg:aset 'sec_aa_offset_cm (get_tile "sec_aa_offset_cm") p))
               (setq p (pg:aset 'sec_bb_offset_cm (get_tile "sec_bb_offset_cm") p))
              )
              ((= tNum 4)
               (setq p (pg:ui-read-tiles p sepKeys))
              )
              ((= tNum 5)
               (setq p (pg:ui-read-tiles p gfxKeys))
               (setq colorIdx (pg:to-int (get_tile "hatch_color") 0))
               (setq selAci (cdr (nth colorIdx (pg:aci-colors))))
               (setq p (pg:aset 'hatch_color (itoa selAci) p))
               (setq p (pg:aset 'hatch_pattern (pg:popup-get "hatch_pattern" hatchList) p))
              )
            )
            p
          )

          (while loop
            (new_dialog
              (cond
                ((= tab 1) "pg_tab_geom")
                ((= tab 2) "pg_tab_long")
                ((= tab 3) "pg_tab_trans")
                ((= tab 4) "pg_tab_sep")
                (T         "pg_tab_gfx")
              )
              dclId
            )

            ;; Poblar campos segun pestana activa
            (cond
              ((= tab 1)
               (pg:ui-set-tiles pileWork geomKeys)
               (pg:popup-fill "elev_unit_mode" '("M" "CM") (pg:aget 'elev_unit_mode pileWork "M"))
              )
              ((= tab 2)
               (pg:ui-set-tiles pileWork longKeys)
               (pg:popup-fill "long_sec_mode" '("UNIFORME" "MANUAL") (pg:aget 'long_sec_mode pileWork "UNIFORME"))
              )
              ((= tab 3)
               (pg:ui-load-zone-tiles (pg:str->zones (pg:aget 'zones_str pileWork "")))
               (set_tile "trans_end_turns" (pg:aget 'trans_end_turns pileWork "1"))
               (set_tile "sec_aa_offset_cm" (pg:aget 'sec_aa_offset_cm pileWork "50"))
               (set_tile "sec_bb_offset_cm" (pg:aget 'sec_bb_offset_cm pileWork "500"))
               (foreach zk '("z1_len" "z2_len" "z3_len" "z4_len")
                 (action_tile zk "(pg:ui-update-zsum)")
               )
              )
              ((= tab 4)
               (pg:ui-set-tiles pileWork sepKeys)
              )
              ((= tab 5)
               (pg:ui-set-tiles pileWork gfxKeys)
               (pg:popup-fill "hatch_color" colorLabels
                              (car (nth (pg:aci-index-of (pg:to-int (pg:aget 'hatch_color pileWork "4") 4))
                                        (pg:aci-colors))))
               (pg:popup-fill "hatch_pattern" hatchList (pg:aget 'hatch_pattern pileWork "SOLID"))
              )
            )

            ;; Vista previa vectorial inicial
            (pg:draw-preview "preview_img" pileWork)

            ;; Navegacion de pestanas
            (action_tile "tab_1" "(setq pileWork (pg:_capture-tab tab pileWork)) (done_dialog 11)")
            (action_tile "tab_2" "(setq pileWork (pg:_capture-tab tab pileWork)) (done_dialog 12)")
            (action_tile "tab_3" "(setq pileWork (pg:_capture-tab tab pileWork)) (done_dialog 13)")
            (action_tile "tab_4" "(setq pileWork (pg:_capture-tab tab pileWork)) (done_dialog 14)")
            (action_tile "tab_5" "(setq pileWork (pg:_capture-tab tab pileWork)) (done_dialog 15)")

            (action_tile "btn_refresh"
              "(setq pileWork (pg:_capture-tab tab pileWork)) (pg:draw-preview \"preview_img\" pileWork)")
            (action_tile "btn_validate"
              "(setq pileWork (pg:_capture-tab tab pileWork))
               (setq vres (pg:validate-pile pileWork))
               (setq msg (pg:format-validation vres))
               (alert (if (= msg \"\") \"Validacion OK: todos los parametros son coherentes.\" msg))")
            (action_tile "btn_gen"
              "(setq pileWork (pg:_capture-tab tab pileWork))
               (setq vres (pg:validate-pile pileWork))
               (if (pg:aget 'ok vres nil)
                 (done_dialog 1)
                 (alert (pg:format-validation vres)))")
            (action_tile "btn_save"
              "(setq pileWork (pg:_capture-tab tab pileWork))
               (setq vres (pg:validate-pile pileWork))
               (if (pg:aget 'ok vres nil)
                 (done_dialog 2)
                 (alert (pg:format-validation vres)))")
            (action_tile "cancel" "(done_dialog 0)")

            (setq rc (start_dialog))
            (cond
              ((and (>= rc 11) (<= rc 15))
               (setq tab (- rc 10))
              )
              ((= rc 1)
               (setq res (list (cons 'action 'generate) (cons 'pile pileWork)))
               (setq loop nil)
              )
              ((= rc 2)
               (setq res (list (cons 'action 'save) (cons 'pile pileWork)))
               (setq loop nil)
              )
              (T
               (setq res nil)
               (setq loop nil)
              )
            )
          )
          (unload_dialog dclId)
          res
        )
      )
    )
  )
)

;;; --- Dialogo de Configuracion de Layout ---

(defun pg:layout-config-dialog (settings / dclId dclPath keys fmts orients rc out)
  (setq dclPath (pg:dcl-path))
  (setq dclId (load_dialog dclPath))
  (if (< dclId 0)
    nil
    (progn
      (new_dialog "pg_layout_dlg" dclId)
      (setq fmts '("A4" "A3" "A2" "A1" "A0" "PERSONALIZADO"))
      (setq orients '("H" "V"))
      (setq keys '(paper_w_mm paper_h_mm margin_left_mm margin_right_mm
                   margin_top_mm margin_bottom_mm plotter_name ctb_name
                   layout_prefix add_titleblock titleblock_w_mm
                   proj_name proj_sub proj_num proj_author proj_sheet_pref proj_notes))
      (pg:popup-fill "paper_format" fmts (pg:aget 'paper_format settings "A1"))
      (pg:popup-fill "paper_orient" orients (pg:aget 'paper_orient settings "H"))
      (pg:ui-set-tiles settings keys)

      (action_tile "accept"
        "(setq settings (pg:ui-read-tiles settings keys))
         (setq settings (pg:aset 'paper_format (pg:popup-get \"paper_format\" fmts) settings))
         (setq settings (pg:aset 'paper_orient (pg:popup-get \"paper_orient\" orients) settings))
         (done_dialog 1)")
      (action_tile "cancel" "(done_dialog 0)")

      (setq rc (start_dialog))
      (unload_dialog dclId)
      (if (= rc 1)
        (progn
          (pg:save-settings settings)
          settings
        )
        nil
      )
    )
  )
)

;;; --- Dialogo de Configuracion General del Proyecto ---

(defun pg:project-config-dialog (settings / dclId dclPath keys units rc)
  (setq dclPath (pg:dcl-path))
  (setq dclId (load_dialog dclPath))
  (if (< dclId 0)
    nil
    (progn
      (new_dialog "pg_proj_dlg" dclId)
      (setq units '("cm" "m" "mm"))
      (setq keys '(pile_spacing_cm origin_x origin_y layer_prefix respect_template
                   keep_manual_offs text_style text_font text_h_mm dim_txt_mm
                   dim_arrow_mm scale_long_def scale_sec_def))
      (pg:popup-fill "ms_unit"  units (pg:aget 'ms_unit settings "cm"))
      (pg:popup-fill "dim_unit" units (pg:aget 'dim_unit settings "cm"))
      (pg:popup-fill "len_unit" units (pg:aget 'len_unit settings "cm"))
      (pg:ui-set-tiles settings keys)

      (action_tile "accept"
        "(setq settings (pg:ui-read-tiles settings keys))
         (setq settings (pg:aset 'ms_unit  (pg:popup-get \"ms_unit\" units) settings))
         (setq settings (pg:aset 'dim_unit (pg:popup-get \"dim_unit\" units) settings))
         (setq settings (pg:aset 'len_unit (pg:popup-get \"len_unit\" units) settings))
         (done_dialog 1)")
      (action_tile "cancel" "(done_dialog 0)")

      (setq rc (start_dialog))
      (unload_dialog dclId)
      (if (= rc 1)
        (progn
          (pg:save-settings settings)
          settings
        )
        nil
      )
    )
  )
)

;;; --- Dialogo Principal: Gestor de Tipologias ---

(defun pg:main-dialog (/ dclId dclPath settings piles selIdx loop rc
                         curPile edRes newId dupPile fpath impData
                         nSheets vres spacing ox oy idx)
  (setq dclPath (pg:dcl-path))
  (if (not dclPath)
    (alert "No se encontro el archivo PilotesGen.dcl.\nVerifique la instalacion de PilotesGen.bundle.")
    (progn
      (setq settings (pg:load-settings))
      (setq selIdx 0 loop T)

      (while loop
        (setq piles (pg:load-all-piles))
        (if (>= selIdx (length piles))
          (setq selIdx (pg:max-val 0 (1- (length piles))))
        )
        (setq dclId (load_dialog dclPath))
        (if (< dclId 0)
          (progn (alert "No se pudo cargar PilotesGen.dcl.") (setq loop nil))
          (progn
            (new_dialog "pg_main" dclId)

            ;; Rellenar lista de tipologias
            (start_list "pile_list")
            (if piles
              (foreach p piles (add_list (pg:pile-summary-line p)))
              (add_list "(Sin tipologias - pulse 'Nuevo...' o 'Importar Presets')")
            )
            (end_list)
            (if piles (set_tile "pile_list" (itoa selIdx)))

            (set_tile "lbl_summary"
              (strcat "Tipologias: " (itoa (length piles))
                      " | Unidades MS: " (pg:aget 'ms_unit settings "cm")
                      " | Escalas: " (pg:aget 'scale_long_def settings "1:25")
                      " / " (pg:aget 'scale_sec_def settings "1:20")))

            (if (and piles (< selIdx (length piles)))
              (progn
                (setq curPile (nth selIdx piles))
                (pg:draw-preview "preview_img" curPile)
                (set_tile "lbl_prev_info"
                  (strcat (pg:aget 'id curPile "") " - Ø"
                          (pg:aget 'diameter_cm curPile "") "cm - L="
                          (pg:aget 'length_cm curPile "") "cm"))
              )
            )

            (action_tile "pile_list"
              "(setq selIdx (pg:to-int $value 0))
               (if (and piles (< selIdx (length piles)))
                 (progn
                   (setq curPile (nth selIdx piles))
                   (pg:draw-preview \"preview_img\" curPile)
                   (set_tile \"lbl_prev_info\"
                     (strcat (pg:aget 'id curPile \"\") \" - Ø\"
                             (pg:aget 'diameter_cm curPile \"\") \"cm - L=\"
                             (pg:aget 'length_cm curPile \"\") \"cm\"))))")

            (action_tile "btn_new"     "(done_dialog 1)")
            (action_tile "btn_edit"    "(done_dialog 2)")
            (action_tile "btn_dup"     "(done_dialog 3)")
            (action_tile "btn_del"     "(done_dialog 4)")
            (action_tile "btn_gen_sel" "(done_dialog 5)")
            (action_tile "btn_gen_all" "(done_dialog 6)")
            (action_tile "btn_layout"  "(done_dialog 7)")
            (action_tile "btn_config"  "(done_dialog 8)")
            (action_tile "btn_imp"     "(done_dialog 9)")
            (action_tile "btn_exp"     "(done_dialog 10)")
            (action_tile "btn_dxf"     "(done_dialog 11)")
            (action_tile "cancel"      "(done_dialog 0)")

            (setq rc (start_dialog))
            (unload_dialog dclId)

            (cond
              ;; --- NUEVO ---
              ((= rc 1)
               (setq newId (pg:next-pile-id))
               (setq curPile (pg:default-pile newId))
               (setq curPile (pg:aset 'scale_long (pg:aget 'scale_long_def settings "1:25") curPile))
               (setq curPile (pg:aset 'scale_sec  (pg:aget 'scale_sec_def settings "1:20") curPile))
               (setq edRes (pg:edit-pile-dialog curPile settings))
               (if edRes
                 (progn
                   (setq curPile (pg:aget 'pile edRes))
                   (if (= (pg:aget 'action edRes) 'generate)
                     (progn
                       (pg:start-undo)
                       (pg:generate-pile curPile settings (pg:compute-next-origin settings))
                       (pg:end-undo)
                       (vl-catch-all-apply 'vla-ZoomExtents (list (vlax-get-acad-object)))
                       (princ (strcat "\n[PILOTES_GEN] Pilote " (pg:aget 'id curPile "") " generado."))
                     )
                     (progn
                       (pg:save-pile curPile)
                       (princ (strcat "\n[PILOTES_GEN] Pilote " (pg:aget 'id curPile "") " guardado."))
                     )
                   )
                   (setq selIdx (length piles))
                 )
               )
              )

              ;; --- EDITAR ---
              ((= rc 2)
               (if (and piles (< selIdx (length piles)))
                 (progn
                   (setq curPile (nth selIdx piles))
                   (setq edRes (pg:edit-pile-dialog curPile settings))
                   (if edRes
                     (progn
                       (setq curPile (pg:aget 'pile edRes))
                       (if (= (pg:aget 'action edRes) 'generate)
                         (progn
                           (pg:start-undo)
                           (pg:generate-pile curPile settings nil)
                           (pg:end-undo)
                           (princ (strcat "\n[PILOTES_GEN] Pilote " (pg:aget 'id curPile "") " actualizado parametricamente."))
                         )
                         (pg:save-pile curPile)
                       )
                     )
                   )
                 )
               )
              )

              ;; --- DUPLICAR ---
              ((= rc 3)
               (if (and piles (< selIdx (length piles)))
                 (progn
                   (setq dupPile (nth selIdx piles))
                   (setq newId (pg:next-pile-id))
                   (setq dupPile (pg:aset 'id newId dupPile))
                   (setq dupPile (pg:aset 'pos_x (rtos (car (pg:compute-next-origin settings)) 2 4) dupPile))
                   (setq dupPile (pg:aset 'pos_y (rtos (cadr (pg:compute-next-origin settings)) 2 4) dupPile))
                   (pg:save-pile dupPile)
                   (princ (strcat "\n[PILOTES_GEN] Tipologia duplicada como " newId "."))
                 )
               )
              )

              ;; --- ELIMINAR ---
              ((= rc 4)
               (if (and piles (< selIdx (length piles)))
                 (progn
                   (setq curPile (nth selIdx piles))
                   (pg:start-undo)
                   (pg:delete-pile-entities (pg:aget 'id curPile ""))
                   (pg:delete-pile-record (pg:aget 'id curPile ""))
                   (pg:end-undo)
                   (princ (strcat "\n[PILOTES_GEN] Tipologia " (pg:aget 'id curPile "") " eliminada."))
                 )
               )
              )

              ;; --- ACTUALIZAR SELECCIONADO ---
              ((= rc 5)
               (if (and piles (< selIdx (length piles)))
                 (progn
                   (setq curPile (nth selIdx piles))
                   (setq vres (pg:validate-pile curPile))
                   (if (pg:aget 'ok vres nil)
                     (progn
                       (pg:start-undo)
                       (pg:generate-pile curPile settings nil)
                       (pg:end-undo)
                       (princ (strcat "\n[PILOTES_GEN] Pilote " (pg:aget 'id curPile "") " regenerado."))
                     )
                     (alert (pg:format-validation vres))
                   )
                 )
               )
              )

              ;; --- GENERAR TODOS EN MODEL SPACE ---
              ((= rc 6)
               (if piles
                 (progn
                   (setq spacing (pg:cm->ms (pg:to-real (pg:aget 'pile_spacing_cm settings "260") 260.0) settings))
                   (setq ox (pg:to-real (pg:aget 'origin_x settings "0") 0.0))
                   (setq oy (pg:to-real (pg:aget 'origin_y settings "0") 0.0))
                   (setq idx 0)
                   (pg:start-undo)
                   (foreach p piles
                     (setq vres (pg:validate-pile p))
                     (if (pg:aget 'ok vres nil)
                       (pg:generate-pile p settings (list (+ ox (* idx spacing)) oy))
                       (princ (strcat "\n[PILOTES_GEN] Omitido " (pg:aget 'id p "") ": errores de validacion."))
                     )
                     (setq idx (1+ idx))
                   )
                   (pg:end-undo)
                   (vl-catch-all-apply 'vla-ZoomExtents (list (vlax-get-acad-object)))
                   (princ (strcat "\n[PILOTES_GEN] Se generaron " (itoa idx) " tipologias en Model Space (1:1)."))
                 )
                 (alert "No hay tipologias registradas para generar.")
               )
              )

              ;; --- ORGANIZAR LAYOUT ---
              ((= rc 7)
               (setq curPile (pg:layout-config-dialog settings))
               (if curPile
                 (progn
                   (setq settings curPile)
                   (setq piles (pg:load-all-piles))
                   (if piles
                     (progn
                       (pg:start-undo)
                       (setq nSheets (pg:generate-layouts piles settings))
                       (pg:end-undo)
                       (if nSheets
                         (alert (strcat "Se generaron/actualizaron " (itoa nSheets)
                                        " lamina(s) en Paper Space con Viewports bloqueados."))
                       )
                     )
                     (alert "Primero cree o importe tipologias de pilotes.")
                   )
                 )
               )
              )

              ;; --- CONFIG PROYECTO ---
              ((= rc 8)
               (setq curPile (pg:project-config-dialog settings))
               (if curPile (setq settings curPile))
              )

              ;; --- IMPORTAR PRESETS ---
              ((= rc 9)
               (setq fpath (getfiled "Importar archivo de presets (.pgd)" "" "pgd" 4))
               (if fpath
                 (progn
                   (setq impData (pg:import-presets fpath))
                   (if impData
                     (progn
                       (if (pg:aget 'settings impData nil)
                         (progn
                           (foreach pair (pg:aget 'settings impData nil)
                             (setq settings (pg:aset (car pair) (cdr pair) settings))
                           )
                           (pg:save-settings settings)
                         )
                       )
                       (foreach p (pg:aget 'piles impData nil)
                         (pg:save-pile p)
                       )
                       (alert (strcat "Se importaron "
                                      (itoa (length (pg:aget 'piles impData nil)))
                                      " tipologia(s).\nUse 'Generar Todos' para dibujarlas en Model Space."))
                     )
                     (alert "No se pudo leer el archivo .pgd.")
                   )
                 )
               )
              )

              ;; --- EXPORTAR PRESETS ---
              ((= rc 10)
               (setq fpath (getfiled "Exportar configuraciones (.pgd)" "pilotes_proyecto.pgd" "pgd" 1))
               (if fpath
                 (if (pg:export-presets fpath settings piles)
                   (alert (strcat "Presets exportados correctamente en:\n" fpath))
                   (alert "No se pudo escribir el archivo .pgd.")
                 )
               )
              )

              ;; --- EXPORTAR DXF ---
              ((= rc 11)
               (setq fpath (getfiled "Exportar plano a DXF" "pilotes.dxf" "dxf" 1))
               (if fpath
                 (progn
                   (command "_.DXFOUT" fpath "_V" "2018" "16")
                   (princ (strcat "\n[PILOTES_GEN] DXF exportado en: " fpath))
                 )
               )
              )

              ;; --- CERRAR ---
              (T (setq loop nil))
            )
          )
        )
      )
    )
  )
  (princ)
)

(princ)
