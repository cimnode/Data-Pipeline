#!/bin/sh
set -eu

PIPELINE_ROOT="/opt/pipeline"

mkdir -p "$PIPELINE_ROOT/bin"
mkdir -p "$PIPELINE_ROOT/00001/inbox" "$PIPELINE_ROOT/00001/proc" "$PIPELINE_ROOT/00001/debug"
mkdir -p "$PIPELINE_ROOT/00002/inbox" "$PIPELINE_ROOT/00002/proc" "$PIPELINE_ROOT/00002/debug"

install -m 0755 runner.sh "$PIPELINE_ROOT/bin/runner.sh"
install -m 0644 pipeline-00001.path /etc/systemd/system/pipeline-00001.path
install -m 0644 pipeline-00001.service /etc/systemd/system/pipeline-00001.service

systemctl daemon-reload
systemctl enable --now pipeline-00001.path

echo "Pipeline initialized and pipeline-00001.path started."
