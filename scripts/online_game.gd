class_name OnlineGame
extends Node
## Keeps the match the same on every headset in a room.
##
## Each player moves their own body. The host's headset runs everything else:
## the bots, the brute, armour and scores. Guests ask it to hit or grab people,
## and it checks that they could have.

## A different kind of match is needed. `guest_id` is 0 to play offline.
signal match_needed(guest_id: int)
signal status_changed(text: String)
## `room` is a code, "public" or "none".
signal room_changed(room: String, player_count: int)
## This headset is the host of a new room.
signal hosting
## Connecting didn't work.
signal failed(why: String)

enum Role { OFFLINE, CONNECTING, HOST, GUEST }

const SEND_EVERY := 1.0 / 15.0
## Give up on a host who has gone silent for this long.
const SILENCE_LIMIT := 10.0
const CONNECT_LIMIT := 8.0
## The furthest that someone can be touched from, allowing for delay.
const TOUCH_DISTANCE := 3.0
## A little longer than a grab can last.
const LONGEST_HOLD := 2.2
const LONGEST_BRUTE_HOLD := 5.0

var game: BotMatch
var net := Net.new()
var role := Role.OFFLINE
## Why the last room ended.
var why_ended := ""
var room := "none"

var _send_time := 0.0
var _silence := 0.0
var _hold_times := {}
var _player_count := 0


func _ready() -> void:
	add_child(net)
	net.welcomed.connect(_on_welcomed)
	net.player_joined.connect(_on_player_joined)
	net.player_left.connect(_on_player_left)
	net.received.connect(_on_received)
	net.ended.connect(_on_ended)


## Joins anyone who is playing this mode.
func join_public(mode: int) -> void:
	# Players looking for different games have different groups.
	_connect("public", "/quick", "%s%d" % [NetConfig.get_version(), mode + 1])


func join_private(code: String) -> void:
	_connect(code, "/room/" + code, NetConfig.get_version())


func _connect(new_room: String, path: String, group: String) -> void:
	if role != Role.OFFLINE:
		return
	if not NetConfig.is_set_up():
		failed.emit("Online play isn't set up yet")
		return
	role = Role.CONNECTING
	_silence = 0.0
	room = new_room
	status_changed.emit("Connecting...")
	net.open(path, group)


func leave() -> void:
	if role != Role.OFFLINE:
		net.close()
		_on_ended("You left the room")


## Call after making a new match, so that its news can be sent.
func follow(new_game: BotMatch) -> void:
	game = new_game
	if role == Role.GUEST:
		(game as GuestMatch).asked.connect(_on_asked)
	else:
		game.told.connect(_on_told)


func _physics_process(delta: float) -> void:
	tick(delta)


func tick(delta: float) -> void:
	if role == Role.HOST:
		_end_long_holds(delta)
	elif role == Role.GUEST:
		_silence += delta
		if _silence > SILENCE_LIMIT:
			net.close()
			_on_ended("The host stopped responding")
			return
	else:
		_silence += delta
		if role == Role.CONNECTING and _silence > CONNECT_LIMIT:
			net.close()
			_on_ended("Couldn't connect")
		return
	_send_time += delta
	if _send_time < SEND_EVERY:
		return
	_send_time = 0.0
	if role == Role.HOST:
		var news := game.encode()
		news["t"] = "news"
		net.send(Net.TO_EVERYONE, news)
	else:
		net.send(Net.TO_EVERYONE, _describe_self())


func _describe_self() -> Dictionary:
	var player := game.player
	var message := {
		"t": "pose",
		"p": NetPack.pack_pose(player.avatar),
		"n": snappedf(player.noise, 0.1),
		"g": snappedf(player.struggle, 0.01),
		"c": player.look,
	}
	if player.fists.holding != null:
		message["h"] = NetPack.pack_vector(player.fists.holding.hold_point)
	return message


func _on_welcomed(id: int, host_id: int, player_count: int) -> void:
	_player_count = player_count
	_silence = 0.0
	if id == host_id:
		role = Role.HOST
		hosting.emit()
	else:
		role = Role.GUEST
		match_needed.emit(id)
	_show_room()


func _on_player_joined(id: int) -> void:
	_player_count += 1
	if role == Role.HOST:
		game.add_guest(id)
	_show_room()


func _on_player_left(id: int) -> void:
	_player_count -= 1
	if role == Role.HOST:
		game.remove_fighter(id)
	_show_room()


func _on_ended(why: String) -> void:
	var was := role
	role = Role.OFFLINE
	why_ended = why
	room = "none"
	_player_count = 0
	room_changed.emit(room, _player_count)
	_hold_times.clear()
	if was == Role.GUEST:
		match_needed.emit(0)
	elif was == Role.HOST:
		game.remove_guests()
	status_changed.emit(why)
	if was == Role.CONNECTING:
		failed.emit(why)


func _show_room() -> void:
	status_changed.emit("you are the host" if role == Role.HOST else "connected")
	room_changed.emit(room, _player_count)


func _on_received(from: int, message: Dictionary) -> void:
	var kind := str(message.get("t", ""))
	if role == Role.HOST:
		if kind == "pose":
			_apply_pose(from, message)
		elif kind == "ask":
			_judge(from, message)
	elif role == Role.GUEST:
		# The host is always the first player.
		if kind == "news" and from == BotMatch.HOST_ID:
			_silence = 0.0
			(game as GuestMatch).apply(message)
		elif kind == "you" and from == BotMatch.HOST_ID:
			_happen_to_player(message)
		elif kind == "pose" and from != BotMatch.HOST_ID:
			_apply_pose(from, message)


