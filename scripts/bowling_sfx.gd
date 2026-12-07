extends Node

@export var launch_stream: AudioStream
@export var pin_hit_stream: AudioStream
@export var strike_stream: AudioStream
@export var spare_stream: AudioStream
@export var gutter_stream: AudioStream

@export var use_procedural_fallback: bool = true
@export var max_polyphony: int = 8
@export var min_hit_interval_sec: float = 0.04

const MIX_RATE := 22050

var _players: Array[AudioStreamPlayer] = []
var _last_pin_hit_time: float = -10.0

var _proc_launch: AudioStreamWAV
var _proc_pin_hit: AudioStreamWAV
var _proc_strike: AudioStreamWAV
var _proc_spare: AudioStreamWAV
var _proc_gutter: AudioStreamWAV

func _ready() -> void:
	for i in range(maxi(max_polyphony, 1)):
		var p := AudioStreamPlayer.new()
		p.name = "SfxPlayer_%d" % i
		p.bus = "Master"
		add_child(p)
		_players.append(p)

	if use_procedural_fallback:
		_build_procedural_streams()

func is_sound_enabled() -> bool:
	var gs := get_node_or_null("/root/GameSettings")
	if gs != null and "sound_enabled" in gs:
		return bool(gs.sound_enabled)
	return true

func play_launch() -> void:
	var stream := launch_stream if launch_stream != null else _proc_launch
	_play(stream, 0.96, 1.04, -2.0)

func play_pin_hit(impact_speed: float = 8.0) -> void:
	if not is_sound_enabled():
		return
	var now := Time.get_ticks_msec() * 0.001
	if now - _last_pin_hit_time < min_hit_interval_sec:
		return
	_last_pin_hit_time = now

	var stream := pin_hit_stream if pin_hit_stream != null else _proc_pin_hit
	var strength := clampf(impact_speed / 12.0, 0.25, 1.0)
	var pitch := randf_range(0.92, 1.10)
	var db := linear_to_db(lerpf(0.25, 1.0, strength))
	_play(stream, pitch, pitch, db)

func play_strike() -> void:
	var stream := strike_stream if strike_stream != null else _proc_strike
	_play(stream, 1.0, 1.0, 0.0)

func play_spare() -> void:
	var stream := spare_stream if spare_stream != null else _proc_spare
	_play(stream, 1.0, 1.0, 0.0)

func play_gutter() -> void:
	var stream := gutter_stream if gutter_stream != null else _proc_gutter
	_play(stream, 0.95, 1.0, -2.0)

func _play(stream: AudioStream, pitch_min: float, pitch_max: float, volume_db: float) -> void:
	if not is_sound_enabled() or stream == null:
		return
	var player := _get_free_player()
	player.stream = stream
	player.pitch_scale = randf_range(pitch_min, pitch_max)
	player.volume_db = volume_db
	player.play()

func _get_free_player() -> AudioStreamPlayer:
	for p in _players:
		if not p.playing:
			return p
	return _players[0]

# ---------------------------------------------------------------------------
# Temporary procedural sound synthesis (16-bit mono WAV in memory)
# ---------------------------------------------------------------------------

func _build_procedural_streams() -> void:
	_proc_launch = _synth_launch_whoosh(0.28)
	_proc_pin_hit = _synth_pin_crack(0.11)
	_proc_strike = _synth_chime([523.25, 659.25, 783.99, 1046.50], 0.10)
	_proc_spare = _synth_chime([440.0, 659.25], 0.12)
	_proc_gutter = _synth_gutter_thud(0.24)

func _synth_launch_whoosh(duration: float) -> AudioStreamWAV:
	var count := int(MIX_RATE * duration)
	var samples := PackedFloat32Array()
	samples.resize(count)
	var rng := RandomNumberGenerator.new()
	rng.seed = 101

	var lp := 0.0
	for i in range(count):
		var t := float(i) / float(maxi(count - 1, 1))
		var env := sin(PI * t) * (1.0 - t * 0.4)
		var white := rng.randf_range(-1.0, 1.0)
		var cutoff := lerpf(0.03, 0.14, sin(PI * t))
		lp = lerpf(lp, white, cutoff)
		var rumble := sin(TAU * lerpf(95.0, 62.0, t) * (float(i) / float(MIX_RATE))) * 0.45
		samples[i] = (lp * 2.4 + rumble) * env * 0.65

	return _samples_to_wav(samples)

func _synth_pin_crack(duration: float) -> AudioStreamWAV:
	var count := int(MIX_RATE * duration)
	var samples := PackedFloat32Array()
	samples.resize(count)
	var rng := RandomNumberGenerator.new()
	rng.seed = 202

	for i in range(count):
		var t := float(i) / float(maxi(count - 1, 1))
		var env := exp(-t * 28.0)
		var wood_tone := sin(TAU * lerpf(620.0, 260.0, t) * (float(i) / float(MIX_RATE))) * 0.6
		var click := rng.randf_range(-1.0, 1.0) * exp(-t * 55.0) * 0.5
		samples[i] = (wood_tone + click) * env * 0.85

	return _samples_to_wav(samples)

func _synth_chime(freqs: Array, note_len: float) -> AudioStreamWAV:
	var total_samples := int(MIX_RATE * note_len * float(freqs.size()))
	var samples := PackedFloat32Array()
	samples.resize(total_samples)
	var per_note := int(MIX_RATE * note_len)

	for idx in range(freqs.size()):
		var freq: float = freqs[idx]
		var start_i := idx * per_note
		for j in range(per_note):
			var i := start_i + j
			if i >= total_samples:
				break
			var nt := float(j) / float(maxi(per_note - 1, 1))
			var env := (1.0 - nt) * minf(nt * 20.0, 1.0)
			var phase := TAU * freq * (float(j) / float(MIX_RATE))
			var wave := sin(phase) * 0.7 + sin(phase * 2.0) * 0.3
			samples[i] = wave * env * 0.5

	return _samples_to_wav(samples)

func _synth_gutter_thud(duration: float) -> AudioStreamWAV:
	var count := int(MIX_RATE * duration)
	var samples := PackedFloat32Array()
	samples.resize(count)

	for i in range(count):
		var t := float(i) / float(maxi(count - 1, 1))
		var env := exp(-t * 11.0)
		var freq := lerpf(150.0, 52.0, t)
		var wave := sin(TAU * freq * (float(i) / float(MIX_RATE)))
		samples[i] = wave * env * 0.75

	return _samples_to_wav(samples)

func _samples_to_wav(samples: PackedFloat32Array) -> AudioStreamWAV:
	var pcm := PackedByteArray()
	pcm.resize(samples.size() * 2)

	for i in range(samples.size()):
		var clamped := clampf(samples[i], -1.0, 1.0)
		var s16 := int(round(clamped * 32767.0))
		pcm.encode_s16(i * 2, s16)

	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = MIX_RATE
	wav.stereo = false
	wav.data = pcm
	return wav
