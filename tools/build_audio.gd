extends SceneTree
## Synthesizes every sound of the game from scratch, so the project ships no third-party audio.
## Usage: godot --headless --path . --script res://tools/build_audio.gd
## Afterwards run Godot once with --import.

const RATE: int = 22050
const ROOT: String = "res://assets/audio"
const PEAK: float = 0.85

var _noise: RandomNumberGenerator = RandomNumberGenerator.new()


func _initialize() -> void:
	_noise.seed = 2026
	_build_effects()
	_build_ambience()
	_build_music()
	quit(0)


func _build_effects() -> void:
	var click: PackedFloat32Array = _silence(0.06)
	_add_tone(click, 0.0, 0.05, 1400.0, 0.6, 60.0, 0.0)
	_save("sfx/click", click)

	var door: PackedFloat32Array = _silence(0.45)
	_add_noise(door, 0.0, 0.3, 0.5, 14.0, 0.12)
	_add_tone(door, 0.16, 0.25, 95.0, 0.9, 22.0, 0.2)
	_save("sfx/door", door)

	var elevator: PackedFloat32Array = _silence(1.3)
	_add_tone(elevator, 0.0, 1.0, 880.0, 0.6, 4.0, 0.15)
	_add_tone(elevator, 0.28, 1.0, 659.26, 0.6, 4.0, 0.15)
	_save("sfx/elevator", elevator)

	var travel: PackedFloat32Array = _silence(1.1)
	_add_noise(travel, 0.0, 1.1, 0.5, 2.5, 0.06)
	for index: int in 5:
		_add_tone(travel, index * 0.16, 0.12, 130.0 + index * 14.0, 0.5, 18.0, 0.4)
	_save("sfx/travel", travel)

	var footstep: PackedFloat32Array = _silence(0.12)
	_add_noise(footstep, 0.0, 0.1, 0.8, 45.0, 0.1)
	_add_tone(footstep, 0.0, 0.1, 110.0, 0.6, 45.0, 0.0)
	_save("sfx/footstep", footstep)

	var cash: PackedFloat32Array = _silence(0.5)
	_add_tone(cash, 0.0, 0.3, 1567.98, 0.5, 14.0, 0.25)
	_add_tone(cash, 0.07, 0.4, 2093.0, 0.5, 10.0, 0.25)
	_save("sfx/cash", cash)

	_save_notes("sfx/info", [587.33, 783.99], 0.09, 0.35, 9.0)
	_save_notes("sfx/success", [523.25, 659.26, 783.99], 0.08, 0.45, 7.0)
	_save_notes("sfx/warning", [440.0, 369.99], 0.14, 0.4, 7.0)
	_save_notes("sfx/danger", [311.13, 233.08, 155.56], 0.15, 0.6, 5.0)
	_save_notes("sfx/launch", [392.0, 523.25, 659.26, 783.99, 1046.5], 0.1, 1.1, 3.0)
	_save_notes("sfx/award", [523.25, 523.25, 523.25, 659.26, 783.99, 1046.5, 1318.5], 0.13, 1.5, 2.2)


	var orb: PackedFloat32Array = _silence(0.14)
	_add_tone(orb, 0.0, 0.14, 987.77, 0.5, 34.0, 0.2)
	_add_tone(orb, 0.025, 0.11, 1479.98, 0.35, 40.0, 0.1)
	_save("sfx/orb", orb)

	var bug: PackedFloat32Array = _silence(0.2)
	_add_tone(bug, 0.0, 0.1, 246.94, 0.6, 26.0, 0.5)
	_add_tone(bug, 0.06, 0.14, 185.0, 0.6, 24.0, 0.5)
	_save("sfx/bug", bug)


## Looping beds of filtered noise with a few soft details.
func _build_ambience() -> void:
	var street: PackedFloat32Array = _create_bed(12.0, 0.02, 0.35)
	for start: float in [1.5, 5.2, 8.6]:
		_add_passing_car(street, start, 2.6, 0.05, 0.8)
	_save("ambience/street", street)

	var room: PackedFloat32Array = _create_bed(8.0, 0.012, 0.1)
	_add_hum(room, 110.0, 0.05)
	_save("ambience/room", room)

	var cafe: PackedFloat32Array = _create_bed(12.0, 0.05, 0.5)
	for index: int in 9:
		_add_tone(cafe, 0.6 + index * 1.21, 0.3, _noise.randf_range(1900.0, 3100.0), 0.05, 18.0, 0.3)
	_save("ambience/cafe", cafe)


## Chord notes are semitones from A3.
func _build_music() -> void:
	var calm_chords: Array[Array] = [[-4, 3, 8, 12], [-9, 3, 7, 10], [-2, 2, 5, 10], [-7, 0, 5, 9]]
	_save("music/calm", _create_song(calm_chords, 72.0, [0, 2, 1, 3], 0.0))
	var busy_chords: Array[Array] = [[0, 3, 7, 10], [-4, 3, 8, 12], [-9, 3, 7, 12], [-2, 2, 5, 10]]
	_save("music/busy", _create_song(busy_chords, 96.0, [0, 1, 2, 3, 2, 1, 3, 2], 0.5))


