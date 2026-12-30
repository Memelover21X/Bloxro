class_name PokePanel
extends Node3D
## A panel of buttons. Poke them with either hand.

const DEPTH := 0.2
const POKE_DISTANCE := 0.11
## A hand must move this far away before it can press again.
const RELEASE_DISTANCE := 0.22
const RED := Color(0.3, 0.05, 0.04)

## The middle of the panel's front.
var front := Vector3.ZERO
## Which way it faces. 0 is towards +Z, and a quarter turn is towards +X, as for
## a panel on the left wall. Only use quarter turns.
var yaw := PI / 2.0

var _buttons: Array[Dictionary] = []
## What is on the panel now, apart from the panel itself.
var _contents: Array[Node3D] = []
var _is_ready_to_press := true


## Subclasses add their own buttons after this.
func build_wall(level: GreyboxLevel, size: Vector2) -> void:
	var middle := _raise(Vector2(0, -size.y * 0.5), -DEPTH * 0.5)
	var is_sideways := absf(sin(yaw)) > 0.5
	var width := DEPTH if is_sideways else size.x
	var depth := size.x if is_sideways else DEPTH
	level.add_box(middle, Vector3(width, size.y, depth))


## Presses whatever these hands are touching. Returns true if something was.
func poke(hands: Array[Vector3]) -> bool:
	var closest := INF
	for hand in hands:
		var pressed := _find_button(hand)
		if pressed != "":
			if _is_ready_to_press:
				_is_ready_to_press = false
				_press(pressed)
				return true
			return false
		closest = minf(closest, absf(_get_height(hand)))
	if closest > RELEASE_DISTANCE:
		_is_ready_to_press = true
	return false


## For subclasses to act on.
func _press(_button: String) -> void:
	pass


func _find_button(hand: Vector3) -> String:
	if absf(_get_height(hand)) > POKE_DISTANCE:
		return ""
	for button in _buttons:
		var gap: Vector2 = _flatten(hand) - button["at"]
		if absf(gap.x) < button["size"].x * 0.5 and absf(gap.y) < button["size"].y * 0.5:
			return button["name"]
	return ""


## Panel positions run right and up, as seen by someone facing it.
func _flatten(point: Vector3) -> Vector2:
	var right := Basis(Vector3.UP, yaw).x
	return Vector2((point - front).dot(right), point.y - front.y)


## How far a point is out from the panel's front.
func _get_height(point: Vector3) -> float:
	return (point - front).dot(Basis(Vector3.UP, yaw).z)


func _raise(at: Vector2, height: float) -> Vector3:
	return front + Basis(Vector3.UP, yaw) * Vector3(at.x, at.y, height)


## Takes everything off, to show something else.
func _clear() -> void:
	for thing in _contents:
		thing.queue_free()
	_contents.clear()
	_buttons.clear()


## `text` is what it says, if that isn't its name. A space leaves it blank.
func _add_button(
	button_name: String, at: Vector2, size: Vector2, text := "", color := RED
) -> void:
	_buttons.append({"name": button_name, "at": at, "size": size})
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.emission_enabled = true
	material.emission = color.lightened(0.1)
	material.emission_energy_multiplier = 0.4
	var mesh := BoxMesh.new()
	mesh.size = Vector3(size.x, size.y, 0.02)
	var face := MeshInstance3D.new()
	face.mesh = mesh
	face.material_override = material
	face.position = _raise(at, 0.005)
	face.rotation.y = yaw
	add_child(face)
	_contents.append(face)
	if text == " ":
		return
	var words := button_name if text == "" else text
	_add_label(words, at, 0.0022 if words.length() > 1 else 0.0035)


func _add_label(text: String, at: Vector2, pixel_size: float) -> Label3D:
	var label := Label3D.new()
	label.text = text
	label.position = _raise(at, 0.03)
	label.rotation.y = yaw
	label.pixel_size = pixel_size
	label.font_size = 48
	label.outline_size = 8
	add_child(label)
	_contents.append(label)
	return label
