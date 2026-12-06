# ==============================================================================
# THE DAILY TEN — Zero-Dependency Local PWA Web Magazine Server
# ==============================================================================
param(
    [int]$Port = 8765,
    [switch]$NoBrowser
)

$ErrorActionPreference = "Continue"
$ScriptRoot = Split-Path -Parent $MyInvocation.MyCommand.Path
$ProjectRoot = Split-Path -Parent $ScriptRoot
$FetchScript = Join-Path $ScriptRoot "fetch_news.ps1"

function Get-LanIp {
    try {
        $ip = Get-NetIPAddress -AddressFamily IPv4 -ErrorAction SilentlyContinue |
            Where-Object {
                $_.IPAddress -notlike '127.*' -and
                $_.IPAddress -notlike '169.254.*' -and
                $_.InterfaceAlias -notmatch 'vEthernet|Loopback|WSL|Virtual'
            } |
            Select-Object -First 1 -ExpandProperty IPAddress
        if ($ip) { return $ip }
    } catch {}
    return "localhost"
}

$LanIp = Get-LanIp
$LocalUrl = "http://localhost:$Port/"
$LanUrl = "http://${LanIp}:${Port}/"

$Listener = New-Object System.Net.HttpListener
$LanBound = $false
try {
    $Listener.Prefixes.Add("http://+:$Port/")
    $Listener.Start()
    $LanBound = $true
} catch {
    $Listener = New-Object System.Net.HttpListener
    $Listener.Prefixes.Add("http://localhost:$Port/")
    $Listener.Prefixes.Add("http://127.0.0.1:$Port/")
    $Listener.Start()
}

$MimeTypes = @{
    ".html"        = "text/html; charset=utf-8"
    ".css"         = "text/css; charset=utf-8"
    ".js"          = "application/javascript; charset=utf-8"
    ".json"        = "application/json; charset=utf-8"
    ".webmanifest" = "application/manifest+json; charset=utf-8"
    ".svg"         = "image/svg+xml"
    ".png"         = "image/png"
    ".jpg"         = "image/jpeg"
    ".jpeg"        = "image/jpeg"
    ".ico"         = "image/x-icon"
}

Write-Host "========================================================" -ForegroundColor Cyan
Write-Host " THE DAILY TEN — 웹매거진 서버가 실행 중입니다" -ForegroundColor Cyan
Write-Host "========================================================" -ForegroundColor Cyan
Write-Host "  PC 접속 주소     : $LocalUrl" -ForegroundColor Green
if ($LanBound) {
    Write-Host "  휴대폰(Wi-Fi) 주소: $LanUrl" -ForegroundColor Yellow
} else {
    Write-Host "  (참고) 같은 Wi-Fi 휴대폰 접속은 관리자 권한 실행 시 활성화됩니다." -ForegroundColor DarkGray
}
Write-Host "  종료하려면 이 창을 닫거나 Ctrl+C를 누르세요." -ForegroundColor Gray
Write-Host "========================================================" -ForegroundColor Cyan

if (-not $NoBrowser) {
    Start-Process $LocalUrl
}

function Send-Bytes($Response, [byte[]]$Bytes, [string]$ContentType, [int]$StatusCode = 200) {
    $Response.StatusCode = $StatusCode
    $Response.ContentType = $ContentType
    $Response.Headers.Add("Cache-Control", "no-cache")
    $Response.ContentLength64 = $Bytes.Length
    $Response.OutputStream.Write($Bytes, 0, $Bytes.Length)
    $Response.OutputStream.Close()
}

function Send-Json($Response, $Obj, [int]$StatusCode = 200) {
    $json = $Obj | ConvertTo-Json -Depth 6
    $bytes = [System.Text.Encoding]::UTF8.GetBytes($json)
    Send-Bytes $Response $bytes "application/json; charset=utf-8" $StatusCode
}

try {
    while ($Listener.IsListening) {
        $Context = $Listener.GetContext()
        $Req = $Context.Request
        $Res = $Context.Response
        $Path = $Req.Url.AbsolutePath

        try {
            if ($Path -eq "/api/info") {
                Send-Json $Res ([PSCustomObject]@{
                    localUrl = $LocalUrl
                    lanUrl   = if ($LanBound) { $LanUrl } else { $LocalUrl }
                    lanBound = $LanBound
                    port     = $Port
                })
                continue
            }

            if ($Path -eq "/api/refresh" -and $Req.HttpMethod -eq "POST") {
                Write-Host "[API] 실시간 뉴스 재수집 요청 수신..." -ForegroundColor Yellow
                & powershell -NoProfile -ExecutionPolicy Bypass -File $FetchScript
                Send-Json $Res ([PSCustomObject]@{ ok = $true; refreshedAt = (Get-Date).ToString("yyyy-MM-dd HH:mm:ss") })
                continue
            }

            if ($Path -eq "/" -or [string]::IsNullOrWhiteSpace($Path)) {
                $RelPath = "index.html"
            } else {
                $RelPath = [System.Uri]::UnescapeDataString($Path.TrimStart('/')).Replace('/', '\')
            }

            # Security: block directory traversal
            if ($RelPath.Contains("..")) {
                Send-Json $Res ([PSCustomObject]@{ error = "Forbidden" }) 403
                continue
            }

            $FullPath = Join-Path $ProjectRoot $RelPath
            if (Test-Path -Path $FullPath -PathType Leaf) {
                $Ext = [System.IO.Path]::GetExtension($FullPath).ToLowerInvariant()
                $Ct = if ($MimeTypes.ContainsKey($Ext)) { $MimeTypes[$Ext] } else { "application/octet-stream" }
                $Bytes = [System.IO.File]::ReadAllBytes($FullPath)
                Send-Bytes $Res $Bytes $Ct 200
            } else {
                $Msg = [System.Text.Encoding]::UTF8.GetBytes("404 Not Found")
                Send-Bytes $Res $Msg "text/plain; charset=utf-8" 404
            }
        } catch {
            $errMsg = $_.Exception.Message
            $isClientAbort = ($_.Exception -is [System.Net.HttpListenerException]) -or
                             ($_.Exception.InnerException -is [System.Net.HttpListenerException]) -or
                             ($errMsg -match '지정된 네트워크 이름|network name is no longer available|forcibly closed|aborted|중단되었습니다')
            if (-not $isClientAbort) {
                Write-Host "[ERR] $errMsg" -ForegroundColor Red
            }
            try { $Res.Abort() } catch {}
        }
    }
} finally {
    $Listener.Stop()
    $Listener.Close()
}
