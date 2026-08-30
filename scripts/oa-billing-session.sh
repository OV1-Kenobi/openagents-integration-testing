#!/bin/bash
# oa-billing-session.sh — mint a thread grant and start the inference shim (2026-08-29, Livingry)
#
# Production billing tool: creates a fresh OpenAgents thread, extracts the
# per-thread grant token (sig_...), and can start the loopback shim that
# OpenCode (or any OpenAI-compatible client) uses as a custom provider.
#
# Usage:
#   ./oa-billing-session.sh --print-token     # mint a grant; print ONLY the token to stdout; exit
#   ./oa-billing-session.sh                   # mint + start shim in foreground
#   ./oa-billing-session.sh --daemon          # mint + start shim in background (PID file)
#   ./oa-billing-session.sh --objective "..." # custom thread objective
#   ./oa-billing-session.sh --stop            # kill a --daemon shim
#
# OpenCode provider config after starting:
#   provider "openagents-billed": baseURL http://127.0.0.1:8787
#   model: whatever the grant allows (e.g. glm-5.3-flash)
#
# Security: grant token is passed via env to the shim only. Never written to disk.
# NOTE: keep this script on a NO-SPACE path (e.g. /home/<user>/.openagents/) —
# wsl.exe mangles inline arguments; script-file calls are the reliable pattern.

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SHIM="$SCRIPT_DIR/oa-inference-shim.py"
CODER="${HOME}/.openagents/bin/coder"
PORT="${OPENAGENTS_SHIM_PORT:-8787}"
DAEMON=false
STOP=false
PRINT_TOKEN=false
OBJECTIVE="OpenCode inference billing session (Livingry)"

while [[ $# -gt 0 ]]; do
  case "$1" in
    --daemon)  DAEMON=true; shift ;;
    --stop)    STOP=true; shift ;;
    --print-token) PRINT_TOKEN=true; shift ;;
    --objective) OBJECTIVE="$2"; shift 2 ;;
    *) echo "Unknown arg: $1"; exit 1 ;;
  esac
done

if $STOP; then
  PID_FILE="/tmp/oa-shim-${PORT}.pid"
  if [ -f "$PID_FILE" ]; then
    kill "$(cat $PID_FILE)" 2>/dev/null || true
    rm -f "$PID_FILE"
    echo "Shim stopped (port $PORT)."
  else
    echo "No shim PID file found at $PID_FILE."
  fi
  exit 0
fi

# --print-token: silence ALL script output; emit ONLY the token on the real stdout.
# (fd 3 = saved stdout; everything else goes to /dev/null — callers get a clean capture.)
if $PRINT_TOKEN; then
  exec 3>&1
  exec 1>/dev/null 2>&1
fi

echo "=== Step 1: mint thread grant ==="
GRANT_JSON=$("$CODER" api -X POST /api/v1/threads -f objective="$OBJECTIVE" --json 2>&1) || {
  echo "ERROR: failed to create thread. Full response:"
  echo "$GRANT_JSON"
  exit 1
}

# Extract grant token from the JSON response (grant.token, with fallbacks)
GRANT_TOKEN=$(echo "$GRANT_JSON" | python3 -c "
import sys, json
try:
    d = json.load(sys.stdin)
    t = None
    if isinstance(d, dict):
        g = d.get('grant', d)
        if isinstance(g, dict):
            t = g.get('token') or g.get('grant_token')
        if not t:
            t = d.get('token') or d.get('grant_token')
    if t:
        print(t)
    else:
        sys.stderr.write('Could not find grant token in response: ' + json.dumps(d)[:500] + '\n')
        sys.exit(1)
except Exception as e:
    sys.stderr.write(f'JSON parse error: {e}\n')
    sys.exit(1)
" 2>&1) || {
  echo "ERROR: could not extract grant token."
  echo "Raw response (first 500 chars): $(echo "$GRANT_JSON" | cut -c1-500)"
  exit 1
}

echo "Grant token extracted (sig_... prefix: ${GRANT_TOKEN:0:7}...)"

if $PRINT_TOKEN; then
  echo "$GRANT_TOKEN" >&3
  exit 0
fi
echo

echo "=== Step 2: start inference shim on port $PORT ==="
if $DAEMON; then
  OPENAGENTS_INFERENCE_TOKEN="$GRANT_TOKEN" OPENAGENTS_SHIM_PORT="$PORT" \
    python3 "$SHIM" > "/tmp/oa-shim-${PORT}.log" 2>&1 &
  SHIM_PID=$!
  echo "$SHIM_PID" > "/tmp/oa-shim-${PORT}.pid"
  sleep 2
  echo "Shim started as PID $SHIM_PID (log: /tmp/oa-shim-${PORT}.log)"
else
  echo "Running in foreground. Press Ctrl+C to stop."
  OPENAGENTS_INFERENCE_TOKEN="$GRANT_TOKEN" OPENAGENTS_SHIM_PORT="$PORT" \
    exec python3 "$SHIM"
fi

echo
echo "=== Step 3: OpenCode custom provider config ==="
echo "  \"openagents-billed\": {"
echo "    \"npm\": \"@ai-sdk/openai-compatible\","
echo "    \"options\": { \"baseURL\": \"http://127.0.0.1:$PORT\" },"
echo "    \"models\": { \"glm-5.3-flash\": {} }"
echo "  }"
echo
echo "Then use --model openagents-billed/glm-5.3-flash in OpenCode."
echo "Spend is billed to the Coder thread grant (check with: coder api /api/v1/threads/<id>)"