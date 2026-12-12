param(
  [string]$RelaySecret = $env:BAKONG_RELAY_SECRET,
  [string]$SupabaseAccessToken = $env:SUPABASE_ACCESS_TOKEN,
  [string]$ProjectRef = "dgjqjjfjhcfaxzbxvykz",
  [switch]$Background,
  [switch]$Stop
)

$ErrorActionPreference = "Stop"

$relayScript = Join-Path $PSScriptRoot "bakong_relay.mjs"
$logFile = Join-Path $PSScriptRoot "cloudflared.log"
$nodeLogFile = Join-Path $PSScriptRoot "relay.log"
$nodeErrFile = Join-Path $PSScriptRoot "relay.err.log"
$pidFile = Join-Path $PSScriptRoot ".relay.pids.json"

function Stop-RelayProcesses {
  if (Test-Path $pidFile) {
    try {
      $pids = Get-Content $pidFile -Raw | ConvertFrom-Json
      if ($pids.nodePid) { Stop-Process -Id ([int]$pids.nodePid) -Force -ErrorAction SilentlyContinue }
      if ($pids.cloudflaredPid) { Stop-Process -Id ([int]$pids.cloudflaredPid) -Force -ErrorAction SilentlyContinue }
    } catch {
      # Ignore malformed PID metadata during cleanup
    }
    Remove-Item $pidFile -Force -ErrorAction SilentlyContinue
  }

  # Also clean up any earlier Bakong relay / tunnel process still holding port 8787 or log files
  Get-CimInstance Win32_Process -ErrorAction SilentlyContinue | Where-Object {
    ($_.Name -eq 'node.exe' -and $_.CommandLine -like '*bakong_relay.mjs*') -or
    ($_.Name -eq 'cloudflared.exe' -and $_.CommandLine -like '*127.0.0.1:8787*')
  } | ForEach-Object {
    Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue
  }
}

if ($Stop) {
  Stop-RelayProcesses
  Write-Host "Stopped Bakong relay and Cloudflare tunnel."
  exit 0
}

# Stop any prior instance managed by this script before starting fresh
Stop-RelayProcesses
Start-Sleep -Milliseconds 300

$nodeCmd = Get-Command node -ErrorAction SilentlyContinue
if ($nodeCmd) {
  $nodeExe = $nodeCmd.Source
} elseif (Test-Path "C:\Program Files\nodejs\node.exe") {
  $nodeExe = "C:\Program Files\nodejs\node.exe"
} else {
  Write-Error "Node.js not found. Install Node.js first."
  exit 1
}

$cfCmd = Get-Command cloudflared -ErrorAction SilentlyContinue
if ($cfCmd) {
  $cfExe = $cfCmd.Source
} elseif (Test-Path "C:\Program Files (x86)\cloudflared\cloudflared.exe") {
  $cfExe = "C:\Program Files (x86)\cloudflared\cloudflared.exe"
} else {
  Write-Error "cloudflared not found. Install cloudflared first."
  exit 1
}

if (-not $RelaySecret) {
  $RelaySecret = [guid]::NewGuid().ToString("N")
}

$env:BAKONG_RELAY_SECRET = $RelaySecret
$env:PORT = "8787"

if (Test-Path $logFile) { Remove-Item $logFile -Force }
if (Test-Path $nodeLogFile) { Remove-Item $nodeLogFile -Force }
if (Test-Path $nodeErrFile) { Remove-Item $nodeErrFile -Force }

Write-Host "Starting local Bakong relay on http://127.0.0.1:8787 ..."
$nodeProc = Start-Process -FilePath $nodeExe -ArgumentList "`"$relayScript`"" -RedirectStandardOutput $nodeLogFile -RedirectStandardError $nodeErrFile -PassThru -WindowStyle Hidden

Write-Host "Starting Cloudflare Tunnel..."
$cfProc = Start-Process -FilePath $cfExe -ArgumentList "tunnel --url http://127.0.0.1:8787 --logfile `"$logFile`"" -PassThru -WindowStyle Hidden

@{
  nodePid = $nodeProc.Id
  cloudflaredPid = $cfProc.Id
  startedAt = (Get-Date).ToString("o")
} | ConvertTo-Json | Set-Content -Path $pidFile -Encoding UTF8

$tunnelUrl = $null
for ($i = 0; $i -lt 30; $i++) {
  Start-Sleep -Seconds 1
  if (Test-Path $logFile) {
    $content = Get-Content $logFile -Raw -ErrorAction SilentlyContinue
    if ($content -match "https://[a-z0-9-]+\.trycloudflare\.com") {
      $tunnelUrl = $Matches[0]
      break
    }
  }
}

if (-not $tunnelUrl) {
  Stop-RelayProcesses
  Write-Error "Failed to obtain Cloudflare Tunnel URL. Check $logFile"
  exit 1
}

Write-Host "Tunnel URL: $tunnelUrl"

# Briefly retry /health while DNS for trycloudflare.com propagates
$healthy = $false
for ($i = 0; $i -lt 5; $i++) {
  try {
    $health = Invoke-RestMethod -Uri "$tunnelUrl/health" -Method Get -TimeoutSec 5
    if ($health.ok) {
      $healthy = $true
      break
    }
  } catch {
    Start-Sleep -Seconds 2
  }
}

if ($healthy) {
  Write-Host "Relay health check passed."
} else {
  Write-Warning "Tunnel created, but /health did not respond yet (DNS may still be propagating)."
}

if ($SupabaseAccessToken) {
  $env:SUPABASE_ACCESS_TOKEN = $SupabaseAccessToken
  npx --yes supabase secrets set --yes --project-ref $ProjectRef BAKONG_BASE_URL="$tunnelUrl" BAKONG_RELAY_SECRET="$RelaySecret"
  if ($LASTEXITCODE -ne 0) {
    Stop-RelayProcesses
    Write-Error "Failed to update Supabase Edge Function secrets."
    exit 1
  }
  Write-Host "Updated Supabase Edge Function secrets with BAKONG_BASE_URL=$tunnelUrl"
} else {
  Write-Host "Run this command to point Supabase Edge Functions at your Cambodia relay:"
  Write-Host "npx --yes supabase secrets set --yes --project-ref $ProjectRef BAKONG_BASE_URL=`"$tunnelUrl`" BAKONG_RELAY_SECRET=`"$RelaySecret`""
}

if ($Background) {
  Write-Host "Running silently in background (Node PID: $($nodeProc.Id), Cloudflared PID: $($cfProc.Id))."
  Write-Host "To stop later: powershell -ExecutionPolicy Bypass -File `"$PSCommandPath`" -Stop"
  exit 0
}

Write-Host "Press Ctrl+C to stop relay and tunnel."
try {
  Wait-Process -Id $cfProc.Id
} finally {
  Stop-RelayProcesses
}
