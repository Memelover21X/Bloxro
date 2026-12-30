class_name ComputerPanel
extends PokePanel
## A computer that runs bloxroOS. The menu on the left opens pages for rooms,
## colours and settings, and there is a keyboard beside it.

signal join_pressed(code: String)

const SCREEN := Vector2(2.4, 1.58)
const BORDER := 0.03
## How far from the left the line beside the menu is.
const DIVIDER := -0.5
const STAND_HEIGHT := 0.42
const KEYBOARD_GAP := 0.2
const RED_MARK := Color(1.0, 0.09, 0.27)
const PAGES: Array[String] = ["room", "color", "settings"]
const CODE_LENGTH := 5
const CORNER := Vector2(0.27, 0.17)
const CORNER_STEPS := 8

const BIG := 0.0031
const MIDDLING := 0.0022
const SMALL := 0.002
const PLAIN_BUTTON := Color(0.14, 0.14, 0.14)

## The colour grid: a row each of strong, light and dark colours, then greys.
const HUES: Array[float] = [0.0, 0.06, 0.14, 0.3, 0.48, 0.6, 0.75, 0.9]
const SHADES: Array[Vector2] = [Vector2(0.85, 0.85), Vector2(0.42, 0.95), Vector2(0.8, 0.4)]
const SWATCH := 0.16
const SWATCH_GAP := 0.185
const NUDGE := 0.12

var keyboard := KeyboardPanel.new()

var _settings: GameSettings
var _page := "room"
var _code := ""
var _room := "none"
var _player_count := 0
var _status := ""
var _is_face := false
var _look := ""
var _dummy: MonkeyAvatar = null
var _time := 0.0


## `place` is where the stand meets the floor. A dummy shows the player's colours.
func build(
	level: GreyboxLevel, settings: GameSettings, place: Vector3, turn: float, has_dummy: bool
) -> void:
	_settings = settings
	yaw = turn
	front = place + Vector3.UP * (STAND_HEIGHT + SCREEN.y * 0.5)
	var wall := build_wall(level, SCREEN)
	(wall.get_child(1) as MeshInstance3D).visible = false
	_build_case()
	keyboard.yaw = turn
	var across := (SCREEN.x + KeyboardPanel.SIZE.x) * 0.5 + KEYBOARD_GAP
	keyboard.front = _raise(Vector2(across, 0.95 - front.y + place.y), 0.0)
	add_child(keyboard)
	keyboard.build(level)
	keyboard.key_pressed.connect(_on_key_pressed)
	if has_dummy:
		_dummy = MonkeyAvatar.new()
		add_child(_dummy)
	show_page("room")


## `room` is a code, "public" or "none".
func set_room(room: String, player_count: int) -> void:
	_room = room
	_player_count = player_count
	if _page == "room":
		show_page(_page)


## A short note under the room code, such as why joining didn't work.
func set_status(text: String) -> void:
	_status = text
	if _page == "room":
		show_page(_page)


## Dresses the dummy in the player's colours.
func show_look(look: String) -> void:
	_look = look
	if _dummy != null:
		_dummy.set_look(look)


func show_page(page: String) -> void:
	_page = page
	_clear()
	for i in PAGES.size():
		var height := 0.5 - 0.21 * i
		var words := PAGES[i] + (" <" if PAGES[i] == page else "")
		_write(words, Vector2(-1.08, height), BIG if i < 2 else BIG * 0.88)
		_add_zone("page " + PAGES[i], Vector2(-0.81, height), Vector2(0.6, 0.2))
	if page == "room":
		_show_room()
	elif page == "color":
		_show_colors()
	else:
		_show_settings()


func _process(delta: float) -> void:
	if _dummy == null:
		return
	# The dummy turns from side to side, with a wave.
	_time += delta
	var at := _raise(Vector2(-SCREEN.x * 0.5 - 0.7, 0.75 - front.y), 0.7)
	var facing := Basis(Vector3.UP, yaw + PI + sin(_time * 0.5) * 0.9)
	var wave := Vector3(0.45 + 0.1 * sin(_time * 5.0), 0.25, -0.2)
	_dummy.pose(
		Transform3D(facing, at), at + facing * Vector3(-0.3, -0.62, -0.1), at + facing * wave
	)


