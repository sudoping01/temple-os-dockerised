# TempleOS in a container.
#
# TempleOS is a bare-metal x86 operating system with its own kernel, so it
# cannot run as a native container process. Instead we run it inside QEMU and
# ship a noVNC web bridge so the graphical console is usable from a browser,
# plus a raw VNC port and a QEMU-monitor helper for terminal control.
FROM debian:bookworm-slim

# qemu-system-x86 : the emulator that boots TempleOS
# novnc/websockify: serve the VNC display over HTTP to any browser
# socat           : bridge a shell to the QEMU monitor socket
# python3-aiohttp : streams QEMU's PC-speaker audio to the browser
# procps          : small runtime conveniences
RUN apt-get update \
    && apt-get install -y --no-install-recommends \
        qemu-system-x86 \
        qemu-utils \
        novnc \
        websockify \
        socat \
        python3 \
        python3-aiohttp \
        procps \
    && rm -rf /var/lib/apt/lists/*

# The immutable install media lives in the image; the writable hard disk
# lives on a volume (/data) so TempleOS installs and saved files survive.
WORKDIR /templeos
COPY TempleOS.ISO /templeos/TempleOS.ISO
COPY entrypoint.sh /usr/local/bin/entrypoint.sh
COPY monitor.sh /usr/local/bin/monitor
RUN chmod +x /usr/local/bin/entrypoint.sh /usr/local/bin/monitor

# Audio pipeline: ALSA routes QEMU's sound to a FIFO, a Python server streams
# it, and two client files are dropped into the noVNC web root.
COPY audio/asound.conf /etc/asound.conf
COPY audio/audio_server.py /opt/audio_server.py
COPY audio/pcm-worklet.js /usr/share/novnc/pcm-worklet.js
COPY audio/audio.js /usr/share/novnc/audio.js

VOLUME /data

# 6080 = noVNC web UI (open in a browser)
# 5900 = raw VNC (connect with any VNC client)
# 6081 = PC-speaker audio WebSocket stream
EXPOSE 6080 5900 6081

ENTRYPOINT ["/usr/local/bin/entrypoint.sh"]
