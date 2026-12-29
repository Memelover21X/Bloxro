class_name Scrap
extends Node3D
## A bottle or can that can be picked up and thrown.

enum State { FREE, HELD, FLYING, BROKEN }

const GLASS := Color(0.18, 0.42, 0.22)
const TIN := Color(0.6, 0.35, 0.25)

## Bottles smash. Cans clatter, and can be used again.
var is_bottle := true
var home := Vector3.ZERO
var state := State.FREE
var holder: Node3D = null
## 0 for the left hand, 1 for the right.
var hand := 0
var velocity := Vector3.ZERO
## Who threw it, so that it doesn't hit them.
var thrower: Node3D = null
var broken_time := 0.0
## How long a guest trusts what it did before hearing back from the host.
var trust_time := 0.0

var _visual := MeshInstance3D.new()
var _sound := AudioStreamPlayer3D.new()


func _ready() -> void:
	var mesh := CylinderMesh.new()
	mesh.bottom_radius = 0.045
	mesh.top_radius = 0.02 if is_bottle else 0.045
	mesh.height = 0.24 if is_bottle else 0.14
	mesh.radial_segments = 10
	mesh.rings = 1
	var material := StandardMaterial3D.new()
	material.albedo_color = GLASS if is_bottle else TIN
	material.roughness = 0.1 if is_bottle else 0.35
	# A faint glow, so that it can be found in the dark.
	material.emission_enabled = true
	material.emission = material.albedo_color
	material.emission_energy_multiplier = 0.35
	_visual.mesh = mesh
	_visual.material_override = material
	add_child(_visual)
	_sound.stream = Sounds.shatter() if is_bottle else Sounds.clang()
	_sound.unit_size = 9.0
	add_child(_sound)


## Shows how it looks in its current state.
func show_state() -> void:
	_visual.visible = state != State.BROKEN


func spin(delta: float) -> void:
	_visual.rotation.x += 11.0 * delta


func play_crash() -> void:
	_sound.play()


func go_home() -> void:
	state = State.FREE
	holder = null
	thrower = null
	velocity = Vector3.ZERO
	global_position = home
	_visual.rotation = Vector3.ZERO
	show_state()
