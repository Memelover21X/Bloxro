# gdlint: disable=max-public-methods
class_name ArmPlayer
extends CharacterBody3D
## Legless player moved entirely by its arms.
##
## This node's origin is the player's head. The hands are solid: when one is
## blocked by the world, the body moves the opposite way. step() takes poses
## in tracking space, so a headset, the desktop controls and the tests all use
## the same movement code.

signal hand_touched(is_left: bool, strength: float)
signal struck(is_left: bool)
signal hurt
## The player was hurt, and lost this much life.
signal wounded(life: int)
## For guests: a bad landing, for the host to judge.
signal fell(life: int)
signal died

const CLIMBABLE_MASK := 4
## The player's own head and body are on this layer, which their camera skips.
## Their arms and hands aren't.
const OWN_BODY_LAYER := 2
## Push speed is averaged over this many ticks, to steady it.
const SAMPLE_COUNT := 6
const BODY_RADIUS := 0.2
const BODY_HEIGHT := 0.9
const HAND_RADIUS := 0.07
const BRUTE_SIZE := 2.0
## Wide enough that the brute can't follow anyone through small gaps.
const BRUTE_RADIUS := 0.82
## How much faster the brute is than everyone else.
const BRUTE_SPEED := 1.2
## Punches that the brute can take in quick succession, as for BruteBot.
const PAIN_LIMIT := 4.0
const PAIN_FADE := 0.4
const STUNNED_SECONDS := 3.5

@export_group("Speed")
## Speed limit when pushing off a surface, in m/s.
@export var max_push_speed := 7.0
## Speed limit when letting go of a climbing grip, in m/s.
@export var max_fling_speed := 8.0
## Boost applied to the push speed when the last hand leaves a surface.
@export var push_multiplier := 1.1
## Slower releases than this just drop the player.
@export var min_push_speed := 0.5
@export var gravity := GreyboxLevel.GRAVITY
@export var terminal_speed := 20.0
## How quickly the body slows while it slides on the ground, in m/s².
@export var ground_drag := 4.0

@export_group("Arms")
## In-game arm length compared with the player's real arms.
@export var arm_scale := 1.3
## Longest allowed arm, from shoulder to hand, in metres.
@export var max_reach := 1.4
## How close a hand must be to a climbable wall to grab it, in metres.
@export var grab_margin := 0.05
## A hand held back further than this lets go and returns to the controller.
@export var unstick_distance := 0.8

@export_group("Grip meter")
@export var grip_seconds := 15.0
@export var grip_refill_seconds := 3.0

@export_group("Noise")
## Hands that land slower than this are silent, in m/s.
@export var quiet_hand_speed := 1.5
## How far the noise carries for each m/s above that, in metres.
@export var noise_per_speed := 4.0
@export var max_noise := 22.0
## How quickly a noise dies away, in metres per second.
@export var noise_fade := 30.0

@export_group("Turning")
@export var smooth_turn := false
@export var snap_degrees := 45.0
@export var smooth_degrees_per_second := 120.0


class Hand:
	extends RefCounted
	var body: CharacterBody3D
	var shape: SphereShape3D
	var material: StandardMaterial3D
	var side := 1.0
	var local := Vector3.ZERO
	var wants_grip := false
	var was_closed := false
	## The number of the item in this hand, or -1.
	var item := -1
	## Velocity compared with the body, smoothed a little.
	var motion := Vector3.ZERO
	var gripping := false
	var touching := false
	var on_floor := false
	## Which way the surface under it faces, or zero in the air.
	var normal := Vector3.ZERO
	## How far each finger is bent, from 0 to 1: the first, the second and the thumb.
	var fingers := Vector3.ZERO
	var target := Vector3.ZERO
	var correction := Vector3.ZERO


