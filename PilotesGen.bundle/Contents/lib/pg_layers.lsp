;;; ==========================================================================
;;; pg_layers.lsp - Creacion no destructiva de capas, tipos de linea y estilos
;;; Respeta las capas, estilos de texto y cota existentes cuando se usa una
;;; plantilla DWG del usuario (respect_template = "1").
;;; ==========================================================================

(defun pg:ensure-linetype (ltName / )
  (if (and ltName (/= ltName "") (/= (strcase ltName) "CONTINUOUS"))
    (if (not (tblsearch "LTYPE" ltName))
      (vl-catch-all-apply
        'vla-load
        (list (vla-get-Linetypes (pg:doc)) ltName "acadiso.lin")
      )
    )
  )
  ;; Fallback si acadiso.lin no se encuentra
  (if (and ltName (/= ltName "") (/= (strcase ltName) "CONTINUOUS")
           (not (tblsearch "LTYPE" ltName)))
    (vl-catch-all-apply
      'vla-load
      (list (vla-get-Linetypes (pg:doc)) ltName "acad.lin")
    )
  )
  (if (tblsearch "LTYPE" ltName) ltName "Continuous")
)

(defun pg:ensure-layer (role settings / layName spec color lt lwKey lwVal plotFlag layersObj lay respect)
  (setq layName (pg:layer-name role settings))
  (setq respect (= (pg:aget 'respect_template settings "1") "1"))
  (if (tblsearch "LAYER" layName)
    ;; Si ya existe la capa y respect_template esta activo, NO se modifica
    (if (not respect)
      (progn
        (setq spec (assoc role (pg:layer-specs)))
        (if spec
          (progn
            (setq color (nth 2 spec)
                  lt (pg:ensure-linetype (nth 3 spec))
                  lwKey (nth 4 spec)
                  lwVal (pg:to-int (pg:aget lwKey settings "18") 18)
                  plotFlag (nth 5 spec))
            (setq lay (vla-item (vla-get-Layers (pg:doc)) layName))
            (vl-catch-all-apply 'vla-put-Color (list lay color))
            (vl-catch-all-apply 'vla-put-Linetype (list lay lt))
            (vl-catch-all-apply 'vla-put-Lineweight (list lay lwVal))
            (vl-catch-all-apply 'vla-put-Plottable (list lay (if (= plotFlag 1) :vlax-true :vlax-false)))
          )
        )
      )
    )
    ;; Crear nueva capa
    (progn
      (setq spec (assoc role (pg:layer-specs)))
      (setq color    (if spec (nth 2 spec) 7)
            lt       (pg:ensure-linetype (if spec (nth 3 spec) "Continuous"))
            lwKey    (if spec (nth 4 spec) 'lw_text)
            lwVal    (pg:to-int (pg:aget lwKey settings "18") 18)
            plotFlag (if spec (nth 5 spec) 1))
      (setq layersObj (vla-get-Layers (pg:doc)))
      (setq lay (vla-add layersObj layName))
      (vl-catch-all-apply 'vla-put-Color (list lay color))
      (vl-catch-all-apply 'vla-put-Linetype (list lay lt))
      (vl-catch-all-apply 'vla-put-Lineweight (list lay lwVal))
      (vl-catch-all-apply 'vla-put-Plottable (list lay (if (= plotFlag 1) :vlax-true :vlax-false)))
    )
  )
  layName
)

(defun pg:ensure-all-layers (settings)
  (foreach spec (pg:layer-specs)
    (pg:ensure-layer (car spec) settings)
  )
  T
)

(defun pg:ensure-text-style (settings / styleName fontName respect styles st)
  (setq styleName (pg:aget 'text_style settings "PILOTES_TXT"))
  (setq fontName  (pg:aget 'text_font  settings "arial.ttf"))
  (setq respect   (= (pg:aget 'respect_template settings "1") "1"))
  (if (tblsearch "STYLE" styleName)
    styleName
    (progn
      (setq styles (vla-get-TextStyles (pg:doc)))
      (setq st (vl-catch-all-apply 'vla-add (list styles styleName)))
      (if (not (vl-catch-all-error-p st))
        (progn
          (vl-catch-all-apply 'vla-SetFont (list st fontName :vlax-false :vlax-false 0 34))
          (vl-catch-all-apply 'vla-put-Height (list st 0.0))
          (vl-catch-all-apply 'vla-put-Width (list st 0.90))
        )
      )
      (if (tblsearch "STYLE" styleName) styleName (getvar "TEXTSTYLE"))
    )
  )
)

;;; Crea estilo de cota especifico sin modificar el estilo actual del usuario
(defun pg:ensure-dim-style (settings scaleDenom / baseName dsName txtStyle txtH arrH msFactor txtMs arrMs)
  (setq baseName (pg:aget 'dim_style settings "PILOTES_DIM"))
  (setq dsName (strcat baseName "_" (pg:fmt-num scaleDenom 0)))
  (if (tblsearch "DIMSTYLE" dsName)
    dsName
    (progn
      (setq txtStyle (pg:ensure-text-style settings))
      (setq txtH (pg:to-real (pg:aget 'dim_txt_mm settings "2.0") 2.0))
      (setq arrH (pg:to-real (pg:aget 'dim_arrow_mm settings "1.8") 1.8))
      ;; Tamano en Model Space = tamano papel (mm) * denominador escala -> convertir a ms_unit
      (setq msFactor (pg:mm->ms scaleDenom settings))
      (setq txtMs (* txtH msFactor))
      (setq arrMs (* arrH msFactor))
      (entmake
        (list
          '(0 . "DIMSTYLE")
          '(100 . "AcDbSymbolTableRecord")
          '(100 . "AcDbDimStyleTableRecord")
          (cons 2 dsName)
          '(70 . 0)
          (cons 3  "")          ; sufijo vacio
          (cons 40 1.0)         ; DIMSCALE
          (cons 41 arrMs)       ; DIMASZ
          (cons 42 (* 0.5 arrMs)) ; DIMEXO
          (cons 43 (* 3.0 arrMs)) ; DIMDLI
          (cons 44 (* 0.7 arrMs)) ; DIMEXE
          (cons 47 0.0)
          (cons 73 0)           ; DIMTIH = alineado con cota
          (cons 74 0)           ; DIMTOH = alineado con cota
          (cons 77 1)           ; DIMTAD = arriba de linea de cota
          (cons 140 txtMs)      ; DIMTXT
          (cons 141 (* 0.5 arrMs)) ; DIMCEN
          (cons 147 (* 0.35 txtMs)) ; DIMGAP
          (cons 172 1)          ; DIMTOFL
          (cons 176 2)          ; DIMCLRD = color por bloque/capa (2 = amarillo)
          (cons 177 2)          ; DIMCLRE
          (cons 178 7)          ; DIMCLRT = texto blanco/negro
          (cons 271 0)          ; DIMDEC = 0 decimales por defecto (se sobreescribe si hace falta)
          (cons 279 2)          ; DIMTMOVE = texto editable libremente
          (cons 280 0)
          (cons 340 (tblobjname "STYLE" txtStyle))
        )
      )
      (if (tblsearch "DIMSTYLE" dsName) dsName (getvar "DIMSTYLE"))
    )
  )
)

;;; Crea/actualiza configuracion de bloques reutilizables (triangulo de nivel, marca circular, flecha de corte)
(defun pg:ensure-blocks (settings / layRef layTxt txtStyle)
  (setq layRef (pg:ensure-layer 'REF settings))
  (setq layTxt (pg:ensure-layer 'TEXT settings))
  (setq txtStyle (pg:ensure-text-style settings))

  ;; Bloque de marca de armadura circular con atributo editable (tamano unitario: radio = 1.0)
  (if (not (tblsearch "BLOCK" "PG_MARK_BUBBLE"))
    (progn
      (entmake '((0 . "BLOCK") (2 . "PG_MARK_BUBBLE") (70 . 2) (10 0.0 0.0 0.0)))
      (entmake (list '(0 . "CIRCLE") (cons 8 layRef) '(10 0.0 0.0 0.0) '(40 . 1.0)))
      (entmake
        (list
          '(0 . "ATTDEF")
          (cons 8 layTxt)
          '(10 0.0 0.0 0.0)
          '(11 0.0 0.0 0.0)
          '(40 . 1.1)
          '(1 . "1")
          '(2 . "MARK")
          '(3 . "Numero de referencia:")
          '(70 . 0)
          '(72 . 1)
          '(74 . 2)
          (cons 7 txtStyle)
        )
      )
      (entmake '((0 . "ENDBLK")))
    )
  )

  ;; Bloque de simbolo de nivel (triangulo relleno con linea horizontal, tamano unitario = 1.0)
  (if (not (tblsearch "BLOCK" "PG_DATUM_TRI"))
    (progn
      (entmake '((0 . "BLOCK") (2 . "PG_DATUM_TRI") (70 . 0) (10 0.0 0.0 0.0)))
      (entmake
        (list
          '(0 . "SOLID")
          (cons 8 layRef)
          '(10 0.0 0.0 0.0)
          '(11 0.65 0.65 0.0)
          '(12 -0.65 0.65 0.0)
          '(13 -0.65 0.65 0.0)
        )
      )
      (entmake (list '(0 . "LINE") (cons 8 layRef) '(10 -0.9 0.0 0.0) '(11 2.2 0.0 0.0)))
      (entmake '((0 . "ENDBLK")))
    )
  )

  ;; Bloque de triangulo de revision (como el Δ1 rojo en el PDF)
  (if (not (tblsearch "BLOCK" "PG_REV_TRI"))
    (progn
      (entmake '((0 . "BLOCK") (2 . "PG_REV_TRI") (70 . 2) (10 0.0 0.0 0.0)))
      (entmake
        (list
          '(0 . "LWPOLYLINE")
          '(100 . "AcDbEntity")
          (cons 8 layRef)
          '(62 . 1)
          '(100 . "AcDbPolyline")
          '(90 . 3)
          '(70 . 1)
          '(10 -0.95 -0.60)
          '(10  0.95 -0.60)
          '(10  0.00  1.05)
        )
      )
      (entmake
        (list
          '(0 . "ATTDEF")
          (cons 8 layTxt)
          '(62 . 1)
          '(10 0.0 -0.15 0.0)
          '(11 0.0 -0.15 0.0)
          '(40 . 0.9)
          '(1 . "1")
          '(2 . "REV")
          '(3 . "Revision:")
          '(70 . 0)
          '(72 . 1)
          '(74 . 2)
          (cons 7 txtStyle)
        )
      )
      (entmake '((0 . "ENDBLK")))
    )
  )
  T
)

(princ)
