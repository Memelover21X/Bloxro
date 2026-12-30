class_name GreyboxLevel
extends Node3D
## Everything solid in the game. It builds the maps and shows one at a time. This file
## has the factory, which is built from plain boxes.

enum Surface { NORMAL, CLIMBABLE, SLICK }

const COLORS := {
	Surface.NORMAL: Color(0.3, 0.31, 0.33),
	Surface.CLIMBABLE: Color(0.6, 0.26, 0.08),
	Surface.SLICK: Color(0.2, 0.42, 0.6),
}
## The room reaches this far from its middle, in metres.
const HALF_SIZE := 28.0
## A good deal less than on Earth, which is 9.8, for bigger jumps and slower falls.
const GRAVITY := 6.0
const CELL := 0.5
## Low enough for players and friendly bots, too low for the brute.
const CRAWL_HEIGHT := 1.3
## The mirror faces +X, next to where the player starts.
const MIRROR_X := -3.0
## A faint glow, so that players can still tell the walls apart in the dark.
const GLOW := {Surface.NORMAL: 0.0, Surface.CLIMBABLE: 0.05, Surface.SLICK: 0.08}
const FACTORY := 0
const BACKROOMS := 1
const LAMP_SPOTS: Array[Vector3] = [
	Vector3(-1, 4.5, 6), Vector3(-15, 5, -14), Vector3(15, 6.5, -14),
	Vector3(-18, 5, 6), Vector3(17, 5, 10), Vector3(0, 4.5, 23),
]
## How much of a sideways push slides off, instead of moving the player.
const SLIP := {Surface.NORMAL: 0.03, Surface.CLIMBABLE: 0.03, Surface.SLICK: 0.8}

## The map in use now.
var map: LevelMap = null
var map_index := -1
## The current map's boxes and hiding places. See LevelMap.
var boxes: Array[AABB] = []
var escape_spots: Array[Vector3] = []

var _maps := {}
## The map being built, or null.
var _building: LevelMap = null


func _ready() -> void:
	use_map(FACTORY)


## Builds a map without showing it. Call this while loading, as it takes a moment.
func prepare_map(index: int) -> void:
	if _maps.has(index):
		return
	_building = LevelMap.new()
	_maps[index] = _building
	if index == FACTORY:
		_build_factory()
	else:
		Backrooms.new().build(self, _building)
	_map_floor(_building.small_grid, 0.3, 1.1)
	_map_floor(_building.big_grid, 0.7, 2.4)
	if _building.backrooms != null:
		_building.backrooms.block_closets()
	_building = null


## Swaps to another map. The base and the lobby stay.
func use_map(index: int) -> void:
	if index == map_index:
		return
	prepare_map(index)
	if map != null:
		remove_child(map.root)
	map = _maps[index]
	map_index = index
	boxes = map.boxes
	escape_spots = map.escape_spots
	add_child(map.root)


func _build_factory() -> void:
	_build_room()
	_build_climbing_tower()
	_build_wall_jump_corridor()
	_build_fling_course()
	_build_slick_wall()
	_build_mirror()
	_build_escape_routes()
	_build_mood()
	_place_everyone()


## Gets a map from MapStyles ready to play in.
func set_style(style: Dictionary) -> void:
	use_map(style["map"])
	for lamp in map.lamps:
		lamp.set_style(style["lamp_color"], style["lamp_energy"])


## Adds a solid box that can be seen. `base` is the middle of its underside.
func add_box(base: Vector3, size: Vector3, surface := Surface.NORMAL) -> StaticBody3D:
	var body := add_solid(base, size, surface)
	body.add_child(_make_visual(size, surface))
	return body


