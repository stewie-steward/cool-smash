extends Node
## All sounds are calculated when the game starts: a few tones with noise and a falling envelope each.
const RATE := 22050

## [seconds, noise, noise decay, noise smoothing 0..1, [frequency, end frequency, loudness, decay], ...]
const LIST := {
	"body": [0.22, 0.35, 40.0, 0.85, [150.0, 70.0, 0.9, 18.0], [300.0, 140.0, 0.25, 30.0]],
	"jump_hit": [0.28, 0.7, 45.0, 0.35, [190.0, 60.0, 1.0, 15.0], [760.0, 300.0, 0.3, 38.0]],
	"swing": [0.16, 0.5, 14.0, 0.62, [420.0, 180.0, 0.05, 12.0]],
	"cut": [0.20, 0.8, 42.0, 0.2, [240.0, 90.0, 0.7, 22.0], [1900.0, 1700.0, 0.2, 26.0]],
	"sweet": [0.75, 0.8, 45.0, 0.15, [220.0, 70.0, 0.7, 18.0], [2093.0, 2093.0, 0.35, 5.5], [3140.0, 3140.0, 0.18, 7.0], [4710.0, 4705.0, 0.08, 9.0]],
	"tip": [0.16, 0.6, 50.0, 0.1, [1200.0, 900.0, 0.3, 28.0]],
	"miss": [0.30, 0.30, 11.0, 0.88, [130.0, 90.0, 0.2, 12.0]],
	"shot": [0.30, 0.5, 40.0, 0.3, [330.0, 160.0, 0.6, 13.0], [660.0, 330.0, 0.25, 20.0]],
	"stick": [0.16, 0.8, 60.0, 0.4, [520.0, 210.0, 0.8, 30.0]],
	"empty": [0.07, 0.4, 90.0, 0.1, [900.0, 800.0, 0.2, 70.0]],
	"full": [0.09, 0.0, 1.0, 0.0, [1320.0, 1320.0, 0.25, 40.0]],
	"net": [0.22, 0.5, 30.0, 0.8, [95.0, 80.0, 0.6, 14.0], [190.0, 170.0, 0.3, 18.0]],
	"wall": [0.30, 0.15, 25.0, 0.5, [260.0, 520.0, 0.4, 12.0], [390.0, 780.0, 0.2, 14.0]],
	"ground": [0.50, 0.7, 16.0, 0.9, [78.0, 38.0, 1.0, 8.0]],
	"jump": [0.10, 0.25, 40.0, 0.7],
	"land": [0.12, 0.45, 40.0, 0.9, [90.0, 60.0, 0.35, 30.0]],
	"drum": [0.9, 0.25, 40.0, 0.7, [98.0, 52.0, 1.0, 5.0], [196.0, 104.0, 0.25, 9.0]],
	"over": [0.06, 0.0, 1.0, 0.0, [880.0, 990.0, 0.12, 40.0]],
	"move": [0.05, 0.0, 1.0, 0.0, [700.0, 760.0, 0.25, 60.0]],
	"pick": [0.12, 0.0, 1.0, 0.0, [600.0, 900.0, 0.3, 25.0], [1200.0, 1800.0, 0.1, 30.0]],
}

var volume := 0.8:
	set(v):
		volume = v
		AudioServer.set_bus_volume_db(0, linear_to_db(maxf(0.0001, v)))
		AudioServer.set_bus_mute(0, v <= 0.001)
var _made := {}
var _players: Array[AudioStreamPlayer] = []
var _next := 0
var _rnd := RandomNumberGenerator.new()


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_rnd.seed = 7
	for i in 14:
		var p := AudioStreamPlayer.new()
		add_child(p)
		_players.append(p)
	for n: String in LIST:
		_made[n] = _make(LIST[n])


func _make(d: Array) -> AudioStreamWAV:
	var n := int(d[0] * RATE)
	var data := PackedByteArray()
	data.resize(n * 2)
	var noise: float = d[1]
	var fall := exp(-float(d[2]) / RATE)
	var smooth: float = d[3]
	var low := 0.0
	var parts := d.size() - 4
	var phase := PackedFloat64Array()
	var freq := PackedFloat64Array()
	var slide := PackedFloat64Array()
	var loud := PackedFloat64Array()
	var decay := PackedFloat64Array()
	for i in parts:
		var q: Array = d[4 + i]
		phase.append(0.0)
		freq.append(TAU * float(q[0]) / RATE)
		slide.append(pow(float(q[1]) / float(q[0]), 1.0 / n))
		loud.append(float(q[2]))
		decay.append(exp(-float(q[3]) / RATE))
	for s in n:
		low = low * smooth + _rnd.randf_range(-1.0, 1.0) * (1.0 - smooth)
		var v := low * noise * (1.0 + smooth * 2.5)
		noise *= fall
		for i in parts:
			phase[i] += freq[i]
			freq[i] *= slide[i]
			v += sin(phase[i]) * loud[i]
			loud[i] *= decay[i]
		if s < 40:
			v *= s / 40.0
		if s > n - 200:
			v *= (n - s) / 200.0
		data.encode_s16(s * 2, int(clampf(v * 0.6, -1.0, 1.0) * 32000.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = RATE
	w.data = data
	return w


func play(name_: String, loud := 1.0, pitch := 1.0) -> void:
	if volume <= 0.001 or not _made.has(name_):
		return
	var p := _players[_next]
	_next = (_next + 1) % _players.size()
	p.stream = _made[name_]
	p.volume_db = linear_to_db(clampf(loud, 0.01, 1.5))
	p.pitch_scale = clampf(pitch * _rnd.randf_range(0.97, 1.03), 0.3, 3.0)
	p.play()
