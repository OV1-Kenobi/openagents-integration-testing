# Shared session memory — `opencode serve` + `attach`

**Goal:** one session DB shared between Windows and WSL2 OpenCode, without copying the DB across the 9P filesystem boundary (SQLite over 9P risks corruption/locking breakage).

## T04 — Serve reachable from WSL2

Windows: `opencode serve --hostname 0.0.0.0 --port 4100` (default bind `127.0.0.1` is NOT reachable from WSL).

```bash
# from WSL2 (password via env in scripts; shown here for clarity only)
curl -u opencode:$OPENCODE_SERVER_PASSWORD -o /dev/null -w "HTTP %{http_code}\n" http://172.23.80.1:4100
```

**Observed:** `HTTP 200`.

## T05 — Session created from WSL lands in the Windows DB

```bash
# from WSL2
opencode run --attach? no — attach first:  opencode attach http://172.23.80.1:4100 -u opencode -p $OPENCODE_SERVER_PASSWORD
# create a session via the attached client (a short `opencode run` against the server also works)
```

Then on Windows, query the DB directly (sqlite3, read-only):

```sql
SELECT id, title, directory, time_created FROM session ORDER BY time_created DESC LIMIT 5;
-- observed row: ses_fb090aa51ffeSgKySf1S4zGne1 | "Session confirmation" | created 2026-08-29 21:31
```

**Observed:** the WSL-created session present in the Windows-side DB. Single vault confirmed.

## T06 — Harness visible from the attach client

Ubuntu `~/.config/opencode/{agent,command,policy,skill,tools}` → symlinks to the Windows config dirs. `opencode agent list` from Ubuntu showed all 15 custom agents (1 Orchestrator primary + 14 subagent specialists) plus built-ins. An edit to any agent file (e.g. the Orchestrator `mode` flip) propagates to both sides instantly.

## DB health snapshot (Windows side, read-only)

- Size 2.95 GB · 721,610 pages · journal_mode `wal` · full schema (session, message, part, project, todo, event, credential, permission, …).

## Operational notes

- **Single writer:** the serve process owns the DB. Don't run a second full OpenCode instance against the same DB directory from WSL.
- **Reboot persistence:** put the serve launcher in the Windows Startup folder.
- **Gateway drift:** the WSL→Windows IP can change across reboots; unattended setups should resolve it dynamically.
- **Auth:** basic auth (`opencode` / generated password). Set via env in scripts; don't bake into committed files.
- **What does NOT carry over:** the Ubuntu-side local `opencode.jsonc` is a stub (OpenCode auto-creates one). Attached sessions use the server's provider/MCP configuration; only truly standalone WSL sessions need their own full config.
