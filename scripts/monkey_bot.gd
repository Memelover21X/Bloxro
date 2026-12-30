class_name MonkeyBot
extends Node3D
## Shared body for computer-controlled monkeys: running, climbing, falling and
## being hurt. Like the player, this node's origin is the head.
##
## Bots use the level's own map of boxes instead of the physics engine.

signal died

enum Mode { GROUND, CLIMB, TOP, AIR }

## Bots climb down rather than jump from higher than this, in metres.
const SAFE_DROP := 5.5

var level: GreyboxLevel
var size := 1.0
var climb_speed := 2.8
## How far above its head a bot can reach without climbing.
var reach_up := 1.0
var health := Health.new()
var avatar := MonkeyAvatar.new()
var alive := true
var held := false
## Frozen in place, while a round isn't running.
var paused := false
## The room it is in, so that a shove can't knock it out.
var room_middle := Vector3.ZERO
var room_reach := GreyboxLevel.HALF_SIZE
## Who is holding this bot.
var holder: Node3D = null
var hold_point := Vector3.ZERO
## How close a held bot is to breaking free, from 0 to 1.
var struggle := 0.0
## Its colours. See PlayerLook.
var look := ""
## How far away this bot can be heard, in metres.
var noise := 0.0
var mode := Mode.GROUND
var velocity := Vector3.ZERO
var yaw := 0.0
## True when the last move_to() had nowhere further to go.
var arrived := false

var _struggle_rate := 0.0
## Too shaken to do anything after a shove.
var _dazed_time := 0.0
## Counts down after being thrown. Until then, hitting something hurts more.
var _thrown_time := 0.0
var _path := PackedVector3Array()
var _path_index := 0
var _path_goal := Vector3.ZERO
var _repath_time := 0.0
var _climb_box := -1
var _gait := 0.0
var _speed_shown := 0.0
var _left_offset := Vector3.ZERO
var _right_offset := Vector3.ZERO
## Set these to pose the hands by hand, relative to the head and facing.
var _left_pose := Vector3.INF
var _right_pose := Vector3.INF
## How tightly its hands are closed, from 0 to 1.
var _fists := 0.0


func _ready() -> void:
	avatar.size = size
	add_child(avatar)
	_left_offset = _facing() * Vector3(-0.3, -0.6, 0.0) * size
	_right_offset = _facing() * Vector3(0.3, -0.6, 0.0) * size


func _physics_process(delta: float) -> void:
	tick(delta)


## Runs the bot for one physics tick. Subclasses add their decisions.
func tick(delta: float) -> void:
	if not alive or paused:
		return
	health.tick(delta)
	_thrown_time -= delta
	avatar.show_wounds(health.life)
	if held:
		struggle += _struggle_rate * delta
		global_position = global_position.move_toward(hold_point, 8.0 * delta)
		_animate(delta, 6.0)
	elif _dazed_time > 0.0:
		_dazed_time -= delta
		stay(delta)
	else:
		_think(delta)


func set_look(new_look: String) -> void:
	look = new_look
	avatar.set_look(look)


func revive(at: Vector3) -> void:
	alive = true
	held = false
	paused = false
	room_middle = Vector3.ZERO
	room_reach = GreyboxLevel.HALF_SIZE
	mode = Mode.GROUND
	velocity = Vector3.ZERO
	_dazed_time = 0.0
	_thrown_time = 0.0
	global_position = Vector3(at.x, head_height(), at.z)
	health.restore(5.0)
	avatar.visible = true
	_forget_path()


## Gets wounded and knocked back. `attacker` gets the credit.
func hit(life: int, push: Vector3, attacker: Node3D) -> void:
	if not alive or health.safe_time > 0.0:
		return
	remember_attacker(attacker)
	launch(push)
	_wound(life, push)


## Gets knocked back without being hurt.
func shove(push: Vector3, attacker: Node3D) -> void:
	if not alive or health.safe_time > 0.0:
		return
	remember_attacker(attacker)
	launch(push)
	_dazed_time = 0.8


## Torn in two by the brute.
func rip(attacker: Node3D) -> void:
	if alive and health.safe_time <= 0.0:
		remember_attacker(attacker)
		tear_apart()


## Sent flying by someone's grip. It will hurt if this ends against something.
func throw(push: Vector3, attacker: Node3D) -> void:
	remember_attacker(attacker)
	launch(push)
	_thrown_time = 3.0
	_dazed_time = 0.8


func remember_attacker(attacker: Node3D) -> void:
	health.blame(attacker)


func grab(by: Node3D) -> void:
	held = true
	holder = by
	remember_attacker(by)
	hold_point = global_position
	struggle = 0.0
	# Some struggle hard enough to escape, others don't.
	_struggle_rate = randf_range(0.1, 0.7)


func let_go() -> void:
	held = false
	launch(Vector3.ZERO)


func launch(push: Vector3) -> void:
	held = false
	velocity = push
	mode = Mode.AIR
	_forget_path()


