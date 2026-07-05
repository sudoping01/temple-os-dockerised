#!/usr/bin/env python3
"""Stream QEMU's PC-speaker audio (captured into a FIFO by the ALSA file
plugin) to browsers over a WebSocket. Payload is raw little-endian s16 mono
at the rate QEMU is configured for (see entrypoint.sh: 22050 Hz)."""
import asyncio
import os
import threading
import time

from aiohttp import web, WSMsgType

FIFO = os.environ.get("PCSPK_FIFO", "/tmp/pcspk.fifo")
PORT = int(os.environ.get("AUDIO_PORT", "6081"))

clients = set()          # connected browser WebSockets
_loop = None             # asyncio loop, shared with the reader thread


def _broadcast(data: bytes):
    """Fan a FIFO chunk out to every connected browser (runs on the loop)."""
    for ws in list(clients):
        if not ws.closed:
            _loop.create_task(ws.send_bytes(data))


def _reader_thread():
    """Blocking FIFO reader. QEMU may open/close the write end per sound, so
    we reopen on EOF. open('rb') blocks until QEMU opens the write side,
    which is exactly the rendezvous we want."""
    while True:
        try:
            f = open(FIFO, "rb", buffering=0)
        except FileNotFoundError:
            time.sleep(0.5)
            continue
        while True:
            data = f.read(4096)      # blocks; b'' when QEMU closes the write end
            if not data:
                break
            if clients:
                _loop.call_soon_threadsafe(_broadcast, data)
        f.close()
        time.sleep(0.1)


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
