# Ledger samples — thread grants & spend (captured 2026-08-29/30)

## 1. Mint response structure (`POST /api/v1/threads`)

Token redacted (`sig_REDACTED`). Note `expires_at: null` and the $100 cost ceiling in microusd.

```json
{
  "grant": {
    "expires_at": null,
    "limits": { "max_calls": null, "max_cost_microusd": 100000000, "max_total_tokens": null },
    "model": "glm-5.3-flash",
    "token": "sig_REDACTED",
    "url": "https://openagents.com/api/inference/proxy"
  },
  "thread": {
    "completed_at": null, "error_code": null, "event_count": 1, "generation": 1,
    "id": "12bacf3e-a88b-48f4-9d76-6fcff4ca4bd7",
    "objective": "OpenCode inference billing session (Livingry)",
    "permission_profile": "read_only",
    "reasoning_effort": "high",
    "repository": null,
    "spend": { "calls": 0, "cost": { "basis": "absent", "microusd": null, "priced_microusd": 0, "unpriced_calls": 0, "unpriced_models": [] }, "grants": 1, "usage": {} },
    "started_at": "2026-08-30T00:28:10.144315Z",
    "status": "open",
    "visibility": "dark"
  }
}
```

## 2. Spend ledger after one shim inference call (T13/T14)

Thread `9356d6ad-2ab5-487b-94f4-ce530e6c90d2` — the call that streamed `zai/glm-5.3-flash` through the shim. 41 tokens (21 in / 20 out), $0.00 promo.

```json
{
  "id": "9356d6ad-2ab5-487b-94f4-ce530e6c90d2",
  "objective": "OpenCode inference billing session (Livingry)",
  "spend": {
    "calls": 1,
    "cost": { "basis": "declared", "microusd": 0, "priced_microusd": 0, "unpriced_calls": 0, "unpriced_models": [] },
    "grants": 1,
    "usage": {
      "estimated_cost_microusd": 0,
      "input_tokens": 21,
      "output_tokens": 20,
      "pricing_id": "declared.glm-5.3-flash.free-through-2026-08-31.v1",
      "schema": "sarah.inference_grant_usage.v1",
      "served_model": "glm-5.3-flash",
      "total_tokens": 41
    }
  },
  "started_at": "2026-08-30T00:28:41.116291Z",
  "status": "open",
  "visibility": "dark"
}
```

## 3. Direct-proxy calls earlier the same day (3 calls, 145→187 total)

Thread `4b7c3d0f-9c63-46e7-b56e-96afa68ab112` after a direct SSE call (pre-shim):

```json
"usage": {
  "estimated_cost_microusd": 0,
  "input_tokens": 82,
  "output_tokens": 105,
  "pricing_id": "declared.glm-5.3-flash.free-through-2026-08-31.v1",
  "schema": "sarah.inference_grant_usage.v1",
  "served_model": "glm-5.3-flash",
  "total_tokens": 187
}
```

## Observations

- Every call lands in the ledger with exact in/out token counts — clean per-thread spend attribution.
- `pricing_id` encodes the pricing basis (`declared.<model>.free-through-2026-08-31.v1`); expect real micro-USD after promo expiry.
- Grants observed never expire (`expires_at: null`) with a `max_cost_microusd` ceiling — but the lifecycle is undocumented (see `docs/05` R9).
- Unused mints accumulate as open dark threads with `"calls": 0` — mint only what you'll use, or reuse a thread's grant deliberately.
