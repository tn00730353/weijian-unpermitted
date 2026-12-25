#!/usr/bin/env python3
"""Put our own Mac engine into Godot's macos.zip.

    python3 tools/engine/mac_template.py macos.zip macos_arm64 [macos_x86_64]

The export template holds one file for both kinds of Mac (a universal binary). lipo makes those,
but only on a Mac; the format is a short table in front of the whole files, so it is written here.
"""
import os
import struct
import sys
import zipfile

WHERE = "macos_template.app/Contents/MacOS/godot_macos_release.universal"
ALIGN = 14      # both start on a 16 KiB page


def universal(parts):
    head = [struct.pack(">II", 0xCAFEBABE, len(parts))]
    at, body = 1 << ALIGN, []
    for data in parts:
        magic, cpu, sub = struct.unpack("<III", data[:12])
        assert magic == 0xFEEDFACF, "not a 64-bit Mac program"
        at = (at + (1 << ALIGN) - 1) >> ALIGN << ALIGN
        head.append(struct.pack(">IIIII", cpu, sub, at, len(data), ALIGN))
        body.append((at, data))
        at += len(data)
    out = bytearray(at)
    h = b"".join(head)
    out[:len(h)] = h
    for a, d in body:
        out[a:a + len(d)] = d
    return bytes(out)


def main(target, *programs):
    fat = universal([open(p, "rb").read() for p in programs])
    tmp = target + ".new"
    with zipfile.ZipFile(target) as old, zipfile.ZipFile(tmp, "w", zipfile.ZIP_DEFLATED) as new:
        assert WHERE in old.namelist(), "the template has changed: no " + WHERE
        for i in old.infolist():
            if i.filename.endswith("godot_macos_debug.universal"):
                continue
            new.writestr(i, fat if i.filename == WHERE else old.read(i))
    os.replace(tmp, target)
    print("macos.zip: our engine for %d kinds of Mac, %.0f MB" % (len(programs), len(fat) / 1e6))


main(*sys.argv[1:])
