#!/bin/sh
set -u

if [ "$#" -lt 3 ]; then
  echo "Usage: $0 <NODE_DIR> <OUT_DIR> <EXECUTABLE> [EXE_ARGS...]" >&2
  exit 1
fi

NODE="$1"
OUT="$2"
EXE="$3"
shift 3

for dir in "$NODE/inbox" "$NODE/proc" "$NODE/debug" "$OUT"; do
  if [ ! -d "$dir" ]; then
    echo "Error: Required directory '$dir' does not exist." >&2
    exit 1
  fi
done

process_file() {
  _node="$1"
  _out="$2"
  _exe="$3"
  _file="$4"
  shift 4

  mv "$_node/inbox/$_file" "$_node/proc/$_file" 2>/dev/null || return 0

  if "$_exe" "$@" "$_node/proc/$_file"; then
    mv "$_node/proc/$_file" "$_out/$_file"
  else
    mv "$_node/proc/$_file" "$_node/debug/$_file"
  fi
}

find "$NODE/inbox" -maxdepth 1 -type f ! -name ".*" | while IFS= read -r fn; do
  BASE_FILENAME=$(basename "$fn")
  process_file "$NODE" "$OUT" "$EXE" "$BASE_FILENAME" "$@"
done