## Adds a solid box that can't be seen.
func add_solid(base: Vector3, size: Vector3, surface := Surface.NORMAL) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.position = base + Vector3.UP * size.y * 0.5
	var is_inside := absf(base.x) < HALF_SIZE and absf(base.z) < HALF_SIZE and base.y >= 0.0
	if _building != null and is_inside:
		_building.boxes.append(AABB(base - Vector3(size.x, 0, size.z) * 0.5, size))
	body.collision_layer = 5 if surface == Surface.CLIMBABLE else 1
	body.collision_mask = 0
	body.set_meta("slip", SLIP[surface])
	var shape := BoxShape3D.new()
	shape.size = size
	var collider := CollisionShape3D.new()
	collider.shape = shape
	body.add_child(collider)
	_get_parent_for_parts().add_child(body)
	return body


## Adds only what a box looks like.
func add_looks(base: Vector3, size: Vector3, surface: Surface) -> void:
	var visual := _make_visual(size, surface)
	visual.position = base + Vector3.UP * size.y * 0.5
	_get_parent_for_parts().add_child(visual)


func _get_parent_for_parts() -> Node3D:
	return _building.root if _building != null else self


func _make_visual(size: Vector3, surface: Surface) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	var material := StandardMaterial3D.new()
	material.albedo_color = COLORS[surface]
	material.emission_enabled = GLOW[surface] > 0.0
	material.emission = COLORS[surface]
	material.emission_energy_multiplier = GLOW[surface]
	material.roughness = 0.05 if surface == Surface.SLICK else 0.95
	mesh.material = material
	var visual := MeshInstance3D.new()
	visual.mesh = mesh
	return visual


func _build_room() -> void:
	var width := HALF_SIZE * 2.0
	var edge := HALF_SIZE + 0.5
	add_box(Vector3(0, -1, 0), Vector3(width, 1, width))
	add_box(Vector3(0, 0, -edge), Vector3(width + 2, 14, 1))
	add_box(Vector3(0, 0, edge), Vector3(width + 2, 14, 1))
	add_box(Vector3(-edge, 0, 0), Vector3(1, 14, width))
	add_box(Vector3(edge, 0, 0), Vector3(1, 14, width))
	# Pillars to weave around at speed.
	for i in 4:
		add_box(Vector3(-3.0 + 6.0 * (i % 2), 0, 14.0 - 3.0 * i), Vector3(1, 4, 1))


## The 10 m climb from the design doc's first test.
func _build_climbing_tower() -> void:
	add_box(Vector3(0, 0, -12), Vector3(5, 10, 5), Surface.CLIMBABLE)
	# Visual handholds only, so they can't snag the hands.
	var material := _make_hold_material()
	for row in 12:
		for column in 4:
			var hold := MeshInstance3D.new()
			var mesh := BoxMesh.new()
			mesh.size = Vector3(0.3, 0.1, 0.06)
			hold.mesh = mesh
			var shift := 0.3 if row % 2 == 0 else -0.3
			hold.position = Vector3(-1.8 + 1.2 * column + shift, 0.6 + 0.8 * row, -9.48)
			hold.material_override = material
			_building.root.add_child(hold)
	add_scrawl("CLIMB 10 m\nHold grip on the wall and pull down", Vector3(0, 2.2, -9.4), 0.0)


func _build_wall_jump_corridor() -> void:
	add_box(Vector3(12, 0, -8), Vector3(0.5, 7, 8))
	add_box(Vector3(14.1, 0, -8), Vector3(0.5, 5, 8))
	add_box(Vector3(16.35, 0, -8), Vector3(4, 5, 8))
	add_scrawl("WALL JUMP\nPush off one side, then the other", Vector3(13.05, 2.6, -3.9), 0.0)


func _build_fling_course() -> void:
	for i in 4:
		var base := Vector3(-14, 0, 8.0 - 5.0 * i)
		add_box(base, Vector3(3, 2.5 + 1.5 * i, 2), Surface.CLIMBABLE)
	add_scrawl("FLING\nPull hard and let go to launch", Vector3(-14, 1.6, 9.1), 0.0)


