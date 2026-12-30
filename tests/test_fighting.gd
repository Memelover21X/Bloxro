extends Node3D
## Checks punching, shoving, grabbing and rounds. Run with:
##   godot --headless --path . res://tests/test_fighting.tscn

const DT := 1.0 / 72.0
const HEAD := Vector3(0, 1.6, 0)
const REST_LEFT := HEAD + Vector3(-0.25, -0.35, -0.1)
const REST_RIGHT := HEAD + Vector3(0.18, -0.3, -0.1)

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

	_test_lobby()
	_test_punch()
	_test_head_punch()
	_test_shove()
	_test_grab()
	_test_stunning_the_brute()
	_test_credit()
	_test_falling()
	_test_being_thrown()
	_test_winning()
	_test_showdown_ends()
	_test_match_returns_to_lobby()
	print("%d check(s) failed" % _failures if _failures else "All fighting checks passed")
	get_tree().quit(1 if _failures else 0)


func _test_lobby() -> void:
	_check("everyone starts in the lobby", _match.phase == BotMatch.Phase.LOBBY)
	_player.teleport(Vector3(-1.0, 0.75, 55.1))
	_swing(0.1, false)
	_match.tick(DT)
	_check("poking a board votes for it", _match.lobby.count_votes(1) == 1)
	for i in roundi(40.0 / DT):
		for friend in _match.friends:
			friend.tick(DT)
		_match.tick(DT)
		if _match.phase == BotMatch.Phase.TRAVEL:
			break
	_check("all the bots vote too", _match.lobby.has_everyone_voted())
	_check("the vote ends", _match.phase == BotMatch.Phase.TRAVEL)
	for i in roundi(5.0 / DT):
		_match.tick(DT)
	_check("then the round starts", _match.phase == BotMatch.Phase.PLAYING)
	_check("away from the lobby", _victim.global_position.z < 30.0)
	_check("out in the main map", _player.global_position.distance_to(_match.player_start) < 1.0)


func _test_punch() -> void:
	_face_off(_victim, 1.0)
	_swing(-0.3, true)
	_check("a punch breaks one plate", _victim.health.plates == 2)
	_check("and knocks them back", _victim.velocity.z < -2.0)
	_swing(-0.3, true)
	_check("a second hit too soon does nothing", _victim.health.plates == 2)


func _test_head_punch() -> void:
	_face_off(_victim, 1.0)
	_swing(0.0, true)
	_check("a head punch breaks two", _victim.health.plates == 1)


func _test_shove() -> void:
	_face_off(_victim, 1.0)
	_swing(-0.3, false)
	_check("a shove doesn't hurt", _victim.health.plates == 3)
	_check("but pushes harder", _victim.velocity.z < -5.0)


func _test_grab() -> void:
	_face_off(_victim, 0.8)
	_grab_victim()
	_check("closing a hand grabs them", _victim.held and _victim.holder == _player)
	_hold_still(1.2, true)
	_check("still held after 1.2 s", _victim.held)
	_hold_still(0.5, true)
	_check("slips away after 1.5 s", not _victim.held)
	_hold_still(0.1, false)
	_victim.global_position = _player.global_position + Vector3(0, 0, -0.8)
	_grab_victim()
	_check("can't grab again straight away", not _victim.held)


func _test_stunning_the_brute() -> void:
	_face_off(_match.brute, 1.2)
	_match.brute.state = BruteBot.State.PROWL
	for i in 2:
		_match.brute.health.stagger = 0.0
		_swing(0.3, true)
	_check("two punches to its face stun it", _match.brute.state == BruteBot.State.STUNNED)
	_check("it can't be killed", _match.brute.alive)


func _test_credit() -> void:
	_face_off(_victim, 1.0)
	var before: int = _match.scores[_player]
	_swing(-0.3, false)
	_victim.hit(3, Vector3.ZERO, _match.brute)
	_check("shoving someone to the brute earns the kill", _match.scores[_player] == before + 1)