## Plays the progression twice, the second time with a denser melody.
func _create_song(chords: Array[Array], bpm: float, pattern: Array[int], drum_level: float) -> PackedFloat32Array:
	var beat: float = 60.0 / bpm
	var song: PackedFloat32Array = _silence(chords.size() * 2 * 4 * beat)
	for repeat: int in 2:
		for bar: int in chords.size():
			var start: float = (repeat * chords.size() + bar) * 4.0 * beat
			var chord: Array = chords[bar]
			for semitones: int in chord:
				_add_pad(song, start, 4.0 * beat, _to_frequency(semitones), 0.09)
			var bass: float = _to_frequency(int(chord[0]) - 12)
			_add_tone(song, start, 2.0 * beat, bass, 0.3, 1.8, 0.1)
			_add_tone(song, start + 2.5 * beat, 1.5 * beat, bass, 0.22, 2.4, 0.1)
			var steps: int = pattern.size() if repeat == 0 else 8
			for step: int in steps:
				var semitones: int = int(chord[pattern[step % pattern.size()]]) + 12
				_add_tone(song, start + step * 4.0 * beat / steps, beat * 1.6, _to_frequency(semitones), 0.13, 4.0, 0.2)
			if drum_level > 0.0:
				for index: int in 4:
					_add_tone(song, start + index * beat, 0.16, 62.0, drum_level * 0.6, 24.0, 0.0)
					_add_noise(song, start + (index + 0.5) * beat, 0.05, drum_level * 0.12, 70.0, 0.9)
	return song


# --- Synthesis ---------------------------------------------------------------------------------


func _to_frequency(semitones: int) -> float:
	return 220.0 * pow(2.0, semitones / 12.0)


func _silence(seconds: float) -> PackedFloat32Array:
	var samples: PackedFloat32Array = PackedFloat32Array()
	samples.resize(int(seconds * RATE))
	return samples


## A decaying sine with an overtone. Whatever does not fit wraps to the start, so loops stay seamless.
func _add_tone(
	samples: PackedFloat32Array, start: float, seconds: float, frequency: float, level: float, decay: float, overtone: float
) -> void:
	var offset: int = int(start * RATE)
	var count: int = int(seconds * RATE)
	for index: int in count:
		var time: float = float(index) / RATE
		var envelope: float = minf(time / 0.004, 1.0) * exp(-time * decay) * minf((count - index) / (0.01 * RATE), 1.0)
		var value: float = sin(TAU * frequency * time) + overtone * sin(TAU * frequency * 2.0 * time)
		samples[(offset + index) % samples.size()] += value * envelope * level


func _add_pad(samples: PackedFloat32Array, start: float, seconds: float, frequency: float, level: float) -> void:
	var offset: int = int(start * RATE)
	var count: int = int(seconds * RATE)
	for index: int in count:
		var time: float = float(index) / RATE
		var envelope: float = pow(maxf(sin(PI * index / count), 0.0), 0.7)
		var value: float = sin(TAU * frequency * time) + 0.6 * sin(TAU * frequency * 1.004 * time)
		samples[(offset + index) % samples.size()] += value * envelope * level


## Brightness is the share of new noise per sample: small values sound dull, 1 is plain hiss.
func _add_noise(
	samples: PackedFloat32Array, start: float, seconds: float, level: float, decay: float, brightness: float
) -> void:
	var offset: int = int(start * RATE)
	var filtered: float = 0.0
	for index: int in int(seconds * RATE):
		filtered = lerpf(filtered, _noise.randf_range(-1.0, 1.0), brightness)
		var value: float = filtered / sqrt(brightness) * exp(-float(index) / RATE * decay) * level
		samples[(offset + index) % samples.size()] += value


## Noise whose overhang is blended into its start, so it loops without a seam.
func _create_bed(seconds: float, brightness: float, level: float) -> PackedFloat32Array:
	var samples: PackedFloat32Array = _silence(seconds)
	var raw: PackedFloat32Array = _silence(seconds + 1.0)
	var blend: int = raw.size() - samples.size()
	var filtered: float = 0.0
	for index: int in raw.size():
		filtered = lerpf(filtered, _noise.randf_range(-1.0, 1.0), brightness)
		raw[index] = filtered / sqrt(brightness) * level
	for index: int in samples.size():
		samples[index] = raw[index]
		if index < blend:
			var share: float = float(index) / blend
			samples[index] = raw[index] * sqrt(share) + raw[samples.size() + index] * sqrt(1.0 - share)
	return samples


func _add_passing_car(
	samples: PackedFloat32Array, start: float, seconds: float, brightness: float, level: float
) -> void:
	var offset: int = int(start * RATE)
	var count: int = int(seconds * RATE)
	var filtered: float = 0.0
	for index: int in count:
		filtered = lerpf(filtered, _noise.randf_range(-1.0, 1.0), brightness)
		samples[(offset + index) % samples.size()] += filtered * level * pow(sin(PI * index / count), 2.0)


## Needs a whole number of periods in the loop to stay seamless.
func _add_hum(samples: PackedFloat32Array, frequency: float, level: float) -> void:
	for index: int in samples.size():
		samples[index] += sin(TAU * frequency * index / RATE) * level


func _save_notes(path: String, frequencies: Array[float], spacing: float, tail: float, decay: float) -> void:
	var samples: PackedFloat32Array = _silence(spacing * (frequencies.size() - 1) + tail)
	for index: int in frequencies.size():
		_add_tone(samples, index * spacing, tail, frequencies[index], 0.5, decay, 0.3)
	_save(path, samples)


func _save(path: String, samples: PackedFloat32Array) -> void:
	var peak: float = 0.0001
	for sample: float in samples:
		peak = maxf(peak, absf(sample))
	var bytes: PackedByteArray = PackedByteArray()
	bytes.resize(samples.size() * 2)
	for index: int in samples.size():
		bytes.encode_s16(index * 2, roundi(samples[index] / peak * PEAK * 32767.0))
	var stream: AudioStreamWAV = AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = RATE
	stream.data = bytes
	var full_path: String = "%s/%s.wav" % [ROOT, path]
	DirAccess.make_dir_recursive_absolute(full_path.get_base_dir())
	var error: Error = stream.save_to_wav(full_path)
	print("%s  %.1fs  %s" % [full_path, samples.size() / float(RATE), error_string(error)])
