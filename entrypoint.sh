#!/usr/bin/env bash
# Boot TempleOS in QEMU and expose it graphically (browser + VNC) and for
# terminal control (QEMU monitor). Tunable via environment variables.
set -euo pipefail

# ---- Configuration (override with -e on `docker run`) -----------------------
MEM="${MEM:-512}"                       # RAM in MB (TempleOS wants >=512)
DISK_SIZE="${DISK_SIZE:-2G}"            # size of the persistent hard disk
DATA_DIR="${DATA_DIR:-/data}"          # where the hard disk is stored (volume)
DISK="${DATA_DIR}/templeos.qcow2"       # the persistent hard disk image
ISO="${ISO:-/templeos/TempleOS.ISO}"    # install media
BOOT="${BOOT:-c}"                       # c=boot hard disk, d=boot CD (installer)
WEB_PORT="${WEB_PORT:-6080}"           # noVNC web port (in-container)
VNC_DISPLAY="${VNC_DISPLAY:-0}"        # VNC display N -> TCP 5900+N
AUDIO_PORT="${AUDIO_PORT:-6081}"       # PC-speaker audio WebSocket port
AUDIO="${AUDIO:-1}"                     # 1=stream sound to browser, 0=silent
QEMU_EXTRA="${QEMU_EXTRA:-}"           # any extra raw QEMU args you want
MONITOR_SOCK="/tmp/qemu-monitor.sock"
PCSPK_FIFO="/tmp/pcspk.fifo"

# ---- Persistent hard disk ---------------------------------------------------
mkdir -p "$DATA_DIR"
if [ ! -f "$DISK" ]; then
    echo "[templeos] creating ${DISK_SIZE} persistent disk at ${DISK}"
    qemu-img create -f qcow2 "$DISK" "$DISK_SIZE" >/dev/null
    # No OS installed yet: boot the CD so you can run TempleOS's installer.
    BOOT="d"
    echo "[templeos] fresh disk -> booting the CD installer."
    echo "[templeos] Inside TempleOS run the installer, then restart with BOOT=c."
fi

# ---- KVM acceleration if the host exposes /dev/kvm --------------------------
ACCEL=()
if [ -e /dev/kvm ] && [ -w /dev/kvm ]; then
    echo "[templeos] /dev/kvm present -> using KVM acceleration"
    ACCEL=(-enable-kvm -cpu host)
else
    echo "[templeos] no writable /dev/kvm -> software emulation (slower)"
    echo "[templeos] tip: run with '--device /dev/kvm' for full speed"
    ACCEL=(-cpu qemu64)
fi

# ---- noVNC: bridge the VNC display to a browser over HTTP -------------------
VNC_PORT=$((5900 + VNC_DISPLAY))
NOVNC_WEB=/usr/share/novnc
# Debian ships vnc.html; give the site a friendly root that autoconnects.
if [ -f "$NOVNC_WEB/vnc.html" ] && [ ! -e "$NOVNC_WEB/index.html" ]; then
    ln -sf vnc.html "$NOVNC_WEB/index.html" 2>/dev/null || true
fi
echo "[templeos] starting noVNC on :${WEB_PORT} -> VNC :${VNC_PORT}"
websockify --web "$NOVNC_WEB" "$WEB_PORT" "localhost:${VNC_PORT}" \
    >/tmp/websockify.log 2>&1 &

# ---- PC-speaker audio: FIFO -> Python -> browser WebSocket ------------------
AUDIODEV=(-audiodev none,id=snd)   # default: silent
if [ "$AUDIO" = "1" ]; then
    [ -p "$PCSPK_FIFO" ] || { rm -f "$PCSPK_FIFO"; mkfifo "$PCSPK_FIFO"; }
    # Inject the audio client into the noVNC page once (idempotent).
    if ! grep -q 'audio.js' "$NOVNC_WEB/vnc.html" 2>/dev/null; then
        sed -i "s#</body>#<script>window.TEMPLEOS_AUDIO_PORT=${AUDIO_PORT};</script><script src=\"audio.js\"></script></body>#" \
            "$NOVNC_WEB/vnc.html" || true
    fi
    echo "[templeos] starting audio stream on :${AUDIO_PORT}"
    PCSPK_FIFO="$PCSPK_FIFO" AUDIO_PORT="$AUDIO_PORT" \
        python3 /opt/audio_server.py >/tmp/audio.log 2>&1 &
    # ALSA (see /etc/asound.conf) mirrors this device into the FIFO.
    # buffer-length/timer-period cap how far ahead QEMU writes so the stream
    # stays real-time-paced instead of flooding the null slave's huge buffer.
    AUDIODEV=(-audiodev alsa,id=snd,timer-period=10000,out.frequency=22050,out.channels=1,out.format=s16,out.buffer-length=100000,out.period-length=25000)
fi

echo "[templeos] ------------------------------------------------------------"
echo "[templeos]  Graphical (browser): http://localhost:${WEB_PORT}/vnc.html?autoconnect=1"
echo "[templeos]  Graphical (VNC):     vnc://localhost:${VNC_PORT}"
echo "[templeos]  Sound:               $([ "$AUDIO" = 1 ] && echo "streamed -> click '🔊 Sound' in the browser" || echo 'disabled (AUDIO=0)')"
echo "[templeos]  Terminal (monitor):  docker exec -it <container> monitor"
echo "[templeos]  Booting from: $([ "$BOOT" = d ] && echo 'CD (installer)' || echo 'hard disk')"
echo "[templeos] ------------------------------------------------------------"

# ---- Boot TempleOS ----------------------------------------------------------
# -vnc :N            graphical console over VNC (picked up by noVNC above)
# -monitor unix:...  QEMU control channel reachable via the `monitor` helper
# QEMU runs in the foreground as PID 1's child so the container lives with it.
exec qemu-system-x86_64 \
    "${ACCEL[@]}" \
    -m "$MEM" \
    -drive file="$DISK",format=qcow2,if=ide \
    -cdrom "$ISO" \
    -boot "$BOOT" \
    -vga std \
    -rtc base=localtime \
    "${AUDIODEV[@]}" \
    -machine pcspk-audiodev=snd \
    -vnc ":${VNC_DISPLAY}" \
    -monitor "unix:${MONITOR_SOCK},server,nowait" \
    -name "TempleOS" \
    ${QEMU_EXTRA}
