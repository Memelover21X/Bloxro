class_name FriendlyBot
extends MonkeyBot
## Hangs around with the player and runs from the brute. If someone attacks it,
## it runs off to heal or hits back. In the showdown it goes for everyone.

const WALK_SPEED := 2.5
const FLEE_SPEED := 6.0
const FIGHT_SPEED := 4.8
const FEAR_DISTANCE := 14.0
const PUNCH_REACH := 1.25
const WINDUP_SECONDS := 0.4
const GRUDGE_SECONDS := 12.0
## How often a wounded bot runs instead of fighting back.
const RUN_CHANCE := 0.7
const ESCAPE_SECONDS := 9.0

var player: ArmPlayer
## Whoever is the brute at the moment.
var brute: Node3D
## Everyone it might fight, including itself.
var rivals: Array = []
var is_showdown := false
## Set while it is waiting in the lobby.
var lobby: Lobby = null
## Set while it is hanging around in the base.
var hub: Hub = null

var _goal := Vector3.ZERO
var _goal_time := 0.0
var _fleeing := false
var _enemy: Node3D = null
var _grudge_time := 0.0
var _windup := 0.0
var _punch_time := 0.0
var _tired_time := 0.0
var _escape_time := 0.0
var _vote_time := 0.0
var _vote := 0
var _poke_time := 0.0


func revive(at: Vector3) -> void:
	super(at)
	visible = true
	lobby = null
	hub = null
	is_showdown = false
	_enemy = null
	_grudge_time = 0.0
	_goal_time = 0.0
	_fleeing = false
	_escape_time = 0.0


## Joins the others in the lobby, to walk around and vote.
func enter_lobby(new_lobby: Lobby, at: Vector3) -> void:
	revive(at)
	lobby = new_lobby
	room_middle = Lobby.MIDDLE
	room_reach = Lobby.HALF_DEPTH
	_vote = randi_range(0, MapStyles.ALL.size() - 1)
	_vote_time = randf_range(2.0, 11.0)
	_poke_time = 0.0
	_goal = lobby.get_random_spot()


func enter_hub(new_hub: Hub, at: Vector3) -> void:
	revive(at)
	hub = new_hub
	room_middle = Hub.MIDDLE
	room_reach = Hub.HALF_DEPTH
	_goal = hub.get_random_spot()


func remember_attacker(attacker: Node3D) -> void:
	super(attacker)
	if attacker != null and attacker != brute:
		_enemy = attacker
		_grudge_time = GRUDGE_SECONDS


## Drops someone who has left the game.
func forget(rival: Node3D) -> void:
	if _enemy == rival:
		_enemy = null
		_windup = 0.0
		_punch_time = 0.0


func hit(life: int, push: Vector3, attacker: Node3D) -> void:
	super(life, push, attacker)
	if alive and attacker != brute and _escape_time <= 0.0 and randf() < RUN_CHANCE:
		_escape_time = ESCAPE_SECONDS
		_fleeing = false  # Picks somewhere to run to.


func _think(delta: float) -> void:
	_fists = 1.0 if _windup > 0.0 or _punch_time > 0.0 else 0.0
	if lobby != null:
		_wait_in_lobby(delta)
		return
	if hub != null:
		_goal_time -= delta
		_right_pose = Vector3.INF
		_hang_around(delta, hub.get_random_spot())
		return
	_goal_time -= delta
	_grudge_time -= delta
	_punch_time -= delta
	_tired_time -= delta
	_escape_time -= delta
	_right_pose = Vector3.INF
	var scared := _is_scared()
	if scared and not _fleeing:
		_fleeing = true
		_windup = 0.0
		_goal = _pick_escape()
		_goal_time = 10.0
	elif _goal_time <= 0.0:
		_fleeing = scared
		_goal = _pick_escape() if scared else _pick_stroll()
		_goal_time = 10.0 if scared else randf_range(4.0, 8.0)

	if not _fleeing and _find_enemy():
		_fight(delta)
	elif not _fleeing and _is_near_player():
		# Stop for a wave.
		face(player.global_position, delta)
		_right_pose = Vector3(0.45 + 0.12 * sin(_goal_time * 9.0), 0.35, -0.2)
		stay(delta)
	else:
		move_to(_goal, FLEE_SPEED if _fleeing else WALK_SPEED, delta)


