extends Node3D
## Runs the brute and a friendly bot through short scenes. Run with:
##   godot --headless --path . res://tests/test_bots.tscn

const DT := 1.0 / 72.0

var _level: GreyboxLevel
var _brute: BruteBot
var _friend: FriendlyBot
var _failures := 0


func _ready() -> void:
	_level = GreyboxLevel.new()
	add_child(_level)
	_test_map()
	_test_waits_before_hunting()
	_test_hunts_by_sound()
	_test_catches_someone_in_the_open()
	_test_loses_track()
	_test_cannot_reach_into_a_tunnel()
	_test_climbs_after_someone()
	_test_struggling_works()
	print("%d check(s) failed" % _failures if _failures else "All bot checks passed")
	get_tree().quit(1 if _failures else 0)


func _test_map() -> void:
	var tunnel := Vector3(-22, 0, -6)
	_check("friends fit in a tunnel", _level.nearest_free(tunnel, false).distance_to(tunnel) < 0.5)
	_check("the brute doesn't", _level.nearest_free(tunnel, true).distance_to(tunnel) > 1.5)


func _test_waits_before_hunting() -> void:
	_place(Vector3(-10, 1.5, 0), Vector3(-5, 0.75, 0))
	_run(BruteBot.WAKE_SECONDS - 1.0, false)
	_check("the brute sleeps at first", _brute.state == BruteBot.State.ASLEEP)
	_brute.prey.clear()
	_run(1.5, false)
	_check("then it prowls", _brute.state == BruteBot.State.PROWL)


func _test_hunts_by_sound() -> void:
	# Behind the brute, out of reach and silent.
	_place(Vector3(-10, 1.5, 0), Vector3(-10, 0.75, 6))
	_start_prowling()
	_brute.yaw = 0.0
	_run(0.5, false)
	_check("misses someone quiet behind it", _brute.state == BruteBot.State.PROWL)

	_place(Vector3(-10, 1.5, 8), Vector3(-10, 0.75, -6))
	_start_prowling()
	_brute.yaw = PI
	_friend.noise = 18.0
	_run(0.1, false)
	_friend.noise = 0.0
	_check("goes to look at a noise", _brute.state == BruteBot.State.INVESTIGATE)


func _test_catches_someone_in_the_open() -> void:
	_place(Vector3(-10, 1.5, 0), Vector3(-4, 0.75, 0))
	_start_prowling()
	_brute.yaw = -PI / 2.0
	_check("catches someone in front of it", _run(8.0, true) == BruteBot.State.WINDUP)


func _test_loses_track() -> void:
	_place(Vector3(-10, 1.5, 12), Vector3(-10, 0.75, 6))
	_start_prowling()
	_brute.yaw = 0.0
	_run(1.0, false)
	_check("roars when it finds someone", _brute.state == BruteBot.State.ROAR)
	_friend.position = Vector3(22, 0.75, -10)
	_run(5.0, false)
	_check("searches after losing them", _brute.state == BruteBot.State.SEARCH)


func _test_cannot_reach_into_a_tunnel() -> void:
	_place(Vector3(-14, 1.5, -6), Vector3(-22, 0.75, -6))
	_start_prowling()
	_friend.noise = 20.0
	_check("can't reach into a tunnel", _run(15.0, true) != BruteBot.State.WINDUP)


func _test_climbs_after_someone() -> void:
	_place(Vector3(20, 1.5, -12), Vector3(20, 7.75, -20))
	_start_prowling()
	_friend.noise = 20.0
	_check("climbs a tower to reach someone", _run(30.0, true) == BruteBot.State.WINDUP)
	_check("is up high", _brute.global_position.y > 4.0)


func _test_struggling_works() -> void:
	_place(Vector3(0, 1.5, 0), Vector3(1.5, 0.75, 0))
	_start_prowling()
	_brute.target = _friend
	_friend.grab(_brute)
	_friend.struggle = 1.0
	_brute.state = BruteBot.State.GRAB
	_run(0.1, false)
	_check("struggling breaks free", not _friend.held and _friend.alive)
	_check("the brute is stunned", _brute.state == BruteBot.State.STUNNED)


## Puts a fresh brute and a friend who stays put in the level.
func _place(brute_at: Vector3, friend_at: Vector3) -> void:
	_friend = FriendlyBot.new()
	_friend.level = _level
	_friend.position = friend_at
	add_child(_friend)
	_brute = BruteBot.new()
	_brute.level = _level
	_brute.position = brute_at
	_brute.prey.append(_friend)
	add_child(_brute)


## Skips the brute's sleep.
func _start_prowling() -> void:
	_brute.state = BruteBot.State.PROWL


## Runs only the brute. Can stop early, when it starts to attack.
func _run(seconds: float, until_attack: bool) -> BruteBot.State:
	for i in roundi(seconds / DT):
		_brute.tick(DT)
		if until_attack and _brute.state == BruteBot.State.WINDUP:
			break
	return _brute.state


func _check(what: String, passed: bool) -> void:
	print("%s  %s" % ["ok  " if passed else "FAIL", what])
	if not passed:
		_failures += 1