func _build_slick_wall() -> void:
	add_box(Vector3(12, 0, 8), Vector3(6, 6, 1), Surface.SLICK)
	add_scrawl("SLICK\nYou can push off this, but not grab it", Vector3(12, 1.6, 8.6), 0.0)


## Failing lamps, hanging cables and old stains. None of it can be touched.
## Floors can only be lit by 8 lights at once, so there are few lamps.
func _build_mood() -> void:
	for spot in LAMP_SPOTS:
		var lamp := FailingLamp.new()
		lamp.position = spot
		_building.root.add_child(lamp)
		_building.lamps.append(lamp)
		_add_scenery(spot + Vector3.UP * 5.2, Vector3(0.03, 10.0, 0.03), Color(0.05, 0.05, 0.05))
	var random := RandomNumberGenerator.new()
	random.seed = 7
	for i in 24:
		var at := Vector3(random.randf_range(-26, 26), 0.0, random.randf_range(-26, 26))
		if i % 2 == 0:
			var drop := random.randf_range(4.0, 9.0)
			at.y = 14.0 - drop * 0.5
			_add_scenery(at, Vector3(0.04, drop, 0.04), Color(0.04, 0.04, 0.05))
		else:
			at.y = 0.004
			var width := random.randf_range(0.5, 1.8)
			_add_scenery(at, Vector3(width, 0.006, width * 0.7), BloodArt.DARK, true)


func _add_scenery(at: Vector3, size: Vector3, color: Color, is_round := false) -> void:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 0.4
	var part := MeshInstance3D.new()
	part.mesh = SphereMesh.new() if is_round else BoxMesh.new()
	part.material_override = material
	part.position = at
	part.scale = size
	_building.root.add_child(part)


func _make_hold_material() -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = Color(0.8, 0.45, 0.15)
	material.emission_enabled = true
	material.emission = Color(0.8, 0.35, 0.08)
	material.emission_energy_multiplier = 0.25
	return material


## Only a frame: main.gd stands a mirrored copy of the player behind it.
func _build_mirror() -> void:
	add_box(Vector3(MIRROR_X, 0, 2.7), Vector3(0.15, 2.4, 0.15))
	add_box(Vector3(MIRROR_X, 0, 5.3), Vector3(0.15, 2.4, 0.15))
	add_box(Vector3(MIRROR_X, 2.4, 4), Vector3(0.15, 0.15, 2.75))
	# An unseen pane stops players from climbing through.
	var pane := add_box(Vector3(MIRROR_X, 0, 4), Vector3(0.05, 2.4, 2.5), Surface.SLICK)
	(pane.get_child(1) as MeshInstance3D).visible = false
	add_scrawl("MIRROR", Vector3(MIRROR_X + 0.1, 2.75, 4), PI / 2.0)


## Ways to lose the brute: gaps it can't fit through, and high places it is
## slow to reach. Each has at least two ways out.
func _build_escape_routes() -> void:
	_build_tunnel(Vector3(-22, 0, -6), 12.0)
	_build_tunnel(Vector3(22, 0, 5), 7.0)
	_build_tunnel(Vector3(22, 0, 14), 7.0)

	# A long wall with crawl holes. The brute has to go around the ends.
	var wall_z := 19.0
	for i in 4:
		add_box(Vector3(-13.5 + 9.0 * i, 0, wall_z), Vector3(7.6, 4, 0.6))
	for i in 3:
		var hole := Vector3(-9.0 + 9.0 * i, 0, wall_z)
		var above := Vector3.UP * CRAWL_HEIGHT
		add_box(hole + above, Vector3(1.4, 4.0 - CRAWL_HEIGHT, 0.6))
		add_scrawl("CRAWL", hole + Vector3(0, 1.7, -0.35), PI)
		_building.escape_spots.append(hole + Vector3(0, 0.75, 4.0))

	# A second tall tower, joined to the first by a narrow bridge.
	add_box(Vector3(0, 0, -23.5), Vector3(5, 10, 5), Surface.CLIMBABLE)
	add_box(Vector3(0, 9.7, -17.75), Vector3(1.2, 0.3, 6.5))
	_building.escape_spots.append(Vector3(0, 10.75, -12))

	add_box(Vector3(20, 0, -20), Vector3(4, 7, 4), Surface.CLIMBABLE)
	_building.escape_spots.append(Vector3(20, 7.75, -20))
	add_box(Vector3(-21, 0, 12), Vector3(4, 5, 4), Surface.CLIMBABLE)
	_building.escape_spots.append(Vector3(-21, 5.75, 12))


