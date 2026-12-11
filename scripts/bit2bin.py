#!/usr/bin/env python3
"""Wandelt eine Xilinx-.bit-Datei in das .bin-Format um, das der
Linux-FPGA-Manager für den Zynq erwartet: ohne .bit-Header und mit
byteweise vertauschten 32-Bit-Wörtern.

Aufruf: bit2bin.py eingabe.bit ausgabe.bin
"""
import sys

SYNC = bytes.fromhex("aa995566")


def main() -> int:
    if len(sys.argv) != 3:
        print(__doc__, file=sys.stderr)
        return 1
    data = open(sys.argv[1], "rb").read()
    sync = data.find(SYNC)
    if sync < 0:
        print("Fehler: kein Sync-Wort AA995566 gefunden", file=sys.stderr)
        return 1
    # Ab den Dummy-/Bus-Width-Wörtern vor dem Sync-Wort übernehmen,
    # rückwärts zum nächsten 0xFFFFFFFF-Block gehen.
    start = sync
    while start >= 4 and data[start - 4:start] in (b"\xff\xff\xff\xff",
                                                     b"\x00\x00\x00\xbb",
                                                     b"\x11\x22\x00\x44"):
        start -= 4
    body = data[start:]
    body += b"\x00" * (-len(body) % 4)
    out = bytearray(len(body))
    out[0::4], out[1::4], out[2::4], out[3::4] = body[3::4], body[2::4], body[1::4], body[0::4]
    open(sys.argv[2], "wb").write(out)
    if out.find(bytes.fromhex("665599aa")) < 0:
        print("Fehler: Sync-Wort fehlt nach dem Tauschen", file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
