# Side B1 — Coder delegate → OpenCode harness → local Ollama

**Environment:** WSL2 Ubuntu 26.04; OpenAgents CLI v0.1.1; native Linux OpenCode 1.18.25 (`/usr/local/bin/opencode`); Ollama via gateway IP; child config `configs/coder-ollama-wsl-child-config.json`.

## T07 — Plain delegate (no wrapper) — proves the lane + child config

```bash
cd /tmp && rm -rf coder-delegate-test && mkdir coder-delegate-test && cd coder-delegate-test
git init -q && git config user.email t@t.local && git config user.name t
echo hello > readme.txt && git add -A && git commit -qm init   # worktrees need ≥1 commit

coder delegate --lane "opencode/ollama-local/qwen2.5-coder:7b" \
  --agents 1 --concurrency 1 --description "lane smoke" \
  --child-config "/path/to/coder-ollama-wsl-child-config.json" \
  "Reply with exactly: child ok and stop."
```

**Observed:**

```
Delegating lane smoke: 1 child on opencode (ollama-local/qwen2.5-coder:7b), 1 at a time, isolation: worktree.
[child 1] started on opencode (ollama-local/qwen2.5-coder:7b) in git worktree /tmp/oa-delegate-…/child-1 as pid …
[child 1] finished after 44600ms
child 1: ok in 44600ms
1 of 1 child completed
```

Zero tokens (Ollama answered). Note the delegate needs a git repo with ≥1 commit — it isolates children in worktrees.

## T08 — Delegate → wrapper → Orchestrator (primary) → Ollama — the full harness

```bash
coder delegate --lane "opencode/ollama-local/qwen2.5-coder:7b" \
  --agents 1 --concurrency 1 --description "orchestrator confirm" \
  --child-command "/home/<user>/.openagents/delegate-orchestrator-wrapper.sh" \
  --child-config "/path/to/coder-ollama-wsl-child-config.json" \
  "You are the Orchestrator coordinating work. Reply with exactly: ORCHESTRATOR-PRIMARY-CONFIRMED and stop."
```

Wrapper (`scripts/delegate-orchestrator-wrapper.sh`) logs and injects the agent flag. Captured argv (see `evidence/wrapper-argv-sample.log`):

```
[wrapper v4] argv: run --format json --model ollama-local/qwen2.5-coder:7b --dir /tmp/oa-delegate-…/child-1 <prompt>
[wrapper v4] prefix=run --format json --model ollama-local/qwen2.5-coder:7b --dir /tmp/oa-delegate-…/child-1 prompt=<prompt>
```

**Observed (3 runs):** `child ok` in 44.6 s / 58.9 s / 44.6 s; no subagent-fallback error (after the `mode: primary` flip); zero tokens.

## T09 — Windows npm shim as child (negative test)

With only the Windows OpenCode npm shim visible from WSL, delegate "found" it but the child died with `Exec format error` / `node: not found`.

**Conclusion:** path detection ≠ executability across the WSL boundary. Native Linux OpenCode (`npm i -g opencode-ai` in WSL) is required. This motivates F8 in `docs/03-what-failed.md`.

## Discoveries encoded in this test

- **Delegate argv contract** (reverse-engineered via wrapper logging): the child is invoked as `<child-command> run --format json --model <lane-model> --dir <worktree> <prompt>`.
- **`--child-command` is a single executable** — extra flags require the wrapper.
- **`--child-ask` is refused on the opencode lane** (claude/codex only).
- **`opencode run` refuses `mode: subagent` agents as the main driver** — the Orchestrator needed `mode: primary`.
- Children can only use providers present in `--child-config` (here: `ollama-local` only).
