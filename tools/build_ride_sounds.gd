extends SceneTree
## Cuts the recordings fetched by fetch_sounds.py into loops and single hits. Run
## build_earth_sounds.gd next.
## godot --headless --audio-driver Dummy --path . -s tools/build_ride_sounds.gd

const SRC := "res://.godot/recordings/"
const OUT := "res://assets/sounds/ride/"
## Engine takes: recording, start and length (s), firing rate near the start (Hz).
## pull_*: throttle open; coast_*: closed. The idle is shared.
const ENGINE := {
	"idle": ["idle", 1.0, 5.4, 14.3],
	"pull_0": ["onboard", 0.2, 7.4, 26.7], "pull_1": ["pull", 15.6, 2.3, 49.5], "pull_2": ["pull", 25.45, 1.35, 57.5],
	"coast_0": ["onboard", 0.2, 7.4, 26.7], "coast_1": ["jump", 7.4, 1.25, 38.0], "coast_2": ["jump", 1.55, 2.7, 68.0],
}
## Loops without a pitch: recording, start and length (s).
const LOOPS := {"roll": 4.0}
const HITS := ["thud", "splash"]
var rate := AudioServer.get_mix_rate()


func _initialize() -> void:
	DirAccess.make_dir_recursive_absolute(OUT)
	for id: String in ENGINE:
		_engine(id)
	for id: String in LOOPS:
		var s := _decode(id)
		var a := int(LOOPS[id] * rate)
		_save(id, _seam(_flat(s.slice(a, mini(a + int(8.0 * rate), s.size() - int(0.5 * rate)))), int(0.8 * rate), 0), 0.0, true)
	for id: String in HITS:
		var s := _decode(id)
		# Starts right on the hit.
		var peak := 0.0
		for v in s:
			peak = maxf(peak, absf(v))
		var a := 0
		while absf(s[a]) < peak * 0.08:
			a += 1
		_save(id, s.slice(maxi(a - 200, 0), a + int(2.5 * rate)), 0.0, false)
	quit()


func _decode(id: String) -> PackedFloat32Array:
	var mp3 := AudioStreamMP3.load_from_file(SRC + id + ".mp3")
	var p := mp3.instantiate_playback()
	p.start(0.0)
	var out := PackedFloat32Array()
	var left := int(minf(mp3.get_length(), 30.0) * rate)
	while left > 0:
		var f: PackedVector2Array = p.mix_audio(1.0, mini(4096, left))
		if f.is_empty():
			break
		for v in f:
			out.append((v.x + v.y) * 0.5)
		left -= f.size()
	return out


## Follows the firing rate of a take, then resamples it to a constant one.
func _engine(id: String) -> void:
	var e: Array = ENGINE[id]
	var all := _decode(e[0])
	var s := all.slice(int(e[1] * rate), int((e[1] + e[2]) * rate))
	const D := 8
	var low := PackedFloat32Array()
	for i in s.size() / D:
		var sum := 0.0
		for j in D:
			sum += s[i * D + j]
		low.append(sum)
	var r := rate / D
	var hop := int(r * 0.03)
	var hz: float = e[3]
	var track := PackedFloat32Array()
	var trust := 0.0
	var at := 0
	while true:
		var period := r / hz
		var w := int(period * 4.0)
		if at + w + int(period * 1.2) + 2 >= low.size():
			break
		var best := -1.0
		var lag := period
		for l in range(int(period * 0.9), int(period * 1.1) + 2):
			var xy := 0.0
			var xx := 1e-9
			var yy := 1e-9
			for i in range(at, at + w):
				xy += low[i] * low[i + l]
				xx += low[i] * low[i]
				yy += low[i + l] * low[i + l]
			var c := xy / sqrt(xx * yy)
			if c > best:
				best = c
				lag = l
		if best > 0.35:
			hz = lerpf(hz, r / lag, 0.5)
		trust += best
		track.append(hz)
		at += hop
	var mean := 0.0
	for v in track:
		mean += v / track.size()
	var out := PackedFloat32Array()
	var pos := 0.0
	while pos < s.size() - 2:
		var i := int(pos)
		out.append(lerpf(s[i], s[i + 1], pos - i))
		var q := clampf(pos / D / hop, 0.0, track.size() - 1.001)
		pos += mean / lerpf(track[int(q)], track[int(q) + 1], q - int(q))
	print("%s: %.1f Hz, range %.1f-%.1f, match %.2f" % [id, mean, Array(track).min(), Array(track).max(), trust / track.size()])
	_save(id, _seam(_flat(out), int(rate / mean * 6.0), int(rate / mean)), mean, true)


## Evens out the loudness over a quarter of a second.
func _flat(s: PackedFloat32Array) -> PackedFloat32Array:
	var n := int(rate * 0.25)
	var level := PackedFloat32Array()
	for b in range(0, s.size(), n):
		var sum := 0.0
		var end := mini(b + n, s.size())
		for i in range(b, end):
			sum += s[i] * s[i]
		level.append(maxf(sqrt(sum / (end - b)), 0.0005))
	level.append(level[-1])
	for i in s.size():
		var q := maxf(float(i) / n - 0.5, 0.0)
		s[i] = s[i] / lerpf(level[int(q)], level[int(q) + 1], q - int(q)) * 0.2
	return s


## Cross-fades the end into the start. slack: search range for the best match.
func _seam(s: PackedFloat32Array, fade: int, slack: int) -> PackedFloat32Array:
	var size := s.size() - fade - slack
	var best := -INF
	var cut := size
	for l in range(size, size + slack, 3):
		var c := 0.0
		for i in range(0, fade, 7):
			c += s[i] * s[l + i]
		if c > best:
			best = c
			cut = l
	var out := s.slice(0, cut)
	for i in fade:
		var t := float(i) / fade
		# Matched waves add up linearly, noise by power.
		out[i] = s[i] * t + s[cut + i] * (1.0 - t) if slack else s[i] * sqrt(t) + s[cut + i] * sqrt(1.0 - t)
	return out


func _save(id: String, s: PackedFloat32Array, hz: float, looped: bool) -> void:
	var peak := 0.001
	for v in s:
		peak = maxf(peak, absf(v))
	# Loops keep the loudness set by _flat, unless they would clip.
	var gain := minf(1.0, 0.95 / peak) if looped else 0.95 / peak
	var data := PackedByteArray()
	data.resize(s.size() * 2)
	for i in s.size():
		data.encode_s16(i * 2, int(s[i] * gain * 32767.0))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = int(rate)
	wav.data = data
	if looped:
		wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
		wav.loop_end = s.size()
	wav.set_meta("hz", hz)
	print("%s: %.2f s, gain %.2f, saved %s" % [id, s.size() / rate, gain, ResourceSaver.save(wav, OUT + id + ".res") == OK])
