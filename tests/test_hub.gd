extends Node3D
## Checks the base, its buttons, and the way into a game and back. Run with:
##   godot --headless --path . res://tests/test_hub.tscn

const DT := 1.0 / 72.0
const HEAD := Vector3(0, 1.6, 0)
const REST_LEFT := HEAD + Vector3(-0.25, -0.35, -0.1)
const REST_RIGHT := HEAD + Vector3(0.18, -0.3, -0.1)

var _match: BotMatch
var _player: ArmPlayer
var _panels: Array[StatuePanel] = []
var _presses: Array[String] = []
var _failures := 0


func _ready() -> void:
	var level := GreyboxLevel.new()
	add_child(level)
	_player = (load("res://scenes/player.tscn") as PackedScene).instantiate()
	add_child(_player)
	for i in 3:
		await get_tree().physics_frame
	var hub := Hub.new()
	add_child(hub)
	hub.build(level)
	for mode in 2:
		var panel := StatuePanel.new()
		add_child(panel)
		panel.build(level, mode, Hub.STATUE_X if mode == 0 else -Hub.STATUE_X)
		panel.play_pressed.connect(_on_play_pressed)
		_panels.append(panel)
	_match = BotMatch.new()
	_match.level = level
	_match.hub = hub
	_match.player = _player
	_match.player_start = Vector3(0, 0.76, 4)
	add_child(_match)

	_test_start()
	_test_walls()
	_test_play_buttons()
	_test_lobby_and_back()
	print("%d check(s) failed" % _failures if _failures else "All hub checks passed")
	get_tree().quit(1 if _failures else 0)


func _test_start() -> void:
	_check("the game starts in the base", _match.phase == BotMatch.Phase.HUB)
	_run(12.0)
	_check("the player stands on its floor", absf(_player.global_position.y - 0.75) < 0.05)
	var all_inside := true
	for friend in _match.friends:
		var gap := friend.global_position - Hub.MIDDLE
		if absf(gap.x) > Hub.HALF_WIDTH or absf(gap.z) > Hub.HALF_DEPTH:
			all_inside = false
	_check("the bots are there too", all_inside)
	_check("and nobody gets hurt", _player.health.safe_time > 0.0 and not _match.brute.is_dangerous())
	_match.skip()
	_check("B does nothing here", _match.phase == BotMatch.Phase.HUB)


func _test_walls() -> void:
	_player.teleport(Vector3(-13.0, 1.0, 116))
	_player.velocity = Vector3(-7, 0, 0)
	_run(1.0)
	_check("the walls are solid", _player.global_position.x > -Hub.HALF_WIDTH)


func _test_play_buttons() -> void:
	# The player's right hand lands a little left of the middle.
	_poke_at(-Hub.STATUE_X - 0.45)
	_check("the brute's PLAY button works", _presses == ["1 online"])
	_poke_at(Hub.STATUE_X - 0.45)
	_check("so does the fighters'", _presses == ["1 online", "0 online"])
	_poke_at(-Hub.STATUE_X + 0.68)
	_check("and PLAY ALONE", _presses == ["1 online", "0 online", "1 alone"])


func _test_lobby_and_back() -> void:
	_match.usual_mode = BotMatch.Mode.HUNT
	_match.open_lobby()
	_run(0.5)
	_check("it leads to the lobby", _player.global_position.distance_to(Lobby.MIDDLE) < 5.0)
	_check("for the chosen game", _match.mode == BotMatch.Mode.HUNT)
	_match.skip()
	_match.tick(DT)
	_check("without needing a vote", _match.mode == BotMatch.Mode.HUNT and _match.round_count == 2)
	_match.start_round()
	_check("and the hunt begins", _player.is_brute)
	_match.open_hub()
	_run(0.5)
	_check("going back works at any time", Hub.is_inside(_player.global_position))
	_match.make_room_in_hub(2)
	var shown := _match.friends.filter(func(bot: Node3D) -> bool: return bot.visible)
	_check("bots make room for real players", shown.size() == _match.friends.size() - 2)
	_match.open_lobby()
	_check("and come back for the match", _match.friends[0].visible and not _match.friends[0].paused)
	_check("as yourself", not _player.is_brute and not _player.locked)


func _on_play_pressed(mode: int, is_alone: bool) -> void:
	_presses.append("%d %s" % [mode, "alone" if is_alone else "online"])


## Stands in front of a statue's buttons and pokes at `x`.
func _poke_at(x: float) -> void:
	_player.teleport(Vector3(x, 0.75, _panels[0].front.z + 1.1))
	for i in 30:
		var reach := clampf((i - 8) / 12.0, 0.0, 1.0)
		var hand := HEAD + Vector3(0.05, 0.0, -0.1 - 0.7 * reach)
		_step(REST_LEFT, hand if i < 24 else REST_RIGHT)
		_poke()
	_player.teleport(Hub.PLAYER_START)
	_step(REST_LEFT, REST_RIGHT)
	_poke()


func _poke() -> void:
	var hands: Array[Vector3] = [_player.left.body.global_position, _player.right.body.global_position]
	for panel in _panels:
		panel.poke(hands)


func _run(seconds: float) -> void:
	for i in roundi(seconds / DT):
		_step(REST_LEFT, REST_RIGHT)
		_match.tick(DT)
		for friend in _match.friends:
			friend.tick(DT)


func _step(left: Vector3, right: Vector3) -> void:
	_player.step(DT, Transform3D(Basis.IDENTITY, HEAD), left, right, false, false)


func _check(what: String, passed: bool) -> void:
	print("%s  %s" % ["ok  " if passed else "FAIL", what])
	if not passed:
		_failures += 1
