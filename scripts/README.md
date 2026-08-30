# scripts/

Working scripts from the integration, scrubbed of all secrets (no tokens, no passwords, no machine-identifying paths beyond `~` placeholders).

| Script | Side | Purpose |
|---|---|---|
| `oa-inference-shim.py` | Windows or WSL | Loopback bridge: OpenAI-SDK clients → OpenAgents inference proxy, with a per-thread grant token. See `docs/04` P1. |
| `oa-billing-session.sh` | WSL | Mint a thread grant (`--print-token` = token only on stdout), and/or run the shim from WSL. See P2. |
| `start-coder-billing.ps1` | Windows | Idempotent launcher: health-check → mint grant via WSL → start shim. Logs to `%TEMP%\opencode\coder-billing-launcher.log`. See P3. |
| `delegate-orchestrator-wrapper.sh` | WSL | `coder delegate` child wrapper: preserves delegate argv, injects `--agent <name>` before the prompt. See P4. |

## Quick start (Windows + WSL2 host)

1. Put `oa-billing-session.sh` on a no-space WSL path and symlink/copy `oa-inference-shim.py` + `start-coder-billing.ps1` somewhere reachable:
   ```bash
   cp oa-billing-session.sh /home/<user>/.openagents/oa-billing-session.sh
   chmod +x /home/<user>/.openagents/oa-billing-session.sh
   ```
2. Edit the no-space path inside `start-coder-billing.ps1` if yours differs.
3. Run `start-coder-billing.ps1` (double-click a `.bat` wrapping it, or run directly).
4. Point your OpenCode provider at `http://127.0.0.1:8787` (see `configs/opencode.jsonc.example`).
5. Verify: `curl http://127.0.0.1:8787/health` → `{"status":"ok","token_set":true}`.

## Security posture

- The shim binds `127.0.0.1` only; never expose it.
- Grant tokens travel via environment variables only — never files, never argv, never this repo.
- The shim logs metadata (status codes) only — never request/response bodies or tokens.
- `start-coder-billing.ps1` logs token *prefixes* (first 7 chars) for diagnosis, never full tokens.
- Remove the shim once `/chat/completions` is served natively (see `docs/05` R2).
