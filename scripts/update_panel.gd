class_name UpdatePanel
extends PokePanel
## Shows whether there is a new version of the game, on the left wall of the lobby.

signal update_pressed

var _status: Label3D


func build(level: GreyboxLevel) -> void:
	front = Vector3(-Lobby.HALF_WIDTH + DEPTH, 1.0, 62.6)
	build_wall(level, Vector2(1.6, 1.2))
	_add_label("VERSION " + NetConfig.get_version(), Vector2(0, 0.42), 0.0035)
	_status = _add_label("", Vector2(0, 0.1), 0.0024)
	_add_button("UPDATE", Vector2(0, -0.32), Vector2(1.0, 0.3))


func set_status(text: String) -> void:
	_status.text = text


func _press(_button: String) -> void:
	update_pressed.emit()
