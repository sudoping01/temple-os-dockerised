#!/usr/bin/env bash
# Commit each project file on its own, with its own message.
# No co-authors, no attribution trailers — just the files.
set -euo pipefail

cd "$(dirname "$0")"

# "path <TAB> commit message" — one commit per line, in this order.
commits=(
  ".dockerignore|Add .dockerignore to keep the build context lean"
  "Dockerfile|Add Dockerfile running TempleOS in QEMU with noVNC and audio"
  "entrypoint.sh|Add entrypoint: boot TempleOS, expose VNC/noVNC, monitor, audio"
  "monitor.sh|Add QEMU monitor helper for terminal control of the VM"
  "audio/asound.conf|Add ALSA config routing QEMU audio into a FIFO"
  "audio/audio_server.py|Add WebSocket server streaming PC-speaker audio to the browser"
  "audio/pcm-worklet.js|Add AudioWorklet that plays the streamed PCM in the browser"
  "audio/audio.js|Add noVNC sound button that streams TempleOS audio"
  "compose.yaml|Add Docker Compose config for one-command startup"
  "TempleOS.ISO|Add TempleOS install ISO"
  "README.md|Add README with usage and configuration docs"
  "commit.sh|Add per-file commit script"
)

for entry in "${commits[@]}"; do
  file="${entry%%|*}"
  msg="${entry#*|}"
  if [ ! -e "$file" ]; then
    echo "skip (missing): $file"
    continue
  fi
  git add -- "$file"
  git commit -q -m "$msg" -- "$file"
  echo "committed: $file"
done

echo "done."
