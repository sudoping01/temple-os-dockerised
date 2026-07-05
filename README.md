# TempleOS in Docker

Run [TempleOS](https://templeos.org) - Terry A. Davis's (Rest In Peace) public-domain operating
system  inside a container, usable from your browser or a VNC client.

TempleOS is a bare-metal x86 OS with its own kernel, so it can't run as a normal
container process. This image runs it inside **QEMU** and bridges the graphical
console to the web via **noVNC**, streams its **PC-speaker audio** to the browser,
and adds a **QEMU-monitor** helper for terminal control plus a **persistent hard
disk** so your work survives restarts.

## Quick start

```bash
docker compose up -d --build      # or: docker build -t templeos . && docker run ...
```

Then open **http://localhost:6080/vnc.html?autoconnect=1** in any browser.

Without compose:

```bash
docker build -t templeos .
docker run -d --name templeos \
  -p 6080:6080 -p 5900:5900 -p 6081:6081 \
  --device /dev/kvm:/dev/kvm \
  -v templeos-data:/data \
  templeos
```

In the browser, click the **🔊 Sound** button (top-right) to hear TempleOS.

> No `/dev/kvm` on your host (e.g. macOS/Windows Docker Desktop)? Drop the
> `--device /dev/kvm` flag  it falls back to software emulation (slower).

## Accessing it

| How | Where |
|-----|-------|
| **Browser (graphical)** | http://localhost:6080/vnc.html?autoconnect=1 |
| **Sound** | click **🔊 Sound** in the browser (streamed over port 6081) |
| **VNC client (graphical)** | `vnc://localhost:5900` |
| **Terminal (VM control)** | `docker exec -it templeos monitor` |
| **Shell in container** | `docker exec -it templeos bash` |

The `monitor` command opens the QEMU monitor  try `info status`,
`system_reset`, `screendump /data/shot.ppm`, `savevm s1` / `loadvm s1`, `quit`.
Ctrl-C detaches without stopping the VM.

## Installing to the persistent disk

On first run the disk is empty, so the container boots the **live CD** and
TempleOS asks *"Install onto hard drive (y or n)?"*  answer **y** and follow
the installer. After it finishes, restart booting from the hard disk:

```bash
docker rm -f templeos
docker run -d --name templeos -p 6080:6080 -p 5900:5900 \
  --device /dev/kvm:/dev/kvm -v templeos-data:/data \
  -e BOOT=c templeos
```

(With compose, uncomment `BOOT: "d"` only when you want the installer again.)
The disk lives in the `templeos-data` volume; delete it to start clean.

## Configuration (environment variables)

| Var | Default | Meaning |
|-----|---------|---------|
| `MEM` | `512` | RAM in MB |
| `DISK_SIZE` | `2G` | persistent disk size (first run only) |
| `BOOT` | auto | `c` = hard disk, `d` = CD installer |
| `WEB_PORT` | `6080` | noVNC port inside the container |
| `AUDIO` | `1` | `1` = stream PC-speaker sound, `0` = silent |
| `AUDIO_PORT` | `6081` | audio WebSocket port |
| `QEMU_EXTRA` |  | extra raw QEMU args (e.g. extra disks) |

## How the audio works

TempleOS uses the PC speaker. QEMU's ALSA output is routed into a FIFO by a
tiny [`asound.conf`](audio/asound.conf) (no PulseAudio/daemon), a small
[Python server](audio/audio_server.py) drains it at real time and streams
s16 mono PCM over a WebSocket, and an [AudioWorklet](audio/pcm-worklet.js)
injected into the noVNC page plays it once you click **🔊 Sound**. Silence is
emitted while the speaker is idle, so beeps and God-songs keep their timing.

## Notes

- TempleOS has no networking stack, so the container needs no outbound network.
- The `TempleOS.ISO` in this folder is baked into the image at build time.
