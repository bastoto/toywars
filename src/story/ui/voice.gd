class_name StoryVoice
extends RefCounted
## Toy "voices": short original syllable blips synthesized at runtime (no recordings, no voice
## acting). Each speaker has a pitch and a timbre (cast.json: pitch, timbre "round" | "buzzy" |
## "bell" | "soft"); a line plays one blip every few letters with a little pitch melody.

static var _cache := {}


static func blips(pitch: float, timbre: String) -> Array:
	var key := "%.2f_%s" % [pitch, timbre]
	if _cache.has(key):
		return _cache[key]
	var out: Array = []
	var vowels := [[1.0, 0.5, 0.2], [1.0, 0.25, 0.45], [1.0, 0.7, 0.1], [1.0, 0.35, 0.3], [1.0, 0.15, 0.6]]
	for v in 5:
		out.append(_make(pitch * (0.92 + 0.04 * v), timbre, vowels[v]))
	_cache[key] = out
	return out


static func _make(f0: float, timbre: String, harm: Array) -> AudioStreamWAV:
	const SR := 22050
	var dur := 0.075 if timbre != "bell" else 0.11
	var n := int(SR * dur)
	var data := PackedByteArray()
	data.resize(n * 2)
	var ph := 0.0
	for i in n:
		var t := float(i) / SR
		var env := minf(t / 0.006, 1.0) * pow(1.0 - float(i) / n, 1.6)
		var f := f0 * (1.0 + 0.06 * sin(t * 40.0))   # a little wobble: toy-like
		ph += TAU * f / SR
		var s := 0.0
		match timbre:
			"buzzy":
				s = (1.0 if sin(ph) > 0.0 else -1.0) * 0.35 + sin(ph * 2.0) * 0.2
			"bell":
				s = sin(ph) * 0.6 + sin(ph * 2.76) * 0.25 * exp(-t * 20.0) + sin(ph * 5.4) * 0.1 * exp(-t * 30.0)
			"soft":
				s = sin(ph) * 0.7 + sin(ph * 2.0) * 0.12
			_:
				s = sin(ph) * float(harm[0]) * 0.55 + sin(ph * 2.0) * float(harm[1]) * 0.35 + sin(ph * 3.0) * float(harm[2]) * 0.25
		var v := int(clampf(s * env, -1.0, 1.0) * 26000.0)
		data.encode_s16(i * 2, v)
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = SR
	w.stereo = false
	w.data = data
	return w


static func clear_cache() -> void:
	_cache.clear()
