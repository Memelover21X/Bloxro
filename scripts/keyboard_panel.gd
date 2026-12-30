class_name KeyboardPanel
extends PokePanel
## The computer's big keys, for typing room codes.

## A letter or number, "delete" or "enter".
signal key_pressed(key: String)

const ROWS: Array[String] = ["1234567890", "QWERTYUIOP", "ASDFGHJKL", "ZXCVBNM"]
const KEY := 0.165
const GAP := 0.19
const SIZE := Vector2(2.1, 1.08)
const CORNER := Vector2(0.12, 0.1)


func build(level: GreyboxLevel) -> void:
	var wall := build_wall(level, SIZE)
	(wall.get_child(1) as MeshInstance3D).visible = false
	add_child(ComputerPanel.make_slab(self, SIZE, CORNER, Color.WHITE, 0.0, DEPTH))
	var inside := SIZE - Vector2.ONE * 0.05
	add_child(ComputerPanel.make_slab(self, inside, CORNER, Color.BLACK, 0.003, 0.0))
	for row in ROWS.size():
		var keys := ROWS[row]
		# Shorter rows start a little further in, as on a real keyboard.
		var start := -GAP * 4.5 + GAP * 0.5 * maxi(row - 1, 0)
		for i in keys.length():
			_add_key(keys[i], Vector2(start + GAP * i, 0.38 - GAP * row), KEY)
	_add_key("delete", Vector2(0.78, 0.38 - GAP * 3), 0.4)
	_add_key("enter", Vector2(0.0, 0.38 - GAP * 4), 0.9)


func _add_key(key: String, at: Vector2, width: float) -> void:
	_add_button(key, at, Vector2(width, KEY), " ", Color(0.12, 0.12, 0.12))
	var label := _add_label(key, at, 0.0024)
	label.font = ComputerFont.get_font()


func _press(button: String) -> void:
	key_pressed.emit(button)
