;;; ==========================================================================
;;; pg_preview.lsp - Previsualizacion vectorial en vivo dentro del dialogo DCL
;;; Renderiza alzado longitudinal, tramos de espiral/estribos y seccion A-A
;;; directamente sobre el tile image "preview_img" usando vector_image.
;;; ==========================================================================

(defun pg:draw-preview (tileKey pile / w h pad dCm lCm covCm topProjCm botSetCm
                                        zones barQty barDiamMm hatchCol
                                        maxH scaleX scaleY sc pxW pxH cx yBot yTop yProj
                                        xL xR xCoreL xCoreR yCur z zType zPitch zLen zBot
                                        yStep dir nSteps barRingR secCx secCy secR secCoreR
                                        angs a bx by i fillCol)
  (setq w (dimx_tile tileKey))
  (setq h (dimy_tile tileKey))
  (if (or (<= w 10) (<= h 10))
    nil
    (progn
      (start_image tileKey)
      ;; Fondo oscuro tecnico estilo AutoCAD Model Space (color 250 / 0)
      (fill_image 0 0 w h 0)

      (setq pad 14)
      (setq dCm       (pg:max-val 10.0 (pg:to-real (pg:aget 'diameter_cm pile "50") 50.0)))
      (setq lCm       (pg:max-val 50.0 (pg:to-real (pg:aget 'length_cm pile "1000") 1000.0)))
      (setq covCm     (pg:clamp (pg:to-real (pg:aget 'cover_cm pile "5") 5.0) 0.5 (* 0.4 dCm)))
      (setq topProjCm (pg:max-val 0.0 (pg:to-real (pg:aget 'top_proj_cm pile "80") 80.0)))
      (setq botSetCm  (pg:max-val 0.0 (pg:to-real (pg:aget 'bot_setback_cm pile "60") 60.0)))
      (setq zones     (pg:str->zones (pg:aget 'zones_str pile "")))
      (setq barQty    (pg:to-int (pg:aget 'long_qty pile "9") 9))
      (setq barDiamMm (pg:to-real (pg:aget 'long_diam_mm pile "12") 12.0))
      (setq hatchCol  (pg:to-int (pg:aget 'hatch_color pile "4") 4))

      ;; Area izquierda (58% ancho): Vista longitudinal
      (setq maxH (- h (* 2 pad)))
      (setq scaleY (/ (float maxH) (+ lCm topProjCm 20.0)))
      ;; Ancho minimo legible para el pilote en vista previa
      (setq pxW (fix (pg:clamp (* dCm scaleY 2.4) 22.0 (* 0.28 w))))
      (setq cx (fix (* 0.30 w)))
      (setq yBot (- h pad))
      (setq yTop (fix (- yBot (* lCm scaleY))))
      (setq yProj (fix (- yTop (* topProjCm scaleY))))
      (setq xL (- cx (fix (* 0.5 pxW))))
      (setq xR (+ cx (fix (* 0.5 pxW))))
      (setq xCoreL (+ xL (fix (pg:max-val 3.0 (* pxW (/ covCm dCm))))))
      (setq xCoreR (- xR (fix (pg:max-val 3.0 (* pxW (/ covCm dCm))))))

      ;; Relleno suave de hormigon (hatch_color)
      (if (= (pg:aget 'hatch_enabled pile "1") "1")
        (fill_image xL yTop (- xR xL) (- yBot yTop) (pg:clamp hatchCol 1 9))
      )
      ;; Contorno del pilote (blanco)
      (vector_image xL yTop xR yTop 7)
      (vector_image xR yTop xR yBot 7)
      (vector_image xR yBot xL yBot 7)
      (vector_image xL yBot xL yTop 7)

      ;; Proyeccion superior (gris)
      (if (> topProjCm 0.0)
        (progn
          (vector_image xL yTop xL yProj 8)
          (vector_image xL yProj xR yProj 8)
          (vector_image xR yProj xR yTop 8)
        )
      )

      ;; Eje central
      (vector_image cx (- yProj 4) cx (+ yBot 4) 8)

      ;; Barras longitudinales extremas (rojo)
      (if (> barQty 0)
        (progn
          (setq i (fix (- yBot (* botSetCm scaleY))))
          (vector_image (1+ xCoreL) (pg:max-val yProj (- yTop 12)) (1+ xCoreL) i 1)
          (vector_image (1- xCoreR) (pg:max-val yProj (- yTop 12)) (1- xCoreR) i 1)
        )
      )

      ;; Espirales / Estribos por tramos
      (setq yCur yTop)
      (foreach z zones
        (setq zType  (strcase (pg:aget 'type z "ESPIRAL")))
        (setq zPitch (pg:max-val 2.0 (pg:aget 'pitch z 15.0)))
        (setq zLen   (pg:max-val 10.0 (pg:aget 'length z 100.0)))
        (setq zBot   (pg:min-val yBot (fix (+ yCur (* zLen scaleY)))))
        ;; Paso en pixeles (minimo 4 px para legibilidad)
        (setq yStep  (pg:max-val 4.0 (* zPitch scaleY)))
        (setq dir -1 i yCur)
        (if (= zType "ESPIRAL")
          (while (< i zBot)
            (vector_image
              (if (= dir -1) xCoreL xCoreR) (fix i)
              (if (= dir -1) xCoreR xCoreL) (fix (pg:min-val zBot (+ i (* 0.5 yStep))))
              3)
            (setq i (+ i (* 0.5 yStep)))
            (setq dir (- dir))
          )
          (while (<= i zBot)
            (vector_image xCoreL (fix i) xCoreR (fix i) 5)
            (setq i (+ i yStep))
          )
        )
        (setq yCur zBot)
      )

      ;; Area derecha (42% ancho): Corte transversal A-A
      (setq secCx (fix (* 0.74 w)))
      (setq secCy (fix (* 0.50 h)))
      (setq secR  (fix (pg:min-val (* 0.17 w) (* 0.34 h))))
      (setq secCoreR (fix (* secR (/ (- dCm (* 2.0 covCm)) dCm))))

      ;; Circulo exterior de hormigon (poligono 36 lados)
      (pg:_prev-circle secCx secCy secR 7 36)
      ;; Circulo de espiral (verde)
      (pg:_prev-circle secCx secCy secCoreR 3 32)
      ;; Ejes
      (vector_image (- secCx secR 5) secCy (+ secCx secR 5) secCy 8)
      (vector_image secCx (- secCy secR 5) secCx (+ secCy secR 5) 8)

      ;; Barras longitudinales en perimetro
      (if (> barQty 0)
        (progn
          (setq angs (pg:section-bar-angles pile "A" barQty))
          (setq barRingR (pg:max-val 4 (- secCoreR 3)))
          (foreach a angs
            (setq bx (fix (+ secCx (* barRingR (cos (pg:deg->rad a))))))
            (setq by (fix (- secCy (* barRingR (sin (pg:deg->rad a))))))
            (fill_image (- bx 2) (- by 2) 5 5 1)
          )
        )
      )

      (end_image)
      T
    )
  )
)

(defun pg:_prev-circle (cx cy r col segs / i a1 a2 x1 y1 x2 y2)
  (setq i 0)
  (while (< i segs)
    (setq a1 (* (/ (* 2.0 pi) segs) i))
    (setq a2 (* (/ (* 2.0 pi) segs) (1+ i)))
    (setq x1 (fix (+ cx (* r (cos a1)))))
    (setq y1 (fix (+ cy (* r (sin a1)))))
    (setq x2 (fix (+ cx (* r (cos a2)))))
    (setq y2 (fix (+ cy (* r (sin a2)))))
    (vector_image x1 y1 x2 y2 col)
    (setq i (1+ i))
  )
)

(princ)