func _show_room() -> void:
	_write("current room:", Vector2(-0.42, 0.5), BIG)
	_write(_room, Vector2(0.52, 0.5), BIG)
	_write("players in room:", Vector2(-0.42, 0.2), BIG)
	_write(str(_player_count), Vector2(0.67, 0.2), BIG)
	_write_middle("room code:", Vector2(0.33, -0.14), BIG)
	for i in CODE_LENGTH:
		var key := _code[i] if i < _code.length() else "_"
		_write_middle(key, Vector2(0.33 + 0.15 * (i - 2), -0.36), BIG)
	_write_middle(_status, Vector2(0.33, -0.6), SMALL)


func _show_colors() -> void:
	for i in 2:
		var title := "face" if i == 1 else "fur"
		var is_open := (i == 1) == _is_face
		var at := Vector2(-0.42 + 0.55 * i, 0.55)
		_write(title + (" <" if is_open else ""), at, BIG)
		_add_zone(title, at + Vector2(0.2, 0), Vector2(0.5, 0.2))
	for row in SHADES.size() + 1:
		for column in HUES.size():
			var spot := Vector2(-0.33 + SWATCH_GAP * column, 0.3 - SWATCH_GAP * row)
			var color := _get_swatch(row, column)
			_add_button("swatch " + color.to_html(false), spot, Vector2.ONE * SWATCH, " ", color)
	var choices: Array[String] = ["darker", "lighter", "random", "reset"]
	for i in choices.size():
		_add_choice(choices[i], choices[i], Vector2(-0.23 + 0.375 * i, -0.5), Vector2(0.35, 0.18))


func _get_swatch(row: int, column: int) -> Color:
	if row == SHADES.size():
		var grey := lerpf(0.04, 1.0, column / (HUES.size() - 1.0))
		return Color(grey, grey, grey)
	return Color.from_hsv(HUES[column], SHADES[row].x, SHADES[row].y)


func _show_settings() -> void:
	var height := 0.5
	for setting: String in GameSettings.CHOICES:
		_write(GameSettings.TITLES[setting].to_lower(), Vector2(-0.42, height), MIDDLING)
		_add_choice("- " + setting, "<", Vector2(0.31, height), Vector2(0.17, 0.18))
		_write_middle(_settings.get_text(setting).to_lower(), Vector2(0.67, height), MIDDLING)
		_add_choice("+ " + setting, ">", Vector2(1.03, height), Vector2(0.17, 0.18))
		height -= 0.24


func _press(button: String) -> void:
	var detail := button.get_slice(" ", 1)
	if button.begins_with("page "):
		show_page(detail)
	elif button.begins_with("swatch "):
		_set_color(Color.html(detail))
	elif button.begins_with("- ") or button.begins_with("+ "):
		_settings.move(detail, 1 if button.begins_with("+") else -1)
		show_page(_page)
	elif button == "fur" or button == "face":
		_is_face = button == "face"
		show_page(_page)
	else:
		_change_look(button)


func _change_look(choice: String) -> void:
	if choice == "random":
		var fur := Color.from_hsv(randf(), randf_range(0.3, 0.95), randf_range(0.3, 1.0))
		var face := Color.from_hsv(randf(), randf_range(0.0, 0.7), randf_range(0.6, 1.0))
		_settings.set_look(PlayerLook.pack(fur, face))
	elif choice == "reset":
		_settings.set_look("")
	else:
		var color := PlayerLook.get_face(_look) if _is_face else PlayerLook.get_fur(_look)
		var is_lighter := choice == "lighter"
		_set_color(color.lightened(NUDGE) if is_lighter else color.darkened(NUDGE))


## New fur brings a face to suit it, which can then be changed too.
func _set_color(color: Color) -> void:
	if _is_face:
		_settings.set_look(PlayerLook.pack(PlayerLook.get_fur(_look), color))
	else:
		_settings.set_look(PlayerLook.pack(color, PlayerLook.match_face(color)))


