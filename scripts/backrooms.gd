class_name Backrooms
extends Node3D
## The second map: a maze of yellow rooms with low ceilings and buzzing lights.
## The lights fail twice a round.

const CELLS := 6
const CELL_SIZE := GreyboxLevel.HALF_SIZE * 2.0 / CELLS
const HEIGHT := 3.2
const THICKNESS := 0.4
const POST := 0.5

## What is between neighbouring rooms:
##   .  nothing           #  a wall
##   d  a wide doorway    l, r  a doorway to one side
##   c  a crawl hole      s  a gap to squeeze through
## The brute can't use the last two. ACROSS has a row for each row of rooms, for
## the walls between left and right neighbours. DOWN has the walls between rows.
const ACROSS: Array[String] = ["llddr", "c#drc", "dddc.", "scl..", "lcldc", "crc#."]
const DOWN: Array[String] = ["r#s##s", "rc#dd#", "l#lrdl", "d####r", "cddcdl"]
## Rooms that the brute can't get into, by column and row. Each has two exits.
const CLOSETS: Array[Vector2i] = [
	Vector2i(1, 1), Vector2i(5, 1), Vector2i(1, 3), Vector2i(0, 5), Vector2i(3, 5)
]
## Rooms with a padded pillar to climb.
const PILLARS: Array[Vector2i] = [
	Vector2i(2, 0), Vector2i(4, 1), Vector2i(0, 2), Vector2i(3, 2), Vector2i(5, 3),
	Vector2i(2, 4), Vector2i(4, 4), Vector2i(4, 5)
]
const DOOR_WIDTH := 3.0
const DOOR_SHIFT := 2.0
const CRAWL_WIDTH := 1.4
const GAP_WIDTH := 1.2

## When the lights are out, in seconds from the start of a round.
const OUTAGES: Array[Vector2] = [Vector2(16, 23), Vector2(38, 47)]
const WARNING_SECONDS := 1.6
const DARK := 0.06
const LIGHT_COLOR := Color(1.0, 0.96, 0.78)

## How far a pattern goes before it repeats, in metres.
const PATTERN_SIZE := 1.6
const PIXELS := 64

var _map: LevelMap
var _level: GreyboxLevel
var _light_material := StandardMaterial3D.new()
var _buzz := AudioStreamPlayer.new()
## One for each quarter of the map, so that quarters out of view cost nothing.
var _walls: Array[SurfaceTool] = []


func build(level: GreyboxLevel, map: LevelMap) -> void:
	_level = level
	_map = map
	map.is_flat = true
	map.backrooms = self
	map.root.add_child(self)
	for i in 4:
		_walls.append(_start_mesh())
	_build_shell()
	_build_rooms()
	_build_lights()
	var paper := _make_material(_paint_wallpaper())
	for wall in _walls:
		_finish_mesh(wall, paper)
	_place_everyone()
	_buzz.stream = Sounds.buzz()
	_buzz.autoplay = true
	_buzz.volume_db = -80.0
	add_child(_buzz)


## Stops the bots from planning routes into rooms that the brute can't enter.
func block_closets() -> void:
	for closet in CLOSETS:
		var corner := _get_middle(closet) - Vector3(1, 0, 1) * CELL_SIZE * 0.5
		var first := _level.get_cell(corner)
		var count := ceili(CELL_SIZE / GreyboxLevel.CELL)
		var region := Rect2i(first, Vector2i.ONE * count)
		_map.big_grid.fill_solid_region(region.intersection(_map.big_grid.region))


## How bright the lights are at a moment in the round, from 0 to 1. It is the same
## for every player. They blink slowly before they fail: fast flashing could be
## dangerous for some people.
static func get_power(round_time: float) -> float:
	for outage in OUTAGES:
		var until := outage.x - round_time
		if until <= 0.0 and round_time < outage.y:
			return DARK
		if until > 0.0 and until < WARNING_SECONDS:
			return 0.5 if fmod(until, 0.8) < 0.4 else 1.0
	return 1.0


func show_power(power: float) -> void:
	_light_material.albedo_color = LIGHT_COLOR * maxf(power, 0.12)
	_buzz.volume_db = lerpf(-60.0, -24.0, power)


## The buzz stops while nobody is in the map.
func silence() -> void:
	_buzz.volume_db = -80.0


