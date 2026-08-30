# Side A — local Ollama inference (zero tokens)

**Environment:** Windows 11 host (Ollama, `OLLAMA_HOST=0.0.0.0:11434`, models in `C:\Users\<user>\OllamaModels`) + WSL2 Ubuntu 26.04. Gateway IP `172.23.80.1`.

## T01 — Text inference

```bash
# from WSL2
curl -sS http://172.23.80.1:11434/api/chat \
  -d '{"model":"qwen2.5-coder:7b","messages":[{"role":"user","content":"Reply with exactly: LOCAL-INFERENCE-OK"}],"stream":false}'
```

**Observed:** model replied `LOCAL-INFERENCE-OK` locally; no token accounting anywhere (Ollama is not metered by OpenAgents). Also verified through OpenCode's `ollama-local` provider in normal sessions.

## T02 — Vision inference

```bash
ollama run minicpm-v4.6 "Describe this image: /path/to/keyframe.png"   # on Windows
```

**Observed:** correct description of a test keyframe ("solid blue background"). Fully local. Used as the standard low-risk vision path per our routing policy.

## T03 — Audio transcription (faster-whisper)

```powershell
# on Windows — Livingry local transcription worker
python local-transcription\transcribe.py <job>\test-speech.wav
```

**Observed:** `transcript.md/json/srt/vtt` + `manifest.json` produced locally with timestamps; sample phrase transcribed verbatim. No cloud transcription involved.

## Why this matters for the OpenAgents integration

Coder's lane model accepts `local` / `ollama:<model>` natively, and OpenCode accepts any OpenAI-compatible provider — so local models slot into both halves of the pipeline with zero metered spend, and Coder's `delegate` can fan work out to them (see `tests/side-b1-delegate-harness.md`).

## Gotchas encountered

- Ollama bound to `127.0.0.1` is invisible from WSL2 — must bind `0.0.0.0` (env `OLLAMA_HOST`), then restart the Ollama service.
- Two model directories existed on the host (`C:\Users\<user>\OllamaModels` vs `~/.ollama/models`); models must live in the directory the running service actually uses.
- The gateway IP (`172.23.80.1`) is subnet-assigned and can change on reboot — dynamic resolution recommended for unattended setups.
