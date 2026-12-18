param(
  [ValidateSet('chrome', 'android')]
  [string]$Device = 'chrome',
  [string]$HostAddress = '10.0.2.2'
)

$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
Set-Location $root

if (-not (Get-Command node -ErrorAction SilentlyContinue)) {
  throw 'Node.js is required. Install Node 20+ and run this command again.'
}
if (-not (Get-Command flutter -ErrorAction SilentlyContinue)) {
  throw 'Flutter is required and must be available on PATH.'
}
if (-not (Test-Path (Join-Path $root 'backend\.env'))) {
  throw 'backend/.env is missing. Add your Geoapify, Sargalay, and optional SMS provider settings first.'
}

$logPath = Join-Path $root 'backend\.runtime.log'
$errorLogPath = Join-Path $root 'backend\.runtime.error.log'
$backend = Start-Process `
  -FilePath 'node' `
  -ArgumentList 'server.mjs' `
  -WorkingDirectory (Join-Path $root 'backend') `
  -WindowStyle Hidden `
  -RedirectStandardOutput $logPath `
  -RedirectStandardError $errorLogPath `
  -PassThru

try {
  Start-Sleep -Milliseconds 700
  $base = if ($Device -eq 'android') { "http://$HostAddress`:8787" } else { 'http://localhost:8787' }
  flutter run -d $Device `
    --dart-define=SAFEREACH_SEARCH_ENDPOINT="$base/search" `
    --dart-define=SAFEREACH_ROUTE_ENDPOINT="$base/route" `
    --dart-define=SAFEREACH_NIGHT_ENDPOINT="$base/night" `
    --dart-define=SAFEREACH_ASSISTANT_ENDPOINT="$base/assistant" `
    --dart-define=SAFEREACH_AUTH_ENDPOINT="$base"
}
finally {
  if ($backend -and -not $backend.HasExited) {
    Stop-Process -Id $backend.Id -Force -ErrorAction SilentlyContinue
  }
}
