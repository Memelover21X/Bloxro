class_name ScrapPile
extends Node3D
## All the things that can be thrown. The host decides where they are, and
## guests ask it to pick them up and throw them.

## Something landed with a noise that carries `loudness` metres.
signal crashed(at: Vector3, loudness: float)
## For guests: asks the host to pick up ("pick") or throw ("toss") something.
signal asked(kind: String, item_id: int, push: Vector3, hand: int)

const SPOTS: Array[Vector3] = [
	Vector3(1.2, 0, 6.5), Vector3(-6, 0, 3), Vector3(8, 0, -2), Vector3(-19, 0, -3),
	Vector3(19, 0, 2), Vector3(-4, 0, 17), Vector3(5, 0, 21), Vector3(-10, 0, -20),
	Vector3(12, 0, -22), Vector3(17, 0, 17)
]
const REACH := 0.2
const RADIUS := 0.07
const MAX_SPEED := 14.0
## Throws feel weak in VR without a little help.
const THROW_BOOST := 1.4
## Landing more slowly than this is silent, and doesn't break anything.
const QUIET_SPEED := 2.5
const NOISE_PER_SPEED := 2.6
const MAX_NOISE := 24.0
const RESPAWN_SECONDS := 15.0
const TRUST_SECONDS := 0.5
const BODY_RADIUS := 0.28

var level: GreyboxLevel
var is_guest := false
var items: Array[Scrap] = []


func _ready() -> void:
	for i in SPOTS.size():
		var item := Scrap.new()
		item.is_bottle = i % 3 != 2
		item.home = SPOTS[i] + Vector3.UP * (0.12 if item.is_bottle else 0.07)
		add_child(item)
		item.go_home()
		items.append(item)


func reset() -> void:
	for item in items:
		item.go_home()


## `fighters` are the people that a throw can hit.
func tick(delta: float, fighters: Array) -> void:
	for item in items:
		item.trust_time -= delta
		if item.state == Scrap.State.HELD:
			_follow_hand(item)
		elif item.state == Scrap.State.FLYING:
			_fly(item, delta, fighters)
		elif item.state == Scrap.State.BROKEN and not is_guest:
			item.broken_time -= delta
			if item.broken_time <= 0.0:
				item.go_home()


## The item within reach of a hand, or -1.
func find_near(at: Vector3) -> int:
	var best := -1
	var best_gap := REACH
	for i in items.size():
		var gap := items[i].global_position.distance_to(at)
		if items[i].state == Scrap.State.FREE and gap < best_gap:
			best = i
			best_gap = gap
	return best


## The item in someone's hand, or -1.
func find_held(by: Node3D, hand: int) -> int:
	for i in items.size():
		var item := items[i]
		if item.state == Scrap.State.HELD and item.holder == by and item.hand == hand:
			return i
	return -1


func pick(id: int, by: Node3D, hand: int) -> bool:
	if id < 0 or id >= items.size() or items[id].state != Scrap.State.FREE:
		return false
	if find_held(by, hand) >= 0:
		return false
	var item := items[id]
	item.state = Scrap.State.HELD
	item.holder = by
	item.hand = hand
	if is_guest:
		item.trust_time = TRUST_SECONDS
		asked.emit("pick", id, Vector3.ZERO, hand)
	return true


## Lets go, or throws if `push` is fast.
func toss(id: int, by: Node3D, push: Vector3) -> void:
	if id < 0 or id >= items.size():
		return
	var item := items[id]
	if item.state != Scrap.State.HELD or item.holder != by:
		return
	item.state = Scrap.State.FLYING
	item.holder = null
	item.thrower = by
	item.velocity = push.limit_length(MAX_SPEED)
	if is_guest:
		item.trust_time = TRUST_SECONDS
		asked.emit("toss", id, item.velocity, item.hand)


func drop_all(by: Node3D) -> void:
	for i in items.size():
		if items[i].holder == by:
			toss(i, by, Vector3.ZERO)
		if items[i].thrower == by:
			items[i].thrower = null


## Everything a guest needs to know. `ids` gives each fighter's number.
func encode(ids: Dictionary) -> Array:
	var entries := []
	for item in items:
		if item.state == Scrap.State.HELD:
			entries.append([item.state, ids.get(item.holder, 0), item.hand])
		elif item.state == Scrap.State.BROKEN:
			entries.append([item.state])
		else:
			entries.append([item.state, NetPack.pack_vector(item.global_position)])
	return entries


