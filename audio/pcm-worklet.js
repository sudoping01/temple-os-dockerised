// AudioWorklet that plays a live stream of s16 mono PCM pushed from the main
// thread. The AudioContext is created at the same sample rate the bytes are
// encoded at, so no resampling is needed here.
class PCMPlayer extends AudioWorkletProcessor {
  constructor() {
    super();
    this.buf = new Float32Array(0);
    this.pos = 0;
    this.port.onmessage = (e) => {
      const incoming = e.data; // Int16Array
      const left = this.buf.length - this.pos;
      const merged = new Float32Array(left + incoming.length);
      merged.set(this.buf.subarray(this.pos), 0);
      for (let i = 0; i < incoming.length; i++) merged[left + i] = incoming[i] / 32768;
      this.buf = merged;
      this.pos = 0;
      // Cap latency: never hold more than ~0.5s of audio.
      const maxLen = Math.floor(sampleRate * 0.5);
      if (this.buf.length - this.pos > maxLen) this.pos = this.buf.length - maxLen;
    };
  }
  process(inputs, outputs) {
    const out = outputs[0][0];
    for (let i = 0; i < out.length; i++) {
      out[i] = this.pos < this.buf.length ? this.buf[this.pos++] : 0;
    }
    return true;
  }
}
registerProcessor("pcm-player", PCMPlayer);
