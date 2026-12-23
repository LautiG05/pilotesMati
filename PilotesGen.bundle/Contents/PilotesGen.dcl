// ==========================================================================
// PilotesGen.dcl - Interfaz grafica para AutoCAD
// Generador Automatico de Planos de Pilotes de Hormigon Armado
// ==========================================================================

// --- Dialogo Principal: Gestor de Tipologias ---
pg_main : dialog {
  label = "Generador de Planos de Pilotes - Gestor de Tipologias";
  : row {
    : boxed_column {
      label = "Tipologias en el dibujo (DWG)";
      : list_box {
        key = "pile_list";
        width = 52;
        height = 14;
        fixed_width_font = true;
      }
      : text {
        key = "lbl_summary";
        label = "Total: 0 tipologias | Unidades MS: cm";
      }
      : row {
        : button { key = "btn_new";    label = "Nuevo...";    width = 12; }
        : button { key = "btn_edit";   label = "Editar...";   width = 12; }
        : button { key = "btn_dup";    label = "Duplicar";    width = 12; }
        : button { key = "btn_del";    label = "Eliminar";    width = 12; }
      }
    }
    : boxed_column {
      label = "Previsualizacion";
      : image {
        key = "preview_img";
        width = 40;
        height = 16;
        color = 0;
        aspect_ratio = 0;
      }
      : text {
        key = "lbl_prev_info";
        label = "Seleccione o cree una tipologia";
      }
    }
  }
  : boxed_row {
    label = "Acciones de dibujo y proyecto";
    : button { key = "btn_gen_sel"; label = "Actualizar Selecc."; width = 18; }
    : button { key = "btn_gen_all"; label = "Generar Todos";      width = 15; }
    : button { key = "btn_layout";  label = "Organizar Layout..."; width = 19; }
    : button { key = "btn_config";  label = "Config. Proyecto..."; width = 19; }
  }
  : boxed_row {
    label = "Archivos e intercambio";
    : button { key = "btn_imp"; label = "Importar Presets (.pgd)..."; width = 24; }
    : button { key = "btn_exp"; label = "Exportar Presets (.pgd)..."; width = 24; }
    : button { key = "btn_dxf"; label = "Exportar DXF...";            width = 18; }
  }
  : row {
    alignment = right;
    : button { key = "cancel"; label = "Cerrar"; is_cancel = true; is_default = true; width = 14; }
  }
}

// --- Pestana 1: Identificacion y Geometria ---
pg_tab_geom : dialog {
  label = "Editor de Pilote [1/5] - Identificacion y Geometria";
  : row {
    : button { key = "tab_1"; label = "[1] Ident./Geom."; is_enabled = false; width = 16; }
    : button { key = "tab_2"; label = "2. Arm. Long.";   width = 15; }
    : button { key = "tab_3"; label = "3. Arm. Transv."; width = 16; }
    : button { key = "tab_4"; label = "4. Separadores";  width = 15; }
    : button { key = "tab_5"; label = "5. Rep. Grafica"; width = 16; }
  }
  : row {
    : column {
      : boxed_column {
        label = "Identificacion";
        : edit_box { key = "id";          label = "ID del pilote (ej. P1):"; edit_width = 16; }
        : edit_box { key = "description"; label = "Descripcion / ubicacion:"; edit_width = 30; }
        : edit_box { key = "qty";         label = "Cantidad de unidades:"; edit_width = 10; }
      }
      : boxed_column {
        label = "Geometria principal";
        : edit_box { key = "diameter_cm";    label = "Diametro pilote (cm):";        edit_width = 12; }
        : edit_box { key = "length_cm";      label = "Longitud total (cm):";         edit_width = 12; }
        : edit_box { key = "elev_top";       label = "Cota inicio / cabeza:";        edit_width = 12; }
        : edit_box { key = "elev_bot";       label = "Cota finalizacion / punta:";   edit_width = 12; }
        : edit_box { key = "elev_prefix";    label = "Prefijo cota (ej. NTN):";      edit_width = 10; }
        : popup_list { key = "elev_unit_mode"; label = "Unidad de cotas nivel:";     edit_width = 10; }
        : edit_box { key = "head_prot_cm";   label = "Proteccion de cabeza (cm):";   edit_width = 12; }
        : edit_box { key = "top_proj_cm";    label = "Proyeccion superior (cm):";    edit_width = 12; }
        : edit_box { key = "top_proj_label"; label = "Texto proyeccion sup.:";       edit_width = 24; }
        : edit_box { key = "embed_bot_cm";   label = "Empotramiento inferior (cm):"; edit_width = 12; }
      }
    }
    : boxed_column {
      label = "Vista previa rapida";
      : image {
        key = "preview_img";
        width = 34;
        height = 17;
        color = 0;
        aspect_ratio = 0;
      }
      : button { key = "btn_refresh"; label = "Actualizar vista previa"; }
    }
  }
  : row {
    : button { key = "btn_validate"; label = "Validar datos"; width = 15; }
    spacer;
    : button { key = "btn_gen"; label = "Generar / Actualizar"; is_default = true; width = 22; }
    : button { key = "btn_save"; label = "Solo guardar"; width = 14; }
    : button { key = "cancel"; label = "Cancelar"; is_cancel = true; width = 12; }
  }
}

