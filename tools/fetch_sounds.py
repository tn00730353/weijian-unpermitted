#!/usr/bin/env python3
"""Fetch real recorded sound effects for the build. Every sound in the game is a recording.

Sources, all free to ship in a game:
  * BigSoundBank (bigsoundbank.com, Joseph Sardin), CC0 field and foley recordings:
    footsteps on concrete, stone stairs and parquet, apartment doors, metal gates,
    knocks, switches, falls, water drops, wind, a fan, a pump, a neon hum, radio
    static, a landline, paper, breathing, a heartbeat, a scooter, dogs, a night street.
  * Wikimedia Commons audio under CC0, public domain, CC BY or CC BY-SA, for the
    things only people in Asia record: mahjong, a suona, temple chanting, a temple
    bell, a Taiwanese garbage truck's tune.

Long footstep recordings are cut into single steps at their onsets, so each step in
the game is one real footfall. Every file is converted with ffmpeg to mono 44.1 kHz,
trimmed, faded and loudness-matched, then written as audio/real/S_<slot>.wav with
its Godot .import file (uncompressed). audio/real/credits.txt lists every source.

    python3 tools/fetch_sounds.py            # fetch everything
    python3 tools/fetch_sounds.py --strict   # also fail if any game sound is missing

Run in CI only (the files are not kept in the repo).
"""
import argparse, io, json, os, re, shutil, subprocess, sys, tempfile, urllib.parse, urllib.request

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, "audio", "real")
UA = "weijian-build/1.0 (https://github.com/tn00730353/weijian-unpermitted; game build script)"
COMMONS = "https://commons.wikimedia.org/w/api.php"
BSB = "https://bigsoundbank.com/UPLOAD/%s/%s.%s"

# BigSoundBank: slot -> (sound ids to try in order, loop?, seconds kept, loudness dB, start s)
BSB_SLOTS = {
    "DoorOpen": (["1702", "1703", "0377"], False, 3.0, -16, 0.0),
    "DoorClose": (["1704", "0224", "0015"], False, 2.5, -16, 0.0),
    "DoorSlam": (["1501", "0103", "1339"], False, 2.0, -12, 0.0),
    "Creak": (["0305", "0302", "3205"], False, 2.0, -20, 0.0),
    "Gate": (["0303", "2355", "2358"], False, 2.5, -14, 0.0),
    "Knock": (["0374", "0095"], False, 1.6, -16, 0.0),
    "Knock2": (["0095", "0320", "0374"], False, 2.2, -16, 0.0),
    "Click": (["0052", "0321", "3061"], False, 0.6, -20, 0.0),
    "WoodDrop": (["1588", "1590"], False, 0.9, -16, 0.0),
    "Thud": (["2452", "2453", "2454"], False, 1.5, -14, 0.0),
    "Debris1": (["1022", "1774"], False, 2.5, -14, 0.0),
    "Debris2": (["1108", "1776", "1771"], False, 2.0, -14, 0.0),
    "Debris3": (["1643", "1644", "1645"], False, 2.0, -16, 0.0),
    "Collapse": (["1634", "1022"], False, 7.0, -10, 0.0),
    "Drip": (["1384", "1386", "1385"], True, 40.0, -24, 1.0),
    "Wind": (["1714", "1716", "0155"], True, 60.0, -22, 5.0),
    "Heartbeat": (["1929", "1930", "0770"], True, 8.0, -14, 2.0),
    "FanHum": (["0078", "0079", "0032"], True, 24.0, -26, 0.5),
    "Pump": (["0710", "1233"], True, 30.0, -24, 1.0),
    "Fluorescent": (["2118", "2119", "2120"], True, 20.0, -28, 0.5),
    "PowerDown": (["1092", "3061"], False, 3.0, -14, 0.0),
    "TVStatic": (["0310", "2512", "0312"], True, 20.0, -24, 0.5),
    "Phone": (["0063", "0250", "0253"], False, 10.0, -16, 0.0),
    "Paper": (["1251", "0785", "1250"], False, 3.0, -18, 2.0),
    "Breath": (["2195", "1103"], True, 30.0, -20, 3.0),
    "Scooter": (["0533"], False, 6.0, -16, 0.0),
    "Dog": (["2954", "0288", "2955"], False, 6.0, -18, 0.0),
    "Ambience": (["0680+1470", "0680", "2722"], True, 90.0, -30, 10.0),   # a night street, insects close by
    "Footsteps_Run": (["1318", "1319"], False, 6.0, -16, 3.0),
    "Spray": (["1486"], False, 3.0, -16, 0.0),
    "Burning": (["0030", "2857", "2855"], False, 10.0, -24, 5.0),   # 燒金紙 in a bucket
    "Bell": (["0292", "0294", "0293"], False, 6.0, -16, 0.0),        # 帝鐘: BigSoundBank "Small Bell"
}
# More recordings of a sound that is heard again and again: S_Dog_1, S_Dog_2 ... The game takes turns.
BSB_MORE = {"Dog": ["0288", "2955"], "Creak": ["0302", "3205"], "Knock": ["0320"], "WoodDrop": ["1590"],
            "Thud": ["2453", "2454"], "Paper": ["0785", "1250"]}
