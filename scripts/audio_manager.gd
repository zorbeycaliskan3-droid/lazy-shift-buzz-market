## Autoload "AudioManager": every sound effect and the background music.
##
## Each effect first looks for an audio file in res://assets/audio/<name>.ogg (or .wav).
## If the file is not there, it uses a short procedural fallback that is synthesized
## once at startup into an AudioStreamWAV. Either way, nothing throws on single-threaded
## Web builds: a missing or broken file just means the fallback plays.
##
## Settings come from GameManager (SFX / Music / Haptics toggles and volumes saved in
## user://settings.cfg).
## Background music: res://audio/supermarket_bgm.mp3 (looped). Browsers block audio
## until the first click / touch, so the music is (re)started on the first input.
##
## Drop-in file names (all optional):
##   shutter_open.ogg  fridge_open.ogg  barcode_beep.ogg  broom_sweep.ogg  freeze.ogg
##   turtle.ogg  match.ogg  limited_match.ogg  win.ogg  fail.ogg  ice_shatter.ogg
##   pick.ogg  place.ogg  slide.ogg  unlock.ogg  invalid.ogg  undo.ogg  shuffle.ogg
##   paint.ogg  flip.ogg  tick.ogg  music.ogg
extends Node

const AUDIO_DIR := "res://assets/audio/"
const PENTATONIC := [0, 2, 4, 7, 9, 12, 14, 16, 19, 21, 24]
const RATE := 22050
const MUSIC_DB := -13.0
const MUSIC_BUS := "Music"
const SFX_BUS := "SFX"

var _sounds: Dictionary = {}
var _players: Array[AudioStreamPlayer] = []
var _next_player: int = 0
var _music_player: AudioStreamPlayer
var _noise_state: int = 22222
var _unlocked_by_input: bool = false

const BGM_PATH := "res://audio/supermarket_bgm.mp3"


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_ensure_buses()
	_build_sounds()
	_load_overrides()
	for i in 10:
		var p := AudioStreamPlayer.new()
		p.bus = SFX_BUS
		add_child(p)
		_players.append(p)
	_music_player = AudioStreamPlayer.new()
	_music_player.volume_db = MUSIC_DB
	_music_player.bus = MUSIC_BUS
	add_child(_music_player)
	apply_volumes()
	# build the music loop a moment after startup so the first frame shows quickly
	get_tree().create_timer(0.3).timeout.connect(_start_music)


# =================================================================== public API

func play(sound_name: String, pitch: float = 1.0, volume_db: float = 0.0) -> void:
	if not GameManager.sfx_on or not _sounds.has(sound_name) or _players.is_empty():
		return
	var p := _players[_next_player]
	_next_player = (_next_player + 1) % _players.size()
	p.stream = _sounds[sound_name]
	p.pitch_scale = pitch
	p.volume_db = volume_db
	p.play()


func has_sound(sound_name: String) -> bool:
	return _sounds.has(sound_name)


## The rolling security shutter is the loudest effect (normalised near full scale) and
## ducks the music for a moment so it is never buried under the BGM.
func play_shutter_open() -> void:
	play("shutter_open", 1.0, 0.0)
	duck_music(6.0, 1.4)


## Lowers the music by db for `seconds`, then fades it back.
func duck_music(db: float, seconds: float) -> void:
	if _music_player == null:
		return
	var base := MUSIC_DB
	var tw := create_tween()
	tw.tween_property(_music_player, "volume_db", base - db, 0.05)
	tw.tween_interval(seconds)
	tw.tween_property(_music_player, "volume_db", base, 0.4)


func play_fridge_open() -> void:
	play("fridge_open")


func play_barcode_beep() -> void:
	play("barcode_beep", 1.0, -3.0)


func play_broom_sweep() -> void:
	play("broom_sweep")


func play_freeze() -> void:
	play("freeze")


func play_turtle() -> void:
	play("turtle")


## Match chime: climbs the pentatonic scale as the combo grows.
func play_match(combo: int = 1) -> void:
	var step: int = PENTATONIC[clampi(combo - 1, 0, PENTATONIC.size() - 1)]
	play("match", pow(2.0, float(step) / 12.0))


