class_name Sounds
extends RefCounted
## Makes simple placeholder sounds in code, until there are recorded ones.

const RATE := 22050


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
