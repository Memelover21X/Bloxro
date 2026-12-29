class_name Fists
extends RefCounted
## What a player's hands can do to other characters:
## - swing a closed fist to punch, which breaks armour plates
## - swing an open hand to shove, which only knocks people back
## - close a hand on someone to grab them, for a moment
##
## The brute does all of this harder. It can also grab someone with both hands and
## pull them apart.

const SWING_SPEED := 2.5
## Falling faster than this makes a punch count as a dive, in m/s.
const DIVE_SPEED := 8.0
const GRAB_SECONDS := 1.5
const GRAB_COOLDOWN := 4.0
const PUNCH_PUSH := 5.0
const SHOVE_PUSH := 8.0
## How long after a hit before the same person can be hit again.
const STAGGER_SECONDS := 0.75
const HAND_RADIUS := 0.08
const BRUTE_SWING_SPEED := 4.5
const BRUTE_GRAB_SECONDS := 2.5
const BRUTE_COOLDOWN := 2.0
const BRUTE_PUNCH_PUSH := 8.0
const BRUTE_HAND_RADIUS := 0.18
## How much longer a grip with both hands lasts.
const TWO_HANDS_BONUS := 1.5
## How much further apart the hands must get to tear someone in two.
const RIP_DISTANCE := 0.9

## Everyone these hands can touch.
var rivals: Array = []
var holding: Node3D = null

var _owner: Node3D
var _hold_hand := -1
var _hold_time := 0.0
var _hold_offset := Vector3.ZERO
var _cooldown := 0.0
var _was_closed: Array[bool] = [false, false]
var _is_brute := false
var _hold_at := Vector3.ZERO
var _has_both_hands := false
var _pull_start := 0.0


func _init(for_owner: Node3D) -> void:
	_owner = for_owner


func set_brute(is_brute: bool) -> void:
	release(Vector3.ZERO)
	_is_brute = is_brute
	_cooldown = 0.0


func tick(delta: float) -> void:
	_cooldown = maxf(_cooldown - delta, 0.0)
	if holding == null:
		return
	_hold_time += delta
	if not holding.held or holding.holder != _owner:
		_forget_hold()  # Killed, rescued, or taken by the brute.
	elif _hold_time >= _get_grab_seconds() or holding.struggle >= 1.0:
		release(Vector3.ZERO)


## Updates one hand. `motion` is its velocity compared with its owner's body.
## Returns true when the hand hit or grabbed someone.
func use_hand(index: int, at: Vector3, motion: Vector3, closed: bool) -> bool:
	var just_closed := closed and not _was_closed[index]
	_was_closed[index] = closed
	if holding != null and index == _hold_hand:
		if closed:
			_hold_at = at
			holding.hold_point = at + _hold_offset
		else:
			release(motion)
		return false
	if holding != null and _is_brute:
		return _pull_apart(at, closed, just_closed)
	for rival in rivals:
		if rival == _owner or not rival.alive or not _is_touching(rival, at):
			continue
		if motion.length() >= _get_swing_speed():
			if _swing_at(rival, at, motion, closed):
				return true
		elif just_closed and _can_grab(rival):
			_grab(rival, index, at)
			return true
	return false


## Lets go of whoever is held, throwing them if the hand was moving.
func release(motion: Vector3) -> void:
	if holding == null:
		return
	var victim := holding
	_forget_hold()
	if victim.held and victim.holder == _owner:
		if motion.length() > _get_swing_speed():
			victim.throw(motion.limit_length(8.0), _owner)
		else:
			victim.launch(motion)


func _forget_hold() -> void:
	holding = null
	_hold_hand = -1
	_has_both_hands = false
	_cooldown = BRUTE_COOLDOWN if _is_brute else GRAB_COOLDOWN


func _get_swing_speed() -> float:
	return BRUTE_SWING_SPEED if _is_brute else SWING_SPEED


func _get_grab_seconds() -> float:
	if not _is_brute:
		return GRAB_SECONDS
	return BRUTE_GRAB_SECONDS + (TWO_HANDS_BONUS if _has_both_hands else 0.0)


## What the brute's other hand does while it is holding someone.
func _pull_apart(at: Vector3, closed: bool, just_closed: bool) -> bool:
	if not closed:
		_has_both_hands = false
		return false
	var gap := at.distance_to(_hold_at)
	if just_closed and _is_touching(holding, at):
		_has_both_hands = true
		_pull_start = gap
		return true
	if not _has_both_hands or gap < _pull_start + RIP_DISTANCE:
		return false
	var victim := holding
	_forget_hold()
	victim.rip(_owner)
	return true


func _swing_at(rival: Node3D, at: Vector3, motion: Vector3, closed: bool) -> bool:
	var towards: Vector3 = rival.global_position - _owner.global_position
	if rival.health.stagger > 0.0 or motion.dot(towards) <= 0.0:
		return false
	rival.health.stagger = STAGGER_SECONDS
	towards.y = 0.0
	var direction := (towards.normalized() + motion.normalized() * 0.5).normalized()
	if closed:
		var push := BRUTE_PUNCH_PUSH if _is_brute else PUNCH_PUSH
		var strong: bool = (_is_head(rival, at) and not _is_brute) or _owner.velocity.y < -DIVE_SPEED
		rival.hit(2 if strong else 1, direction * push + Vector3.UP * 2.0, _owner)
	else:
		rival.shove(direction * SHOVE_PUSH + Vector3.UP * 2.5, _owner)
	return true


func _can_grab(rival: Node3D) -> bool:
	return holding == null and _cooldown <= 0.0 and rival.size < 1.5 \
			and not rival.held and rival.health.safe_time <= 0.0


func _grab(rival: Node3D, index: int, at: Vector3) -> void:
	holding = rival
	_hold_hand = index
	_hold_time = 0.0
	_hold_at = at
	_hold_offset = rival.global_position - at
	rival.grab(_owner)


func _is_head(rival: Node3D, at: Vector3) -> bool:
	return at.y > rival.global_position.y - 0.2 * rival.size  # Above the chin.


## Bodies are treated as an upright pill below the head.
func _is_touching(rival: Node3D, at: Vector3) -> bool:
	var middle: Vector3 = rival.global_position
	middle.y = clampf(at.y, middle.y - 0.5 * rival.size, middle.y)
	var hand_radius := BRUTE_HAND_RADIUS if _is_brute else HAND_RADIUS
	return at.distance_to(middle) < 0.19 * rival.size + hand_radius
