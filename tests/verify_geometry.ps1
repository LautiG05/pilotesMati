# ==========================================================================
# verify_geometry.ps1 - Verificacion matematica de P1..P10, escalas y SVG
# Valida coherencia geometrica de presets/ejemplo_18201.pgd, casos borde,
# conversion de unidades (m/cm/mm), CustomScale de Viewports y genera una
# vista previa SVG para inspeccion visual de proporciones y no-solapamiento.
# ==========================================================================

$ErrorActionPreference = "Stop"
$root = Split-Path -Parent (Split-Path -Parent $MyInvocation.MyCommand.Path)
$pgdPath = Join-Path $root "PilotesGen.bundle\Contents\presets\ejemplo_18201.pgd"
$svgPath = Join-Path $root "tests\preview_P1_P10.svg"

function Parse-Pgd($path) {
    $lines = Get-Content -Path $path -Encoding UTF8
    $section = $null
    $settings = @{}
    $piles = New-Object System.Collections.Generic.List[hashtable]
    $cur = $null
    foreach ($raw in $lines) {
        $ln = $raw.Trim()
        if ($ln -eq "" -or $ln.StartsWith(";")) { continue }
        if ($ln -eq "[SETTINGS]") {
            $section = "SETTINGS"
            continue
        }
        if ($ln -match '^\[PILE:(.+)\]$') {
            if ($cur) { $piles.Add($cur) }
            $cur = @{}
            $section = "PILE"
            continue
        }
        $eq = $ln.IndexOf("=")
        if ($eq -gt 0) {
            $k = $ln.Substring(0, $eq).Trim()
            $v = $ln.Substring($eq + 1)
            if ($section -eq "SETTINGS") { $settings[$k] = $v }
            elseif ($section -eq "PILE" -and $cur) { $cur[$k] = $v }
        }
    }
    if ($cur) { $piles.Add($cur) }
    return @{ settings = $settings; piles = $piles }
}

function Parse-Zones($zstr) {
    $out = @()
    if (-not $zstr) { return $out }
    foreach ($it in ($zstr -split ';')) {
        if ($it.Trim() -eq "") { continue }
        $f = $it -split '\|'
        if ($f.Length -ge 4) {
            $out += @{
                type = $f[0].ToUpper()
                diam = [double]$f[1]
                pitch = [double]$f[2]
                length = [double]$f[3]
                mark = if ($f.Length -ge 5) { [int]$f[4] } else { 2 }
            }
        }
    }
    return ,$out
}

function Validate-Pile($p) {
    $errs = @()
    $d = [double]$p.diameter_cm
    $L = [double]$p.length_cm
    $cov = [double]$p.cover_cm
    $bq = [int]$p.long_qty
    $bd = [double]$p.long_diam_mm
    $bs = [double]$p.bot_setback_cm
    $zones = Parse-Zones $p.zones_str

    if ($d -le 0) { $errs += "D <= 0" }
    if ($L -le 0) { $errs += "L <= 0" }
    if (2 * $cov -ge $d) { $errs += "2*cover >= D" }
    $coreD = $d - 2 * $cov - ($bd / 10.0)
    if ($coreD -le 0) { $errs += "coreD <= 0" }
    if ($bq -gt 0) {
        $clear = ([Math]::PI * $coreD / $bq) - ($bd / 10.0)
        if ($clear -lt 0) { $errs += "bar overlap (clear=$([Math]::Round($clear,2))cm)" }
    }
    $zsum = 0.0
    foreach ($z in $zones) {
        if ($z.pitch -le 0) { $errs += "pitch <= 0" }
        if ($z.diam -le 0) { $errs += "zDiam <= 0" }
        if ($z.length -le 0) { $errs += "zLen <= 0" }
        $zsum += $z.length
    }
    if ($zsum + $bs -gt $L + 0.5) {
        $errs += "zsum($zsum) + bot_setback($bs) > L($L)"
    }
    return @{ errs = $errs; zsum = $zsum; coreD = $d - 2 * $cov }
}

