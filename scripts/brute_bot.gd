class_name BruteBot
extends MonkeyBot
## The enemy: twice the size, long arms, and faster than any player.
##
## Players can get away because it roars before chasing, winds up before
## attacking, tires out, climbs slowly and can't fit through small gaps.

enum State { ASLEEP, ROAR, CHASE, WINDUP, PUNCH, GRAB, RIP, REST, TIRED, STUNNED, WANDER }

const WAKE_SECONDS := 20.0
const CHASE_SPEED := 7.6
const WANDER_SPEED := 3.0
const ROAR_SECONDS := 1.5
const WINDUP_SECONDS := 0.7
const HOLD_SECONDS := 2.5
const REST_SECONDS := 4.0
const TIRED_SECONDS := 3.5
const STUNNED_SECONDS := 3.5
## How long it can chase before it has to catch its breath.
const BREATH_SECONDS := 6.0
## How long it tries for someone it can't reach before giving up on them.
const PATIENCE_SECONDS := 5.0
const ARM_REACH := 3.0

## Everyone it hunts: the player and the friendly bots.
var prey: Array = []
var target: Node3D = null
var state := State.ASLEEP

var _state_time := 0.0
var _breath := BREATH_SECONDS
var _patience := PATIENCE_SECONDS
var _clock := 0.0
## Who it has given up on, and until when.
var _ignored := {}
var _wander_goal := Vector3.ZERO
var _step_time := 0.0
var _growl := AudioStreamPlayer3D.new()
var _thud := AudioStreamPlayer3D.new()


func _init() -> void:
	size = 2.0
	climb_speed = 2.0
	reach_up = 2.4
	avatar.is_brute = true
	avatar.fur = Color(0.07, 0.065, 0.08)
	avatar.face = Color(0.16, 0.13, 0.14)


func _ready() -> void:
	super()
	_growl.stream = Sounds.growl()
	_growl.unit_size = 12.0
	add_child(_growl)
	_thud.stream = Sounds.thud()
	_thud.unit_size = 8.0
	add_child(_thud)


func is_dangerous() -> bool:
	return state != State.ASLEEP


func seconds_until_awake() -> float:
	return maxf(WAKE_SECONDS - _state_time, 0.0) if state == State.ASLEEP else 0.0


func _think(delta: float) -> void:
	_clock += delta
	_state_time += delta
	_left_pose = Vector3.INF
	_right_pose = Vector3.INF
	if state == State.ASLEEP:
		_pose_hands(Vector3(0.3, -0.69, -0.3), Vector3(-0.3, -0.69, -0.3))
		stay(delta)
		if _state_time >= WAKE_SECONDS:
			_start_hunt()
	elif state == State.ROAR:
		_roar(delta)
	elif state == State.CHASE:
		_chase(delta)
	elif state == State.WINDUP:
		_wind_up(delta)
	elif state == State.PUNCH:
		_right_pose = Vector3(0.1, -0.2, -1.4) * size
		stay(delta)
		if _state_time > 0.35:
			_enter(State.REST)
	elif state == State.GRAB:
		_hold(delta)
	elif state == State.RIP:
		_rip(delta)
	elif state == State.WANDER:
		_wander(delta)
	else:
		_recover(delta)


func _enter(next: State) -> void:
	state = next
	_state_time = 0.0


func _start_hunt() -> void:
	target = _pick_target()
	_patience = PATIENCE_SECONDS
	_breath = BREATH_SECONDS
	if target == null:
		_enter(State.WANDER)
		_wander_goal = global_position
	else:
		_enter(State.ROAR)
		_growl.play()


func _roar(delta: float) -> void:
	if not _can_hunt(target):
		_start_hunt()
		return
	face(target.global_position, delta)
	_pose_hands(Vector3(0.9, 0.5, -0.2), Vector3(-0.9, 0.5, -0.2))
	stay(delta)
	if _state_time >= ROAR_SECONDS:
		_enter(State.CHASE)


func _chase(delta: float) -> void:
	if not _can_hunt(target):
		_start_hunt()
		return
	move_to(target.global_position, CHASE_SPEED, delta)
	_stomp(delta)
	if mode == Mode.AIR:
		return
	if _can_reach(ARM_REACH - 0.2):
		_enter(State.WINDUP)
		return

	_breath -= delta
	if arrived:
		_patience -= delta
	if _patience <= 0.0:
		_ignored[target] = _clock + 10.0
		_start_hunt()
	elif _breath <= 0.0:
		_enter(State.TIRED)


