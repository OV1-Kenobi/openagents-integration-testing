# Side B2 — Coder-billed inference (grant tokens + shim)

**Environment:** Windows 11 (shim host, Python 3.13.7) + WSL2 (OpenAgents CLI). Proxy: `https://openagents.com/api/inference/proxy`. Free promo active (`free-through-2026-08-31`) — all costs $0.00.

## T10 — `oa_pat_` account token on the proxy (negative)

A real token from openagents.com/settings/api-tokens (scope `chat: account`):

```
POST https://openagents.com/api/inference/proxy
Authorization: Bearer oa_pat_…

→ HTTP 401 {"error":{"code":"invalid_grant"}}
```

**Conclusion:** account tokens are REST-only. External OpenAI-compatible clients cannot use a static API key for inference. (Documented as F1; recommendation R1.)

## T11 — `/chat/completions` suffix (negative)

```
POST https://openagents.com/api/inference/proxy/chat/completions
→ HTTP 404
```

Only the bare path answers. (F2 / R2.)

## T12 — `Accept: text/event-stream` (negative)

```
POST https://openagents.com/api/inference/proxy   (with Accept: text/event-stream)
→ HTTP 406 Not Acceptable
```

The shim must not send that header. (F3 / R3. This bit us during shim v1.)

## T13 — Grant token + shim → inference (positive)

```bash
# 1. Mint
coder api -X POST /api/v1/threads -f objective="billing session" --json
# → {"grant":{"token":"sig_…","url":"…/api/inference/proxy","model":"glm-5.3-flash",
#     "limits":{"max_calls":null,"max_cost_microusd":100000000,"max_total_tokens":null},
#     "expires_at":null}, "thread":{…}}

# 2. Shim (Windows)
$env:OPENAGENTS_INFERENCE_TOKEN = "sig_…"; python oa-inference-shim.py

# 3. OpenAI-SDK-shaped call
curl http://127.0.0.1:8787/chat/completions \
  -d '{"model":"glm-5.3-flash","messages":[{"role":"user","content":"Reply with exactly: SHIM-ALIVE"}],"max_tokens":20,"stream":false}'
```

**Observed:** `HTTP 200`; SSE chunks streamed with `"model":"zai/glm-5.3-flash"`; reasoning and content deltas present; stream terminated normally. Note `stream:false` from the client still yields SSE — the shim/proxy always stream (the shim injects `stream:true` when absent; pass-through preserves the rest).

## T14 — Ledger tracks shim spend

```
coder api "/api/v1/threads?limit=3"   (or /api/v1/threads/<id>)

"spend": { "calls": 1,
           "usage": { "input_tokens": 21, "output_tokens": 20, "total_tokens": 41,
                      "estimated_cost_microusd": 0,
                      "pricing_id": "declared.glm-5.3-flash.free-through-2026-08-31.v1",
                      "schema": "sarah.inference_grant_usage.v1", … } }
```

**Observed:** every shim call recorded against the grant thread with exact token counts; earlier direct-proxy calls (145 tokens over 3 calls) had also landed correctly. Samples: `evidence/ledger-samples.md`.

## T15 — Live failure + fix (the "Flash model stopped working" incident)

**Symptom:** `openagents-billed/glm-5.3-flash` selected in OpenCode; every prompt failed instantly. Model still listed in the picker.

**Triage:**
1. `GET http://127.0.0.1:8787/health` → connection refused → shim down (not a model problem).
2. Launcher log → launcher had silently died.
3. Root cause: `wsl.exe` mangled the inline `bash -c` command containing `objective='… (Livingry) - …'` → `bash: syntax error near unexpected token '('` (F5). Secondary: PS 5.1 `ErrorActionPreference="Stop"` turned wsl's stderr into a terminating error (F6).

**Fix (all verified):** script-file WSL call on a no-space path (`… --print-token`, stdout = token only, stderr = 0 bytes) · `$ErrorActionPreference = "Continue"` · idempotent health-check-first launcher · token prefix validation · file logging.

**Post-fix verification:** health `200 {"status":"ok","token_set":true}` → inference `HTTP 200` streamed → ledger +41 tokens.

## T16 — Multiple simultaneous sessions on one shim (live, quantified)

Two OpenCode sessions in different windows generating through the same shim (`127.0.0.1:8787`) at the same time. Ledger after the concurrent period:

```
thread 9356d6ad:  calls: 256 | input_tokens: 48,885,057 | output_tokens: 153,511 | total: 49,038,568 | status: open
```

Zero failures, no interleaving artifacts, no dropped requests across 256 calls. The shim uses `ThreadingHTTPServer` (thread per request).

**Implications:**
- One shim comfortably serves many concurrent sessions; it is resource-light (pure pass-through).
- All sessions sharing a shim bill to one grant thread. Spend attribution per session needs per-session grants (one shim instance per token/port, or shim-side grant routing — future work).
- Context re-send dominates input tokens in agent workloads (48.9M in vs 153.5K out here) — the cost driver to model after the promo ends 2026-08-31.

## Re-run after promo expiry

T13/T14 were verified at $0.00. After 2026-08-31, re-run to capture real-cost ledger entries (`estimated_cost_microusd > 0`) and confirm ceiling enforcement (`max_cost_microusd: 100000000`).
