# Starts InternProject so other people on the same WiFi can open it (scan the QR code).
$ErrorActionPreference = 'Continue'   # native tools (docker, npm) write progress to stderr
Set-Location $PSScriptRoot
try { Start-Transcript -Path (Join-Path $PSScriptRoot 'start-wifi.log') -Force -ErrorAction Stop | Out-Null }
catch { try { Start-Transcript -Path (Join-Path $PSScriptRoot ("start-wifi-{0:yyyyMMdd-HHmmss}.log" -f (Get-Date))) -Force -ErrorAction Stop | Out-Null } catch { } }
trap {
  Write-Host ""
  Write-Host "ERROR: $_" -ForegroundColor Red
  Write-Host "Tell Claude 'error' - the details are saved in start-wifi.log" -ForegroundColor Yellow
  Read-Host "Press Enter to close"
  exit 1
}

function Fail($msg) {
  Write-Host ""
  Write-Host $msg -ForegroundColor Red
  Read-Host "Press Enter to close"
  exit 1
}

# 1. Node.js
if (-not (Get-Command node -ErrorAction SilentlyContinue)) {
  Fail "Node.js is not installed. Install the LTS version from https://nodejs.org, then double-click start-wifi.bat again."
}

# 2. Database: MongoDB in Docker (container welpack-fieldeng-mongo, port 27018)
$dockerUri = 'mongodb://localhost:27018/welpack_fieldeng'
$useDocker = $false
if (Get-Command docker -ErrorAction SilentlyContinue) {
  Write-Host "Checking Docker..." -ForegroundColor Cyan
  docker info *> $null
  if ($LASTEXITCODE -ne 0) {
    $dd = "$env:ProgramFiles\Docker\Docker\Docker Desktop.exe"
    if (Test-Path $dd) {
      Write-Host "Starting Docker Desktop (can take 1-2 minutes)..." -ForegroundColor Cyan
      Start-Process $dd
      for ($i = 0; $i -lt 60; $i++) { Start-Sleep 3; docker info *> $null; if ($LASTEXITCODE -eq 0) { break } }
    }
  }
  docker info *> $null
  if ($LASTEXITCODE -eq 0) {
    $exists = docker ps -a --filter "name=^welpack-fieldeng-mongo$" --format "{{.Names}}"
    if ($exists) {
      Write-Host "Starting your MongoDB container (welpack-fieldeng-mongo)..." -ForegroundColor Cyan
      docker start welpack-fieldeng-mongo | Out-Null
    } else {
      Write-Host "Creating MongoDB container (welpack-fieldeng-mongo)..." -ForegroundColor Cyan
      docker run -d --name welpack-fieldeng-mongo -p 27018:27017 -v welpack_fieldeng_data:/data/db --restart unless-stopped mongo:7 | Out-Null
    }
    if ($LASTEXITCODE -eq 0) { $useDocker = $true; Start-Sleep 3 }
  } else {
    Write-Host "Docker is not running. Open Docker Desktop and run start-wifi again for your real data." -ForegroundColor Yellow
  }
} else {
  Write-Host "Docker is not installed." -ForegroundColor Yellow
}

# server\.env
$envFile = Join-Path $PSScriptRoot 'server\.env'
if (-not (Test-Path $envFile)) {
  $secret = node -e "console.log(require('crypto').randomBytes(48).toString('base64url'))"
  $lines = Get-Content (Join-Path $PSScriptRoot 'server\.env.example') | ForEach-Object {
    if     ($_ -match '^JWT_SECRET=') { "JWT_SECRET=$secret" }
    elseif ($_ -match '^DEMO_MODE=')  { 'DEMO_MODE=false' }
    else { $_ }
  }
  [IO.File]::WriteAllLines($envFile, [string[]]$lines)
}
# point the database at Docker, or at test mode if Docker is unavailable
$lines = Get-Content $envFile | ForEach-Object {
  if     ($_ -match '^MONGODB_URI=')   { if ($useDocker) { "MONGODB_URI=$dockerUri" } else { 'MONGODB_URI=' } }
  elseif ($_ -match '^USE_MEMORY_DB=') { if ($useDocker) { 'USE_MEMORY_DB=false' } else { 'USE_MEMORY_DB=true' } }
  else { $_ }
}
[IO.File]::WriteAllLines($envFile, [string[]]$lines)
if ($useDocker) { Write-Host "Database: Docker MongoDB ($dockerUri)" -ForegroundColor Green }
else { Write-Host "Database: TEST MODE (data is wiped on restart)" -ForegroundColor Yellow }

# Stop an older copy of this site (port 5000) and its tunnel, if one is still running
Get-CimInstance Win32_Process -Filter "Name='node.exe'" -ErrorAction SilentlyContinue |
  Where-Object { $_.CommandLine -match 'server[\\/]server\.js' } |
  ForEach-Object { Write-Host "Stopping old server (PID $($_.ProcessId))..." -ForegroundColor Cyan; Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue }
