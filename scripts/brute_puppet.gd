class_name BrutePuppet
extends Puppet
## The brute as a guest sees it. The host's headset does its thinking.

var state := BruteBot.State.ASLEEP
var target: Node3D = null

var _wake := 0.0
var _step_time := 0.0
var _growl := AudioStreamPlayer3D.new()
var _thud := AudioStreamPlayer3D.new()
var _eye_glow := OmniLight3D.new()


func _init() -> void:
	size = 2.0
	BruteBot.dress(avatar)


func _ready() -> void:
	super()
	BruteBot.add_effects(self, _growl, _thud, _eye_glow)


func tick(delta: float) -> void:
	super(delta)
	_eye_glow.position = -_shown_basis.z * 0.6
	_step_time -= delta
	var speed := Vector2(velocity.x, velocity.z).length()
	if speed > 1.5 and _step_time <= 0.0:
		_thud.play()
		_step_time = 0.3 if speed > 5.0 else 0.6


func set_mood(new_state: int, wake: float, new_target: Node3D) -> void:
	if new_state != state and new_state in [BruteBot.State.ROAR, BruteBot.State.GRAB]:
		_growl.play()
	state = new_state as BruteBot.State
	_wake = wake
	target = new_target


## Shown only while the computer is the brute.
func set_benched(is_benched: bool) -> void:
	alive = not is_benched
	visible = alive
	if is_benched:
		state = BruteBot.State.ASLEEP
		target = null


func forget(someone: Node3D) -> void:
	if target == someone:
		target = null


func is_dangerous() -> bool:
	return state != BruteBot.State.ASLEEP


func seconds_until_awake() -> float:
	return _wake