# BigSoundBank recordings cut into single footsteps: kind -> (ids, how many steps, loudness)
STEP_SOURCES = {
    "Concrete": (["0514", "0606"], 5, -20),   # shoe on concrete, shoe on a stone staircase
    "Wood": (["0376", "0165", "1515"], 5, -21),
}

# Commons: slot -> (searches, words the title must hold (any), keep s, loop?, loudness, band-pass?)
# A file shorter than MIN_S[slot] after trimming is passed over (a spoken word, not the sound).
# (The whispering is not here: it is the residents' own voices, tools/make_whispers.py. A search for
# "whispering" once brought back a dance record of that name.)
# Commons wins over BigSoundBank for these when it has something.
COMMONS_SLOTS = {
    "Mahjong": (["mahjong", "mahjong tiles", "麻將", "majiang"], ["mahjong", "majiang", "mah-jong", "麻將", "麻雀"], 45, True, -22, False),
    "Tiles": (["mahjong tiles shuffling", "mahjong", "麻將"], ["mahjong", "majiang", "mah-jong", "麻將", "麻雀"], 2.5, False, -18, False),
    "Suona": (["suona", "嗩吶", "suona horn", "chinese funeral procession", "chinese wedding procession"],
              ["suona", "sona", "嗩吶", "唢呐", "funeral", "wedding", "procession"], 12, False, -16, False),
    "Chant": (["heart sutra mandarin", "般若心经", "sutra chanting", "buddhist chanting", "念經"],
              ["sutra", "心经", "心經", "經", "chant", "buddhist"], 70, True, -20, False),
    "Stinger": (["temple bell", "bonsho", "buddhist bell", "gong strike", "chinese gong"],
                ["bell", "bonsho", "gong", "鐘", "鑼"], 6, False, -10, False),
    "Garbage": (["垃圾車", "taiwan garbage truck", "garbage truck music", "Für Elise", "Fur Elise piano"],
                ["垃圾", "garbage", "elise", "für", "fur elise"], 32, False, -16, True),
    "Scream": (["woman scream", "scream"], ["scream", "shriek"], 4, False, -10, False),
    "Spray": (["spray can", "aerosol spray", "spray paint"], ["spray", "aerosol"], 3, False, -16, False),
    # Taiwanese folk sounds for the dark: dogs howling at night (狗吠螺), a wooden fish
    # (木魚) upstairs, a Taoist hand bell (帝鐘), funeral firecrackers far off.
    "Howl": (["dog howling", "dogs howling night", "dog howl"], ["howl"], 7, False, -16, False),
    "Muyu": (["muyu", "wooden fish percussion", "木魚", "木鱼", "mokugyo", "moktak", "temple blocks", "temple block", "woodblock percussion", "wood block"],
             ["muyu", "wooden fish", "木魚", "mokugyo", "moktak", "temple block", "woodblock", "wood block"], 10, False, -16, False),
    "Firecracker": (["firecrackers", "鞭炮", "chinese new year firecrackers", "firecracker"],
                    ["firecracker", "鞭炮", "爆竹", "petard"], 8, False, -18, False),
    "Scooter": (["taiwan scooter", "scooter passing", "moped passing", "motorcycle passing", "機車"],
                ["scooter", "moped", "motorcycle", "motorbike", "vespa", "機車"], 9, False, -16, False),
}
MIN_S = {"Mahjong": 6.0, "Tiles": 0.7, "Suona": 5.0, "Chant": 10.0, "Muyu": 2.0, "Bell": 2.0, "Firecracker": 2.0,
         "Whisper": 4.0, "Garbage": 10.0, "Stinger": 2.0, "Howl": 1.5, "Scooter": 3.0}