## On a guest: copies what the host says.
func apply(entries: Variant, fighters: Dictionary) -> void:
	if not entries is Array or entries.size() != items.size():
		return
	for i in items.size():
		var entry: Variant = entries[i]
		if entry is Array and not entry.is_empty() and items[i].trust_time <= 0.0:
			_apply_entry(items[i], entry, fighters)


func _apply_entry(item: Scrap, entry: Array, fighters: Dictionary) -> void:
	var before := item.state
	var state := clampi(NetPack.read_int(entry[0]), 0, 3)
	item.state = state as Scrap.State
	item.holder = null
	if state == Scrap.State.HELD and entry.size() == 3:
		item.holder = fighters.get(NetPack.read_int(entry[1]))
		item.hand = clampi(NetPack.read_int(entry[2]), 0, 1)
	elif entry.size() == 2:
		item.global_position = NetPack.read_vector(entry[1], item.global_position)
		item.velocity = Vector3.ZERO
	if before == Scrap.State.FLYING and state in [Scrap.State.FREE, Scrap.State.BROKEN]:
		item.play_crash()
	item.show_state()


func _follow_hand(item: Scrap) -> void:
	if item.holder == null:
		return
	var avatar: MonkeyAvatar = item.holder.avatar
	item.global_position = avatar.left_hand if item.hand == 0 else avatar.right_hand


func _fly(item: Scrap, delta: float, fighters: Array) -> void:
	item.spin(delta)
	if is_guest and item.trust_time <= 0.0:
		return  # The host sends where it is.
	item.velocity += Vector3.DOWN * GreyboxLevel.GRAVITY * delta
	var from := item.global_position
	var to := from + item.velocity * delta
	if not is_guest:
		var victim := _find_victim(item, to, fighters)
		if victim != null:
			_hit_someone(item, victim)
			return
	var surface := _find_surface(from, to)
	if surface < 1.0:
		_land(item, from.lerp(to, maxf(surface - 0.05, 0.0)))
	else:
		item.global_position = to


func _find_victim(item: Scrap, at: Vector3, fighters: Array) -> Node3D:
	if item.thrower == null:
		return null
	for fighter in fighters:
		if fighter == item.thrower or not fighter.alive:
			continue
		var middle: Vector3 = fighter.global_position
		middle.y = clampf(at.y, middle.y - 0.5 * fighter.size, middle.y)
		if at.distance_to(middle) < BODY_RADIUS * fighter.size:
			return fighter
	return null


## Being hit doesn't hurt, but it's a surprise.
func _hit_someone(item: Scrap, victim: Node3D) -> void:
	var direction := item.velocity.normalized()
	victim.shove(direction * 3.0 + Vector3.UP, item.thrower)
	_land(item, item.global_position)


## How far along a path the first surface is, from 0 to 1. Above 1 is a miss.
func _find_surface(from: Vector3, to: Vector3) -> float:
	var length := maxf(from.distance_to(to), 0.0001)
	var nearest := 2.0
	for box in level.boxes:
		var hit: Variant = box.grow(RADIUS).intersects_segment(from, to)
		if hit != null:
			nearest = minf(nearest, from.distance_to(hit) / length)
	if to.y < RADIUS and from.y > to.y:
		nearest = minf(nearest, clampf((from.y - RADIUS) / (from.y - to.y), 0.0, 1.0))
	var edge := GreyboxLevel.HALF_SIZE - RADIUS
	if absf(to.x) > edge or absf(to.z) > edge:
		nearest = minf(nearest, 0.5)
	return nearest


func _land(item: Scrap, at: Vector3) -> void:
	item.global_position = at
	var speed := item.velocity.length()
	var is_loud := speed > QUIET_SPEED
	var ground := level.height_at(at, at.y + 0.1) + RADIUS
	var is_on_ground := at.y < ground + 0.15
	if is_guest:
		item.velocity = Vector3.ZERO  # The host says what happens next.
		return
	if is_loud:
		item.play_crash()
		crashed.emit(at, minf(speed * NOISE_PER_SPEED, MAX_NOISE))
	if is_loud and item.is_bottle:
		item.state = Scrap.State.BROKEN
		item.broken_time = RESPAWN_SECONDS
	elif is_on_ground:
		item.state = Scrap.State.FREE
		item.global_position.y = ground
	else:
		# Off a wall or a person, and down to the ground.
		item.velocity = Vector3(-item.velocity.x * 0.2, 0.0, -item.velocity.z * 0.2)
	item.show_state()