func tear_apart() -> void:
	alive = false
	held = false
	avatar.visible = false
	Debris.burst(get_parent(), global_position, avatar.fur)
	died.emit()


## Sudden death takes a little life.
func lose_life() -> void:
	_wound(1, Vector3.UP)


## Opens wounds and sprays blood along `direction`.
func _wound(life: int, direction: Vector3) -> void:
	health.lose(life)
	if health.life <= 0:
		tear_apart()
	else:
		Debris.spray(get_parent(), global_position + Vector3.DOWN * 0.3, direction, 10 + 6 * life)


## Called on hitting the ground or a wall. The brute is too tough to care.
func _take_impact(speed: float, bounce: Vector3) -> void:
	var damage := Health.get_impact_damage(speed, _thrown_time > 0.0)
	if damage > 0 and not _is_big() and alive and health.safe_time <= 0.0:
		_thrown_time = 0.0
		_wound(damage, bounce)


func head_height() -> float:
	return 0.75 * size


func forward() -> Vector3:
	return -_facing().z


## Heads for `target`, which is where the head should end up.
func move_to(target: Vector3, speed: float, delta: float) -> void:
	arrived = false
	if mode == Mode.AIR:
		_fall(delta)
	elif mode == Mode.CLIMB:
		_climb(target, delta)
	elif mode == Mode.TOP:
		_walk_on_top(target, speed, delta)
	else:
		_run(target, speed, delta)


func stay(delta: float) -> void:
	if mode == Mode.AIR:
		_fall(delta)
	else:
		_animate(delta, 0.0)


func face(point: Vector3, delta: float) -> void:
	var away := point - global_position
	if Vector2(away.x, away.z).length() > 0.05:
		yaw = lerp_angle(yaw, atan2(-away.x, -away.z), minf(10.0 * delta, 1.0))


func _think(delta: float) -> void:
	stay(delta)


func _facing() -> Basis:
	return Basis(Vector3.UP, yaw)


func _is_big() -> bool:
	return size > 1.5


func _forget_path() -> void:
	_path = PackedVector3Array()
	_path_index = 0
	_repath_time = 0.0
	_climb_box = -1


func _run(target: Vector3, speed: float, delta: float) -> void:
	var goal := target
	var box := -1
	if target.y > global_position.y + reach_up:
		box = level.box_near(target, 1.5)
		if box >= 0:
			# Climb the nearest side to someone on top, or right below a climber.
			var on_top := target.y > level.boxes[box].end.y
			goal = level.wall_spot(box, global_position if on_top else target, 0.3 * size)
	goal.y = 0.0

	_repath_time -= delta
	if _repath_time <= 0.0 or _path_goal.distance_to(goal) > 2.0:
		_path = level.find_path(global_position, goal, _is_big())
		_path_index = mini(1, _path.size() - 1)
		_path_goal = goal
		_repath_time = 0.5

	var left_to_move := speed * delta
	while left_to_move > 0.0 and _path_index >= 0 and _path_index < _path.size():
		var next := _path[_path_index]
		next.y = head_height()
		var gap := global_position.distance_to(next)
		face(next, delta)
		global_position = global_position.move_toward(next, left_to_move)
		if gap > left_to_move:
			break
		left_to_move -= gap
		_path_index += 1

	arrived = _path_index < 0 or _path_index >= _path.size()
	if arrived and box >= 0:
		var gap_to_wall := Vector2(goal.x - global_position.x, goal.z - global_position.z)
		if gap_to_wall.length() < 1.6 * size:
			_climb_box = box
			mode = Mode.CLIMB
			arrived = false
	_animate(delta, 0.0 if arrived else speed)


func _climb(target: Vector3, delta: float) -> void:
	var box := level.boxes[_climb_box]
	var top_height := box.end.y + head_height()
	var place := global_position
	var spot := level.wall_spot(_climb_box, place, 0.3 * size)
	var beside := level.wall_spot(_climb_box, target, 0.3 * size)
	# Shuffle sideways towards the target, but never through the box.
	var level_with_me := Vector3(beside.x, spot.y, beside.z)
	if target.y < box.end.y and box.intersects_segment(spot, level_with_me) == null:
		spot = beside
	var goal_height := clampf(target.y, head_height(), top_height)
	var height := move_toward(place.y, goal_height, climb_speed * delta)
	place = place.move_toward(Vector3(spot.x, place.y, spot.z), 3.0 * delta)
	arrived = absf(height - place.y) < 0.001
	place.y = height
	global_position = place
	face(box.get_center(), delta)
	if place.y >= top_height - 0.01:
		mode = Mode.TOP
		# Step over the edge.
		var inside := box.grow(-0.3)
		global_position.x = clampf(place.x, inside.position.x, inside.end.x)
		global_position.z = clampf(place.z, inside.position.z, inside.end.z)
	elif place.y <= head_height() + 0.01 and target.y <= head_height() + 0.01:
		mode = Mode.GROUND
		_forget_path()
	_animate(delta, climb_speed)