# Commons files checked by hand and kept for good (search results change from day to day): tried first.
COMMONS_PIN = {
    "Stinger": ["File:240382 the-very-real-horst chinese-gong-finish-session-2014-06-10-29-143.wav"],
    "Suona": ["File:Suona.ogg"],
    "Chant": ["File:Bore Xinjing 般若心经 (Heart Sutra) in Mandarin recited by a Chinese Buddhist layperson 2.ogg"],
    "Garbage": ["File:For Elise (Für Elise) Beethoven JMC Han.ogg"],
    "Firecracker": ["File:Firecracker sounds 2022-12-31T23-13-02.ogg", "File:Firecracker sounds 2022-12-31T23-25-40.ogg"],
    "Spray": ["File:Deodorant spray short.ogg"],
    "Howl": ["File:Jem howls.ogg"],
    "Scream": ["File:Nick121087 - Demonic Woman Scream (cc0) (freesound).mp3", "File:Scream-c.wav"],
}
# never these: songs and album tracks that only share a word with what we want
COMMONS_REJECT = re.compile(r" - \d\d - |\bsong\b|\balbum\b|remix|feat\.|paint it|only whispering"
                            r"|^LL-|\bGT\b|^Zh |pronunciation", re.I)   # ...and people saying the word
# BigSoundBank stands in when Commons has nothing for these
BSB_BACKUP = {"Stinger": (["0830", "0135"], False, 6.0, -10, 0.0),
              # mahjong: dice on a wooden table is the same clatter of hard tiles on wood
              "Mahjong": (["0582+0583+0581"], True, 45.0, -22, 2.0),
              "Tiles": (["0582", "0581"], False, 2.5, -18, 0.0),
              "Howl": (["2450", "2451"], False, 3.0, -16, 0.0),
              "Muyu": (["1970", "1588"], False, 4.0, -16, 0.0),
              "Bell": (["0292", "0294", "0293"], False, 6.0, -16, 0.0),   # "Small Bell": a brass hand bell, as 帝鐘
              "Burning": (["0030", "2857"], False, 10.0, -24, 5.0),
              "Firecracker": (["0919", "1137"], False, 8.0, -14, 0.0),   # a string of firecrackers
              "Garbage": (["3577", "3578"], False, 20.0, -16, 0.0)}
OK_LICENCES = ("cc0", "public domain", "pd", "cc by", "cc-by", "attribution")
# every sound the game loads (scripts/building.gd SOUND_KEYS), so --strict can check them all
GAME_SOUNDS = ["Ambience", "Fluorescent", "Heartbeat", "Footstep", "Spray", "Collapse", "Stinger", "Gate",
    "Click", "Creak", "Garbage", "Drip", "FanHum", "TVStatic", "Mahjong", "Tiles", "Pump", "Wind", "Scooter", "Dog", "Knock",
    "Knock2", "DoorSlam", "DoorOpen", "DoorClose", "Thud", "Debris1", "Debris2", "Debris3", "Footsteps_Run", "Scream", "Breath",
    "PowerDown", "Phone", "Chant", "Suona", "Paper", "WoodDrop", "Howl", "Muyu", "Bell", "Firecracker", "Burning", "Drop"] + \
    ["Step_%s_%d" % (k, i) for k in ("Concrete", "Wood") for i in range(5)]


def get(url, timeout=60):
    req = urllib.request.Request(url, headers={"User-Agent": UA})
    with urllib.request.urlopen(req, timeout=timeout) as r:
        return r.read()