func _build_shell() -> void:
	var half := GreyboxLevel.HALF_SIZE
	var width := half * 2.0
	_level.add_solid(Vector3(0, -1, 0), Vector3(width, 1, width))
	_level.add_solid(Vector3(0, HEIGHT, 0), Vector3(width, 1, width))
	for side: float in [-1.0, 1.0]:
		var edge := (half + 0.5) * side
		_level.add_solid(Vector3(edge, 0, 0), Vector3(1, HEIGHT, width))
		_level.add_solid(Vector3(0, 0, edge), Vector3(width, HEIGHT, 1))
		for facing: Vector3 in [Vector3.RIGHT * -side, Vector3.BACK * -side]:
			var across := Vector3.UP.cross(facing) * width
			var start := -facing * half - across * 0.5
			_add_face(_walls[0 if side < 0.0 else 3], start, across, Vector3.UP * HEIGHT, 1.0)

	var carpet := _start_mesh()
	var corner := Vector3(-half, 0, -half)
	_add_face(carpet, corner, Vector3.BACK * width, Vector3.RIGHT * width, 1.0)
	_finish_mesh(carpet, _make_material(_paint_carpet()))
	var ceiling := _start_mesh()
	corner.y = HEIGHT
	_add_face(ceiling, corner, Vector3.RIGHT * width, Vector3.BACK * width, 1.0)
	_finish_mesh(ceiling, _make_material(_paint_ceiling()))


func _build_rooms() -> void:
	for row in CELLS:
		for column in CELLS:
			var middle := _get_middle(Vector2i(column, row))
			if column < CELLS - 1:
				var place := middle + Vector3.RIGHT * CELL_SIZE * 0.5
				_build_wall(ACROSS[row][column], place, Vector3.BACK)
			if row < CELLS - 1:
				var place := middle + Vector3.BACK * CELL_SIZE * 0.5
				_build_wall(DOWN[row][column], place, Vector3.RIGHT)
			if column < CELLS - 1 and row < CELLS - 1:
				# Posts tidy up the corners where walls meet.
				var corner := middle + Vector3(1, 0, 1) * CELL_SIZE * 0.5
				_add_block(corner, Vector3(POST, HEIGHT, POST))
	for pillar in PILLARS:
		var base := _get_middle(pillar) + Vector3(2.4, 0, -2.4)
		var size := Vector3(0.9, HEIGHT, 0.9)
		_level.add_solid(base, size, GreyboxLevel.Surface.CLIMBABLE)
		_level.add_looks(base, size, GreyboxLevel.Surface.CLIMBABLE)
	for closet in CLOSETS:
		_map.escape_spots.append(_get_middle(closet) + Vector3.UP * 0.75)
	_level.add_scrawl("IT HEARS YOU", _get_middle(Vector2i(2, 2)) + Vector3(0, 1.7, -4.4), 0.0)
	_level.add_scrawl("CRAWL", _get_middle(Vector2i(0, 4)) + Vector3(0, 1.75, 4.4), PI)
	var far_wall := _get_middle(Vector2i(5, 2)) + Vector3(4.6, 1.7, 0)
	_level.add_scrawl("THERE IS NO EXIT", far_wall, -PI / 2.0)


## `middle` is halfway along the wall, and `along` is the way that it runs.
func _build_wall(kind: String, middle: Vector3, along: Vector3) -> void:
	var from := -CELL_SIZE * 0.5
	var to := CELL_SIZE * 0.5
	if kind == ".":
		return
	if kind == "#":
		_add_wall(middle, along, from, to, 0.0)
		return
	var width := DOOR_WIDTH
	var shift := 0.0
	if kind == "l":
		shift = -DOOR_SHIFT
	elif kind == "r":
		shift = DOOR_SHIFT
	elif kind == "c":
		width = CRAWL_WIDTH
	elif kind == "s":
		width = GAP_WIDTH
	_add_wall(middle, along, from, shift - width * 0.5, 0.0)
	_add_wall(middle, along, shift + width * 0.5, to, 0.0)
	if kind == "c":
		_add_wall(middle, along, -width * 0.5, width * 0.5, GreyboxLevel.CRAWL_HEIGHT)


## Part of a wall, from one distance along it to another. `bottom` is its height
## above the floor.
func _add_wall(middle: Vector3, along: Vector3, from: float, to: float, bottom: float) -> void:
	var base := middle + along * (from + to) * 0.5 + Vector3.UP * bottom
	var thick := Vector3(along.z, 0, along.x) * THICKNESS
	_add_block(base, along * (to - from) + thick + Vector3.UP * (HEIGHT - bottom))


## A solid, wallpapered box that reaches the ceiling.
func _add_block(base: Vector3, size: Vector3) -> void:
	_level.add_solid(base, size)
	var quarter := (1 if base.x > 0.0 else 0) + (2 if base.z > 0.0 else 0)
	var builder := _walls[quarter]
	for facing: Vector3 in [Vector3.RIGHT, Vector3.LEFT, Vector3.BACK, Vector3.FORWARD]:
		var across := Vector3.UP.cross(facing) * absf(Vector3.UP.cross(facing).dot(size))
		var out := facing * absf(facing.dot(size)) * 0.5
		# Two brightnesses make corners easier to see.
		var shade := 1.0 if absf(facing.x) > 0.5 else 0.84
		_add_face(builder, base + out - across * 0.5, across, Vector3.UP * size.y, shade)
	if base.y > 0.0:
		var corner := base - Vector3(size.x, 0, size.z) * 0.5
		_add_face(builder, corner, Vector3.RIGHT * size.x, Vector3.BACK * size.z, 0.6)


