#!/usr/bin/env bash
# Attach a terminal to the QEMU monitor of the running TempleOS VM.
# Use this to control the emulator: `info status`, `system_reset`,
# `screendump /data/shot.ppm`, `savevm`/`loadvm`, `quit`, etc.
# Ctrl-C detaches without killing the VM.
SOCK="${MONITOR_SOCK:-/tmp/qemu-monitor.sock}"
if [ ! -S "$SOCK" ]; then
    echo "QEMU monitor socket not found at $SOCK (is TempleOS running?)" >&2
    exit 1
fi
echo "Connected to QEMU monitor. Type 'help' for commands, Ctrl-C to detach."
exec socat -,raw,echo=0 "unix-connect:${SOCK}"