func play_limited_match() -> void:
	play("limited_match")


func play_win() -> void:
	play("win")


func play_fail() -> void:
	play("fail")


func play_ice_shatter() -> void:
	play("ice_shatter")


## Starts or stops the music to match the Music setting.
## The Music and SFX buses come from res://default_bus_layout.tres, which Godot loads at
## startup. Do NOT create buses at runtime with AudioServer.add_bus(): in Godot 4.5.1 Web
## builds (Sample playback) add_bus() appends the bus in the engine but the browser-side
## bus list gets it at the wrong index (Bus.addAt(-1) -> splice(-2)), so Master and the new
## bus end up sending into each other. Web Audio silences that cycle: no music, no SFX and
## no error. The fallback below only runs if the layout file is missing.
func _ensure_buses() -> void:
	for bus_name: String in [MUSIC_BUS, SFX_BUS]:
		if AudioServer.get_bus_index(bus_name) < 0:
			push_warning("AudioManager: bus '%s' missing from default_bus_layout.tres; adding it at runtime" % bus_name)
			AudioServer.add_bus(AudioServer.bus_count)
			var idx := AudioServer.bus_count - 1
			AudioServer.set_bus_name(idx, bus_name)
			AudioServer.set_bus_send(idx, "Master")
	# Master itself is never muted or turned down by the game
	AudioServer.set_bus_mute(0, false)
	AudioServer.set_bus_volume_db(0, 0.0)


## Applies the Settings sliders / toggles to the Music and SFX buses.
func apply_volumes() -> void:
	_set_bus(MUSIC_BUS, GameManager.music_volume, GameManager.music_on)
	_set_bus(SFX_BUS, GameManager.sfx_volume, GameManager.sfx_on)
	apply_music()


func _set_bus(bus_name: String, vol: float, on: bool) -> void:
	var idx := AudioServer.get_bus_index(bus_name)
	if idx < 0:
		return
	AudioServer.set_bus_mute(idx, not on or vol <= 0.001)
	AudioServer.set_bus_volume_db(idx, linear_to_db(maxf(vol, 0.001)))


func apply_music() -> void:
	if _music_player == null or _music_player.stream == null:
		return
	if GameManager.music_on and not _music_player.playing:
		_music_player.play()
	elif not GameManager.music_on and _music_player.playing:
		_music_player.stop()


# =================================================================== files

## Replaces procedural sounds with res://assets/audio/<name>.ogg / .wav when present.
func _load_overrides() -> void:
	for key: String in _sounds.keys():
		var stream := _try_load(key)
		if stream != null:
			_sounds[key] = stream


func _try_load(key: String) -> AudioStream:
	for ext in [".ogg", ".wav"]:
		var path: String = AUDIO_DIR + key + ext
		if ResourceLoader.exists(path):
			var res = load(path)
			if res is AudioStream:
				return res
	return null


# =================================================================== synthesis

func _rand() -> float:
	_noise_state = (_noise_state * 1103515245 + 12345) & 0x7fffffff
	return float(_noise_state) / float(0x7fffffff) * 2.0 - 1.0


