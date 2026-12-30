class_name BruteBot
extends MonkeyBot
## The enemy: twice the size, long arms, and faster than any player.
##
## It prowls the map and hunts mostly by sound. Loud hands, running and talking
## draw it in, but it sees poorly, so staying still and quiet can fool it. Once
## it loses track of someone it searches nearby, then goes back to prowling.
## It also roars before chasing, winds up before attacking, tires out, climbs
## slowly and can't fit through small gaps.

enum State {
	ASLEEP, PROWL, INVESTIGATE, SEARCH, ROAR, CHASE, WINDUP, PUNCH, GRAB, RIP, REST, TIRED, STUNNED
}

const WAKE_SECONDS := 8.0
const CHASE_SPEED := 7.6
const PROWL_SPEED := 2.8
const INVESTIGATE_SPEED := 4.5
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
## It only sees what is in front of it, and not far.
const SIGHT_DISTANCE := 9.0
const SIGHT_CONE := 0.5
## Anything this close is noticed even in silence, unless a wall is between.
const FEEL_DISTANCE := 2.5
## A noise this close gives someone away completely.
const PINPOINT_DISTANCE := 7.0
## Walls make noises seem this much further away.
const WALL_MUFFLING := 0.6
## How long it chases blindly before admitting that it has lost someone.
const MEMORY_SECONDS := 2.5
const SEARCH_SECONDS := 10.0
## Punches it can take in quick succession before it is stunned.
const PAIN_LIMIT := 4.0
const PAIN_FADE := 0.4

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
## Where it last saw or heard someone.
var _clue := Vector3.ZERO
var _blind_time := 0.0
var _roam_goal := Vector3.ZERO
var _listen_time := 0.0
var _pain := 0.0
var _step_time := 0.0
var _growl := AudioStreamPlayer3D.new()
var _thud := AudioStreamPlayer3D.new()
var _eye_glow := OmniLight3D.new()


func _init() -> void:
	size = 2.0
	climb_speed = 2.0
	reach_up = 2.4
	dress(avatar)


func _ready() -> void:
	super()
	add_effects(self, _growl, _thud, _eye_glow)


static func dress(brute_avatar: MonkeyAvatar) -> void:
	brute_avatar.is_brute = true
	brute_avatar.fur = MonkeyAvatar.BRUTE_FUR
	brute_avatar.face = MonkeyAvatar.BRUTE_FACE


static func add_effects(
	body: Node3D, growl: AudioStreamPlayer3D, thud: AudioStreamPlayer3D, glow: OmniLight3D
) -> void:
	growl.stream = Sounds.growl()
	growl.unit_size = 12.0
	body.add_child(growl)
	thud.stream = Sounds.thud()
	thud.unit_size = 8.0
	body.add_child(thud)
	glow.light_color = MonkeyAvatar.RED_EYES
	glow.omni_range = 4.0
	glow.light_energy = 1.2
	body.add_child(glow)


## Starts again from its lair, at the beginning of a round.
func go_to_sleep(at: Vector3) -> void:
	revive(at)
	visible = true
	yaw = -PI * 0.75
	target = null
	_ignored.clear()
	_pain = 0.0
	_enter(State.ASLEEP)


## Out of the game, while a player is the brute.
func bench() -> void:
	alive = false
	paused = true
	visible = false
	target = null


## Drops someone who has left the game.
func forget(someone: Node3D) -> void:
	_ignored.erase(someone)
	if target == someone:
		target = null


## Punches can't wound it, but enough of them stun it. Head punches count double.
func hit(life: int, _push: Vector3, attacker: Node3D) -> void:
	if state == State.STUNNED:
		return
	_pain += life
	_growl.play()
	if _pain >= PAIN_LIMIT:
		_pain = 0.0
		if _still_has_target():
			target.let_go()
			target.health.safe_time = 1.0
		_enter(State.STUNNED)
	elif state in [State.ASLEEP, State.PROWL, State.INVESTIGATE, State.SEARCH]:
		_start_hunt(attacker)


## Far too heavy to shove, and now it knows where you are.
func shove(_push: Vector3, attacker: Node3D) -> void:
	hit(0, Vector3.ZERO, attacker)


func is_dangerous() -> bool:
	return state != State.ASLEEP


func seconds_until_awake() -> float:
	return maxf(WAKE_SECONDS - _state_time, 0.0) if state == State.ASLEEP else 0.0


func _think(delta: float) -> void:
	_clock += delta
	_eye_glow.position = forward() * 0.6
	_state_time += delta
	_pain = maxf(_pain - PAIN_FADE * delta, 0.0)
	_left_pose = Vector3.INF
	_right_pose = Vector3.INF
	var is_closed := state in [State.WINDUP, State.PUNCH, State.GRAB, State.RIP]
	_fists = 1.0 if is_closed else 0.0
	if state == State.ASLEEP:
		_pose_hands(Vector3(0.3, -0.69, -0.3), Vector3(-0.3, -0.69, -0.3))
		stay(delta)
		if _state_time >= WAKE_SECONDS:
			_start_prowl()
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
	elif state == State.PROWL or state == State.SEARCH:
		_roam(delta)
	elif state == State.INVESTIGATE:
		_investigate(delta)
	else:
		_recover(delta)


func _enter(next: State) -> void:
	state = next
	_state_time = 0.0


func _start_prowl() -> void:
	target = null
	_roam_goal = _random_spot(Vector3.ZERO, GreyboxLevel.HALF_SIZE - 4.0)
	_enter(State.PROWL)


## Looks around the last clue before giving up.
func _start_search() -> void:
	_roam_goal = _clue
	_enter(State.SEARCH)