## A low tunnel running along Z, open at both ends.
func _build_tunnel(middle: Vector3, length: float) -> void:
	for side: float in [-1.0, 1.0]:
		add_box(middle + Vector3(0.95 * side, 0, 0), Vector3(0.3, CRAWL_HEIGHT, length))
	add_box(middle + Vector3.UP * CRAWL_HEIGHT, Vector3(2.2, 0.3, length))
	add_scrawl("TUNNEL", middle + Vector3(0, 1.9, length * 0.5), 0.0)
	_building.escape_spots.append(middle + Vector3.UP * 0.75)


func _place_everyone() -> void:
	_building.player_starts = [
		Vector3(0, 1, 4), Vector3(-9, 1, 0), Vector3(9, 1, 5), Vector3(-7, 1, 15),
		Vector3(12, 1, 15), Vector3(-10, 1, -16), Vector3(9, 1, -16), Vector3(0, 1, 23)
	]
	_building.bot_starts = [Vector3(9, 0, 0), Vector3(-9, 0, 10), Vector3(7, 0, 14)]
	_building.brute_start = Vector3(-23, 0, -23)
	_building.scrap_spots = [
		Vector3(1.2, 0, 6.5), Vector3(-6, 0, 3), Vector3(8, 0, -2), Vector3(-19, 0, -3),
		Vector3(19, 0, 2), Vector3(-4, 0, 17), Vector3(5, 0, 21), Vector3(-10, 0, -20),
		Vector3(12, 0, -22), Vector3(17, 0, 17)
	]


## A walking route along the floor. It ends as close as it can get to `to`.
func find_path(from: Vector3, to: Vector3, big: bool) -> PackedVector3Array:
	var grid := map.big_grid if big else map.small_grid
	var path := PackedVector3Array()
	var ids := grid.get_id_path(_free_cell(from, grid), _free_cell(to, grid), true)
	for id in ids:
		path.append(_cell_middle(id))
	return path


func nearest_free(point: Vector3, big: bool) -> Vector3:
	return _cell_middle(_free_cell(point, map.big_grid if big else map.small_grid))


## The highest surface under `point` that is no higher than `limit`.
func height_at(point: Vector3, limit: float) -> float:
	var height := 0.0
	for box in boxes:
		if box.end.y <= limit and box.end.y > height and _is_over(box, point):
			height = box.end.y
	return height


## The index of the box containing `point`, or -1.
func box_at(point: Vector3) -> int:
	for i in boxes.size():
		if boxes[i].has_point(point):
			return i
	return -1


## The index of the standing box to climb to get to `point`, or -1.
func box_near(point: Vector3, margin: float) -> int:
	if map.is_flat:
		return -1
	var best := -1
	var best_gap := INF
	for i in boxes.size():
		var box := boxes[i]
		# Skip bridges and door frames, and boxes too low to help.
		if box.position.y > 0.1 or box.end.y < 2.0:
			continue
		var gap := point.distance_to(point.clamp(box.position, box.end))
		var limit := margin
		if _is_over(box, point):
			limit = INF
		elif height_at(point, point.y) > 2.0:
			limit = 4.0  # On a bridge, so the nearest tower will do.
		if gap < limit and gap < best_gap:
			best = i
			best_gap = gap
	return best


