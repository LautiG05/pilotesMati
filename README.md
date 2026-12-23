# Generador Automático de Planos de Pilotes en AutoCAD (`PilotesGen`)

Herramienta paramétrica **nativa para AutoCAD** (AutoLISP / Visual LISP + DCL) que automatiza la generación, actualización y organización en lámina de planos técnicos de pilotes de hormigón armado directamente dentro del archivo DWG.

---

## 1. Análisis del PDF de referencia (`18201-02-E00-Pilotes-R1 - 26.11.24.pdf`)

Se analizaron las 4 láminas (`02-E01` a `02-E04`) correspondientes al proyecto *"Coop. A.G. LEONES - Ampliación Acopio Leones"* (`Trabajo N° 18201`, 10 tipologías `P1`–`P10`):

| Tipología | Ø (cm) | L (cm) | Proyección sup. | Arm. long. | Zona 1 | Zona 2 | Retiro inf. | Cant. | Color relleno |
|---|---:|---:|---:|---|---|---|---:|---:|---|
| **P1** | 50 | 1200 | 100 (Viga anillo) | 9Ø12 ① | Ø6 c/10 (100 cm) | Ø6 c/20 (1040 cm) | 60 | 80 | Cian (ACI 4) |
| **P2** | 50 | 1300 | 20 (Fuste) | 9Ø12 ① | Ø6 c/10 (100 cm) | Ø6 c/20 (1085 cm) | 115 | 16 | Rojo (ACI 1) |
| **P3** | 50 | 1050 | 20 (Tabique túnel) | 9Ø12 ① | Ø6 c/10 (100 cm) | Ø6 c/20 (485 cm) | 465 | 24 | Verde (ACI 3) |
| **P4** | 60 | 900 | 65 (Cabezal) | 12Ø16 ① | Ø8 c/10 (100 cm) | Ø8 c/20 (740 cm) | 60 | 2 | Gris (ACI 8) |
| **P5** | 50 | 900 | 30 (Viga arriostr.) | 9Ø16 ① | Ø6 c/15 (875 cm) | *(uniforme)* | 25 | 9 | Lavanda (ACI 161) |
| **P6** | 60 | 600 | 80 | 16Ø16 ① | Ø8 c/10 (100 cm) | Ø8 c/20 (420 cm) | 80 | 6 | Amarillo (ACI 2) |
| **P7** | 60 | 800 | 80 | 16Ø16 ① | Ø8 c/10 (100 cm) | Ø8 c/20 (420 cm) | 280 | 4 | Oliva (ACI 64) |
| **P8** | 60 | 600 | 100 | 14Ø20 ① | Ø8 c/10 (100 cm) | Ø8 c/20 (400 cm) | 100 | 4 | Naranja (ACI 30) |
| **P9** | 60 | 600 | 100 | 20Ø20 ① | Ø8 c/10 (100 cm) | Ø8 c/20 (400 cm) | 100 | 2 | Magenta (ACI 6) |
| **P10** | 60 | 600 | 100 (Cabezal, NTN) | 16Ø20 ① | Ø8 c/10 (100 cm) | Ø8 c/20 (405 cm) | 95 | 3 | Azul (ACI 5) |

### Características gráficas reproducidas
- **Relleno (hatch) diferenciado por color** por tipología en alzado y cortes.
- **Vista Longitudinal (1:25)**: contorno real, proyección superior discontinua, armaduras longitudinales proyectadas, **espiral helicoidal continua** (o estribos) con cambio de paso visible por tramos, indicadores de separadores, marcas de corte `A-A` / `B-B` con burbujas y flechas, triángulos de nivel (`NTN` opcional), cotas totales/parciales, llamadas con burbuja numérica (`① ② ③`), cuadro de separadores y cuadro `CANTIDAD`.
- **Cortes Transversales A-A y B-B (1:20)**: círculo de hormigón, recubrimiento, anillo transversal correspondiente a la profundidad del corte, barras sólidas (`DONUT` `LWPOLYLINE` con diámetro real), distribución geométrica uniforme o **manual por ángulos**, configuración **independiente para Corte B-B** (incluyendo barras adicionales opcionales), cotas verticales `ØD` y `Espiral ØDint`.
- **Presentación en lámina (Paper Space / Layout)**: columnas por tipología, rótulo derecho opcional, epígrafe inferior por columna, Viewports bloqueados con escalas independientes.

---

## 2. Evaluación tecnológica y decisión de arquitectura

