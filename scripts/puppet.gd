class_name Puppet
extends Node3D
## Someone whose body is moved by another headset. It can be used just like the
## player or a bot, and passes on whatever happens to it.
##
## The host decides who gets hurt. So on the host, a puppet keeps the real
## health and tells its owner what happened. On a guest, it asks the host.

signal died
## Something to send: to the owner from the host, or to the host from a guest.
signal passed_on(kind: String, push: Vector3, amount: int, by: Node3D)

## How quickly the body catches up with the latest news.
const SMOOTHING := 16.0
const SNAP_DISTANCE := 4.0
const LONGEST_ARM := 2.1
## How long a guest trusts its own grab before hearing back from the host.
const TRUST_SECONDS := 0.6

var is_on_host := false
var size := 1.0
var is_brute := false
## Their colours. See PlayerLook.
var look := ""
var health := Health.new()
var avatar := MonkeyAvatar.new()
var alive := true
var held := false
var holder: Node3D = null
var hold_point := Vector3.ZERO
var struggle := 0.0
var noise := 0.0
var velocity := Vector3.ZERO

var _has_pose := false
var _head := Transform3D.IDENTITY
var _left := Vector3(-0.3, -0.6, 0.0)
var _right := Vector3(0.3, -0.6, 0.0)
var _shown_left := Vector3(-0.3, -0.6, 0.0)
var _shown_right := Vector3(0.3, -0.6, 0.0)
var _shown_basis := Basis.IDENTITY
var _trust_time := 0.0
var _footstep_time := 0.0
var _footstep: AudioStreamPlayer3D = null


func _ready() -> void:
	avatar.size = size
	add_child(avatar)
	avatar.visible = false


func _physics_process(delta: float) -> void:
	tick(delta)


func tick(delta: float) -> void:
	health.tick(delta)
	_trust_time -= delta
	avatar.show_wounds(health.life)
	avatar.visible = alive and _has_pose
	if not _has_pose:
		return
	var catch_up := 1.0 - exp(-SMOOTHING * delta)
	var before := global_position
	if before.distance_to(_head.origin) > SNAP_DISTANCE:
		global_position = _head.origin
	else:
		global_position = before.lerp(_head.origin, catch_up)
		velocity = (global_position - before) / delta
	_stomp(delta)
	_shown_basis = _shown_basis.slerp(_head.basis, catch_up)
	_shown_left = _shown_left.lerp(_left, catch_up)
	_shown_right = _shown_right.lerp(_right, catch_up)
	avatar.pose(
		Transform3D(_shown_basis, global_position),
		global_position + _shown_left,
		global_position + _shown_right
	)


## Turns them into the brute, or back again.
func set_brute(on: bool) -> void:
	if on == is_brute:
		return
	is_brute = on
	size = ArmPlayer.BRUTE_SIZE if on else 1.0
	avatar.queue_free()
	avatar = MonkeyAvatar.new()
	avatar.size = size
	if on:
		BruteBot.dress(avatar)
	elif look != "":
		avatar.set_look(look)
	add_child(avatar)
	avatar.visible = false
	if on and _footstep == null:
		_footstep = AudioStreamPlayer3D.new()
		_footstep.stream = Sounds.thud()
		_footstep.unit_size = 8.0
		add_child(_footstep)
	if is_on_host:
		passed_on.emit("brute", Vector3.ZERO, 1 if on else 0, null)


func is_dangerous() -> bool:
	return is_brute and alive


func _stomp(delta: float) -> void:
	_footstep_time -= delta
	var speed := Vector2(velocity.x, velocity.z).length()
	if is_brute and alive and speed > 1.5 and _footstep_time <= 0.0:
		_footstep.play()
		_footstep_time = 0.35


## Takes colours from the network. Returns true if they are new.
func set_look(new_look: Variant) -> bool:
	if not PlayerLook.is_valid(new_look) or new_look == look:
		return false
	look = new_look
	if not is_brute:
		avatar.set_look(look)
	return true


