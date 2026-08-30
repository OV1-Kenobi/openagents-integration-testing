# 01 — Environment topology

Everything in this repo was executed on this exact stack on 2026-08-29/30.

## Components and versions

| Component | Version | Where it runs |
|---|---|---|
| Windows 11 host | — | Ollama, `opencode serve`, OpenCode Desktop, Start-Menu launchers |
| WSL2 Ubuntu | 26.04 LTS | OpenAgents CLI, native Linux OpenCode, billing launcher (WSL side) |
| OpenAgents CLI | v0.1.1 (linux-x86_64, sha256 `1fe1454b…`) | `/home/<user>/.openagents/bin/coder` |
| OpenCode | opencode-ai 1.18.25 | `/usr/local/bin/opencode` (WSL) + Windows native |
| Node | 22.22.1 (apt) | WSL |
| Ollama | Windows build, `OLLAMA_HOST=0.0.0.0:11434` | `C:\Users\<user>\OllamaModels` |
| Models | `qwen2.5-coder:7b` (4.7 GB), `minicpm-v4.6` (1.6 GB, vision) | Ollama |
| Python | 3.13.7 (Windows, `C:\Python313`), 3.14.4 (Ubuntu) | both sides (shim runs on either) |
| Session DB | 2.95 GB, WAL, 721,610 pages, full schema | Windows-native (single writer: `opencode serve`) |

## Topology

```
┌─────────────────────────── Windows 11 host ───────────────────────────┐
│                                                                       │
│  Ollama (0.0.0.0:11434)          opencode serve (--hostname 0.0.0.0   │
│  ├─ qwen2.5-coder:7b              --port 4100)                        │
│  └─ minicpm-v4.6 (vision)         └─ owns session DB (2.95 GB, WAL)   │
│                                                                       │
│  oa-inference-shim.py (127.0.0.1:8787)                                │
│  └─ forwards /chat/completions → https://openagents.com/api/          │
│      inference/proxy  with Bearer <sig_ per-thread grant>             │
│                                                                       │
│  OpenCode Desktop / sessions                                          │
│    └─ provider "openagents-billed" → http://127.0.0.1:8787            │
│    └─ provider "ollama-local"      → http://127.0.0.1:11434/v1        │
└───────────────────────────────┬───────────────────────────────────────┘
                                │  WSL gateway IP (e.g. 172.23.80.1)
┌───────────────────────────────┴───────────────────────────────────────┐
│                         WSL2 Ubuntu 26.04                             │
│                                                                       │
│  coder (OpenAgents CLI v0.1.1)                                        │
│    └─ delegate --lane opencode/ollama-local/qwen2.5-coder:7b          │
│         --child-command wrapper.sh --child-config <cfg>               │
│                                                                       │
│  opencode (native Linux, thin client)                                 │
│    ├─ attach http://<gateway>:4100  (shared session memory)           │
│    └─ run --agent orchestrator --model ollama-local/qwen2.5-coder:7b  │
│         (in delegate worktrees; agents via symlinked config)          │
└───────────────────────────────────────────────────────────────────────┘
```

## Network facts worth knowing

- **WSL2 → Windows host:** the host is reachable at the vEthernet gateway IP (`172.23.80.1` in our case; it can change across reboots). Ollama must bind `0.0.0.0` (env `OLLAMA_HOST`) — `127.0.0.1` binding is NOT reachable from WSL2.
- **`opencode serve` must bind `0.0.0.0`** (not the default `127.0.0.1`) for the WSL client to reach it via the gateway IP.
- **The shim binds `127.0.0.1` only** — loopback by design, never exposed. Windows-side sessions reach it at `127.0.0.1:8787`; a WSL-side shim would need the same treatment on its side.
- **Gateway IP drift:** any config hardcoding `172.23.80.1` breaks if the subnet changes across reboots. For production, resolve the gateway dynamically (`ip route show default | awk '{print $3}'`).

## Config sharing between Windows and WSL

`~/.config/opencode/` in Ubuntu symlinks its subdirectories to the Windows config:

```
~/.config/opencode/agent   -> /mnt/c/Users/<user>/.config/opencode/agent
~/.config/opencode/command -> /mnt/c/Users/<user>/.config/opencode/command
~/.config/opencode/policy  -> /mnt/c/Users/<user>/.config/opencode/policy
~/.config/opencode/skill   -> /mnt/c/Users/<user>/.config/opencode/skill
~/.config/opencode/tools   -> /mnt/c/Users/<user>/.config/opencode/tools
```

One edit to an agent file propagates to both sides. `opencode.jsonc` itself is NOT symlinked (the Windows copy contains Windows-native MCP paths); Ubuntu runs with the server's config when attached, or a minimal local config standalone. OpenCode auto-creates a 50-byte stub `opencode.jsonc` on first run if none exists — don't let it shadow your real config.

## Agent roster

15 custom agents total: 1 Orchestrator (`mode: primary`) + 14 specialists (`mode: subagent`). The Orchestrator routes to specialists via OpenCode's task tool. All 15 are visible from both Windows and Ubuntu through the shared config.