def ffmpeg_to_wav(src_bytes, ext, dst, keep_s, loop, loud, start=0.0, speaker=False):
    with tempfile.TemporaryDirectory() as td:
        src = os.path.join(td, "in" + ext)
        open(src, "wb").write(src_bytes)
        # the stretch we keep, mono, 44.1k, loudness-matched. The cut is made on the way in: made on
        # the way out, the fade-out would fall after it and the sound would end as if by a switch.
        af = "loudnorm=I=%d:TP=-1.5:LRA=11" % loud
        if speaker:   # heard from a truck's loudspeaker down the street
            af = "highpass=f=350,lowpass=f=3800,acompressor=threshold=-18dB:ratio=4," + af
        cmd = ["ffmpeg", "-loglevel", "error", "-y"]
        if start > 0:
            cmd += ["-ss", "%.2f" % start]
        raw = os.path.join(td, "out.f32")
        cmd += ["-t", str(keep_s), "-i", src, "-ac", "1", "-ar", "44100", "-af", af, "-f", "f32le", raw]
        subprocess.run(cmd, check=True)
        import numpy as np
        x = np.fromfile(raw, dtype=np.float32)
        if loop:
            y = seamless(x)
            print("    %s: %.1f s, level at the join %+.1f dB against the rest" % (os.path.basename(dst), len(y) / 44100, seam(y)))
        else:
            y = x.copy()
            fi = min(len(y), int(0.005 * 44100))
            # as long a goodbye as the sound can bear: a tune or a rumble cut short is heard at once
            fo = int(min(3.0, max(0.08, len(y) / 44100 * 0.22)) * 44100)
            y[:fi] *= np.linspace(0, 1, fi, dtype=np.float32)
            y[-fo:] *= np.cos(np.linspace(0, np.pi / 2, fo, dtype=np.float32)) ** 2
        write_wav(dst, y)
    if os.path.getsize(dst) < 4000:
        os.remove(dst)
        raise ValueError("too short after conversion")


