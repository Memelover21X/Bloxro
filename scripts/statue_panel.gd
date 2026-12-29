class_name StatuePanel
extends PokePanel
## The buttons in front of a statue in the base, which start its game.

## `is_alone` plays with bots, without going online.
signal play_pressed(mode: int, is_alone: bool)

var _mode := 0


## `x` is where its statue stands.
func build(level: GreyboxLevel, mode: int, x: float) -> void:
	_mode = mode
	front = Vector3(x, 0.95, Hub.STATUE_Z + Hub.PLINTH.z * 0.5 + DEPTH)
	yaw = 0.0
	build_wall(level, Vector2(2.4, 1.3))
	_add_label(Lobby.MODES[mode]["name"], Vector2(0, 0.45), 0.005)
	_add_label(Lobby.MODES[mode]["about"], Vector2(0, 0.2), 0.003)
	_add_button("PLAY", Vector2(-0.45, -0.25), Vector2(1.1, 0.5))
	_add_button("PLAY ALONE", Vector2(0.68, -0.25), Vector2(0.8, 0.34))


func _press(button: String) -> void:
	play_pressed.emit(_mode, button == "PLAY ALONE")
