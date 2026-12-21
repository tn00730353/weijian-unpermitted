extends RefCounted
## The body's own sounds, made in code so no two are the same: a heartbeat (lub, then dub) and a
## breath in or out through the mouth. Each call gives a slightly different one.

const RATE := 22050

static func _wav(data: PackedFloat32Array) -> AudioStreamWAV:
	var b := PackedByteArray()
	b.resize(data.size() * 2)
	for i in data.size():
		b.encode_s16(i * 2, int(clampf(data[i], -1.0, 1.0) * 32000.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = RATE
	w.stereo = false
	w.data = b
	return w

## One heartbeat as you hear your own: two dull low thumps, the second softer, felt more than heard.
static func beat(r: RandomNumberGenerator) -> AudioStreamWAV:
	var n := int(RATE * 0.5)
	var x := PackedFloat32Array()
	x.resize(n)
	var thumps := [[0.0, r.randf_range(62, 72), r.randf_range(40, 46), 0.05, 1.0],
		[r.randf_range(0.15, 0.19), r.randf_range(80, 92), r.randf_range(52, 60), 0.038, r.randf_range(0.55, 0.72)]]
	var lp := 0.0
	for th in thumps:
		var t0: float = th[0]
		var ph := 0.0
		for i in n:
			var t := float(i) / RATE - t0
			if t < 0.0:
				continue
			if t > 0.3:
				break
			var f: float = lerpf(th[1], th[2], minf(t / 0.08, 1.0))
			ph += TAU * f / RATE
			var env: float = (1.0 - exp(-t / 0.004)) * exp(-t / float(th[3]))
			x[i] += sin(ph) * env * float(th[4]) * 0.9
	# a little of the chest in it: soft low noise under the first thump
	for i in int(RATE * 0.12):
		lp += (r.randf_range(-1, 1) - lp) * 0.04
		x[i] += lp * 0.5 * exp(-float(i) / RATE / 0.03)
	return _wav(x)

## A breath in (sharper, rising) or out (longer, falling), air through an open mouth: noise shaped
## by the throat, with the small shake of someone frightened.
static func breath(r: RandomNumberGenerator, inhale: bool) -> AudioStreamWAV:
	var dur := r.randf_range(0.55, 0.8) if inhale else r.randf_range(0.75, 1.1)
	var n := int(RATE * dur)
	var x := PackedFloat32Array()
	x.resize(n)
	var c1 := r.randf_range(0.18, 0.26) if inhale else r.randf_range(0.1, 0.16)   # brightness
	var trem := r.randf_range(5.0, 8.5)
	var tph := r.randf() * TAU
	var lo := 0.0
	var hi := 0.0
	var lo2 := 0.0
	for i in n:
		var t := float(i) / n
		var e: float
		if inhale:
			e = pow(sin(PI * pow(t, 0.7)), 1.6)
		else:
			e = pow(sin(PI * pow(t, 1.35)), 1.3) * (1.0 - 0.35 * t)
		e *= 1.0 + 0.18 * sin(tph + TAU * trem * float(i) / RATE)
		var w := r.randf_range(-1.0, 1.0)
		hi += (w - hi) * c1
		lo += (hi - lo) * 0.5
		lo2 += (w - lo2) * 0.02
		x[i] = (lo - lo2 * 0.6) * e * (0.55 if inhale else 0.45)
	return _wav(x)