## Remaining grip, from 0 to 1.
var grip_left := 1.0
## True after the meter empties, until it is full again.
var exhausted := false
var grounded := false
var left := Hand.new()
var right := Hand.new()
var avatar := MonkeyAvatar.new()
var health := Health.new()
var alive := true
## True when another headset is the host, and decides who gets hurt.
var is_guest := false
## True while the brute is holding the player at `hold_point`.
var held := false
var holder: Node3D = null
var size := 1.0
## Their colours. See PlayerLook.
var look := ""
## The colours that this player picked, or nothing for whatever they are given.
var chosen_look := ""
## True while it is this player's turn to be the brute.
var is_brute := false
## Held in place, while the others hide.
var locked := false
var stunned_time := 0.0
var fists := Fists.new(self)
## The things lying around that can be picked up, if there are any.
var scrap: ScrapPile = null
var hold_point := Vector3.ZERO
## How close the player is to breaking free, from 0 to 1.
var struggle := 0.0
## How far away the player can be heard, in metres.
var noise := 0.0

var _hands: Array[Hand] = []
var _samples: Array[Vector3] = []
var _last_head := Vector3.ZERO
var _head_basis := Basis.IDENTITY
var _has_head := false
var _was_touching := false
var _thrown_time := 0.0
## The hardest hit against a surface during this tick, and its direction.
var _impact := 0.0
var _impact_normal := Vector3.UP
var _was_gripping := false
var _turn_ready := true
var _pain := 0.0
var _usual_avatar: MonkeyAvatar
var _brute_avatar: MonkeyAvatar = null

@onready var origin: XROrigin3D = $XROrigin3D


func _ready() -> void:
	_setup_hand(left, $LeftHand, -1.0)
	_setup_hand(right, $RightHand, 1.0)
	_hands = [left, right]
	avatar.body_layer = OWN_BODY_LAYER
	add_child(avatar)
	avatar.set_hand_materials(left.material, right.material)
	_usual_avatar = avatar


## Moves the player by one physics tick. All poses are in tracking space.
func step(
	delta: float,
	head: Transform3D,
	left_position: Vector3,
	right_position: Vector3,
	left_grip: bool,
	right_grip: bool
) -> void:
	health.tick(delta)
	stunned_time = maxf(stunned_time - delta, 0.0)
	_pain = maxf(_pain - PAIN_FADE * delta, 0.0)
	noise = maxf(noise - noise_fade * delta, 0.0)
	avatar.show_wounds(health.life)
	if held and _has_head:
		_count_shaking(delta, left_position, right_position)
	_track_motion(left, left_position, delta)
	_track_motion(right, right_position, delta)
	left.local = left_position
	right.local = right_position
	left.wants_grip = left_grip
	right.wants_grip = right_grip
	_head_basis = head.basis

	var first_step := not _has_head
	var head_motion := Vector3.ZERO
	if _has_head:
		head_motion = origin.basis * (head.origin - _last_head)
		if head_motion.length() > 0.5:
			head_motion = Vector3.ZERO  # The headset was recentred.
	_last_head = head.origin
	_has_head = true
	if first_step:
		_reset_hands()

	if held or locked:
		_step_carried(delta, head_motion)
		return

	velocity.y = maxf(velocity.y - gravity * delta, -terminal_speed)

	_thrown_time -= delta
	_impact = 0.0

	# 1. Move the hands to where they would end up, and see what blocks them.
	var predicted := global_position + velocity * delta + head_motion
	var push := Vector3.ZERO
	var touching_count := 0
	for hand in _hands:
		_update_hand(hand, predicted, delta)
		if hand.touching:
			push += hand.correction
			touching_count += 1
	if touching_count > 0:
		push /= touching_count

	# 2. Move the body, including whatever the blocked hands push it by.
	var drive := _move_body(velocity * delta + push, head_motion)

	# 3. Hands that are free follow the body to its real position.
	for hand in _hands:
		hand.target = _hand_target(hand, global_position)
		if not hand.touching:
			hand.body.move_and_collide(hand.target - hand.body.global_position)
		if hand.body.global_position.distance_to(hand.target) > unstick_distance * size:
			hand.gripping = false
			_reset_hand(hand)

	_use_fists(delta)
	_update_velocity(drive, delta, touching_count > 0)
	_update_grip_meter(delta)
	_take_impact()
	_place_origin()
	_show_avatar()


