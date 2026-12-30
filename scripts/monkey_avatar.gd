class_name MonkeyAvatar
extends Node3D
## What a player, a bot or the brute looks like: one of the models, plus armour
## plates. pose() places it in the world from a head and two hands.

const METAL := Color(0.72, 0.74, 0.78)
const GUNMETAL := Color(0.33, 0.35, 0.4)
const RED_EYES := Color(1.0, 0.05, 0.02)
const BRUTE_FUR := Color(0.5, 0.11, 0.12)
const BRUTE_FACE := Color(0.6, 0.6, 0.6)
const SHOULDER_WIDTH := 0.18
const SHOULDER_DROP := 0.2

## Render layer for the head and body, so that a player's camera can skip them.
var body_layer := 1
## Set these before adding the avatar to the scene.
var fur := Color.WHITE
var face := PlayerLook.GREY_FACE
var size := 1.0
var is_brute := false
## Where pose() last put everything.
var head_pose := Transform3D.IDENTITY
var left_hand := Vector3.ZERO
var right_hand := Vector3.ZERO
## Set these before pose(). Which way the surface that a hand is on faces, or zero.
var left_normal := Vector3.ZERO
var right_normal := Vector3.ZERO

var _model := MonkeyModel.new()
var _torso := Node3D.new()
var _plates: Array[MeshInstance3D] = []


func _ready() -> void:
	top_level = true
	global_transform = Transform3D.IDENTITY
	_model.is_brute = is_brute
	_model.body_layer = body_layer
	add_child(_model)
	_model.set_colors(fur, face)
	add_child(_torso)
	if not is_brute:
		_build_plates()


## Everything is in world space. The head faces along its -Z axis.
func pose(head: Transform3D, new_left_hand: Vector3, new_right_hand: Vector3) -> void:
	head_pose = head
	left_hand = new_left_hand
	right_hand = new_right_hand
	# The torso turns with the head, but stays upright.
	var across := Vector3(head.basis.x.x, 0.0, head.basis.x.z)
	across = Vector3.RIGHT if across.length() < 0.01 else across.normalized()
	var facing := Basis(across, Vector3.UP, across.cross(Vector3.UP))
	_torso.global_transform = Transform3D(facing.scaled(Vector3.ONE * size), head.origin)
	_model.pose(head, facing, size, [left_hand, right_hand], [left_normal, right_normal])


## Changes the colours, before or after it has been built.
func set_look(look: String) -> void:
	fur = PlayerLook.get_fur(look)
	face = PlayerLook.get_face(look)
	_model.set_colors(fur, face)


func set_plates(count: int) -> void:
	for i in _plates.size():
		_plates[i].visible = i < count


## Lets the hands share the grip meter's glowing materials.
func set_hand_materials(left: Material, right: Material) -> void:
	_model.set_hand_materials(left, right)


## Three small plates across the chest, which show how much armour is left.
func _build_plates() -> void:
	var material := StandardMaterial3D.new()
	material.albedo_color = METAL
	material.roughness = 0.4
	for i in 3:
		var mesh := BoxMesh.new()
		mesh.size = Vector3(0.044, 0.06, 0.02)
		var plate := MeshInstance3D.new()
		plate.mesh = mesh
		plate.material_override = material
		plate.position = Vector3(0.052 * (i - 1), -0.33, -0.12)
		plate.layers = body_layer
		_torso.add_child(plate)
		_plates.append(plate)