func _build_sounds() -> void:
	_sounds["pick"] = _make_wav(0.07, func(t: float) -> float:
		return sin(TAU * 880.0 * t) * exp(-t * 70.0) * 0.5 + _rand() * exp(-t * 200.0) * 0.15)
	_sounds["place"] = _make_wav(0.12, func(t: float) -> float:
		return sin(TAU * 420.0 * t * (1.0 - t * 2.0)) * exp(-t * 38.0) * 0.6 + _rand() * exp(-t * 160.0) * 0.25)
	_sounds["slide"] = _make_wav(0.22, func(t: float) -> float:
		return _rand() * 0.12 * sin(PI * t / 0.22) + sin(TAU * (200.0 + 300.0 * t) * t) * 0.15 * exp(-t * 10.0))
	_sounds["match"] = _make_wav(0.5, func(t: float) -> float:
		var v := 0.0
		var notes := [523.25, 659.25, 783.99]
		for i in 3:
			var start := float(i) * 0.06
			if t >= start:
				var lt := t - start
				v += (sin(TAU * notes[i] * lt) + 0.3 * sin(TAU * notes[i] * 2.0 * lt)) * exp(-lt * 7.0) * 0.28
		return v)
	_sounds["limited_match"] = _make_wav(1.3, func(t: float) -> float:
		# bright golden arpeggio + bell shimmer
		var v := 0.0
		var notes := [783.99, 987.77, 1174.66, 1567.98, 1975.53]
		for i in notes.size():
			var start := float(i) * 0.08
			if t >= start:
				var lt := t - start
				v += (sin(TAU * notes[i] * lt) + 0.5 * sin(TAU * notes[i] * 2.01 * lt)) * exp(-lt * 3.2) * 0.17
		v += sin(TAU * 3135.96 * t) * (0.5 + 0.5 * sin(TAU * 14.0 * t)) * exp(-t * 2.5) * 0.05
		return v)
	_sounds["unlock"] = _make_wav(0.35, func(t: float) -> float:
		return _rand() * exp(-t * 18.0) * 0.5 + sin(TAU * 140.0 * t) * exp(-t * 12.0) * 0.4 + sin(TAU * 1200.0 * t) * exp(-t * 30.0) * 0.15)
	_sounds["shutter_open"] = _make_shutter()
	_sounds["fridge_open"] = _make_wav(0.75, func(t: float) -> float:
		# latch click, then the glass door sliding on its rail, with a cold hum
		var latch := (_rand() * 0.6 + sin(TAU * 2100.0 * t) * 0.4) * exp(-t * 90.0)
		var slide := 0.0
		if t > 0.06:
			var st := t - 0.06
			slide = _rand() * 0.16 * sin(PI * minf(st / 0.6, 1.0)) * (0.7 + 0.3 * sin(TAU * 40.0 * st))
		var hum := sin(TAU * 120.0 * t) * 0.06 * smoothstep(0.0, 0.3, t)
		var seal := 0.0
		if t > 0.62:
			seal = sin(TAU * 520.0 * (t - 0.62)) * exp(-(t - 0.62) * 40.0) * 0.25
		return latch + slide + hum + seal)
	_sounds["barcode_beep"] = _make_wav(0.16, func(t: float) -> float:
		var env := 1.0 if t < 0.13 else exp(-(t - 0.13) * 200.0)
		return (sin(TAU * 1850.0 * t) * 0.7 + sin(TAU * 3700.0 * t) * 0.12) * 0.32 * env * smoothstep(0.0, 0.004, t))
	var lp := [0.0]
	_sounds["broom_sweep"] = _make_wav(0.55, func(t: float) -> float:
		# a soft brushed "swoosh": low-passed noise with a rising swell
		lp[0] = lp[0] * 0.82 + _rand() * 0.18
		var env := sin(PI * clampf(t / 0.55, 0.0, 1.0))
		env *= env
		return lp[0] * 1.6 * env + _rand() * 0.05 * env)
	_sounds["freeze"] = _make_wav(0.7, func(t: float) -> float:
		var v := (sin(TAU * 1568.0 * t) + sin(TAU * 2093.0 * t)) * 0.15 * exp(-t * 5.0)
		v += sin(TAU * (2600.0 + 400.0 * sin(TAU * 9.0 * t)) * t) * 0.05 * exp(-t * 3.0)
		return v)
	_sounds["turtle"] = _make_wav(0.8, func(t: float) -> float:
		# a slow, lazy downward "bwoooo" with a wobble
		var f := 330.0 - 150.0 * t + 12.0 * sin(TAU * 6.0 * t)
		return (sin(TAU * f * t) * 0.35 + sin(TAU * f * 0.5 * t) * 0.15) * smoothstep(0.0, 0.05, t) * exp(-t * 2.2))
	_sounds["ice_shatter"] = _make_wav(0.6, func(t: float) -> float:
		var crack := _rand() * exp(-t * 22.0) * 0.55
		var tinkle := 0.0
		for k in 5:
			var start := 0.03 + float(k) * 0.07
			if t >= start:
				var lt := t - start
				tinkle += sin(TAU * (2400.0 + 450.0 * float(k)) * lt) * exp(-lt * 25.0) * 0.12
		return crack + tinkle)
	_sounds["invalid"] = _make_wav(0.16, func(t: float) -> float:
		return signf(sin(TAU * 150.0 * t)) * 0.18 * exp(-t * 14.0))
	_sounds["undo"] = _make_wav(0.15, func(t: float) -> float:
		return sin(TAU * (700.0 - 1800.0 * t) * t) * exp(-t * 18.0) * 0.4)
	_sounds["shuffle"] = _make_wav(0.4, func(t: float) -> float:
		return _rand() * 0.2 * sin(PI * t / 0.4) * (0.5 + 0.5 * sin(TAU * 18.0 * t)))
	_sounds["win"] = _make_wav(1.1, func(t: float) -> float:
		var v := 0.0
		var notes := [523.25, 659.25, 783.99, 1046.5]
		for i in 4:
			var start := float(i) * 0.13
			if t >= start:
				var lt := t - start
				var d := 3.0 if i == 3 else 9.0
				v += (sin(TAU * notes[i] * lt) + 0.4 * sin(TAU * notes[i] * 1.5 * lt)) * exp(-lt * d) * 0.25
		return v)
	_sounds["fail"] = _make_wav(0.9, func(t: float) -> float:
		var v := 0.0
		var notes := [392.0, 329.63, 261.63]
		for i in 3:
			var start := float(i) * 0.22
			if t >= start:
				var lt := t - start
				v += sin(TAU * notes[i] * lt) * exp(-lt * 5.0) * 0.3
		return v)
	_sounds["lose"] = _sounds["fail"]
	_sounds["paint"] = _make_wav(0.45, func(t: float) -> float:
		return _rand() * 0.35 * exp(-t * 9.0) * (0.6 + 0.4 * sin(TAU * 30.0 * t)) + sin(TAU * (300.0 + 500.0 * t) * t) * 0.2 * exp(-t * 6.0))
	_sounds["flip"] = _make_wav(0.2, func(t: float) -> float:
		return sin(TAU * (500.0 + 1400.0 * t) * t) * exp(-t * 14.0) * 0.4)
	_sounds["tick"] = _make_wav(0.05, func(t: float) -> float:
		return sin(TAU * 1300.0 * t) * exp(-t * 90.0) * 0.35)


