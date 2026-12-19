#!/usr/bin/env python3
"""Make the HD assets light enough for the browser build (run only in the web export job).

The APK carries the furniture models' textures losslessly and the surface textures as two GPU
formats; a browser has to download all of it before the first frame, so for the web export:
  hd/models/**  images  -> at most 512 px, imported as lossy WebP (small to download)
  hd/tex/*              -> at most 512 px, still GPU-compressed (normal maps stay normal maps)
  assets/** big images  -> at most 1024 px, lossy
Then re-import the project. The same scenes and code load them; only the pixels are fewer.
"""
import glob
import os
import sys

from PIL import Image

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))

LOSSY = """[remap]

importer="texture"
type="CompressedTexture2D"

[params]

compress/mode=1
compress/high_quality=false
compress/lossy_quality={q}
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


def shrink(path, limit):
    im = Image.open(path)
    if max(im.size) <= limit:
        return False
    im.thumbnail((limit, limit), Image.LANCZOS)
    if path.lower().endswith((".jpg", ".jpeg")):
        im.convert("RGB").save(path, quality=88)
    else:
        im.save(path, optimize=True)
    return True


def is_normal(path):
    n = os.path.basename(path).lower()
    return "nor" in n or n.endswith("_n.png") or n.endswith("_n.jpg") or "normal" in n


def main():
    os.chdir(ROOT)
    imgs = lambda pat: [p for ext in ("jpg", "jpeg", "png") for p in glob.glob(pat + "." + ext, recursive=True)]
    n = 0
    for p in imgs("hd/models/**/*"):
        shrink(p, 512)
        text = LOSSY.format(q=0.75, nm=1 if is_normal(p) else 0)
        old = p + ".import"
        if os.path.exists(old):   # keep its uid, which the model's scene refers to
            uid = next((l for l in open(old).read().splitlines() if l.startswith("uid=")), None)
            if uid:
                text = text.replace('type="CompressedTexture2D"\n', 'type="CompressedTexture2D"\n' + uid + "\n", 1)
        with open(old, "w") as f:
            f.write(text)
        n += 1
    for p in imgs("hd/tex/*"):
        shrink(p, 512)        # its .import (GPU-compressed, normal map flagged) is kept
        n += 1
    for p in imgs("assets/**/*"):
        if os.path.getsize(p) < 400_000:
            continue
        shrink(p, 1024)
        imp = p + ".import"
        if os.path.exists(imp):
            s = open(imp).read()
            s = s.replace("compress/mode=0", "compress/mode=1")
            open(imp, "w").write(s)
        n += 1
    print("web_shrink: %d images" % n)


if __name__ == "__main__":
    sys.exit(main())