func _apply_pose(from: int, message: Dictionary) -> void:
	var puppet := game.get_fighter(from) as Puppet
	if puppet == null:
		return
	puppet.set_pose(message.get("p"))
	if puppet.set_look(message.get("c")):
		game.refresh_names()
	puppet.noise = NetPack.read_float(message.get("n"), 0.0, 22.0)
	puppet.struggle = NetPack.read_float(message.get("g"), 0.0, 1.0)
	if role == Role.HOST and message.has("h"):
		for fighter in game.get_fighters():
			if fighter.held and fighter.holder == puppet:
				fighter.hold_point = NetPack.read_vector(message["h"], fighter.hold_point)


## On the host: a guest wants to do something. Is it possible?
func _judge(from: int, message: Dictionary) -> void:
	var guest := game.get_fighter(from) as Puppet
	if guest == null:
		return
	var kind := str(message.get("k", ""))
	var amount := NetPack.read_int(message.get("n"))
	if kind == "vote":
		game.take_vote(guest, amount)
		return
	if kind == "pick" or kind == "toss":
		_judge_scrap(guest, message)
		return
	if kind == "fell":
		guest.take_fall(clampi(amount, 1, 2))
		return
	var target := game.get_fighter(NetPack.read_int(message.get("to")))
	if target == null or target == guest or not target.alive or not guest.alive:
		return
	var push := NetPack.read_vector(message.get("v")).limit_length(12.0)
	if kind in ["launch", "throw", "rip"]:
		_judge_release(guest, target, kind, push)
	elif guest.global_position.distance_to(target.global_position) <= TOUCH_DISTANCE * guest.size:
		_judge_touch(guest, target, kind, push, amount)


func _judge_scrap(guest: Puppet, message: Dictionary) -> void:
	var id := NetPack.read_int(message.get("to"), -1)
	var hand := clampi(NetPack.read_int(message.get("n")), 0, 1)
	if id < 0 or id >= game.scrap.items.size() or not guest.alive:
		return
	if str(message.get("k")) == "toss":
		game.scrap.toss(id, guest, NetPack.read_vector(message.get("v")))
	elif guest.global_position.distance_to(game.scrap.items[id].global_position) < TOUCH_DISTANCE:
		game.scrap.pick(id, guest, hand)


func _judge_release(guest: Puppet, target: Node3D, kind: String, push: Vector3) -> void:
	if not target.held or target.holder != guest:
		return
	if kind == "rip":
		if guest.is_brute:
			target.rip(guest)
	elif kind == "throw":
		target.throw(push, guest)
	else:
		target.launch(push)


func _judge_touch(
	guest: Puppet, target: Node3D, kind: String, push: Vector3, amount: int
) -> void:
	if kind == "grab":
		if not target.held and target.size < 1.5 and target.health.safe_time <= 0.0:
			target.grab(guest)
	elif target.health.stagger <= 0.0:
		target.health.stagger = Fists.STAGGER_SECONDS * 0.8
		if kind == "hit":
			target.hit(clampi(amount, 1, 2), push, guest)
		elif kind == "shove":
			target.shove(push, guest)


## In case a guest never lets go.
func _end_long_holds(delta: float) -> void:
	for fighter in game.get_fighters():
		if fighter.held and fighter.holder is Puppet:
			_hold_times[fighter] = _hold_times.get(fighter, 0.0) + delta
			var longest := LONGEST_BRUTE_HOLD if fighter.holder.is_brute else LONGEST_HOLD
			if _hold_times[fighter] > longest:
				fighter.let_go()
		else:
			_hold_times.erase(fighter)


## On the host: something happened to a guest.
func _on_told(guest_id: int, kind: String, push: Vector3, amount: int, by_id: int) -> void:
	if role == Role.HOST:
		var message := {
			"t": "you", "k": kind, "v": NetPack.pack_vector(push), "n": amount, "by": by_id
		}
		net.send(str(guest_id), message)


## On a guest: this player wants to do something.
func _on_asked(kind: String, target_id: int, push: Vector3, amount: int) -> void:
	var message := {
		"t": "ask", "k": kind, "to": target_id, "v": NetPack.pack_vector(push), "n": amount
	}
	net.send(Net.TO_HOST, message)


func _take_hit(plates: int, push: Vector3) -> void:
	var player := game.player
	if player.is_brute:
		player.feel_pain(plates)
		return
	player.hurt.emit()
	player.launch(push)
	player.show_wound(plates, push)


## On a guest: the host says that something happened to this player.
func _happen_to_player(message: Dictionary) -> void:
	var player := game.player
	var push := NetPack.read_vector(message.get("v"))
	var amount := clampi(NetPack.read_int(message.get("n")), 0, Health.MAX_PLATES)
	var by := game.get_fighter(NetPack.read_int(message.get("by")))
	match str(message.get("k", "")):
		"brute":
			player.set_brute(amount == 1)
		"hit":
			_take_hit(amount, push)
		"wound":
			player.show_wound(amount, push)
		"shove":
			player.hurt.emit()
			player.launch(push)
		"throw":
			player.throw(push, by)
		"grab":
			player.grab(by)
		"launch":
			player.launch(push)
		"die":
			if player.alive:
				player.tear_apart()
		"revive":
			player.revive(push)
		"ghost":
			player.become_ghost(push)
