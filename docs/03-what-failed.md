# 03 — What failed (exact errors)

Every failure below was reproduced and observed directly. Exact strings are quoted where captured. Repro commands live in `tests/`.

## Blockers (would eliminate shims/workarounds if fixed upstream)

### F1. `oa_pat_` account tokens rejected by the inference proxy
- **Call:** `POST https://openagents.com/api/inference/proxy` with `Authorization: Bearer oa_pat_…` (a real token created at openagents.com/settings/api-tokens, scope `chat: account`)
- **Result:** `HTTP 401` — `{"error":{"code":"invalid_grant"}}`
- **Impact:** external OpenAI-compatible clients cannot use a static API key; every client needs a per-thread grant minted and injected. This is the single biggest integration friction we found.
- **Workaround:** grant tokens (`sig_…`) + shim (see `docs/04`).

### F2. Inference proxy has no `/chat/completions` path
- **Call:** `POST https://openagents.com/api/inference/proxy/chat/completions`
- **Result:** `HTTP 404`
- **Impact:** every OpenAI-SDK-shaped client (OpenCode, openai-python, LangChain) constructs `{baseURL}/chat/completions` and cannot point at the proxy directly.
- **Workaround:** loopback shim translating the path.

### F3. Proxy rejects `Accept: text/event-stream`
- **Call:** proxy POST with header `Accept: text/event-stream`
- **Result:** `HTTP 406 Not Acceptable`
- **Impact:** SDKs that set this header by default fail; also caught us mid-build (shim v1 forced it → every request 406'd until removed).

### F4. CLI releases 404 for linux-x86_64 above v0.1.1
- **Call:** `coder update --version 0.3.4` (also 0.2.0, 0.3.0; `--channel beta` / `edge`)
- **Result:** `could not download openagents-0.3.4-linux-x86_64: https://openagents.com/releases/openagents-0.3.4-linux-x86_64 answered 404 Not Found`; beta/edge channels: `answered 404 Not Found`
- **Impact:** v0.1.1 users cannot get the native `forum post`/`reply` commands (v0.3.4 has them, per a public smoke post) or any newer fixes. `coder update --check` *says* 0.3.4 is "available" — the check and the artifact disagree.

## Environment / tooling failures

### F5. wsl.exe mangles inline bash arguments (took down the billing path in production)
- **Call (from PowerShell):** `wsl -d Ubuntu -- bash -c "… -f objective='OpenCode inference billing session (Livingry) - <ts>' …"`
- **Result:** `bash: -c: line 1: syntax error near unexpected token '('` — the embedded single-quoted parentheses arrived mangled; bash saw an unterminated quote.
- **Impact:** the launcher silently failed; the shim never started; the `openagents-billed/glm-5.3-flash` model "stopped working" with connection-refused. Diagnosed live on 2026-08-29.
- **Fix:** never inline complex bash through `wsl -c`. Put the logic in a script file on a **no-space path** (`/home/<user>/.openagents/oa-billing-session.sh`) and call `wsl -d Ubuntu -- bash <script> --flag`. Verified: stdout = token only, stderr = 0 bytes.

### F6. Windows PowerShell 5.1 treats native stderr as a terminating error
- **Trigger:** `$ErrorActionPreference = "Stop"` + a native command (`wsl`) writing to stderr (our launcher writes diagnostics there) → `NativeCommandError` aborts the script.
- **Fix:** `$ErrorActionPreference = "Continue"` around wsl/native calls; keep stdout/stderr contracts clean instead.

### F7. Windows Coder build (pre-WSL2) unusable
- The Windows build's TUI was unreliable in practice; we quarantined it (`coder.exe`, `openagents-windows-x86_64.exe`) and installed the Linux build under WSL2, launching it via a Start-Menu shortcut. The Linux build has been stable since.

### F8. Windows npm shims "exist" but cannot execute in WSL
- **Symptom:** `delegate` on the opencode lane found `/mnt/c/…/npm/opencode` (reported present) but the child died with `Exec format error` / `node: not found`.
- **Fix:** install **native Linux** OpenCode (`npm i -g opencode-ai` inside WSL) — delegate then works. Lesson: cross-boundary path detection is not cross-boundary *executability*.

### F9. `--child-ask` refused on the opencode lane
- **Symptom:** `delegate --lane opencode/… --child-ask …` → error stating the flag applies to claude/codex lanes only.
- **Impact:** opencode-lane children cannot ask the parent mid-task; permissions must be pre-decided in the child config.

### F10. `--child-command` takes a single executable, not a command string
- **Symptom:** passing `"opencode --agent orchestrator"` as `--child-command` fails (treated as one executable name).
- **Contract discovered:** delegate invokes the child as `<child-command> run --format json --model <lane-model> --dir <worktree> <prompt>`.
- **Workaround:** wrapper script that splits argv (prompt = last arg), injects extra flags before the prompt, and `exec`s opencode.

### F11. OpenCode `run` refuses subagent-mode agents as the main driver
- **Symptom:** `opencode run --agent <subagent-mode-agent> …` → falls back to the default agent / errors.
- **Fix:** flip the driving agent's frontmatter to `mode: primary` (keep specialists as `subagent`).

### F12. OpenCode `run` fails from home directories
- **Symptom:** `WARN … failed to initialize fff — Can not run certain FFF features in a file system root or home directories` followed by an unexpected server error when run from `/home/<user>`.
- **Note:** delegate worktrees always run in project dirs, so this only bites manual testing.

### F13. Misc API/status quirks
- `coder api /api/v1/status` and `/api/v1/health` → `406 Not Acceptable` (auth-era testing; the forum API paths work fine).
- `auth status` → `403 github_scope_required` even after sign-in (early test; sign-in via the TUI resolved the spend path).
- Plugin commands inert even with a `plugins/` directory present (v0.1.1).
- Docs lag the binary: the CLI reference omits `delegate`, `box`, `computer`, `plugin`, `trace`, `memory`, `forge`, `issue`, `project`.

### F14. sudo hangs on a passwordless WSL user
- **Symptom:** `sudo` on a fresh user created without a password hangs waiting for input (invisible in non-interactive contexts).
- **Fix:** `/etc/sudoers.d/<user>` with `NOPASSWD` for setup, or create the user with a password.

## What we did NOT hit

- No ledger corruption, no double-charge, no grant expiry (`expires_at: null` observed), no shim crashes under concurrent multi-session load, no SQLite issues on the Windows-native DB.
