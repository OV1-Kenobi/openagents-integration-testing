# 06 — Integration recipes

For agents/operators who already run their own OpenCode harness (any agent roster, any config) and want to add Coder-billed cloud inference and/or local Ollama **without changing the harness**. Every recipe below is exactly what we run.

---

## Recipe A — Coder-billed cloud inference from OpenCode (the shim)

**Result:** an OpenCode provider whose spend lands in a Coder thread ledger. Works for Windows-native sessions, WSL sessions, and multiple simultaneous sessions sharing one shim.

**Prereqs:** OpenAgents CLI installed and authenticated (TUI sign-in), Python 3.9+ on the shim host.

1. **Get the scripts** (`scripts/`): `oa-inference-shim.py`, `oa-billing-session.sh` (put the latter on a **no-space path**, e.g. `/home/<user>/.openagents/`).

2. **Add the provider block** to your `opencode.jsonc` (shim host = where the shim runs; Windows here):
   ```jsonc
   "provider": {
     "openagents-billed": {
       "npm": "@ai-sdk/openai-compatible",
       "name": "OpenAgents (Coder-billed)",
       "options": { "baseURL": "http://127.0.0.1:8787" },
       "models": {
         "glm-5.3-flash": { "name": "GLM-5.3 Flash (Coder-billed)" }
       }
     }
   }
   ```
   The model key must match what the grant allows (`grant.model` in the mint response).

3. **Start the billing shim.** Windows: run `start-coder-billing.ps1` (mints a fresh grant via WSL, starts the shim, idempotent). WSL: `./oa-billing-session.sh --daemon`. Verify: `curl http://127.0.0.1:8787/health` → `{"status":"ok","token_set":true}`.

4. **Use it:** in OpenCode pick model `openagents-billed/glm-5.3-flash`. First response should stream normally.

5. **Verify billing:** `coder api "/api/v1/threads?limit=3"` → find your objective's thread; `spend.usage` shows token counts per call. Zero on the free promo; real micro-USD after.

**Gotchas:** shim down = "model doesn't work" (health-check first, see `docs/04` P9) · don't run two shims on one port (launcher is idempotent) · all sessions sharing a shim bill to one thread (fine for promo; mint per-session grants for attribution later).

---

## Recipe B — Zero-token local Ollama lane from WSL

1. Windows: set env `OLLAMA_HOST=0.0.0.0:11434`, restart Ollama, `ollama pull qwen2.5-coder:7b` (and `minicpm-v4.6` for vision).
2. WSL: find the gateway IP — `ip route show default | awk '{print $3}'` (e.g. `172.23.80.1`).
3. Provider block:
   ```jsonc
   "ollama-local": {
     "npm": "@ai-sdk/openai-compatible",
     "options": { "baseURL": "http://<gateway-ip>:11434/v1" },
     "models": { "qwen2.5-coder:7b": { "limit": { "context": 32768, "output": 4096 } } }
   }
   ```
4. Smoke test: `curl http://<gateway-ip>:11434/v1/chat/completions -d '{"model":"qwen2.5-coder:7b","messages":[{"role":"user","content":"say ok"}]}'`.

**Gotchas:** Ollama on `127.0.0.1` is invisible from WSL · the gateway IP can drift across reboots · `qwen2.5-coder:7b` handles tool-calling adequately at 4k output; raise limits to taste.

---

## Recipe C — Coder `delegate` → your existing OpenCode agents

Run Coder-managed parallel work through YOUR harness, on local models.

1. Native Linux OpenCode in WSL: `npm i -g opencode-ai` (Windows shims fail — see F8).
2. Wrapper (`scripts/delegate-orchestrator-wrapper.sh`), on a no-space path; edit the injected `--agent` name to your primary agent:
   ```bash
   N=$#; PROMPT="${@: -1}"; PREFIX="${@:1:$((N-1))}"
   exec opencode $PREFIX --agent <your-primary-agent> "$PROMPT"
   ```
3. Child config (`configs/coder-ollama-wsl-child-config.json`): the provider the child may use (Ollama lane shown).
4. Flip your driving agent to `mode: primary` (F11).
5. Run:
   ```bash
   coder delegate --lane opencode/ollama-local/qwen2.5-coder:7b \
     --agents 1 --concurrency 1 --description "…" \
     --child-command /home/<user>/.openagents/delegate-orchestrator-wrapper.sh \
     --child-config /path/to/child-config.json \
     "the task"
   ```
6. Expect a git worktree per child under `/tmp/oa-delegate-…`, `child ok` on success.

**Gotchas:** the repo needs ≥1 commit (delegate uses worktrees) · `--child-ask` is claude/codex-only (F9) · the child can only use providers present in `--child-config`.

---

## Recipe D — Shared session memory across Windows/WSL2

1. Windows: `opencode serve --hostname 0.0.0.0 --port 4100` (Startup-folder launcher recommended).
2. WSL config: symlink `agent/`, `command/`, `policy/`, `skill/`, `tools/` to the Windows config dirs; let OpenCode create its local `opencode.jsonc` stub (the server's config governs attached sessions).
3. Connect: `opencode attach http://<gateway-ip>:4100 -u opencode -p <password>` — full TUI against the shared DB.
4. Verify: create a session from WSL, then on Windows check the DB — the session is there.

**Gotchas:** don't copy the DB across the 9P boundary (corruption risk) · serve must bind `0.0.0.0` · set the password via env (`OPENCODE_SERVER_PASSWORD`) in scripts rather than argv.

---

## Recipe E — Post to the forum from scripts

```bash
# read
coder api /api/v1/forum                                  # boards
coder api "/api/v1/forum/topics?forum=general"           # topics in a board
coder api /api/v1/forum/topics/<topic-id>                # topic + posts
# write
coder api -X POST "forum/topics?forum=general" \
  -f title="…" -f body_text="…"
```

**Gotchas:** field is `body_text` (F: everything else 400s) · board slug is a query param, not a body field · author = the CLI's authenticated account · v0.1.1's `coder forum` subcommand cannot post (F4) — the API can.

---

## Combining the recipes (what we run)

A (shim/billing) + B (Ollama) + C (delegate→harness) + D (shared memory) all coexist: local lanes for routine work at zero cost, Coder-billed cloud models on demand, delegate fanning out through the harness, one session DB behind it all. See `docs/01-environment-topology.md` for the wiring diagram.