## The place `gap` metres outside a box's wall that is nearest to `point`.
func wall_spot(index: int, point: Vector3, gap: float) -> Vector3:
	var box := boxes[index].grow(gap)
	var spot := point.clamp(box.position, box.end)
	var to_left := spot.x - box.position.x
	var to_right := box.end.x - spot.x
	var to_back := spot.z - box.position.z
	var to_front := box.end.z - spot.z
	var nearest := minf(minf(to_left, to_right), minf(to_back, to_front))
	if nearest == to_left:
		spot.x = box.position.x
	elif nearest == to_right:
		spot.x = box.end.x
	elif nearest == to_back:
		spot.z = box.position.z
	else:
		spot.z = box.end.z
	return spot


## True when no box is between two points.
func can_see(from: Vector3, to: Vector3) -> bool:
	for box in boxes:
		if box.intersects_segment(from, to) != null:
			return false
	return true


func _is_over(box: AABB, point: Vector3) -> bool:
	return point.x > box.position.x and point.x < box.end.x \
			and point.z > box.position.z and point.z < box.end.z


## Marks where a body `radius` wide and `height` tall can't go.
func _map_floor(grid: AStarGrid2D, radius: float, height: float) -> void:
	var count := int(HALF_SIZE * 2.0 / CELL)
	grid.region = Rect2i(0, 0, count, count)
	grid.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	grid.update()
	# Keep away from the outer walls.
	var rim := ceili(radius / CELL)
	grid.fill_solid_region(Rect2i(0, 0, count, rim))
	grid.fill_solid_region(Rect2i(0, count - rim, count, rim))
	grid.fill_solid_region(Rect2i(0, 0, rim, count))
	grid.fill_solid_region(Rect2i(count - rim, 0, rim, count))
	for box in _building.boxes:
		if box.position.y >= height:
			continue
		var area := box.grow(radius)
		var first := _cells_before(area.position)
		var last := _cells_before(area.end)
		grid.fill_solid_region(Rect2i(first, last - first))


## How many cell middles come before `point`, along each side of the floor.
func _cells_before(point: Vector3) -> Vector2i:
	return Vector2i(
		ceili((point.x + HALF_SIZE) / CELL - 0.5), ceili((point.z + HALF_SIZE) / CELL - 0.5)
	)


## The cell that a point is in.
func get_cell(point: Vector3) -> Vector2i:
	var last := int(HALF_SIZE * 2.0 / CELL) - 1
	return Vector2i(
		clampi(floori((point.x + HALF_SIZE) / CELL), 0, last),
		clampi(floori((point.z + HALF_SIZE) / CELL), 0, last)
	)


func _cell_middle(id: Vector2i) -> Vector3:
	return Vector3((id.x + 0.5) * CELL - HALF_SIZE, 0.0, (id.y + 0.5) * CELL - HALF_SIZE)


## The nearest cell that isn't blocked, searching outwards in rings.
func _free_cell(point: Vector3, grid: AStarGrid2D) -> Vector2i:
	var start := get_cell(point)
	for ring in 16:
		var best := Vector2i(-1, -1)
		var best_gap := INF
		for x in range(-ring, ring + 1):
			for y in range(-ring, ring + 1):
				if maxi(absi(x), absi(y)) != ring:
					continue
				var id := start + Vector2i(x, y)
				if not grid.is_in_boundsv(id) or grid.is_point_solid(id):
					continue
				var middle := _cell_middle(id)
				var gap := Vector2(middle.x - point.x, middle.z - point.z).length()
				if gap < best_gap:
					best = id
					best_gap = gap
		if best.x >= 0:
			return best
	return start


## Words on a wall. They face +Z, turned by `yaw`.
func add_scrawl(text: String, at: Vector3, yaw: float) -> void:
	var label := Label3D.new()
	label.text = text
	label.position = at
	label.rotation.y = yaw
	label.pixel_size = 0.006
	label.outline_size = 12
	label.modulate = Color(0.75, 0.2, 0.15)
	_building.root.add_child(label)
