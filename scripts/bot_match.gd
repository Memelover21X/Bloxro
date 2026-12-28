class_name BotMatch
extends Node3D
## Runs the game: everyone votes for a map in the lobby, then plays five rounds
## on it with the brute hunting them. The last one alive wins each round.

## Everyone is about to be moved to the map with this style.
signal travelling(style: Dictionary)
signal arrived

enum Phase { LOBBY, TRAVEL, PLAYING }

const VOTE_SECONDS := 20.0
## The countdown drops to this once everyone has voted.
const VOTE_CLOSING_SECONDS := 4.0
const RESULT_SECONDS := 3.0
const TRAVEL_SECONDS := 4.0
const ROUNDS := 5
const KILL_POINTS := 1
const WIN_POINTS := 3
## When healing stops and the bots turn on everyone.
const SHOWDOWN_TIME := 120.0
## When a random survivor starts losing a plate every few seconds.
const SUDDEN_DEATH_TIME := 210.0
const SUDDEN_DEATH_STEP := 3.0
## A dead player never has to wait much longer than this.
const GHOST_WAIT := 40.0
const BREAK_SECONDS := 9.0
const BRUTE_START := Vector3(-23, 0, -23)
const FRIEND_COLORS: Array[Color] = [
	Color(0.9, 0.45, 0.1), Color(0.5, 0.25, 0.75), Color(0.85, 0.7, 0.1)
]
const FRIEND_NAMES: Array[String] = ["Orange", "Purple", "Yellow"]
const FRIEND_STARTS: Array[Vector3] = [Vector3(9, 0, 0), Vector3(-9, 0, 10), Vector3(7, 0, 14)]

var level: GreyboxLevel
var player: ArmPlayer
var player_start := Vector3.ZERO
var brute_enabled := true
var brute: BruteBot
var friends: Array[FriendlyBot] = []
var lobby := Lobby.new()
var phase := Phase.LOBBY
var style_index := 0
var round_number := 1
var round_time := 0.0
var is_over := false
## Points in this match, for the player and each friendly bot.
var scores := {}

var _names := {}
var _fighters: Array = []
var _sudden_death_at := SUDDEN_DEATH_TIME
var _break_time := 0.0
var _vote_time := 0.0
var _travel_time := 0.0
var _is_vote_over := false
var _result := ""
var _brute_messages := {
	BruteBot.State.INVESTIGATE: "It heard you. Stay quiet!",
	BruteBot.State.SEARCH: "It's searching for you...",
	BruteBot.State.ROAR: "It's after you. RUN!",
	BruteBot.State.TIRED: "It's out of breath. Get away!",
	BruteBot.State.STUNNED: "It's stunned. RUN!",
}


func _ready() -> void:
	add_child(lobby)
	lobby.build(level)
	_add_fighter(player, "You")
	if brute_enabled:
		brute = BruteBot.new()
		brute.level = level
		brute.position = BRUTE_START + Vector3.UP * 1.5
	for i in FRIEND_COLORS.size():
		var friend := FriendlyBot.new()
		friend.level = level
		friend.player = player
		friend.brute = brute
		friend.avatar.fur = FRIEND_COLORS[i]
		friend.position = FRIEND_STARTS[i] + Vector3.UP * 0.75
		add_child(friend)
		friends.append(friend)
		_add_fighter(friend, FRIEND_NAMES[i])
	for friend in friends:
		friend.rivals = _fighters
	player.fists.rivals = _fighters.duplicate()
	if brute != null:
		brute.prey = _fighters
		add_child(brute)
		player.fists.rivals.append(brute)
	lobby.names = _names
	open_lobby()


func _physics_process(delta: float) -> void:
	tick(delta)


func tick(delta: float) -> void:
	if phase == Phase.LOBBY:
		_run_vote(delta)
		return
	if phase == Phase.TRAVEL:
		_travel_time -= delta
		if _travel_time <= 0.0:
			start_round()
			arrived.emit()
		return
	if is_over:
		_break_time -= delta
		if _break_time <= 0.0:
			_next_round()
		return
	var was_showdown := round_time >= SHOWDOWN_TIME
	var before := round_time
	round_time += delta
	if round_time >= SHOWDOWN_TIME and not was_showdown:
		_start_showdown()
	if round_time >= _sudden_death_at:
		var step := floori((round_time - _sudden_death_at) / SUDDEN_DEATH_STEP)
		if step > floori((before - _sudden_death_at) / SUDDEN_DEATH_STEP):
			_zap_someone()
	_check_for_winner()


## Brings everyone to the lobby for a new match.
func open_lobby() -> void:
	phase = Phase.LOBBY
	is_over = false
	round_number = 1
	_vote_time = VOTE_SECONDS
	_is_vote_over = false
	for fighter in _fighters:
		scores[fighter] = 0
	lobby.clear_votes()
	lobby.highlight(-1)
	player.revive(Lobby.PLAYER_START)
	for i in friends.size():
		friends[i].enter_lobby(lobby, Lobby.BOT_STARTS[i])
	if brute != null:
		brute.go_to_sleep(BRUTE_START)
		brute.paused = true


## Where to put the player if they ever fall out of the world.
func get_safe_place() -> Vector3:
	return player_start if phase == Phase.PLAYING else Lobby.PLAYER_START


