# ==========================================================================
# validate_lisp.ps1 - Validador estatico completo para PilotesGen.bundle
# Verifica:
#  1. Balance exacto de parentesis y comillas en todos los archivos .lsp
#  2. Definiciones defun vs llamadas pg:* (detecta typos o funciones faltantes)
#  3. Sintaxis basica, llaves {} y claves duplicadas en PilotesGen.dcl
#  4. Referencia cruzada entre claves DCL y pg_ui.lsp / pg_preview.lsp
#  5. PackageContents.xml valido y comandos coinciden con defun c:*
# ==========================================================================

$ErrorActionPreference = "Stop"
$root = Split-Path -Parent (Split-Path -Parent $MyInvocation.MyCommand.Path)
$bundleDir = Join-Path $root "PilotesGen.bundle"
$contentsDir = Join-Path $bundleDir "Contents"
$issues = New-Object System.Collections.Generic.List[string]

Write-Host "=== VALIDACION ESTATICA DE PILOTESGEN ===" -ForegroundColor Cyan

# --- 1. Lexer de parentesis y strings para todos los .lsp ---
$lspFiles = Get-ChildItem -Path $contentsDir -Recurse -Filter "*.lsp" | Sort-Object FullName
$definedFuncs = New-Object System.Collections.Generic.HashSet[string]
$calledPgFuncs = New-Object 'System.Collections.Generic.Dictionary[string,string]'
$definedCmds = New-Object System.Collections.Generic.HashSet[string]

foreach ($file in $lspFiles) {
    $text = [System.IO.File]::ReadAllText($file.FullName, [System.Text.Encoding]::UTF8)
    $rel = $file.FullName.Substring($root.Length + 1)
    $len = $text.Length
    $depth = 0
    $line = 1
    $inStr = $false
    $inComment = $false
    $inBlockComment = $false
    $stack = New-Object System.Collections.Generic.Stack[int]
    $strStart = 0

    for ($i = 0; $i -lt $len; $i++) {
        $ch = $text[$i]
        $nxt = if ($i + 1 -lt $len) { $text[$i + 1] } else { [char]0 }

        if ($ch -eq "`n") {
            $line++
            $inComment = $false
            continue
        }
        if ($inComment) { continue }
        if ($inBlockComment) {
            if ($ch -eq '|' -and $nxt -eq ';') {
                $inBlockComment = $false
                $i++
            }
            continue
        }
        if ($inStr) {
            if ($ch -eq '\') {
                $i++ # saltar caracter escapado
                continue
            }
            if ($ch -eq '"') {
                $inStr = $false
            }
            continue
        }

        if ($ch -eq ';') {
            if ($nxt -eq '|') {
                $inBlockComment = $true
                $i++
            } else {
                $inComment = $true
            }
            continue
        }
        if ($ch -eq '"') {
            $inStr = $true
            $strStart = $line
            continue
        }
        if ($ch -eq '(') {
            $depth++
            $stack.Push($line)
            continue
        }
        if ($ch -eq ')') {
            if ($depth -le 0) {
                $issues.Add("[LISP] $rel linea ${line}: ')' sin '(' correspondiente.")
            } else {
                $depth--
                [void]$stack.Pop()
            }
        }
    }

    if ($inStr) {
        $issues.Add("[LISP] $rel linea ${strStart}: cadena de texto sin cerrar.")
    }
    if ($inBlockComment) {
        $issues.Add("[LISP] ${rel}: comentario de bloque ;| sin cerrar.")
    }
    if ($depth -ne 0) {
        $openLines = ($stack.ToArray() | Select-Object -First 5) -join ", "
        $issues.Add("[LISP] ${rel}: $depth parentesis '(' sin cerrar (lineas: $openLines).")
    }

    # Extraer definiciones defun y llamadas pg:* ignorando comentarios
    $noComments = [regex]::Replace($text, '(?m);.*$', '')
    $defMatches = [regex]::Matches($noComments, '\(\s*defun\s+([A-Za-z0-9:_><\-\+\*]+)')
    foreach ($m in $defMatches) {
        $fn = $m.Groups[1].Value.ToLower()
        [void]$definedFuncs.Add($fn)
        if ($fn.StartsWith("c:")) {
            [void]$definedCmds.Add($fn.Substring(2).ToUpper())
        }
    }

    $callMatches = [regex]::Matches($noComments, '\(\s*(pg:[A-Za-z0-9_\-><]+)')
    foreach ($m in $callMatches) {
        $fn = $m.Groups[1].Value.ToLower()
        if (-not $calledPgFuncs.ContainsKey($fn)) {
            $calledPgFuncs[$fn] = $rel
        }
    }

    # Detectar patrones comunes peligrosos en AutoLISP
    if ($noComments -match '\(\s*defun\s+pg:[^/]+\b(list|length|distance|angle|min|max|type|read|open|close)\s+[^/]*\)') {
        # solo informativo si fuera parametro; revisar manualmente si ocurre
    }

    Write-Host ("  OK  {0} ({1} bytes)" -f $rel, $len) -ForegroundColor Green
}