// --- Pestana 2: Armadura Longitudinal ---
pg_tab_long : dialog {
  label = "Editor de Pilote [2/5] - Armadura Longitudinal";
  : row {
    : button { key = "tab_1"; label = "1. Ident./Geom."; width = 16; }
    : button { key = "tab_2"; label = "[2] Arm. Long.";  is_enabled = false; width = 15; }
    : button { key = "tab_3"; label = "3. Arm. Transv."; width = 16; }
    : button { key = "tab_4"; label = "4. Separadores";  width = 15; }
    : button { key = "tab_5"; label = "5. Rep. Grafica"; width = 16; }
  }
  : row {
    : column {
      : boxed_column {
        label = "Barras longitudinales principales (Corte A-A y alzado)";
        : edit_box { key = "long_qty";      label = "Cantidad de barras:";               edit_width = 10; }
        : edit_box { key = "long_diam_mm";  label = "Diametro de barra (mm):";           edit_width = 10; }
        : edit_box { key = "long_mark";     label = "Numero de referencia (marca):";     edit_width = 10; }
        : edit_box { key = "cover_cm";      label = "Recubrimiento de hormigon (cm):";   edit_width = 10; }
        : edit_box { key = "long_total_cm"; label = "Long. total barras (cm, 0=auto):";  edit_width = 10; }
        : edit_box { key = "top_anch_cm";   label = "Anclaje superior (cm):";            edit_width = 10; }
        : edit_box { key = "top_hook_cm";   label = "Gancho / doblez superior (cm):";    edit_width = 10; }
        : edit_box { key = "bot_setback_cm"; label = "Retiro inferior desde punta (cm):"; edit_width = 10; }
        : edit_box { key = "bot_anch_cm";   label = "Gancho / doblez inferior (cm):";    edit_width = 10; }
      }
      : boxed_column {
        label = "Distribucion y Corte B-B independiente";
        : popup_list { key = "long_sec_mode"; label = "Distribucion perimetral:"; edit_width = 14; }
        : edit_box { key = "long_angles_aa"; label = "Angulos manuales A-A (grados):"; edit_width = 26; }
        : toggle   { key = "bb_diff_enabled"; label = "Configurar Corte B-B diferente a A-A"; }
        : edit_box { key = "bb_long_qty";     label = "B-B: Cantidad barras princ.:"; edit_width = 10; }
        : edit_box { key = "bb_long_diam_mm"; label = "B-B: Diametro princ. (mm):";   edit_width = 10; }
        : edit_box { key = "bb_long_mark";    label = "B-B: Marca principal:";        edit_width = 10; }
        : edit_box { key = "bb_extra_qty";    label = "B-B: Barras adicionales:";     edit_width = 10; }
        : edit_box { key = "bb_extra_diam_mm"; label = "B-B: Diam. adicional (mm):";  edit_width = 10; }
        : edit_box { key = "bb_extra_mark";   label = "B-B: Marca adicional:";        edit_width = 10; }
        : edit_box { key = "long_angles_bb";  label = "Angulos manuales B-B (grados):"; edit_width = 26; }
      }
    }
    : boxed_column {
      label = "Vista previa rapida";
      : image {
        key = "preview_img";
        width = 34;
        height = 17;
        color = 0;
        aspect_ratio = 0;
      }
      : button { key = "btn_refresh"; label = "Actualizar vista previa"; }
    }
  }
  : row {
    : button { key = "btn_validate"; label = "Validar datos"; width = 15; }
    spacer;
    : button { key = "btn_gen"; label = "Generar / Actualizar"; is_default = true; width = 22; }
    : button { key = "btn_save"; label = "Solo guardar"; width = 14; }
    : button { key = "cancel"; label = "Cancelar"; is_cancel = true; width = 12; }
  }
}

