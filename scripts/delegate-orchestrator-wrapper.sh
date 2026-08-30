#!/bin/bash
# delegate-orchestrator-wrapper.sh — Coder delegate child wrapper v4
# Preserves delegate argv, injects --agent <name> before the prompt.
#
# Contract (reverse-engineered; see docs/03 F10 and tests/side-b1-delegate-harness.md):
#   delegate invokes:  <wrapper> run --format json --model <lane-model> --dir <worktree> <prompt>
#   we transform to:   <wrapper> run --format json --model <lane-model> --dir <worktree> --agent <name> <prompt>
#
# Install on a NO-SPACE path (e.g. /home/<user>/.openagents/) and pass to:
#   coder delegate --child-command /home/<user>/.openagents/delegate-orchestrator-wrapper.sh ...
#
# Edit AGENT_NAME below to your primary agent.

AGENT_NAME="orchestrator"
LOG_FILE="/tmp/wrapper-v4.log"

export HOME="${HOME:-/home/ov1kn}"
export PATH="/usr/local/bin:$PATH"

echo "[wrapper v4] argv: $*" >> "$LOG_FILE"

N=$#
if [ "$N" -lt 1 ]; then
  echo "[wrapper v4] no args" >> "$LOG_FILE"
  exit 2
fi

PROMPT="${@: -1}"          # prompt is the last argument
PREFIX="${@:1:$((N-1))}"   # everything before it
echo "[wrapper v4] prefix=$PREFIX prompt=$PROMPT" >> "$LOG_FILE"

exec opencode $PREFIX --agent "$AGENT_NAME" "$PROMPT"