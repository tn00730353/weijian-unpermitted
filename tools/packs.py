"""Cut the full game into the packs of the small app (shell/packs.gd fetches them).

    python3 tools/packs.py full.pck build/packs https://github.com/.../releases/download/build-52/

full.pck is what `godot --export-pack "Android"` wrote. The packs:
  core           scripts, scenes, .import files, words: small, changes with every build
  tex, props, sound   the textures, models, sounds that are in the repository
  hd0 ... hd9    the 4K textures and fine models. A file's name alone says which pack it is in, so
                 a pack with nothing new in it keeps its SHA-256 and is not fetched again
  voice_ja ...   the dubbed voices of one language
and packs.json, the list with the size and SHA-256 of every pack and of each 8 MB piece.

Scripts, scenes, words and voices are encrypted in full.pck and stay so; the list of files at the
head of each pack is encrypted here. The key is GODOT_SCRIPT_ENCRYPTION_KEY (64 hex digits), the
one the export templates were built with; without it everything uses the stock engine's key of
zeros, which protects nothing and is only for trying things out."""
import hashlib
import io
import json
import os
import re
import struct
import sys

from cryptography.hazmat.primitives.ciphers import Cipher, algorithms
try:
    from cryptography.hazmat.decrepit.ciphers.modes import CFB
except ImportError:
    from cryptography.hazmat.primitives.ciphers.modes import CFB

API = 2                 # shell/packs.gd's API: raise both when an old app cannot use the new packs
CHUNK = 8 * 1000 * 1000
HD_PACKS = 10
MAGIC = 0x43504447
KEY = bytes.fromhex(os.environ.get("GODOT_SCRIPT_ENCRYPTION_KEY") or "0" * 64)
assert len(KEY) == 32
LOCKED = 1              # the flag, of a file and of a pack's index


def lock(data):
    """As Godot's FileAccessEncrypted writes it: MD5, length, IV, then AES-256-CFB in whole blocks.
    The IV comes from the content, so the same pack comes out the same byte for byte."""
    iv = hashlib.sha256(KEY + data).digest()[:16]
    e = Cipher(algorithms.AES(KEY), CFB(iv)).encryptor()
    return hashlib.md5(data).digest() + struct.pack("<Q", len(data)) + iv + e.update(data + b"\0" * (-len(data) % 16)) + e.finalize()


def locked_size(n):
    return 40 + n + (-n % 16)


def unlock(f, n=None):
    """What the locked file at this place of f holds (n: its length, when it is known)."""
    md5 = f.read(16)
    size, = struct.unpack("<Q", f.read(8))
    assert n in (None, size), "not the length it should be"
    iv = f.read(16)
    d = Cipher(algorithms.AES(KEY), CFB(iv)).decryptor()
    data = (d.update(f.read(size + (-size % 16))) + d.finalize())[:size]
    assert hashlib.md5(data).digest() == md5, "the key does not fit"
    return data


def read_index(f):
    magic, ver, a, b, c = struct.unpack("<5I", f.read(20))
    assert magic == MAGIC, "not a PCK"
    flags, = struct.unpack("<I", f.read(4))
    base, = struct.unpack("<Q", f.read(8))
    if ver >= 3:
        at, = struct.unpack("<Q", f.read(8))
        f.seek(at)
    else:
        f.read(64)
    n, = struct.unpack("<I", f.read(4))
    if flags & LOCKED:
        f = io.BytesIO(unlock(f))
    out = []
    for _ in range(n):
        ln, = struct.unpack("<I", f.read(4))
        path = f.read(ln).rstrip(b"\0").decode("utf-8")
        ofs, size = struct.unpack("<QQ", f.read(16))
        md5 = f.read(16)
        fl, = struct.unpack("<I", f.read(4))
        assert fl in (0, LOCKED), (path, fl)
        out.append((path, base + ofs, size, md5, fl))
    return (ver, a, b, c), out


def write_pack(src, files, engine, out):
    """A PCK of the older layout (2), which every Godot 4 reads: the locked index, then the files."""
    files = sorted(files)
    index = b""
    at = 0
    where = []
    for path, _, size, md5, fl in files:
        p = path.encode("utf-8")
        p += b"\0" * (-len(p) % 4)
        index += struct.pack("<I", len(p)) + p + struct.pack("<QQ", at, size) + md5 + struct.pack("<I", fl)
        where.append(at)
        n = locked_size(size) if fl else size
        at += n + (-n % 32)
    index = lock(index)
    head = 20 + 4 + 8 + 64 + 4 + len(index)
    base = head + (-head % 32)
    with open(out, "wb") as o:
        o.write(struct.pack("<5I", MAGIC, 2, *engine) + struct.pack("<IQ", LOCKED, base) + b"\0" * 64 + struct.pack("<I", len(files)) + index)
        o.write(b"\0" * (base - head))
        for (path, ofs, size, _, fl), w in zip(files, where):
            size = locked_size(size) if fl else size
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
        files = [(p[6:] if p.startswith("res://") else p, *e) for p, *e in files]
        assert any(e[4] for e in files if e[0].endswith(".gdc")), "the scripts are not locked"
        assert not [e[0] for e in files if not e[4] and re.search(r"\.(gdc?|tscn|json|txt|cfg|gdshader|remap|binary)$", e[0])], "something is left open"
        print("PCK layout", ver, "engine", engine, len(files), "files")
        # .godot/imported/x.ctex -> the folder its original is in, told by the .import file
        home = {}
        for path, ofs, size, _, fl in files:
            if path.endswith(".import"):
                f.seek(ofs)
                text = unlock(f, size) if fl else f.read(size)
                for m in re.findall(r'res://(\.godot/imported/[^"]+)', text.decode("utf-8")):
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
        packs.setdefault("core", []).append(("files.txt", lock(names), len(names), hashlib.md5(names).digest(), LOCKED))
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
