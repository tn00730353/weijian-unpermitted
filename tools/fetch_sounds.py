#!/usr/bin/env python3
"""Fetch real recorded sound effects for the build.

Two sources, both free to ship in a game:
  * Kenney's "Impact Sounds" and "RPG Audio" packs (CC0, studio foley):
    footsteps on concrete and wood, doors, creaks, wood and metal impacts.
  * Wikimedia Commons audio files under CC0, public domain or CC BY
    (field recordings): scooters, dogs, dripping water, wind, a heartbeat,
    mahjong tiles, a fan, a pump, whispering, a spray can, a night street.

Each file is converted with ffmpeg to mono 44.1 kHz, trimmed, faded and
loudness-matched, then written as audio/real/S_<slot>.wav with its Godot
.import file. audio/real/credits.txt lists every file, author and licence.
Anything that can't be fetched is left out: the game then uses the
synthesised sound in audio/ for that slot.

Run in CI only (the files are not kept in the repo):
    python3 tools/fetch_sounds.py
"""
import io, json, os, re, shutil, subprocess, sys, tempfile, urllib.parse, urllib.request, zipfile

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, "audio", "real")
UA = "weijian-build/1.0 (https://github.com/tn00730353/weijian-unpermitted; game build script)"
COMMONS = "https://commons.wikimedia.org/w/api.php"

# slot -> (files in the Kenney packs, loop?, max seconds, target loudness dB)
KENNEY = {
    "impact-sounds": "https://kenney.nl/assets/impact-sounds",
    "rpg-audio": "https://kenney.nl/assets/rpg-audio",
}
KENNEY_SLOTS = {}
for i in range(5):
    KENNEY_SLOTS["Step_Concrete_%d" % i] = (["footstep_concrete_%03d" % i], False, 1.2, -20)
    KENNEY_SLOTS["Step_Wood_%d" % i] = (["footstep_wood_%03d" % i], False, 1.2, -20)
KENNEY_SLOTS.update({
    "Creak": (["creak1", "creak2", "doorOpen_1"], False, 3.0, -18),
    "DoorSlam": (["doorClose_4", "doorClose_2", "doorClose_1"], False, 2.0, -12),
    "Gate": (["impactMetal_heavy_000", "impactMetal_heavy_001"], False, 2.5, -14),
    "Knock": (["impactWood_heavy_000", "impactWood_medium_000"], False, 1.5, -16),
    "Knock2": (["impactWood_heavy_002", "impactWood_medium_002"], False, 1.5, -16),
    "WoodDrop": (["impactWood_light_001", "impactWood_light_002", "impactWood_light_000"], False, 0.8, -16),
    "Thud": (["impactSoft_heavy_000", "impactPunch_heavy_000"], False, 1.5, -14),
    "Click": (["metalClick", "impactTin_medium_000"], False, 0.6, -20),
    "Debris1": (["impactPlank_medium_000", "impactWood_heavy_003"], False, 2.0, -14),
    "Debris2": (["impactMining_000", "impactGeneric_light_000"], False, 2.0, -14),
    "Debris3": (["impactPlate_heavy_000", "impactGlass_heavy_000"], False, 2.0, -16),
})