func _wait_in_lobby(delta: float) -> void:
	_vote_time -= delta
	_goal_time -= delta
	_right_pose = Vector3.INF
	if _poke_time > 0.0:
		_poke_time -= delta
		face(global_position + Vector3.FORWARD, delta)
		_right_pose = Vector3(0.25, 0.15, -0.8)
		stay(delta)
		if _poke_time <= 0.0:
			lobby.vote(self, _vote)
			_goal = lobby.get_random_spot()
			# Sometimes it changes its mind.
			_vote = randi_range(0, MapStyles.ALL.size() - 1)
			_vote_time = randf_range(4.0, 25.0)
	elif _vote_time <= 0.0:
		if _stroll_to(lobby.get_voting_spot(_vote), delta):
			_poke_time = 0.6
	else:
		_hang_around(delta, lobby.get_random_spot())


## Waves at the player, or wanders over to `next_spot` when it gets bored.
func _hang_around(delta: float, next_spot: Vector3) -> void:
	if _is_near_player():
		face(player.global_position, delta)
		_right_pose = Vector3(0.45 + 0.12 * sin(_goal_time * 9.0), 0.35, -0.2)
		stay(delta)
	elif _stroll_to(_goal, delta) and _goal_time <= 0.0:
		_goal = next_spot
		_goal_time = randf_range(2.0, 5.0)


## Walks straight there, as the lobby has a clear floor. True on arrival.
func _stroll_to(spot: Vector3, delta: float) -> bool:
	if mode != Mode.GROUND:
		stay(delta)
		return false
	if global_position.distance_to(spot) < 0.05:
		stay(delta)
		return true
	face(spot, delta)
	global_position = global_position.move_toward(spot, WALK_SPEED * delta)
	_animate(delta, WALK_SPEED)
	return false


func _find_enemy() -> bool:
	if _enemy != null and _enemy.alive and _grudge_time > 0.0:
		return true
	_enemy = null
	if not is_showdown:
		return false
	var nearest := INF
	for rival in rivals:
		if rival == self or not rival.alive:
			continue
		var distance := global_position.distance_to(rival.global_position)
		if distance < nearest:
			nearest = distance
			_enemy = rival
	return _enemy != null


func _fight(delta: float) -> void:
	var gap := global_position.distance_to(_enemy.global_position)
	if _punch_time > 0.0:
		_right_pose = Vector3(0.05, -0.1, -0.95)
		stay(delta)
	elif _windup > 0.0:
		face(_enemy.global_position, delta)
		_right_pose = Vector3(0.45, 0.0, 0.35)
		stay(delta)
		_windup -= delta
		if _windup <= 0.0:
			_swing(gap)
	elif gap < PUNCH_REACH - 0.15 and _tired_time <= 0.0:
		_windup = WINDUP_SECONDS
	elif gap < PUNCH_REACH - 0.15:
		face(_enemy.global_position, delta)
		stay(delta)
	else:
		move_to(_enemy.global_position, FIGHT_SPEED, delta)


func _swing(gap: float) -> void:
	_punch_time = 0.25
	_tired_time = randf_range(1.0, 2.0)
	if gap > PUNCH_REACH or _enemy.health.stagger > 0.0:
		return
	if not level.can_see(global_position, _enemy.global_position):
		return
	_enemy.health.stagger = Fists.STAGGER_SECONDS
	if randf() < 0.7:
		_enemy.hit(1, forward() * Fists.PUNCH_PUSH + Vector3.UP * 2.0, self)
	else:
		_enemy.shove(forward() * Fists.SHOVE_PUSH + Vector3.UP * 2.5, self)


func _is_scared() -> bool:
	if _escape_time > 0.0:
		return true
	if brute == null or not brute.is_dangerous():
		return false
	return global_position.distance_to(brute.global_position) < FEAR_DISTANCE


func _is_near_player() -> bool:
	return player != null and player.alive and mode == Mode.GROUND \
			and global_position.distance_to(player.global_position) < 2.5


## The best place that is close to this bot, but not towards the danger.
func _pick_escape() -> Vector3:
	var danger: Node3D = _enemy if _escape_time > 0.0 and _enemy != null else brute
	var best := global_position
	var best_score := -INF
	for spot in level.escape_spots:
		var mine := global_position.distance_to(spot)
		var score := danger.global_position.distance_to(spot) - 1.2 * mine + randf_range(0.0, 8.0)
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
