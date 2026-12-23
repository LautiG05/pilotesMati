# ==========================================================================
# start_web.ps1 - Servidor HTTP local sin dependencias para PilotesGen Web
# Usa System.Net.Sockets.TcpListener (NO requiere permisos de administrador
# ni reservas URL ACL en http.sys). Sirve en http://127.0.0.1:<Port>/
# y expone API para leer/guardar archivos .pgd compartidos con AutoCAD.
# ==========================================================================
param(
    [int]$Port = 8080,
    [switch]$NoBrowser
)

$ErrorActionPreference = "Stop"

$Root       = Split-Path -Parent $MyInvocation.MyCommand.Path
$WebDir     = Join-Path $Root "web"
$PresetsDir = Join-Path $Root "PilotesGen.bundle\Contents\presets"
$ExportsDir = Join-Path $Root "exports"

if (-not (Test-Path $WebDir)) {
    throw "No se encontro la carpeta web: $WebDir"
}
if (-not (Test-Path $PresetsDir)) {
    New-Item -ItemType Directory -Path $PresetsDir -Force | Out-Null
}

function Get-MimeType([string]$FilePath) {
    $ext = [System.IO.Path]::GetExtension($FilePath).ToLowerInvariant()
    switch ($ext) {
        ".html" { return "text/html; charset=utf-8" }
        ".htm"  { return "text/html; charset=utf-8" }
        ".css"  { return "text/css; charset=utf-8" }
        ".js"   { return "application/javascript; charset=utf-8" }
        ".json" { return "application/json; charset=utf-8" }
        ".svg"  { return "image/svg+xml; charset=utf-8" }
        ".png"  { return "image/png" }
        ".jpg"  { return "image/jpeg" }
        ".ico"  { return "image/x-icon" }
        ".pgd"  { return "text/plain; charset=utf-8" }
        ".dxf"  { return "application/dxf; charset=utf-8" }
        default { return "application/octet-stream" }
    }
}

function Get-ReasonPhrase([int]$StatusCode) {
    switch ($StatusCode) {
        200 { return "OK" }
        400 { return "Bad Request" }
        403 { return "Forbidden" }
        404 { return "Not Found" }
        405 { return "Method Not Allowed" }
        500 { return "Internal Server Error" }
        default { return "OK" }
    }
}

function Send-HttpBytes($Stream, [int]$StatusCode, [byte[]]$BodyBytes, [string]$ContentType, [bool]$HeadOnly) {
    $reason = Get-ReasonPhrase $StatusCode
    $len = if ($BodyBytes) { $BodyBytes.Length } else { 0 }
    $headers = "HTTP/1.1 $StatusCode $reason`r`n" +
               "Content-Type: $ContentType`r`n" +
               "Content-Length: $len`r`n" +
               "Cache-Control: no-store`r`n" +
               "Connection: close`r`n`r`n"
    $hdrBytes = [System.Text.Encoding]::ASCII.GetBytes($headers)
    $Stream.Write($hdrBytes, 0, $hdrBytes.Length)
    if (-not $HeadOnly -and $len -gt 0) {
        $Stream.Write($BodyBytes, 0, $len)
    }
    $Stream.Flush()
}

function Send-HttpText($Stream, [int]$StatusCode, [string]$Body, [string]$ContentType, [bool]$HeadOnly) {
    $bytes = [System.Text.Encoding]::UTF8.GetBytes($Body)
    Send-HttpBytes $Stream $StatusCode $bytes $ContentType $HeadOnly
}

function Send-HttpJson($Stream, [int]$StatusCode, $Object, [bool]$HeadOnly) {
    $json = $Object | ConvertTo-Json -Depth 6 -Compress
    Send-HttpText $Stream $StatusCode $json "application/json; charset=utf-8" $HeadOnly
}

function Sanitize-FileName([string]$RawName, [string]$RequiredExt) {
    $decoded = [System.Uri]::UnescapeDataString($RawName).Trim()
    $base = [System.IO.Path]::GetFileName($decoded)
    if ([string]::IsNullOrWhiteSpace($base)) { return $null }
    if ($base -match '[<>:"/\\|?*\x00-\x1F]') { return $null }
    if (-not $base.ToLowerInvariant().EndsWith($RequiredExt)) {
        $base = "$base$RequiredExt"
    }
    return $base
}

