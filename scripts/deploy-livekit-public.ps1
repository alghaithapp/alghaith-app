# Deploy LiveKit to the Alghaith VPS over SSH, then sync Railway env.
# Usage (PowerShell):
#   $env:ALGHAITH_VPS_PASSWORD = 'your-root-password'
#   .\scripts\deploy-livekit-public.ps1
#
# Domain: voice.alghaithst.com (alghaithst.com family — admin site domain without /admin)

$ErrorActionPreference = "Stop"
$Root = Split-Path -Parent $PSScriptRoot
$Backend = Join-Path $Root "backend"
$Livekit = Join-Path $Root "infra\livekit"
$HostName = "155.117.43.250"
$Port = 10034
$User = "root"
$Domain = "voice.alghaithst.com"
$RemoteDir = "/opt/alghaith-livekit"

if (-not $env:ALGHAITH_VPS_PASSWORD) {
    Write-Host "Set ALGHAITH_VPS_PASSWORD then re-run. Example:" -ForegroundColor Yellow
    Write-Host '  $env:ALGHAITH_VPS_PASSWORD = ''****''' -ForegroundColor Cyan
    Write-Host "  .\scripts\deploy-livekit-public.ps1" -ForegroundColor Cyan
    exit 1
}

$plink = Get-Command plink -ErrorAction SilentlyContinue
$pscp = Get-Command pscp -ErrorAction SilentlyContinue
if (-not $plink -or -not $pscp) {
    # Fall back to sshpass-less OpenSSH with SSH_ASKPASS is unreliable on Windows.
    # Prefer PuTTY tools if present under Program Files.
    $putty = "C:\Program Files\PuTTY"
    if (Test-Path "$putty\plink.exe") {
        $plink = Get-Item "$putty\plink.exe"
        $pscp = Get-Item "$putty\pscp.exe"
    }
}

if (-not $plink) {
    throw "PuTTY plink/pscp required on Windows for password SSH. Install PuTTY or enable key auth on the VPS."
}

$pw = $env:ALGHAITH_VPS_PASSWORD
$target = "${User}@${HostName}"

Write-Host "Creating remote dir..." -ForegroundColor Green
& $plink.Source -ssh -P $Port -pw $pw -batch $target "mkdir -p $RemoteDir"

Write-Host "Uploading LiveKit files..." -ForegroundColor Green
$files = @(
    "docker-compose.prod.yml",
    "livekit.prod.yaml.example",
    "alghaith-livekit-nginx.conf",
    "bootstrap-vps.sh",
    "deploy-vps.sh"
)
foreach ($f in $files) {
    & $pscp.Source -P $Port -pw $pw -batch (Join-Path $Livekit $f) "${target}:$RemoteDir/"
}

Write-Host "Running bootstrap on VPS..." -ForegroundColor Green
& $plink.Source -ssh -P $Port -pw $pw -batch $target "chmod +x $RemoteDir/bootstrap-vps.sh && LIVEKIT_DOMAIN=$Domain bash $RemoteDir/bootstrap-vps.sh"

Write-Host "Reading credentials from VPS..." -ForegroundColor Green
$creds = & $plink.Source -ssh -P $Port -pw $pw -batch $target "cat /root/alghaith-livekit-credentials.env"
$creds | ForEach-Object {
    if ($_ -match '^(VOICE_PROVIDER|LIVEKIT_URL|LIVEKIT_API_KEY|LIVEKIT_API_SECRET)=(.*)$') {
        $name = $Matches[1]
        $val = $Matches[2]
        Push-Location $Backend
        try {
            & railway variables set "$name=$val" --skip-deploys | Out-Null
            if ($name -match 'SECRET|KEY') { Write-Host "Railway set $name (hidden)" } else { Write-Host "Railway set $name=$val" }
        } finally { Pop-Location }
    }
}

Write-Host "Triggering Railway redeploy..." -ForegroundColor Green
Push-Location $Backend
try { & railway up .. --path-as-root --detach | Out-Null } finally { Pop-Location }

Write-Host ""
Write-Host "Public LiveKit target: wss://$Domain" -ForegroundColor Green
Write-Host "Verify: curl -I https://$Domain" -ForegroundColor Cyan
Write-Host "Health: https://alghaith-app-production.up.railway.app/health" -ForegroundColor Cyan
