#!/bin/sh
set -eu

PIPELINE_ROOT="${PIPELINE_ROOT:-/opt/pipeline}"
SYSTEMD_DIR="${SYSTEMD_DIR:-/etc/systemd/system}"

usage() {
  cat <<EOF >&2
Usage: $0 -n <NODE_ID> [--purge] [--force]

Options:
  -n, --node <NODE_ID>   Node identifier to remove (e.g., 00002, splunk-out).
  --purge                Also delete $PIPELINE_ROOT/<NODE_ID> directory and any remaining files.
                         By default, the directory is preserved to prevent accidental data loss.
  --force                Skip safety check for unprocessed files in inbox/, proc/, or debug/
                         when --purge is used.
  -h, --help             Show this help message.

Example:
  sudo $0 -n 00002
  sudo $0 -n 00002 --purge
EOF
  exit 1
}

NODE=""
PURGE=0
FORCE=0

while [ "$#" -gt 0 ]; do
  case "$1" in
    -n|--node)
      [ "$#" -ge 2 ] || usage
      NODE="$2"
      shift 2
      ;;
    --purge)
      PURGE=1
      shift
      ;;
    --force)
      FORCE=1
      shift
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

if [ -z "$NODE" ]; then
  echo "Error: --node is required." >&2
  usage
fi

case "$NODE" in
  *[!A-Za-z0-9_-]*)
    echo "Error: Node ID '$NODE' contains invalid characters. Use [A-Za-z0-9_-]." >&2
    exit 1
    ;;
esac

if [ "$(id -u)" -ne 0 ]; then
  echo "Error: Must run as root to manage systemd units and remove files." >&2
  exit 1
fi

NODE_DIR="$PIPELINE_ROOT/$NODE"
PATH_UNIT="pipeline-${NODE}.path"
SERVICE_UNIT="pipeline-${NODE}.service"

if [ ! -f "$SYSTEMD_DIR/$PATH_UNIT" ] && [ ! -f "$SYSTEMD_DIR/$SERVICE_UNIT" ] && [ ! -d "$NODE_DIR" ]; then
  echo "Error: Node '$NODE' does not exist." >&2
  exit 1
fi

# Stop and disable units if present
if systemctl list-unit-files "$PATH_UNIT" >/dev/null 2>&1; then
  systemctl disable --now "$PATH_UNIT" 2>/dev/null || true
fi

if systemctl is-active --quiet "$SERVICE_UNIT" 2>/dev/null; then
  echo "Waiting for active $SERVICE_UNIT to finish..."
  systemctl stop "$SERVICE_UNIT" 2>/dev/null || true
fi

rm -f "$SYSTEMD_DIR/$PATH_UNIT" "$SYSTEMD_DIR/$SERVICE_UNIT"
systemctl daemon-reload
systemctl reset-failed "$PATH_UNIT" "$SERVICE_UNIT" 2>/dev/null || true

echo "Stopped and removed systemd units for node '$NODE'."

if [ "$PURGE" -eq 1 ]; then
  if [ -d "$NODE_DIR" ]; then
    REMAINING=$(find "$NODE_DIR" -type f 2>/dev/null | wc -l | tr -d ' ')
    if [ "$REMAINING" -gt 0 ] && [ "$FORCE" -ne 1 ]; then
      echo "Error: $NODE_DIR still contains $REMAINING file(s). Re-run with --force to delete them, or move them first." >&2
      exit 1
    fi
    rm -rf "$NODE_DIR"
    echo "Purged directory $NODE_DIR."
  fi
else
  if [ -d "$NODE_DIR" ]; then
    echo "Preserved directory $NODE_DIR (pass --purge to delete it)."
  fi
fi