## Takes a pose from the network.
func set_pose(data: Variant) -> void:
	if not NetPack.is_pose(data):
		return
	_head = NetPack.read_head(data)
	_left = NetPack.read_hand(data, 7, LONGEST_ARM * size)
	_right = NetPack.read_hand(data, 10, LONGEST_ARM * size)
	avatar.left_normal = NetPack.read_normal(data, 13)
	avatar.right_normal = NetPack.read_normal(data, 16)
	avatar.left_fingers = NetPack.read_fingers(data, 19)
	avatar.right_fingers = NetPack.read_fingers(data, 22)
	if not _has_pose:
		_has_pose = true
		global_position = _head.origin


## On a guest: takes the host's word on how this character is doing.
func set_condition(life: int, is_alive: bool, is_safe: bool, held_by: Node3D) -> void:
	if alive and not is_alive:
		Debris.burst(get_parent(), global_position, avatar.fur)
	elif is_alive and life < health.life:
		Debris.spray(get_parent(), global_position + Vector3.DOWN * 0.3, Vector3.UP, 16)
	alive = is_alive
	health.life = life
	health.can_heal = false
	health.safe_time = 0.5 if is_safe else 0.0
	if _trust_time <= 0.0 or held_by != null:
		held = held_by != null
		holder = held_by


func hit(life: int, push: Vector3, attacker: Node3D) -> void:
	if not _can_be_touched():
		return
	passed_on.emit("hit", push, life, attacker)
	if is_on_host and not is_brute:
		health.blame(attacker)
		held = false
		_lose(life, push)


func shove(push: Vector3, attacker: Node3D) -> void:
	if is_brute or not _can_be_touched():
		return
	passed_on.emit("shove", push, 0, attacker)
	if is_on_host:
		health.blame(attacker)
		held = false


## Torn in two by the brute.
func rip(attacker: Node3D) -> void:
	if is_on_host:
		if _can_be_touched():
			health.blame(attacker)
			tear_apart()
	else:
		held = false
		passed_on.emit("rip", Vector3.ZERO, 0, attacker)


func throw(push: Vector3, attacker: Node3D) -> void:
	held = false
	health.blame(attacker)
	passed_on.emit("throw", push, 0, attacker)


func grab(by: Node3D) -> void:
	held = true
	holder = by
	hold_point = global_position
	struggle = 0.0
	_trust_time = TRUST_SECONDS
	health.blame(by)
	passed_on.emit("grab", Vector3.ZERO, 0, by)


func let_go() -> void:
	launch(Vector3.ZERO)


func launch(push: Vector3) -> void:
	held = false
	_trust_time = 0.0
	passed_on.emit("launch", push, 0, null)


func lose_life() -> void:
	take_fall(1)


## The owner landed badly.
func take_fall(life: int) -> void:
	if not alive or is_brute:
		return
	passed_on.emit("wound", Vector3.UP, life, null)
	_lose(life, Vector3.UP)


func tear_apart() -> void:
	if not alive:
		return
	alive = false
	held = false
	Debris.burst(get_parent(), global_position, avatar.fur)
	passed_on.emit("die", Vector3.ZERO, 0, null)
	died.emit()


func revive(at: Vector3) -> void:
	alive = true
	held = false
	health.restore(5.0)
	_has_pose = false
	global_position = at
	passed_on.emit("revive", at, 0, null)


## For someone who joins halfway through a round.
func become_ghost(at: Vector3) -> void:
	alive = false
	held = false
	global_position = at
	passed_on.emit("ghost", at, 0, null)


func _can_be_touched() -> bool:
	return alive and health.safe_time <= 0.0


func _lose(life: int, direction: Vector3) -> void:
	health.lose(life)
	if health.life <= 0:
		tear_apart()
	else:
		Debris.spray(get_parent(), global_position + Vector3.DOWN * 0.3, direction, 10 + 6 * life)
