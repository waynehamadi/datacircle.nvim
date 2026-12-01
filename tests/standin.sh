#!/bin/bash
# The tests on a stand-in API: tests/standin.sh [nvim]
cd "$(dirname "$0")/.." || exit 1
NVIM=${1:-nvim}
PORT=$(python3 -c "import socket; s = socket.socket(); s.bind(('127.0.0.1', 0)); print(s.getsockname()[1])")
LOG=$(mktemp)
python3 tests/standin.py "$PORT" "$LOG" &
PID=$!
trap 'kill $PID; rm -f "$LOG"' EXIT
for _ in $(seq 50); do curl -s "http://127.0.0.1:$PORT/v1/apis" > /dev/null && break; sleep 0.1; done
: > "$LOG"
"$NVIM" --headless -u tests/init.lua -l tests/run.lua "http://127.0.0.1:$PORT" "$LOG"