function Read-HttpRequest($Stream) {
    $ms = New-Object System.IO.MemoryStream
    $buf = New-Object byte[] 4096
    $headerEnd = -1

    while ($headerEnd -lt 0) {
        $read = $Stream.Read($buf, 0, $buf.Length)
        if ($read -le 0) { break }
        $ms.Write($buf, 0, $read)
        $arr = $ms.ToArray()
        for ($i = 0; $i -le $arr.Length - 4; $i++) {
            if ($arr[$i] -eq 13 -and $arr[$i+1] -eq 10 -and $arr[$i+2] -eq 13 -and $arr[$i+3] -eq 10) {
                $headerEnd = $i
                break
            }
        }
        if ($ms.Length -gt 65536) { throw "Encabezados HTTP demasiado grandes." }
    }

    if ($headerEnd -lt 0) { return $null }

    $allBytes = $ms.ToArray()
    $hdrText = [System.Text.Encoding]::ASCII.GetString($allBytes, 0, $headerEnd)
    $hdrLines = $hdrText -split "`r`n"
    if ($hdrLines.Count -eq 0) { return $null }

    $reqParts = $hdrLines[0] -split " "
    if ($reqParts.Count -lt 2) { return $null }
    $method = $reqParts[0].ToUpperInvariant()
    $rawTarget = $reqParts[1]
    $pathOnly = ($rawTarget -split '\?')[0]

    $contentLength = 0
    for ($i = 1; $i -lt $hdrLines.Count; $i++) {
        if ($hdrLines[$i] -match '^(?i)Content-Length:\s*(\d+)$') {
            $contentLength = [int]$Matches[1]
        }
    }

    $bodyStart = $headerEnd + 4
    $bodyBytes = New-Object System.IO.MemoryStream
    $already = $allBytes.Length - $bodyStart
    if ($already -gt 0) {
        $bodyBytes.Write($allBytes, $bodyStart, $already)
    }
    while ($bodyBytes.Length -lt $contentLength) {
        $toRead = [Math]::Min($buf.Length, $contentLength - [int]$bodyBytes.Length)
        $read = $Stream.Read($buf, 0, $toRead)
        if ($read -le 0) { break }
        $bodyBytes.Write($buf, 0, $read)
    }

    $bodyStr = if ($bodyBytes.Length -gt 0) {
        [System.Text.Encoding]::UTF8.GetString($bodyBytes.ToArray())
    } else { "" }

    return @{
        Method = $method
        Path   = $pathOnly
        Body   = $bodyStr
    }
}

$Listener = New-Object System.Net.Sockets.TcpListener([System.Net.IPAddress]::Loopback, $Port)
try {
    $Listener.Start()
} catch {
    Write-Host "ERROR: No se pudo iniciar el servidor en el puerto $Port" -ForegroundColor Red
    Write-Host $_.Exception.Message -ForegroundColor Red
    Write-Host "Pruebe otro puerto: powershell -ExecutionPolicy Bypass -File start_web.ps1 -Port 8081" -ForegroundColor Yellow
    exit 1
}

$Url = "http://127.0.0.1:$Port/"
Write-Host "=========================================================" -ForegroundColor Cyan
Write-Host "  PilotesGen Web (Localhost)" -ForegroundColor Cyan
Write-Host "  URL:     $Url" -ForegroundColor Green
Write-Host "  Presets: $PresetsDir" -ForegroundColor Gray
Write-Host "  Presione Ctrl+C para detener el servidor." -ForegroundColor Gray
Write-Host "=========================================================" -ForegroundColor Cyan

if (-not $NoBrowser) {
    try { Start-Process $Url | Out-Null } catch {}
}

