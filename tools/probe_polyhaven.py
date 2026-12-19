"""List Poly Haven's models (id, categories, tags) that match some words, so manifest picks can be
checked against the real catalogue. Used by the asset-check workflow; prints only."""
import json, sys, urllib.request

WORDS = [a for a in sys.argv[1:] if not a.startswith("--")] or ["shoe", "slipper", "sandal", "lock", "padlock", "door", "handle", "knob", "candle",
                         "incense", "brass", "lantern", "fruit", "food", "apple", "orange", "banana", "bowl",
                         "cup", "plate", "bottle", "bucket", "broom", "basin", "jar", "can", "newspaper", "paper",
                         "umbrella", "bag", "rice", "tea", "kettle", "vase", "statue", "buddha", "shrine", "altar"]

req = urllib.request.Request("https://api.polyhaven.com/assets?t=models", headers={"User-Agent": "asset-probe"})
data = json.loads(urllib.request.urlopen(req, timeout=60).read())
print("models: %d" % len(data))
for aid, a in sorted(data.items()):
    hay = " ".join([aid, a.get("name", "")] + a.get("tags", []) + a.get("categories", [])).lower()
    hits = [w for w in WORDS if w in hay]
    if hits or "--all" in sys.argv:
        print("%-36s %-34s cats=%s tags=%s" % (aid, a.get("name", "")[:34], ",".join(a.get("categories", [])),
                                               ",".join(a.get("tags", [])[:10])))
