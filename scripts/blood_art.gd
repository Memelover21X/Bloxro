class_name BloodArt
extends RefCounted
## Paints blood splatter pictures in code, and shares them between effects.

const COUNT := 3
const PIXELS := 64
const FRESH := Color(0.4, 0.008, 0.012)
const DARK := Color(0.16, 0.0, 0.004)

static var _textures: Array[ImageTexture] = []
static var _stains: Array[StandardMaterial3D] = []


## Paints one more picture. Call this COUNT times while loading, on separate
## frames, so that the first wound doesn't cause a stutter.
static func prepare_next() -> void:
	if _textures.size() >= COUNT:
		return
	var random := RandomNumberGenerator.new()
	random.seed = 11 + _textures.size()
	var texture := ImageTexture.create_from_image(paint(random))
	_textures.append(texture)
	var stain := StandardMaterial3D.new()
	stain.albedo_texture = texture
	# Hard edges are much cheaper for a headset than see-through ones.
	stain.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	stain.alpha_scissor_threshold = 0.45
	stain.roughness = 0.12
	stain.metallic_specular = 0.7
	_stains.append(stain)


static func _prepare_all() -> void:
	while _textures.size() < COUNT:
		prepare_next()


static func get_texture(index: int) -> ImageTexture:
	_prepare_all()
	return _textures[index % COUNT]


## A wet, shiny stain for floors and walls.
static func get_stain(index: int) -> StandardMaterial3D:
	_prepare_all()
	return _stains[index % COUNT]


## A ragged blob with streaks and droplets thrown outwards from it.
static func paint(random: RandomNumberGenerator) -> Image:
	var waves: Array[Vector3] = []
	for i in 9:
		var strength := random.randf_range(0.02, 0.24) / (1.0 + i * 0.35)
		waves.append(Vector3(i * 2 + 1 + i % 3, strength, random.randf_range(0.0, TAU)))
	var drops: Array[Vector3] = []
	for i in 42:
		var angle := random.randf_range(0.0, TAU)
		var distance := random.randf_range(0.2, 0.43)
		var reach := Vector2(cos(angle), sin(angle)) * distance
		# Mostly specks, with a few big ones.
		var size := lerpf(0.005, 0.034, pow(random.randf_range(0.0, 1.0), 3.0))
		drops.append(Vector3(reach.x, reach.y, size))

	var image := Image.create_empty(PIXELS, PIXELS, false, Image.FORMAT_RGBA8)
	for y in PIXELS:
		for x in PIXELS:
			var at := Vector2(x + 0.5, y + 0.5) / PIXELS - Vector2(0.5, 0.5)
			var depth := _measure_depth(at, waves, drops)
			# Thicker, so darker, towards the middle.
			var color := FRESH.lerp(DARK, clampf(1.0 - at.length() * 5.5, 0.0, 1.0))
			color.a = clampf(depth * PIXELS * 0.6 + 0.5, 0.0, 1.0)
			image.set_pixel(x, y, color)
	return image


## How far inside the blood a point is. Below zero is outside.
static func _measure_depth(at: Vector2, waves: Array[Vector3], drops: Array[Vector3]) -> float:
	var angle := atan2(at.y, at.x)
	var edge := 1.0
	for wave in waves:
		edge += wave.y * sin(wave.x * angle + wave.z)
	var depth := 0.2 * edge - at.length()
	for drop in drops:
		var away := Vector2(drop.x, drop.y)
		var gap := at - away
		if gap.length_squared() > 0.008:
			continue
		# Droplets are stretched along the way they flew.
		var along := away.normalized()
		var forwards := gap.dot(along)
		var stretched := Vector2(forwards * 0.45, gap.dot(Vector2(-along.y, along.x)))
		depth = maxf(depth, drop.z - stretched.length())
	return depth
