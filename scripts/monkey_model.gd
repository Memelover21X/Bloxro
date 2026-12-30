class_name MonkeyModel
extends Node3D
## The player or the brute, from the files that art/apes/build.py makes. Its bones
## are placed in code, from a head and two hands.

const APE := "res://scenes/ape.glb"
const BRUTE := "res://scenes/brute.glb"
## How big the model is made. It already has the right size.
const MODEL_SCALE := 1.0
## The point in the model that goes where the player's eyes are.
const EYES := Vector3(0.0, 0.75, 0.0)
## How far the wrist is from the middle of the hand.
const PALM := 0.05
## How much of the way a hand turns towards its new position each time.
const HAND_EASE := 0.35
## Each finger has two joints. Their angles when it is fully bent, in radians.
const FINGERS: Array[String] = ["First", "Second", "Thumb"]
const KNUCKLE_BEND := 1.35
const TIP_BEND := 1.5
## Even an open hand is a little curled, unless it is flat on something.
const RELAXED := 0.12
const FINGER_EASE := 0.4
const SIDES: Array[String] = ["Left", "Right"]
## The palette's colours, in the order that the models expect. The first two are the
## fur and the face.
const FIXED_COLORS: Array[Color] = [
	Color(1, 1, 1), Color(0.03, 0.03, 0.03), Color(0.75, 0.05, 0.05), Color(0.66, 0.33, 0.34),
	Color(0.36, 0.006, 0.01), Color(0.74, 0.17, 0.15)
]
## Which of them shines, on the brute.
const GLOW_SLOT := 4
const OUTLINE_WIDTH := 0.006

static var _templates := {}

var is_brute := false
## Render layer for the head and body, so that a player's camera can skip them.
var body_layer := 1

var _skeleton: Skeleton3D
var _palette: ImageTexture
var _hands: Array[MeshInstance3D] = []
## The first wounds, and the ones that open after them.
var _wounds: Array[Array] = [[], []]
## How each hand is turned now, so that it can turn smoothly.
var _hand_turns: Array[Quaternion] = [Quaternion.IDENTITY, Quaternion.IDENTITY]


## How far the fingers should bend, and do now, for each hand. See MonkeyAvatar.
var _wanted_bends: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
var _bends: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]


## Reads the files. Call this while loading, as it takes a moment.
static func prepare() -> void:
	for file: String in [APE, BRUTE]:
		if _templates.has(file):
			continue
		var document := GLTFDocument.new()
		var state := GLTFState.new()
		if document.append_from_file(file, state) == OK:
			_templates[file] = document.generate_scene(state)
		else:
			push_error("Couldn't read " + file)


func _ready() -> void:
	prepare()
	var file := BRUTE if is_brute else APE
	if not _templates.has(file):
		return
	var copy := (_templates[file] as Node3D).duplicate() as Node3D
	add_child(copy)
	_skeleton = copy.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
	_palette = ImageTexture.create_from_image(_paint(Color.WHITE, Color.GRAY))
	var material := _make_material()
	for found in copy.find_children("*", "MeshInstance3D", true, false):
		var part := found as MeshInstance3D
		part.material_override = material
		# Arms stretch further than Godot expects.
		part.extra_cull_margin = 2.0
		if "Wounds" in part.name:
			_wounds[1 if "Wounds2" in part.name else 0].append(part)
			part.visible = false
		if part.name.begins_with("Head") or part.name.begins_with("Body"):
			part.layers = body_layer
	for side in SIDES:
		_hands.append(copy.find_child(side + "HandMesh", true, false) as MeshInstance3D)


func _make_material() -> StandardMaterial3D:
	# A slightly bigger black copy, seen only from behind, makes a cartoon outline.
	var outline := StandardMaterial3D.new()
	outline.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	outline.albedo_color = Color(0.02, 0.02, 0.02)
	outline.cull_mode = BaseMaterial3D.CULL_FRONT
	outline.grow = true
	outline.grow_amount = OUTLINE_WIDTH
	var material := StandardMaterial3D.new()
	material.albedo_texture = _palette
	material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	material.roughness = 0.85
	material.next_pass = outline
	if is_brute:
		# The rims of its eyes shine in the dark.
		var shine := Image.create_empty(FIXED_COLORS.size() + 2, 1, false, Image.FORMAT_RGBA8)
		shine.fill(Color.BLACK)
		shine.set_pixel(GLOW_SLOT, 0, MonkeyAvatar.RED_EYES)
		material.emission_enabled = true
		material.emission = Color.BLACK
		material.emission_texture = ImageTexture.create_from_image(shine)
		material.emission_energy_multiplier = 2.0
	return material


func set_colors(fur: Color, face: Color) -> void:
	if _palette != null:
		_palette.update(_paint(fur, face))


func set_hand_materials(left: Material, right: Material) -> void:
	if _hands.size() == 2:
		_hands[0].material_override = left
		_hands[1].material_override = right


## Takes effect at the next pose().
func bend_fingers(hands: Array[Vector3]) -> void:
	_wanted_bends = hands


func show_wounds(life: int) -> void:
	for i in 2:
		var is_open := life < Health.MAX_LIFE - i
		for wound: MeshInstance3D in _wounds[i]:
			wound.visible = is_open


