# 00 — Test matrix

All tests executed 2026-08-29/30 on the stack described in `docs/01-environment-topology.md`. "Pass" = observed result matched the documented expectation; raw evidence in `evidence/`.

| # | Test | Area | Result | Evidence |
|---|---|---|---|---|
| T01 | Ollama text inference from WSL2 (`qwen2.5-coder:7b`) | Side A local | PASS — local answer, 0 tokens | `tests/side-a-local-inference.md` |
| T02 | Ollama vision from WSL2 (`minicpm-v4.6`) | Side A local | PASS — image described correctly, 0 tokens | same |
| T03 | Local audio transcription (faster-whisper) | Side A local | PASS — timestamped md/json/srt/vtt, 0 tokens | same |
| T04 | `opencode serve` health over gateway IP | Shared memory | PASS — HTTP 200 with basic auth | `tests/shared-memory-serve-attach.md` |
| T05 | Session created from WSL lands in Windows DB | Shared memory | PASS — sqlite query found `ses_fb090aa5…` | same |
| T06 | 15-agent roster visible from Ubuntu via symlinked config | Shared memory | PASS | same |
| T07 | Delegate → plain opencode child on Ollama lane | Side B1 | PASS — `child ok` 44.6 s, 0 tokens | `tests/side-b1-delegate-harness.md` |
| T08 | Delegate → wrapper → Orchestrator (primary) → Ollama | Side B1 | PASS ×3 — `child ok`, 44–59 s, argv log confirms `--agent orchestrator` injection | same + `evidence/wrapper-argv-sample.log` |
| T09 | Windows npm shim as delegate child | Side B1 | FAIL (expected) — `Exec format error` → motivates native Linux opencode | `docs/03` F8 |
| T10 | `oa_pat_` token on inference proxy | Side B2 billing | FAIL (documented) — `401 invalid_grant` with a real token | `tests/side-b2-coder-billing.md` |
| T11 | Proxy `/chat/completions` suffix | Side B2 billing | FAIL (documented) — `404` | same |
| T12 | Proxy with `Accept: text/event-stream` | Side B2 billing | FAIL (documented) — `406` | same |
| T13 | Grant token + shim → inference | Side B2 billing | PASS — `200`, `zai/glm-5.3-flash` streamed | same |
| T14 | Ledger tracks shim spend | Side B2 billing | PASS — 41 tokens (21 in / 20 out) recorded, $0.00 promo | same + `evidence/ledger-samples.md` |
| T15 | Flash model live failure + fix (wsl.exe quoting) | Side B2 billing | PASS after fix — root cause F5; shim healthy, inference 200, ledger moved | same |
| T16 | Multiple simultaneous OpenCode sessions on one shim | Side B2 billing | PASS — **256 calls** through one ThreadingHTTPServer shim from two concurrent sessions, ~48.9M in / ~153.5K out tokens, zero failures | same |
| T17 | Forum topic create via `coder api` | Forum | PASS — topic visible, correct author | `tests/forum-cli-posting.md` |
| T18 | Forum POST field-name probes (`body`/`content`/`board`/…) | Forum | Documented — all 400 except `body_text` | same |
| T19 | CLI update to 0.2.0/0.3.0/0.3.4 linux-x86_64 | Tooling | FAIL (documented) — release 404s | `docs/03` F4 |
| T20 | Forum CLI v0.3.4 native post/reply | Forum | UNVERIFIED — binary unavailable (T19); API path verified instead (T17) | same |

## Status notes

- **T16 (multi-session):** observed live on 2026-08-30 — two OpenCode sessions (different windows) generating through the same shim at `127.0.0.1:8787` simultaneously; both completed normally. The shim's `ThreadingHTTPServer` handles concurrency per-request; both sessions shared one grant thread (spend attribution per session would need per-session grants).
- **Promo window:** all billing tests ran at $0.00 under `free-through-2026-08-31`. Re-run T13/T14 after 2026-08-31 to capture real-cost ledger entries.
