;;; ==========================================================================
;;; pg_config.lsp - Configuracion por defecto de capas, estilos y lamina
;;; Proyecto: Generador Automatico de Planos de Pilotes en AutoCAD
;;; ==========================================================================

(defun pg:default-settings ()
  (list
    ;; Unidades de proyecto en Model Space (1:1 real)
    ;; ms_unit: "m" (metros), "cm" (centimetros) o "mm" (milimetros)
    (cons 'ms_unit           "cm")
    ;; Unidad preferida para mostrar cotas de dimensiones y longitudes
    (cons 'dim_unit          "cm")
    (cons 'len_unit          "cm")
    (cons 'bar_unit          "mm")
    ;; Prefijo de capas (evita colisiones en plantillas de usuario)
    (cons 'layer_prefix      "PIL-")
    ;; Respetar estilos/capas existentes en plantilla del usuario (1 = Si, 0 = No)
    (cons 'respect_template  "1")
    ;; Mantener desplazamientos manuales de textos/cotas al actualizar (1 = Si, 0 = No)
    (cons 'keep_manual_offs  "1")
    ;; Separacion horizontal entre columnas de pilotes en Model Space (cm)
    (cons 'pile_spacing_cm   "260")
    ;; Punto base de insercion en Model Space
    (cons 'origin_x          "0")
    (cons 'origin_y          "0")
    ;; Configuracion de texto y cotas (alturas EN PAPEL en mm)
    (cons 'text_style        "PILOTES_TXT")
    (cons 'text_font         "arial.ttf")
    (cons 'text_h_mm         "2.2")
    (cons 'title_h_mm        "3.2")
    (cons 'dim_style         "PILOTES_DIM")
    (cons 'dim_arrow_mm      "1.8")
    (cons 'dim_txt_mm        "2.0")
    ;; Escalas por defecto
    (cons 'scale_long_def    "1:25")
    (cons 'scale_sec_def     "1:20")
    ;; Formato y Layout por defecto
    (cons 'paper_format      "A1")
    (cons 'paper_orient      "H")     ; H = Horizontal, V = Vertical
    (cons 'paper_w_mm        "841")
    (cons 'paper_h_mm        "594")
    (cons 'margin_left_mm    "20")
    (cons 'margin_right_mm   "10")
    (cons 'margin_top_mm     "10")
    (cons 'margin_bottom_mm  "10")
    (cons 'titleblock_w_mm   "105")
    (cons 'add_titleblock    "1")
    (cons 'plotter_name      "DWG To PDF.pc3")
    (cons 'ctb_name          "monochrome.ctb")
    (cons 'layout_prefix     "PILOTES-")
    ;; Datos del rotulo / proyecto (solo si se genera cajetin automatico)
    (cons 'proj_name         "PROYECTO ESTRUCTURAL")
    (cons 'proj_sub          "DETALLE DE PILOTES")
    (cons 'proj_num          "")
    (cons 'proj_author       "")
    (cons 'proj_sheet_pref   "02-E")
    (cons 'proj_notes        "ACERO: ADN-420 / HORMIGON: H-25 / RECUBRIMIENTO: SEGUN ESPECIFICACION")
    ;; Espesores de linea (en centesimas de mm para DXF 370)
    (cons 'lw_concrete       "35")
    (cons 'lw_longbar        "40")
    (cons 'lw_spiral         "20")
    (cons 'lw_dim            "13")
    (cons 'lw_axis           "13")
    (cons 'lw_text           "18")
  )
)

;;; Definicion de capas independientes
;;; (clave-rol  sufijo  colorACI  linetype  lineweight-key  plottable)
(defun pg:layer-specs ()
  '(
    (CONCRETE   "HORMIGON"        7   "Continuous"  lw_concrete  1)
    (HATCH      "HORMIGON-HATCH"  8   "Continuous"  lw_dim       1)
    (PROJECTION "PROYECCION"      8   "DASHED"      lw_dim       1)
    (LONGBAR    "ARM-LONGITUDINAL" 1  "Continuous"  lw_longbar   1)
    (SPIRAL     "ARM-ESPIRAL"     3   "Continuous"  lw_spiral    1)
    (STIRRUP    "ARM-ESTRIBOS"    5   "Continuous"  lw_spiral    1)
    (SEPARATOR  "SEPARADORES"     6   "Continuous"  lw_spiral    1)
    (DIM        "COTAS"           2   "Continuous"  lw_dim       1)
    (TEXT       "TEXTOS"          7   "Continuous"  lw_text      1)
    (REF        "REFERENCIAS"     4   "Continuous"  lw_text      1)
    (AXIS       "EJES"            8   "CENTER"      lw_axis      1)
    (CUTLINE    "CORTES"          7   "DASHDOT"     lw_axis      1)
    (FRAME      "MARCO-LAMINA"    7   "Continuous"  lw_concrete  1)
    (VPORT      "VIEWPORTS"       8   "Continuous"  lw_dim       0)
  )
)

(defun pg:layer-name (role settings / pref spec)
  (setq pref (pg:aget 'layer_prefix settings "PIL-"))
  (setq spec (assoc role (pg:layer-specs)))
  (if spec
    (strcat pref (cadr spec))
    (strcat pref "GENERAL")
  )
)

;;; Formatos normalizados ISO de lamina (mm) en orientacion horizontal
(defun pg:paper-formats ()
  '(
    ("A4" 297.0 210.0 "ISO_full_bleed_A4_(297.00_x_210.00_MM)")
    ("A3" 420.0 297.0 "ISO_full_bleed_A3_(420.00_x_297.00_MM)")
    ("A2" 594.0 420.0 "ISO_full_bleed_A2_(594.00_x_420.00_MM)")
    ("A1" 841.0 594.0 "ISO_full_bleed_A1_(841.00_x_594.00_MM)")
    ("A0" 1189.0 841.0 "ISO_full_bleed_A0_(1189.00_x_841.00_MM)")
    ("PERSONALIZADO" 841.0 594.0 "")
  )
)

(defun pg:paper-size (settings / fmt orient spec w h)
  (setq fmt (strcase (pg:aget 'paper_format settings "A1")))
  (setq orient (strcase (pg:aget 'paper_orient settings "H")))
  (if (= fmt "PERSONALIZADO")
    (progn
      (setq w (pg:to-real (pg:aget 'paper_w_mm settings "841") 841.0))
      (setq h (pg:to-real (pg:aget 'paper_h_mm settings "594") 594.0))
    )
    (progn
      (setq spec (assoc fmt (pg:paper-formats)))
      (if spec
        (setq w (nth 1 spec) h (nth 2 spec))
        (setq w 841.0 h 594.0)
      )
    )
  )
  (if (= orient "V")
    (if (> w h) (list h w) (list w h))
    (if (< w h) (list h w) (list w h))
  )
)

(defun pg:paper-canonical-media (fmt orient / spec)
  (setq spec (assoc (strcase fmt) (pg:paper-formats)))
  (if (and spec (/= (nth 3 spec) ""))
    (if (= (strcase orient) "V")
      (pg:str-replace (pg:str-replace (nth 3 spec) "841.00_x_594.00" "594.00_x_841.00")
                      "420.00_x_297.00" "297.00_x_420.00")
      (nth 3 spec)
    )
    ""
  )
)

;;; Plantilla por defecto de una nueva tipología de pilote
(defun pg:default-pile (idStr)
  (list
    ;; --- 3.1 Identificacion y geometria ---
    (cons 'id               (if (and idStr (/= idStr "")) idStr "P1"))
    (cons 'description      "TIPOLOGIA DE PILOTE")
    (cons 'qty              "1")
    (cons 'diameter_cm      "50")
    (cons 'length_cm        "1000")
    (cons 'elev_top         "100.00")
    (cons 'elev_bot         "90.00")
    (cons 'elev_prefix      "")          ; Ej: "NTN" o ""
    (cons 'elev_unit_mode   "M")         ; "M" o "CM"
    (cons 'head_prot_cm     "0")         ; Proteccion de cabeza si corresponde
    (cons 'top_proj_cm      "80")        ; Proyeccion superior (cabezal / viga / fuste)
    (cons 'top_proj_label   "PROYECCION CABEZAL")
    (cons 'embed_bot_cm     "0")         ; Empotramiento inferior si corresponde
    (cons 'bot_setback_cm   "60")        ; Distancia desde fondo a inicio de armadura longitudinal
    (cons 'top_anch_cm      "60")        ; Longitud de anclaje superior dentro de proyeccion
    (cons 'top_hook_cm      "0")         ; Doblez/gancho superior (0 = recto)
    (cons 'bot_anch_cm      "0")         ; Anclaje / doblez inferior (0 = recto)
    ;; --- 3.2 Armadura longitudinal ---
    (cons 'long_qty         "9")
    (cons 'long_diam_mm     "12")
    (cons 'long_total_cm    "0")         ; 0 = usa length_cm - bot_setback_cm + top_anch_cm
    (cons 'cover_cm         "5")
    (cons 'long_mark        "1")
    (cons 'long_sec_mode    "UNIFORME")  ; UNIFORME | MANUAL
    (cons 'long_angles_aa   "")          ; Vacio = automatico; ej "90,50,10,..."
    (cons 'long_angles_bb   "")          ; Vacio = igual a AA / automatico
    ;; Opcional: segundo grupo de barras (diferente diametro/cantidad en Corte B-B o adicional)
    (cons 'bb_diff_enabled  "0")         ; 1 = Corte B-B independiente
    (cons 'bb_long_qty      "9")
    (cons 'bb_long_diam_mm  "12")
    (cons 'bb_long_mark     "1")
    (cons 'bb_extra_qty     "0")         ; Barras adicionales opcionales en seccion
    (cons 'bb_extra_diam_mm "12")
    (cons 'bb_extra_mark    "4")
    ;; --- 3.3 Armadura transversal / espiral (hasta 3+ tramos libres) ---
    ;; Ordenado de arriba hacia abajo: Zona 1 (superior), Zona 2 (central), Zona 3 (inferior)
    (cons 'zones_str        "ESPIRAL|6|10|100|2|ZONA SUP;ESPIRAL|6|20|840|3|ZONA INF")
    (cons 'trans_end_turns  "1")         ; Dibujar remate / cierre horizontal en extremos (1/0)
    (cons 'sec_aa_offset_cm "50")        ; Profundidad corte A-A desde cabeza de pilote
    (cons 'sec_bb_offset_cm "500")       ; Profundidad corte B-B desde cabeza de pilote
    ;; --- 3.4 Separadores ---
    (cons 'sep_enabled      "1")
    (cons 'sep_per_level    "4")
    (cons 'sep_spacing_cm   "120")
    (cons 'sep_per_pile     "32")
    (cons 'sep_diam_cm      "5")
    (cons 'sep_mark         "")          ; Opcional, ej: "A9" o "5"
    (cons 'sep_note         "SEPARADORES")
    (cons 'sep_draw_marks   "1")         ; 1 = dibujar indicadores de separadores en vista longitudinal
    ;; --- 4. Representacion grafica ---
    (cons 'gen_long         "1")
    (cons 'gen_sec_aa       "1")
    (cons 'gen_sec_bb       "1")
    (cons 'gen_sep_box      "1")
    (cons 'gen_qty_box      "1")
    (cons 'gen_dims         "1")
    (cons 'gen_refs         "1")
    (cons 'hatch_color      "4")         ; Color ACI relleno de hormigon
    (cons 'hatch_enabled    "1")
    (cons 'hatch_pattern    "SOLID")     ; SOLID o ANSI31 o AR-CONC
    (cons 'scale_long       "1:25")
    (cons 'scale_sec        "1:20")
    (cons 'view_num_start   "1")
    ;; --- Control interno parametrico ---
    (cons 'pos_x            "0")
    (cons 'pos_y            "0")
    (cons 'revision_tag     "")          ; Ej: "1" para triangulo de modificacion
    (cons 'revision_note    "")
    (cons 'sheet_index      "1")
  )
)

(princ)