# slot -> (Commons searches, words the title must hold (any), min s, max s, keep s, loop?, loudness)
COMMONS_SLOTS = {
    "Scooter": (["scooter passing", "moped passing", "motorcycle passing", "motorbike passing"],
                ["scooter", "moped", "motorcycle", "motorbike", "vespa"], 3, 120, 9, False, -16),
    "Dog": (["dog barking", "dogs barking distance", "dog bark"], ["dog", "bark"], 1, 90, 6, False, -18),
    "Drip": (["water dripping", "dripping tap", "water drops"], ["drip", "drop", "tap", "faucet"], 3, 300, 12, True, -24),
    "Wind": (["wind howling", "strong wind", "wind"], ["wind"], 8, 600, 20, True, -22),
    "Heartbeat": (["heartbeat", "heart beat"], ["heart"], 3, 200, 8, True, -14),
    "Mahjong": (["mahjong", "mahjong tiles shuffling", "majiang"], ["mahjong", "majiang", "mah-jong", "麻將"], 3, 600, 14, True, -22),
    "FanHum": (["electric fan", "ceiling fan", "fan noise"], ["fan"], 5, 600, 14, True, -26),
    "Pump": (["water pump", "pump motor", "electric motor hum"], ["pump", "motor"], 4, 600, 12, True, -24),
    "Fluorescent": (["fluorescent light hum", "fluorescent lamp", "electrical hum"], ["fluorescent", "hum", "ballast"], 3, 600, 10, True, -28),
    "Whisper": (["whispering", "whisper"], ["whisper"], 2, 120, 10, True, -20),
    "Spray": (["spray can", "aerosol spray", "spray paint"], ["spray", "aerosol"], 1, 60, 3, False, -16),
    "Ambience": (["night city ambience", "night street ambience", "crickets night", "urban night"],
                 ["night", "cricket", "ambience", "ambient", "street", "city"], 15, 1800, 40, True, -30),
    "Footsteps_Run": (["footsteps running", "running footsteps"], ["footstep", "running", "steps"], 2, 120, 6, False, -16),
    "Scream": (["woman scream", "scream"], ["scream", "shriek"], 1, 30, 4, False, -10),
    "Breath": (["heavy breathing", "breathing"], ["breath"], 2, 120, 8, True, -20),
    "PowerDown": (["power down", "electrical failure", "electric spark"], ["power", "spark", "electric", "short"], 1, 60, 4, False, -14),
    "Phone": (["telephone ringing", "phone ring old"], ["phone", "telephone", "ring"], 3, 120, 10, False, -16),
    "Chant": (["buddhist chanting", "sutra chanting", "monks chanting", "chanting temple"],
              ["chant", "sutra", "buddhist", "monk"], 8, 1200, 30, True, -20),
    "Suona": (["suona", "chinese funeral music", "chinese wedding procession", "sona horn"],
              ["suona", "sona", "funeral", "wedding", "procession"], 4, 600, 12, False, -16),
    "Paper": (["paper rustle", "crumpling paper", "paper rustling"], ["paper"], 1, 60, 3, False, -18),
}
OK_LICENCES = ("cc0", "public domain", "pd", "cc by 4.0", "cc by 3.0", "cc by 2.0", "cc by 2.5", "cc-by")


def get(url, timeout=60):
    req = urllib.request.Request(url, headers={"User-Agent": UA})
    with urllib.request.urlopen(req, timeout=timeout) as r:
        return r.read()


def ffmpeg_to_wav(src_bytes, ext, dst, keep_s, loop, loud):
    with tempfile.TemporaryDirectory() as td:
        src = os.path.join(td, "in" + ext)
        open(src, "wb").write(src_bytes)
        # trim, mono, 44.1k, loudness-match, short fades so cuts never click
        fade_in = 0.4 if loop else 0.005
        fade_out = 0.6 if loop else 0.08
        af = "loudnorm=I=%d:TP=-1.5:LRA=11,afade=t=in:d=%.3f,areverse,afade=t=in:d=%.3f,areverse" % (loud, fade_in, fade_out)
        cmd = ["ffmpeg", "-loglevel", "error", "-y", "-i", src, "-t", str(keep_s), "-ac", "1", "-ar", "44100",
               "-af", af, "-c:a", "pcm_s16le", dst]
        subprocess.run(cmd, check=True)
    d = os.path.getsize(dst)
    if d < 4000:
        os.remove(dst)
        raise ValueError("too short after conversion")


def write_import(path, loop):
    rel = "res://" + os.path.relpath(path, ROOT).replace(os.sep, "/")
    open(path + ".import", "w").write(
        "[remap]\n\nimporter=\"wav\"\ntype=\"AudioStreamWAV\"\n\n[deps]\n\nsource_file=\"%s\"\n\n[params]\n\n"
        "force/8_bit=false\nforce/mono=false\nforce/max_rate=false\nforce/max_rate_hz=44100\n"
        "edit/trim=false\nedit/normalize=false\nedit/loop_mode=%d\nedit/loop_begin=0\nedit/loop_end=-1\n"
        "compress/mode=2\n" % (rel, 2 if loop else 0))


