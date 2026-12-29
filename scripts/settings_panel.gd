class_name SettingsPanel
extends PokePanel
## The settings, on the right wall of the lobby.

const ROW_HEIGHT := 0.29
const ARROW_SIZE := Vector2(0.24, 0.22)

var _settings: GameSettings
var _values := {}


func build(level: GreyboxLevel, settings: GameSettings) -> void:
	_settings = settings
	front = Vector3(Lobby.HALF_WIDTH - DEPTH, 1.0, 58.5)
	facing = -1.0
	build_wall(level, Vector2(2.4, 1.7))
	_add_label("SETTINGS", Vector2(0, 1.05), 0.005)
	var row := 0
	for setting: String in GameSettings.CHOICES:
		var height := 0.6 - ROW_HEIGHT * row
		_add_label(GameSettings.TITLES[setting], Vector2(-0.75, height), 0.0024)
		_add_button("-" + setting, Vector2(-0.2, height), ARROW_SIZE, "<")
		_values[setting] = _add_label("", Vector2(0.37, height), 0.0024)
		_add_button("+" + setting, Vector2(0.95, height), ARROW_SIZE, ">")
		row += 1
	_show_values()


func _press(button: String) -> void:
	_settings.move(button.substr(1), 1 if button.begins_with("+") else -1)
	_show_values()


func _show_values() -> void:
	for setting: String in _values:
		_values[setting].text = _settings.get_text(setting)