## Everything is in world space. `facing` is upright, and looks along -Z. `normals`
## say which way the surface that each hand is on faces, or are zero.
func pose(
	head: Transform3D,
	facing: Basis,
	size: float,
	hands: Array[Vector3],
	normals: Array[Vector3]
) -> void:
	if _skeleton == null:
		return
	# The model looks along +Z, so it is turned around.
	var around := facing * Basis(Vector3.UP, PI)
	var stretched := around.scaled(Vector3.ONE * MODEL_SCALE * size)
	global_transform = Transform3D(stretched, head.origin - stretched * EYES)

	var tilt := around.inverse() * head.basis * Basis(Vector3.UP, PI)
	var bone := _skeleton.find_bone("Head")
	var rest := _skeleton.get_bone_rest(bone)
	_place(bone, EYES + tilt * (rest.origin - EYES), tilt * rest.basis, 1.0)

	var to_model := global_transform.affine_inverse()
	for i in 2:
		var normal := (around.inverse() * normals[i]).normalized()
		_pose_arm(i, to_model * hands[i], normal)


## Everything is in the model's space, where the left side is +X.
func _pose_arm(index: int, palm: Vector3, normal: Vector3) -> void:
	var side := SIDES[index]
	var outward := Vector3.RIGHT if index == 0 else Vector3.LEFT
	var upper := _skeleton.find_bone(side + "UpperArm")
	var lower := _skeleton.find_bone(side + "LowerArm")
	var hand := _skeleton.find_bone(side + "Hand")
	var shoulder := _skeleton.get_bone_rest(upper).origin
	var reach := shoulder.direction_to(palm)
	var fingers := reach
	if normal != Vector3.ZERO:
		fingers = _lay_flat(reach, normal)
	var wrist := palm - fingers * PALM
	var elbow := ArmBend.find_elbow(
		shoulder, wrist, outward, Vector3.FORWARD, 1.0 / MODEL_SCALE
	)
	if normal == Vector3.ZERO:
		# A free hand carries on in line with the forearm.
		fingers = elbow.direction_to(palm)
		wrist = palm - fingers * PALM
	_stretch(upper, lower, shoulder, elbow)
	_stretch(lower, hand, elbow, wrist)
	var turn := _get_hand_turn(hand, fingers, normal, outward).get_rotation_quaternion()
	_hand_turns[index] = _hand_turns[index].slerp(turn, HAND_EASE)
	_place(hand, wrist, Basis(_hand_turns[index]), 1.0)
	_pose_fingers(index, normal != Vector3.ZERO)


## Fingers stay straight on a surface, so that they never bend into it.
func _pose_fingers(index: int, is_flat: bool) -> void:
	var goal := Vector3.ZERO
	if not is_flat:
		goal = Vector3.ONE * RELAXED + _wanted_bends[index] * (1.0 - RELAXED)
	_bends[index] = _bends[index].lerp(goal, FINGER_EASE)
	for i in FINGERS.size():
		var knuckle := _skeleton.find_bone(SIDES[index] + FINGERS[i] + "1")
		var tip := _skeleton.find_bone(SIDES[index] + FINGERS[i] + "2")
		_bend(knuckle, _bends[index][i] * KNUCKLE_BEND)
		_bend(tip, _bends[index][i] * TIP_BEND)


## Turns a finger's joint towards the palm, from how it rests.
func _bend(bone: int, angle: float) -> void:
	var rest := _skeleton.get_bone_rest(bone).basis.get_rotation_quaternion()
	_skeleton.set_bone_pose_rotation(bone, rest * Quaternion(Vector3.RIGHT, angle))


## Which way the fingers point when a hand is flat on a surface.
func _lay_flat(reach: Vector3, normal: Vector3) -> Vector3:
	var along := reach.slide(normal)
	if along.length() < 0.35:
		# Pushing straight at it: fingers go forwards on floors, and up on walls.
		var usual := Vector3.BACK if absf(normal.y) > 0.7 else Vector3.UP
		along += usual.slide(normal)
	return along.normalized()


## The fingers rest pointing down, with the palm towards the model's front.
func _get_hand_turn(hand: int, fingers: Vector3, normal: Vector3, outward: Vector3) -> Basis:
	var resting := Basis(Vector3.UP.cross(Vector3.FORWARD), Vector3.DOWN, Vector3.BACK)
	var palm_side := -normal
	if normal == Vector3.ZERO:
		# In the air, palms face down and towards the body.
		palm_side = (Vector3.DOWN - outward * 0.7 + Vector3.FORWARD * 0.4).slide(fingers)
		palm_side = palm_side.normalized()
	var flat := Basis(fingers.cross(palm_side), fingers, palm_side)
	return flat * resting.inverse() * _skeleton.get_bone_rest(hand).basis


## Lays a bone between two points. `next` is the bone that follows it.
func _stretch(bone: int, next: int, start: Vector3, end: Vector3) -> void:
	var resting := _skeleton.get_bone_rest(bone).origin.distance_to(
		_skeleton.get_bone_rest(next).origin
	)
	var length := maxf(start.distance_to(end), 0.02)
	_place(bone, start, _get_turn(bone, start.direction_to(end)), length / resting)


## Turns a bone from how it rests to point along `direction`, without twisting.
func _get_turn(bone: int, direction: Vector3) -> Basis:
	var rest := _skeleton.get_bone_rest(bone).basis
	if direction.length() < 0.5:
		return rest
	return Basis(Quaternion(rest.y.normalized(), direction)) * rest


func _place(bone: int, at: Vector3, turn: Basis, stretch: float) -> void:
	_skeleton.set_bone_pose_position(bone, at)
	_skeleton.set_bone_pose_rotation(bone, turn.get_rotation_quaternion())
	_skeleton.set_bone_pose_scale(bone, Vector3(1.0, stretch, 1.0))


static func _paint(fur: Color, face: Color) -> Image:
	var colors: Array[Color] = [fur, face]
	colors.append_array(FIXED_COLORS)
	var image := Image.create_empty(colors.size(), 1, false, Image.FORMAT_RGBA8)
	for i in colors.size():
		image.set_pixel(i, 0, colors[i])
	return image
