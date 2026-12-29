class_name Hunt
extends RefCounted
## The rules for "Be the brute": one player hunts everyone else for a minute, then
## someone else has a turn. A player on their own takes turns with the
## computer's brute.

const ROUNDS := 2
const HUNT_SECONDS := 60.0
## How long the others have to hide before the hunter can move.
const HEAD_START := 8.0
const KILL_POINTS := 1
const SURVIVE_POINTS := 2
const CATCH_ALL_POINTS := 3

## Who is hunting in this round. Null means the computer's brute.
var hunter: Node3D = null

var _order: Array = []
## How many turns each player has had, over all matches.
var _turns := {}


## Decides everyone's turns. `humans` starts with the host.
func plan(humans: Array) -> void:
	_order = humans.duplicate()
	if _order.size() == 1:
		_order.append(null)
	else:
		# There are only two turns, so whoever has had fewest goes first.
		_order.shuffle()
		_order.sort_custom(_has_had_fewer_turns)


func _has_had_fewer_turns(a: Node3D, b: Node3D) -> bool:
	return _turns.get(a, 0) < _turns.get(b, 0)


func begin(round_number: int) -> void:
	hunter = null if _order.is_empty() else _order[(round_number - 1) % _order.size()]
	if hunter != null:
		_turns[hunter] = _turns.get(hunter, 0) + 1


func stop() -> void:
	hunter = null


func join(human: Node3D) -> void:
	_order.append(human)


## Returns true if they were the one hunting.
func leave(human: Node3D) -> bool:
	_order.erase(human)
	_turns.erase(human)
	if hunter != human or human == null:
		return false
	hunter = null
	return true


func count_survivors(fighters: Array) -> int:
	var count := 0
	for fighter in fighters:
		if fighter != hunter and fighter.alive:
			count += 1
	return count


## What to tell a player during the hunt, or nothing.
func get_news(player: Node3D, hunter_name: String, round_time: float) -> String:
	if hunter == null:
		return "Survive for 1 minute!" if round_time < 5.0 else _count_down(round_time)
	var wait := HEAD_START - round_time
	if hunter == player:
		if wait > 0.0:
			return "YOU ARE THE BRUTE\nThey're hiding... %d" % ceili(wait)
		if round_time < HEAD_START + 3.0:
			return "GET THEM!"
	elif wait > 0.0:
		return "%s is the brute. HIDE!\n%d" % [hunter_name, ceili(wait)]
	return _count_down(round_time)


func _count_down(round_time: float) -> String:
	var left := HUNT_SECONDS - round_time
	if left < 10.0 or (left < 31.0 and left > 27.0):
		return "%d seconds left" % maxi(ceili(left), 0)
	return ""
