extends Node3D
## Checks the "Be the brute" mode, played alone. Run with:
##   godot --headless --path . res://tests/test_hunt.tscn

const DT := 1.0 / 72.0
const HEAD := Vector3(0, 1.6, 0)
const REST_LEFT := HEAD + Vector3(-0.25, -0.35, -0.1)
const REST_RIGHT := HEAD + Vector3(0.25, -0.35, -0.1)

var _match: BotMatch
var _player: ArmPlayer
var _victim: FriendlyBot
var _failures := 0


func _ready() -> void:
	var level := GreyboxLevel.new()
	add_child(level)
	_player = (load("res://scenes/player.tscn") as PackedScene).instantiate()
	add_child(_player)
	for i in 3:
		await get_tree().physics_frame
	_match = BotMatch.new()
	_match.level = level
	_match.player = _player
	_match.player_start = Vector3(0, 0.76, 4)
	add_child(_match)
	_victim = _match.friends[0]

	_test_vote()
	_test_head_start()
	_test_size()
	_test_ripping()
	_test_throwing()
	_test_being_punched()
	_test_catching_everyone()
	_test_running_out_of_time()
	_test_taking_turns()
	_test_fair_turns()
	_test_back_to_normal()
	print("%d check(s) failed" % _failures if _failures else "All hunt checks passed")
	get_tree().quit(1 if _failures else 0)


func _test_vote() -> void:
	_match.lobby.vote(_player, 1)
	_match.lobby.vote(_player, Lobby.FIRST_MODE + 1)
	_check("map and mode votes are separate", _match.lobby.count_votes(1) == 1)
	_match.skip()
	_match.tick(DT)
	_check("the mode board picks the hunt", _match.mode == BotMatch.Mode.HUNT)
	_check("there are two turns", _match.round_count == 2)
	_match.start_round()
	_check("the player goes first", _match.hunt.hunter == _player and _player.is_brute)
	_check("instead of the computer's brute", not _match.brute.alive)


func _test_head_start() -> void:
	var before := _player.global_position
	for i in roundi(5.0 / DT):
		_match.tick(DT)
		_step(HEAD + Vector3(-0.2, -0.9, 0.3), HEAD + Vector3(0.2, -0.9, 0.3), false, false)
	_check("the brute can't move at first", _player.global_position.distance_to(before) < 0.1)
	for i in roundi(6.0 / DT):
		_match.tick(DT)
	_check("then it is let out", not _player.locked and _player.is_dangerous())


func _test_size() -> void:
	_face_off(8.0)
	_rest(1.0)
	_check("its head is 1.5 m up", absf(_player.global_position.y - 1.5) < 0.05)
	_step(REST_LEFT, HEAD + Vector3(0.2, -0.2, -0.9), false, false)
	var reach := _player.right.body.global_position.distance_to(_player.global_position)
	_check("its arms are long", reach > 1.9)
	_player.teleport(Vector3(6, 13.0, 5))
	_rest(2.5)
	_check("falling doesn't hurt it", _player.health.plates == 3)


func _test_ripping() -> void:
	_grab_victim()
	_check("it grabs someone", _victim.held and _victim.holder == _player)
	var left := HEAD + Vector3(-0.05, -0.38, -0.5)
	var right := HEAD + Vector3(0.05, -0.38, -0.5)
	for i in 12:
		_step(left, right, false, true)
	_step(left, right, true, true)
	_check("holding with both hands isn't enough", _victim.alive)
	for i in 25:
		var pull := i / 24.0 * 0.4
		_step(left + Vector3.LEFT * pull, right + Vector3.RIGHT * pull, true, true)
	_check("pulling them apart is", not _victim.alive)
	_check("and scores a point", _match.scores[_player] == 1)


func _test_throwing() -> void:
	_grab_victim()
	for i in roundi(3.0 / DT):
		_step(REST_LEFT, HEAD + Vector3(0.05, -0.38, -0.5), false, true)
	_check("it can't hold on forever", not _victim.held and _victim.alive)