## Puts everyone back at their starting places.
func start_round() -> void:
	phase = Phase.PLAYING
	is_over = false
	round_time = 0.0
	_sudden_death_at = SUDDEN_DEATH_TIME
	player.revive(player_start)
	for i in friends.size():
		friends[i].revive(FRIEND_STARTS[i])
	if brute != null:
		brute.go_to_sleep(BRUTE_START)


## Ends the vote, restarts the round, or moves on to the next one if the player
## is out of it.
func skip() -> void:
	if phase == Phase.LOBBY:
		_vote_time = minf(_vote_time, 0.0)
	elif phase == Phase.TRAVEL:
		return
	elif player.alive and not is_over:
		start_round()
	else:
		_next_round()


## Short advice to show in front of the player, or nothing.
func get_message() -> String:
	if phase != Phase.PLAYING:
		return _get_lobby_message()
	if is_over:
		return "%s\n%s" % [_result, get_scoreboard()]
	if player.held:
		return "SHAKE YOUR HANDS\nTO BREAK FREE!"
	if not player.alive:
		return "You're a ghost. Watch the others,\nor press B for the next round"
	var news := _get_round_news()
	return news if news != "" else _get_brute_message()


func get_scoreboard() -> String:
	var lines := ""
	for fighter in _fighters:
		lines += "%s %d   " % [_names[fighter], scores[fighter]]
	return lines.strip_edges()


func _get_lobby_message() -> String:
	if _is_vote_over:
		return "%s wins the vote!" % MapStyles.ALL[style_index]["name"]
	return "Poke a board to vote\n%d" % ceili(_vote_time)


func _run_vote(delta: float) -> void:
	for fighter in _fighters:
		fighter.health.safe_time = 1.0  # No fighting in the lobby.
	_vote_time -= delta
	if _is_vote_over:
		if _vote_time <= -RESULT_SECONDS:
			phase = Phase.TRAVEL
			_travel_time = TRAVEL_SECONDS
			travelling.emit(MapStyles.ALL[style_index])
		return
	lobby.poke(player, player.left.body.global_position)
	lobby.poke(player, player.right.body.global_position)
	if lobby.has_everyone_voted():
		_vote_time = minf(_vote_time, VOTE_CLOSING_SECONDS)
	if _vote_time <= 0.0:
		_is_vote_over = true
		_vote_time = 0.0
		style_index = lobby.pick_winner()
		lobby.highlight(style_index)
		level.set_style(MapStyles.ALL[style_index])


func _get_round_news() -> String:
	if round_time < 5.0:
		return "Round %d of %d\nLast one alive wins" % [round_number, ROUNDS]
	if round_time >= _sudden_death_at:
		return "SUDDEN DEATH!"
	if round_time >= SHOWDOWN_TIME and round_time < SHOWDOWN_TIME + 5.0:
		return "SHOWDOWN!\nNo healing. Trust nobody."
	return ""


func _get_brute_message() -> String:
	if brute == null:
		return ""
	var wake := brute.seconds_until_awake()
	if wake > 0.0:
		return "The brute wakes in %d" % ceili(wake)
	return _brute_messages.get(brute.state, "") if brute.target == player else ""


func _add_fighter(fighter: Node3D, fighter_name: String) -> void:
	_fighters.append(fighter)
	_names[fighter] = fighter_name
	scores[fighter] = 0
	fighter.died.connect(_on_died.bind(fighter))


func _on_died(victim: Node3D) -> void:
	var killer: Node3D = victim.health.get_killer()
	if killer != null and killer != victim and scores.has(killer):
		scores[killer] += KILL_POINTS
	if victim == player:
		_sudden_death_at = minf(_sudden_death_at, round_time + GHOST_WAIT)


func _start_showdown() -> void:
	for fighter in _fighters:
		fighter.health.can_heal = false
	for friend in friends:
		friend.is_showdown = true


## One at a time, so that somebody is always left to win.
func _zap_someone() -> void:
	var survivors := _fighters.filter(func(fighter: Node3D) -> bool: return fighter.alive)
	if survivors.is_empty():
		return
	var victim: Node3D = survivors.pick_random()
	victim.health.lose(1)
	if victim.health.plates <= 0:
		victim.tear_apart()


func _check_for_winner() -> void:
	var winner: Node3D = null
	var alive_count := 0
	for fighter in _fighters:
		if fighter.alive:
			alive_count += 1
			winner = fighter
	if alive_count > 1:
		return
	is_over = true
	_break_time = BREAK_SECONDS
	if winner == null:
		_result = "Nobody survived"
	else:
		scores[winner] += WIN_POINTS
		_result = "You win the round!" if winner == player else "%s wins the round" % _names[winner]
	if round_number >= ROUNDS:
		_result += "\nThat's the match! " + _describe_champion()


func _describe_champion() -> String:
	var best: int = scores.values().max()
	var champions := ""
	for fighter in _fighters:
		if scores[fighter] == best:
			champions += (" and " if champions != "" else "") + _names[fighter]
	return "Top score: " + champions


func _next_round() -> void:
	round_number += 1
	if round_number > ROUNDS:
		open_lobby()
	else:
		start_round()