def write_wav(dst, y):
    import wave
    import numpy as np
    with wave.open(dst, "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(44100)
        w.writeframes((np.clip(y, -1.0, 1.0) * 32767).astype("<i2").tobytes())


def seamless(x, sr=44100, cross=2.5):
    """A loop nobody hears going round: silence at the ends taken off, the end laid over the
    beginning where the two fit best, and blended by how alike they are, so that neither a hum
    nor a noise dips or swells at the join."""
    import numpy as np
    hop = sr // 20
    n = len(x) // hop
    e = np.sqrt(np.mean(x[: n * hop].reshape(n, hop) ** 2, axis=1) + 1e-12)
    ok = np.where(e > np.median(e) * 0.25)[0]
    if len(ok) and (ok[-1] + 1 - ok[0]) * hop > sr * 3:
        x = x[ok[0] * hop: (ok[-1] + 1) * hop]
    c = int(min(cross, len(x) / sr / 4) * sr)
    head = x[:c]
    # slide the end by up to 40 ms to line up a hum's waves
    best, at = -2.0, 0
    k = min(c, sr // 2)
    h = head[:k] - head[:k].mean()
    for d in range(0, int(0.04 * sr), 4):
        t = x[len(x) - c - d: len(x) - c - d + k]
        t = t - t.mean()
        q = float(np.dot(h, t) / (np.linalg.norm(h) * np.linalg.norm(t) + 1e-9))
        if q > best:
            best, at = q, d
    tail = x[len(x) - c - at: len(x) - at]
    r = max(0.0, best)
    w = np.linspace(0.0, 1.0, c, dtype=np.float32)
    mix = (head * w + tail * (1 - w)) / np.sqrt(w * w + (1 - w) ** 2 + 2 * r * w * (1 - w))
    return np.concatenate([mix, x[c: len(x) - c - at]])


def seam(y, sr=44100):
    """How the level where the loop joins (0.3 s each side) compares with the quieter stretches of it."""
    import numpy as np
    k = int(0.3 * sr)
    db = lambda a: 20 * np.log10(np.sqrt(np.mean(np.asarray(a, dtype=np.float64) ** 2)) + 1e-6)
    parts = [db(y[i: i + k]) for i in range(0, len(y) - k, k)]
    return min(db(y[:k]), db(y[-k:])) - float(np.percentile(parts, 20))


# one-shots that must be a single clean event: loudnorm's dynamic mode, on a short clip, keeps
# turning the gain up after the click is over and the room hiss swells in the tail
ONESHOT = {"DoorOpen", "DoorClose", "DoorSlam", "Gate", "Knock", "Knock2", "Thud", "Click", "Muyu", "Bell",
           "Debris1", "Debris2", "Debris3", "WoodDrop", "Tiles"}


# recordings that are a whole action where the game wants only its end: BigSoundBank's door
# closing is a latch click, two seconds of the door creaking and rubbing round, then the shut.
# The game swings the door itself and plays the shut as it meets the frame.
LAST_HIT = {"DoorClose"}


def oneshot_to_wav(src_bytes, ext, dst, keep_s, loud, start=0.0, last_hit=False):
    """Cut a one-shot to the event itself: from just before it starts until it has died away
    (40 dB under its peak for 0.18 s), take out the steady hiss, set the level by the peak."""
    import numpy as np
    sr = 44100
    x = decode(src_bytes, ext)
    x = x[int(start * sr):]
    if len(x) < sr * 0.1:
        raise ValueError("too short")
    hop = 441
    n = len(x) // hop
    env = np.sqrt(np.mean(x[: n * hop].reshape(n, hop) ** 2, axis=1) + 1e-12)
    db = 20 * np.log10(env + 1e-9)
    floor = np.percentile(db, 10)
    peak = db.max()
    on = int(np.argmax(db > max(floor + 12, peak - 30)))
    if last_hit:
        # the loudest moment, from where it rises out of what comes before it
        top = int(np.argmax(db))
        on = top
        while on > 0 and top - on < 30 and db[on - 1] > peak - 16:
            on -= 1
    a = max(0, on - 2)
    end = n
    quiet = 0
    for i in range(on, n):
        if db[i] < peak - 40 or db[i] < floor + 4:
            quiet += 1
            if quiet >= 18 and (i - on) * hop > 0.25 * sr:
                end = i - quiet + 6
                break
        else:
            quiet = 0
    end = min(end, a + int(keep_s * sr / hop))
    y = x[a * hop: end * hop]
    with tempfile.TemporaryDirectory() as td:
        raw = os.path.join(td, "in.f32")
        y.astype(np.float32).tofile(raw)
        gain = 10 ** ((loud + 12.0) / 20.0) / max(float(np.abs(y).max()), 1e-6)   # sample peak at loud + 12 dBFS
        af = ("highpass=f=40,afftdn=nf=-50:tn=1,volume=%.4f,alimiter=limit=0.89,"
              "afade=t=in:d=0.004,areverse,afade=t=in:d=0.12:curve=hsin,areverse" % gain)
        subprocess.run(["ffmpeg", "-loglevel", "error", "-y", "-f", "f32le", "-ar", str(sr), "-ac", "1", "-i", raw,
                        "-af", af, "-ar", str(sr), "-c:a", "pcm_s16le", dst], check=True)
    print("    %s: event %.2f s of %.2f s" % (os.path.basename(dst), len(y) / sr, len(x) / sr))


def write_import(path, loop):
    rel = "res://" + os.path.relpath(path, ROOT).replace(os.sep, "/")
    open(path + ".import", "w").write(
        "[remap]\n\nimporter=\"wav\"\ntype=\"AudioStreamWAV\"\n\n[deps]\n\nsource_file=\"%s\"\n\n[params]\n\n"
        "force/8_bit=false\nforce/mono=false\nforce/max_rate=false\nforce/max_rate_hz=44100\n"
        "edit/trim=false\nedit/normalize=false\nedit/loop_mode=%d\nedit/loop_begin=0\nedit/loop_end=-1\n"
        "compress/mode=0\n" % (rel, 2 if loop else 0))


def more(credits, index):
    for slot, ids in BSB_MORE.items():
        base = BSB_SLOTS[slot]
        k = 0
        for sid in ids:
            if index.get(slot, {}).get("src", "").endswith(":" + sid):
                continue
            if bsb_slot("%s_%d" % (slot, k + 1), ([sid],) + tuple(base[1:]), credits, index):
                k += 1


def drops(credits, index):
    """Single drops of water, cut from the dripping tap."""
    import numpy as np
    sr = 44100
    k = 0
    for sid in BSB_SLOTS["Drip"][0]:
        try:
            x = decode(*bsb_fetch(sid))
        except Exception as e:
            print("  ! drops <- bsb %s: %s" % (sid, e))
            continue
        on = onsets(x, sr)
        cuts = []
        for i, o in enumerate(on):
            a = max(0, o - int(0.01 * sr))
            b = min(len(x), a + int(0.9 * sr), (on[i + 1] - int(0.02 * sr)) if i + 1 < len(on) else len(x))
            if b - a > int(0.18 * sr):
                cuts.append(x[a:b].copy())
        cuts.sort(key=lambda c: -float(np.abs(c).max()))
        for c in cuts[: 4 - k]:
            fo = len(c) // 2
            c[-fo:] *= np.linspace(1, 0, fo, dtype=np.float32) ** 2
            c[: int(0.002 * sr)] *= np.linspace(0, 1, int(0.002 * sr), dtype=np.float32)
            name = "Drop" if k == 0 else "Drop_%d" % k
            dst = os.path.join(OUT, "S_%s.wav" % name)
            write_wav(dst, c / max(1e-6, float(np.abs(c).max())) * 0.6)
            write_import(dst, False)
            index[name] = {"src": "bigsoundbank:%s" % sid, "loop": False, "licence": "CC0"}
            k += 1
        if cuts:
            credits.append("S_Drop*: single drops cut from BigSoundBank sound %s, Joseph Sardin, CC0, https://bigsoundbank.com/sound-%s.html" % (sid, sid))
        if k >= 4:
            break
    print("  + %d single drops" % k)


_bsb_cache = {}


def bsb_fetch(sid):
    """The best file BigSoundBank serves for a sound id: WAV, then FLAC, then MP3."""
    if sid in _bsb_cache:
        return _bsb_cache[sid]
    last = None
    for kind, ext in (("wav", "wav"), ("flac", "flac"), ("mp3", "mp3")):
        try:
            data = get(BSB % (kind, sid, ext), 180)
            if len(data) > 2000 and not data[:15].lower().startswith((b"<!doctype", b"<html")):
                _bsb_cache[sid] = (data, "." + ext)
                return _bsb_cache[sid]
        except Exception as e:
            last = e
    raise IOError("no file for %s (%s)" % (sid, last))


def bsb_mix(ids):
    """Several recordings laid over each other (the first one loudest), as one file."""
    parts = [bsb_fetch(i) for i in ids]
    with tempfile.TemporaryDirectory() as td:
        cmd = ["ffmpeg", "-loglevel", "error", "-y"]
        for k, (data, ext) in enumerate(parts):
            f = os.path.join(td, "in%d%s" % (k, ext))
            open(f, "wb").write(data)
            cmd += ["-stream_loop", "-1", "-i", f]
        w = " ".join(["1"] + ["0.6"] * (len(parts) - 1))
        out = os.path.join(td, "mix.wav")
        cmd += ["-filter_complex", "amix=inputs=%d:duration=first:weights=%s" % (len(parts), w), "-t", "120", "-ac", "1", out]
        subprocess.run(cmd, check=True)
        return open(out, "rb").read(), ".wav"


def bsb_slot(slot, spec, credits, index):
    ids, loop, keep, loud, start = spec
    for sid in ids:
        try:
            data, ext = bsb_mix(sid.split("+")) if "+" in sid else bsb_fetch(sid)
            dst = os.path.join(OUT, "S_%s.wav" % slot)
            if slot.split("_")[0] in ONESHOT and not loop:
                oneshot_to_wav(data, ext, dst, keep, loud, start, slot in LAST_HIT)
            else:
                ffmpeg_to_wav(data, ext, dst, keep, loop, loud, start)
        except Exception as e:
            print("  ! %s <- bsb %s: %s" % (slot, sid, e))
            continue
        write_import(dst, loop)
        index[slot] = {"src": "bigsoundbank:%s" % sid, "loop": loop, "licence": "CC0"}
        for one in sid.split("+"):
            credits.append("S_%s: BigSoundBank sound %s, Joseph Sardin, CC0, https://bigsoundbank.com/sound-%s.html" % (slot, one, one))
        print("  + %s <- bigsoundbank %s%s" % (slot, sid, ext))
        return True
    return False


def decode(data, ext):
    """Raw mono float samples at 44.1 kHz."""
    import numpy as np
    with tempfile.TemporaryDirectory() as td:
        src = os.path.join(td, "in" + ext)
        open(src, "wb").write(data)
        raw = subprocess.run(["ffmpeg", "-loglevel", "error", "-i", src, "-ac", "1", "-ar", "44100", "-f", "f32le", "-"],
                             check=True, capture_output=True).stdout
    return np.frombuffer(raw, dtype=np.float32).copy()


def onsets(x, sr=44100):
    """Where each footfall starts: the envelope jumping well above its local floor."""
    import numpy as np
    hop = 256
    n = len(x) // hop
    env = np.sqrt(np.mean(x[: n * hop].reshape(n, hop) ** 2, axis=1) + 1e-12)
    db = 20 * np.log10(env)
    floor = np.percentile(db, 20)
    peak = np.percentile(db, 99)
    thr = floor + (peak - floor) * 0.45
    out, last = [], -10 ** 9
    gap = int(0.28 * sr / hop)
    for i in range(1, n):
        if db[i] >= thr and db[i - 1] < thr and i - last > gap:
            out.append(i * hop)
            last = i
    return out


def steps(credits, index):
    import numpy as np
    sr = 44100
    for kind, (ids, count, loud) in STEP_SOURCES.items():
        cuts = []
        used = []
        for sid in ids:
            if len(cuts) >= count * 3:
                break
            try:
                data, ext = bsb_fetch(sid)
                x = decode(data, ext)
            except Exception as e:
                print("  ! steps %s <- bsb %s: %s" % (kind, sid, e))
                continue
            for o in onsets(x):
                a = max(0, o - int(0.015 * sr))
                b = min(len(x), a + int(0.36 * sr))
                seg = x[a:b]
                if len(seg) < int(0.25 * sr) or np.max(np.abs(seg)) > 0.995:
                    continue
                cuts.append((float(np.max(np.abs(seg))), seg, sid))
            used.append(sid)
        if not cuts:
            print("  - Step_%s: no footfalls found" % kind)
            continue
        # the clearest footfalls, spread over the recording, not five copies of one stride
        cuts.sort(key=lambda c: -c[0])
        pick = cuts[: max(count, min(len(cuts), count * 2))][:count]
        for i, (_, seg, sid) in enumerate(pick):
            seg = seg.copy()
            n = len(seg)
            fade = int(0.12 * sr)
            seg[-fade:] *= np.linspace(1.0, 0.0, fade, dtype=np.float32)
            seg[: int(0.003 * sr)] *= np.linspace(0.0, 1.0, int(0.003 * sr), dtype=np.float32)
            with tempfile.TemporaryDirectory() as td:
                raw = os.path.join(td, "s.f32")
                seg.astype(np.float32).tofile(raw)
                dst = os.path.join(OUT, "S_Step_%s_%d.wav" % (kind, i))
                # A single footfall is short and quiet: loudness-matching it alone lifts the room's hiss
                # to the level of the step (it sizzled). Take the hiss out, gate the tail, then set the
                # level by the peak.
                subprocess.run(["ffmpeg", "-loglevel", "error", "-y", "-f", "f32le", "-ar", str(sr), "-ac", "1", "-i", raw,
                                "-af", "highpass=f=55,lowpass=f=9000,afftdn=nf=-45:tn=1,agate=threshold=0.02:ratio=6:attack=2:release=90,"
                                "volume=%.1fdB,alimiter=limit=0.7,areverse,afade=t=in:d=0.11:curve=hsin,areverse" % (loud + 26), "-ar", str(sr), "-c:a", "pcm_s16le", dst], check=True)
            write_import(dst, False)
            index["Step_%s_%d" % (kind, i)] = {"src": "bigsoundbank:%s" % sid, "loop": False, "licence": "CC0"}
            if i == 0 and kind == "Concrete":
                shutil.copy(dst, os.path.join(OUT, "S_Footstep.wav"))
                write_import(os.path.join(OUT, "S_Footstep.wav"), False)
                index["Footstep"] = index["Step_Concrete_0"]
        for sid in used:
            credits.append("S_Step_%s_*: footfalls cut from BigSoundBank sound %s, Joseph Sardin, CC0, https://bigsoundbank.com/sound-%s.html" % (kind, sid, sid))
        print("  + Step_%s_0..%d <- bigsoundbank %s (%d footfalls found)" % (kind, len(pick) - 1, "+".join(used), len(cuts)))


def commons_search(q):
    params = {
        "action": "query", "format": "json", "generator": "search", "gsrnamespace": "6",
        "gsrsearch": "%s filetype:audio" % q, "gsrlimit": "30", "prop": "imageinfo",
        "iiprop": "url|size|mime|extmetadata", "iiextmetadatafilter": "LicenseShortName|Artist|UsageTerms",
    }
    data = json.loads(get(COMMONS + "?" + urllib.parse.urlencode(params)))
    return sorted(data.get("query", {}).get("pages", {}).values(), key=lambda p: p.get("index", 99))


def strip_html(s):
    return re.sub(r"<[^>]+>", "", s or "").strip()


def licence_ok(lic):
    l = lic.lower()
    if not l or "nc" in re.split(r"[\s\-/]+", l) or "nd" in re.split(r"[\s\-/]+", l):
        return False
    return l.startswith(OK_LICENCES)


def commons_titles(titles):
    params = {
        "action": "query", "format": "json", "titles": "|".join(titles), "prop": "imageinfo",
        "iiprop": "url|size|mime|extmetadata", "iiextmetadatafilter": "LicenseShortName|Artist|UsageTerms",
    }
    data = json.loads(get(COMMONS + "?" + urllib.parse.urlencode(params)))
    pages = {p.get("title"): p for p in data.get("query", {}).get("pages", {}).values()}
    return [pages[t] for t in titles if t in pages and pages[t].get("imageinfo")]


def commons_slot(slot, spec, credits, index, used):
    queries, words, keep, loop, loud, speaker = spec
    batches = []
    if slot in COMMONS_PIN:
        batches.append(("pinned", None))
    batches += [(q, q) for q in queries]
    for label, q in batches:
        try:
            pages = commons_titles(COMMONS_PIN[slot]) if q is None else commons_search(q)
        except Exception as e:
            print("  ! %s search '%s': %s" % (slot, label, e))
            continue
        for p in pages:
            title = p.get("title", "")
            if title in used:
                continue
            ii = (p.get("imageinfo") or [{}])[0]
            meta = ii.get("extmetadata", {})
            lic = strip_html(meta.get("LicenseShortName", {}).get("value", ""))
            if q is not None and (not any(w in title.lower() for w in words) or COMMONS_REJECT.search(title.split(":", 1)[-1])):
                continue
            if not licence_ok(lic):
                continue
            if re.match(r"^File:[A-Z][a-z]{1,3}(-[A-Za-z]{2,4})*-", title) or "pronunciation" in title.lower():
                continue   # a spoken word ("En-us-mahjong.oga"), not the sound
            if ii.get("size", 0) > 80_000_000 or not ii.get("url"):
                continue
            url = ii["url"]
            ext = os.path.splitext(urllib.parse.urlparse(url).path)[1].lower() or ".ogg"
            try:
                data = get(url, 180)
                dst = os.path.join(OUT, "S_%s.wav" % slot)
                ffmpeg_to_wav(data, ext, dst, keep, loop, loud, 0.0, speaker)
                secs = (os.path.getsize(dst) - 44) / 88200.0
                if secs < MIN_S.get(slot, 0.0):
                    os.remove(dst)
                    print("  . %s: %s is only %.1fs" % (slot, title[5:], secs))
                    continue
            except Exception as e:
                print("  ! %s <- %s: %s" % (slot, title, e))
                continue
            write_import(dst, loop)
            artist = strip_html(meta.get("Artist", {}).get("value", "")) or "unknown"
            page = "https://commons.wikimedia.org/wiki/" + urllib.parse.quote(title.replace(" ", "_"))
            index[slot] = {"src": page, "loop": loop, "licence": lic}
            credits.append("S_%s: %s by %s, %s, %s" % (slot, title[5:], artist, lic, page))
            used.add(title)
            print("  + %s <- commons %s (%s)" % (slot, title[5:], lic))
            return True
    return False


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--strict", action="store_true", help="exit 1 if any game sound is not a recording")
    a = ap.parse_args()
    if shutil.which("ffmpeg") is None:
        print("ffmpeg is missing")
        return 1 if a.strict else 0
    shutil.rmtree(OUT, ignore_errors=True)
    os.makedirs(OUT)
    credits, index = [], {}
    print("BigSoundBank:")
    for slot, spec in BSB_SLOTS.items():
        if slot not in COMMONS_SLOTS and not bsb_slot(slot, spec, credits, index):
            print("  - %s: nothing fetched" % slot)
    steps(credits, index)
    drops(credits, index)
    print("Wikimedia Commons:")
    used = set()
    for slot, spec in COMMONS_SLOTS.items():
        if commons_slot(slot, spec, credits, index, used):
            continue
        backup = BSB_SLOTS.get(slot) or BSB_BACKUP.get(slot)
        if backup and bsb_slot(slot, backup, credits, index):
            continue
        print("  - %s: nothing fetched" % slot)
    more(credits, index)
    open(os.path.join(OUT, "credits.txt"), "w").write(
        "Recorded sound effects in 違建 UNPERMITTED\n\n" + "\n".join(credits) + "\n")
    json.dump(index, open(os.path.join(OUT, "index.json"), "w"), ensure_ascii=False, indent=1)
    missing = [k for k in GAME_SOUNDS if k not in index]
    print("%d of %d game sounds are recordings" % (len(GAME_SOUNDS) - len(missing), len(GAME_SOUNDS)))
    if missing:
        print("not recorded: " + ", ".join(missing))
        if a.strict:
            return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
