class_name ComputerPanel
extends PokePanel
## The computer in the base. Its screen has three pages: meeting friends in a
## room, changing colours, and settings. A model beside it shows the player.

signal join_pressed(code: String)

const SCREEN := Vector2(3.1, 1.75)
const SCREEN_COLOR := Color(0.02, 0.07, 0.06)
const TEXT_COLOR := Color(0.55, 1.0, 0.75)
const PAGES: Array[String] = ["ROOM", "COLOUR", "SETTINGS"]
const TAB_COLOR := Color(0.03, 0.18, 0.14)
const OPEN_TAB_COLOR := Color(0.1, 0.5, 0.35)
const CODE_LENGTH := 4
const ROW_HEIGHT := 0.25
const ARROW_SIZE := Vector2(0.24, 0.2)

## The colour grid: a row each of strong, light and dark colours, then greys.
const HUES: Array[float] = [0.0, 0.06, 0.14, 0.3, 0.48, 0.6, 0.75, 0.9]
const SHADES: Array[Vector2] = [Vector2(0.85, 0.85), Vector2(0.42, 0.95), Vector2(0.8, 0.4)]
const SWATCH := 0.23
const SWATCH_GAP := 0.26
const NUDGE := 0.12

var _settings: GameSettings
var _page := "ROOM"
var _code := ""
var _status := "Not in a room"
var _is_face := false
var _look := ""
var _status_label: Label3D = null
var _dummy := MonkeyAvatar.new()
var _time := 0.0


func build(level: GreyboxLevel, settings: GameSettings) -> void:
	_settings = settings
	front = Vector3(-Hub.HALF_WIDTH + DEPTH, 1.05, 107.5)
	build_wall(level, SCREEN + Vector2(0.2, 0.2))
	_add_screen()
	# A small stand for the model.
	level.add_box(_raise(Vector2(-2.3, -1.05), 0.9), Vector3(0.9, 0.35, 0.9))
	add_child(_dummy)
	show_page("ROOM")


func set_status(text: String) -> void:
	_status = text
	if _page == "ROOM" and _status_label != null:
		_status_label.text = text


## Dresses the model in the player's colours.
func show_look(look: String) -> void:
	_look = look
	_dummy.set_look(look)


func show_page(page: String) -> void:
	_page = page
	_status_label = null
	_clear()
	for i in PAGES.size():
		var color := OPEN_TAB_COLOR if PAGES[i] == page else TAB_COLOR
		_add_button("tab " + PAGES[i], Vector2(i - 1.0, 0.72), Vector2(0.94, 0.22), PAGES[i], color)
	if page == "ROOM":
		_show_room()
	elif page == "COLOUR":
		_show_colors()
	else:
		_show_settings()


func _process(delta: float) -> void:
	# The model turns around slowly, with a wave.
	_time += delta
	var at := _raise(Vector2(-2.3, 0.05), 0.9)
	var facing := Basis(Vector3.UP, yaw + PI + sin(_time * 0.5) * 0.9)
	var wave := Vector3(0.45 + 0.1 * sin(_time * 5.0), 0.25, -0.2)
	_dummy.pose(
		Transform3D(facing, at), at + facing * Vector3(-0.3, -0.62, -0.1), at + facing * wave
	)


func _show_room() -> void:
	var help := "Playing with friends?\nAll enter the same 4\nnumbers, then press JOIN"
	_add_text(help, Vector2(-0.75, 0.25))
	_status_label = _add_text(_status, Vector2(-0.75, -0.35))
	var shown := _code + "_".repeat(CODE_LENGTH - _code.length())
	_add_label(shown, Vector2(0.75, 0.47), 0.005).modulate = TEXT_COLOR
	for i in 9:
		var spot := Vector2(0.45 + 0.3 * (i % 3), 0.22 - 0.25 * floori(i / 3.0))
		_add_button("key %d" % (i + 1), spot, Vector2(0.26, 0.21), str(i + 1), TAB_COLOR)
	_add_button("CLEAR", Vector2(0.42, -0.55), Vector2(0.32, 0.21), "", TAB_COLOR)
	_add_button("key 0", Vector2(0.75, -0.55), Vector2(0.26, 0.21), "0", TAB_COLOR)
	_add_button("JOIN", Vector2(1.08, -0.55), Vector2(0.32, 0.21), "", OPEN_TAB_COLOR)


