
FROM debian:bookworm-slim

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


WORKDIR /templeos
COPY TempleOS.ISO /templeos/TempleOS.ISO
COPY entrypoint.sh /usr/local/bin/entrypoint.sh
COPY monitor.sh /usr/local/bin/monitor
RUN chmod +x /usr/local/bin/entrypoint.sh /usr/local/bin/monitor


COPY audio/asound.conf /etc/asound.conf
COPY audio/audio_server.py /opt/audio_server.py
COPY audio/pcm-worklet.js /usr/share/novnc/pcm-worklet.js
COPY audio/audio.js /usr/share/novnc/audio.js

VOLUME /data

EXPOSE 6080 5900 6081

ENTRYPOINT ["/usr/local/bin/entrypoint.sh"]