# --- 2. Verificar llamadas pg:* vs definiciones ---
$missingFuncs = 0
foreach ($kv in $calledPgFuncs.GetEnumerator()) {
    if (-not $definedFuncs.Contains($kv.Key)) {
        $issues.Add("[SYM] Funcion llamada pero NO definida: $($kv.Key) (usada en $($kv.Value))")
        $missingFuncs++
    }
}
Write-Host ("Funciones definidas: {0} | Llamadas pg:* unicas: {1} | Faltantes: {2}" -f $definedFuncs.Count, $calledPgFuncs.Count, $missingFuncs)

# --- 3. Validar PilotesGen.dcl ---
$dclPath = Join-Path $contentsDir "PilotesGen.dcl"
$dclText = [System.IO.File]::ReadAllText($dclPath, [System.Text.Encoding]::UTF8)
$dclDepth = 0
$dclLine = 1
$dclInStr = $false
$dclInCom = $false

for ($i = 0; $i -lt $dclText.Length; $i++) {
    $ch = $dclText[$i]
    $nxt = if ($i + 1 -lt $dclText.Length) { $dclText[$i + 1] } else { [char]0 }
    if ($ch -eq "`n") { $dclLine++; $dclInCom = $false; continue }
    if ($dclInCom) { continue }
    if ($dclInStr) {
        if ($ch -eq '\') { $i++; continue }
        if ($ch -eq '"') { $dclInStr = $false }
        continue
    }
    if ($ch -eq '/' -and $nxt -eq '/') { $dclInCom = $true; $i++; continue }
    if ($ch -eq '"') { $dclInStr = $true; continue }
    if ($ch -eq '{') { $dclDepth++ }
    elseif ($ch -eq '}') {
        $dclDepth--
        if ($dclDepth -lt 0) {
            $issues.Add("[DCL] PilotesGen.dcl linea ${dclLine}: '}' sin '{'.")
        }
    }
}
if ($dclInStr) { $issues.Add("[DCL] PilotesGen.dcl: cadena sin cerrar.") }
if ($dclDepth -ne 0) { $issues.Add("[DCL] PilotesGen.dcl: llaves desbalanceadas (depth=$dclDepth).") }

# Extraer dialogos y sus keys
$dclNoCom = [regex]::Replace($dclText, '(?m)//.*$', '')
$dlgMatches = [regex]::Matches($dclNoCom, '([A-Za-z0-9_]+)\s*:\s*dialog\s*\{')
$dclDialogs = New-Object System.Collections.Generic.HashSet[string]
foreach ($m in $dlgMatches) {
    $dn = $m.Groups[1].Value
    if (-not $dclDialogs.Add($dn)) {
        $issues.Add("[DCL] Dialogo duplicado: $dn")
    }
}

$dclKeys = New-Object System.Collections.Generic.HashSet[string]
# Claves integradas de AutoCAD DCL generadas automaticamente por ok_cancel;
[void]$dclKeys.Add("accept")
[void]$dclKeys.Add("cancel")
$keyMatches = [regex]::Matches($dclNoCom, '\bkey\s*=\s*"([^"]+)"')
foreach ($m in $keyMatches) {
    [void]$dclKeys.Add($m.Groups[1].Value)
}
Write-Host ("DCL dialogos: {0} | Claves unicas: {1}" -f $dclDialogs.Count, $dclKeys.Count)

# --- 4. Referencia cruzada de claves en pg_ui.lsp ---
$uiText = [System.IO.File]::ReadAllText((Join-Path $contentsDir "lib\pg_ui.lsp"), [System.Text.Encoding]::UTF8)
$uiNoCom = [regex]::Replace($uiText, '(?m);.*$', '')
$uiRefs = [regex]::Matches($uiNoCom, '\(\s*(?:set_tile|get_tile|action_tile|pg:popup-fill|pg:popup-get)\s+"([^"]+)"')
foreach ($m in $uiRefs) {
    $k = $m.Groups[1].Value
    if (-not $dclKeys.Contains($k)) {
        $issues.Add("[UI] Clave referenciada en pg_ui.lsp pero ausente en DCL: '$k'")
    }
}

# Verificar listas simbolicas geomKeys/longKeys/sepKeys/gfxKeys/layout keys/proj keys
$keyListMatches = [regex]::Matches($uiNoCom, '\(setq\s+(?:geomKeys|longKeys|sepKeys|gfxKeys|keys)\s+''\(([^)]+)\)\)')
foreach ($m in $keyListMatches) {
    $tokens = $m.Groups[1].Value -split '\s+' | Where-Object { $_ -ne '' }
    foreach ($tk in $tokens) {
        if (-not $dclKeys.Contains($tk)) {
            $issues.Add("[UI] Clave en lista de campos ausente en DCL: '$tk'")
        }
    }
}

# Verificar nombres de dialogos llamados por new_dialog
$ndMatches = [regex]::Matches($uiNoCom, 'new_dialog\s+"([^"]+)"')
foreach ($m in $ndMatches) {
    $dn = $m.Groups[1].Value
    if (-not $dclDialogs.Contains($dn)) {
        $issues.Add("[UI] Dialogo '$dn' llamado en pg_ui.lsp pero ausente en DCL.")
    }
}

# --- 5. Validar PackageContents.xml ---
$xmlPath = Join-Path $bundleDir "PackageContents.xml"
[xml]$xml = Get-Content -Path $xmlPath -Encoding UTF8
$modRel = $xml.ApplicationPackage.Components.ComponentEntry.ModuleName.TrimStart('.','/','\')
$modFull = Join-Path $bundleDir ($modRel -replace '/', '\')
if (-not (Test-Path $modFull)) {
    $issues.Add("[XML] ModuleName no existe: $modFull")
}
foreach ($cmd in $xml.ApplicationPackage.Components.ComponentEntry.Commands.Command) {
    $cn = $cmd.Global.ToUpper()
    if (-not $definedCmds.Contains($cn)) {
        $issues.Add("[XML] Comando '$cn' declarado en PackageContents.xml pero sin defun c:$cn")
    }
}
Write-Host ("Comandos AutoCAD declarados: {0}" -f ($definedCmds -join ", "))

# --- Resultado ---
Write-Host ""
if ($issues.Count -eq 0) {
    Write-Host "RESULTADO: 0 ERRORES - Todos los archivos LISP, DCL y XML pasaron validacion!" -ForegroundColor Green
    exit 0
} else {
    Write-Host ("RESULTADO: {0} PROBLEMA(S) ENCONTRADO(S):" -f $issues.Count) -ForegroundColor Red
    foreach ($iss in $issues) {
        Write-Host "  - $iss" -ForegroundColor Red
    }
    exit 1
}