func _walk_on_top(target: Vector3, speed: float, delta: float) -> void:
	var feet := global_position.y - head_height()
	var flat_target := Vector3(target.x, global_position.y, target.z)
	if global_position.distance_to(flat_target) < 0.15:
		arrived = true
		_animate(delta, 0.0)
		return
	face(flat_target, delta)
	var next := global_position.move_toward(flat_target, speed * delta)
	var wall := level.box_at(next + Vector3.DOWN * (head_height() - 0.3))
	if wall >= 0:
		_climb_box = wall
		mode = Mode.CLIMB
	elif absf(level.height_at(next, feet + 0.3) - feet) < 0.5:
		global_position = next
	elif feet - level.height_at(next, feet) > SAFE_DROP and _can_climb_down(target):
		mode = Mode.CLIMB
	else:
		# The edge. Hop off towards the target.
		velocity = global_position.direction_to(flat_target) * 3.5 + Vector3.UP * 1.5
		mode = Mode.AIR
	_animate(delta, speed)


## Finds the tower to climb down, instead of jumping off somewhere this high.
func _can_climb_down(target: Vector3) -> bool:
	if _is_big() or target.y > global_position.y - 1.0:
		return false
	_climb_box = level.box_near(global_position + Vector3.DOWN * (head_height() + 0.05), 1.5)
	return _climb_box >= 0


func _fall(delta: float) -> void:
	velocity.y -= GreyboxLevel.GRAVITY * delta
	var full_speed := velocity.length()
	var impact := 0.0
	var bounce := Vector3.UP
	var feet := global_position.y - head_height()
	var next := global_position + velocity * delta
	var reach := room_reach - 0.4 * size
	next.x = clampf(next.x, room_middle.x - reach, room_middle.x + reach)
	next.z = clampf(next.z, room_middle.z - reach, room_middle.z + reach)
	var ground := level.height_at(global_position, feet + 0.1)
	if level.box_at(Vector3(next.x, maxf(feet, ground + 0.1), next.z)) >= 0:
		# Hit a wall, so drop straight down.
		impact = Vector2(velocity.x, velocity.z).length()
		bounce = -velocity
		next.x = global_position.x
		next.z = global_position.z
		velocity.x = 0.0
		velocity.z = 0.0
	else:
		ground = level.height_at(next, feet + 0.1)
	if next.y - head_height() <= ground:
		if -velocity.y > impact:
			impact = -velocity.y
			bounce = Vector3.UP
		next.y = ground + head_height()
		velocity = Vector3.ZERO
		mode = Mode.TOP if ground > 0.1 else Mode.GROUND
		_forget_path()
	global_position = next
	_animate(delta, 5.0)
	if _thrown_time > 0.0 and impact > 1.0:
		impact = full_speed  # Skidding along the ground hurts too.
	_take_impact(impact, bounce)


## Swings the arms to match the speed, and places the visible body.
func _animate(delta: float, speed: float) -> void:
	_speed_shown = move_toward(_speed_shown, speed, 20.0 * delta)
	noise = _speed_shown * 3.0
	# This rate makes each hand stay still on the ground while it pushes.
	_gait = fmod(_gait + delta * TAU * _speed_shown / (1.8 * size), TAU)
	var ease_in := minf(18.0 * delta, 1.0)
	var left := _left_pose if _left_pose.is_finite() else _arm_swing(-1.0, _gait)
	var right := _right_pose if _right_pose.is_finite() else _arm_swing(1.0, _gait + PI)
	_left_offset = _left_offset.lerp(_facing() * left, ease_in)
	_right_offset = _right_offset.lerp(_facing() * right, ease_in)
	avatar.left_fingers = Vector3.ONE * _fists
	avatar.right_fingers = avatar.left_fingers
	avatar.left_normal = _get_hand_normal(_left_offset)
	avatar.right_normal = _get_hand_normal(_right_offset)
	avatar.pose(
		Transform3D(_facing(), global_position),
		global_position + _left_offset,
		global_position + _right_offset
	)


## Which way the surface that a hand is on faces, or zero.
func _get_hand_normal(offset: Vector3) -> Vector3:
	if mode == Mode.CLIMB:
		return -forward()
	var is_down := offset.y < -head_height() + 0.12 * size
	return Vector3.UP if is_down and mode != Mode.AIR and not held else Vector3.ZERO


func _arm_swing(side: float, angle: float) -> Vector3:
	var effort := minf(_speed_shown / 2.0, 1.0)
	if mode == Mode.CLIMB:
		return Vector3(0.25 * side, 0.1 + 0.4 * cos(angle), -0.35) * size
	if mode == Mode.AIR or held:
		return Vector3(0.55 * side, 0.1 + 0.3 * sin(angle), -0.2 * cos(angle)) * size
	var lift := maxf(-sin(angle), 0.0) * 0.3 * effort
	return Vector3(0.3 * side, -0.69 + lift, -0.45 * cos(angle) * effort) * size
