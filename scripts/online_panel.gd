class_name OnlinePanel
extends PokePanel
## Number buttons on the left wall of the base, for meeting friends in a room.

signal join_pressed(code: String)

const CODE_LENGTH := 4

var _code := ""
var _code_label: Label3D
var _status_label: Label3D


func build(level: GreyboxLevel) -> void:
	front = Vector3(-Hub.HALF_WIDTH + DEPTH, 1.0, 108.0)
	build_wall(level, Vector2(2.4, 1.7))
	_add_label("PLAY WITH FRIENDS", Vector2(0, 1.05), 0.005)
	_add_label("All enter the same\n4 numbers, then JOIN", Vector2(-0.6, 0.5), 0.0024)
	_status_label = _add_label("", Vector2(-0.6, -0.1), 0.0024)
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


func _press(button: String) -> void:
	if button == "CLEAR":
		_code = ""
	elif button == "JOIN":
		if _code.length() == CODE_LENGTH:
			join_pressed.emit(_code)
	elif _code.length() < CODE_LENGTH:
		_code += button
	_show_code()


func _show_code() -> void:
	_code_label.text = _code + "_".repeat(CODE_LENGTH - _code.length())
