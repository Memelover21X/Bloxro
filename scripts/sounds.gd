class_name Sounds
extends RefCounted
## Makes simple placeholder sounds in code, until there are recorded ones.

const RATE := 22050

static var _splatter: AudioStreamWAV = null
static var _shatter: AudioStreamWAV = null
static var _clang: AudioStreamWAV = null


## A low, rough growl.
static func growl() -> AudioStreamWAV:
	var samples := PackedFloat32Array()
	var phase := 0.0
	var rough := 0.0
	for i in int(RATE * 1.3):
		var time := float(i) / RATE
		phase += (62.0 + 25.0 * sin(time * 2.4)) / RATE
		rough = lerpf(rough, randf_range(-1.0, 1.0), 0.12)
		var tone := fmod(phase, 1.0) * 2.0 - 1.0
		var flutter := 0.7 + 0.3 * sin(time * 150.0)
		var fade := minf(time * 6.0, 1.0) * clampf((1.3 - time) * 2.0, 0.0, 1.0)
		samples.append((tone * 0.45 + rough * 1.2) * flutter * fade * 0.7)
	return _to_stream(samples)


## A heavy footstep.
static func thud() -> AudioStreamWAV:
	var samples := PackedFloat32Array()
	for i in int(RATE * 0.25):
		var time := float(i) / RATE
		samples.append(sin(TAU * (70.0 - 90.0 * time) * time) * exp(-time * 18.0) * 0.9)
	return _to_stream(samples)


## A wet slap. It is only made once, as it plays often.
static func splatter() -> AudioStreamWAV:
	if _splatter != null:
		return _splatter
	var samples := PackedFloat32Array()
	var smooth := 0.0
	for i in int(RATE * 0.4):
		var time := float(i) / RATE
		var muffle := lerpf(0.5, 0.06, minf(time * 6.0, 1.0))
		smooth = lerpf(smooth, randf_range(-1.0, 1.0), muffle)
		var gurgle := 0.7 + 0.3 * sin(TAU * 23.0 * time)
		var thump := sin(TAU * 85.0 * time) * exp(-time * 30.0)
		samples.append((smooth * exp(-time * 11.0) * gurgle * 1.6 + thump * 0.6) * 0.8)
	_splatter = _to_stream(samples)
	return _splatter


## Breaking glass: a crack, then a tinkle.
static func shatter() -> AudioStreamWAV:
	if _shatter == null:
		_shatter = _ring([2350.0, 3120.0, 4270.0, 5380.0], 9.0, 0.5)
	return _shatter


## An empty can hitting something.
static func clang() -> AudioStreamWAV:
	if _clang == null:
		_clang = _ring([410.0, 1130.0, 1870.0, 2690.0], 7.0, 0.25)
	return _clang


static func _ring(notes: Array[float], fade: float, crackle: float) -> AudioStreamWAV:
	var samples := PackedFloat32Array()
	for i in int(RATE * 0.5):
		var time := float(i) / RATE
		var total := randf_range(-1.0, 1.0) * crackle * exp(-time * 28.0) * 2.0
		for n in notes.size():
			total += sin(TAU * notes[n] * time) * exp(-time * (fade + n * 3.0)) * 0.22
		samples.append(total * 0.8)
	return _to_stream(samples)


## Old strip lights: mains hum with a rough edge. It loops exactly each second.
static func buzz() -> AudioStreamWAV:
	var samples := PackedFloat32Array()
	for i in RATE:
		var time := float(i) / RATE
		var hum := sin(TAU * 100.0 * time) + 0.6 * sin(TAU * 200.0 * time)
		var edge := 0.35 * sin(TAU * 700.0 * time) + 0.25 * sin(TAU * 1100.0 * time)
		samples.append((hum + edge * (0.7 + 0.3 * sin(TAU * 2.0 * time))) * 0.35)
	var stream := _to_stream(samples)
	stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
	stream.loop_end = samples.size()
	return stream


## Two soft beats.
static func heartbeat() -> AudioStreamWAV:
	var samples := PackedFloat32Array()
	for i in int(RATE * 0.35):
		var time := float(i) / RATE
		var beat := sin(TAU * 48.0 * time) * exp(-time * 22.0)
		if time > 0.17:
			beat += 0.7 * sin(TAU * 42.0 * (time - 0.17)) * exp(-(time - 0.17) * 24.0)
		samples.append(beat * 0.9)
	return _to_stream(samples)


## A quiet, uneasy hum that loops. Every part repeats exactly each 4 seconds.
static func drone() -> AudioStreamWAV:
	var samples := PackedFloat32Array()
	for i in RATE * 4:
		var time := float(i) / RATE
		var swell := 0.6 + 0.4 * sin(TAU * 0.25 * time)
		var hum := sin(TAU * 41.0 * time) + 0.7 * sin(TAU * 43.5 * time)
		samples.append((hum + 0.25 * swell * sin(TAU * 87.25 * time)) * swell * 0.35)
	var stream := _to_stream(samples)
	stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
	stream.loop_end = samples.size()
	return stream


static func _to_stream(samples: PackedFloat32Array) -> AudioStreamWAV:
	var bytes := PackedByteArray()
	bytes.resize(samples.size() * 2)
	for i in samples.size():
		bytes.encode_s16(i * 2, int(clampf(samples[i], -1.0, 1.0) * 32000.0))
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = RATE
	stream.data = bytes
	return stream
