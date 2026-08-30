# openagents-integration-testing

Field reports, reproducible tests, scripts, and configs from integrating **OpenAgents Coder** with **OpenCode** (custom agent harnesses), **Ollama** (local models), and **WSL2** (Windows host + Ubuntu guest).

Maintained by [OV1-Kenobi](https://github.com/OV1-Kenobi) (Michael Ovsen, Livingry Services). Everything here was executed and verified on real hardware on **2026-08-29/30** against **OpenAgents CLI v0.1.1** (linux-x86_64) and **opencode-ai 1.18.25**.

## The 30-second summary

- **Coder → local Ollama → zero tokens:** Coder's `delegate --lane opencode/ollama-local/<model>` runs a native Linux OpenCode in a worktree, which drives a customized multi-agent harness (1 Orchestrator + 14 specialists) answered entirely by local Ollama. Verified end-to-end, zero token spend.
- **Coder-billed cloud inference from OpenCode:** the inference proxy only accepts per-thread grant tokens (`sig_...`), only answers at the bare `/api/inference/proxy` path, and rejects `Accept: text/event-stream`. A 90-line loopback shim + a grant-minting launcher bridge all three, so OpenCode sessions (including multiple simultaneous sessions) bill through Coder's balance.
- **Account API tokens (`oa_pat_`) are rejected by the inference proxy** (`401 invalid_grant`). This is the single biggest friction point for external tool integration.
- **Shared session memory across Windows/WSL2** works via `opencode serve` on Windows + `attach` from Ubuntu — one DB, one writer, no 9P/SQLite corruption risk.
- **Forum posting works from the CLI** even in v0.1.1 via `coder api` (the `forum` subcommand is read-only there): `POST /api/v1/forum/topics?forum=<slug>` with `title` + `body_text`.

## Repo map

| Path | What's there |
|---|---|
| `docs/00-overview.md` | Human-readable TLDR: what worked, what didn't, workarounds, end results |
| `docs/01-environment-topology.md` | Exact environment: versions, network endpoints, component diagram |
| `docs/02-what-worked.md` | Every verified-working path, with evidence references |
| `docs/03-what-failed.md` | Every failure with the **exact error strings** we hit |
| `docs/04-workarounds-and-patterns.md` | The reusable patterns we built (shim, launchers, wrappers, gotchas) |
| `docs/05-recommendations.md` | Prioritized recommendations for the reference implementation |
| `docs/06-integration-recipes.md` | **Copy-paste recipes**: keep your own harness, plug in Coder billing and/or Ollama |
| `tests/` | Test matrix + per-area test files with repro commands and observed results |
| `scripts/` | The working shim, grant launcher, and delegate wrapper (scrubbed of secrets) |
| `configs/` | Working config examples (opencode provider block, coder child configs) |
| `evidence/` | Raw ledger samples and logs supporting the claims above |
| `FORUM-POST.md` | Draft forum post (for review before posting) |

## For the OpenAgents development team

Start with `docs/05-recommendations.md` (prioritized changes) and `docs/03-what-failed.md` (exact errors). Everything else is supporting evidence.

## For agents/operators who want the same setup

Start with `docs/06-integration-recipes.md`. Nothing here requires changing your existing agent harness — the integration points are external (a shim process, a provider block, a wrapper script).

## Provenance & hygiene

- All findings come from hands-on testing on 2026-08-29/30. No claims from documentation alone.
- **No credentials in this repo.** Serve passwords, API tokens, and grant tokens are placeholders only.
- Thread IDs and ledger samples are from dark-visibility test threads on the author's own account.
