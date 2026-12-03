#!/bin/sh
set -eu

PIPELINE_ROOT="${PIPELINE_ROOT:-/opt/pipeline}"
SYSTEMD_DIR="${SYSTEMD_DIR:-/etc/systemd/system}"

usage() {
  cat <<EOF >&2
Usage: $0 -n <NODE_ID> -o <OUT_DIR> [-e <EXECUTABLE>] [-a <ARGS>] [--no-enable]

Options:
  -n, --node <NODE_ID>      Node identifier (e.g., 00001, enrich, splunk-hec).
                            Allowed characters: A-Z, a-z, 0-9, underscore, hyphen.
  -o, --out <OUT_DIR>       Destination directory on success (e.g., /opt/pipeline/00002/inbox
                            or /opt/pipeline/archive). Created automatically if missing.
  -e, --exe <EXECUTABLE>    Path to processor executable (default: /bin/true).
                            Must modify the file in place and exit 0 on success.
  -a, --args <ARGS>         Optional extra arguments passed before the file path.
  --no-enable               Create directories and unit files without reloading/starting systemd.
  -h, --help                Show this help message.

Example:
  sudo $0 -n 00002 -o /opt/pipeline/00003/inbox -e /opt/pipeline/bin/transform.sh
EOF
  exit 1
}

NODE=""
OUT=""
EXE="/bin/true"
EXE_ARGS=""
ENABLE_UNIT=1

while [ "$#" -gt 0 ]; do
  case "$1" in
    -n|--node)
      [ "$#" -ge 2 ] || usage
      NODE="$2"
      shift 2
      ;;
    -o|--out)
      [ "$#" -ge 2 ] || usage
      OUT="$2"
      shift 2
      ;;
    -e|--exe)
      [ "$#" -ge 2 ] || usage
      EXE="$2"
      shift 2
      ;;
    -a|--args)
      [ "$#" -ge 2 ] || usage
      EXE_ARGS="$2"
      shift 2
      ;;
    --no-enable)
      ENABLE_UNIT=0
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

if [ -z "$NODE" ] || [ -z "$OUT" ]; then
  echo "Error: Both --node and --out are required." >&2
  usage
fi

# Validate node name to prevent path traversal or invalid systemd unit names
case "$NODE" in
  *[!A-Za-z0-9_-]*)
    echo "Error: Node ID '$NODE' contains invalid characters. Use [A-Za-z0-9_-]." >&2
    exit 1
    ;;
esac

if [ "$(id -u)" -ne 0 ] && [ "$ENABLE_UNIT" -eq 1 ]; then
  echo "Error: Must run as root to write to $SYSTEMD_DIR and manage systemd units (or pass --no-enable)." >&2
  exit 1
fi

if [ ! -x "$PIPELINE_ROOT/bin/runner.sh" ]; then
  echo "Error: $PIPELINE_ROOT/bin/runner.sh not found or not executable. Run setup.sh first." >&2
  exit 1
fi

if [ "$EXE" = ":" ]; then
  EXE="/bin/true"
fi

if [ ! -x "$EXE" ]; then
  echo "Error: Processor executable '$EXE' does not exist or is not executable." >&2
  exit 1
fi

NODE_DIR="$PIPELINE_ROOT/$NODE"
PATH_UNIT="pipeline-${NODE}.path"
SERVICE_UNIT="pipeline-${NODE}.service"

# Create node directory structure and ensure output directory exists
mkdir -p "$NODE_DIR/inbox" "$NODE_DIR/proc" "$NODE_DIR/debug"
mkdir -p "$OUT"

# Build ExecStart command line cleanly
if [ -n "$EXE_ARGS" ]; then
  EXEC_CMD="$PIPELINE_ROOT/bin/runner.sh $NODE_DIR $OUT $EXE $EXE_ARGS"
else
  EXEC_CMD="$PIPELINE_ROOT/bin/runner.sh $NODE_DIR $OUT $EXE"
fi

cat <<EOF > "$SYSTEMD_DIR/$PATH_UNIT"
[Unit]
Description=Monitor incoming files in $NODE_DIR/inbox

[Path]
DirectoryNotEmpty=$NODE_DIR/inbox
Unit=$SERVICE_UNIT
TriggerLimitIntervalSec=0

[Install]
WantedBy=multi-user.target
EOF

cat <<EOF > "$SYSTEMD_DIR/$SERVICE_UNIT"
[Unit]
Description=Process incoming files in $NODE_DIR

[Service]
Type=oneshot
ExecStart=$EXEC_CMD
EOF

chmod 0644 "$SYSTEMD_DIR/$PATH_UNIT" "$SYSTEMD_DIR/$SERVICE_UNIT"

echo "Created node '$NODE':"
echo "  Inbox:   $NODE_DIR/inbox"
echo "  Proc:    $NODE_DIR/proc"
echo "  Debug:   $NODE_DIR/debug"
echo "  Output:  $OUT"
echo "  Exec:    $EXE ${EXE_ARGS:+$EXE_ARGS }"
echo "  Units:   $SYSTEMD_DIR/$PATH_UNIT, $SYSTEMD_DIR/$SERVICE_UNIT"

if [ "$ENABLE_UNIT" -eq 1 ]; then
  systemctl daemon-reload
  systemctl enable --now "$PATH_UNIT"
  echo "Reloaded systemd and enabled $PATH_UNIT."
else
  echo "Skipped systemd reload/enable (--no-enable specified)."
fi
