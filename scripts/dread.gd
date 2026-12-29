class_name Dread
extends Node
## Builds tension: a low drone, distant bangs, and a heartbeat that speeds up as
## the brute gets close.

signal heartbeat(strength: float)

const HEAR_HEART_WITHIN := 16.0

var _drone := AudioStreamPlayer.new()
var _heart := AudioStreamPlayer.new()
var _bang := AudioStreamPlayer3D.new()
var _step := AudioStreamPlayer3D.new()
var _beat_time := 0.0
var _bang_time := 12.0


func _ready() -> void:
	_drone.stream = Sounds.drone()
	_drone.volume_db = -20.0
	add_child(_drone)
	_drone.play()
	_heart.stream = Sounds.heartbeat()
	add_child(_heart)
	_bang.stream = Sounds.thud()
	_bang.pitch_scale = 0.6
	_bang.unit_size = 6.0
	add_child(_bang)
	_step.stream = Sounds.thud()
	add_child(_step)


## A heavy footstep, for a player who is the brute.
func stomp(at: Vector3) -> void:
	_step.global_position = at
	_step.play()


## `brute_distance` is INF when there is nothing to fear.
func tick(delta: float, listener: Vector3, brute_distance: float) -> void:
	_bang_time -= delta
	if _bang_time <= 0.0:
		_bang_time = randf_range(10.0, 30.0)
		var away := Vector3.FORWARD.rotated(Vector3.UP, randf_range(0.0, TAU))
		_bang.global_position = listener + away * 15.0
		_bang.play()

	_beat_time -= delta
	if brute_distance < HEAR_HEART_WITHIN and _beat_time <= 0.0:
		var fear := 1.0 - brute_distance / HEAR_HEART_WITHIN
		_beat_time = lerpf(1.2, 0.42, fear)
		_heart.volume_db = lerpf(-22.0, -4.0, fear)
		_heart.play()
		heartbeat.emit(fear)
