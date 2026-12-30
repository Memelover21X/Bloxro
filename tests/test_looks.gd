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
	_computer.build(level, _settings, Vector3(-13.65, 0, 107.6), PI / 2.0, true)
	_computer.join_pressed.connect(_on_join_pressed)
	_settings.changed.connect(_on_settings_changed)
	_on_settings_changed()

	_test_looks()
	_test_names()
	_test_room_page()
	_test_both_hands()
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
	_check("it isn't in a room at first", _shows("none") and _shows("0"))
	_type(["1", "2", "enter"])
	_check("short codes aren't joined", _joined == "")
	_type(["1", "2", "B", "delete", "A"])
	_check("typed letters appear", _computer._code == "1212A" and _shows("A"))
	_type(["9"])
	_check("and no more than five", _computer._code == "1212A")
	_type(["enter"])
	_check("a full code is joined", _joined == "1212A")
	_computer.set_room("1212A", 5)
	_check("the screen shows the room", _shows("1212A") and _shows("5"))


func _test_both_hands() -> void:
	var keyboard := _computer.keyboard
	var hands: Array[Vector3] = [_find(keyboard, "Q"), _find(keyboard, "P") + Vector3.RIGHT]
	keyboard.poke(hands)
	hands[1] = _find(keyboard, "P")
	keyboard.poke(hands)
	_check("one hand can type while the other rests", _computer._code == "QP")
	keyboard.poke(hands)
	_check("without repeating", _computer._code == "QP")
	# Take both hands away, so that they can press again.
	hands = [keyboard._raise(Vector2.ZERO, 1.0), keyboard._raise(Vector2.ZERO, 1.0)]
	keyboard.poke(hands)
	_type(["delete", "delete"])
	_check("delete takes letters away", _computer._code == "")


func _test_color_page() -> void:
	_poke("page color")
	_check("the page changes", not _shows("room code:") and _has_button("random"))
	_poke("swatch " + _computer._get_swatch(0, 0).to_html(false))
	var fur := PlayerLook.get_fur(_settings.look)
	_check("a swatch colours the fur", PlayerLook.describe(fur) == "Red")
	var plain_face := PlayerLook.get_face(_settings.look)
	_check("and gives it a grey face", PlayerLook.describe(plain_face) == "Grey")
	_poke("face")
	_poke("swatch " + _computer._get_swatch(0, 5).to_html(false))
	var face := PlayerLook.get_face(_settings.look)
	_check("the face can be different", PlayerLook.describe(face) == "Blue")
	_check("without changing the fur", PlayerLook.get_fur(_settings.look) == fur)
	_poke("fur")
	_poke("darker")
	_check("fur can be darker", PlayerLook.get_fur(_settings.look).v < fur.v)
	_poke("random")
	_check("random gives a real look", PlayerLook.is_valid(_settings.look))
	_poke("reset")
	_check("reset forgets it", _settings.look == "")


func _test_settings_page() -> void:
	_poke("page settings")
	_poke("+ arms")
	_check("settings change", _settings.get_text("arms") == "1.4x" and _shows("1.4x"))
	_type(["7"])
	_check("typing goes back to the room page", _computer._code == "7" and _shows("room code:"))


func _on_join_pressed(code: String) -> void:
	_joined = code


func _on_settings_changed() -> void:
	_computer.show_look(_settings.look if _settings.look != "" else PlayerLook.get_default(1))


func _has_button(button_name: String) -> bool:
	for button in _computer._buttons:
		if button["name"] == button_name:
			return true
	return false


func _shows(text: String) -> bool:
	for thing in _computer._contents:
		if thing is Label3D and thing.text == text:
			return true
	return false


func _type(keys: Array[String]) -> void:
	for key in keys:
		_poke_panel(_computer.keyboard, key)


func _poke(button_name: String) -> void:
	_poke_panel(_computer, button_name)


## Pokes the middle of a button, then takes the hand away.
func _poke_panel(panel: PokePanel, button_name: String) -> void:
	var hands: Array[Vector3] = [_find(panel, button_name)]
	panel.poke(hands)
	hands[0] = panel._raise(Vector2.ZERO, 1.0)
	panel.poke(hands)


## Just in front of the middle of a button.
func _find(panel: PokePanel, button_name: String) -> Vector3:
	for button in panel._buttons:
		if button["name"] == button_name:
			return panel._raise(button["at"], 0.06)
	_check("there is a button called " + button_name, false)
	return Vector3.ZERO


func _check(what: String, passed: bool) -> void:
	print("%s  %s" % ["ok  " if passed else "FAIL", what])
	if not passed:
		_failures += 1
