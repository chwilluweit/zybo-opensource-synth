#!/usr/bin/env python3
"""Wandelt synth.txt aus tb_synth in synth.wav (Mono, 16 Bit)."""
import struct, wave
fs = round(100e6 / 2048)
samples = [int(l) for l in open("synth.txt")]
with wave.open("synth.wav", "wb") as w:
    w.setnchannels(1); w.setsampwidth(2); w.setframerate(fs)
    w.writeframes(b"".join(struct.pack("<h", s) for s in samples))
print(f"synth.wav: {len(samples)} Samples, {len(samples)/fs:.2f} s")