func _test_being_punched() -> void:
	_face_off(3.0)
	_player.hit(2, Vector3.ZERO, _victim)
	_check("a punch doesn't wound it", _player.health.plates == 3)
	_player.hit(2, Vector3.ZERO, _victim)
	_check("but two to the face stun it", _player.stunned_time > 3.0)


func _test_catching_everyone() -> void:
	_match.start_round()
	for i in roundi(11.0 / DT):
		_match.tick(DT)
	var before: int = _match.scores[_player]
	for friend in _match.friends:
		friend.health.safe_time = 0.0
		friend.rip(_player)
	_match.tick(DT)
	_check("catching everyone ends the round", _match.is_over)
	_check("for 3 kills and 3 more points", _match.scores[_player] == before + 6)


func _test_running_out_of_time() -> void:
	_match.start_round()
	var before: int = _match.scores[_victim]
	for i in roundi(Hunt.HUNT_SECONDS / DT) + 5:
		_match.tick(DT)
	_check("time runs out", _match.is_over)
	_check("and survivors score", _match.scores[_victim] == before + 2)


func _test_taking_turns() -> void:
	for i in roundi(10.0 / DT):
		_match.tick(DT)
	_check("next, the computer is the brute", _match.brute.alive and not _player.is_brute)
	_check("and the player hunts nobody", _match.hunt.hunter == null)
	_rest(1.0)
	_check("and is small again", absf(_player.global_position.y - 0.75) < 0.05)


func _test_fair_turns() -> void:
	var hunt := Hunt.new()
	var people: Array = [_player, _match.friends[0], _match.friends[1], _match.friends[2]]
	var hunters := []
	for i in 2:
		hunt.plan(people)
		for turn in Hunt.ROUNDS:
			hunt.begin(turn + 1)
			hunters.append(hunt.hunter)
	var everyone := people.all(func(person: Node3D) -> bool: return hunters.has(person))
	_check("four players all get a turn within two matches", everyone)


func _test_back_to_normal() -> void:
	_match.round_number = _match.round_count
	_match.is_over = true
	for i in roundi(10.0 / DT):
		_match.tick(DT)
	_check("after the last turn it's the lobby", _match.phase == BotMatch.Phase.LOBBY)
	_check("where nobody is the brute", not _player.is_brute and _match.get_monster() == _match.brute)


## Puts the player and a bot in the open, `gap` metres apart, after the wait.
func _face_off(gap: float) -> void:
	_match.start_round()
	_match.round_time = 20.0
	_match.tick(DT)
	_player.health.safe_time = 0.0
	_player.teleport(Vector3(6, 1.5, 5))
	for friend in _match.friends:
		friend.paused = true
		friend.global_position = Vector3(20, 0.75, 20)
	_victim.global_position = Vector3(6, 0.75, 5.0 - gap)
	_victim.health.safe_time = 0.0


func _grab_victim() -> void:
	_face_off(1.4)
	_player.fists.set_brute(true)
	var at := HEAD + Vector3(0.05, -0.38, -0.5)
	for i in 20:
		_step(REST_LEFT, at, false, false)
	_victim.global_position = _player.right.body.global_position + Vector3(0, 0.2, 0)
	_step(REST_LEFT, at, false, true)


func _rest(seconds: float) -> void:
	for i in roundi(seconds / DT):
		_step(REST_LEFT, REST_RIGHT, false, false)


func _step(left: Vector3, right: Vector3, left_grip: bool, right_grip: bool) -> void:
	_player.step(DT, Transform3D(Basis.IDENTITY, HEAD), left, right, left_grip, right_grip)
	if _victim.held:
		_victim.global_position = _victim.hold_point


func _check(what: String, passed: bool) -> void:
	print("%s  %s" % ["ok  " if passed else "FAIL", what])
	if not passed:
		_failures += 1
