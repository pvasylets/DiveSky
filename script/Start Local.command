#!/usr/bin/env bash
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd)"
runtime="$HOME/Library/Application Support/Clearstep/Ollama"
if curl -fsS --noproxy '*' -o /dev/null --max-time 2 http://127.0.0.1:11434/api/version; then
  echo 'An Ollama server already listens on this Mac.'
else
  if [[ -x "$runtime/ollama" ]]; then
    binary="$runtime/ollama"
    export HOME="$runtime" OLLAMA_MODELS="$runtime/models"
  else
    binary="$(command -v ollama || true)"
    if [[ -z "$binary" ]]; then
      echo "Install Ollama and pull qwen3-vl:2b first. See README.md."
      exit 1
    fi
  fi
  export OLLAMA_NO_CLOUD=1 OLLAMA_HOST=127.0.0.1:11434
  "$binary" serve &
  server=$!
  trap 'kill "$server" 2>/dev/null || true' EXIT
  for _ in {1..50}; do
    if curl -fs --noproxy '*' -o /dev/null --max-time 1 http://127.0.0.1:11434/api/version; then break; fi
    sleep 0.2
  done
  kill -0 "$server"
fi
if [[ ! -x "$root/dist/Clearstep.app/Contents/MacOS/Clearstep" ]]; then
  "$root/script/build_and_run.sh" --build-only
fi
/usr/bin/open "$root/dist/Clearstep.app"
if [[ -n "${server:-}" ]]; then
  echo 'Clearstep is ready. Press Control-C in this window to stop the local model server.'
  wait "$server"
fi
