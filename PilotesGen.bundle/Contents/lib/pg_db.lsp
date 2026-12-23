;;; ==========================================================================
;;; pg_db.lsp - Base de datos parametrica dentro del DWG (NOD + XRecord + XData)
;;; Permite persistencia, actualizacion parametrica por ID y preservacion
;;; de desplazamientos manuales en anotaciones sin tocar otras tipologias.
;;; ==========================================================================

(setq *PG_APPID* "PILOTES_GEN")
(setq *PG_NOD_KEY* "PILOTES_GEN_DATA")

;;; --- Registro de XData ---

(defun pg:ensure-regapp ()
  (if (not (tblsearch "APPID" *PG_APPID*))
    (regapp *PG_APPID*)
  )
  T
)

;;; --- Etiquetado XData de entidades ---
;;; Estructura:
;;;   1001 "PILOTES_GEN"
;;;   1000 <pileId>
;;;   1000 <role>       (ej: CONCRETE, LONGBAR, SPIRAL, DIM_LEN, TEXT_REBAR, etc.)
;;;   1000 <key>        (identificador estable dentro del pilote)
;;;   1000 <genX,genY>  (posicion original generada para detectar ajustes manuales)

(defun pg:tag-entity (ent pileId role key genPt / edata xdata gx gy)
  (if ent
    (progn
      (pg:ensure-regapp)
      (setq edata (entget ent))
      (if edata
        (progn
          (setq gx (if genPt (rtos (float (car genPt)) 2 4) "0"))
          (setq gy (if genPt (rtos (float (cadr genPt)) 2 4) "0"))
          (setq xdata
            (list
              (list -3
                (list *PG_APPID*
                  (cons 1000 (pg:to-str pileId))
                  (cons 1000 (pg:to-str role))
                  (cons 1000 (pg:to-str key))
                  (cons 1000 (strcat gx "," gy))
                )
              )
            )
          )
          (entmod (append edata xdata))
          ent
        )
        nil
      )
    )
    nil
  )
)