## Heavy metallic rolling security shutter, rendered sample by sample (stateful
## filters, so it can't use _make_wav's stateless callback):
##   1. clatter: band-pass filtered noise bursts, one per corrugated slat passing over
##      the roller, getting faster as the shutter speeds up (0.03 - 0.74 s)
##   2. a low-mid rumble of the slats in their side tracks
##   3. short inharmonic metal "clink" rings on some slats
##   4. a heavy mechanical thud + latch clack when it slams open at the top (0.76 s),
##      timed to the end of ShutterOverlay.open()
## The result is normalised and softly saturated so it is loud but never clips.
func _make_shutter() -> AudioStreamWAV:
	var dur := 1.35
	var n := int(dur * RATE)
	var buf := PackedFloat32Array()
	buf.resize(n)
	var roll_start := 0.03
	var roll_end := 0.74
	var slam := 0.76
	# slat hit times: rate rises from 14 to 34 per second
	var hits: Array = []
	var ht := roll_start
	while ht < roll_end:
		hits.append(ht)
		var u := (ht - roll_start) / (roll_end - roll_start)
		ht += 1.0 / lerpf(14.0, 34.0, u) * (0.9 + 0.2 * (_rand() * 0.5 + 0.5))
	# per-hit ring partials (inharmonic, like thin steel)
	var rings: Array = []
	for i in hits.size():
		if i % 3 == 0 or _rand() > 0.55:
			var f0 := 1650.0 + 700.0 * (_rand() * 0.5 + 0.5)
			rings.append([hits[i], f0, 0.05 + 0.04 * (_rand() * 0.5 + 0.5)])
	# state-variable band-pass filters
	var lo1 := 0.0
	var bp1 := 0.0
	var lo2 := 0.0
	var bp2 := 0.0
	var lo3 := 0.0
	var bp3 := 0.0
	var hit_i := 0
	var last_hit := -1.0
	for i in n:
		var t := float(i) / float(RATE)
		while hit_i < hits.size() and float(hits[hit_i]) <= t:
			last_hit = float(hits[hit_i])
			hit_i += 1
		var v := 0.0
		# 1. clatter bursts through a ~650 Hz band-pass (corrugated metal, low-mid)
		var env := 0.0
		if last_hit >= 0.0 and t < roll_end + 0.05:
			var dt := t - last_hit
			env = exp(-dt * 55.0) + 0.35 * exp(-maxf(dt - 0.012, 0.0) * 90.0) * float(dt > 0.012)
		var noise := _rand()
		var f1 := 2.0 * sin(PI * 650.0 / RATE)
		var h1 := noise * env - lo1 - 0.9 * bp1
		bp1 += f1 * h1
		lo1 += f1 * bp1
		v += bp1 * 1.6
		# a brighter rattle band (~2.4 kHz) for the slat edges
		var f2 := 2.0 * sin(PI * 2400.0 / RATE)
		var h2 := noise * env * 0.6 - lo2 - 1.1 * bp2
		bp2 += f2 * h2
		lo2 += f2 * bp2
		v += bp2 * 0.7
		# 2. rumble in the side tracks
		if t > roll_start and t < roll_end + 0.08:
			var ru := sin(PI * clampf((t - roll_start) / (roll_end + 0.08 - roll_start), 0.0, 1.0))
			var f3 := 2.0 * sin(PI * 120.0 / RATE)
			var h3 := noise * 0.5 - lo3 - 1.2 * bp3
			bp3 += f3 * h3
			lo3 += f3 * bp3
			v += (lo3 * 1.4 + sin(TAU * 58.0 * t) * 0.12) * ru
		# 3. metal clink rings
		for r: Array in rings:
			var rt := t - float(r[0])
			if rt >= 0.0 and rt < 0.25:
				var f0: float = r[1]
				var a: float = r[2]
				v += (sin(TAU * f0 * rt) + 0.6 * sin(TAU * f0 * 2.76 * rt) + 0.35 * sin(TAU * f0 * 5.4 * rt)) * exp(-rt * 26.0) * a
		# 4. heavy thud + latch clack at the top
		if t >= slam:
			var st := t - slam
			var pitch := 62.0 + 40.0 * exp(-st * 30.0)
			v += sin(TAU * pitch * st) * exp(-st * 9.0) * 0.95
			v += sin(TAU * 131.0 * st) * exp(-st * 16.0) * 0.35
			v += noise * exp(-st * 70.0) * 0.55
			# latch clack a beat later: sharp, bright, then a short ring
			var lt := st - 0.07
			if lt >= 0.0:
				v += noise * exp(-lt * 160.0) * 0.6
				v += (sin(TAU * 1850.0 * lt) + 0.5 * sin(TAU * 3120.0 * lt)) * exp(-lt * 38.0) * 0.22
		buf[i] = v
	# normalise to a safe peak
	var peak := 0.0001
	for i2 in n:
		peak = maxf(peak, absf(buf[i2]))
	var gain := 0.95 / peak
	var data := PackedByteArray()
	data.resize(n * 2)
	for i3 in n:
		var tail := clampf(float(n - i3) / 400.0, 0.0, 1.0)
		# gentle tanh saturation: lifts the rattle so it reads as heavy metal, no clipping
		var y := tanh(buf[i3] * gain * 1.8) / tanh(1.8)
		data.encode_s16(i3 * 2, int(clampf(y * 0.95 * tail, -1.0, 1.0) * 32000.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = RATE
	w.stereo = false
	w.data = data
	return w


func _make_wav(duration: float, gen: Callable) -> AudioStreamWAV:
	var n := int(duration * RATE)
	var data := PackedByteArray()
	data.resize(n * 2)
	for i in n:
		var t := float(i) / float(RATE)
		var v: float = gen.call(t)
		# short fade-out to avoid clicks
		var tail := clampf(float(n - i) / 200.0, 0.0, 1.0)
		data.encode_s16(i * 2, int(clampf(v * tail, -1.0, 1.0) * 30000.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = RATE
	w.stereo = false
	w.data = data
	return w


# =================================================================== music

func _start_music() -> void:
	var bgm: AudioStream = null
	if ResourceLoader.exists(BGM_PATH):
		bgm = load(BGM_PATH) as AudioStream
	if bgm == null:
		bgm = _try_load("music")
	if bgm is AudioStreamMP3:
		(bgm as AudioStreamMP3).loop = true
	elif bgm is AudioStreamOggVorbis:
		(bgm as AudioStreamOggVorbis).loop = true
	_music_player.stream = bgm if bgm != null else _make_music()
	_music_player.volume_db = MUSIC_DB
	apply_music()


## Web autoplay: browsers keep audio locked until a real user gesture, so the first
## click / touch / key press explicitly (re)starts the BGM instead of relying on _ready().
func _input(event: InputEvent) -> void:
	if _unlocked_by_input:
		return
	var is_press: bool = (event is InputEventMouseButton and event.pressed) \
		or (event is InputEventScreenTouch and event.pressed) \
		or (event is InputEventKey and event.pressed)
	if not is_press:
		return
	_unlocked_by_input = true
	if _music_player == null:
		return
	if _music_player.stream == null:
		_start_music()   # the first tap came before the 0.3 s startup timer
	if GameManager.music_on and _music_player.stream != null:
		if OS.has_feature("web"):
			# explicit play() inside the gesture so the browser starts it for sure
			_music_player.play(_music_player.get_playback_position() if _music_player.playing else 0.0)
		elif not _music_player.playing:
			_music_player.play()
	var bgm := _music_player
	print("BGM playing: ", bgm.playing, " stream: ", bgm.stream, " bus: ", bgm.bus,
		" buses: ", _bus_summary())


func _bus_summary() -> String:
	var parts: PackedStringArray = []
	for i in AudioServer.bus_count:
		parts.append("%s(%.1fdB%s->%s)" % [AudioServer.get_bus_name(i), AudioServer.get_bus_volume_db(i),
			" MUTED" if AudioServer.is_bus_mute(i) else "", AudioServer.get_bus_send(i)])
	return ", ".join(parts)


func is_bgm_loaded() -> bool:
	return _music_player != null and _music_player.stream != null and _music_player.stream.resource_path == BGM_PATH


## A lazy, loopable 8-bar "elevator music" groove: soft electric-piano chords, a walking
## bass and a light shaker. Rendered once into a looping AudioStreamWAV.
func _make_music() -> AudioStreamWAV:
	var rate := 16000
	var bpm := 92.0
	var beat := 60.0 / bpm
	var chords := [[261.63, 329.63, 392.0, 493.88], [220.0, 261.63, 329.63, 392.0],
		[174.61, 220.0, 261.63, 329.63], [196.0, 246.94, 293.66, 349.23]]
	var bass := [65.41, 82.41, 98.0, 82.41, 55.0, 65.41, 82.41, 65.41, 43.65, 55.0, 65.41, 55.0, 49.0, 61.74, 73.42, 61.74]
	var beats := 16
	var n := int(beat * beats * rate)
	var data := PackedByteArray()
	data.resize(n * 2)
	var noise_state := 12345
	for i in n:
		var t := float(i) / float(rate)
		var b := int(t / beat)
		var tb := t - float(b) * beat
		var chord: Array = chords[(b / 4) % 4]
		var v := 0.0
		var stab_t := t - float(b - b % 2) * beat
		var env := exp(-stab_t * 2.2) * 0.07
		for f: float in chord:
			v += (sin(TAU * f * t) + 0.25 * sin(TAU * f * 2.0 * t)) * env
		var bf: float = bass[b % bass.size()]
		v += sin(TAU * bf * t) * exp(-tb * 3.0) * 0.22
		noise_state = (noise_state * 1103515245 + 12345) & 0x7fffffff
		var noise := float(noise_state) / float(0x7fffffff) * 2.0 - 1.0
		var off := tb - beat * 0.5
		if off >= 0.0:
			v += noise * exp(-off * 40.0) * 0.05
		data.encode_s16(i * 2, int(clampf(v, -1.0, 1.0) * 30000.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = rate
	w.stereo = false
	w.data = data
	w.loop_mode = AudioStreamWAV.LOOP_FORWARD
	w.loop_begin = 0
	w.loop_end = n
	return w
