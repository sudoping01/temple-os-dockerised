#!/usr/bin/env python3
"""Stream QEMU's PC-speaker audio (captured into a FIFO by the ALSA file
plugin) to browsers over a WebSocket. Payload is raw little-endian s16 mono
at the rate QEMU is configured for (see entrypoint.sh: 22050 Hz)."""
import asyncio
import fcntl
import os
import threading
import time

from aiohttp import web, WSMsgType

FIFO = os.environ.get("PCSPK_FIFO", "/tmp/pcspk.fifo")
PORT = int(os.environ.get("AUDIO_PORT", "6081"))
RATE = int(os.environ.get("AUDIO_RATE", "22050"))
BYTES_PER_SEC = RATE * 2   # s16 mono
CHUNK = 1024               # bytes emitted per tick (~23 ms of audio)
F_SETPIPE_SZ = 1031        # fcntl op number on Linux
SILENCE = b"\x00" * CHUNK

clients = set()          # connected browser WebSockets
_loop = None             # asyncio loop, shared with the reader thread


def _broadcast(data: bytes):
    """Fan a FIFO chunk out to every connected browser (runs on the loop)."""
    for ws in list(clients):
        if not ws.closed:
            _loop.create_task(ws.send_bytes(data))


def _open_fifo():
    """Open the FIFO non-blocking and shrink its kernel buffer so a burst of
    tone can't queue up a long tail. Returns an fd, or None if not ready."""
    try:
        fd = os.open(FIFO, os.O_RDONLY | os.O_NONBLOCK)
    except (FileNotFoundError, OSError):
        return None
    try:
        fcntl.fcntl(fd, F_SETPIPE_SZ, 4096)  # 1 page; best effort
    except OSError:
        pass
    return fd


def _reader_thread():
    """Emit a continuous real-time PCM stream, reading at most one CHUNK per
    tick. Why this shape:
      * The ALSA `null` slave has no clock, so QEMU writes tone far faster
        than real time. Reading only CHUNK/tick keeps the (tiny) pipe full,
        which back-pressures QEMU into real-time pace.
      * pcspk writes samples *only while the speaker is on*, so gaps between
        beeps produce no bytes. We pad every shortfall with silence, which
        reconstructs the real timing instead of concatenating the tones."""
    tick = CHUNK / BYTES_PER_SEC
    fd = None
    next_t = time.monotonic()
    while True:
        if fd is None:
            fd = _open_fifo()
            if fd is None:
                time.sleep(0.2)
                continue
        try:
            data = os.read(fd, CHUNK)   # b'' when no writer; EAGAIN when idle
        except BlockingIOError:
            data = b""
        if len(data) < CHUNK:           # pad gaps/idle with silence
            data = data + SILENCE[len(data):]
        if clients:
            _loop.call_soon_threadsafe(_broadcast, data)
        next_t += tick
        dt = next_t - time.monotonic()
        if dt > 0:
            time.sleep(dt)
        elif dt < -0.5:
            next_t = time.monotonic()   # fell behind; resync


async def audio_ws(request):
    ws = web.WebSocketResponse()
    await ws.prepare(request)
    clients.add(ws)
    try:
        async for msg in ws:         # we don't expect inbound data; just keep alive
            if msg.type == WSMsgType.ERROR:
                break
    finally:
        clients.discard(ws)
    return ws


async def health(request):
    return web.Response(text=f"templeos audio: {len(clients)} listener(s)\n")


async def on_startup(app):
    global _loop
    _loop = asyncio.get_running_loop()
    threading.Thread(target=_reader_thread, daemon=True).start()


def main():
    app = web.Application()
    app.router.add_get("/", health)
    app.router.add_get("/audio", audio_ws)
    app.on_startup.append(on_startup)
    web.run_app(app, host="0.0.0.0", port=PORT, print=None)


if __name__ == "__main__":
    main()