$data = Parse-Pgd $pgdPath
Write-Host "=== VERIFICACION GEOMETRICA P1..P10 (ejemplo_18201.pgd) ===" -ForegroundColor Cyan

$failed = 0
foreach ($p in $data.piles) {
    $res = Validate-Pile $p
    $zones = Parse-Zones $p.zones_str
    $sumCheck = [double]$res.zsum + [double]$p.bot_setback_cm
    $status = if ($res.errs.Count -eq 0 -and [Math]::Abs($sumCheck - [double]$p.length_cm) -lt 0.5) { "PASS" } else { "FAIL"; $failed++ }
    $color = if ($status -eq "PASS") { "Green" } else { "Red" }
    Write-Host ("  [{0}] {1,-3}  D={2,2}cm  Dcore={3,2}cm  L={4,4}cm  {5,2}Ø{6,-2}  Zonas={7} (sum={8,4}cm + retiro={9,3}cm = {10,4}cm)" -f `
        $status, $p.id, $p.diameter_cm, $res.coreD, $p.length_cm, $p.long_qty, $p.long_diam_mm, $zones.Count, $res.zsum, $p.bot_setback_cm, $sumCheck) -ForegroundColor $color
    foreach ($e in $res.errs) {
        Write-Host "         ERROR: $e" -ForegroundColor Red
    }
}

# Verificar casos borde negativos (el validador DEBE detectarlos)
Write-Host ""
Write-Host "=== PRUEBAS DE CASOS BORDE (RECHAZO ESPERADO) ===" -ForegroundColor Cyan
$badCases = @(
    @{ name = "Diametro 0"; p = @{ id="X1"; diameter_cm=0; length_cm=600; cover_cm=5; long_qty=8; long_diam_mm=16; bot_setback_cm=50; zones_str="ESPIRAL|8|15|550|2" } },
    @{ name = "Recubrimiento excesivo"; p = @{ id="X2"; diameter_cm=40; length_cm=600; cover_cm=22; long_qty=8; long_diam_mm=16; bot_setback_cm=50; zones_str="ESPIRAL|8|15|550|2" } },
    @{ name = "Tramos > Longitud"; p = @{ id="X3"; diameter_cm=50; length_cm=600; cover_cm=5; long_qty=8; long_diam_mm=16; bot_setback_cm=100; zones_str="ESPIRAL|8|10|200|2;ESPIRAL|8|20|400|3" } },
    @{ name = "Paso espiral negativo"; p = @{ id="X4"; diameter_cm=50; length_cm=600; cover_cm=5; long_qty=8; long_diam_mm=16; bot_setback_cm=50; zones_str="ESPIRAL|8|-10|550|2" } },
    @{ name = "Superposicion fisica barras"; p = @{ id="X5"; diameter_cm=30; length_cm=600; cover_cm=5; long_qty=40; long_diam_mm=25; bot_setback_cm=50; zones_str="ESPIRAL|8|15|550|2" } }
)
foreach ($bc in $badCases) {
    $r = Validate-Pile $bc.p
    if ($r.errs.Count -gt 0) {
        Write-Host ("  [PASS] {0,-30} -> rechazado: {1}" -f $bc.name, ($r.errs -join ", ")) -ForegroundColor Green
    } else {
        Write-Host ("  [FAIL] {0,-30} -> debio ser rechazado!" -f $bc.name) -ForegroundColor Red
        $failed++
    }
}

# Verificar conversion de escalas Viewport CustomScale = (ms_unit -> mm) / denom
Write-Host ""
Write-Host "=== VERIFICACION DE ESCALAS VIEWPORT (CustomScale) ===" -ForegroundColor Cyan
$scaleTests = @(
    @{ unit="cm"; toMm=10.0;   denom=25.0; expected=0.4 },
    @{ unit="cm"; toMm=10.0;   denom=20.0; expected=0.5 },
    @{ unit="m";  toMm=1000.0; denom=25.0; expected=40.0 },
    @{ unit="m";  toMm=1000.0; denom=20.0; expected=50.0 },
    @{ unit="mm"; toMm=1.0;    denom=25.0; expected=0.04 },
    @{ unit="mm"; toMm=1.0;    denom=50.0; expected=0.02 }
)
foreach ($st in $scaleTests) {
    $actual = $st.toMm / $st.denom
    $ok = [Math]::Abs($actual - $st.expected) -lt 1e-9
    if (-not $ok) { $failed++ }
    Write-Host ("  [{0}] MS={1,-2}  1:{2,-2}  CustomScale={3}" -f ($(if($ok){"PASS"}else{"FAIL"})), $st.unit, $st.denom, $actual) -ForegroundColor ($(if($ok){"Green"}else{"Red"}))
}

# --- Generar SVG de verificacion visual para P1..P10 ---
$aciHex = @{
    "4"="#00FFFF"; "1"="#FF3333"; "3"="#22CC44"; "8"="#BBBBBB"; "161"="#8899FF";
    "2"="#FFEE00"; "64"="#99AA22"; "30"="#FF9922"; "6"="#EE44EE"; "5"="#3366FF"
}

$colW = 190
$svgW = $colW * $data.piles.Count + 40
$svgH = 620
$sb = New-Object System.Text.StringBuilder
[void]$sb.AppendLine("<svg xmlns='http://www.w3.org/2000/svg' width='$svgW' height='$svgH' viewBox='0 0 $svgW $svgH'>")
[void]$sb.AppendLine("<rect width='100%' height='100%' fill='#11161d'/>")
[void]$sb.AppendLine("<text x='20' y='26' fill='#e6edf3' font-family='Arial' font-size='16' font-weight='bold'>PilotesGen - Verificacion Geometrica P1..P10 (Escala proporcional de prueba)</text>")

$pxPerCm = 0.31
$yBase = 540.0
$idx = 0

foreach ($p in $data.piles) {
    $x0 = 20 + $idx * $colW
    $cx = $x0 + 62.0
    $d = [double]$p.diameter_cm * $pxPerCm * 1.65
    $L = [double]$p.length_cm * $pxPerCm
    $topProj = [double]$p.top_proj_cm * $pxPerCm
    $cov = [double]$p.cover_cm * $pxPerCm * 1.65
    $botSet = [double]$p.bot_setback_cm * $pxPerCm
    $yTop = $yBase - $L
    $yProj = $yTop - $topProj
    $yBarBot = $yBase - $botSet
    $fill = if ($aciHex.ContainsKey($p.hatch_color)) { $aciHex[$p.hatch_color] } else { "#00FFFF" }

    # Marco columna
    [void]$sb.AppendLine("<rect x='$($x0+4)' y='42' width='$($colW-8)' height='$($svgH-54)' fill='none' stroke='#30363d' stroke-width='1'/>")
    # Hormigon
    [void]$sb.AppendLine("<rect x='$($cx-$d/2)' y='$yTop' width='$d' height='$L' fill='$fill' fill-opacity='0.65' stroke='#ffffff' stroke-width='1.2'/>")
    # Proyeccion
    if ($topProj -gt 0) {
        [void]$sb.AppendLine("<polyline points='$($cx-$d/2),$yTop $($cx-$d/2),$yProj $($cx+$d/2),$yProj $($cx+$d/2),$yTop' fill='none' stroke='#8b949e' stroke-dasharray='4,3' stroke-width='1'/>")
    }
    # Espiral continua por tramos
    $zones = Parse-Zones $p.zones_str
    $yCur = $yTop
    $xCL = $cx - $d/2 + $cov
    $xCR = $cx + $d/2 - $cov
    foreach ($z in $zones) {
        $zLen = $z.length * $pxPerCm
        $zBot = [Math]::Min($yBase, $yCur + $zLen)
        $step = [Math]::Max(3.2, $z.pitch * $pxPerCm)
        $pts = New-Object System.Collections.Generic.List[string]
        $pts.Add("$xCL,$yCur")
        $pts.Add("$xCR,$yCur")
        $ys = $yCur; $dir = -1
        while ($ys + $step * 0.5 -lt $zBot) {
            $ys += $step * 0.5
            $xp = if ($dir -eq -1) { $xCL } else { $xCR }
            $pts.Add("$xp,$ys")
            $dir = -$dir
        }
        $pts.Add("$xCL,$zBot")
        [void]$sb.AppendLine("<polyline points='$($pts -join ' ')' fill='none' stroke='#111111' stroke-width='0.9'/>")
        $yCur = $zBot
    }
    # Barras longitudinales extremas
    [void]$sb.AppendLine("<line x1='$($xCL+1)' y1='$($yTop-$topProj*0.7)' x2='$($xCL+1)' y2='$yBarBot' stroke='#ff0000' stroke-width='1.1'/>")
    [void]$sb.AppendLine("<line x1='$($xCR-1)' y1='$($yTop-$topProj*0.7)' x2='$($xCR-1)' y2='$yBarBot' stroke='#ff0000' stroke-width='1.1'/>")

    # Corte A-A a la derecha
    $scx = $x0 + 138.0; $scy = 260.0; $sr = $d * 1.15; $scr = $sr * (([double]$p.diameter_cm - 2*[double]$p.cover_cm) / [double]$p.diameter_cm)
    [void]$sb.AppendLine("<circle cx='$scx' cy='$scy' r='$sr' fill='$fill' fill-opacity='0.65' stroke='#ffffff' stroke-width='1.2'/>")
    [void]$sb.AppendLine("<circle cx='$scx' cy='$scy' r='$scr' fill='none' stroke='#111111' stroke-width='1'/>")
    $bq = [int]$p.long_qty
    for ($b = 0; $b -lt $bq; $b++) {
        $ang = (90.0 + $b * (360.0 / $bq)) * [Math]::PI / 180.0
        $bx = $scx + ($scr - 2.2) * [Math]::Cos($ang)
        $by = $scy - ($scr - 2.2) * [Math]::Sin($ang)
        [void]$sb.AppendLine("<circle cx='$bx' cy='$by' r='1.8' fill='#ff0000'/>")
    }
    [void]$sb.AppendLine("<text x='$scx' y='$($scy+$sr+16)' text-anchor='middle' fill='#c9d1d9' font-family='Arial' font-size='9'>A-A ($($p.long_qty)Ø$($p.long_diam_mm))</text>")

    # Etiquetas
    [void]$sb.AppendLine("<text x='$($x0+$colW/2)' y='568' text-anchor='middle' fill='#ffffff' font-family='Arial' font-size='12' font-weight='bold'>$($p.id) (Ø$($p.diameter_cm))</text>")
    [void]$sb.AppendLine("<text x='$($x0+$colW/2)' y='583' text-anchor='middle' fill='#8b949e' font-family='Arial' font-size='9'>L=$($p.length_cm)cm | Cant: $($p.qty)</text>")
    [void]$sb.AppendLine("<text x='$($x0+$colW/2)' y='596' text-anchor='middle' fill='#8b949e' font-family='Arial' font-size='8'>$($p.description)</text>")

    $idx++
}
[void]$sb.AppendLine("</svg>")
[System.IO.File]::WriteAllText($svgPath, $sb.ToString(), [System.Text.Encoding]::UTF8)

Write-Host ""
Write-Host "Vista previa SVG generada: $svgPath" -ForegroundColor Cyan
if ($failed -eq 0) {
    Write-Host "RESULTADO FINAL: TODAS LAS PRUEBAS GEOMETRICAS PASARON." -ForegroundColor Green
    exit 0
} else {
    Write-Host "RESULTADO FINAL: $failed FALLO(S)." -ForegroundColor Red
    exit 1
}