// --- Pestana 3: Armadura Transversal / Espirales / Estribos ---
pg_tab_trans : dialog {
  label = "Editor de Pilote [3/5] - Armadura Transversal (Tramos)";
  : row {
    : button { key = "tab_1"; label = "1. Ident./Geom."; width = 16; }
    : button { key = "tab_2"; label = "2. Arm. Long.";   width = 15; }
    : button { key = "tab_3"; label = "[3] Arm. Transv."; is_enabled = false; width = 16; }
    : button { key = "tab_4"; label = "4. Separadores";  width = 15; }
    : button { key = "tab_5"; label = "5. Rep. Grafica"; width = 16; }
  }
  : row {
    : column {
      : boxed_column {
        label = "Tramos transversales (de arriba hacia abajo; longitud=0 desactiva tramo)";
        : row {
          : text { label = "Tramo"; width = 8; }
          : text { label = "Tipo"; width = 11; }
          : text { label = "Diam(mm)"; width = 9; }
          : text { label = "Paso(cm)"; width = 9; }
          : text { label = "Long(cm)"; width = 9; }
          : text { label = "Marca"; width = 6; }
        }
        : row {
          : text { label = "1 Sup."; width = 8; }
          : popup_list { key = "z1_type";  width = 11; }
          : edit_box   { key = "z1_diam";  edit_width = 6; }
          : edit_box   { key = "z1_pitch"; edit_width = 6; }
          : edit_box   { key = "z1_len";   edit_width = 7; }
          : edit_box   { key = "z1_mark";  edit_width = 4; }
        }
        : row {
          : text { label = "2 Cent."; width = 8; }
          : popup_list { key = "z2_type";  width = 11; }
          : edit_box   { key = "z2_diam";  edit_width = 6; }
          : edit_box   { key = "z2_pitch"; edit_width = 6; }
          : edit_box   { key = "z2_len";   edit_width = 7; }
          : edit_box   { key = "z2_mark";  edit_width = 4; }
        }
        : row {
          : text { label = "3 Inf."; width = 8; }
          : popup_list { key = "z3_type";  width = 11; }
          : edit_box   { key = "z3_diam";  edit_width = 6; }
          : edit_box   { key = "z3_pitch"; edit_width = 6; }
          : edit_box   { key = "z3_len";   edit_width = 7; }
          : edit_box   { key = "z3_mark";  edit_width = 4; }
        }
        : row {
          : text { label = "4 Extra"; width = 8; }
          : popup_list { key = "z4_type";  width = 11; }
          : edit_box   { key = "z4_diam";  edit_width = 6; }
          : edit_box   { key = "z4_pitch"; edit_width = 6; }
          : edit_box   { key = "z4_len";   edit_width = 7; }
          : edit_box   { key = "z4_mark";  edit_width = 4; }
        }
        : text { key = "lbl_zsum"; label = "Suma de tramos: 0 cm"; }
      }
      : boxed_column {
        label = "Terminaciones y ubicacion de cortes A-A / B-B";
        : toggle   { key = "trans_end_turns";  label = "Dibujar remate / cierre horizontal en extremos"; }
        : edit_box { key = "sec_aa_offset_cm"; label = "Profundidad corte A-A desde cabeza (cm):"; edit_width = 10; }
        : edit_box { key = "sec_bb_offset_cm"; label = "Profundidad corte B-B desde cabeza (cm):"; edit_width = 10; }
      }
    }
    : boxed_column {
      label = "Vista previa rapida";
      : image {
        key = "preview_img";
        width = 34;
        height = 17;
        color = 0;
        aspect_ratio = 0;
      }
      : button { key = "btn_refresh"; label = "Actualizar vista previa"; }
    }
  }
  : row {
    : button { key = "btn_validate"; label = "Validar datos"; width = 15; }
    spacer;
    : button { key = "btn_gen"; label = "Generar / Actualizar"; is_default = true; width = 22; }
    : button { key = "btn_save"; label = "Solo guardar"; width = 14; }
    : button { key = "cancel"; label = "Cancelar"; is_cancel = true; width = 12; }
  }
}

