class_name GameSettings
extends RefCounted
## The player's own choices, kept between games.

signal changed

const FILE := "user://settings.cfg"
const SECTION := "player"
## Each setting's choices, in order, and which one to start on.
const CHOICES := {
	"turning": ["Snap 45", "Snap 30", "Smooth slow", "Smooth fast"],
	"arms": ["1.0x", "1.1x", "1.2x", "1.3x", "1.4x", "1.5x", "1.6x"],
	"comfort": ["Off", "Low", "High"],
	"brightness": ["Dark", "Normal", "Bright"],
	"voice": ["Ignored", "Heard"],
}
const TITLES := {
	"turning": "Turning",
	"arms": "Arm length",
	"comfort": "Darken edges",
	"brightness": "Brightness",
	"voice": "My voice",
}
const STARTS := {"turning": 0, "arms": 3, "comfort": 1, "brightness": 1, "voice": 1}

## The player's colours, or nothing until they pick some. See PlayerLook.
var look := ""

var _picked: Dictionary = STARTS.duplicate()


func load_file() -> void:
	var file := ConfigFile.new()
	if file.load(FILE) != OK:
		return
	for setting: String in CHOICES:
		var saved: Variant = file.get_value(SECTION, setting, STARTS[setting])
		if saved is int:
			_picked[setting] = clampi(saved, 0, CHOICES[setting].size() - 1)
	var saved_look: Variant = file.get_value(SECTION, "look", "")
	if PlayerLook.is_valid(saved_look):
		look = saved_look


func save_file() -> void:
	var file := ConfigFile.new()
	for setting: String in _picked:
		file.set_value(SECTION, setting, _picked[setting])
	file.set_value(SECTION, "look", look)
	file.save(FILE)


func get_index(setting: String) -> int:
	return _picked[setting]


func get_text(setting: String) -> String:
	return CHOICES[setting][_picked[setting]]


## Moves a setting on or back, stopping at the ends.
func move(setting: String, step: int) -> void:
	var next := clampi(get_index(setting) + step, 0, CHOICES[setting].size() - 1)
	if next != get_index(setting):
		_picked[setting] = next
		changed.emit()


func set_look(new_look: String) -> void:
	if new_look != look:
		look = new_look
		changed.emit()


func get_arm_scale() -> float:
	return 1.0 + 0.1 * get_index("arms")


## How much light there is in the dark, compared with normal.
func get_light() -> float:
	return [0.45, 1.0, 2.6][get_index("brightness")]


## How dark the edges get at full speed, from 0 to 1.
func get_comfort() -> float:
	return [0.0, 0.55, 1.0][get_index("comfort")]


func apply_to_player(player: ArmPlayer) -> void:
	player.chosen_look = look
	player.arm_scale = get_arm_scale()
	player.max_reach = 1.08 * get_arm_scale()
	var turning := get_index("turning")
	player.smooth_turn = turning >= 2
	player.snap_degrees = 30.0 if turning == 1 else 45.0
	player.smooth_degrees_per_second = 150.0 if turning == 3 else 75.0