func _wind_up(delta: float) -> void:
	if not _can_hunt(target):
		_enter(State.REST)
		return
	face(target.global_position, delta)
	_right_pose = Vector3(0.7, 0.5, 0.3) * size
	stay(delta)
	if _state_time < WINDUP_SECONDS:
		return
	if not _can_reach(ARM_REACH + 0.3):
		_enter(State.TIRED)  # Missed.
	elif randf() < 0.5:
		var push := forward() * 8.0 + Vector3.UP * 3.5
		target.hit(1, push)
		_thud.play()
		_enter(State.PUNCH)
	else:
		target.grab()
		_growl.play()
		_enter(State.GRAB)


func _hold(delta: float) -> void:
	if not _still_has_target():
		_enter(State.REST)
		return
	_carry(0.0)
	stay(delta)
	if target.struggle >= 1.0:
		target.let_go()
		target.health.safe_time = STUNNED_SECONDS
		_enter(State.STUNNED)
	elif _state_time >= HOLD_SECONDS:
		if target.health.plates <= 1 or randf() < 0.35:
			_enter(State.RIP)
		else:
			_throw()


func _throw() -> void:
	var direction := forward().rotated(Vector3.UP, randf_range(-0.5, 0.5))
	target.let_go()
	target.hit(1, direction * 10.0 + Vector3.UP * 5.0)
	_enter(State.PUNCH)


## Pulls the target apart into robot pieces.
func _rip(delta: float) -> void:
	if not _still_has_target():
		_enter(State.REST)
		return
	_carry(minf(_state_time / 0.6, 1.0) * 0.5)
	stay(delta)
	if _state_time >= 0.6:
		target.tear_apart()
		_thud.play()
		_enter(State.REST)


func _recover(delta: float) -> void:
	# Bent over, catching its breath.
	var sway := 0.05 * sin(_state_time * 6.0)
	_pose_hands(Vector3(0.35, -0.69, -0.35 + sway), Vector3(-0.35, -0.69, -0.35 - sway))
	stay(delta)
	var seconds := REST_SECONDS
	if state == State.TIRED:
		seconds = TIRED_SECONDS
	elif state == State.STUNNED:
		seconds = STUNNED_SECONDS
	if _state_time >= seconds:
		_start_hunt()


func _wander(delta: float) -> void:
	move_to(_wander_goal, WANDER_SPEED, delta)
	_stomp(delta)
	if arrived:
		var reach := GreyboxLevel.HALF_SIZE - 4.0
		var spot := Vector3(randf_range(-reach, reach), 0.0, randf_range(-reach, reach))
		_wander_goal = level.nearest_free(spot, true) + Vector3.UP * head_height()
	if _state_time > 2.0 and _pick_target() != null:
		_start_hunt()


func _pick_target() -> Node3D:
	var best: Node3D = null
	var best_distance := INF
	for candidate in prey:
		if not _can_hunt(candidate) or _ignored.get(candidate, 0.0) > _clock:
			continue
		var distance := global_position.distance_to(candidate.global_position)
		if distance < best_distance:
			best = candidate
			best_distance = distance
	return best


func _can_hunt(candidate: Node3D) -> bool:
	return candidate != null and candidate.alive and candidate.health.safe_time <= 0.0


func _still_has_target() -> bool:
	return target != null and target.alive and target.held


## True when the target is within arm's length, with nothing in the way.
func _can_reach(reach: float) -> bool:
	var chest := global_position + Vector3.DOWN * 0.4
	if chest.distance_to(target.global_position) > reach:
		return false
	return level.can_see(chest, target.global_position)


## Holds the target out in front, with both hands `spread` apart.
func _carry(spread: float) -> void:
	var middle := Vector3(0.0, 0.0, -0.8) * size
	target.hold_point = global_position + _facing() * middle
	_left_pose = middle + Vector3(-0.2 - spread, -0.2, 0.0)
	_right_pose = middle + Vector3(0.2 + spread, -0.2, 0.0)


func _pose_hands(right: Vector3, left: Vector3) -> void:
	_right_pose = right * size
	_left_pose = left * size


## Heavy footsteps, so players can hear it coming.
func _stomp(delta: float) -> void:
	_step_time -= delta
	if _step_time <= 0.0 and mode != Mode.AIR and not arrived:
		_thud.play()
		_step_time = 0.3 if state == State.CHASE else 0.6
