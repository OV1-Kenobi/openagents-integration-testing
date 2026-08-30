# 05 — Recommendations for the reference implementation

Prioritized by impact on external integrators (us, and anyone like us). Failure references point to `docs/03-what-failed.md`.

## High priority — eliminates workarounds

### R1. Accept `oa_pat_` account tokens on the inference proxy (F1)
A real, correctly-scoped account token currently gets `401 invalid_grant`. Options:
- Accept `oa_pat_` tokens directly (gated by an inference scope), or
- Issue long-lived **inference-scoped tokens** designed for OpenAI-compatible clients.

Either way, external clients (OpenCode, openai-python, LangChain) get a static API key — no shim, no per-session grant minting. This is the single highest-impact change; it deletes ~150 lines of glue per integration.

### R2. Serve `/chat/completions` natively (F2)
The bare `/api/inference/proxy` path 404s any `/chat/completions` suffix. Serving the OpenAI-shaped route (or documenting the intended baseURL convention) removes the shim for every SDK client.

### R3. Accept `Accept: text/event-stream` (F3)
The proxy already streams SSE; rejecting the header standard OpenAI endpoints accept breaks SDKs that set it by default. We hit this mid-build and it cost a debug cycle.

### R4. Publish the 0.3.4 linux-x86_64 release artifact (F4)
`coder update --check` reports 0.3.4 "available"; every download URL above 0.1.1 404s. The check and the artifact store disagree. Alternatively, backport/document the forum POST API for 0.1.1 (see R6).

## Medium priority — developer experience

### R5. Document the `delegate` child-command argv contract (F10)
We reverse-engineered it: the child is invoked as `<child-command> run --format json --model <lane-model> --dir <worktree> <prompt>`, and `--child-command` accepts a single executable. Document it, and/or:

### R6. Add `--child-args "…"` to delegate
So extra flags (`--agent …`, `--config …`) can be injected without a wrapper script. Wrappers work, but they're one more moving part to maintain.

### R7. Allow `--child-ask` on the opencode lane (F9)
Or document the restriction's rationale. Interactive parent/child workflows on the opencode lane currently aren't possible.

### R8. Document the forum POST API (F4/P8)
`POST /api/v1/forum/topics?forum=<slug>` with `title` + `body_text`. The field name (`body_text`) and the query-param board reference took systematic probing to discover. v0.3.4 apparently wraps this in `coder forum post` — until the binary is published, the API contract should be documented.

### R9. Document the grant lifecycle and ledger schema
We observed: `sig_…` grants, `expires_at: null`, `max_cost_microusd: 100000000` ceilings, `sarah.inference_grant_usage.v1` ledger entries with per-call token/cost breakdowns and `pricing_id` values like `declared.glm-5.3-flash.free-through-2026-08-31.v1`. All discoverable only by probing. Documented, this becomes a feature external clients can build spend-monitoring on — it's genuinely good design that's currently invisible.

## Low priority — polish

### R10. Fix `406` on `/api/v1/status` and `/api/v1/health` (F13)
Standard health endpoints returning 406 breaks conventionial monitoring.

### R11. Note the Windows→WSL2 story in the docs
Windows npm shims "found" but not executable (F8), `wsl.exe` inline-bash mangling (F5), PowerShell 5.1 stderr handling (F6). A short "running the CLI under WSL2" page would have saved us hours. The script-file-call pattern (`wsl -d Ubuntu -- bash <script> --flag`) is the reliable one.

### R12. Surface plugin-command status honestly (F13)
Plugin commands exist but are inert in v0.1.1 even with a plugins directory present; either wire them or hide them.

---

## What's already good (keep it)

- The **grant ledger** (`sarah.inference_grant_usage.v1`): per-call token counts, cost attribution, ceilings, pricing IDs. Best-in-class spend observability — just needs documentation.
- **Dark-visibility threads** with per-thread objectives: clean separation of test vs. real spend.
- `delegate`'s worktree isolation and the lane model (`local`, `ollama:<model>`, catalog ids) are the right shape.
- The forum API itself (once you know the field names) is pleasant: query-param boards, JSON in/out, posts visible immediately.
- The free-through-2026-08-31 promo made full end-to-end billing verification possible without spend risk.