## Turns the player around their own head. `stick` is the thumbstick's x axis.
func turn(stick: float, delta: float) -> void:
	# Turning would drag the body around a gripped hand, so it waits.
	if left.gripping or right.gripping:
		return
	var degrees := 0.0
	if smooth_turn:
		if absf(stick) > 0.2:
			degrees = -stick * smooth_degrees_per_second * delta
	elif absf(stick) > 0.7:
		if _turn_ready:
			degrees = -signf(stick) * snap_degrees
			_turn_ready = false
	elif absf(stick) < 0.4:
		_turn_ready = true
	if is_zero_approx(degrees):
		return
	origin.basis = Basis(Vector3.UP, deg_to_rad(degrees)) * origin.basis
	_place_origin()
	_reset_hands()


## Puts the player at `head_position`, standing still with a full grip meter.
func teleport(head_position: Vector3) -> void:
	global_position = head_position
	velocity = Vector3.ZERO
	grip_left = 1.0
	exhausted = false
	grounded = false
	_was_touching = false
	_was_gripping = false
	_samples.clear()
	_place_origin()
	_reset_hands()


## The speed the player is really moving at, including while climbing.
func get_travel_speed() -> float:
	return 0.0 if _samples.is_empty() else _samples[-1].length()


## Where the player's head is and faces, in the world.
func get_head() -> Transform3D:
	return Transform3D(origin.basis * _head_basis, global_position)


## Makes a sound that carries `distance` metres.
func make_noise(distance: float) -> void:
	if alive:
		noise = maxf(noise, minf(distance, max_noise))


## Gets wounded and knocked back. `attacker` gets the credit.
func hit(life: int, push: Vector3, attacker: Node3D) -> void:
	if not alive or health.safe_time > 0.0:
		return
	if is_brute:
		feel_pain(life)
		return
	health.blame(attacker)
	hurt.emit()
	launch(push)
	_wound(life, push)


## Gets knocked back without being hurt.
func shove(push: Vector3, attacker: Node3D) -> void:
	if not alive or is_brute or health.safe_time > 0.0:
		return
	health.blame(attacker)
	hurt.emit()
	launch(push)


## Torn in two by the brute.
func rip(attacker: Node3D) -> void:
	if alive and not is_brute and health.safe_time <= 0.0:
		health.blame(attacker)
		tear_apart()


## Sent flying by someone's grip. It will hurt if this ends against something.
func throw(push: Vector3, attacker: Node3D) -> void:
	health.blame(attacker)
	hurt.emit()
	launch(push)
	_thrown_time = 3.0


func grab(by: Node3D) -> void:
	held = true
	holder = by
	health.blame(by)
	fists.release(Vector3.ZERO)
	_drop_scrap()
	hold_point = global_position
	struggle = 0.0
	hurt.emit()


## The brute can't be wounded, but enough punches stun it.
func feel_pain(amount: int) -> void:
	hurt.emit()
	_pain += amount
	if _pain >= PAIN_LIMIT:
		_pain = 0.0
		stunned_time = STUNNED_SECONDS
		fists.release(Vector3.ZERO)


func is_dangerous() -> bool:
	return is_brute and not locked


func set_look(new_look: String) -> void:
	look = new_look
	_usual_avatar.set_look(look)


## Turns into the brute, or back again.
func set_brute(on: bool) -> void:
	if on == is_brute:
		return
	is_brute = on
	size = BRUTE_SIZE if on else 1.0
	stunned_time = 0.0
	_pain = 0.0
	fists.set_brute(on)
	_drop_scrap()
	if on:
		# Make room for the bigger body.
		global_position.y += 0.75
	_resize_body()
	if on and _brute_avatar == null:
		_brute_avatar = MonkeyAvatar.new()
		_brute_avatar.size = BRUTE_SIZE
		_brute_avatar.body_layer = OWN_BODY_LAYER
		BruteBot.dress(_brute_avatar)
		add_child(_brute_avatar)
		_brute_avatar.set_hand_materials(left.material, right.material)
	avatar.visible = false
	avatar = _brute_avatar if on else _usual_avatar
	avatar.visible = alive


