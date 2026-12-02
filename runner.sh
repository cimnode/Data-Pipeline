#!/bin/sh
set -u

NODE="${1:-}"
OUT="${2:-}"
EXE="${3:-}"

if [ -z "$NODE" ] || [ -z "$OUT" ] || [ -z "$EXE" ]; then
  echo "Usage: $0 <NODE_DIR> <OUT_DIR> <EXECUTABLE>" >&2
  exit 1
fi

for dir in "$NODE/inbox" "$NODE/proc" "$NODE/debug" "$OUT"; do
  if [ ! -d "$dir" ]; then
    echo "Error: Required directory '$dir' does not exist." >&2
    exit 1
  fi
done

process_file() {
  mv "$1/inbox/$4" "$1/proc/$4" 2>/dev/null || return 0

  if "$3" "$1/proc/$4"; then
    mv "$1/proc/$4" "$2/$4"
  else
    mv "$1/proc/$4" "$1/debug/$4"
  fi
}

find "$NODE/inbox" -maxdepth 1 -type f ! -name ".*" | while IFS= read -r fn; do
  BASE_FILENAME=$(basename "$fn")
  process_file "$NODE" "$OUT" "$EXE" "$BASE_FILENAME"
done