// --- Pestana 4: Separadores ---
pg_tab_sep : dialog {
  label = "Editor de Pilote [4/5] - Separadores";
  : row {
    : button { key = "tab_1"; label = "1. Ident./Geom."; width = 16; }
    : button { key = "tab_2"; label = "2. Arm. Long.";   width = 15; }
    : button { key = "tab_3"; label = "3. Arm. Transv."; width = 16; }
    : button { key = "tab_4"; label = "[4] Separadores"; is_enabled = false; width = 15; }
    : button { key = "tab_5"; label = "5. Rep. Grafica"; width = 16; }
  }
  : row {
    : boxed_column {
      label = "Configuracion de separadores";
      : toggle   { key = "sep_enabled";    label = "Habilitar separadores en esta tipologia"; }
      : edit_box { key = "sep_per_level";  label = "Cantidad por nivel:";                    edit_width = 10; }
      : edit_box { key = "sep_spacing_cm"; label = "Separacion vertical entre niveles (cm):"; edit_width = 10; }
      : edit_box { key = "sep_per_pile";   label = "Cantidad total por pilote (ingresada):"; edit_width = 10; }
      : edit_box { key = "sep_diam_cm";    label = "Diametro / dimension separador (cm):";   edit_width = 10; }
      : edit_box { key = "sep_mark";       label = "Referencia / tipo (ej. A9):";            edit_width = 12; }
      : edit_box { key = "sep_note";       label = "Etiqueta (ej. SEPARADORES):";            edit_width = 20; }
      : toggle   { key = "sep_draw_marks"; label = "Dibujar indicadores en vista longitudinal"; }
      : toggle   { key = "gen_sep_box";    label = "Generar cuadro de separadores en lamina"; }
    }
    : boxed_column {
      label = "Vista previa rapida";
      : image {
        key = "preview_img";
        width = 34;
        height = 17;
        color = 0;
        aspect_ratio = 0;
      }
      : button { key = "btn_refresh"; label = "Actualizar vista previa"; }
    }
  }
  : row {
    : button { key = "btn_validate"; label = "Validar datos"; width = 15; }
    spacer;
    : button { key = "btn_gen"; label = "Generar / Actualizar"; is_default = true; width = 22; }
    : button { key = "btn_save"; label = "Solo guardar"; width = 14; }
    : button { key = "cancel"; label = "Cancelar"; is_cancel = true; width = 12; }
  }
}

// --- Pestana 5: Representacion Grafica ---
pg_tab_gfx : dialog {
  label = "Editor de Pilote [5/5] - Representacion Grafica";
  : row {
    : button { key = "tab_1"; label = "1. Ident./Geom."; width = 16; }
    : button { key = "tab_2"; label = "2. Arm. Long.";   width = 15; }
    : button { key = "tab_3"; label = "3. Arm. Transv."; width = 16; }
    : button { key = "tab_4"; label = "4. Separadores";  width = 15; }
    : button { key = "tab_5"; label = "[5] Rep. Grafica"; is_enabled = false; width = 16; }
  }
  : row {
    : column {
      : boxed_column {
        label = "Vistas y elementos a generar";
        : toggle { key = "gen_long";    label = "Vista longitudinal"; }
        : toggle { key = "gen_sec_aa";  label = "Corte transversal A-A"; }
        : toggle { key = "gen_sec_bb";  label = "Corte transversal B-B"; }
        : toggle { key = "gen_dims";    label = "Cotas automaticas"; }
        : toggle { key = "gen_refs";    label = "Referencias numeradas de armadura"; }
        : toggle { key = "gen_qty_box"; label = "Cuadro de CANTIDAD"; }
      }
      : boxed_column {
        label = "Estilo grafico y escalas";
        : toggle     { key = "hatch_enabled"; label = "Aplicar relleno (hatch) al hormigon"; }
        : popup_list { key = "hatch_color";   label = "Color de relleno:"; edit_width = 20; }
        : popup_list { key = "hatch_pattern"; label = "Patron de hatch:";  edit_width = 16; }
        : edit_box   { key = "scale_long";    label = "Escala vista longitudinal:"; edit_width = 10; }
        : edit_box   { key = "scale_sec";     label = "Escala cortes A-A / B-B:";   edit_width = 10; }
        : edit_box   { key = "view_num_start"; label = "N° inicial burbuja vista:"; edit_width = 8; }
        : edit_box   { key = "revision_tag";  label = "Marca revision (opc. ej. 1):"; edit_width = 8; }
        : edit_box   { key = "revision_note"; label = "Nota revision (opc.):"; edit_width = 22; }
      }
    }
    : boxed_column {
      label = "Vista previa rapida";
      : image {
        key = "preview_img";
        width = 34;
        height = 17;
        color = 0;
        aspect_ratio = 0;
      }
      : button { key = "btn_refresh"; label = "Actualizar vista previa"; }
    }
  }
  : row {
    : button { key = "btn_validate"; label = "Validar datos"; width = 15; }
    spacer;
    : button { key = "btn_gen"; label = "Generar / Actualizar"; is_default = true; width = 22; }
    : button { key = "btn_save"; label = "Solo guardar"; width = 14; }
    : button { key = "cancel"; label = "Cancelar"; is_cancel = true; width = 12; }
  }
}

