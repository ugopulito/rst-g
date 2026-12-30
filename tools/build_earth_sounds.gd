extends SceneTree
## Makes the tyre sounds (rolling and sliding on earth) from the recording of tyres on
## gravel in roll.res: without its sharp cracks, hiss and rumble, which tire the ear.
## godot --headless --audio-driver Dummy --path . -s tools/build_earth_sounds.gd

const DIR := "res://assets/sounds/ride/"
## Name: playing rate of the source, low and high cut in Hz.
const TAKES := {"earth_roll": [0.80, 140.0, 1100.0], "earth_slide": [0.62, 170.0, 1700.0]}
## Average level of the results; peaks are held under about three times that.
const LEVEL := 0.1


func _initialize() -> void:
	var src: AudioStreamWAV = load(DIR + "roll.res")
	var rate := float(src.mix_rate)
	var raw := PackedFloat32Array()
	for i in src.data.size() / 2:
		raw.append(src.data.decode_s16(i * 2) / 32768.0)
	for id: String in TAKES:
		var t: Array = TAKES[id]
		var s := PackedFloat32Array()
		var n := int(raw.size() / float(t[0]))
		for i in n:
			var at := float(i) * raw.size() / n
			var a := int(at)
			s.append(lerpf(raw[a], raw[(a + 1) % raw.size()], at - a))
		# Hold the cracks down before the filters, which would make them ring, then again.
		s = _hold(s, rate)
		for _k in 2:
			s = _cut(s, t[1] / rate, true)
			s = _cut(s, t[2] / rate, false)
		s = _hold(s, rate)
		_save(id, s, int(rate))
	quit()


func _level(s: PackedFloat32Array) -> float:
	var sum := 0.0
	for v in s:
		sum += v * v
	return sqrt(sum / s.size())


## Limits what stands out of the average. The loop is followed round, so it stays seamless.
func _hold(s: PackedFloat32Array, rate: float) -> PackedFloat32Array:
	var n := s.size()
	var top := _level(s) * 1.3
	var ahead := int(rate * 0.003)
	var fall := exp(-1.0 / (rate * 0.03))
	var out := PackedFloat32Array()
	out.resize(n)
	var env := 0.0
	var gain := 1.0
	for i in range(-n / 4, n):
		env = maxf(absf(s[posmod(i + ahead, n)]), env * fall)
		gain += (minf(1.0, top / maxf(env, 1e-6)) - gain) * 0.02
		if i >= 0:
			out[i] = top * 1.6 * tanh(s[i] * gain / (top * 1.6))
	return out


## Second-order Butterworth filter, run once round the loop to settle.
func _cut(s: PackedFloat32Array, f: float, high: bool) -> PackedFloat32Array:
	var w := TAU * f
	var q := sin(w) / sqrt(2.0)
	var c := cos(w)
	var b := (1.0 + c if high else 1.0 - c) * 0.5 / (1.0 + q)
	var b1 := -2.0 * b if high else 2.0 * b
	var a1 := -2.0 * c / (1.0 + q)
	var a2 := (1.0 - q) / (1.0 + q)
	var n := s.size()
	var out := PackedFloat32Array()
	out.resize(n)
	var x1 := 0.0
	var x2 := 0.0
	var y1 := 0.0
	var y2 := 0.0
	for i in range(-n / 4, n):
		var x := s[posmod(i, n)]
		var y := b * (x + x2) + b1 * x1 - a1 * y1 - a2 * y2
		x2 = x1
		x1 = x
		y2 = y1
		y1 = y
		if i >= 0:
			out[i] = y
	return out


func _save(id: String, s: PackedFloat32Array, rate: int) -> void:
	var gain := LEVEL / _level(s)
	var peak := 0.0
	var data := PackedByteArray()
	data.resize(s.size() * 2)
	for i in s.size():
		peak = maxf(peak, absf(s[i] * gain))
		data.encode_s16(i * 2, int(clampf(s[i] * gain, -1.0, 1.0) * 32767.0))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = rate
	wav.data = data
	wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
	wav.loop_end = s.size()
	print("%s: %.2f s, peak %.1f times the level, saved %s" % [id, s.size() / float(rate), peak / LEVEL, ResourceSaver.save(wav, DIR + id + ".res") == OK])
