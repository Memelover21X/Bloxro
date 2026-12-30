class_name SharedBase
extends Node3D
## Shows other players who are in the base at the same time. It has its own
## connection, apart from any match, and only sends where people are and their
## colours. Nobody can be hurt or grabbed here, so nobody has to be in charge.

## How many players are in this base, counting this one. 0 means not connected.
signal crowd_changed(player_count: int)

## Keeps the base apart from the games, which have groups 1 and 2.
const GROUP := "9"
const SEND_EVERY := 0.1
## Forget someone who has sent nothing for this long.
const SILENCE_LIMIT := 8.0
const FIRST_RETRY := 0.6
const LONGEST_RETRY := 30.0
const TAG_HEIGHT := 0.45


class Visitor:
	extends RefCounted
	var puppet: Puppet
	var tag: Label3D
	var silence := 0.0


var net := Net.new()

var _visitors := {}
var _is_here := false
var _is_connected := false
var _player_count := 0
var _send_time := 0.0
var _retry_time := 0.0
var _failures := 0


func _ready() -> void:
	add_child(net)
	net.welcomed.connect(_on_welcomed)
	net.player_joined.connect(_on_player_joined)
	net.player_left.connect(_on_player_left)
	net.received.connect(_on_received)
	net.ended.connect(_on_ended)


## Call this all the time. It connects when the player comes to the base, and
## leaves when they go.
func tick(delta: float, game: BotMatch) -> void:
	var is_here := game.phase == BotMatch.Phase.HUB
	if is_here != _is_here:
		_is_here = is_here
		if is_here:
			_failures = 0
			_retry_time = 0.0
		else:
			leave()
	if not is_here or not NetConfig.is_set_up():
		return
	game.make_room_in_hub(_visitors.size())
	if _is_connected:
		_send(delta, game.player)
		_forget_the_silent(delta)
	elif _retry_time >= 0.0:
		_retry_time -= delta
		if _retry_time < 0.0:
			net.open("/quick", NetConfig.get_version() + GROUP)


func leave() -> void:
	net.close()
	_is_connected = false
	_retry_time = -1.0
	_clear()


func _send(delta: float, player: ArmPlayer) -> void:
	_send_time += delta
	# Nobody is listening when the player is here alone.
	if _send_time < SEND_EVERY or _player_count < 2:
		return
	_send_time = 0.0
	var message := {"t": "base", "p": NetPack.pack_pose(player.avatar), "c": player.look}
	net.send(Net.TO_EVERYONE, message)


func _forget_the_silent(delta: float) -> void:
	for id: int in _visitors.keys():
		_visitors[id].silence += delta
		if _visitors[id].silence > SILENCE_LIMIT:
			_remove(id)


func _on_welcomed(_id: int, _host_id: int, player_count: int) -> void:
	_is_connected = true
	_failures = 0
	_clear()
	_set_count(player_count)


func _on_player_joined(_id: int) -> void:
	_set_count(_player_count + 1)


func _on_player_left(id: int) -> void:
	_remove(id)
	_set_count(maxi(_player_count - 1, 1))


## The relay closes a base when whoever was there first leaves. Everyone else
## comes straight back together, and stays in view meanwhile.
func _on_ended(_why: String) -> void:
	_is_connected = false
	if not _is_here:
		return
	var wait := minf(FIRST_RETRY * pow(2.0, _failures), LONGEST_RETRY)
	_retry_time = wait + randf_range(0.0, 0.5)
	_failures += 1
	if _failures > 1:
		_clear()
		_set_count(0)


func _on_received(from: int, message: Dictionary) -> void:
	if not _is_here or str(message.get("t", "")) != "base":
		return
	var pose: Variant = message.get("p")
	if not NetPack.is_pose(pose) or not Hub.is_inside(NetPack.read_head(pose).origin):
		return
	if not _visitors.has(from):
		_add(from)
	var visitor: Visitor = _visitors[from]
	visitor.silence = 0.0
	visitor.puppet.set_pose(pose)
	if visitor.puppet.set_look(message.get("c")):
		_show_name(visitor)


func _add(id: int) -> void:
	var visitor := Visitor.new()
	visitor.puppet = Puppet.new()
	add_child(visitor.puppet)
	visitor.puppet.set_look(PlayerLook.get_default(id))
	visitor.tag = Label3D.new()
	visitor.tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	visitor.tag.position = Vector3.UP * TAG_HEIGHT
	visitor.tag.font = ComputerFont.get_font()
	visitor.tag.font_size = 48
	visitor.tag.pixel_size = 0.002
	visitor.puppet.add_child(visitor.tag)
	_visitors[id] = visitor
	_show_name(visitor)


## Players are called by their colour, as in a match.
func _show_name(visitor: Visitor) -> void:
	visitor.tag.text = PlayerLook.describe(PlayerLook.get_fur(visitor.puppet.look))


func _remove(id: int) -> void:
	if _visitors.has(id):
		_visitors[id].puppet.queue_free()
		_visitors.erase(id)


func _clear() -> void:
	for id: int in _visitors.keys():
		_remove(id)


func _set_count(player_count: int) -> void:
	_player_count = player_count
	crowd_changed.emit(player_count)
