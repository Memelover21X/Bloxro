class_name ExitPanel
extends PokePanel
## The way back from the lobby to the base.

signal exit_pressed


func build(level: GreyboxLevel) -> void:
	front = Vector3(-Lobby.HALF_WIDTH + DEPTH, 1.0, 60.0)
	build_wall(level, Vector2(1.6, 1.0))
	_add_button("BACK TO BASE", Vector2(0, 0), Vector2(1.2, 0.4))


func _press(_button: String) -> void:
	exit_pressed.emit()
