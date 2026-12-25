"""Cut the full game into the packs of the small app (shell/packs.gd fetches them).

    python3 tools/packs.py full.pck build/packs https://github.com/.../releases/download/build-52/

full.pck is what `godot --export-pack "Android"` wrote. The packs:
  core           scripts, scenes, .import files, words: small, changes with every build
  tex, props, sound   the textures, models, sounds that are in the repository
  hd0 ... hd9    the 4K textures and fine models. A file's name alone says which pack it is in, so
                 a pack with nothing new in it keeps its SHA-256 and is not fetched again
  voice_ja ...   the dubbed voices of one language
and packs.json, the list with the size and SHA-256 of every pack and of each 8 MB piece."""
import hashlib
import json
import os
import re
import struct
import sys

API = 1                 # shell/packs.gd's API: raise both when an old app cannot use the new packs
CHUNK = 8 * 1000 * 1000
HD_PACKS = 10
MAGIC = 0x43504447


def read_index(f):
    magic, ver, a, b, c = struct.unpack("<5I", f.read(20))
    assert magic == MAGIC, "not a PCK"
    flags, = struct.unpack("<I", f.read(4))
    base, = struct.unpack("<Q", f.read(8))
    assert not flags & 1, "the index is encrypted"
    if ver >= 3:
        at, = struct.unpack("<Q", f.read(8))
        f.seek(at)
    else:
        f.read(64)
    n, = struct.unpack("<I", f.read(4))
    out = []
    for _ in range(n):
        ln, = struct.unpack("<I", f.read(4))
        path = f.read(ln).rstrip(b"\0").decode("utf-8")
        ofs, size = struct.unpack("<QQ", f.read(16))
        md5 = f.read(16)
        fl, = struct.unpack("<I", f.read(4))
        assert fl == 0, (path, fl)
        out.append((path, base + ofs, size, md5))
    return (ver, a, b, c), out


def write_pack(src, files, engine, out):
    """A PCK of the older layout (2), which every Godot 4 reads: the index, then the files."""
    files = sorted(files)
    index = b""
    at = 0
    where = []
    for path, _, size, md5 in files:
        p = path.encode("utf-8")
        p += b"\0" * (-len(p) % 4)
        index += struct.pack("<I", len(p)) + p + struct.pack("<QQ", at, size) + md5 + struct.pack("<I", 0)
        where.append(at)
        at += size + (-size % 32)
    head = 20 + 4 + 8 + 64 + 4 + len(index)
    base = head + (-head % 32)
    with open(out, "wb") as o:
        o.write(struct.pack("<5I", MAGIC, 2, *engine) + struct.pack("<IQ", 0, base) + b"\0" * 64 + struct.pack("<I", len(files)) + index)
        o.write(b"\0" * (base - head))
        for (path, ofs, size, _), w in zip(files, where):
            if isinstance(ofs, bytes):      # a file made here
                o.write(ofs + b"\0" * (-size % 32))
                continue
            src.seek(ofs)
            left = size
            while left:
                b = src.read(min(left, 1 << 22))
                assert b, path
                o.write(b)
                left -= len(b)
            o.write(b"\0" * (-size % 32))


def main(pck, outdir, base_url):
    os.makedirs(outdir, exist_ok=True)
    with open(pck, "rb") as f:
        (ver, *engine), files = read_index(f)
        files = [(p[6:] if p.startswith("res://") else p, o, s, m) for p, o, s, m in files]
        print("PCK layout", ver, "engine", engine, len(files), "files")
        # .godot/imported/x.ctex -> the folder its original is in, told by the .import file
        home = {}
        for path, ofs, size, _ in files:
            if path.endswith(".import"):
                f.seek(ofs)
                for m in re.findall(r'res://(\.godot/imported/[^"]+)', f.read(size).decode("utf-8")):
                    home[m] = path
        packs = {}
        for e in files:
            path = e[0]
            src = home.get(path, path)
            top = src.split("/")[0]
            if top.startswith("voice_"):
                pid = top
            elif top == "hd":
                # one for all: an index without its files would be worse than none
                pid = "hd%d" % (int(hashlib.md5(src.encode()).hexdigest(), 16) % HD_PACKS)
            elif not path.startswith(".godot/imported/"):
                pid = "core"
            else:
                pid = {"textures": "tex", "assets": "props", "audio": "sound", "voice": "sound"}.get(top, "core")
            packs.setdefault(pid, []).append(e)
        # every picture, model and sound, for a device that cannot list the folders of a pack
        names = "\n".join(sorted(p[:-7] for p, *_ in files if p.endswith(".import"))).encode("utf-8")
        packs.setdefault("core", []).append(("files.txt", names, len(names), hashlib.md5(names).digest()))
        assert len(packs.get("core", [])) > 20, "no game in it"
        out = []
        for pid in sorted(packs):
            name = "pack-%s.pck" % pid
            path = os.path.join(outdir, name)
            write_pack(f, packs[pid], engine, path)
            whole, chunks = hashlib.sha256(), []
            with open(path, "rb") as g:
                while True:
                    b = g.read(CHUNK)
                    if not b:
                        break
                    whole.update(b)
                    chunks.append(hashlib.sha256(b).hexdigest())
            group = "hd" if pid.startswith("hd") else pid if pid.startswith("voice_") else "game"
            out.append({"id": pid, "group": group, "file": name, "size": os.path.getsize(path), "sha": whole.hexdigest(), "chunk": CHUNK, "chunks": chunks})
            print("%-9s %-9s %5d files %8.1f MB" % (pid, group, len(packs[pid]), os.path.getsize(path) / 1e6))
    json.dump({"api": API, "base": base_url, "packs": out}, open(os.path.join(outdir, "packs.json"), "w"))


main(*sys.argv[1:4])
