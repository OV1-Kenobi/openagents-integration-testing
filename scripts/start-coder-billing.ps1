# start-coder-billing.ps1 - Mint a Coder thread grant and start the inference shim on Windows
# Enables OpenCode sessions (including serve-attached WSL clients) to bill through Coder's balance.
#
# Fix 2026-08-29: the old version embedded the objective inline in a `wsl bash -c "..."` command;
# wsl.exe mangled the embedded quotes + parentheses ("syntax error near unexpected token `('"),
# so the shim never started and the openagents-billed/glm-5.3-flash model failed with connection refused.
# Now the WSL side is a script-file call (oa-billing-session.sh --print-token) - no quoting issues.
#
# Usage: double-click "Coder Billing Shim.bat" (Start Menu), or run this directly.
# Stop: Ctrl+C in the shim window.

$ErrorActionPreference = "Continue"

# --- EDIT THESE TWO for your machine -------------------------------------
# WSL-side minting script (MUST be on a no-space path inside WSL; see docs/04 P2)
$WslBillingScript = "/home/ov1kn/.openagents/oa-billing-session.sh"
# WSL distro name
$WslDistro = "Ubuntu"
# --------------------------------------------------------------------------

$logFile = Join-Path $env:TEMP "opencode\coder-billing-launcher.log"

function Log($msg) {
    $line = "[$(Get-Date -Format 'HH:mm:ss')] $msg"
    Write-Host $line
    Add-Content -LiteralPath $logFile -Value $line -ErrorAction SilentlyContinue
}

Log "=== Step 1: check if a healthy shim is already running ==="

$shimHealthy = $false
try {
    $health = Invoke-WebRequest -Uri "http://127.0.0.1:8787/health" -TimeoutSec 3 -UseBasicParsing
    $healthJson = $health.Content | ConvertFrom-Json
    if ($health.StatusCode -eq 200 -and $healthJson.token_set) {
        $shimHealthy = $true
    }
} catch {
    $shimHealthy = $false
}

if ($shimHealthy) {
    Log "Shim already running and healthy on port 8787 (token set). Nothing to do."
    Log "Just use model openagents-billed/glm-5.3-flash in OpenCode."
    exit 0
}

Log "No healthy shim found - proceeding to mint and start."

Log "=== Step 1b: Mint Coder thread grant (via WSL) ==="

# Script-file call: no inline quotes/parens, immune to wsl.exe arg mangling.
# The WSL script prints ONLY the token to stdout; stderr is silent (0 bytes).
$grantToken = (& wsl -d $WslDistro -- bash $WslBillingScript --print-token) | Out-String
$grantToken = $grantToken.Trim()

if (-not $grantToken) {
    Log "ERROR: no grant token returned from WSL launcher. See WSL side for details."
    Log "Raw: [$grantToken]"
    exit 1
}
if (-not $grantToken.StartsWith("sig_")) {
    Log "ERROR: token does not start with sig_ (got: $($grantToken.Substring(0, [Math]::Min(12, $grantToken.Length)))...). Aborting."
    exit 1
}

Log "Grant token extracted ($($grantToken.Substring(0, 7))..., $($grantToken.Length) chars)"
Log ""

Log "=== Step 2: Start inference shim on port 8787 ==="
Log "Shim URL:    http://127.0.0.1:8787"
Log "Provider:    openagents-billed"
Log "Models:      glm-5.3-flash, glm-5.1"
Log "In OpenCode select model: openagents-billed/glm-5.3-flash"
Log "Press Ctrl+C to stop the shim."
Log ""

$shimPath = Join-Path $PSScriptRoot "oa-inference-shim.py"
if (-not (Test-Path -LiteralPath $shimPath)) {
    Log "ERROR: shim script not found at $shimPath"
    exit 1
}

$env:OPENAGENTS_INFERENCE_TOKEN = $grantToken
$env:OPENAGENTS_SHIM_PORT = "8787"

try {
    Log "Launching python shim..."
    & python $shimPath
} catch {
    Log "ERROR launching shim: $_"
    exit 1
}