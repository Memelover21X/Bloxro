class_name FriendlyBot
extends MonkeyBot
## Hangs around with the player, and runs for cover when the brute is near.

const WALK_SPEED := 2.5
const FLEE_SPEED := 5.5
const FEAR_DISTANCE := 14.0

var player: ArmPlayer
var brute: BruteBot

var _goal := Vector3.ZERO
var _goal_time := 0.0
var _fleeing := false


func _think(delta: float) -> void:
	_goal_time -= delta
	var scared := _is_scared()
	if scared and not _fleeing:
		_fleeing = true
		_goal = _pick_escape()
		_goal_time = 10.0
	elif _goal_time <= 0.0:
		_fleeing = scared
		_goal = _pick_escape() if scared else _pick_stroll()
		_goal_time = 10.0 if scared else randf_range(4.0, 8.0)

	_right_pose = Vector3.INF
	if not _fleeing and _is_near_player():
		# Stop for a wave.
		face(player.global_position, delta)
		_right_pose = Vector3(0.45 + 0.12 * sin(_goal_time * 9.0), 0.35, -0.2)
		stay(delta)
	else:
		move_to(_goal, FLEE_SPEED if _fleeing else WALK_SPEED, delta)


func _is_scared() -> bool:
	if brute == null or not brute.is_dangerous():
		return false
	return global_position.distance_to(brute.global_position) < FEAR_DISTANCE


func _is_near_player() -> bool:
	return player != null and player.alive and mode == Mode.GROUND \
			and global_position.distance_to(player.global_position) < 2.5


## The best place that is close to this bot, but not towards the brute.
func _pick_escape() -> Vector3:
	var best := global_position
	var best_score := -INF
	for spot in level.escape_spots:
		var mine := global_position.distance_to(spot)
		var score := brute.global_position.distance_to(spot) - 1.2 * mine + randf_range(0.0, 8.0)
		if mine > 3.0 and score > best_score:
			best = spot
			best_score = score
	return best


func _pick_stroll() -> Vector3:
	var middle := Vector3.ZERO
	var spread := GreyboxLevel.HALF_SIZE - 3.0
	if player != null and player.alive and randf() < 0.5:
		middle = player.global_position
		spread = 4.0
	var spot := middle + Vector3(randf_range(-spread, spread), 0.0, randf_range(-spread, spread))
	return level.nearest_free(spot, false) + Vector3.UP * head_height()
