class_name LoadingScreen
extends Node3D
## A dark screen with a flickering title, a loading bar and a pair of red eyes
## that creep closer. It floats in front of the player and turns with them
## slowly, because text stuck to the face is uncomfortable in VR.

const TITLE := "BLOXRO"
## While this is open, the camera sees nothing outside this render layer.
const LAYER := 4
const BAR_WIDTH := 1.1
const TIPS: Array[String] = [
	"It hears you before it sees you.",
	"If it grabs you, shake your hands.",
	"It can't follow you into the tunnels.",
	"Climb, turn and drop. Never run in a straight line.",
	"Your friends won't stay friendly forever.",
	"Shove someone else into its path.",
	"Punch its face twice and it will let go.",
]

var _camera: Camera3D
var _usual_mask := 0
var _yaw := 0.0
var _progress := 0.0
var _shown_progress := 0.0
var _time := 0.0
var _title: Label3D
var _status: Label3D
var _tip: Label3D
var _bar: MeshInstance3D
var _eyes: Array[MeshInstance3D] = []
var _boom := AudioStreamPlayer.new()


func setup(camera: Camera3D) -> void:
	_camera = camera
	_usual_mask = camera.cull_mask
	top_level = true
	visible = false
	_title = _add_label(Vector3(0, 0.35, -2.2), 0.005, 96)
	_status = _add_label(Vector3(0, -0.28, -2.2), 0.0022, 40)
	_tip = _add_label(Vector3(0, -0.5, -2.2), 0.0024, 40)
	_tip.modulate = Color(0.65, 0.65, 0.65)
	_add_box(Vector3(0, -0.12, -2.21), Vector3(BAR_WIDTH + 0.04, 0.06, 0.01), Color(0.12, 0.12, 0.13))
	_bar = _add_box(Vector3(0, -0.12, -2.2), Vector3(1, 0.03, 0.01), Color(0.65, 0.04, 0.03))
	for side: float in [-1.0, 1.0]:
		var eye := _add_box(Vector3(0.1 * side, 0, 0), Vector3.ONE, MonkeyAvatar.RED_EYES)
		eye.mesh = SphereMesh.new()
		_eyes.append(eye)
	_boom.stream = Sounds.thud()
	_boom.pitch_scale = 0.4
	add_child(_boom)


func open(title: String, status: String) -> void:
	_title.text = title
	_tip.text = TIPS.pick_random()
	_time = 0.0
	_progress = 0.0
	_shown_progress = 0.0
	set_progress(0.0, status)
	visible = true
	_camera.cull_mask = LAYER
	_yaw = _get_camera_yaw()
	_boom.play()


func close() -> void:
	visible = false
	_camera.cull_mask = _usual_mask


func set_progress(amount: float, status: String) -> void:
	_progress = amount
	_status.text = status


func _process(delta: float) -> void:
	if not visible:
		return
	_time += delta
	_yaw = lerp_angle(_yaw, _get_camera_yaw(), minf(1.5 * delta, 1.0))
	global_transform = Transform3D(Basis(Vector3.UP, _yaw), _camera.global_position)

	_shown_progress = move_toward(_shown_progress, _progress, 0.7 * delta)
	var width := maxf(_shown_progress * BAR_WIDTH, 0.001)
	_bar.scale.x = width
	_bar.position.x = (width - BAR_WIDTH) * 0.5

	# The title flickers gently. Fast flashing could be dangerous.
	var glow := 0.8 + 0.2 * sin(_time * 3.0)
	_title.modulate = Color(0.8, 0.05, 0.04) * glow
	_title.modulate.a = 1.0
	_creep_closer()


func _creep_closer() -> void:
	var distance := lerpf(14.0, 5.0, _shown_progress)
	var blink := 0.1 if fmod(_time, 2.7) > 2.55 else 1.0
	for i in _eyes.size():
		var side := -1.0 if i == 0 else 1.0
		_eyes[i].position = Vector3(0.17 * side, 0.9 + 0.05 * sin(_time * 1.3), -distance)
		_eyes[i].scale = Vector3(0.15, 0.1 * blink, 0.08)


func _get_camera_yaw() -> float:
	var back := _camera.global_basis.z
	return atan2(back.x, back.z)


func _add_label(at: Vector3, pixel_size: float, font_size: int) -> Label3D:
	var label := Label3D.new()
	label.position = at
	label.pixel_size = pixel_size
	label.font_size = font_size
	label.layers = LAYER
	add_child(label)
	return label


func _add_box(at: Vector3, size: Vector3, color: Color) -> MeshInstance3D:
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = color
	material.disable_fog = true
	var mesh := BoxMesh.new()
	mesh.size = size
	var box := MeshInstance3D.new()
	box.mesh = mesh
	box.material_override = material
	box.position = at
	box.layers = LAYER
	add_child(box)
	return box