## Holds the player in place, or lets them move again.
func set_locked(on: bool) -> void:
	if on == locked:
		return
	locked = on
	hold_point = global_position


func let_go() -> void:
	launch(Vector3.ZERO)


## Sends the player flying. Touching anything with a hand catches the fall.
func launch(push: Vector3) -> void:
	held = false
	_samples.clear()
	_was_touching = false
	_was_gripping = false
	_reset_hands()
	velocity = push


## After this the player is a ghost: free to move and watch, but not to touch.
func tear_apart() -> void:
	fists.release(Vector3.ZERO)
	_drop_scrap()
	alive = false
	held = false
	velocity = Vector3.ZERO
	avatar.visible = false
	Debris.burst(get_parent(), global_position, avatar.fur)
	died.emit()


## Joins as a spectator, without dying first.
func become_ghost(head_position: Vector3) -> void:
	alive = false
	held = false
	avatar.visible = false
	teleport(head_position)


func revive(head_position: Vector3) -> void:
	alive = true
	held = false
	_thrown_time = 0.0
	avatar.visible = true
	health.restore(5.0)
	teleport(head_position)


func is_gripping() -> bool:
	return left.gripping or right.gripping


## While held, only the player's real head movement and the brute's
## grip move the view, so it stays comfortable.
func _step_carried(delta: float, head_motion: Vector3) -> void:
	global_position += head_motion
	if global_position.distance_to(hold_point) > 0.3:
		global_position = global_position.move_toward(hold_point, 5.0 * delta)
	velocity = Vector3.ZERO
	_samples.clear()
	for hand in _hands:
		hand.gripping = false
		hand.touching = false
		hand.normal = Vector3.ZERO
		hand.body.global_position = _hand_target(hand, global_position)
	_use_fists(delta)
	_place_origin()
	_show_avatar()


## Shaking either hand faster than 1.5 m/s for a second in total breaks free.
func _count_shaking(delta: float, left_position: Vector3, right_position: Vector3) -> void:
	var fastest := maxf(
		left_position.distance_to(left.local), right_position.distance_to(right.local)
	)
	if fastest / delta > 1.5:
		struggle += delta


## Sudden death takes a little life.
func lose_life() -> void:
	_wound(1, Vector3.UP)


## Opens wounds and sprays blood along `direction`.
func _wound(life: int, direction: Vector3) -> void:
	if is_guest:
		fell.emit(life)
		return
	health.lose(life)
	show_wound(life, direction)
	if health.life <= 0:
		tear_apart()


## Shows blood without changing anything.
func show_wound(life: int, direction: Vector3) -> void:
	wounded.emit(life)
	Debris.spray(get_parent(), global_position + Vector3.DOWN * 0.4, direction, 10 + 6 * life)


## Remembers how fast the player was moving into a surface.
func _note_impact(normal: Vector3) -> void:
	var speed := -velocity.dot(normal)
	if _thrown_time > 0.0 and speed > 1.0:
		speed = velocity.length()  # Skidding along the ground hurts too.
	if speed > _impact:
		_impact = speed
		_impact_normal = normal


## Landing hard hurts, on hands or body. Catching a wall with grip is safe.
func _take_impact() -> void:
	var damage := Health.get_impact_damage(_impact, _thrown_time > 0.0)
	if damage == 0 or is_brute or not alive or health.safe_time > 0.0:
		return
	_thrown_time = 0.0
	hurt.emit()
	_wound(damage, _impact_normal)


func _show_avatar() -> void:
	avatar.left_normal = left.normal
	avatar.right_normal = right.normal
	avatar.left_fingers = left.fingers
	avatar.right_fingers = right.fingers
	avatar.pose(get_head(), left.body.global_position, right.body.global_position)


func _track_motion(hand: Hand, new_local: Vector3, delta: float) -> void:
	if not _has_head:
		return
	var moved := origin.basis * (new_local - hand.local) * arm_scale * size / delta
	hand.motion = hand.motion.lerp(moved, 0.5)


