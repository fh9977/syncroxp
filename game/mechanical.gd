extends RefCounted

static func make(kind: String) -> AudioStreamWAV:
	var sound: = AudioStreamWAV.new()
	sound.mix_rate = 22050
	sound.format = AudioStreamWAV.FORMAT_16_BITS
	var rng: = RandomNumberGenerator.new()
	rng.seed = 3417
	var count: = int(sound.mix_rate * float({"thump": 0.32, "scrape": 0.39, "scrub": 0.31, "clunk": 0.21, "break": 0.65}[kind]))
	var pcm: = PackedByteArray()
	pcm.resize(2 * count)
	var low: = 0.0
	var mid: = 0.0
	for i in count:
		var t: = float(i) / sound.mix_rate
		var noise: = rng.randf_range(-1.0, 1.0)
		low += 0.037 * (noise - low)
		mid += 0.31 * (noise - mid)
		var wave: = 0.0
		match kind:
			"thump": wave = (sin(TAU * t * (112.0 - t * 140.0)) * 0.7 + 2.4 * low) * exp( - t * 17.0)
			"scrape": wave = (mid - low + 0.21 * sin(t * TAU * 997.0)) * (0.6 + 0.35 * sin(187.0 * t)) * sin(PI * i / count)
			"scrub": wave = (2.7 * low + 0.4 * mid + 0.22 * sin(1320.0 * t + 3.0 * sin(t * 75.0))) * sin(PI * i / count)
			"clunk":
				var s: = t if t < 0.05 else t - 0.05
				wave = (sin(s * TAU * 235.0) * 0.55 + mid) * exp( - s * 42.0) * (1.0 if t < 0.05 else 0.58)
			"break":
				var s: = fmod(t, 0.067)
				wave = (mid * 1.6 + sin(1809.0 * s) * 0.51 + 0.33 * sin(4198.0 * s)) * exp( - s * 30.0 - t * 6.0) + low * exp( - t * 7.0)
		pcm.encode_s16(i * 2, roundi(clampf(wave, - 0.96, 0.96) * 30000 * minf(1.0, i / 18.0) * minf(1.0, (count - i) / 120.0)))
	sound.data = pcm
	return sound



static func tyre_loop() -> AudioStreamWAV:
	var loop: = AudioStreamWAV.new()
	loop.mix_rate = 22050
	loop.format = AudioStreamWAV.FORMAT_16_BITS
	loop.loop_mode = AudioStreamWAV.LOOP_FORWARD
	loop.loop_begin = 0
	loop.loop_end = loop.mix_rate
	var rng: = RandomNumberGenerator.new()
	rng.seed = 9903
	var pcm: = PackedByteArray()
	pcm.resize(loop.mix_rate * 2)
	var band: = 0.0
	var bass: = 0.0
	for k in loop.mix_rate:
		var a: = TAU * k / loop.mix_rate
		var n: = rng.randf_range(-1.0, 1.0)
		band += 0.51 * (n - band)
		bass += 0.16 * (n - bass)
		var wobble: = sin(a * 7.0) * 3.6 + sin(a * 19.0) * 0.8 + sin(a * 97.0) * 0.19
		var tone: = sin(773.0 * a + wobble) + 0.65 * sin(817.0 * a + wobble * 0.78) + 0.28 * sin(1553.0 * a + 2.0 * wobble)
		var wave: = (0.33 + 0.06 * sin(a * 9.0) + 0.06 * sin(a * 4.0)) * tone + 0.74 * (band - bass)
		pcm.encode_s16(k * 2, roundi(clampf(wave, - 0.99, 0.99) * 29500.0))
	loop.data = pcm
	return loop
