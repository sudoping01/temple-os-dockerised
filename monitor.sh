#!/usr/bin/env bash

SOCK="${MONITOR_SOCK:-/tmp/qemu-monitor.sock}"
if [ ! -S "$SOCK" ]; then
    echo "QEMU monitor socket not found at $SOCK (is TempleOS running?)" >&2
    exit 1
fi
echo "Connected to QEMU monitor. Type 'help' for commands, Ctrl-C to detach."
exec socat -,raw,echo=0 "unix-connect:${SOCK}"
