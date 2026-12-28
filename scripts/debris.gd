class_name Debris
extends Node3D
## Blood and body parts. Drops fly out and stain whatever they land on, walls
## included. Old stains disappear, so that the game stays fast.

const PART_SECONDS := 14.0
const STAIN_SECONDS := 35.0
const SHRINK_SECONDS := 2.0
## The oldest effect is removed when there are more than this.
const MAX_EFFECTS := 8
const FLESH := Color(0.33, 0.035, 0.035)
const BONE := Color(0.78, 0.71, 0.58)

static var _effects: Array[Debris] = []

var _pieces: Array[MeshInstance3D] = []
var _speeds: Array[Vector3] = []
var _spins: Array[Vector3] = []
var _landed: Array[bool] = []
## Pieces from this one on are drops of blood.
var _first_drop := 0
var _stains: Array[MeshInstance3D] = []
var _stain_sizes: Array[float] = []
var _pool: MeshInstance3D = null
var _age := 0.0


## Someone is torn apart: limbs, flesh, bone, machinery and a spreading pool.
static func burst(parent: Node, at: Vector3, color: Color) -> void:
	var debris := _create(parent, at)
	debris._add_body_parts(color)
	debris._add_drops(26, Vector3.UP * 1.5, 3.8)
	debris._add_pool()
	debris._play(Sounds.splatter(), 0.0)


## A wound: blood sprays along `direction`.
static func spray(parent: Node, at: Vector3, direction: Vector3, drops: int) -> void:
	var debris := _create(parent, at)
	debris._add_drops(drops, direction.normalized() * 2.5, 1.6)
	debris._play(Sounds.splatter(), -8.0)


static func _create(parent: Node, at: Vector3) -> Debris:
	var debris := Debris.new()
	debris.position = at
	parent.add_child(debris)
	_effects.append(debris)
	if _effects.size() > MAX_EFFECTS:
		_effects[0].queue_free()
		_effects.remove_at(0)
	return debris


func _exit_tree() -> void:
	_effects.erase(self)


func _physics_process(delta: float) -> void:
	_age += delta
	if _age > STAIN_SECONDS:
		queue_free()
		return
	for i in _pieces.size():
		if not _landed[i]:
			_fly(i, delta)
	var parts_left := clampf((PART_SECONDS - _age) / SHRINK_SECONDS, 0.001, 1.0)
	if parts_left < 1.0:
		for i in _first_drop:
			_pieces[i].scale = Vector3.ONE * parts_left
	var stains_left := clampf((STAIN_SECONDS - _age) / SHRINK_SECONDS, 0.001, 1.0)
	if stains_left < 1.0:
		for i in _stains.size():
			_stains[i].scale = Vector3.ONE * _stain_sizes[i] * stains_left
	if _pool != null:
		# Blood spreads quickly, then slows down.
		var spread := 1.0 - exp(-_age * 0.7)
		_pool.scale = Vector3.ONE * lerpf(0.3, 2.3, spread) * stains_left


func _fly(i: int, delta: float) -> void:
	var piece := _pieces[i]
	_speeds[i] += Vector3.DOWN * 9.8 * delta
	var next := piece.global_position + _speeds[i] * delta
	var hit := _find_surface(piece.global_position, next)
	if hit.is_empty():
		piece.global_position = next
		piece.rotation += _spins[i] * delta
		if _age > 6.0:
			_landed[i] = true
		return
	_landed[i] = true
	if i < _first_drop:
		piece.global_position = hit["position"] + hit["normal"] * 0.03
		return
	piece.visible = false
	if i % 2 == 0:
		_add_stain(hit["position"], hit["normal"], randf_range(0.25, 0.75))


func _find_surface(start: Vector3, end: Vector3) -> Dictionary:
	var query := PhysicsRayQueryParameters3D.create(start, end, 1)
	return get_world_3d().direct_space_state.intersect_ray(query)


