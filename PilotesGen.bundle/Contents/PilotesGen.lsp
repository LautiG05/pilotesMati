;;; ==========================================================================
;;; PilotesGen.lsp - Punto de entrada principal y comandos de AutoCAD
;;; Generador Automatico de Planos de Pilotes de Hormigon Armado
;;; Version: 1.0.0
;;;
;;; Comandos disponibles:
;;;   PILOTES          - Abre el Gestor grafico de Tipologias (principal)
;;;   PILOTE_CREAR     - Crea una nueva tipologia con interfaz guiada
;;;   PILOTE_EDITAR    - Edita y actualiza parametricamente una tipologia
;;;   PILOTE_ACTUALIZAR - Regenera todas las tipologias desde el NOD del DWG
;;;   PILOTE_LAYOUT    - Configura y genera automaticamente Layouts y Viewports
;;;   PILOTE_CONFIG    - Configuracion general de unidades, capas y estilos
;;;   PILOTE_VERIFICAR - Ejecuta validacion geometrica sobre todas las tipologias
;;;   PILOTE_EXP_DXF   - Exporta el dibujo actual a formato DXF editable
;;; ==========================================================================

(vl-load-com)

;;; --- Detectar directorio raiz del bundle ---
(defun pg:_detect-root-dir (/ f)
  (setq f (findfile "PilotesGen.lsp"))
  (if f
    (vl-filename-directory f)
    (if (and *PG_ROOT_DIR* (/= *PG_ROOT_DIR* ""))
      *PG_ROOT_DIR*
      ""
    )
  )
)

(setq *PG_ROOT_DIR* (pg:_detect-root-dir))

;;; --- Carga ordenada de modulos ---
(defun pg:_load-module (relPath / fullPath)
  (setq fullPath
    (if (and *PG_ROOT_DIR* (/= *PG_ROOT_DIR* ""))
      (strcat *PG_ROOT_DIR* "\\" relPath)
      relPath
    )
  )
  (if (findfile fullPath)
    (load fullPath)
    (princ (strcat "\n[PILOTES_GEN] ADVERTENCIA: No se encontro modulo " fullPath))
  )
)

(pg:_load-module "lib\\pg_utils.lsp")
(pg:_load-module "lib\\pg_config.lsp")
(pg:_load-module "lib\\pg_validate.lsp")
(pg:_load-module "lib\\pg_db.lsp")
(pg:_load-module "lib\\pg_layers.lsp")
(pg:_load-module "lib\\pg_geometry.lsp")
(pg:_load-module "lib\\pg_dims.lsp")
(pg:_load-module "lib\\pg_layout.lsp")
(pg:_load-module "lib\\pg_preview.lsp")
(pg:_load-module "lib\\pg_ui.lsp")

;;; ==========================================================================
;;; COMANDOS PUBLICOS DE AUTOCAD
;;; ==========================================================================

;;; Comando principal: abre gestor con lista, previsualizacion y acciones
(defun c:PILOTES (/ )
  (pg:main-dialog)
  (princ)
)