(defun pg:get-entity-xdata (ent / ed xd app)
  (if ent
    (progn
      (setq ed (entget ent (list *PG_APPID*)))
      (setq xd (assoc -3 ed))
      (if xd
        (progn
          (setq app (assoc *PG_APPID* (cdr xd)))
          (if app
            (mapcar 'cdr (cdr app))
            nil
          )
        )
        nil
      )
    )
    nil
  )
)

;;; --- Acceso a entidades de un pilote por ID ---

(defun pg:get-pile-entities (pileId / ss i ent xd out)
  (setq out nil)
  (if (tblsearch "APPID" *PG_APPID*)
    (progn
      (setq ss (ssget "_X" (list (list -3 (list *PG_APPID*)))))
      (if ss
        (progn
          (setq i 0)
          (while (< i (sslength ss))
            (setq ent (ssname ss i))
            (setq xd (pg:get-entity-xdata ent))
            (if (and xd (= (strcase (nth 0 xd)) (strcase pileId)))
              (setq out (cons ent out))
            )
            (setq i (1+ i))
          )
        )
      )
    )
  )
  (reverse out)
)

;;; Punto de referencia actual de una entidad anotativa (para detectar ediciones manuales)
(defun pg:entity-anchor-pt (ent / ed etype p10 p11)
  (setq ed (entget ent))
  (setq etype (cdr (assoc 0 ed)))
  (cond
    ((= etype "TEXT")
     (setq p11 (cdr (assoc 11 ed)))
     (setq p10 (cdr (assoc 10 ed)))
     (if (and p11 (or (> (abs (car p11)) 1e-6) (> (abs (cadr p11)) 1e-6)))
       p11
       p10
     )
    )
    ((= etype "MTEXT") (cdr (assoc 10 ed)))
    ((= etype "DIMENSION") (cdr (assoc 11 ed)))
    ((= etype "INSERT") (cdr (assoc 10 ed)))
    (T nil)
  )
)

;;; Captura desplazamientos manuales (delta dx,dy) hechos por el usuario
(defun pg:capture-manual-offsets (pileId / ents xd role key gstr parts gx gy curPt dx dy offs)
  (setq offs nil)
  (setq ents (pg:get-pile-entities pileId))
  (foreach ent ents
    (setq xd (pg:get-entity-xdata ent))
    (if (and xd (>= (length xd) 4))
      (progn
        (setq role (nth 1 xd)
              key  (nth 2 xd)
              gstr (nth 3 xd))
        (if (member role '("TEXT" "MTEXT" "DIM" "REF" "TITLE" "SEPBOX" "QTYBOX" "CAPTION" "DATUM"))
          (progn
            (setq parts (pg:str-split gstr ","))
            (if (>= (length parts) 2)
              (progn
                (setq gx (pg:to-real (nth 0 parts) nil))
                (setq gy (pg:to-real (nth 1 parts) nil))
                (setq curPt (pg:entity-anchor-pt ent))
                (if (and gx gy curPt)
                  (progn
                    (setq dx (- (car curPt) gx))
                    (setq dy (- (cadr curPt) gy))
                    (if (or (> (abs dx) 1e-3) (> (abs dy) 1e-3))
                      (setq offs
                        (cons
                          (cons (read (strcat role "|" key))
                                (strcat (rtos dx 2 4) "," (rtos dy 2 4)))
                          offs
                        )
                      )
                    )
                  )
                )
              )
            )
          )
        )
      )
    )
  )
  (reverse offs)
)

(defun pg:lookup-offset (offs role key / sym val parts)
  (if offs
    (progn
      (setq sym (read (strcat role "|" key)))
      (setq val (pg:aget sym offs nil))
      (if val
        (progn
          (setq parts (pg:str-split val ","))
          (if (>= (length parts) 2)
            (list (pg:to-real (nth 0 parts) 0.0)
                  (pg:to-real (nth 1 parts) 0.0))
            '(0.0 0.0)
          )
        )
        '(0.0 0.0)
      )
    )
    '(0.0 0.0)
  )
)

(defun pg:delete-pile-entities (pileId / ents cnt)
  (setq ents (pg:get-pile-entities pileId) cnt 0)
  (foreach ent ents
    (if (entget ent)
      (progn
        (vl-catch-all-apply 'entdel (list ent))
        (setq cnt (1+ cnt))
      )
    )
  )
  cnt
)

;;; --- Named Object Dictionary (NOD) + XRecord ---

(defun pg:get-nod-dict (/ nod dict)
  (setq nod (namedobjdict))
  (setq dict (dictsearch nod *PG_NOD_KEY*))
  (if dict
    (cdr (assoc -1 dict))
    (progn
      (setq dict (entmakex '((0 . "DICTIONARY") (100 . "AcDbDictionary"))))
      (dictadd nod *PG_NOD_KEY* dict)
    )
  )
)

(defun pg:nod-write-str (recKey dataStr / dict old chunks dxf xrec)
  (setq dict (pg:get-nod-dict))
  (setq old (dictsearch dict recKey))
  (if old
    (progn
      (dictremove dict recKey)
      (vl-catch-all-apply 'entdel (list (cdr (assoc -1 old))))
    )
  )
  (setq chunks (pg:split-chunks dataStr 200))
  (setq dxf (list '(0 . "XRECORD") '(100 . "AcDbXrecord")))
  (foreach ch chunks
    (setq dxf (append dxf (list (cons 300 ch))))
  )
  (setq xrec (entmakex dxf))
  (if xrec
    (dictadd dict recKey xrec)
    nil
  )
)

(defun pg:nod-read-str (recKey / dict item xdata out)
  (setq dict (dictsearch (namedobjdict) *PG_NOD_KEY*))
  (if (not dict)
    nil
    (progn
      (setq item (dictsearch (cdr (assoc -1 dict)) recKey))
      (if (not item)
        nil
        (progn
          (setq out "")
          (foreach pair item
            (if (= (car pair) 300)
              (setq out (strcat out (cdr pair)))
            )
          )
          out
        )
      )
    )
  )
)

(defun pg:nod-delete-key (recKey / dict old)
  (setq dict (dictsearch (namedobjdict) *PG_NOD_KEY*))
  (if dict
    (progn
      (setq old (dictsearch (cdr (assoc -1 dict)) recKey))
      (if old
        (progn
          (dictremove (cdr (assoc -1 dict)) recKey)
          (vl-catch-all-apply 'entdel (list (cdr (assoc -1 old))))
          T
        )
        nil
      )
    )
    nil
  )
)

;;; --- Configuracion global persistida en el DWG ---

(defun pg:load-settings (/ raw saved defs)
  (setq defs (pg:default-settings))
  (setq raw (pg:nod-read-str "SETTINGS"))
  (if (and raw (/= raw ""))
    (progn
      (setq saved (pg:deserialize-alist raw))
      (foreach p saved
        (setq defs (pg:aset (car p) (cdr p) defs))
      )
    )
  )
  defs
)

(defun pg:save-settings (settings)
  (pg:nod-write-str "SETTINGS" (pg:serialize-alist settings))
)

;;; --- Catalogo de tipologias de pilotes persistidas en el DWG ---

(defun pg:get-pile-ids (/ raw parts out)
  (setq raw (pg:nod-read-str "ORDER"))
  (setq out nil)
  (if (and raw (/= (pg:str-trim raw) ""))
    (progn
      (setq parts (pg:str-split raw "|"))
      (foreach p parts
        (if (/= (pg:str-trim p) "")
          (setq out (cons (pg:str-trim p) out))
        )
      )
      (reverse out)
    )
    nil
  )
)

(defun pg:save-pile-ids (ids)
  (pg:nod-write-str "ORDER" (pg:str-join ids "|"))
)

(defun pg:pile-record-key (pileId)
  (strcat "PILE_" (strcase (pg:str-replace (pg:str-trim pileId) " " "_")))
)

(defun pg:offsets-record-key (pileId)
  (strcat "OFFS_" (strcase (pg:str-replace (pg:str-trim pileId) " " "_")))
)

(defun pg:load-pile (pileId / raw saved defs)
  (setq defs (pg:default-pile pileId))
  (setq raw (pg:nod-read-str (pg:pile-record-key pileId)))
  (if (and raw (/= raw ""))
    (progn
      (setq saved (pg:deserialize-alist raw))
      (foreach p saved
        (setq defs (pg:aset (car p) (cdr p) defs))
      )
      defs
    )
    nil
  )
)

(defun pg:save-pile (pile / id ids)
  (setq id (strcase (pg:str-trim (pg:aget 'id pile ""))))
  (if (= id "")
    nil
    (progn
      (setq pile (pg:aset 'id id pile))
      (pg:nod-write-str (pg:pile-record-key id) (pg:serialize-alist pile))
      (setq ids (pg:get-pile-ids))
      (if (not (member id ids))
        (progn
          (setq ids (append ids (list id)))
          (pg:save-pile-ids ids)
        )
      )
      id
    )
  )
)

(defun pg:delete-pile-record (pileId / id ids newIds)
  (setq id (strcase (pg:str-trim pileId)))
  (pg:nod-delete-key (pg:pile-record-key id))
  (pg:nod-delete-key (pg:offsets-record-key id))
  (setq ids (pg:get-pile-ids) newIds nil)
  (foreach x ids
    (if (/= (strcase x) id)
      (setq newIds (cons x newIds))
    )
  )
  (pg:save-pile-ids (reverse newIds))
  T
)

(defun pg:load-offsets (pileId / raw)
  (setq raw (pg:nod-read-str (pg:offsets-record-key pileId)))
  (if (and raw (/= raw ""))
    (pg:deserialize-alist raw)
    nil
  )
)

(defun pg:save-offsets (pileId offs)
  (if offs
    (pg:nod-write-str (pg:offsets-record-key pileId) (pg:serialize-alist offs))
    (pg:nod-delete-key (pg:offsets-record-key pileId))
  )
)

(defun pg:load-all-piles (/ ids out p)
  (setq ids (pg:get-pile-ids) out nil)
  (foreach id ids
    (setq p (pg:load-pile id))
    (if p (setq out (cons p out)))
  )
  (reverse out)
)

(defun pg:next-pile-id (/ ids n cand)
  (setq ids (mapcar 'strcase (pg:get-pile-ids)))
  (setq n 1 cand (strcat "P" (itoa n)))
  (while (member cand ids)
    (setq n (1+ n))
    (setq cand (strcat "P" (itoa n)))
  )
  cand
)

;;; Posicion automatica en Model Space (evita superposicion entre tipologias)
(defun pg:compute-next-origin (settings / ids spacing ox oy idx)
  (setq ids (pg:get-pile-ids))
  (setq spacing (pg:cm->ms (pg:to-real (pg:aget 'pile_spacing_cm settings "260") 260.0) settings))
  (setq ox (pg:to-real (pg:aget 'origin_x settings "0") 0.0))
  (setq oy (pg:to-real (pg:aget 'origin_y settings "0") 0.0))
  (setq idx (length ids))
  (list (+ ox (* idx spacing)) oy)
)

;;; --- Exportacion / Importacion de presets (.pgd) ---
;;; Formato texto simple con secciones [SETTINGS] y [PILE:<ID>]

(defun pg:export-presets (filepath settings piles / fh)
  (setq fh (open filepath "w"))
  (if (not fh)
    nil
    (progn
      (write-line "; PILOTES_GEN PRESET FILE v1.0" fh)
      (write-line "[SETTINGS]" fh)
      (foreach ln (pg:str-split (pg:serialize-alist settings) "\n")
        (write-line ln fh)
      )
      (foreach p piles
        (write-line (strcat "\n[PILE:" (pg:aget 'id p "P1") "]") fh)
        (foreach ln (pg:str-split (pg:serialize-alist p) "\n")
          (write-line ln fh)
        )
      )
      (close fh)
      T
    )
  )
)

(defun pg:import-presets (filepath / fh line section buf curId newSettings newPiles finalize)
  (setq fh (open filepath "r"))
  (if (not fh)
    nil
    (progn
      (setq section nil buf "" curId nil newSettings nil newPiles nil)

      (defun pg:_flush-section ()
        (cond
          ((= section "SETTINGS")
           (setq newSettings (pg:deserialize-alist buf))
          )
          ((= section "PILE")
           (if (/= buf "")
             (setq newPiles (cons (pg:deserialize-alist buf) newPiles))
           )
          )
        )
        (setq buf "")
      )

      (while (setq line (read-line fh))
        (setq line (vl-string-trim "\r" line))
        (cond
          ((or (= (pg:str-trim line) "") (= (substr (pg:str-trim line) 1 1) ";"))
           nil
          )
          ((= (pg:str-upper (pg:str-trim line)) "[SETTINGS]")
           (pg:_flush-section)
           (setq section "SETTINGS" curId nil)
          )
          ((and (= (substr (pg:str-trim line) 1 6) "[PILE:")
                (= (substr (pg:str-trim line) (strlen (pg:str-trim line)) 1) "]"))
           (pg:_flush-section)
           (setq section "PILE")
           (setq curId (substr (pg:str-trim line) 7 (- (strlen (pg:str-trim line)) 7)))
          )
          (T
           (if (= buf "")
             (setq buf line)
             (setq buf (strcat buf "\n" line))
           )
          )
        )
      )
      (pg:_flush-section)
      (close fh)
      (list (cons 'settings newSettings)
            (cons 'piles (reverse newPiles)))
    )
  )
)

(princ)
