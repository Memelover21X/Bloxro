class_name OnlinePanel
extends Node3D
## Buttons on the lobby wall for joining other players. Poke them.

signal join_pressed(code: String)
signal leave_pressed

const CODE_LENGTH := 4
## The middle of the panel's front.
const FRONT := Vector3(-Lobby.HALF_WIDTH + 0.2, 1.0, 59.0)
const SIZE := Vector3(0.2, 1.7, 2.4)
const POKE_DISTANCE := 0.11
## A hand must move this far away before it can press again.
const RELEASE_DISTANCE := 0.22

var _buttons: Array[Dictionary] = []
var _code := ""
var _is_ready_to_press := true
var _code_label: Label3D
var _status_label: Label3D


func build(level: GreyboxLevel) -> void:
	level.add_box(FRONT + Vector3(-SIZE.x * 0.5, -SIZE.y * 0.5, 0), SIZE)
	_add_label("PLAY ONLINE", Vector2(0, 1.05), 0.005)
	_add_button("QUICK PLAY", Vector2(-0.6, 0.6), Vector2(1.0, 0.26))
	_add_button("LEAVE ROOM", Vector2(-0.6, 0.25), Vector2(1.0, 0.26))
	_status_label = _add_label("Playing offline", Vector2(-0.6, -0.15), 0.0024)
	_add_label("Friends: enter the same\n4 numbers, then JOIN", Vector2(-0.6, -0.55), 0.0022)
	_code_label = _add_label("", Vector2(0.6, 0.66), 0.005)
	for i in 9:
		var spot := Vector2(0.3 + 0.3 * (i % 3), 0.35 - 0.28 * floori(i / 3.0))
		_add_button(str(i + 1), spot, Vector2(0.24, 0.22))
	_add_button("CLEAR", Vector2(0.3, -0.49), Vector2(0.28, 0.22))
	_add_button("0", Vector2(0.6, -0.49), Vector2(0.24, 0.22))
	_add_button("JOIN", Vector2(0.9, -0.49), Vector2(0.28, 0.22))
	_show_code()


func set_status(text: String) -> void:
	_status_label.text = text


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
		closest = minf(closest, absf(hand.x - FRONT.x))
	if closest > RELEASE_DISTANCE:
		_is_ready_to_press = true
	return false


func _find_button(hand: Vector3) -> String:
	if absf(hand.x - FRONT.x) > POKE_DISTANCE:
		return ""
	for button in _buttons:
		var gap: Vector2 = _flatten(hand) - button["at"]
		if absf(gap.x) < button["size"].x * 0.5 and absf(gap.y) < button["size"].y * 0.5:
			return button["name"]
	return ""


func _press(button: String) -> void:
	if button == "QUICK PLAY":
		join_pressed.emit("")
	elif button == "LEAVE ROOM":
		leave_pressed.emit()
	elif button == "CLEAR":
		_code = ""
	elif button == "JOIN":
		if _code.length() == CODE_LENGTH:
			join_pressed.emit(_code)
	elif _code.length() < CODE_LENGTH:
		_code += button
	_show_code()


func _show_code() -> void:
	_code_label.text = _code + "_".repeat(CODE_LENGTH - _code.length())


## Panel positions run right and up, as seen by someone facing it.
func _flatten(point: Vector3) -> Vector2:
	return Vector2(FRONT.z - point.z, point.y - FRONT.y)


func _raise(at: Vector2, height: float) -> Vector3:
	return FRONT + Vector3(height, at.y, -at.x)


func _add_button(button_name: String, at: Vector2, size: Vector2) -> void:
	_buttons.append({"name": button_name, "at": at, "size": size})
	var material := StandardMaterial3D.new()
	material.albedo_color = Color(0.3, 0.05, 0.04)
	material.emission_enabled = true
	material.emission = Color(0.5, 0.05, 0.03)
	material.emission_energy_multiplier = 0.4
	var mesh := BoxMesh.new()
	mesh.size = Vector3(0.02, size.y, size.x)
	var face := MeshInstance3D.new()
	face.mesh = mesh
	face.material_override = material
	face.position = _raise(at, 0.005)
	add_child(face)
	_add_label(button_name, at, 0.0022 if button_name.length() > 1 else 0.0035)


func _add_label(text: String, at: Vector2, pixel_size: float) -> Label3D:
	var label := Label3D.new()
	label.text = text
	label.position = _raise(at, 0.03)
	label.rotation.y = PI / 2.0
	label.pixel_size = pixel_size
	label.font_size = 48
	label.outline_size = 8
	add_child(label)
	return label
