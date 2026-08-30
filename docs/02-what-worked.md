# 02 — What worked (verified paths)

Every item below was executed and observed on 2026-08-29/30. Evidence references point to `tests/` and `evidence/`.

## 1. Local Ollama inference from WSL2 — zero tokens

- Ollama bound to `0.0.0.0:11434` on Windows (user env `OLLAMA_HOST`), reachable from WSL2 at the gateway IP `172.23.80.1:11434`.
- **Text:** `qwen2.5-coder:7b` answered locally. **Vision:** `minicpm-v4.6` described a local image correctly. **Audio:** faster-whisper transcribed a WAV locally to timestamped md/json/srt/vtt.
- Zero tokens on every path; nothing left the machine.
- Evidence: `tests/side-a-local-inference.md`

## 2. Shared session memory — `opencode serve` + `attach` (Option 2)

- Windows `opencode serve --hostname 0.0.0.0 --port 4100` owns the session DB natively (2.95 GB, WAL, full schema — verified healthy: 721,610 pages, all tables intact).
- Ubuntu OpenCode 1.18.25 attaches as a thin client: `opencode attach http://<gateway-ip>:4100 -u opencode -p <password>`.
- A session created from Ubuntu (`ses_fb090aa5…`) landed in the Windows DB — confirmed by direct sqlite query against the Windows-side file.
- All 15 agents visible from Ubuntu via symlinked config directories. One agent-file edit propagates to both sides.
- Why this design: copying the DB across the 9P boundary risks SQLite corruption; serve/attach keeps a single writer on the native filesystem.
- Evidence: `tests/shared-memory-serve-attach.md`

## 3. Coder `delegate` → OpenCode harness → local Ollama — zero tokens

The full chain:

```
coder delegate --lane opencode/ollama-local/qwen2.5-coder:7b \
  --child-command /home/<user>/.openagents/delegate-orchestrator-wrapper.sh \
  --child-config <child-config.json> \
  "prompt…"
  → child worktree /tmp/oa-delegate-<id>/child-1
  → wrapper receives: run --format json --model ollama-local/qwen2.5-coder:7b --dir <worktree> <prompt>
  → wrapper injects: … --agent orchestrator <prompt>
  → opencode run executes the Orchestrator (mode: primary) on the local model
  → child ok
```

- Three successful runs: 44.6 s, 58.9 s, 44.6 s. All `child ok`. Zero tokens.
- The Orchestrator's `mode: subagent` → `mode: primary` flip was required — OpenCode `run` refuses a subagent-mode agent as the main driver.
- Evidence: `tests/side-b1-delegate-harness.md`, `evidence/wrapper-argv-sample.log`

## 4. Coder-billed cloud inference from OpenCode (grant + shim)

Working path, verified end-to-end:

```
1. Mint:   coder api -X POST /api/v1/threads -f objective="…"
           → { "grant": { "token": "sig_…", "url": "https://openagents.com/api/inference/proxy",
                          "model": "glm-5.3-flash",
                          "limits": { "max_cost_microusd": 100000000, … } },
               "thread": { "id": "…", "spend": { … } } }
           Grants observed with "expires_at": null (no expiry).
2. Shim:   OPENAGENTS_INFERENCE_TOKEN=sig_… python3 oa-inference-shim.py
           → listens on 127.0.0.1:8787, forwards POST /chat/completions
3. Client: any OpenAI-SDK-shaped client → http://127.0.0.1:8787/chat/completions
           → 200, zai/glm-5.3-flash streams SSE back
```

- Ledger moved exactly with usage: test thread showed `input_tokens: 82, output_tokens: 105` after direct calls, `41 total` on a later shim call, cost `$0.00` (free promo through 2026-08-31).
- Ledger schema: `sarah.inference_grant_usage.v1` with per-call totals, ceilings, and `pricing_id` (e.g. `declared.glm-5.3-flash.free-through-2026-08-31.v1`). Excellent for spend monitoring — just undocumented for external clients.
- **Multiple simultaneous OpenCode sessions** share one shim (ThreadingHTTPServer): two live sessions generating through the same shim at once, both billed to the grant thread. Per-session grants (one thread per session) are the natural next step for spend attribution.
- Evidence: `tests/side-b2-coder-billing.md`, `evidence/ledger-samples.md`

## 5. Forum posting from the CLI (v0.1.1)

- `coder forum` in v0.1.1 is read-only (`boards`, `topics`, `search`, `topic`), but the POST API works:
  ```
  coder api -X POST "forum/topics?forum=general" -f title="…" -f body_text="…"
  ```
- The critical field name is **`body_text`** (not `body`, not `content`); the board slug is a **query parameter** (not a body field). `forum_id`/`board`/`slug` variants all 400.
- Smoke-test topic posted successfully and visible at `https://openagents.com/forum/t/ca6ae7e7-f7b3-4064-aef4-1bbe3db82911`, author shown as the authenticated account.
- Forum API paths (discovered via `--verbose`): `GET /api/v1/forum` (boards), `GET /api/v1/forum/topics?forum=<slug>`, `GET /api/v1/forum/topics/<id>` (topic + posts).
- Evidence: `tests/forum-cli-posting.md`

## 6. Coder functional baseline (v0.1.1 on WSL2)

- Install, auth sign-in, TUI launch via a wrapper forcing `HOME=/home/<user>`, model lanes (`flash`, `free`, `local`, `ollama:<model>`), and the spend path all functioned. Early testing consumed 3 calls / 145 tokens / $0 (free promo) and the ledger recorded every call.
- Evidence: author's local functional test report (available on request; summarized in `tests/00-test-matrix.md`).
