extends Node3D
## Drives the player with scripted hands and checks the result. Run with:
##   godot --headless --path . res://tests/test_movement.tscn

const DT := 1.0 / 72.0
const HEAD := Vector3(0, 1.6, 0)
const REST_LEFT := HEAD + Vector3(-0.25, -0.4, -0.2)
const REST_RIGHT := HEAD + Vector3(0.25, -0.4, -0.2)

var _player: ArmPlayer
var _failures := 0


func _ready() -> void:
	var level := GreyboxLevel.new()
	add_child(level)
	_player = (load("res://scenes/player.tscn") as PackedScene).instantiate()
	add_child(_player)
	for i in 3:
		await get_tree().physics_frame

	_test_rest()
	_test_run_stroke()
	_test_jump()
	_test_climb_and_fling()
	_test_slick_wall()
	_test_grip_meter()
	print("%d check(s) failed" % _failures if _failures else "All movement checks passed")
	get_tree().quit(1 if _failures else 0)


func _test_rest() -> void:
	_place(Vector3(0, 1.5, 4))
	_hold(REST_LEFT, REST_RIGHT, 1.5)
	_check("rests with the head 0.75 m up", absf(_player.global_position.y - 0.75) < 0.03)
	_check("counts as grounded", _player.grounded)


func _test_run_stroke() -> void:
	_place(Vector3(0, 0.76, 4))
	var from := HEAD + Vector3(0, -0.58, -0.4)
	var to := HEAD + Vector3(0, -0.58, 0.4)
	var raised := from + Vector3.UP * 0.2
	_hold(raised + Vector3.LEFT * 0.25, raised + Vector3.RIGHT * 0.25, 0.1)
	_swing(from, to, 0.16, false)
	_check("a backward stroke moves the player forward", _player.velocity.z < -3.0)
	_check("push speed is limited", _player.velocity.length() <= _player.max_push_speed + 0.01)


func _test_jump() -> void:
	_place(Vector3(0, 0.76, 4))
	_swing(HEAD + Vector3(0, -0.6, 0), HEAD + Vector3(0, -1.1, 0), 0.12, false)
	_check("pushing down with both hands jumps", _player.velocity.y > 2.0)


func _test_climb_and_fling() -> void:
	_place(Vector3(0, 2.0, -9.1))
	var high := HEAD + Vector3(0, 0.3, -0.5)
	var low := HEAD + Vector3(0, -0.4, -0.5)
	_hold(high, high, 0.1, true)
	_check("grabs a climbable wall", _player.is_gripping())
	var before := _player.global_position.y
	_swing(high, low, 0.12, true)
	_check("pulling down lifts the player", _player.global_position.y > before + 0.4)
	_hold(low, low, DT, false)
	_check("letting go flings upward", _player.velocity.y > 3.0)
	_check("fling speed is limited", _player.velocity.length() <= _player.max_fling_speed + 0.01)


func _test_slick_wall() -> void:
	_place(Vector3(12, 1.5, 8.9))
	var ahead := HEAD + Vector3(0, 0, -0.6)
	_hold(ahead, ahead, 0.1, true)
	_check("can't grab a slick wall", not _player.is_gripping())


func _test_grip_meter() -> void:
	_place(Vector3(0, 4.0, -9.1))
	var ahead := HEAD + Vector3(0, 0, -0.5)
	_hold(ahead, ahead, 14.0, true)
	_check("still holding after 14 s", _player.is_gripping())
	_hold(ahead, ahead, 1.5, true)
	_check("slips off after 15 s", not _player.is_gripping() and _player.exhausted)
	_hold(REST_LEFT, REST_RIGHT, 5.0)
	_check("refills on the ground", _player.grip_left >= 1.0 and not _player.exhausted)


func _place(head_position: Vector3) -> void:
	_player.teleport(head_position)


## Sweeps both hands from one point to another. The points are for the middle;
## each hand sits 0.25 m to its side. Ends with one tick of lifted hands when
## not gripping, so that the push is released.
func _swing(from: Vector3, to: Vector3, seconds: float, grip: bool) -> void:
	var ticks := roundi(seconds / DT)
	for i in ticks + 1:
		var middle := from.lerp(to, float(i) / ticks)
		_step(middle + Vector3.LEFT * 0.25, middle + Vector3.RIGHT * 0.25, grip)
	if not grip:
		_step(REST_LEFT, REST_RIGHT, false)


func _hold(left: Vector3, right: Vector3, seconds: float, grip := false) -> void:
	for i in maxi(roundi(seconds / DT), 1):
		_step(left, right, grip)


func _step(left: Vector3, right: Vector3, grip: bool) -> void:
	_player.step(DT, Transform3D(Basis.IDENTITY, HEAD), left, right, grip, grip)


func _check(what: String, passed: bool) -> void:
	print("%s  %s" % ["ok  " if passed else "FAIL", what])
	if not passed:
		_failures += 1
