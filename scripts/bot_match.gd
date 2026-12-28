class_name BotMatch
extends Node3D
## Adds the friendly bots and the brute, and brings everyone back after they die.

const PLAYER_RESPAWN := 4.0
const BOT_RESPAWN := 12.0
const BRUTE_START := Vector3(-23, 0, -23)
const FRIEND_COLORS: Array[Color] = [
	Color(0.9, 0.45, 0.1), Color(0.5, 0.25, 0.75), Color(0.85, 0.7, 0.1)
]
const FRIEND_STARTS: Array[Vector3] = [Vector3(5, 0, 2), Vector3(-7, 0, 10), Vector3(7, 0, 14)]

var level: GreyboxLevel
var player: ArmPlayer
var player_start := Vector3.ZERO
var brute_enabled := true
var brute: BruteBot
var friends: Array[FriendlyBot] = []

## Dead characters, and how long until each comes back.
var _waiting := {}
var _chase_messages := {
	BruteBot.State.INVESTIGATE: "It heard you. Stay quiet!",
	BruteBot.State.SEARCH: "It's searching for you...",
	BruteBot.State.ROAR: "It's after you. RUN!",
	BruteBot.State.TIRED: "It's out of breath. Get away!",
	BruteBot.State.STUNNED: "You broke free. RUN!",
}


func _ready() -> void:
	if brute_enabled:
		brute = BruteBot.new()
		brute.level = level
		brute.position = BRUTE_START + Vector3.UP * 1.5
		brute.yaw = -PI * 0.75
		brute.prey.append(player)
		add_child(brute)
	for i in FRIEND_COLORS.size():
		var friend := FriendlyBot.new()
		friend.level = level
		friend.player = player
		friend.brute = brute
		friend.avatar.fur = FRIEND_COLORS[i]
		friend.position = FRIEND_STARTS[i] + Vector3.UP * 0.75
		friend.died.connect(_on_bot_died)
		add_child(friend)
		friends.append(friend)
		if brute != null:
			brute.prey.append(friend)
	player.died.connect(_on_player_died)


func _physics_process(delta: float) -> void:
	tick(delta)


func tick(delta: float) -> void:
	for character in _waiting.keys():
		_waiting[character] -= delta
		if _waiting[character] <= 0.0:
			_waiting.erase(character)
			_bring_back(character)


## Short advice to show in front of the player, or nothing.
func get_message() -> String:
	if not player.alive:
		return "You were torn apart!\nBack in %d" % ceili(_waiting.get(player, 0.0))
	if player.held:
		return "SHAKE YOUR HANDS\nTO BREAK FREE!"
	if brute == null:
		return ""
	var wake := brute.seconds_until_awake()
	if wake > 0.0:
		return "The brute wakes in %d" % ceili(wake)
	return _chase_messages.get(brute.state, "") if brute.target == player else ""


func _on_player_died() -> void:
	_waiting[player] = PLAYER_RESPAWN


func _on_bot_died(bot: MonkeyBot) -> void:
	_waiting[bot] = BOT_RESPAWN


func _bring_back(character: Node3D) -> void:
	if character.alive:
		return  # The player already restarted by hand.
	if character == player:
		player.revive(player_start)
		return
	# Use the starting point that is furthest from the brute.
	var best := FRIEND_STARTS[0]
	for spot in FRIEND_STARTS:
		if brute != null and brute.global_position.distance_to(spot) \
				> brute.global_position.distance_to(best):
			best = spot
	character.revive(best)
