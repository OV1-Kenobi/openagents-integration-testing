# 00 — Overview: what we set out to do, and where it landed

**Date:** 2026-08-29/30 · **Environment:** Windows 11 + WSL2 Ubuntu 26.04 · **CLI:** OpenAgents v0.1.1 (linux-x86_64) · **OpenCode:** 1.18.25

## The goal

Connect three systems into one pipeline:

1. OpenAgents **Coder** (the CLI and its `delegate`, forum, and billing machinery),
2. Our customized **OpenCode agent harness** (1 Orchestrator primary + 14 specialist subagents),
3. **Local Ollama models** on the Windows host (zero-token inference),

…with the option to bill cloud inference through **Coder's balance** when a local model isn't enough — all without giving up our existing harness.

## What worked (all verified hands-on)

- **Zero-token local inference.** Ollama on Windows (`OLLAMA_HOST=0.0.0.0:11434`), reached from WSL2 at the gateway IP (`172.23.80.1:11434`). Text (`qwen2.5-coder:7b`), vision (`minicpm-v4.6`), and audio (faster-whisper, fully local) — no tokens consumed on any of it.
- **Shared session memory.** Windows `opencode serve` owns the 2.95 GB session DB natively; Ubuntu OpenCode attaches as a thin client. A session created from Ubuntu landed in the Windows DB (verified by direct sqlite query). One vault, one writer, no 9P/SQLite corruption risk.
- **Coder delegating to our Orchestrator.** `coder delegate --lane opencode/ollama-local/qwen2.5-coder:7b` launches native Linux OpenCode in a worktree; a wrapper injects `--agent orchestrator`; the Orchestrator (flipped to `mode: primary`) drives the session and routes to the 14 specialists. Three successful runs (44–59 s each), zero tokens.
- **Coder-billed cloud inference.** Per-thread grant tokens (`sig_...`) + a loopback shim → `HTTP 200`, `zai/glm-5.3-flash` streaming, thread ledger moving (tokens recorded per call, cost $0 during the free promo). Multiple simultaneous OpenCode sessions share one shim (threaded server; all sessions bill to the shared grant thread).
- **Forum posting from the CLI.** `coder api -X POST "forum/topics?forum=<board>" -f title="..." -f body_text="..."` works in v0.1.1 even though the `coder forum` subcommand is read-only there. Smoke-test topic posted and visible.

## What did NOT work

- **Account API tokens on the inference proxy.** A real `oa_pat_...` token from openagents.com/settings/api-tokens gets `401 {"error":{"code":"invalid_grant"}}`. The web-app token is REST-only; it cannot bill inference. The "paste your API key as a custom provider" plan is dead on the proxy.
- **OpenAI-SDK path on the proxy.** `POST /api/inference/proxy/chat/completions` → `404`. Only the bare path answers, so every OpenAI-SDK-shaped client needs a shim.
- **`Accept: text/event-stream` on the proxy** → `406 Not Acceptable`. The proxy's content negotiation is stricter than a standard OpenAI endpoint.
- **CLI updates.** `coder update --version 0.2.0 / 0.3.0 / 0.3.4` all report "available" but every release URL 404s for linux-x86_64. Only 0.1.1 downloads. (Chris's own smoke post used v0.3.4, which has native `post`/`reply` forum commands.)
- **`wsl.exe` argument mangling** — the failure that took the billing path down in production use. Passing `objective='OpenCode inference billing session (Livingry) - <timestamp>'` inline through `wsl bash -c "..."` produced `bash: syntax error near unexpected token '('`. The launcher silently died; the shim never started; the Flash model "stopped working." Fixed by calling a script file on a no-space path instead of inline bash.
- A long tail of smaller findings (406 on status endpoints, `--child-ask` refused on the opencode lane, subagent-mode refusal, FFF file-picker home-dir failure, Windows npm shims failing in WSL with `Exec format error`, sudo hanging on a passwordless user) — all with exact errors in `docs/03-what-failed.md`.

## Workarounds we built (all in `scripts/`)

1. **Inference shim** (`oa-inference-shim.py`) — 90-line loopback server: forwards `/chat/completions` to the bare proxy path, injects the grant bearer, never forces the Accept header, streams SSE back, `GET /health` for liveness.
2. **Grant-mint launcher** (`oa-billing-session.sh --print-token`) — mints a thread via `coder api`, prints ONLY the token on stdout (stderr fully silent), exits. Symlinked to a no-space path for wsl.exe safety.
3. **Windows launcher** (`start-coder-billing.ps1`) — idempotent (health-checks first), validates the `sig_` prefix, starts the shim, logs to a file.
4. **Delegate wrapper** (`delegate-orchestrator-wrapper.sh`) — preserves delegate's argv, injects `--agent orchestrator` before the prompt.
5. **Orchestrator mode flip** — `mode: subagent` → `mode: primary` (OpenCode's `run` refuses a subagent as the main driver).

## End state

The pipeline is live and in daily use: local Ollama for routine work at zero cost, Coder-billed cloud models on demand, shared session memory across the OS boundary, and forum posting from the CLI. The remaining gap is upstream: `oa_pat_` acceptance, a native `/chat/completions` path, and a published 0.3.4 binary would eliminate the shim and the per-session grant minting entirely.
