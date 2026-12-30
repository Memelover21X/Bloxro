class_name Hub
extends Node3D
## The base: a big room where everyone starts. Each game has a statue, with
## buttons in front of it that lead to that game's lobby.

const MIDDLE := Vector3(0, 0, 110)
const HALF_WIDTH := 14.0
const HALF_DEPTH := 11.0
const HEIGHT := 9.0
const PLAYER_START := Vector3(0, 1.0, 117)
const BOT_STARTS: Array[Vector3] = [Vector3(-4, 0, 112), Vector3(4, 0, 113), Vector3(1, 0, 109)]
const STATUE_Z := 102.2
const STATUE_X := 5.0
## Tall enough that the buttons on its front don't hide the statue.
const PLINTH := Vector3(3.4, 1.7, 2.4)
const STONE := Color(0.13, 0.13, 0.15)

var _statues: Array[MonkeyAvatar] = []


## Adds the room to `level`, so that players can touch it.
func build(level: GreyboxLevel) -> void:
	var width := HALF_WIDTH * 2.0
	var depth := HALF_DEPTH * 2.0
	level.add_box(MIDDLE + Vector3.DOWN, Vector3(width, 1, depth))
	level.add_box(MIDDLE + Vector3.UP * HEIGHT, Vector3(width, 0.5, depth))
	for side: float in [-1.0, 1.0]:
		var across := Vector3.RIGHT * side * (HALF_WIDTH + 0.25)
		var along := Vector3.BACK * side * (HALF_DEPTH + 0.25)
		level.add_box(MIDDLE + across, Vector3(0.5, HEIGHT, depth))
		level.add_box(MIDDLE + along, Vector3(width, HEIGHT, 0.5))
	_build_playground(level)
	_build_statues(level)
	for spot: Vector3 in [Vector3(-7, 6, -2), Vector3(7, 6, -2), Vector3(0, 6, 7)]:
		var lamp := FailingLamp.new()
		lamp.position = MIDDLE + spot
		add_child(lamp)
		lamp.omni_range = 15.0
	_add_words("BLOXRO", MIDDLE + Vector3(0, 6.6, -HALF_DEPTH + 0.05), 0.022)
	_add_words("Pick a game", MIDDLE + Vector3(0, 5.0, -HALF_DEPTH + 0.05), 0.008)


## Somewhere along the back of the room, so that players don't start on top of
## each other.
static func pick_start() -> Vector3:
	return PLAYER_START + Vector3(randf_range(-4.0, 4.0), 0.0, randf_range(-1.0, 1.0))


static func is_inside(point: Vector3) -> bool:
	var gap := (point - MIDDLE).abs()
	return gap.x <= HALF_WIDTH and gap.z <= HALF_DEPTH and gap.y <= HEIGHT


## A clear part of the floor, for bots to wander around.
func get_random_spot() -> Vector3:
	return MIDDLE + Vector3(randf_range(-6.0, 6.0), 0.75, randf_range(-3.0, 6.0))


## Things to climb and swing from while deciding.
func _build_playground(level: GreyboxLevel) -> void:
	var climbable := GreyboxLevel.Surface.CLIMBABLE
	for side: float in [-1.0, 1.0]:
		level.add_box(MIDDLE + Vector3(10.5 * side, 0, 7.5), Vector3(4, 5, 4), climbable)
		level.add_box(MIDDLE + Vector3(8.5 * side, 0, 1.0), Vector3(0.8, HEIGHT, 0.8), climbable)
	level.add_box(MIDDLE + Vector3(0, 4.7, 7.5), Vector3(17, 0.3, 1.2))


func _build_statues(level: GreyboxLevel) -> void:
	for side: float in [-1.0, 1.0]:
		level.add_box(Vector3(STATUE_X * side, 0, STATUE_Z), PLINTH)
	# The brute, with its arms in the air.
	var brute := _add_statue(2.6, true)
	var head := Vector3(-STATUE_X, PLINTH.y + 0.75 * 2.6, STATUE_Z)
	brute.pose(_face_front(head), head + Vector3(2.0, 1.2, 0.7), head + Vector3(-2.0, 1.2, 0.7))
	# Two players, in the middle of a fight.
	var middle := Vector3(STATUE_X, PLINTH.y + 0.75 * 1.7, STATUE_Z)
	for side: float in [-1.0, 1.0]:
		var fighter := _add_statue(1.7, false)
		var at := middle + Vector3(0.95 * side, 0, 0)
		var turned := Transform3D(Basis(Vector3.UP, PI * 0.5 * side), at)
		var fist := at + Vector3(-1.3 * side, 0.1, 0.25 * side)
		var guard := at + Vector3(-0.5 * side, -0.4, -0.4 * side)
		fighter.pose(turned, guard, fist)
	var glow := OmniLight3D.new()
	glow.light_color = MonkeyAvatar.RED_EYES
	glow.light_energy = 1.5
	glow.omni_range = 6.0
	glow.position = Vector3(-STATUE_X, 2.2, STATUE_Z + 2.0)
	add_child(glow)


func _add_statue(size: float, is_brute: bool) -> MonkeyAvatar:
	var statue := MonkeyAvatar.new()
	statue.size = size
	if is_brute:
		BruteBot.dress(statue)
	else:
		statue.fur = STONE.lightened(0.25)
		statue.face = STONE.lightened(0.5)
	add_child(statue)
	_statues.append(statue)
	return statue


## Heads look along -Z, so this turns one towards the room.
func _face_front(at: Vector3) -> Transform3D:
	return Transform3D(Basis(Vector3.UP, PI), at)


func _add_words(text: String, at: Vector3, pixel_size: float) -> void:
	var label := Label3D.new()
	label.text = text
	label.position = at
	label.pixel_size = pixel_size
	label.font_size = 96
	label.outline_size = 20
	label.modulate = Color(0.8, 0.08, 0.05)
	add_child(label)
