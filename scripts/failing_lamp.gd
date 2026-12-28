class_name FailingLamp
extends OmniLight3D
## An old lamp that flickers, and sometimes goes out for a moment.

@export var full_energy := 1.6

var _bulb: StandardMaterial3D
var _change_time := 0.0
var _goal := 1.0
var _level := 1.0


func _init() -> void:
	omni_range = 11.0
	shadow_enabled = false
	light_color = Color(1.0, 0.72, 0.42)


func _ready() -> void:
	_bulb = StandardMaterial3D.new()
	_bulb.albedo_color = Color(0.2, 0.17, 0.12)
	_bulb.emission_enabled = true
	_bulb.emission = light_color
	var mesh := BoxMesh.new()
	mesh.size = Vector3(0.7, 0.08, 0.16)
	var case := MeshInstance3D.new()
	case.mesh = mesh
	case.material_override = _bulb
	case.position.y = 0.15
	add_child(case)


func set_style(color: Color, energy: float) -> void:
	light_color = color
	full_energy = energy
	_bulb.emission = color


func _process(delta: float) -> void:
	_change_time -= delta
	if _change_time <= 0.0:
		var luck := randf()
		if luck < 0.12:
			_goal = 0.0
			_change_time = randf_range(0.3, 2.0)
		elif luck < 0.5:
			_goal = randf_range(0.25, 0.8)
			_change_time = randf_range(0.04, 0.15)
		else:
			_goal = 1.0
			_change_time = randf_range(0.3, 3.5)
	_level = move_toward(_level, _goal, 12.0 * delta)
	light_energy = full_energy * _level
	_bulb.emission_energy_multiplier = minf(full_energy, 1.6) * 1.5 * _level
