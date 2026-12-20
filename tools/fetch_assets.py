#!/usr/bin/env python3
"""Fetch free CC0 textures and models from Poly Haven for the high-detail scene.

Runs at build time (GitHub Actions). Nothing it downloads is kept in the repo.

    python3 tools/fetch_assets.py --tex 2k --model 1k

Reads assets/manifest.json, tries each slot's Poly Haven ids in order, and writes:
    hd/tex/<base>_D.jpg, _N.jpg, _R.jpg   (+ .import files so Godot treats _N as a normal map)
    hd/models/<Name>/<Name>.gltf          (+ the files it refers to)
    hd/index.json                         (what was found; the game reads this)
Anything missing is simply skipped: the game falls back to its own textures and furniture.
"""
import argparse
import json
import os
import shutil
import sys
import time
import urllib.error
import urllib.request

API = "https://api.polyhaven.com/files/"
UA = "weijian-build/1.0 (+https://github.com/tn00730353/weijian-unpermitted)"
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
HD = os.path.join(ROOT, "hd")

IMPORT_PARAMS = """[params]

compress/mode=2
compress/high_quality={hq}
compress/lossy_quality=0.7
compress/uastc_level=0
compress/rdo_quality_loss=0.0
compress/hdr_compression=1
compress/normal_map={nm}
compress/channel_pack=0
mipmaps/generate=true
mipmaps/limit=-1
roughness/mode=0
roughness/src_normal=""
process/channel_remap/red=0
process/channel_remap/green=1
process/channel_remap/blue=2
process/channel_remap/alpha=3
process/fix_alpha_border=true
process/premult_alpha=false
process/normal_map_invert_y=false
process/hdr_as_srgb=false
process/hdr_clamp_exposure=false
process/size_limit=0
detect_3d/compress_to=0
"""


def get(url, tries=4):
    for i in range(tries):
        try:
            req = urllib.request.Request(url, headers={"User-Agent": UA})
            with urllib.request.urlopen(req, timeout=120) as r:
                return r.read()
        except urllib.error.HTTPError as e:
            if e.code == 404:
                return None
            err = e
        except Exception as e:  # network hiccup
            err = e
        time.sleep(2 + 3 * i)
    print("  ! failed", url, err)
    return None


def info(asset_id):
    data = get(API + asset_id)
    if not data:
        return None
    try:
        return json.loads(data)
    except ValueError:
        return None


def pick(res_map, want):
    """Pick the wanted resolution, or the nearest smaller one, or anything."""
    order = ["8k", "4k", "2k", "1k"]
    if want in res_map:
        return res_map[want]
    start = order.index(want) if want in order else 2
    for r in order[start:] + order[:start][::-1]:
        if r in res_map:
            return res_map[r]
    return next(iter(res_map.values()), None)


def save(path, data):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path, "wb") as f:
        f.write(data)


def write_import(path, normal, hq=False):
    with open(path + ".import", "w") as f:
        f.write('[remap]\n\nimporter="texture"\ntype="CompressedTexture2D"\n\n')
        f.write(IMPORT_PARAMS.format(nm=1 if normal else 0, hq="true" if hq else "false"))


def model_imports(folder):
    """The models' own textures: GPU-compressed at high quality (ASTC 4x4 on phones, BPTC on
    computers) with mipmaps. Left to the defaults they were imported lossless and uncompressed,
    about 2.8 GB of video memory for the furniture alone, more than a phone can spare."""
    for dirpath, _dirs, files in os.walk(folder):
        for fn in files:
            if fn.lower().endswith((".jpg", ".jpeg", ".png")):
                write_import(os.path.join(dirpath, fn), "_nor" in fn.lower(), hq=True)


def fetch_texture(base, slot, res):
    maps = {"_D": ["Diffuse", "diff"], "_N": ["nor_gl"], "_R": ["Rough", "rough"]}
    for asset_id in slot["try"]:
        files = info(asset_id)
        if not files:
            continue
        got = {}
        for suffix, keys in maps.items():
            entry = next((files[k] for k in keys if k in files), None)
            if not entry:
                break
            r = pick(entry, res)
            f = r.get("jpg") or r.get("png") if r else None
            if not f:
                break
            data = get(f["url"])
            if not data:
                break
            ext = ".jpg" if "jpg" in r else ".png"
            got[suffix] = (data, ext)
        if len(got) < 3:
            print("  - %s: %s incomplete" % (base, asset_id))
            continue
        out = {}
        for suffix, (data, ext) in got.items():
            p = os.path.join(HD, "tex", base + suffix + ext)
            save(p, data)
            write_import(p, suffix == "_N")
            out[suffix] = "res://hd/tex/" + base + suffix + ext
        print("  + %s <- %s (%s)" % (base, asset_id, res))
        return {"id": asset_id, "tile": slot.get("tile", 1.0), "tint": slot.get("tint", [1, 1, 1]), "files": out}
    print("  x %s: nothing found" % base)
    return None


def fetch_model(name, slot, res):
    for asset_id in slot["try"]:
        files = info(asset_id)
        if not files or "gltf" not in files:
            continue
        r = pick(files["gltf"], res)
        g = r.get("gltf") if r else None
        if not g:
            continue
        folder = os.path.join(HD, "models", name)
        shutil.rmtree(folder, ignore_errors=True)
        main = get(g["url"])
        if not main:
            continue
        ok = True
        for rel, inc in (g.get("include") or {}).items():
            if ".." in rel.split("/") or rel.startswith("/"):
                ok = False
                break
            data = get(inc["url"])
            if not data:
                ok = False
                break
            save(os.path.join(folder, rel), data)
        if not ok:
            shutil.rmtree(folder, ignore_errors=True)
            continue
        save(os.path.join(folder, name + ".gltf"), main)
        model_imports(folder)
        print("  + %s <- %s (%s)" % (name, asset_id, res))
        return {"id": asset_id, "file": "res://hd/models/%s/%s.gltf" % (name, name)}
    print("  x %s: nothing found" % name)
    return None


def main():
    if "--imports-only" in sys.argv:
        model_imports(os.path.join(HD, "models"))
        return
    ap = argparse.ArgumentParser()
    ap.add_argument("--tex", default="2k")
    ap.add_argument("--model", default="1k")
    a = ap.parse_args()
    man = json.load(open(os.path.join(ROOT, "assets", "manifest.json"), encoding="utf-8"))
    shutil.rmtree(HD, ignore_errors=True)
    os.makedirs(HD)
    index = {"source": "Poly Haven (CC0)", "tex_res": a.tex, "model_res": a.model, "textures": {}, "models": {}}
    print("textures:")
    for base, slot in man["textures"].items():
        t = fetch_texture(base, slot, a.tex)
        if t:
            index["textures"][base] = t
    print("models:")
    for name, slot in man["models"].items():
        m = fetch_model(name, slot, a.model)
        if m:
            index["models"][name] = m
    with open(os.path.join(HD, "index.json"), "w", encoding="utf-8") as f:
        json.dump(index, f, ensure_ascii=False, indent=1)
    total = sum(os.path.getsize(os.path.join(d, x)) for d, _, fs in os.walk(HD) for x in fs)
    print("%d textures, %d models, %.0f MB" % (len(index["textures"]), len(index["models"]), total / 1e6))
    return 0


if __name__ == "__main__":
    sys.exit(main())
