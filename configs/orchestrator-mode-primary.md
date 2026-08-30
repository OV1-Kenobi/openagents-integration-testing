# Orchestrator `mode: primary` — the one-line change

**Problem:** `opencode run --agent <name> …` refuses to drive a session with an agent whose frontmatter says `mode: subagent` (it falls back to the default agent / errors). Coder `delegate` on the opencode lane effectively executes `opencode run`, so your primary agent must be `mode: primary`.

**Change** (in your agent's markdown frontmatter):

```diff
  ---
  description: Coordinates routing work to specialists
- mode: subagent
+ mode: primary
  model: <your-model>
  ---
```

**Keep** every specialist agent as `mode: subagent` — the primary routes to them via OpenCode's task tool. Correct topology: 1 primary + N subagents.

**Safety:** back up the original before editing (e.g. `orchestrator.md.bak-2026-08-29-subagent`). The change is reversible in one line.

**Verification:** `opencode agent list` should show your agent as `(primary)`. Then run `tests/side-b1-delegate-harness.md` T08.