## Typing always goes to the room code.
func _on_key_pressed(key: String) -> void:
	_status = ""
	if key == "enter":
		if _code.length() == CODE_LENGTH:
			var code := _code
			_code = ""
			join_pressed.emit(code)
		else:
			_status = "type %d letters or numbers first" % CODE_LENGTH
	elif key == "delete":
		_code = _code.left(-1)
	elif _code.length() < CODE_LENGTH:
		_code += key
	show_page("room")


## Words that start at `at`.
func _write(text: String, at: Vector2, pixel_size: float) -> void:
	var label := _write_middle(text, at, pixel_size)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT


func _write_middle(text: String, at: Vector2, pixel_size: float) -> Label3D:
	var label := _add_label(text, at, pixel_size)
	label.font = ComputerFont.get_font()
	label.outline_size = 0
	return label


func _add_choice(choice: String, text: String, at: Vector2, size: Vector2) -> void:
	_add_button(choice, at, size, " ", PLAIN_BUTTON)
	_write_middle(text, at, MIDDLING)


## The parts that stay while the pages change: screen, stand and mark.
func _build_case() -> void:
	add_child(make_slab(self, SCREEN, CORNER, Color.WHITE, 0.0, DEPTH))
	var glass := SCREEN - Vector2.ONE * BORDER * 2.0
	add_child(make_slab(self, glass, CORNER, Color.BLACK, 0.003, 0.0))
	var bottom := -SCREEN.y * 0.5
	_add_part(Vector2(DIVIDER, 0), Vector3(0.02, SCREEN.y - BORDER, 0.004), 0.005, Color.WHITE)
	_add_part(Vector2(0, bottom - 0.17), Vector3(0.56, 0.36, 0.12), -0.06, Color.WHITE)
	_add_part(Vector2(0, bottom - STAND_HEIGHT + 0.05), Vector3(1.86, 0.1, 0.4), -0.05, Color.WHITE)
	var points := PackedVector2Array([
		Vector2(-0.075, 0.065), Vector2(0, -0.065), Vector2(0.075, 0.065)
	])
	add_child(_make_shape(points, RED_MARK, Vector2(0, bottom - 0.12), 0.003, 0.0))
	var name_label := Label3D.new()
	name_label.text = "bloxroOS"
	name_label.font = ComputerFont.get_font()
	name_label.font_size = 48
	name_label.outline_size = 0
	name_label.modulate = Color.BLACK
	name_label.pixel_size = 0.0017
	name_label.position = _raise(Vector2(0, bottom - 0.27), 0.006)
	name_label.rotation.y = yaw
	add_child(name_label)
	var glow := OmniLight3D.new()
	glow.light_energy = 0.6
	glow.omni_range = 4.0
	glow.position = _raise(Vector2(0, 0.4), 1.0)
	add_child(glow)


func _add_part(at: Vector2, size: Vector3, height: float, color: Color) -> void:
	var mesh := BoxMesh.new()
	mesh.size = size
	var part := MeshInstance3D.new()
	part.mesh = mesh
	part.material_override = _make_paint(color)
	part.position = _raise(at, height)
	part.rotation.y = yaw
	add_child(part)


## A rounded rectangle like the edge of an old screen, `depth` thick.
static func make_slab(
	panel: PokePanel, size: Vector2, corner: Vector2, color: Color, height: float, depth: float
) -> MeshInstance3D:
	var points := PackedVector2Array()
	var middle := size * 0.5 - corner
	for quarter in 4:
		var way := Vector2(1 if quarter in [0, 3] else -1, 1 if quarter < 2 else -1)
		for i in CORNER_STEPS + 1:
			var angle := PI * 0.5 * (quarter + float(i) / CORNER_STEPS)
			points.append(middle * way + corner * Vector2(cos(angle), sin(angle)))
	return panel._make_shape(points, color, Vector2.ZERO, height, depth)