func _test_falling() -> void:
	_check("a 4 m drop is safe", _drop_player(4.0) == 3)
	_check("an 8 m drop breaks a plate", _drop_player(8.0) == 2)
	_check("a 13 m drop breaks two", _drop_player(13.0) == 1)

	_face_off(_victim, 1.0)
	_victim.global_position = Vector3(20, 7.75, -20)
	_victim.mode = MonkeyBot.Mode.TOP
	for i in roundi(12.0 / DT):
		_victim.move_to(Vector3(12, 0.75, -20), 3.0, DT)
	_check("bots climb down from towers", _victim.global_position.y < 0.8)
	_check("so they don't get hurt", _victim.health.plates == 3)


func _drop_player(height: float) -> int:
	_face_off(_victim, 5.0)
	_player.teleport(Vector3(6, 0.75 + height, 5))
	_hold_still(2.8, false)
	return _player.health.plates


func _test_being_thrown() -> void:
	_face_off(_victim, 3.0)
	_player.throw(Vector3(0, -9, 0), _match.brute)
	_hold_still(0.5, false)
	_check("being slammed into the floor hurts", _player.health.plates == 2)
	_victim.throw(Vector3(0, 5, -10), _match.brute)
	for i in roundi(2.0 / DT):
		_victim.move_to(_victim.global_position, 1.0, DT)
	_check("so does being thrown", _victim.health.plates == 2)


func _test_winning() -> void:
	_match.start_round()
	var before: int = _match.scores[_player]
	for friend in _match.friends:
		friend.health.safe_time = 0.0
		friend.hit(3, Vector3.ZERO, _player)
	_match.tick(DT)
	_check("the last one alive wins", _match.is_over and _player.alive)
	_check("scores 3 kills and a win", _match.scores[_player] == before + 6)
	for i in roundi(10.0 / DT):
		_match.tick(DT)
	_check("the next round starts", _match.round_number == 2 and _victim.alive)


func _test_match_returns_to_lobby() -> void:
	_match.round_number = BotMatch.ROUNDS
	_match.is_over = true
	for i in roundi(10.0 / DT):
		_match.tick(DT)
	_check("a finished match goes back to the lobby", _match.phase == BotMatch.Phase.LOBBY)


func _test_showdown_ends() -> void:
	_match.start_round()
	for i in roundi((BotMatch.ROUND_SECONDS + 5.0) / DT):
		_match.tick(DT)
		if _match.is_over:
			break
	_check("a round always ends", _match.is_over)
	_check("after about a minute", absf(_match.round_time - BotMatch.ROUND_SECONDS) < 3.0)
	_check("with a winner", _match._winner != null)


## Stands the player in the open, facing someone `gap` metres away.
func _face_off(rival: Node3D, gap: float) -> void:
	_match.start_round()
	_player.health.safe_time = 0.0
	_player.teleport(Vector3(6, 0.75, 5))
	_hold_still(0.1, false)
	rival.global_position = Vector3(6, 0.75 * rival.size, 5.0 - gap)
	rival.health.safe_time = 0.0
	rival.velocity = Vector3.ZERO


## Swings the right hand forward, `height` above or below the head.
func _swing(height: float, closed: bool) -> void:
	var from := HEAD + Vector3(0.05, height, -0.1)
	var to := HEAD + Vector3(0.0, height, -0.85)
	for i in 6:
		_step(from, closed)
	for i in 13:
		_step(from.lerp(to, i / 12.0), closed)


func _grab_victim() -> void:
	var at := HEAD + Vector3(0.0, -0.25, -0.55)
	for i in 20:
		_step(at, false)
	_step(at, true)


func _hold_still(seconds: float, closed: bool) -> void:
	var at := HEAD + Vector3(0.0, -0.25, -0.55) if closed else REST_RIGHT
	for i in roundi(seconds / DT):
		_step(at, closed)


func _step(right: Vector3, closed: bool) -> void:
	_player.step(DT, Transform3D(Basis.IDENTITY, HEAD), REST_LEFT, right, false, closed)


func _check(what: String, passed: bool) -> void:
	print("%s  %s" % ["ok  " if passed else "FAIL", what])
	if not passed:
		_failures += 1
