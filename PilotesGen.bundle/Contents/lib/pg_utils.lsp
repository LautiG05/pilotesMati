;;; ==========================================================================
;;; pg_utils.lsp - Utilidades generales, conversion de unidades y serializacion
;;; Proyecto: Generador Automatico de Planos de Pilotes en AutoCAD
;;; Version: 1.0.0
;;; ==========================================================================

(vl-load-com)

;;; --- Manejo de listas de asociacion (alists) ---

(defun pg:aget (key alist default / pair)
  (setq pair (assoc key alist))
  (if pair (cdr pair) default)
)

(defun pg:aset (key val alist / pair)
  (setq pair (assoc key alist))
  (if pair
    (subst (cons key val) pair alist)
    (append alist (list (cons key val)))
  )
)

;;; --- Conversion de strings / numeros ---

(defun pg:to-str (v / tp)
  (setq tp (type v))
  (cond
    ((= tp 'STR) v)
    ((= tp 'INT) (itoa v))
    ((= tp 'REAL) (rtos v 2 6))
    ((= tp 'SYM) (vl-symbol-name v))
    ((null v) "")
    (T (vl-princ-to-string v))
  )
)

(defun pg:to-real (v default / s n)
  (cond
    ((= (type v) 'REAL) v)
    ((= (type v) 'INT) (float v))
    ((= (type v) 'STR)
     (setq s (vl-string-trim " \t\r\n" v))
     (setq s (vl-string-translate "," "." s))
     (if (= s "")
       default
       (progn
         (setq n (distof s 2))
         (if n n default)
       )
     )
    )
    (T default)
  )
)

(defun pg:to-int (v default / r)
  (cond
    ((= (type v) 'INT) v)
    ((= (type v) 'REAL) (fix (if (>= v 0.0) (+ v 0.5) (- v 0.5))))
    ((= (type v) 'STR)
     (setq r (pg:to-real v nil))
     (if r
       (fix (if (>= r 0.0) (+ r 0.5) (- r 0.5)))
       default
     )
    )
    (T default)
  )
)

(defun pg:fmt-num (v dec / s pos)
  ;; Formatea un real eliminando ceros innecesarios a la derecha
  (if (null dec) (setq dec 2))
  (setq s (rtos (float v) 2 dec))
  (if (vl-string-search "." s)
    (progn
      (while (and (> (strlen s) 1) (= (substr s (strlen s) 1) "0"))
        (setq s (substr s 1 (1- (strlen s))))
      )
      (if (= (substr s (strlen s) 1) ".")
        (setq s (substr s 1 (1- (strlen s))))
      )
    )
  )
  s
)

(defun pg:fmt-elev (v dec pref / s)
  (if (null dec) (setq dec 2))
  (setq s (rtos (float v) 2 dec))
  (if (and pref (/= pref ""))
    (strcat pref " " s)
    s
  )
)

(defun pg:str-split (str delim / pos res len)
  (setq res nil len (strlen delim))
  (while (setq pos (vl-string-search delim str))
    (setq res (cons (substr str 1 pos) res))
    (setq str (substr str (+ pos len 1)))
  )
  (reverse (cons str res))
)

(defun pg:str-join (lst delim / out first)
  (setq out "" first T)
  (foreach item lst
    (if first
      (setq out (pg:to-str item) first nil)
      (setq out (strcat out delim (pg:to-str item)))
    )
  )
  out
)

(defun pg:str-trim (s)
  (if (= (type s) 'STR)
    (vl-string-trim " \t\r\n" s)
    ""
  )
)

(defun pg:str-upper (s)
  (if (= (type s) 'STR) (strcase s) "")
)

(defun pg:str-replace (str old new / pos out olen)
  (setq out "" olen (strlen old))
  (if (= olen 0)
    str
    (progn
      (while (setq pos (vl-string-search old str))
        (setq out (strcat out (substr str 1 pos) new))
        (setq str (substr str (+ pos olen 1)))
      )
      (strcat out str)
    )
  )
)

;;; --- Funciones matematicas ---

(defun pg:deg->rad (deg)
  (* (float deg) (/ pi 180.0))
)

(defun pg:rad->deg (rad)
  (* (float rad) (/ 180.0 pi))
)

(defun pg:min-val (a b) (if (< a b) a b))
(defun pg:max-val (a b) (if (> a b) a b))

(defun pg:clamp (val lo hi)
  (cond
    ((< val lo) lo)
    ((> val hi) hi)
    (T val)
  )
)

(defun pg:pt2 (x y) (list (float x) (float y) 0.0))
(defun pg:pt3 (x y z) (list (float x) (float y) (float z)))

(defun pg:pt-add (p dx dy)
  (list (+ (car p) (float dx))
        (+ (cadr p) (float dy))
        (if (caddr p) (float (caddr p)) 0.0))
)

(defun pg:pt-dist2d (p1 p2)
  (sqrt (+ (expt (- (car p2) (car p1)) 2)
           (expt (- (cadr p2) (cadr p1)) 2)))
)

;;; --- Conversiones de Unidades ---
;;; Factor multiplicador para convertir a UNIDADES DE MODEL SPACE (m, cm o mm)

(defun pg:unit-to-ms-factor (fromUnit msUnit / fFrom fMs)
  ;; Longitud en metros equivalente a 1 unidad
  (setq fFrom
    (cond
      ((= (strcase fromUnit) "MM") 0.001)
      ((= (strcase fromUnit) "CM") 0.01)
      ((= (strcase fromUnit) "M")  1.0)
      (T 0.01)
    )
  )
  (setq fMs
    (cond
      ((= (strcase msUnit) "MM") 0.001)
      ((= (strcase msUnit) "CM") 0.01)
      ((= (strcase msUnit) "M")  1.0)
      (T 0.01)
    )
  )
  (/ fFrom fMs)
)

(defun pg:u->ms (val fromUnit settings)
  (* (float val)
     (pg:unit-to-ms-factor fromUnit (pg:aget 'ms_unit settings "cm")))
)

(defun pg:ms->mm-factor (msUnit)
  (pg:unit-to-ms-factor msUnit "mm")
)

(defun pg:mm->ms (valMm settings)
  (pg:u->ms valMm "mm" settings)
)

(defun pg:cm->ms (valCm settings)
  (pg:u->ms valCm "cm" settings)
)

(defun pg:m->ms (valM settings)
  (pg:u->ms valM "m" settings)
)

(defun pg:unit-label (u)
  (cond
    ((= (strcase u) "MM") "mm")
    ((= (strcase u) "CM") "cm")
    ((= (strcase u) "M")  "m")
    (T "cm")
  )
)

(defun pg:ms->display (valMs targetUnit settings)
  (* (float valMs)
     (pg:unit-to-ms-factor (pg:aget 'ms_unit settings "cm") targetUnit))
)

;;; --- Conversion de texto de escala ("1:25" -> 25.0) ---

(defun pg:parse-scale (scaleStr defaultDenom / parts d)
  (if (and (= (type scaleStr) 'STR) (vl-string-search ":" scaleStr))
    (progn
      (setq parts (pg:str-split scaleStr ":"))
      (setq d (pg:to-real (cadr parts) defaultDenom))
      (if (and d (> d 0.0)) d defaultDenom)
    )
    (progn
      (setq d (pg:to-real scaleStr defaultDenom))
      (if (and d (> d 0.0)) d defaultDenom)
    )
  )
)

(defun pg:fmt-scale (denom)
  (strcat "1:" (pg:fmt-num denom 0))
)

;;; --- Conversion entre angulos personalizados y lista de reales ---

(defun pg:parse-angles (str / parts out a)
  (setq out nil)
  (if (and (= (type str) 'STR) (/= (pg:str-trim str) ""))
    (progn
      (setq parts (pg:str-split (pg:str-replace str ";" ",") ","))
      (foreach p parts
        (setq a (pg:to-real p nil))
        (if a (setq out (cons a out)))
      )
      (reverse out)
    )
    nil
  )
)

(defun pg:uniform-angles (n / out i step)
  (setq out nil)
  (if (and n (> n 0))
    (progn
      (setq step (/ 360.0 (float n)))
      (setq i 0)
      (while (< i n)
        ;; Inicia arriba (90 grados) y avanza en sentido horario como plano estructural tipico
        (setq out (cons (rem (+ 90.0 (* i step) 360.0) 360.0) out))
        (setq i (1+ i))
      )
      (reverse out)
    )
    nil
  )
)

;;; --- Parsing de tramos de armadura transversal ---
;;; Formato almacenado en texto (compatible con DCL y XRecord):
;;;   "tipo|diamMm|pasoCm|longCm|mark|desc" separados por ";"
;;; Ej: "ESPIRAL|6|10|100|2|ZONA SUP;ESPIRAL|6|20|1040|3|ZONA INF"

(defun pg:make-zone (ztype diamMm pitchCm lenCm mark label)
  (list
    (cons 'type   (strcase (pg:to-str ztype)))
    (cons 'diam   (float diamMm))
    (cons 'pitch  (float pitchCm))
    (cons 'length (float lenCm))
    (cons 'mark   (pg:to-int mark 2))
    (cons 'label  (pg:to-str label))
  )
)

(defun pg:zones->str (zones / parts)
  (setq parts nil)
  (foreach z zones
    (setq parts
      (cons
        (pg:str-join
          (list
            (pg:aget 'type z "ESPIRAL")
            (pg:fmt-num (pg:aget 'diam z 6.0) 2)
            (pg:fmt-num (pg:aget 'pitch z 15.0) 2)
            (pg:fmt-num (pg:aget 'length z 100.0) 2)
            (itoa (pg:aget 'mark z 2))
            (pg:str-replace (pg:aget 'label z "") ";" " ")
          )
          "|"
        )
        parts
      )
    )
  )
  (pg:str-join (reverse parts) ";")
)

(defun pg:str->zones (str / items out f)
  (setq out nil)
  (if (and (= (type str) 'STR) (/= (pg:str-trim str) ""))
    (progn
      (setq items (pg:str-split str ";"))
      (foreach it items
        (if (/= (pg:str-trim it) "")
          (progn
            (setq f (pg:str-split it "|"))
            (if (>= (length f) 4)
              (setq out
                (cons
                  (pg:make-zone
                    (nth 0 f)
                    (pg:to-real (nth 1 f) 6.0)
                    (pg:to-real (nth 2 f) 15.0)
                    (pg:to-real (nth 3 f) 100.0)
                    (if (>= (length f) 5) (pg:to-int (nth 4 f) 2) 2)
                    (if (>= (length f) 6) (nth 5 f) "")
                  )
                  out
                )
              )
            )
          )
        )
      )
      (reverse out)
    )
    nil
  )
)

;;; --- Serializacion segura de alist -> string (para XRecord y archivos .pgd) ---
;;; Divide en chunks de <= 200 caracteres para respetar limites DXF de grupo 300/1

(defun pg:serialize-alist (alist / lines)
  (setq lines nil)
  (foreach pair alist
    (setq lines
      (cons
        (strcat (vl-symbol-name (car pair)) "=" (pg:escape-val (cdr pair)))
        lines
      )
    )
  )
  (pg:str-join (reverse lines) "\n")
)

(defun pg:escape-val (v / s)
  (setq s (pg:to-str v))
  (setq s (pg:str-replace s "\\" "\\\\"))
  (setq s (pg:str-replace s "\n" "\\n"))
  (setq s (pg:str-replace s "\r" ""))
  s
)

(defun pg:unescape-val (s / out i len ch nxt)
  (setq out "" i 1 len (strlen s))
  (while (<= i len)
    (setq ch (substr s i 1))
    (if (and (= ch "\\") (< i len))
      (progn
        (setq nxt (substr s (1+ i) 1))
        (cond
          ((= nxt "n") (setq out (strcat out "\n") i (+ i 2)))
          ((= nxt "\\") (setq out (strcat out "\\") i (+ i 2)))
          (T (setq out (strcat out nxt) i (+ i 2)))
        )
      )
      (setq out (strcat out ch) i (1+ i))
    )
  )
  out
)

(defun pg:deserialize-alist (str / lines out pos k v)
  (setq out nil)
  (if (and (= (type str) 'STR) (/= str ""))
    (progn
      (setq lines (pg:str-split str "\n"))
      (foreach ln lines
        (setq pos (vl-string-search "=" ln))
        (if pos
          (progn
            (setq k (vl-string-trim " \t\r" (substr ln 1 pos)))
            (setq v (pg:unescape-val (substr ln (+ pos 2))))
            (if (/= k "")
              (setq out (cons (cons (read k) v) out))
            )
          )
        )
      )
      (reverse out)
    )
    nil
  )
)

(defun pg:split-chunks (str chunkSize / out i len)
  (setq out nil i 1 len (strlen str))
  (if (= len 0)
    (list "")
    (progn
      (while (<= i len)
        (setq out (cons (substr str i chunkSize) out))
        (setq i (+ i chunkSize))
      )
      (reverse out)
    )
  )
)

;;; --- Manejo seguro de Undo / Error / Variables de sistema ---

(defun pg:doc ()
  (vla-get-ActiveDocument (vlax-get-acad-object))
)

(defun pg:start-undo ()
  (vla-StartUndoMark (pg:doc))
)

(defun pg:end-undo ()
  (vla-EndUndoMark (pg:doc))
)

(defun pg:save-sysvars (names / saved)
  (setq saved nil)
  (foreach n names
    (setq saved (cons (cons n (getvar n)) saved))
  )
  saved
)

(defun pg:restore-sysvars (saved)
  (foreach p saved
    (if (not (null (cdr p)))
      (vl-catch-all-apply 'setvar (list (car p) (cdr p)))
    )
  )
)

;;; --- Circulos de numeros Unicode/texto para marcas ---

(defun pg:mark-text (n)
  (itoa (pg:to-int n 1))
)

(defun pg:symbol-phi ()
  ;; Simbolo de diametro compatible con todos los estilos SHX y TrueType de AutoCAD
  "%%c"
)

(defun pg:symbol-phi-display ()
  ;; Para UI DCL y mensajes
  "Ø"
)

;;; --- Generacion de nombre de color ACI legible ---

(defun pg:aci-colors ()
  '(
    ("4 - Cian"        . 4)
    ("1 - Rojo"        . 1)
    ("3 - Verde"       . 3)
    ("8 - Gris claro"  . 8)
    ("5 - Azul"        . 5)
    ("161 - Lavanda"   . 161)
    ("2 - Amarillo"    . 2)
    ("64 - Oliva"      . 64)
    ("30 - Naranja"    . 30)
    ("6 - Magenta"     . 6)
    ("212 - Violeta"   . 212)
    ("9 - Gris suave"  . 9)
    ("254 - Gris muy claro" . 254)
    ("7 - Blanco/Negro" . 7)
  )
)

(defun pg:aci-index-of (aci / lst idx found)
  (setq lst (pg:aci-colors) idx 0 found 0)
  (foreach p lst
    (if (= (cdr p) aci) (setq found idx))
    (setq idx (1+ idx))
  )
  found
)

(princ)
