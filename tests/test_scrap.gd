extends Node3D
## Checks picking things up, throwing them, and luring the brute. Run with:
##   godot --headless --path . res://tests/test_scrap.tscn

const DT := 1.0 / 72.0
const HEAD := Vector3(0, 1.6, 0)
const REST := HEAD + Vector3(0.18, -0.3, -0.1)

var _match: BotMatch
var _player: ArmPlayer
var _pile: ScrapPile
var _crashes: Array[float] = []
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
	_pile = _match.scrap
	_pile.crashed.connect(_on_crashed)

	_test_spots()
	_test_pick_and_throw()
	_test_drop_is_quiet()
	_test_cans_are_reusable()
	_test_hitting_someone()
	_test_luring_the_brute()
	print("%d check(s) failed" % _failures if _failures else "All scrap checks passed")
	get_tree().quit(1 if _failures else 0)


func _test_spots() -> void:
	var all_clear := true
	for item in _pile.items:
		if _match.level.nearest_free(item.home, false).distance_to(item.home) > 0.5:
			all_clear = false
	_check("everything starts somewhere reachable", all_clear)


func _test_pick_and_throw() -> void:
	_start()
	_pick_up(_pile.items[0])
	_check("closing a hand picks up a bottle", _pile.items[0].holder == _player)
	_throw()
	_check("a swing throws it forward", _pile.items[0].velocity.z < -5.0)
	_fly(3.0)
	_check("the bottle breaks", _pile.items[0].state == Scrap.State.BROKEN)
	_check("loudly", _crashes.size() == 1 and _crashes[0] > 10.0)
	_fly(16.0)
	_check("and comes back later", _pile.items[0].state == Scrap.State.FREE)


func _test_drop_is_quiet() -> void:
	_start()
	_pick_up(_pile.items[0])
	for i in 20:
		_step(HEAD + Vector3(0.0, -0.62, -0.3), true)
	_step(HEAD + Vector3(0.0, -0.62, -0.3), false)
	_fly(1.0)
	_check("putting it down gently is silent", _crashes.is_empty())
	_check("and doesn't break it", _pile.items[0].state == Scrap.State.FREE)


func _test_cans_are_reusable() -> void:
	_start()
	_pick_up(_pile.items[2])
	_throw()
	_fly(4.0)
	_check("a can makes a noise", _crashes.size() > 0)
	_check("and can be used again", _pile.items[2].state == Scrap.State.FREE)
	_check("from the floor", _pile.items[2].global_position.y < 0.2)


func _test_hitting_someone() -> void:
	_start()
	var victim := _match.friends[0]
	_pick_up(_pile.items[0])
	victim.global_position = _player.global_position + Vector3(0.0, 0.0, -2.5)
	victim.health.safe_time = 0.0
	_throw()
	_fly(1.0)
	_check("hitting someone doesn't hurt them", victim.health.plates == 3)
	_check("but knocks them back", victim.velocity.length() > 1.0)


func _test_luring_the_brute() -> void:
	_start()
	var brute: BruteBot = _match.brute
	brute.global_position = Vector3(-14, 1.5, 0)
	brute.state = BruteBot.State.PROWL
	brute.prey = []
	brute.hear(Vector3(-6, 0, 8), 20.0)
	_check("a crash gets its attention", brute.state == BruteBot.State.INVESTIGATE)
	var closest := INF
	for i in roundi(5.0 / DT):
		brute.tick(DT)
		closest = minf(closest, brute.global_position.distance_to(Vector3(-6, 1.5, 8)))
	_check("it goes to look", closest < 2.0)
	brute.state = BruteBot.State.PROWL
	brute.hear(Vector3(25, 0, 25), 10.0)
	_check("it can't hear one far away", brute.state == BruteBot.State.PROWL)


func _on_crashed(_at: Vector3, loudness: float) -> void:
	_crashes.append(loudness)


func _start() -> void:
	_match.start_round()
	_crashes.clear()
	for friend in _match.friends:
		friend.paused = true


## Stands by an item, reaches down and closes the right hand on it.
func _pick_up(item: Scrap) -> void:
	_player.teleport(item.home + Vector3(0.0, 0.7, 0.35))
	for i in 10:
		_step(HEAD + Vector3(0.05, -0.5, -0.27), false)
	_step(HEAD + Vector3(0.05, -0.5, -0.27), true)


func _throw() -> void:
	var from := HEAD + Vector3(0.1, 0.0, 0.1)
	var to := HEAD + Vector3(0.1, 0.1, -0.6)
	for i in 10:
		_step(from, true)
	for i in 10:
		_step(from.lerp(to, i / 9.0), true)
	_step(to, false)


func _fly(seconds: float) -> void:
	for i in roundi(seconds / DT):
		_step(REST, false)


func _step(right: Vector3, closed: bool) -> void:
	var left := HEAD + Vector3(-0.25, -0.35, -0.1)
	_player.step(DT, Transform3D(Basis.IDENTITY, HEAD), left, right, false, closed)
	_pile.tick(DT, _player.fists.rivals)


func _check(what: String, passed: bool) -> void:
	print("%s  %s" % ["ok  " if passed else "FAIL", what])
	if not passed:
		_failures += 1