func _show_colors() -> void:
	for i in 2:
		var is_open := (i == 1) == _is_face
		var color := OPEN_TAB_COLOR if is_open else TAB_COLOR
		var title := "FACE" if i == 1 else "FUR"
		_add_button(title, Vector2(-1.12, 0.38 - 0.26 * i), Vector2(0.6, 0.22), "", color)
	_add_button("RANDOM", Vector2(-1.12, -0.2), Vector2(0.6, 0.22), "", TAB_COLOR)
	_add_button("RESET", Vector2(-1.12, -0.46), Vector2(0.6, 0.22), "", TAB_COLOR)
	for row in SHADES.size() + 1:
		for column in HUES.size():
			var spot := Vector2(-0.52 + SWATCH_GAP * column, 0.38 - SWATCH_GAP * row)
			var color := _get_swatch(row, column)
			_add_button("swatch " + color.to_html(false), spot, Vector2.ONE * SWATCH, " ", color)
	_add_button("DARKER", Vector2(-0.1, -0.68), Vector2(0.75, 0.2), "", TAB_COLOR)
	_add_button("LIGHTER", Vector2(0.9, -0.68), Vector2(0.75, 0.2), "", TAB_COLOR)


func _get_swatch(row: int, column: int) -> Color:
	if row == SHADES.size():
		var grey := lerpf(0.04, 1.0, column / (HUES.size() - 1.0))
		return Color(grey, grey, grey)
	return Color.from_hsv(HUES[column], SHADES[row].x, SHADES[row].y)


func _show_settings() -> void:
	var row := 0
	for setting: String in GameSettings.CHOICES:
		var height := 0.38 - ROW_HEIGHT * row
		_add_text(GameSettings.TITLES[setting], Vector2(-0.9, height))
		_add_button("- " + setting, Vector2(-0.15, height), ARROW_SIZE, "<", TAB_COLOR)
		_add_text(_settings.get_text(setting), Vector2(0.45, height))
		_add_button("+ " + setting, Vector2(1.05, height), ARROW_SIZE, ">", TAB_COLOR)
		row += 1


func _press(button: String) -> void:
	var detail := button.get_slice(" ", 1)
	if button.begins_with("tab "):
		show_page(detail)
	elif button.begins_with("key "):
		if _code.length() < CODE_LENGTH:
			_code += detail
		show_page(_page)
	elif button.begins_with("swatch "):
		_set_color(Color.html(detail))
	elif button.begins_with("- ") or button.begins_with("+ "):
		_settings.move(detail, 1 if button.begins_with("+") else -1)
		show_page(_page)
	else:
		_press_named(button)


func _press_named(button: String) -> void:
	if button == "CLEAR":
		_code = ""
		show_page(_page)
	elif button == "JOIN":
		if _code.length() == CODE_LENGTH:
			join_pressed.emit(_code)
	elif button == "FUR" or button == "FACE":
		_is_face = button == "FACE"
		show_page(_page)
	elif button == "RANDOM":
		var fur := Color.from_hsv(randf(), randf_range(0.3, 0.95), randf_range(0.3, 1.0))
		var face := Color.from_hsv(randf(), randf_range(0.0, 0.7), randf_range(0.6, 1.0))
		_settings.set_look(PlayerLook.pack(fur, face))
	elif button == "RESET":
		_settings.set_look("")
	else:
		var color := PlayerLook.get_face(_look) if _is_face else PlayerLook.get_fur(_look)
		var is_lighter := button == "LIGHTER"
		_set_color(color.lightened(NUDGE) if is_lighter else color.darkened(NUDGE))


## New fur brings a face to suit it, which can then be changed too.
func _set_color(color: Color) -> void:
	if _is_face:
		_settings.set_look(PlayerLook.pack(PlayerLook.get_fur(_look), color))
	else:
		_settings.set_look(PlayerLook.pack(color, PlayerLook.match_face(color)))


func _add_text(text: String, at: Vector2) -> Label3D:
	var label := _add_label(text, at, 0.0024)
	label.modulate = TEXT_COLOR
	return label


## The glowing part, which stays while the pages change.
func _add_screen() -> void:
	var material := StandardMaterial3D.new()
	material.albedo_color = SCREEN_COLOR
	material.emission_enabled = true
	material.emission = SCREEN_COLOR
	material.emission_energy_multiplier = 1.5
	var mesh := BoxMesh.new()
	mesh.size = Vector3(SCREEN.x, SCREEN.y, 0.01)
	var screen := MeshInstance3D.new()
	screen.mesh = mesh
	screen.material_override = material
	screen.position = _raise(Vector2.ZERO, 0.002)
	screen.rotation.y = yaw
	add_child(screen)
	var glow := OmniLight3D.new()
	glow.light_color = TEXT_COLOR
	glow.light_energy = 0.7
	glow.omni_range = 4.0
	glow.position = _raise(Vector2(0, 0.4), 1.0)
	add_child(glow)