func _build_lights() -> void:
	var panels := _start_mesh()
	for row in CELLS:
		for column in CELLS:
			for side: float in [-1.0, 1.0]:
				# A few have been dead for years.
				if (row * 5 + column * 3 + int(side)) % 6 == 0:
					continue
				var middle := _get_middle(Vector2i(column, row)) + Vector3(2.3 * side, 0, 0)
				var corner := middle + Vector3(-0.3, HEIGHT - 0.015, -0.8)
				_add_face(panels, corner, Vector3.RIGHT * 0.6, Vector3.BACK * 1.6, 1.0)
	_light_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_light_material.albedo_color = LIGHT_COLOR
	_finish_mesh(panels, _light_material)


func _place_everyone() -> void:
	for room: Vector2i in [
		Vector2i(3, 3), Vector2i(1, 2), Vector2i(4, 2), Vector2i(2, 5),
		Vector2i(5, 4), Vector2i(1, 4), Vector2i(4, 0), Vector2i(2, 3)
	]:
		_map.player_starts.append(_get_middle(room) + Vector3.UP)
	for room: Vector2i in [Vector2i(3, 4), Vector2i(2, 2), Vector2i(5, 5)]:
		_map.bot_starts.append(_get_middle(room))
	_map.brute_start = _get_middle(Vector2i(0, 0))
	for room: Vector2i in [
		Vector2i(3, 3), Vector2i(1, 0), Vector2i(3, 1), Vector2i(5, 0), Vector2i(0, 2),
		Vector2i(4, 3), Vector2i(1, 5), Vector2i(2, 4), Vector2i(5, 5), Vector2i(1, 1)
	]:
		_map.scrap_spots.append(_get_middle(room) + Vector3(1.2, 0, 1.6))


## The middle of a room's floor. `room` is its column and row.
func _get_middle(room: Vector2i) -> Vector3:
	var half := GreyboxLevel.HALF_SIZE
	return Vector3((room.x + 0.5) * CELL_SIZE - half, 0, (room.y + 0.5) * CELL_SIZE - half)


func _start_mesh() -> SurfaceTool:
	var builder := SurfaceTool.new()
	builder.begin(Mesh.PRIMITIVE_TRIANGLES)
	return builder


func _finish_mesh(builder: SurfaceTool, material: Material) -> void:
	var part := MeshInstance3D.new()
	part.mesh = builder.commit()
	part.material_override = material
	add_child(part)


## A flat rectangle. It faces the way that `across` x `up` points.
func _add_face(
	builder: SurfaceTool, corner: Vector3, across: Vector3, up: Vector3, shade: float
) -> void:
	var normal := across.cross(up).normalized()
	var right := across.normalized()
	var above := up.normalized()
	var top := corner + up
	for point: Vector3 in [corner, top, top + across, corner, top + across, corner + across]:
		builder.set_normal(normal)
		builder.set_uv(Vector2(point.dot(right), -point.dot(above)) / PATTERN_SIZE)
		# Walls get grubbier towards the floor.
		var is_low := absf(normal.y) < 0.5 and point.y < 0.1
		builder.set_color(Color.WHITE * (shade * (0.72 if is_low else 1.0)))
		builder.add_vertex(point)


func _make_material(picture: Image) -> StandardMaterial3D:
	picture.generate_mipmaps()
	var material := StandardMaterial3D.new()
	material.albedo_texture = ImageTexture.create_from_image(picture)
	material.vertex_color_use_as_albedo = true
	material.roughness = 1.0
	return material


## Faded yellow, with stripes and little arrows.
func _paint_wallpaper() -> Image:
	var paper := Color(0.8, 0.71, 0.37)
	var mark := Color(0.68, 0.58, 0.27)
	var image := Image.create_empty(PIXELS, PIXELS, false, Image.FORMAT_RGBA8)
	for y in PIXELS:
		for x in PIXELS:
			var across := x % 16
			var is_stripe := across < 2
			var is_arrow := absi(across - 9) == (y % 16) / 2 and y % 16 < 9
			var color := mark if is_stripe or is_arrow else paper
			image.set_pixel(x, y, color.darkened(randf_range(0.0, 0.06)))
	return image


func _paint_carpet() -> Image:
	var image := Image.create_empty(PIXELS, PIXELS, false, Image.FORMAT_RGBA8)
	for y in PIXELS:
		for x in PIXELS:
			image.set_pixel(x, y, Color(0.5, 0.42, 0.24).darkened(randf_range(0.0, 0.35)))
	return image


## Speckled tiles in a grid.
func _paint_ceiling() -> Image:
	var tile := Color(0.79, 0.76, 0.62)
	var image := Image.create_empty(PIXELS, PIXELS, false, Image.FORMAT_RGBA8)
	for y in PIXELS:
		for x in PIXELS:
			var is_gap := x % 32 < 1 or y % 32 < 1
			var spots := 0.3 if randf() < 0.05 else randf_range(0.0, 0.05)
			image.set_pixel(x, y, tile.darkened(0.45 if is_gap else spots))
	return image
