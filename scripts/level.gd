class_name GreyboxLevel
extends Node3D
## Grey-box movement course, built from plain boxes.

enum Surface { NORMAL, CLIMBABLE, SLICK }

const COLORS := {
	Surface.NORMAL: Color(0.55, 0.56, 0.58),
	Surface.CLIMBABLE: Color(0.85, 0.42, 0.12),
	Surface.SLICK: Color(0.35, 0.65, 0.9),
}
## The mirror faces +X, next to where the player starts.
const MIRROR_X := -3.0
## How much of a sideways push slides off, instead of moving the player.
const SLIP := {Surface.NORMAL: 0.03, Surface.CLIMBABLE: 0.03, Surface.SLICK: 0.8}


func _ready() -> void:
	_build_room()
	_build_climbing_tower()
	_build_wall_jump_corridor()
	_build_fling_course()
	_build_slick_wall()
	_build_mirror()


## Adds a solid box. `base` is the middle of its underside.
func add_box(base: Vector3, size: Vector3, surface := Surface.NORMAL) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.position = base + Vector3.UP * size.y * 0.5
	body.collision_layer = 5 if surface == Surface.CLIMBABLE else 1
	body.collision_mask = 0
	body.set_meta("slip", SLIP[surface])

	var shape := BoxShape3D.new()
	shape.size = size
	var collider := CollisionShape3D.new()
	collider.shape = shape
	body.add_child(collider)

	var mesh := BoxMesh.new()
	mesh.size = size
	var material := StandardMaterial3D.new()
	material.albedo_color = COLORS[surface]
	material.roughness = 0.05 if surface == Surface.SLICK else 0.95
	mesh.material = material
	var visual := MeshInstance3D.new()
	visual.mesh = mesh
	body.add_child(visual)

	add_child(body)
	return body


func _build_room() -> void:
	add_box(Vector3(0, -1, 0), Vector3(40, 1, 40))
	add_box(Vector3(0, 0, -20.5), Vector3(42, 14, 1))
	add_box(Vector3(0, 0, 20.5), Vector3(42, 14, 1))
	add_box(Vector3(-20.5, 0, 0), Vector3(1, 14, 40))
	add_box(Vector3(20.5, 0, 0), Vector3(1, 14, 40))
	# Pillars to weave around at speed.
	for i in 4:
		add_box(Vector3(-3.0 + 6.0 * (i % 2), 0, 14.0 - 3.0 * i), Vector3(1, 4, 1))


## The 10 m climb from the design doc's first test.
func _build_climbing_tower() -> void:
	add_box(Vector3(0, 0, -12), Vector3(5, 10, 5), Surface.CLIMBABLE)
	# Visual handholds only, so they can't snag the hands.
	for row in 12:
		for column in 4:
			var hold := MeshInstance3D.new()
			var mesh := BoxMesh.new()
			mesh.size = Vector3(0.3, 0.1, 0.06)
			hold.mesh = mesh
			var shift := 0.3 if row % 2 == 0 else -0.3
			hold.position = Vector3(-1.8 + 1.2 * column + shift, 0.6 + 0.8 * row, -9.48)
			add_child(hold)
	_add_sign("CLIMB 10 m\nHold grip on the wall and pull down", Vector3(0, 2.2, -9.4), 0.0)


func _build_wall_jump_corridor() -> void:
	add_box(Vector3(12, 0, -8), Vector3(0.5, 7, 8))
	add_box(Vector3(14.1, 0, -8), Vector3(0.5, 5, 8))
	add_box(Vector3(16.35, 0, -8), Vector3(4, 5, 8))
	_add_sign("WALL JUMP\nPush off one side, then the other", Vector3(13.05, 2.6, -3.9), 0.0)


func _build_fling_course() -> void:
	for i in 4:
		var base := Vector3(-14, 0, 8.0 - 5.0 * i)
		add_box(base, Vector3(3, 2.5 + 1.5 * i, 2), Surface.CLIMBABLE)
	_add_sign("FLING\nPull hard and let go to launch", Vector3(-14, 1.6, 9.1), 0.0)


func _build_slick_wall() -> void:
	add_box(Vector3(12, 0, 8), Vector3(6, 6, 1), Surface.SLICK)
	_add_sign("SLICK\nYou can push off this, but not grab it", Vector3(12, 1.6, 8.6), 0.0)


## Only a frame: main.gd stands a mirrored copy of the player behind it.
func _build_mirror() -> void:
	add_box(Vector3(MIRROR_X, 0, 2.7), Vector3(0.15, 2.4, 0.15))
	add_box(Vector3(MIRROR_X, 0, 5.3), Vector3(0.15, 2.4, 0.15))
	add_box(Vector3(MIRROR_X, 2.4, 4), Vector3(0.15, 0.15, 2.75))
	# An unseen pane stops players from climbing through.
	var pane := add_box(Vector3(MIRROR_X, 0, 4), Vector3(0.05, 2.4, 2.5), Surface.SLICK)
	(pane.get_child(1) as MeshInstance3D).visible = false
	_add_sign("MIRROR", Vector3(MIRROR_X + 0.1, 2.75, 4), PI / 2.0)


func _add_sign(text: String, at: Vector3, yaw: float) -> void:
	var label := Label3D.new()
	label.text = text
	label.position = at
	label.rotation.y = yaw
	label.pixel_size = 0.006
	label.outline_size = 12
	add_child(label)
