# configs/

Working configuration examples. **No secrets** — passwords/tokens are `<PLACEHOLDERS>`.

| File | Purpose |
|---|---|
| `opencode.jsonc.example` | OpenCode provider block adding `openagents-billed` (shim) + `ollama-local`, alongside the stock config. Copy the `provider` entries you need. |
| `coder-ollama-wsl-child-config.json` | `--child-config` for `coder delegate` on the opencode lane: child may use WSL→Windows Ollama. |
| `coder-openagents-child-config.json` | `--child-config` variant: child may use the Coder-billed shim, with permissions locked down (read-only child). |
| `orchestrator-mode-primary.md` | The one-line agent change that lets OpenCode `run` drive your primary agent. |

## Notes

- The gateway IP `172.23.80.1` in these files is our WSL2 subnet's Windows-host address — replace with yours (`ip route show default | awk '{print $3}'` from WSL).
- `--child-config` files are intentionally minimal: a delegate child can only use providers present in its config, which is exactly the containment you want.
- The example opencode config shows an MCP section for completeness; your harness's own MCP setup is unaffected by these integrations.
