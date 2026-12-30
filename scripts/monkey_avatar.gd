class_name MonkeyAvatar
extends Node3D
## What a player or bot looks like: the monkey model, or for the brute, a monster
## built from simple shapes. pose() places it in the world from a head and two hands.

const METAL := Color(0.72, 0.74, 0.78)
const DARK := Color(0.07, 0.08, 0.1)
const RED_EYES := Color(1.0, 0.05, 0.02)
const GUNMETAL := Color(0.33, 0.35, 0.4)
const SHOULDER_WIDTH := 0.18
const SHOULDER_DROP := 0.2


class Arm:
	extends RefCounted
	var side := 1.0
	var upper: MeshInstance3D
	var lower: MeshInstance3D
	var elbow: MeshInstance3D
	var hand: Node3D
	var hand_parts: Array[MeshInstance3D] = []


## Render layer for the head and body, so that a player's camera can skip them.
var body_layer := 1
## Set these before adding the avatar to the scene.
var fur := Color(0.5, 0.5, 0.5)
var face := Color(0.77, 0.77, 0.77)
var size := 1.0
var is_brute := false
## Where pose() last put everything.
var head_pose := Transform3D.IDENTITY
var left_hand := Vector3.ZERO
var right_hand := Vector3.ZERO
## Set these before pose(). Which way the surface that a hand is on faces, or zero.
var left_normal := Vector3.ZERO
var right_normal := Vector3.ZERO

var _model: MonkeyModel = null
var _head := Node3D.new()
var _torso := Node3D.new()
var _left := Arm.new()
var _right := Arm.new()
var _materials := {}
var _plates: Array[MeshInstance3D] = []


func _ready() -> void:
	top_level = true
	global_transform = Transform3D.IDENTITY
	add_child(_head)
	add_child(_torso)
	if not is_brute:
		_model = MonkeyModel.new()
		_model.body_layer = body_layer
		add_child(_model)
		_model.set_colors(fur, face)
		_build_plates()
		return
	_build_brute_head()
	_build_torso()
	_build_arm(_left, -1.0)
	_build_arm(_right, 1.0)
	_merge(_head)
	_merge(_torso)


## Everything is in world space. The head faces along its -Z axis.
func pose(head: Transform3D, new_left_hand: Vector3, new_right_hand: Vector3) -> void:
	head_pose = head
	left_hand = new_left_hand
	right_hand = new_right_hand
	_head.global_transform = Transform3D(head.basis.scaled(Vector3.ONE * size), head.origin)
	# The torso turns with the head, but stays upright.
	var across := Vector3(head.basis.x.x, 0.0, head.basis.x.z)
	across = Vector3.RIGHT if across.length() < 0.01 else across.normalized()
	var facing := Basis(across, Vector3.UP, across.cross(Vector3.UP))
	_torso.global_transform = Transform3D(facing.scaled(Vector3.ONE * size), head.origin)
	if _model != null:
		_model.pose(head, facing, size, [left_hand, right_hand], [left_normal, right_normal])
		return
	_pose_arm(_left, left_hand, head.origin, facing)
	_pose_arm(_right, right_hand, head.origin, facing)


## Changes the colours, before or after it has been built.
func set_look(look: String) -> void:
	fur = PlayerLook.get_fur(look)
	face = PlayerLook.get_face(look)
	if _model != null:
		_model.set_colors(fur, face)


func set_plates(count: int) -> void:
	for i in _plates.size():
		_plates[i].visible = i < count


## Lets the hands share the grip meter's glowing materials.
func set_hand_materials(left: Material, right: Material) -> void:
	if _model != null:
		_model.set_hand_materials(left, right)
		return
	for part in _left.hand_parts:
		part.material_override = left
	for part in _right.hand_parts:
		part.material_override = right


func _pose_arm(arm: Arm, hand: Vector3, head: Vector3, facing: Basis) -> void:
	var shoulder := head + facing * Vector3(SHOULDER_WIDTH * arm.side, -SHOULDER_DROP, 0.0) * size
	var outward := facing * Vector3(arm.side, 0.0, 0.0)
	var elbow := ArmBend.find_elbow(shoulder, hand, outward, facing.z, size)
	_stretch(arm.upper, shoulder, elbow)
	_stretch(arm.lower, elbow, hand)
	arm.elbow.global_position = elbow
	var fingers := hand - elbow
	var normal := left_normal if arm.side < 0.0 else right_normal
	if normal != Vector3.ZERO and fingers.slide(normal).length() > 0.05:
		fingers = fingers.slide(normal)
	arm.hand.global_transform = Transform3D(
		_aim(fingers).scaled(Vector3.ONE * size), hand
	)


## Stretches a 1 m tall mesh between two points.
func _stretch(part: Node3D, from: Vector3, to: Vector3) -> void:
	var basis_along := _aim(to - from)
	basis_along.y *= maxf(from.distance_to(to), 0.01)
	part.global_transform = Transform3D(basis_along, (from + to) * 0.5)


## A rotation whose Y axis points along `direction`.
func _aim(direction: Vector3) -> Basis:
	var along := Vector3.UP if direction.length() < 0.001 else direction.normalized()
	var helper := Vector3.RIGHT if absf(along.x) < 0.9 else Vector3.BACK
	var across := helper.cross(along).normalized()
	return Basis(across, along, across.cross(along))


