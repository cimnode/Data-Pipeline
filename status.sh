#!/bin/sh
set -u

PIPELINE_ROOT="${PIPELINE_ROOT:-/opt/pipeline}"
SYSTEMD_DIR="${SYSTEMD_DIR:-/etc/systemd/system}"

usage() {
  cat <<EOF >&2
Usage: $0 [-n <NODE_ID>]

Inspect systemd unit states, routing targets, and queue depths (inbox, proc, debug)
for all configured pipeline nodes or a single specified node.
EOF
  exit 1
}

TARGET_NODE=""

while [ "$#" -gt 0 ]; do
  case "$1" in
    -n|--node)
      [ "$#" -ge 2 ] || usage
      TARGET_NODE="$2"
      shift 2
      ;;
    -h|--help)
      usage
      ;;
    *)
      echo "Error: Unknown option '$1'" >&2
      usage
      ;;
  esac
done

if [ ! -d "$PIPELINE_ROOT" ]; then
  echo "Error: Pipeline root '$PIPELINE_ROOT' does not exist." >&2
  exit 1
fi

count_files() {
  if [ -d "$1" ]; then
    find "$1" -maxdepth 1 -type f ! -name ".*" 2>/dev/null | wc -l | tr -d ' '
  else
    echo "-"
  fi
}

printf "%-16s %-10s %-10s %-7s %-7s %-7s %s\n"   "NODE" "PATH_UNIT" "SVC_UNIT" "INBOX" "PROC" "DEBUG" "TARGET -> EXECUTABLE"
printf "%-16s %-10s %-10s %-7s %-7s %-7s %s\n"   "----------------" "----------" "----------" "-------" "-------" "-------" "--------------------"

FOUND=0

for dir in "$PIPELINE_ROOT"/*; do
  [ -d "$dir" ] || continue
  NODE=$(basename "$dir")

  # Skip non-node directories such as bin/ or archive/ without inbox/proc/debug
  [ "$NODE" = "bin" ] && continue
  if [ ! -d "$dir/inbox" ] && [ ! -d "$dir/proc" ] && [ ! -d "$dir/debug" ]; then
    continue
  fi

  if [ -n "$TARGET_NODE" ] && [ "$NODE" != "$TARGET_NODE" ]; then
    continue
  fi

  FOUND=1
  PATH_UNIT="pipeline-${NODE}.path"
  SERVICE_UNIT="pipeline-${NODE}.service"

  PATH_STATE=$(systemctl is-active "$PATH_UNIT" 2>/dev/null || echo "missing")
  SVC_STATE=$(systemctl is-active "$SERVICE_UNIT" 2>/dev/null || echo "missing")

  INBOX_CNT=$(count_files "$dir/inbox")
  PROC_CNT=$(count_files "$dir/proc")
  DEBUG_CNT=$(count_files "$dir/debug")

  ROUTE_INFO="(no service unit)"
  if [ -f "$SYSTEMD_DIR/$SERVICE_UNIT" ]; then
    EXEC_LINE=$(grep -E '^ExecStart=' "$SYSTEMD_DIR/$SERVICE_UNIT" | head -n 1 | sed 's/^ExecStart=//')
    # Parse: /opt/pipeline/bin/runner.sh <NODE_DIR> <OUT_DIR> <EXE> [ARGS...]
    OUT_DIR=$(printf "%s" "$EXEC_LINE" | awk '{print $3}')
    EXE_CMD=$(printf "%s" "$EXEC_LINE" | cut -d' ' -f4-)
    ROUTE_INFO="${OUT_DIR:-?} -> ${EXE_CMD:-?}"
  fi

  printf "%-16s %-10s %-10s %-7s %-7s %-7s %s\n"     "$NODE" "$PATH_STATE" "$SVC_STATE" "$INBOX_CNT" "$PROC_CNT" "$DEBUG_CNT" "$ROUTE_INFO"
done

if [ "$FOUND" -eq 0 ]; then
  if [ -n "$TARGET_NODE" ]; then
    echo "No pipeline node found matching '$TARGET_NODE'."
    exit 1
  else
    echo "No pipeline nodes found under $PIPELINE_ROOT."
  fi
fi
