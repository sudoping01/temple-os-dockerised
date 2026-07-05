// Injected into noVNC's vnc.html. Adds a floating button that streams
// TempleOS's PC-speaker audio from the container into this page.
// Browser autoplay rules require a user gesture, hence the button.
(function () {
  var RATE = 22050; // must match the QEMU audiodev rate in entrypoint.sh
  var btn = document.createElement("button");
  btn.textContent = "🔊 Sound";
  btn.style.cssText =
    "position:fixed;top:6px;right:6px;z-index:99999;padding:6px 12px;" +
    "font:14px sans-serif;background:#333;color:#fff;border:1px solid #666;" +
    "border-radius:4px;cursor:pointer;opacity:.85";
  function ready() { document.body.appendChild(btn); }
  if (document.body) ready(); else addEventListener("DOMContentLoaded", ready);

  var ctx, node, ws, on = false;
  btn.onclick = async function () {
    if (on) {
      if (ws) ws.close();
      if (ctx) await ctx.suspend();
      on = false; btn.textContent = "🔊 Sound"; btn.style.background = "#333";
      return;
    }
    ctx = new AudioContext({ sampleRate: RATE });
    await ctx.resume();
    await ctx.audioWorklet.addModule("pcm-worklet.js");
    node = new AudioWorkletNode(ctx, "pcm-player");
    node.connect(ctx.destination);
    var port = window.TEMPLEOS_AUDIO_PORT || 6081;
    ws = new WebSocket("ws://" + location.hostname + ":" + port + "/audio");
    ws.binaryType = "arraybuffer";
    ws.onmessage = function (ev) { node.port.postMessage(new Int16Array(ev.data)); };
    ws.onclose = function () { if (on) btn.textContent = "🔊 reconnect"; };
    on = true; btn.textContent = "🔇 Mute"; btn.style.background = "#2a7";
  };
})();
