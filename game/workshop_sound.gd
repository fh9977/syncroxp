extends RefCounted


static var _tap: AudioStreamWAV
static func make() -> AudioStreamWAV:
	if _tap: return _tap
	var wave: = PackedByteArray()
	var rate: = 24000
	wave.resize(2 * 3120)
	for i in 3120:
		var t: = float(i) / rate
		var sweep: = TAU * (1140.0 * t + 5400.0 * t * t + 3.0 * (1.0 - exp(-180.0 * t)))
		var env: = smoothstep(0.0, 0.0015, t) * exp(-41.0 * t) * (1.0 - smoothstep(0.09, 0.13, t))
		var sample: = sin(sweep) + 0.27 * sin(sweep * 1.72) + 0.27 * sin(1256.0 * t) * exp(-60.0 * t)
		wave.encode_s16(2 * i, roundi(20600.0 * sample * env))
	_tap = AudioStreamWAV.new()
	_tap.format = AudioStreamWAV.FORMAT_16_BITS
	_tap.mix_rate = rate
	_tap.data = wave
	return _tap
