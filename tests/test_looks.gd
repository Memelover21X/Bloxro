extends Node3D
## Checks colours, the computer in the base, and the monkey model. Run with:
##   godot --headless --path . res://tests/test_looks.tscn

var _settings := GameSettings.new()
var _computer := ComputerPanel.new()
var _joined := ""
var _failures := 0


func _ready() -> void:
	var level := GreyboxLevel.new()
	add_child(level)
	add_child(_computer)
	_computer.build(level, _settings)
	_computer.join_pressed.connect(_on_join_pressed)
	_settings.changed.connect(_on_settings_changed)
	_on_settings_changed()

	_test_looks()
	_test_names()
	_test_room_page()
	_test_color_page()
	_test_settings_page()
	print("%d check(s) failed" % _failures if _failures else "All look checks passed")
	get_tree().quit(1 if _failures else 0)


func _test_looks() -> void:
	var look := PlayerLook.pack(Color(1, 0, 0), Color(0, 0, 1))
	_check("colours are kept as hexadecimal", look == "ff00000000ff")
	_check("and read back", PlayerLook.get_face(look) == Color(0, 0, 1))
	for bad: Variant in ["", "ff0000", "zz00000000ff", 12, null, ["ff00000000ff"]]:
		if PlayerLook.is_valid(bad):
			_check("bad colours are refused", false)
	_check("good ones aren't", PlayerLook.is_valid(look))


func _test_names() -> void:
	_check("red is Red", PlayerLook.describe(Color(0.75, 0.1, 0.1)) == "Red")
	_check("brown is Brown", PlayerLook.describe(Color(0.45, 0.28, 0.15)) == "Brown")
	_check("grey is Grey", PlayerLook.describe(Color(0.5, 0.5, 0.5)) == "Grey")
	var names := {}
	for i in 8:
		names[PlayerLook.describe(PlayerLook.get_fur(PlayerLook.get_default(i + 1)))] = true
	_check("eight players start with eight names", names.size() == 8)


func _test_room_page() -> void:
	for key in ["key 4", "key 0", "key 7", "key 1", "key 9", "JOIN"]:
		_poke(key)
	_check("a room code is typed and joined", _joined == "4071")
	_computer.set_status("Room 4071")
	_check("the page says so", _computer._status_label.text == "Room 4071")


func _test_color_page() -> void:
	_poke("tab COLOUR")
	_check("the page changes", not _has_button("JOIN") and _has_button("RANDOM"))
	_poke("swatch " + _computer._get_swatch(0, 0).to_html(false))
	var fur := PlayerLook.get_fur(_settings.look)
	_check("a swatch colours the fur", PlayerLook.describe(fur) == "Red")
	_check("and suits the face to it", PlayerLook.get_face(_settings.look).r > fur.r)
	_poke("FACE")
	_poke("swatch " + _computer._get_swatch(0, 5).to_html(false))
	var face := PlayerLook.get_face(_settings.look)
	_check("the face can be different", PlayerLook.describe(face) == "Blue")
	_check("without changing the fur", PlayerLook.get_fur(_settings.look) == fur)
	_poke("FUR")
	_poke("DARKER")
	_check("fur can be darker", PlayerLook.get_fur(_settings.look).v < fur.v)
	_poke("RANDOM")
	_check("random gives a real look", PlayerLook.is_valid(_settings.look))
	_poke("RESET")
	_check("reset forgets it", _settings.look == "")


func _test_settings_page() -> void:
	_poke("tab SETTINGS")
	_poke("+ arms")
	_check("settings change", _settings.get_text("arms") == "1.4x")
	_poke("tab ROOM")
	_check("the code is still there", _computer._code == "4071")


func _on_join_pressed(code: String) -> void:
	_joined = code


func _on_settings_changed() -> void:
	_computer.show_look(_settings.look if _settings.look != "" else PlayerLook.get_default(1))


func _has_button(button_name: String) -> bool:
	for button in _computer._buttons:
		if button["name"] == button_name:
			return true
	return false


## Pokes the middle of a button, then takes the hand away.
func _poke(button_name: String) -> void:
	for button in _computer._buttons:
		if button["name"] == button_name:
			var hands: Array[Vector3] = [_computer._raise(button["at"], 0.06)]
			_computer.poke(hands)
			hands[0] = _computer._raise(Vector2.ZERO, 1.0)
			_computer.poke(hands)
			return
	_check("there is a button called " + button_name, false)


func _check(what: String, passed: bool) -> void:
	print("%s  %s" % ["ok  " if passed else "FAIL", what])
	if not passed:
		_failures += 1