;;; Crea rapidamente una nueva tipologia (Modo 1: Crear pilote)
(defun c:PILOTE_CREAR (/ settings newId pile edRes oldErr)
  (setq oldErr *error*)
  (defun *error* (msg)
    (pg:end-undo)
    (setq *error* oldErr)
    (if (and msg (not (wcmatch (strcase msg) "*CANCEL*,*QUIT*")))
      (princ (strcat "\n[PILOTES_GEN] Error: " msg))
    )
    (princ)
  )
  (setq settings (pg:load-settings))
  (setq newId (pg:next-pile-id))
  (setq pile (pg:default-pile newId))
  (setq pile (pg:aset 'scale_long (pg:aget 'scale_long_def settings "1:25") pile))
  (setq pile (pg:aset 'scale_sec  (pg:aget 'scale_sec_def settings "1:20") pile))
  (setq edRes (pg:edit-pile-dialog pile settings))
  (if edRes
    (progn
      (setq pile (pg:aget 'pile edRes))
      (if (= (pg:aget 'action edRes) 'generate)
        (progn
          (pg:start-undo)
          (pg:generate-pile pile settings (pg:compute-next-origin settings))
          (pg:end-undo)
          (vl-catch-all-apply 'vla-ZoomExtents (list (vlax-get-acad-object)))
          (princ (strcat "\n[PILOTES_GEN] Pilote " (pg:aget 'id pile "") " creado en Model Space (1:1)."))
        )
        (pg:save-pile pile)
      )
    )
  )
  (setq *error* oldErr)
  (princ)
)

;;; Edita y actualiza parametricamente una tipologia (Modo 2: Modificar pilote)
(defun c:PILOTE_EDITAR (/ settings ids idSel ent xd pile edRes oldErr)
  (setq oldErr *error*)
  (defun *error* (msg)
    (pg:end-undo)
    (setq *error* oldErr)
    (princ)
  )
  (setq settings (pg:load-settings))
  (setq ids (pg:get-pile-ids))
  (if (not ids)
    (princ "\n[PILOTES_GEN] No hay tipologias guardadas en este DWG. Use PILOTE_CREAR o PILOTES.")
    (progn
      (princ "\nSeleccione una entidad del pilote a editar (o Enter para elegir por ID): ")
      (setq ent (car (entsel)))
      (if ent
        (progn
          (setq xd (pg:get-entity-xdata ent))
          (if xd (setq idSel (nth 0 xd)))
        )
      )
      (if (not idSel)
        (progn
          (princ (strcat "\nTipologias disponibles: " (pg:str-join ids ", ")))
          (setq idSel (getstring (strcat "\nID del pilote <" (car ids) ">: ")))
          (if (= (pg:str-trim idSel) "") (setq idSel (car ids)))
        )
      )
      (setq pile (pg:load-pile (strcase idSel)))
      (if (not pile)
        (princ (strcat "\n[PILOTES_GEN] No se encontro la tipologia: " idSel))
        (progn
          (setq edRes (pg:edit-pile-dialog pile settings))
          (if edRes
            (progn
              (setq pile (pg:aget 'pile edRes))
              (if (= (pg:aget 'action edRes) 'generate)
                (progn
                  (pg:start-undo)
                  (pg:generate-pile pile settings nil)
                  (pg:end-undo)
                  (princ (strcat "\n[PILOTES_GEN] Pilote " (pg:aget 'id pile "") " actualizado."))
                )
                (pg:save-pile pile)
              )
            )
          )
        )
      )
    )
  )
  (setq *error* oldErr)
  (princ)
)

;;; Regenera todas las tipologias almacenadas en el DWG
(defun c:PILOTE_ACTUALIZAR (/ settings piles cnt vres)
  (setq settings (pg:load-settings))
  (setq piles (pg:load-all-piles) cnt 0)
  (if (not piles)
    (princ "\n[PILOTES_GEN] No hay tipologias en este DWG.")
    (progn
      (pg:start-undo)
      (foreach p piles
        (setq vres (pg:validate-pile p))
        (if (pg:aget 'ok vres nil)
          (progn
            (pg:generate-pile p settings nil)
            (setq cnt (1+ cnt))
          )
          (princ (strcat "\n[PILOTES_GEN] Omitido " (pg:aget 'id p "") ": " (pg:format-validation vres)))
        )
      )
      (pg:end-undo)
      (princ (strcat "\n[PILOTES_GEN] Actualizadas " (itoa cnt) " tipologia(s)."))
    )
  )
  (princ)
)

;;; Abre configuracion de Layout y genera Paper Space + Viewports bloqueados
(defun c:PILOTE_LAYOUT (/ settings piles newSet nSheets)
  (setq settings (pg:load-settings))
  (setq piles (pg:load-all-piles))
  (setq newSet (pg:layout-config-dialog settings))
  (if newSet
    (if piles
      (progn
        (pg:start-undo)
        (setq nSheets (pg:generate-layouts piles newSet))
        (pg:end-undo)
        (if nSheets
          (princ (strcat "\n[PILOTES_GEN] Generadas " (itoa nSheets) " lamina(s) en Layout."))
        )
      )
      (princ "\n[PILOTES_GEN] No hay tipologias creadas. Use PILOTES primero.")
    )
  )
  (princ)
)

;;; Configuracion general del proyecto
(defun c:PILOTE_CONFIG (/ settings)
  (setq settings (pg:load-settings))
  (if (pg:project-config-dialog settings)
    (princ "\n[PILOTES_GEN] Configuracion guardada en el DWG.")
  )
  (princ)
)

;;; Verifica geometricamente todas las tipologias sin modificar el dibujo
(defun c:PILOTE_VERIFICAR (/ piles vres msg)
  (setq piles (pg:load-all-piles))
  (if (not piles)
    (princ "\n[PILOTES_GEN] No hay tipologias para verificar.")
    (foreach p piles
      (setq vres (pg:validate-pile p))
      (setq msg (pg:format-validation vres))
      (princ (strcat "\n--- " (pg:aget 'id p "") " ---\n"
                     (if (= msg "") "  OK - sin errores ni advertencias." msg)))
    )
  )
  (princ)
)

;;; Exporta el DWG actual a DXF editable
(defun c:PILOTE_EXP_DXF (/ fpath)
  (setq fpath (getfiled "Exportar plano a DXF" "pilotes.dxf" "dxf" 1))
  (if fpath
    (progn
      (command "_.DXFOUT" fpath "_V" "2018" "16")
      (princ (strcat "\n[PILOTES_GEN] DXF exportado: " fpath))
    )
  )
  (princ)
)

(princ "\n====================================================================")
(princ "\n Generador de Planos de Pilotes v1.0 cargado correctamente.")
(princ "\n Comandos: PILOTES | PILOTE_CREAR | PILOTE_EDITAR | PILOTE_LAYOUT")
(princ "\n           PILOTE_ACTUALIZAR | PILOTE_CONFIG | PILOTE_VERIFICAR")
(princ "\n====================================================================")
(princ)