func _start_hunt(found: Node3D) -> void:
	target = found
	_clue = found.global_position
	_blind_time = 0.0
	_patience = PATIENCE_SECONDS
	_breath = BREATH_SECONDS
	_enter(State.ROAR)
	_growl.play()


## Notices anyone it can see, or reacts to the loudest noise. Returns true if
## that changed what it is doing.
func _use_senses() -> bool:
	var loudest: Node3D = null
	var loudest_margin := 0.0
	for candidate in prey:
		if not _can_hunt(candidate) or _ignored.get(candidate, 0.0) > _clock:
			continue
		var margin := _hearing_margin(candidate)
		var distance := global_position.distance_to(candidate.global_position)
		if _can_spot(candidate) or (margin > 0.0 and distance < PINPOINT_DISTANCE):
			_start_hunt(candidate)
			return true
		if margin > loudest_margin:
			loudest = candidate
			loudest_margin = margin
	if loudest == null:
		return false
	target = loudest
	# It only knows roughly where a distant noise came from.
	var blur := global_position.distance_to(loudest.global_position) * 0.12
	_clue = _random_spot(loudest.global_position, blur)
	_clue.y = loudest.global_position.y
	_enter(State.INVESTIGATE)
	return true


## Goes to look at a noise that nobody is standing at, such as a broken bottle.
## It isn't fooled while it can tell where its target is.
func hear(at: Vector3, loudness: float) -> void:
	var is_idle := state in [State.PROWL, State.SEARCH, State.INVESTIGATE]
	var is_unsure := state == State.CHASE and _blind_time > 0.4
	if paused or not (is_idle or is_unsure):
		return
	var carry := loudness
	if not level.can_see(global_position, at + Vector3.UP * 0.3):
		carry *= WALL_MUFFLING
	if global_position.distance_to(at) > carry:
		return
	target = null
	_clue = level.nearest_free(at, true) + Vector3.UP * head_height()
	_listen_time = 0.0
	_enter(State.INVESTIGATE)


## Above zero when it can hear someone. Louder and closer gives a bigger number.
func _hearing_margin(candidate: Node3D) -> float:
	var ears := global_position
	var carry: float = candidate.noise
	var distance := ears.distance_to(candidate.global_position)
	if carry <= distance:
		return carry - distance  # Too quiet even without walls.
	if not level.can_see(ears, candidate.global_position):
		carry *= WALL_MUFFLING
	return carry - distance


func _can_spot(candidate: Node3D) -> bool:
	var gap: Vector3 = candidate.global_position - global_position
	var distance := gap.length()
	if distance > SIGHT_DISTANCE:
		return false
	if distance > FEEL_DISTANCE and forward().dot(gap / distance) < SIGHT_CONE:
		return false
	return level.can_see(global_position, candidate.global_position)


func _roar(delta: float) -> void:
	if not _can_hunt(target):
		_start_prowl()
		return
	face(target.global_position, delta)
	_pose_hands(Vector3(0.9, 0.5, -0.2), Vector3(-0.9, 0.5, -0.2))
	stay(delta)
	if _state_time >= ROAR_SECONDS:
		_enter(State.CHASE)


func _chase(delta: float) -> void:
	if not _can_hunt(target):
		_start_prowl()
		return
	if _can_spot(target) or _hearing_margin(target) > 0.0:
		_clue = target.global_position
		_blind_time = 0.0
	else:
		_blind_time += delta
	move_to(_clue, CHASE_SPEED, delta)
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
		_start_prowl()
	elif _blind_time > MEMORY_SECONDS:
		_start_search()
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
		target.hit(1, push, self)
		_thud.play()
		_enter(State.PUNCH)
	else:
		target.grab(self)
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
		if target.health.life <= 1 or randf() < 0.35:
			_enter(State.RIP)
		else:
			_throw()


func _throw() -> void:
	var direction := forward().rotated(Vector3.UP, randf_range(-0.5, 0.5))
	if randf() < 0.4:
		target.throw(direction * 3.0 + Vector3.DOWN * 9.0, self)  # Into the floor.
	else:
		target.throw(direction * 10.0 + Vector3.UP * 5.0, self)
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
		_start_search()


## Prowls the whole map, or searches around a clue. Stops to listen on the way.
func _roam(delta: float) -> void:
	if _use_senses():
		return
	if _listen_time > 0.0:
		_listen_time -= delta
		# Turn slowly from side to side.
		yaw += sin(_listen_time * 2.5) * 1.6 * delta
		stay(delta)
	else:
		var speed := INVESTIGATE_SPEED if state == State.SEARCH else PROWL_SPEED
		move_to(_roam_goal, speed, delta)
		_stomp(delta)
		if arrived:
			_listen_time = randf_range(1.0, 2.5)
			_roam_goal = (
				_random_spot(_clue, 6.0)
				if state == State.SEARCH
				else _random_spot(Vector3.ZERO, GreyboxLevel.HALF_SIZE - 4.0)
			)
	if state == State.SEARCH and _state_time > SEARCH_SECONDS:
		_start_prowl()


## Goes to see what made a noise.
func _investigate(delta: float) -> void:
	# A fresh noise updates the clue, twice a second at most.
	if _state_time > 0.5 and _use_senses():
		return
	move_to(_clue, INVESTIGATE_SPEED, delta)
	_stomp(delta)
	if arrived or _state_time > 12.0:
		_start_search()


func _random_spot(middle: Vector3, reach: float) -> Vector3:
	var shift := Vector3(randf_range(-reach, reach), 0.0, randf_range(-reach, reach))
	return level.nearest_free(middle + shift, true) + Vector3.UP * head_height()


func _can_hunt(candidate: Node3D) -> bool:
	return candidate != null and candidate.alive and candidate.health.safe_time <= 0.0


func _still_has_target() -> bool:
	return target != null and target.alive and target.held and target.holder == self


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