## Punches, shoves and grabs. A hand holding a wall is busy.
func _use_fists(delta: float) -> void:
	if not alive or locked or stunned_time > 0.0:
		return
	fists.tick(delta)
	for i in _hands.size():
		var hand := _hands[i]
		if hand.gripping or _use_scrap(hand, i):
			continue
		if fists.use_hand(i, hand.body.global_position, hand.motion, hand.wants_grip):
			struck.emit(i == 0)


## Picks up and throws things. Returns true if that keeps the hand busy.
func _use_scrap(hand: Hand, index: int) -> bool:
	var just_closed := hand.wants_grip and not hand.was_closed
	hand.was_closed = hand.wants_grip
	if scrap == null or is_brute:
		return false
	hand.item = scrap.find_held(self, index)
	if hand.item >= 0:
		if not hand.wants_grip:
			scrap.toss(hand.item, self, hand.motion * ScrapPile.THROW_BOOST + velocity)
			hand.item = -1
		return true
	if just_closed:
		var near := scrap.find_near(hand.body.global_position)
		if near >= 0 and scrap.pick(near, self, index):
			hand.item = near
			struck.emit(index == 0)
			return true
	return false


## Drops everything, when dying or being grabbed.
func _drop_scrap() -> void:
	for hand in _hands:
		hand.item = -1
	if scrap != null:
		scrap.drop_all(self)


func _resize_body() -> void:
	var collider := $Shape as CollisionShape3D
	var capsule := collider.shape as CapsuleShape3D
	# A capsule can't be wider than it is tall, even for a moment.
	capsule.radius = 0.1
	capsule.height = BODY_HEIGHT * size
	capsule.radius = BRUTE_RADIUS if is_brute else BODY_RADIUS
	collider.position.y = -0.3 * size
	for hand in _hands:
		hand.shape.radius = HAND_RADIUS * size


func _setup_hand(hand: Hand, body: CharacterBody3D, side: float) -> void:
	hand.body = body
	hand.side = side
	hand.shape = (body.get_node("Shape") as CollisionShape3D).shape as SphereShape3D
	hand.material = StandardMaterial3D.new()
	hand.material.emission_enabled = true
	body.global_position = global_position


func _update_hand(hand: Hand, head_position: Vector3, delta: float) -> void:
	var was_touching := hand.touching
	var last_target := hand.target
	hand.target = _hand_target(hand, head_position)
	var landing_speed := hand.target.distance_to(last_target) / delta
	hand.touching = false
	hand.on_floor = false
	if not hand.gripping:
		hand.normal = Vector3.ZERO
	hand.correction = Vector3.ZERO

	if hand.gripping and (not hand.wants_grip or exhausted):
		hand.gripping = false

	if not hand.gripping:
		var hit := hand.body.move_and_collide(hand.target - hand.body.global_position)
		if hit:
			hand.touching = true
			hand.normal = hit.get_normal()
			_note_impact(hit.get_normal())
			hand.on_floor = hit.get_normal().y > 0.7
			# Surfaces can let a pressed hand slide. See level.gd.
			var slip: float = hit.get_collider().get_meta("slip", 0.03)
			hand.body.move_and_collide(hit.get_remainder().slide(hit.get_normal()) * slip)
		if hand.wants_grip and not exhausted and fists.holding == null and hand.item < 0 \
				and _can_grab(hand):
			hand.gripping = true

	if hand.gripping:
		hand.touching = true
	if hand.touching:
		hand.correction = hand.body.global_position - hand.target
		if not was_touching:
			var strength := clampf(hand.correction.length() / 0.05, 0.2, 1.0)
			hand_touched.emit(hand == left, strength)
			make_noise((landing_speed - quiet_hand_speed) * noise_per_speed)


