class_name DesktopInput
extends Node
## Fakes a headset and controllers with a mouse and keyboard, for quick checks.

const HEAD_HEIGHT := 1.6
const HAND_SPEED := 8.0
const STROKES_PER_SECOND := 2.2

var head := Transform3D(Basis.IDENTITY, Vector3(0.0, HEAD_HEIGHT, 0.0))
var left := Vector3(-0.25, HEAD_HEIGHT - 0.45, -0.25)
var right := Vector3(0.25, HEAD_HEIGHT - 0.45, -0.25)
var grip := false

var _yaw := 0.0
var _pitch := 0.0
var _phase := 0.0


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		_yaw -= event.relative.x * 0.003
		_pitch = clampf(_pitch - event.relative.y * 0.003, -1.5, 1.5)
	elif event is InputEventMouseButton and event.pressed:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	elif event.is_action_pressed("ui_cancel"):
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func update(delta: float) -> void:
	head.basis = Basis.from_euler(Vector3(_pitch, _yaw, 0.0))
	grip = Input.is_physical_key_pressed(KEY_SHIFT)
	_phase = fmod(_phase + delta * TAU * STROKES_PER_SECOND, TAU)
	left = left.move_toward(_goal(-1.0, MOUSE_BUTTON_LEFT), HAND_SPEED * delta)
	right = right.move_toward(_goal(1.0, MOUSE_BUTTON_RIGHT), HAND_SPEED * delta)


func _goal(side: float, button: MouseButton) -> Vector3:
	var facing := Basis(Vector3.UP, _yaw)
	if Input.is_mouse_button_pressed(button):
		var shoulder := head.origin + facing * Vector3(0.18 * side, -0.2, 0.0)
		return shoulder - head.basis.z * 0.95
	if Input.is_physical_key_pressed(KEY_SPACE):
		return head.origin + facing * Vector3(0.25 * side, -1.1, 0.0)
	if Input.is_physical_key_pressed(KEY_W):
		# Alternate arms: front to back along the ground, then lifted forward.
		var angle := _phase + (PI if side > 0.0 else 0.0)
		var stroke := Vector3(0.25 * side, -0.62 - 0.12 * sin(angle), -0.4 * cos(angle))
		return head.origin + facing * stroke
	return head.origin + facing * Vector3(0.25 * side, -0.45, -0.25)
