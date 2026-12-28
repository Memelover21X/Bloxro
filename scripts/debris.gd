class_name Debris
extends Node3D
## Blood and broken machinery from a cyborg that has been torn apart. Drops
## that land leave stains, which shrink away after a while.

const PARTS := 12
const DROPS := 22
const LIFETIME := 9.0
const SHRINK_SECONDS := 1.5
const BLOOD := Color(0.42, 0.01, 0.015)

var _pieces: Array[MeshInstance3D] = []
var _speeds: Array[Vector3] = []
var _landed: Array[bool] = []
var _sizes: Array[Vector3] = []
var _age := 0.0
## The floor's height, relative to this node.
var _floor := 0.0


static func burst(parent: Node, at: Vector3, color: Color) -> void:
	var debris := Debris.new()
	debris.position = at
	parent.add_child(debris)
	debris.build(color)


func build(color: Color) -> void:
	_floor = _find_floor()
	var colors: Array[Color] = [color, MonkeyAvatar.METAL, MonkeyAvatar.GUNMETAL]
	var materials: Array[StandardMaterial3D] = []
	for each in colors:
		materials.append(_make_material(each, 0.6))
	for i in PARTS:
		var mesh := BoxMesh.new()
		mesh.size = Vector3(0.05, 0.05, 0.16) if i % 2 == 0 else Vector3(0.14, 0.1, 0.03)
		_add_piece(mesh, materials[i % 3], Vector3.ONE, 3.0)

	var blood := _make_material(BLOOD, 0.2)
	var drop := SphereMesh.new()
	drop.radial_segments = 8
	drop.rings = 4
	for i in DROPS:
		_add_piece(drop, blood, Vector3.ONE * randf_range(0.03, 0.08), 3.5)


func _process(delta: float) -> void:
	_age += delta
	if _age > LIFETIME:
		queue_free()
		return
	var shrink := clampf((LIFETIME - _age) / SHRINK_SECONDS, 0.01, 1.0)
	for i in _pieces.size():
		var piece := _pieces[i]
		if not _landed[i]:
			_speeds[i] += Vector3.DOWN * 9.8 * delta
			piece.position += _speeds[i] * delta
			if i < PARTS:
				piece.rotate_x(6.0 * delta)
			if piece.position.y <= _floor + 0.03:
				_land(i)
		piece.scale = _sizes[i] * shrink


func _land(i: int) -> void:
	_landed[i] = true
	_pieces[i].position.y = _floor + 0.03
	if i >= PARTS:
		# Splash into a flat stain. Slightly different heights stop flickering.
		var width := randf_range(0.25, 0.7)
		_sizes[i] = Vector3(width, 0.012, width * randf_range(0.6, 1.0))
		_pieces[i].position.y = _floor + 0.004 + 0.0005 * i


func _add_piece(mesh: Mesh, material: Material, size: Vector3, spread: float) -> void:
	var piece := MeshInstance3D.new()
	piece.mesh = mesh
	piece.material_override = material
	piece.scale = size
	add_child(piece)
	_pieces.append(piece)
	_landed.append(false)
	_sizes.append(size)
	var sideways := Vector3(randf_range(-spread, spread), 0.0, randf_range(-spread, spread))
	_speeds.append(sideways + Vector3.UP * randf_range(1.0, 5.0))


func _make_material(color: Color, roughness: float) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = roughness
	return material


func _find_floor() -> float:
	var below := global_position + Vector3.DOWN * 40.0
	var query := PhysicsRayQueryParameters3D.create(global_position, below, 1)
	var found := get_world_3d().direct_space_state.intersect_ray(query)
	return -0.75 if found.is_empty() else found["position"].y - global_position.y