// --- Dialogo de Configuracion de Layout / Paper Space ---
pg_layout_dlg : dialog {
  label = "Organizacion Automatica de Layout / Paper Space";
  : boxed_column {
    label = "Formato de lamina y ploteo";
    : popup_list { key = "paper_format";    label = "Formato ISO:";           edit_width = 18; }
    : popup_list { key = "paper_orient";    label = "Orientacion:";           edit_width = 18; }
    : row {
      : edit_box { key = "paper_w_mm"; label = "Ancho pers. (mm):"; edit_width = 8; }
      : edit_box { key = "paper_h_mm"; label = "Alto pers. (mm):";  edit_width = 8; }
    }
    : row {
      : edit_box { key = "margin_left_mm";   label = "Margen izq (mm):"; edit_width = 6; }
      : edit_box { key = "margin_right_mm";  label = "Margen der (mm):"; edit_width = 6; }
    }
    : row {
      : edit_box { key = "margin_top_mm";    label = "Margen sup (mm):"; edit_width = 6; }
      : edit_box { key = "margin_bottom_mm"; label = "Margen inf (mm):"; edit_width = 6; }
    }
    : edit_box { key = "plotter_name";  label = "Impresora / plotter (.pc3):"; edit_width = 24; }
    : edit_box { key = "ctb_name";      label = "Tabla de plumillas (.ctb):";  edit_width = 24; }
    : edit_box { key = "layout_prefix"; label = "Prefijo de Layouts:";         edit_width = 16; }
  }
  : boxed_column {
    label = "Rotulo / Cajetin automatico";
    : toggle   { key = "add_titleblock";  label = "Generar marco y rotulo (desactivar si usa plantilla propia)"; }
    : edit_box { key = "titleblock_w_mm"; label = "Ancho de rotulo (mm):";   edit_width = 10; }
    : edit_box { key = "proj_name";       label = "Nombre del proyecto:";    edit_width = 28; }
    : edit_box { key = "proj_sub";        label = "Titulo de lamina:";       edit_width = 28; }
    : edit_box { key = "proj_num";        label = "Trabajo N°:";             edit_width = 14; }
    : edit_box { key = "proj_author";     label = "Dibujo:";                 edit_width = 14; }
    : edit_box { key = "proj_sheet_pref"; label = "Prefijo lamina (02-E):";  edit_width = 10; }
    : edit_box { key = "proj_notes";      label = "Notas / Materiales:";     edit_width = 34; }
  }
  ok_cancel;
}

// --- Dialogo de Configuracion del Proyecto ---
pg_proj_dlg : dialog {
  label = "Configuracion General del Proyecto";
  : boxed_column {
    label = "Unidades y organizacion Model Space (1:1 real)";
    : popup_list { key = "ms_unit";  label = "Unidad base Model Space:"; edit_width = 12; }
    : popup_list { key = "dim_unit"; label = "Unidad textos diametro:";  edit_width = 12; }
    : popup_list { key = "len_unit"; label = "Unidad textos longitud:";  edit_width = 12; }
    : edit_box   { key = "pile_spacing_cm"; label = "Separacion entre tipologias (cm):"; edit_width = 10; }
    : row {
      : edit_box { key = "origin_x"; label = "Origen X:"; edit_width = 10; }
      : edit_box { key = "origin_y"; label = "Origen Y:"; edit_width = 10; }
    }
  }
  : boxed_column {
    label = "Capas, estilos y comportamiento";
    : edit_box { key = "layer_prefix";     label = "Prefijo de capas:";                 edit_width = 12; }
    : toggle   { key = "respect_template"; label = "Respetar capas y estilos existentes de plantilla"; }
    : toggle   { key = "keep_manual_offs"; label = "Preservar ajustes manuales de textos/cotas al actualizar"; }
    : edit_box { key = "text_style";       label = "Nombre estilo de texto:";           edit_width = 16; }
    : edit_box { key = "text_font";        label = "Fuente TTF/SHX:";                   edit_width = 16; }
    : edit_box { key = "text_h_mm";        label = "Altura texto papel (mm):";          edit_width = 8; }
    : edit_box { key = "dim_txt_mm";       label = "Altura cota papel (mm):";           edit_width = 8; }
    : edit_box { key = "dim_arrow_mm";     label = "Tamano flecha papel (mm):";         edit_width = 8; }
    : edit_box { key = "scale_long_def";   label = "Escala vista long. por defecto:";   edit_width = 10; }
    : edit_box { key = "scale_sec_def";    label = "Escala cortes por defecto:";        edit_width = 10; }
  }
  ok_cancel;
}
