class_name BloodView
extends Node3D
## Blood that splashes around the edges of the player's view when they are hurt,
## then runs down and fades. The middle stays clear, so they can still escape.

const SPOTS := 9
const FADE_SECONDS := 2.8

var _material := StandardMaterial3D.new()
var _spots: Array[MeshInstance3D] = []
var _strength := 0.0


func _ready() -> void:
	_material.albedo_texture = BloodArt.get_texture(0)
	_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_material.disable_fog = true
	_material.no_depth_test = true
	_material.render_priority = 20
	for i in SPOTS:
		var spot := MeshInstance3D.new()
		spot.mesh = QuadMesh.new()
		spot.material_override = _material
		add_child(spot)
		_spots.append(spot)
	visible = false


## `amount` is from 0 to 1.
func splash(amount: float) -> void:
	_strength = clampf(maxf(_strength, amount), 0.0, 1.0)
	visible = true
	for i in SPOTS:
		var angle := TAU * i / SPOTS + randf_range(-0.3, 0.3)
		var distance := randf_range(0.42, 0.56)
		_spots[i].position = Vector3(cos(angle) * distance, sin(angle) * distance, -0.6)
		_spots[i].rotation.z = randf_range(0.0, TAU)
		_spots[i].scale = Vector3.ONE * randf_range(0.2, 0.4) * (0.6 + 0.4 * amount)


func _process(delta: float) -> void:
	if not visible:
		return
	_strength -= delta / FADE_SECONDS
	if _strength <= 0.0:
		_strength = 0.0
		visible = false
	_material.albedo_color = Color(1.0, 1.0, 1.0, minf(_strength * 1.5, 0.85))
	for spot in _spots:
		spot.position.y -= 0.012 * delta
