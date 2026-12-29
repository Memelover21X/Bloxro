class_name Hunt
extends RefCounted
## The rules for "Be the brute": one player hunts everyone else for two minutes,
## then someone else has a turn. A player on their own takes turns with the
## computer's brute.

const HUNT_SECONDS := 120.0
## How long the others have to hide before the hunter can move.
const HEAD_START := 10.0
const KILL_POINTS := 1
const SURVIVE_POINTS := 2
const CATCH_ALL_POINTS := 3

## Who is hunting in this round. Null means the computer's brute.
var hunter: Node3D = null

var _order: Array = []


## Decides everyone's turns. `humans` starts with the host.
func plan(humans: Array) -> void:
	_order = humans.duplicate()
	if _order.size() == 1:
		_order.append(null)
	else:
		_order.shuffle()


## With only a few players, everyone gets two turns.
func get_round_count() -> int:
	return _order.size() if _order.size() >= 3 else _order.size() * 2


func begin(round_number: int) -> void:
	hunter = null if _order.is_empty() else _order[(round_number - 1) % _order.size()]


func stop() -> void:
	hunter = null


func join(human: Node3D) -> void:
	_order.append(human)


## Returns true if they were the one hunting.
func leave(human: Node3D) -> bool:
	_order.erase(human)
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
		return "Survive for 2 minutes!" if round_time < 5.0 else _count_down(round_time)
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
