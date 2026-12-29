class_name OnlinePanel
extends PokePanel
## Buttons on the left wall of the lobby for joining other players.

signal join_pressed(code: String)
signal leave_pressed

const CODE_LENGTH := 4

var _code := ""
var _code_label: Label3D
var _status_label: Label3D


func build(level: GreyboxLevel) -> void:
	front = Vector3(-Lobby.HALF_WIDTH + DEPTH, 1.0, 59.0)
	build_wall(level, Vector2(2.4, 1.7))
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
