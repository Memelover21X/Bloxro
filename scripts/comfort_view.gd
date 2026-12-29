class_name ComfortView
extends MeshInstance3D
## Darkens the edges of the view during fast movement, which helps against
## feeling sick. It hangs in front of the camera.

const PIXELS := 64
const DISTANCE := 0.35
## Movement slower than this never darkens anything, in m/s.
const SLOW := 2.5
const FAST := 8.0

## How dark it gets at full speed, from 0 to 1.
var strength := 0.5

var _shown := 0.0
var _material := StandardMaterial3D.new()


func _ready() -> void:
	_material.albedo_texture = ImageTexture.create_from_image(_paint())
	_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_material.disable_fog = true
	_material.no_depth_test = true
	_material.render_priority = 10
	var quad := QuadMesh.new()
	quad.size = Vector2(2.4, 2.4)
	mesh = quad
	material_override = _material
	position = Vector3(0, 0, -DISTANCE)
	visible = false


func tick(delta: float, speed: float) -> void:
	var goal := clampf((speed - SLOW) / (FAST - SLOW), 0.0, 1.0) * strength
	_shown = move_toward(_shown, goal, 3.0 * delta)
	visible = _shown > 0.01
	_material.albedo_color = Color(1.0, 1.0, 1.0, _shown)


## Clear in the middle, and black at the edges.
func _paint() -> Image:
	var image := Image.create_empty(PIXELS, PIXELS, false, Image.FORMAT_RGBA8)
	for y in PIXELS:
		for x in PIXELS:
			var at := Vector2(x + 0.5, y + 0.5) / PIXELS - Vector2(0.5, 0.5)
			image.set_pixel(x, y, Color(0, 0, 0, smoothstep(0.09, 0.2, at.length())))
	return image
