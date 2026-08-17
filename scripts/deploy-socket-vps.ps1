# Deploy the Alghaith Socket.io server to the EXISTING VPS (same one as LiveKit).
# Usage (PowerShell):
#   $env:ALGHAITH_VPS_PASSWORD = 'your-root-password'
#   .\scripts\deploy-socket-vps.ps1
#
# This uploads vps-socket to /opt/alghaith-socket, runs bootstrap (node/redis/
# nginx/certbot/pm2), then syncs SOCKET_BROADCAST_KEY to Railway and redeploys.
#
# IMPORTANT (before running): point DNS first:
#   socket.alghaithst.com  A  â†’  155.117.43.250
#   (currently it points to GoDaddy shared hosting 216.150.16.129 â€” wrong.)

$ErrorActionPreference = "Stop"
$Root = Split-Path -Parent $PSScriptRoot
$Backend = Join-Path $Root "backend"
$Socket = Join-Path $Root "vps-socket"
$HostName = "155.117.43.250"
$Port = 10034
$User = "administrator"
$Domain = "socket.alghaithst.com"
$RemoteDir = "/opt/alghaith-socket"

if (-not $env:ALGHAITH_VPS_PASSWORD) {
    Write-Host "Set ALGHAITH_VPS_PASSWORD then re-run. Example:" -ForegroundColor Yellow
    Write-Host '  $env:ALGHAITH_VPS_PASSWORD = ''****''' -ForegroundColor Cyan
    Write-Host "  .\scripts\deploy-socket-vps.ps1" -ForegroundColor Cyan
    exit 1
}

$plink = Get-Command plink -ErrorAction SilentlyContinue
$pscp = Get-Command pscp -ErrorAction SilentlyContinue
if (-not $plink -or -not $pscp) {
    $putty = "C:\Program Files\PuTTY"
    if (Test-Path "$putty\plink.exe") {
        $plink = Get-Item "$putty\plink.exe"
        $pscp = Get-Item "$putty\pscp.exe"
    }
}

if (-not $plink) {
    throw "PuTTY plink/pscp required on Windows for password SSH. Install PuTTY or enable key auth on the VPS."
}

$plinkPath = if ($plink -is [System.Management.Automation.ApplicationInfo]) { $plink.Source } else { $plink.FullName }
$pscpPath = if ($pscp -is [System.Management.Automation.ApplicationInfo]) { $pscp.Source } else { $pscp.FullName }

$pw = $env:ALGHAITH_VPS_PASSWORD
$target = "${User}@${HostName}"
$sudoRemote = "echo '$pw' | sudo -S"

Write-Host "Creating remote dir..." -ForegroundColor Green
& $plinkPath -ssh -P $Port -pw $pw -batch $target "$sudoRemote mkdir -p $RemoteDir && $sudoRemote chown -R ${User}:${User} $RemoteDir"

Write-Host "Uploading socket server files..." -ForegroundColor Green
$files = @(
    "server.js",
    "package.json",
    ".env.example",
    "alghaith-socket-nginx.conf",
    "bootstrap-vps.sh"
)
foreach ($f in $files) {
    & $pscpPath -P $Port -pw $pw -batch (Join-Path $Socket $f) "${target}:$RemoteDir/"
}

Write-Host "Running bootstrap on VPS..." -ForegroundColor Green
& $plinkPath -ssh -P $Port -pw $pw -batch $target "export ALGHAITH_SUDO_PASS='$pw'; chmod +x $RemoteDir/bootstrap-vps.sh && SOCKET_DOMAIN=$Domain bash $RemoteDir/bootstrap-vps.sh"

Write-Host "Reading BROADCAST_KEY from VPS..." -ForegroundColor Green
$envFile = & $plinkPath -ssh -P $Port -pw $pw -batch $target "cat $RemoteDir/.env"
$key = $null
foreach ($line in $envFile) {
    if ($line -match '^BROADCAST_KEY=(.*)$') {
        $key = $Matches[1].Trim()
    }
}
if (-not $key) {
    throw "Could not read BROADCAST_KEY from $RemoteDir/.env"
}

Push-Location $Backend
try {
    & railway variables set "SOCKET_BROADCAST_KEY=$key" --skip-deploys | Out-Null
    & railway variables set "SOCKET_BROADCAST_URL=https://$Domain" --skip-deploys | Out-Null
    Write-Host "Railway set SOCKET_BROADCAST_KEY (hidden)" -ForegroundColor Green
    Write-Host "Railway set SOCKET_BROADCAST_URL=https://$Domain" -ForegroundColor Green
    & railway up .. --path-as-root --detach | Out-Null
} finally { Pop-Location }

Write-Host ""
Write-Host "Socket server deployed. Verify:" -ForegroundColor Green
Write-Host "  curl -I https://$Domain/health" -ForegroundColor Cyan
Write-Host "  curl -I https://$Domain/socket.io/?EIO=4&transport=polling" -ForegroundColor Cyan