func _can_grab(hand: Hand) -> bool:
	var reach := SphereShape3D.new()
	reach.radius = hand.shape.radius + grab_margin
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = reach
	query.transform = Transform3D(Basis.IDENTITY, hand.body.global_position)
	query.collision_mask = CLIMBABLE_MASK
	var found := get_world_3d().direct_space_state.get_rest_info(query)
	if found.is_empty():
		return false
	hand.normal = found["normal"]
	return true


## Where the hand should be in the world: the controller's position, stretched
## away from the shoulder and limited to the longest allowed arm.
func _hand_target(hand: Hand, head_position: Vector3) -> Vector3:
	var target := head_position + origin.basis * (hand.local - _last_head)
	var sideways := origin.basis * _head_basis.x
	sideways.y = 0.0
	var shoulder := head_position + Vector3.DOWN * MonkeyAvatar.SHOULDER_DROP
	shoulder += sideways.normalized() * MonkeyAvatar.SHOULDER_WIDTH * hand.side
	var reach := ((target - shoulder) * arm_scale).limit_length(max_reach)
	# The brute's arms and shoulders are bigger by its size.
	return head_position + (shoulder + reach - head_position) * size


## Slides the body through the world. Returns the part of `drive` that wasn't
## blocked. Head movement is left out so that ducking can't launch the player.
func _move_body(drive: Vector3, head_motion: Vector3) -> Vector3:
	var motion := drive + head_motion
	grounded = false
	for i in 4:
		var hit := move_and_collide(motion)
		if hit == null:
			break
		var normal := hit.get_normal()
		_note_impact(normal)
		if normal.y > 0.7:
			grounded = true
		if drive.dot(normal) < 0.0:
			drive = drive.slide(normal)
		motion = hit.get_remainder().slide(normal)
	return drive


func _update_velocity(drive: Vector3, delta: float, touching: bool) -> void:
	_samples.append(drive / delta)
	if _samples.size() > SAMPLE_COUNT:
		_samples.pop_front()

	if touching:
		# The hands are in charge, so nothing coasts until they let go.
		velocity = Vector3.ZERO
	elif _was_touching:
		velocity = _release_velocity()
	else:
		velocity = drive / delta
		if grounded:
			var slide := Vector3(velocity.x, 0.0, velocity.z)
			slide = slide.move_toward(Vector3.ZERO, ground_drag * delta)
			velocity = Vector3(slide.x, velocity.y, slide.z)
	_was_touching = touching
	_was_gripping = is_gripping()


func _release_velocity() -> Vector3:
	var average := Vector3.ZERO
	for sample in _samples:
		average += sample
	# Ticks that are missing count as standing still, so a brief tap can't launch.
	average /= SAMPLE_COUNT
	if average.length() < min_push_speed:
		return Vector3.ZERO
	var limit := max_fling_speed if _was_gripping else max_push_speed
	var boost := BRUTE_SPEED if is_brute else 1.0
	return (average * push_multiplier * boost).limit_length(limit * boost)


func _update_grip_meter(delta: float) -> void:
	var resting := grounded or left.on_floor or right.on_floor
	if resting:
		grip_left = minf(grip_left + delta / grip_refill_seconds, 1.0)
	elif is_gripping():
		grip_left = maxf(grip_left - delta / grip_seconds, 0.0)
	if grip_left <= 0.0:
		exhausted = true
	elif grip_left >= 1.0:
		exhausted = false

	var glow := Color.RED.lerp(Color.GREEN, grip_left)
	for hand in _hands:
		hand.material.albedo_color = glow.darkened(0.5)
		hand.material.emission = glow
		hand.material.emission_energy_multiplier = 1.5 if hand.gripping else 0.4


## Keeps the tracked camera exactly on this body.
func _place_origin() -> void:
	origin.position = -(origin.basis * _last_head)


func _reset_hands() -> void:
	for hand in _hands:
		_reset_hand(hand)


## Brings a hand back to its controller, starting at the head so that it can't
## end up on the far side of a wall.
func _reset_hand(hand: Hand) -> void:
	hand.gripping = false
	hand.touching = false
	hand.target = _hand_target(hand, global_position)
	hand.body.global_position = global_position
	hand.body.move_and_collide(hand.target - global_position)
