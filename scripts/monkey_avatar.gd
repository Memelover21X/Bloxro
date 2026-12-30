class_name MonkeyAvatar
extends Node3D
## What a player, a bot or the brute looks like: one of the models.
## pose() places it in the world from a head and two hands.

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
## Set these before pose() too. How far each finger is bent, from 0 to 1: the first,
## the second and the thumb.
var left_fingers := Vector3.ZERO
var right_fingers := Vector3.ZERO

var _model := MonkeyModel.new()


func _ready() -> void:
	top_level = true
	global_transform = Transform3D.IDENTITY
	_model.is_brute = is_brute
	_model.body_layer = body_layer
	add_child(_model)
	_model.set_colors(fur, face)


## Everything is in world space. The head faces along its -Z axis.
func pose(head: Transform3D, new_left_hand: Vector3, new_right_hand: Vector3) -> void:
	head_pose = head
	left_hand = new_left_hand
	right_hand = new_right_hand
	# The torso turns with the head, but stays upright.
	var across := Vector3(head.basis.x.x, 0.0, head.basis.x.z)
	across = Vector3.RIGHT if across.length() < 0.01 else across.normalized()
	var facing := Basis(across, Vector3.UP, across.cross(Vector3.UP))
	_model.bend_fingers([left_fingers, right_fingers])
	_model.pose(head, facing, size, [left_hand, right_hand], [left_normal, right_normal])


## Changes the colours, before or after it has been built.
func set_look(look: String) -> void:
	fur = PlayerLook.get_fur(look)
	face = PlayerLook.get_face(look)
	_model.set_colors(fur, face)


## Less life means more wounds. The brute doesn't have any.
func show_wounds(life: int) -> void:
	_model.show_wounds(life)


## Lets the hands share the grip meter's glowing materials.
func set_hand_materials(left: Material, right: Material) -> void:
	_model.set_hand_materials(left, right)