| Criterio | AutoLISP / Visual LISP + DCL *(Elegida)* | AutoCAD .NET API (C#) | Externa (Python / DXF) |
|---|---|---|---|
| Ejecución dentro de AutoCAD | **Nativa, sin apps externas** | Nativa | Requiere app externa |
| Compatibilidad entre versiones | **AutoCAD 2016–2026+ y AutoCAD LT 2024+** | Bloqueada por versión (.NET 4.8 vs .NET 8) | Variable |
| Compilación / SDK requerido | **Ninguna** | Requiere VS + SDK de AutoCAD | Ninguna |
| Instalación para el usuario | **1 copia `.bundle` o `APPLOAD`** | DLL firmada + gestión de rutas | Compleja |
| Persistencia paramétrica en DWG | **NOD + XRecord + XData** | NOD + XRecord + XData | Limitada |
| Interfaz gráfica + preview en vivo | **DCL multipestaña + `vector_image`** | WPF/WinForms (más rica) | Externa |

**Decisión:** **Visual LISP + DCL** empaquetado como **Autodesk Autoloader (`PilotesGen.bundle`)**. Cumple el requisito de correr 100% dentro de AutoCAD sin dependencias externas, funciona tanto en AutoCAD Full como en AutoCAD LT 2024+, y garantiza máxima portabilidad y mantenibilidad.

---

## 3. Cómo funciona la actualización paramétrica

1. **Base de datos dentro del DWG (`pg_db.lsp`)**:
   - Diccionario `PILOTES_GEN_DATA` en `NamedObjectDictionary (NOD)`.
   - Un `XRecord` por tipología (`PILE_P1`, `PILE_P2`, ...) con **todos** sus parámetros.
   - Un `XRecord` `SETTINGS` con unidades, capas, estilos, escalas y configuración de lámina.
2. **Etiquetado de entidades con `XData`** (`regapp "PILOTES_GEN"`):
   - Cada entidad guarda: `(pileId, role, key, "genX,genY")`.
   - Al editar `P1`, solo se eliminan y regeneran las entidades de `P1`. Las demás tipologías (`P2`..`Pn`) y los Viewports de Layout **no se tocan**.
3. **Preservación de ediciones manuales**:
   - Antes de regenerar una tipología, `pg:capture-manual-offsets` calcula el desplazamiento `(dx, dy)` que el usuario haya aplicado manualmente a textos, cotas, marcas o cuadros, lo guarda en `OFFS_<ID>` y lo reaplica al regenerar (configurable mediante `keep_manual_offs`).

---

## 4. Estructura del proyecto

```text
GeneradorPilotesAutoCAD/
├── README.md
├── install.ps1                        # Instalador / desinstalador .bundle en Windows
├── start_web.ps1                      # Servidor local sin dependencias (TcpListener)
├── iniciar_web.bat                    # Lanzador rápido con doble clic (modo web)
├── web/                               # Interfaz Web (100% compatible con .pgd)
│   ├── index.html                     # Aplicación CAD studio (3 paneles, 5 pestañas)
│   ├── styles.css                     # Estilos oscuros tipo CAD + modal y toasts
│   ├── core.js                        # Modelo, parser/serializador .pgd y validador
│   ├── renderer.js                    # Motor SVG (vista individual y lámina completa)
│   ├── dxf.js                         # Exportador DXF ASCII (R12) con capas PIL-*
│   └── app.js                         # Controlador, pan/zoom y sync con presets/
├── PilotesGen.bundle/
│   ├── PackageContents.xml            # Manifiesto Autodesk Autoloader
│   └── Contents/
│       ├── PilotesGen.lsp             # Punto de entrada y comandos públicos
│       ├── PilotesGen.dcl             # Interfaz gráfica (gestor, 5 pestañas, layout, config)
│       ├── lib/
│       │   ├── pg_utils.lsp           # Utilidades, listas, strings, conversiones de unidad
│       │   ├── pg_config.lsp          # Capas, formatos ISO, defaults de proyecto/pilote
│       │   ├── pg_validate.lsp        # Validaciones geométricas (sin cálculo estructural)
│       │   ├── pg_db.lsp              # NOD/XRecord, XData, offsets manuales, presets .pgd
│       │   ├── pg_layers.lsp          # Capas, estilos y bloques (respeta plantillas DWG)
│       │   ├── pg_geometry.lsp        # Motor geométrico 1:1 (alzado, espiral/estribos, cortes)
│       │   ├── pg_dims.lsp            # Cotas, niveles, referencias, cuadros y títulos
│       │   ├── pg_layout.lsp          # Layouts Paper Space, Viewports bloqueados y rótulo
│       │   ├── pg_preview.lsp         # Vista previa vectorial en vivo dentro de DCL
│       │   └── pg_ui.lsp              # Controlador completo de diálogos DCL
│       └── presets/
│           └── ejemplo_18201.pgd      # Tipologías P1–P10 del PDF listas para importar
└── tests/
    ├── validate_lisp.ps1              # Verificación estática de sintaxis LISP/DCL y claves UI
    └── verify_geometry.ps1            # Verificación matemática P1–P10 + vista previa SVG
```

---

## 5. Uso en Web (`localhost`, fuera de AutoCAD)

La interfaz web permite crear, editar, validar y visualizar todas las tipologías **sin abrir AutoCAD**, sincronizada con la misma carpeta `PilotesGen.bundle\Contents\presets\`.

### Inicio rápido
- **Doble clic** en `iniciar_web.bat`, o
- Desde PowerShell dentro de la carpeta del proyecto:
  ```powershell
  powershell -ExecutionPolicy Bypass -File start_web.ps1
  ```
Se abrirá automáticamente en `http://127.0.0.1:8080/` (se puede cambiar el puerto con `-Port 8081`). No requiere Node.js, Python ni permisos de administrador.

### Flujo combinado Web ↔ AutoCAD
1. **Desde la Web**: editás las tipologías (`P1`–`P10` o nuevas) con vista individual o lámina completa, zoom/paneo y validación geométrica en vivo.
2. **Guardar / Exportar**:
   - **Guardar `.pgd`**: guarda directo en `PilotesGen.bundle\Contents\presets\` para importarlo al instante desde AutoCAD (`PILOTES`).
   - **`↓ .dxf`**: genera un plano DXF editable (R12) con capas `PIL-*` en escala 1:1 real (`cm`, `m` o `mm`).
   - **`↓ .jpg`**: descarga la vista actual o la lámina completa con rótulo en imagen JPG de alta resolución (incluyendo textos movidos manualmente).
3. **Desde AutoCAD**: ejecutás `PILOTES` e importás el `.pgd` para obtener geometría paramétrica nativa (NOD/XRecord/XData, cotas nativas, Viewports de Layout y preservación de offsets manuales).

---

## 6. Instalación en AutoCAD

### Opción A: Instalación automática recomendada (Autoloader)
En PowerShell, dentro de la carpeta del proyecto:
```powershell
powershell -ExecutionPolicy Bypass -File install.ps1
```
Esto copia `PilotesGen.bundle` a `%APPDATA%\Autodesk\ApplicationPlugins\`. AutoCAD lo carga automáticamente al iniciar.

Para desinstalar:
```powershell
powershell -ExecutionPolicy Bypass -File install.ps1 -Uninstall
```

### Opción B: Carga manual con `APPLOAD`
1. En AutoCAD, ejecute `APPLOAD`.
2. Cargue `PilotesGen.bundle\Contents\PilotesGen.lsp`.
3. Ejecute `PILOTES`.

*(Si usa `APPLOAD` desde una carpeta personalizada, asegúrese de que la carpeta `PilotesGen.bundle\Contents\` esté agregada en "Rutas de búsqueda de archivo de soporte" o mantenga la estructura `lib\` y `PilotesGen.dcl` junto a `PilotesGen.lsp`.)*

---

## 7. Comandos disponibles en AutoCAD

| Comando | Descripción |
|---|---|
| `PILOTES` | Abre el gestor gráfico principal con lista, vista previa, CRUD, presets, Layout y DXF. |
| `PILOTE_CREAR` | Modo 1: Crear una nueva tipología de pilote mediante el editor de 5 pestañas. |
| `PILOTE_EDITAR` | Modo 2: Seleccionar una entidad en pantalla (o elegir por ID) para modificar y actualizar paramétricamente. |
| `PILOTE_ACTUALIZAR` | Regenera todas las tipologías guardadas en el DWG manteniendo sus posiciones. |
| `PILOTE_LAYOUT` | Configura formato ISO (A4–A0/personalizado), márgenes, impresora y genera Layouts con Viewports bloqueados. |
| `PILOTE_CONFIG` | Configura unidades base Model Space (`m`, `cm`, `mm`), capas, respeto de plantilla y escalas por defecto. |
| `PILOTE_VERIFICAR` | Ejecuta validaciones geométricas sobre todas las tipologías del archivo. |
| `PILOTE_EXP_DXF` | Exporta el plano actual a formato DXF editable (versión 2018). |

---

## 8. Notas importantes y límites de alcance

- **No realiza cálculos estructurales ni cómputos de materiales**: representa fielmente los parámetros ingresados por el usuario y únicamente valida coherencia geométrica básica.
- **Model Space siempre 1:1 real**: toda la geometría se dibuja en unidades reales (`cm` por defecto, configurable a `m` o `mm`). Las escalas `1:25`, `1:20`, etc. se aplican únicamente en los Viewports de Layout y en los tamaños de texto/cota.
- **Respeto de plantillas**: con la opción *"Respetar capas y estilos existentes de plantilla"* activa (por defecto), no se alteran propiedades de capas, estilos ni bloques que ya existan en el archivo DWG del usuario.
- **Verificación local sin AutoCAD**: se incluyen pruebas automatizadas en `tests/` para validar sintaxis LISP/DCL, consistencia de claves de diálogo y exactitud geométrica de las 10 tipologías del PDF.