try {
    while ($true) {
        $Client = $Listener.AcceptTcpClient()
        try {
            $Client.ReceiveTimeout = 5000
            $Client.SendTimeout = 5000
            $Stream = $Client.GetStream()
            $Req = Read-HttpRequest $Stream
            if (-not $Req) { continue }

            $Method = $Req.Method
            $Path = $Req.Path
            $HeadOnly = ($Method -eq "HEAD")

            if ($Path -eq "/api/health" -and ($Method -eq "GET" -or $HeadOnly)) {
                Send-HttpJson $Stream 200 @{ ok = $true; app = "PilotesGen Web"; port = $Port; presetsDir = $PresetsDir } $HeadOnly
                continue
            }

            if ($Path -eq "/api/presets" -and ($Method -eq "GET" -or $HeadOnly)) {
                $files = Get-ChildItem -Path $PresetsDir -Filter "*.pgd" -File -ErrorAction SilentlyContinue |
                    Sort-Object Name |
                    ForEach-Object {
                        @{
                            name = $_.Name
                            size = $_.Length
                            updated = $_.LastWriteTime.ToString("yyyy-MM-dd HH:mm:ss")
                        }
                    }
                Send-HttpJson $Stream 200 @{ presets = @($files) } $HeadOnly
                continue
            }

            if ($Path -match '^/api/presets/(.+)$') {
                $fileName = Sanitize-FileName $Matches[1] ".pgd"
                if (-not $fileName) {
                    Send-HttpJson $Stream 400 @{ ok = $false; error = "Nombre de archivo .pgd invalido." } $HeadOnly
                    continue
                }
                $targetPath = Join-Path $PresetsDir $fileName

                if ($Method -eq "GET" -or $HeadOnly) {
                    if (-not (Test-Path $targetPath -PathType Leaf)) {
                        Send-HttpJson $Stream 404 @{ ok = $false; error = "Preset no encontrado: $fileName" } $HeadOnly
                        continue
                    }
                    $content = [System.IO.File]::ReadAllText($targetPath, [System.Text.Encoding]::UTF8)
                    Send-HttpText $Stream 200 $content "text/plain; charset=utf-8" $HeadOnly
                    continue
                }

                if ($Method -eq "POST" -or $Method -eq "PUT") {
                    if ([string]::IsNullOrWhiteSpace($Req.Body)) {
                        Send-HttpJson $Stream 400 @{ ok = $false; error = "El contenido del preset esta vacio." } $false
                        continue
                    }
                    $utf8NoBom = New-Object System.Text.UTF8Encoding($false)
                    [System.IO.File]::WriteAllText($targetPath, $Req.Body, $utf8NoBom)
                    Send-HttpJson $Stream 200 @{ ok = $true; name = $fileName; path = $targetPath } $false
                    continue
                }

                Send-HttpJson $Stream 405 @{ ok = $false; error = "Metodo no permitido." } $false
                continue
            }

            if ($Path -eq "/api/export/dxf" -and $Method -eq "POST") {
                $payload = $Req.Body | ConvertFrom-Json
                $fileName = Sanitize-FileName ([string]$payload.filename) ".dxf"
                if (-not $fileName) { $fileName = "pilotes_export.dxf" }
                if (-not (Test-Path $ExportsDir)) {
                    New-Item -ItemType Directory -Path $ExportsDir -Force | Out-Null
                }
                $outPath = Join-Path $ExportsDir $fileName
                [System.IO.File]::WriteAllText($outPath, [string]$payload.content, [System.Text.Encoding]::ASCII)
                Send-HttpJson $Stream 200 @{ ok = $true; name = $fileName; path = $outPath } $false
                continue
            }

            if ($Method -ne "GET" -and -not $HeadOnly) {
                Send-HttpJson $Stream 405 @{ ok = $false; error = "Metodo no permitido." } $false
                continue
            }

            $rel = if ($Path -eq "/") { "index.html" } else { [System.Uri]::UnescapeDataString($Path).TrimStart("/").Replace("/", [System.IO.Path]::DirectorySeparatorChar) }
            $fullPath = [System.IO.Path]::GetFullPath((Join-Path $WebDir $rel))
            $webRootFull = [System.IO.Path]::GetFullPath($WebDir)
            if (-not $fullPath.StartsWith($webRootFull, [System.StringComparison]::OrdinalIgnoreCase)) {
                Send-HttpText $Stream 403 "Acceso denegado" "text/plain; charset=utf-8" $HeadOnly
                continue
            }
            if (-not (Test-Path $fullPath -PathType Leaf)) {
                Send-HttpText $Stream 404 "No encontrado: $Path" "text/plain; charset=utf-8" $HeadOnly
                continue
            }

            $bytes = [System.IO.File]::ReadAllBytes($fullPath)
            Send-HttpBytes $Stream 200 $bytes (Get-MimeType $fullPath) $HeadOnly
        } catch {
            try {
                Send-HttpJson $Stream 500 @{ ok = $false; error = $_.Exception.Message } $false
            } catch {}
        } finally {
            $Client.Close()
        }
    }
} finally {
    $Listener.Stop()
    Write-Host "`nServidor detenido." -ForegroundColor Yellow
}
