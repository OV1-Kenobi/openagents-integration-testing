# 04 — Workarounds and reusable patterns

All scripts referenced here are in `scripts/`, scrubbed of secrets. Each pattern includes why it exists (which failure it works around — see `docs/03`).

## P1. Loopback inference shim (`oa-inference-shim.py`)

**Works around:** F2 (no `/chat/completions` path), F3 (Accept-header 406).

Design points:
- Binds `127.0.0.1` only. Never expose it.
- Forwards `POST /chat/completions` → the bare proxy path with `Authorization: Bearer <grant>` and `Content-Type: application/json` — **and nothing else**. Do not send `Accept: text/event-stream` (406).
- Injects `stream: true` if the client omitted it (the proxy always streams).
- Streams the upstream SSE bytes straight through (chunked, flushed) — no buffering, no re-framing. Pass-through is what makes arbitrary OpenAI-SDK clients work.
- Token arrives via env `OPENAGENTS_INFERENCE_TOKEN` only — never a file, never argv (argv leaks via process listings).
- Logs metadata only (status codes), never bodies or tokens.
- `GET /health` → `{"status":"ok","token_set":true}` for liveness checks and idempotent launchers.

## P2. Grant-mint launcher, WSL side (`oa-billing-session.sh --print-token`)

**Works around:** the per-thread grant model (F1) needing automation; F5 (wsl.exe mangling) shaping the interface.

- Mints a thread: `coder api -X POST /api/v1/threads -f objective="…"` → parses `grant.token` from the JSON.
- `--print-token` mode: **stdout carries only the token**; every diagnostic is silenced (`exec 3>&1; exec 1>/dev/null 2>&1`; token emitted on fd 3). This gives callers a bulletproof stdout contract: capture stdout, trim, validate the `sig_` prefix.
- Symlinked to `/home/<user>/.openagents/oa-billing-session.sh` — a no-space path, because F5.
- Also supports foreground/daemon shim start and `--stop` (PID file) for WSL-side operation.

## P3. Windows launcher (`start-coder-billing.ps1`)

**Works around:** F1/F2 (whole shim dance), F5/F6 (the live outage), plus day-2 operability.

- **Idempotent:** `GET http://127.0.0.1:8787/health` first; if a healthy shim with a token set is already running, exit 0. Prevents the "port already in use" trap when the shortcut is double-clicked twice.
- Calls the WSL script (P2) — never inline bash (F5).
- `$ErrorActionPreference = "Continue"` (F6).
- Validates the token starts with `sig_` before using it.
- Logs to `%TEMP%\opencode\coder-billing-launcher.log` so a silent failure is never silent again.
- Start-Menu `.bat` wrapper for one-double-click operation.

## P4. Delegate child wrapper (`delegate-orchestrator-wrapper.sh`)

**Works around:** F10 (`--child-command` is a bare executable; no way to pass extra flags).

```bash
# delegate invokes: <wrapper> run --format json --model <lane> --dir <worktree> <prompt>
N=$#
PROMPT="${@: -1}"          # prompt is the last argument
PREFIX="${@:1:$((N-1))}"   # everything before it
exec opencode $PREFIX --agent orchestrator "$PROMPT"
```

- Logs the received argv to a file (invaluable for discovering the contract in the first place).
- Keep wrappers on no-space paths.

## P5. Orchestrator mode flip

**Works around:** F11.

One-line frontmatter change on the driving agent: `mode: subagent` → `mode: primary`. All specialists stay `subagent` (they're invoked via the task tool). Back up the original file first (`orchestrator.md.bak-…`).

## P6. Shared session DB via serve/attach

**Avoids:** 9P/SQLite corruption risk from copying the DB across the Windows/WSL boundary.

- Windows: `opencode serve --hostname 0.0.0.0 --port 4100` (must NOT bind 127.0.0.1, or WSL can't reach it).
- WSL: `opencode attach http://<gateway-ip>:4100 -u opencode -p <password>`.
- Agent/command/policy/skill/tools dirs are symlinked from the WSL config to the Windows config — one source of truth for the harness.
- Put the serve launcher in the Startup folder so the DB owner survives reboots.
- Note: gateway IPs can drift across reboots; resolve dynamically for anything unattended (`ip route show default | awk '{print $3}'`).

## P7. Local-model lane from WSL

**Works around:** Ollama's default loopback binding.

- Set `OLLAMA_HOST=0.0.0.0:11434` on Windows; restart Ollama.
- WSL reaches it at the gateway IP; the child-config provider uses `http://<gateway-ip>:11434/v1` (see `configs/coder-ollama-wsl-child-config.json`).

## P8. Forum posting without the `forum post` subcommand

**Works around:** F4 (v0.1.1 forum subcommand is read-only).

```
coder api -X POST "forum/topics?forum=<board-slug>" -f title="…" -f body_text="…"
```

Field names matter: `title` + `body_text`; board goes in the query string. GETs: `/api/v1/forum`, `/api/v1/forum/topics?forum=<slug>`, `/api/v1/forum/topics/<id>`. Discovering this took systematic field-name probing (attempts with `body`, `content`, `board`, `forum_id`, `slug` all 400'd) — documenting it here so nobody else has to.

## P9. Diagnosing "the model stopped working"

The failure mode of P1–P3 looks like a model problem but is a transport problem. Triage order that found our live outage in minutes:

1. `GET http://127.0.0.1:8787/health` → connection refused? The shim is down. Not a model problem.
2. Launcher log (`%TEMP%\opencode\coder-billing-launcher.log`) → did it mint? did it start python?
3. WSL-side manual mint (`… --print-token`) → does the token path work at all?
4. Only then look at the model/provider config.

The model appearing in the picker proves only that the provider config loaded — not that anything is listening behind it.