func _add_body_parts(color: Color) -> void:
	var fur := _make_material(color, 0.9)
	var flesh := _make_material(FLESH, 0.25)
	var bone := _make_material(BONE, 0.6)
	var metal := _make_material(MonkeyAvatar.GUNMETAL, 0.4)
	# One arm of each kind, torn off with the bone showing.
	for material: StandardMaterial3D in [fur, metal]:
		var arm := _add_part(_make_tube(0.04, 0.36), material, 2.6)
		_attach(arm, _make_ball(Vector3(0.085, 0.05, 0.085)), flesh, Vector3(0, 0.18, 0))
		_attach(arm, _make_tube(0.013, 0.1), bone, Vector3(0, 0.22, 0))
	# Two halves of the body, with ribs.
	for i in 2:
		var half := _add_part(_make_ball(Vector3(0.2, 0.24, 0.2)), fur, 1.5)
		_attach(half, _make_ball(Vector3(0.17, 0.1, 0.17)), flesh, Vector3(0, 0.09, 0))
		for rib in 3:
			var at := Vector3(-0.05 + 0.05 * rib, 0.14, 0.02)
			_attach(half, _make_tube(0.009, 0.09), bone, at)
	for i in 6:
		var size := Vector3(randf_range(0.04, 0.1), randf_range(0.03, 0.06), randf_range(0.04, 0.09))
		_add_part(_make_ball(size), flesh, 3.0)
	for i in 5:
		var plate := BoxMesh.new()
		plate.size = Vector3(0.13, 0.08, 0.025) if i % 2 == 0 else Vector3(0.03, 0.03, 0.14)
		_add_part(plate, metal, 3.2)
	_first_drop = _pieces.size()


func _add_drops(count: int, push: Vector3, spread: float) -> void:
	var blood := _make_material(BloodArt.FRESH, 0.12)
	var mesh := _make_ball(Vector3(0.035, 0.05, 0.035))
	for i in count:
		_add_piece(mesh, blood, push * randf_range(0.5, 1.3) + _random_push(spread))


## A pool under the body. There is none if the ground is far below.
func _add_pool() -> void:
	var hit := _find_surface(global_position, global_position + Vector3.DOWN * 2.5)
	if hit.is_empty():
		return
	_pool = _make_stain(hit["position"], hit["normal"], 0.3)


func _add_stain(at: Vector3, normal: Vector3, size: float) -> void:
	_stains.append(_make_stain(at, normal, size))
	_stain_sizes.append(size)


func _make_stain(at: Vector3, normal: Vector3, size: float) -> MeshInstance3D:
	var stain := MeshInstance3D.new()
	stain.mesh = QuadMesh.new()
	stain.material_override = BloodArt.get_stain(randi())
	add_child(stain)
	var side := normal.cross(Vector3.RIGHT if absf(normal.x) < 0.9 else Vector3.UP).normalized()
	var facing := Basis(side, normal.cross(side), normal)
	facing = facing.rotated(normal, randf_range(0.0, TAU))
	# Slightly different heights stop overlapping stains from flickering.
	var lift := 0.004 + randf_range(0.0, 0.006)
	stain.global_transform = Transform3D(facing.scaled(Vector3.ONE * size), at + normal * lift)
	return stain


func _add_part(mesh: Mesh, material: Material, spread: float) -> MeshInstance3D:
	return _add_piece(mesh, material, Vector3.UP * 2.5 + _random_push(spread))


func _add_piece(mesh: Mesh, material: Material, speed: Vector3) -> MeshInstance3D:
	var piece := MeshInstance3D.new()
	piece.mesh = mesh
	piece.material_override = material
	add_child(piece)
	_pieces.append(piece)
	_landed.append(false)
	_speeds.append(speed)
	_spins.append(_random_push(7.0))
	return piece


func _attach(parent: Node3D, mesh: Mesh, material: Material, at: Vector3) -> void:
	var extra := MeshInstance3D.new()
	extra.mesh = mesh
	extra.material_override = material
	extra.position = at
	parent.add_child(extra)


func _random_push(size: float) -> Vector3:
	return Vector3(randf_range(-size, size), randf_range(-size, size) * 0.6, randf_range(-size, size))


## Baked at its real size, so that pieces can shrink evenly.
func _make_ball(size: Vector3) -> Mesh:
	var ball := SphereMesh.new()
	ball.radial_segments = 10
	ball.rings = 5
	var builder := SurfaceTool.new()
	builder.append_from(ball, 0, Transform3D(Basis.IDENTITY.scaled(size), Vector3.ZERO))
	return builder.commit()


func _make_tube(radius: float, height: float) -> Mesh:
	var tube := CylinderMesh.new()
	tube.top_radius = radius
	tube.bottom_radius = radius
	tube.height = height
	tube.radial_segments = 8
	tube.rings = 1
	return tube


func _make_material(color: Color, roughness: float) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = roughness
	return material


func _play(sound: AudioStream, volume: float) -> void:
	var speaker := AudioStreamPlayer3D.new()
	speaker.stream = sound
	speaker.volume_db = volume
	speaker.pitch_scale = randf_range(0.85, 1.15)
	speaker.unit_size = 5.0
	add_child(speaker)
	speaker.play()
