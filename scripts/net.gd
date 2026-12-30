class_name Net
extends Node
## The connection to the relay, which passes messages between headsets.

## `host_id` is the player whose headset runs the match.
signal welcomed(id: int, host_id: int, player_count: int)
signal player_joined(id: int)
signal player_left(id: int)
signal received(from: int, message: Dictionary)
signal ended(why: String)

const TO_HOST := "h"
const TO_EVERYONE := "*"
const REASONS := {
	"full": "That room is full",
	"version": "That room has a different game version",
	"closed": "The host left",
}

var _socket: WebSocketPeer = null
var _why := ""


## `path` is "/quick" or "/room/1234". The relay only lets players meet who have
## the same `group`, which is a number.
func open(path: String, group: String) -> void:
	close()
	_why = "Couldn't connect"
	_socket = WebSocketPeer.new()
	var address := "%s%s?v=%s" % [NetConfig.ADDRESS, path, group]
	if _socket.connect_to_url(address) != OK:
		_socket = null
		ended.emit(_why)


func close() -> void:
	if _socket != null:
		_socket.close()
		_socket = null


func send(to: String, message: Dictionary) -> void:
	if _socket != null and _socket.get_ready_state() == WebSocketPeer.STATE_OPEN:
		_socket.send_text("%s|%s" % [to, JSON.stringify(message)])


func _process(_delta: float) -> void:
	if _socket == null:
		return
	_socket.poll()
	while _socket != null and _socket.get_available_packet_count() > 0:
		_read(_socket.get_packet().get_string_from_utf8())
	if _socket != null and _socket.get_ready_state() == WebSocketPeer.STATE_CLOSED:
		_socket = null
		ended.emit(_why)


func _read(text: String) -> void:
	var from := text.get_slice("|", 0).to_int()
	var message: Variant = JSON.parse_string(text.substr(text.find("|") + 1))
	if not message is Dictionary:
		return
	if from > 0:
		received.emit(from, message)
		return
	# Player number 0 is the relay itself.
	match str(message.get("t", "")):
		"welcome":
			_why = "The connection was lost"
			var count: int = message["players"].size() + 1
			welcomed.emit(int(message["id"]), int(message["host"]), count)
		"joined":
			player_joined.emit(int(message["id"]))
		"left":
			player_left.emit(int(message["id"]))
		"refused":
			_why = REASONS.get(message.get("why", ""), "The room refused")
		"closed":
			_why = REASONS["closed"]