Get-CimInstance Win32_Process -Filter "Name='cloudflared.exe'" -ErrorAction SilentlyContinue |
  Where-Object { $_.CommandLine -match 'localhost:5000' } |
  ForEach-Object { Write-Host "Stopping old tunnel (PID $($_.ProcessId))..." -ForegroundColor Cyan; Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue }
Start-Sleep -Seconds 1

# 3. Install + build
Write-Host "`nInstalling packages (first time takes a few minutes)..." -ForegroundColor Cyan
npm run setup
if ($LASTEXITCODE -ne 0) { Fail "npm install failed. Copy the red text above and send it to Claude." }

Write-Host "`nBuilding the website..." -ForegroundColor Cyan
npm run build
if ($LASTEXITCODE -ne 0) { Fail "Build failed. Copy the red text above and send it to Claude." }

# 4. Cloudflare tunnel (public https link that works on any WiFi / mobile data)
$cf = (Get-Command cloudflared -ErrorAction SilentlyContinue).Source
if (-not $cf) {
  foreach ($c in @("${env:ProgramFiles(x86)}\cloudflared\cloudflared.exe", "$env:ProgramFiles\cloudflared\cloudflared.exe", "$env:LOCALAPPDATA\Microsoft\WinGet\Links\cloudflared.exe", "$env:USERPROFILE\.cloudflared\cloudflared.exe")) {
    if (Test-Path $c) { $cf = $c; break }
  }
}
$url = $null
if ($cf) {
  # behind the tunnel, trust 1 proxy so sign-in limits see the real visitor
  $envText = Get-Content $envFile
  if (-not ($envText -match '^TRUST_PROXY=')) { Add-Content $envFile 'TRUST_PROXY=1' }
  $cfLog = Join-Path $PSScriptRoot 'cloudflared.log'
  if (Test-Path $cfLog) { Remove-Item $cfLog -Force }
  Write-Host "`nStarting Cloudflare tunnel..." -ForegroundColor Cyan
  $tunnel = Start-Process -FilePath $cf -ArgumentList 'tunnel','--no-autoupdate','--url','http://localhost:5000' -NoNewWindow -PassThru -RedirectStandardError $cfLog -RedirectStandardOutput (Join-Path $PSScriptRoot 'cloudflared.out.log')
  for ($i = 0; $i -lt 40 -and -not $url; $i++) {
    Start-Sleep -Seconds 1
    if (Test-Path $cfLog) {
      $m = Select-String -Path $cfLog -Pattern 'https://[a-z0-9-]+\.trycloudflare\.com' | Select-Object -First 1
      if ($m) { $url = $m.Matches[0].Value }
    }
  }
  if (-not $url) { Write-Host "Tunnel did not give a link (see cloudflared.log). Using WiFi address instead." -ForegroundColor Yellow }
} else {
  Write-Host "`ncloudflared is not installed - using the WiFi address instead." -ForegroundColor Yellow
}

# 5. WiFi address (fallback, and shown for reference)
$all = Get-NetIPAddress -AddressFamily IPv4 -ErrorAction SilentlyContinue |
  Where-Object { $_.IPAddress -notlike '127.*' -and $_.IPAddress -notlike '169.254.*' }
$wifi = $all | Where-Object { $_.InterfaceAlias -match 'Wi-?Fi|Wireless|WLAN' }
if (-not $wifi) { $wifi = $all | Where-Object { $_.InterfaceAlias -notmatch 'vEthernet|VirtualBox|VMware|Loopback|Bluetooth' } }
$ip = ($wifi | Select-Object -First 1).IPAddress
$lan = if ($ip) { "http://${ip}:5000" } else { $null }
if (-not $url) { $url = $lan }
if (-not $url) { Fail "Could not find a link. Make sure the laptop is connected to the internet." }

Write-Host ""
Write-Host "==============================================================" -ForegroundColor Green
Write-Host "  LINK:  $url" -ForegroundColor Green
if ($lan -and $url -ne $lan) { Write-Host "  (same WiFi only: $lan)" -ForegroundColor DarkGreen }
Write-Host "  Scan this QR code:" -ForegroundColor Green
Write-Host "==============================================================" -ForegroundColor Green
npx --yes qrcode-terminal $url
Set-Content -Path (Join-Path $PSScriptRoot 'current-link.txt') -Value $url
Write-Host ""
Write-Host "If Windows Firewall asks about Node.js, click ALLOW." -ForegroundColor Yellow
Write-Host "KEEP THIS WINDOW OPEN. Closing it stops the website and the link." -ForegroundColor Yellow
Write-Host ""

# 6. Start the server (API + website on port 5000)
npm start
if ($tunnel -and -not $tunnel.HasExited) { Stop-Process -Id $tunnel.Id -Force }
Read-Host "The server stopped. Press Enter to close"