## Barely a monkey any more: heavy brow, torn ear, metal teeth and red eyes.
func _build_brute_head() -> void:
	_ball(_head, Vector3(0, 0.02, 0.03), Vector3(0.26, 0.29, 0.29), fur)
	_ball(_head, Vector3(0, -0.07, -0.09), Vector3(0.2, 0.14, 0.17), face)
	_box(_head, Vector3(0, 0.085, -0.095), Vector3(0.21, 0.035, 0.07), fur)
	_box(_head, Vector3(0, -0.085, -0.165), Vector3(0.14, 0.05, 0.02), DARK)
	for i in 5:
		var across := -0.052 + 0.026 * i
		_box(_head, Vector3(across, -0.071, -0.175), Vector3(0.014, 0.024, 0.012), METAL)
		_box(_head, Vector3(across + 0.01, -0.101, -0.175), Vector3(0.012, 0.018, 0.012), METAL)
	for side: float in [-1.0, 1.0]:
		_ball(_head, Vector3(0.058 * side, 0.04, -0.105), Vector3(0.055, 0.04, 0.04), RED_EYES)
	_ball(_head, Vector3(0.145, 0.05, 0.04), Vector3(0.09, 0.11, 0.04), fur)
	_ball(_head, Vector3(-0.135, 0.03, 0.04), Vector3(0.05, 0.05, 0.04), METAL)
	for i in 3:
		_spike(_head, Vector3(0, 0.17, -0.02 + 0.06 * i), 0.022, 0.09)


func _build_torso() -> void:
	_tube(_torso, Vector3(0, -0.13, 0.03), 0.05, 0.1, METAL)
	_ball(_torso, Vector3(0, -0.33, 0.04), Vector3(0.34, 0.36, 0.24), fur)
	_ball(_torso, Vector3(0, -0.52, 0.04), Vector3(0.24, 0.24, 0.2), fur)
	for side: float in [-1.0, 1.0]:
		_spike(_torso, Vector3(0.12 * side, -0.12, 0.08), 0.035, 0.14)
		_spike(_torso, Vector3(0.21 * side, -0.1, 0.02), 0.03, 0.12)


## The three armour plates that show how much damage a robot can still take.
func _build_plates() -> void:
	for i in 3:
		var at := Vector3(0.034, -0.36 - 0.11 * i, -0.13 - 0.012 * i)
		var plate := _box(_torso, at, Vector3(0.17 + 0.025 * i, 0.085, 0.025), METAL)
		plate.rotation.x = -0.1
		_plates.append(plate)


## Joins a part's shapes into one mesh, so that crowds stay fast on a headset.
func _merge(parent: Node3D) -> void:
	var tools := {}
	for child in parent.get_children():
		var part := child as MeshInstance3D
		if not tools.has(part.material_override):
			tools[part.material_override] = SurfaceTool.new()
		tools[part.material_override].append_from(part.mesh, 0, part.transform)
		part.queue_free()
	var mesh := ArrayMesh.new()
	for material in tools:
		tools[material].set_material(material)
		tools[material].commit(mesh)
	var merged := MeshInstance3D.new()
	merged.mesh = mesh
	if parent == _head or parent == _torso:
		merged.layers = body_layer
	parent.add_child(merged)


func _spike(parent: Node3D, at: Vector3, radius: float, height: float) -> void:
	var part := _tube(parent, at, radius, height, METAL)
	(part.mesh as CylinderMesh).top_radius = 0.0


func _build_arm(arm: Arm, side: float) -> void:
	arm.side = side
	arm.upper = _tube(self, Vector3.ZERO, 0.04 * size, 1.0, fur)
	arm.lower = _tube(self, Vector3.ZERO, 0.035 * size, 1.0, fur)
	arm.elbow = _ball(self, Vector3.ZERO, Vector3.ONE * 0.095 * size, METAL)
	_ball(_torso, Vector3(SHOULDER_WIDTH * side, -SHOULDER_DROP, 0), Vector3.ONE * 0.12, METAL)
	arm.hand = Node3D.new()
	add_child(arm.hand)
	arm.hand_parts.append(_ball(arm.hand, Vector3.ZERO, Vector3(0.12, 0.12, 0.1), face))
	for i in 3:
		var finger := Vector3(-0.036 + 0.036 * i, 0.055, 0)
		arm.hand_parts.append(_ball(arm.hand, finger, Vector3(0.034, 0.07, 0.036), face))
	var thumb := Vector3(-0.062 * side, 0.01, 0)
	arm.hand_parts.append(_ball(arm.hand, thumb, Vector3(0.04, 0.06, 0.036), face))


func _ball(parent: Node3D, at: Vector3, size: Vector3, color: Color) -> MeshInstance3D:
	var mesh := SphereMesh.new()
	mesh.radial_segments = 16
	mesh.rings = 8
	var part := _add_part(parent, mesh, at, color)
	part.scale = size  # The default sphere is 1 m wide.
	return part


func _box(parent: Node3D, at: Vector3, size: Vector3, color: Color) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	return _add_part(parent, mesh, at, color)


func _tube(
	parent: Node3D, at: Vector3, radius: float, height: float, color: Color
) -> MeshInstance3D:
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = height
	mesh.radial_segments = 12
	mesh.rings = 1
	return _add_part(parent, mesh, at, color)


func _add_part(parent: Node3D, mesh: Mesh, at: Vector3, color: Color) -> MeshInstance3D:
	if not _materials.has(color):
		var material := StandardMaterial3D.new()
		material.albedo_color = color
		material.roughness = 0.4 if color == METAL or color == GUNMETAL else 0.85
		if color == RED_EYES:
			material.emission_enabled = true
			material.emission = color
			material.emission_energy_multiplier = 3.0
		_materials[color] = material
	var part := MeshInstance3D.new()
	part.mesh = mesh
	part.material_override = _materials[color]
	part.position = at
	if parent == _head or parent == _torso:
		part.layers = body_layer
	parent.add_child(part)
	return part