def kenney(credits, index):
    files = {}
    for pack, page in KENNEY.items():
        try:
            html = get(page).decode("utf-8", "replace")
            m = re.search(r'href="(https://kenney\.nl/media/pages/assets/%s/[^"]+?\.zip)"' % re.escape(pack), html)
            if not m:
                m = re.search(r'href="([^"]+%s[^"]*\.zip)"' % re.escape(pack.replace("-", "_")), html)
            if not m:
                print("  ! %s: no download link on the page" % pack)
                continue
            url = urllib.parse.urljoin(page, m.group(1))
            z = zipfile.ZipFile(io.BytesIO(get(url, 180)))
            for n in z.namelist():
                base, ext = os.path.splitext(os.path.basename(n))
                if ext.lower() in (".ogg", ".wav"):
                    files[base] = (z.read(n), ext.lower(), pack)
            print("  %s: %d sounds" % (pack, sum(1 for v in files.values() if v[2] == pack)))
        except Exception as e:
            print("  ! %s: %s" % (pack, e))
    for slot, (names, loop, keep, loud) in KENNEY_SLOTS.items():
        for n in names:
            if n in files:
                data, ext, pack = files[n]
                dst = os.path.join(OUT, "S_%s.wav" % slot)
                try:
                    ffmpeg_to_wav(data, ext, dst, keep, loop, loud)
                except Exception as e:
                    print("  ! %s <- %s: %s" % (slot, n, e))
                    continue
                write_import(dst, loop)
                index[slot] = {"src": "kenney:%s/%s" % (pack, n), "loop": loop}
                credits.append("S_%s: \"%s\" from Kenney %s (kenney.nl), CC0" % (slot, n, pack))
                print("  + %s <- %s/%s" % (slot, pack, n))
                break
        else:
            print("  - %s: not found" % slot)


def commons_search(q):
    params = {
        "action": "query", "format": "json", "generator": "search", "gsrnamespace": "6",
        "gsrsearch": "%s filetype:audio" % q, "gsrlimit": "25", "prop": "imageinfo",
        "iiprop": "url|size|mime|extmetadata", "iiextmetadatafilter": "LicenseShortName|Artist|UsageTerms",
    }
    data = json.loads(get(COMMONS + "?" + urllib.parse.urlencode(params)))
    pages = sorted(data.get("query", {}).get("pages", {}).values(), key=lambda p: p.get("index", 99))
    return pages


def strip_html(s):
    return re.sub(r"<[^>]+>", "", s or "").strip()


def commons(credits, index):
    used = set()
    for slot, (queries, words, mn, mx, keep, loop, loud) in COMMONS_SLOTS.items():
        done = False
        for q in queries:
            if done:
                break
            try:
                pages = commons_search(q)
            except Exception as e:
                print("  ! %s search '%s': %s" % (slot, q, e))
                continue
            for p in pages:
                title = p.get("title", "")
                if title in used:
                    continue
                ii = (p.get("imageinfo") or [{}])[0]
                meta = ii.get("extmetadata", {})
                lic = strip_html(meta.get("LicenseShortName", {}).get("value", ""))
                dur = float(ii.get("duration") or 0)
                low = title.lower()
                if not any(w in low for w in words):
                    continue
                if not lic or not lic.lower().startswith(OK_LICENCES) or "sa" in lic.lower().split():
                    continue
                if "-sa" in lic.lower() or "nc" in lic.lower() or "nd" in lic.lower():
                    continue
                if dur and not (mn <= dur <= mx):
                    continue
                if ii.get("size", 0) > 60_000_000:
                    continue
                url = ii.get("url")
                if not url:
                    continue
                ext = os.path.splitext(urllib.parse.urlparse(url).path)[1].lower() or ".ogg"
                try:
                    data = get(url, 180)
                    dst = os.path.join(OUT, "S_%s.wav" % slot)
                    ffmpeg_to_wav(data, ext, dst, keep, loop, loud)
                except Exception as e:
                    print("  ! %s <- %s: %s" % (slot, title, e))
                    continue
                write_import(dst, loop)
                artist = strip_html(meta.get("Artist", {}).get("value", "")) or "unknown"
                page = "https://commons.wikimedia.org/wiki/" + urllib.parse.quote(title.replace(" ", "_"))
                index[slot] = {"src": page, "loop": loop, "licence": lic}
                credits.append("S_%s: %s by %s, %s, %s" % (slot, title[5:], artist, lic, page))
                used.add(title)
                print("  + %s <- %s (%.0fs, %s)" % (slot, title[5:], dur, lic))
                done = True
                break
        if not done:
            print("  - %s: nothing suitable, keeping the synthesised sound" % slot)


def main():
    if shutil.which("ffmpeg") is None:
        print("ffmpeg is missing; keeping the synthesised sounds")
        return 0
    shutil.rmtree(OUT, ignore_errors=True)
    os.makedirs(OUT)
    credits, index = [], {}
    print("Kenney packs:")
    kenney(credits, index)
    print("Wikimedia Commons:")
    commons(credits, index)
    open(os.path.join(OUT, "credits.txt"), "w").write(
        "Recorded sound effects in 違建 UNPERMITTED\n\n" + "\n".join(credits) + "\n")
    json.dump(index, open(os.path.join(OUT, "index.json"), "w"), ensure_ascii=False, indent=1)
    print("%d real sounds" % len(index))
    return 0


if __name__ == "__main__":
    sys.exit(main())
