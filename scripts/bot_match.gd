class_name BotMatch
extends Node3D
## Runs the match: five rounds against the bots, with the brute hunting
## everyone. The last one alive wins the round.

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
var round_number := 1
var round_time := 0.0
var is_over := false
## Points in this match, for the player and each friendly bot.
var scores := {}

var _names := {}
var _fighters: Array = []
var _sudden_death_at := SUDDEN_DEATH_TIME
var _break_time := 0.0
var _result := ""
var _brute_messages := {
	BruteBot.State.INVESTIGATE: "It heard you. Stay quiet!",
	BruteBot.State.SEARCH: "It's searching for you...",
	BruteBot.State.ROAR: "It's after you. RUN!",
	BruteBot.State.TIRED: "It's out of breath. Get away!",
	BruteBot.State.STUNNED: "It's stunned. RUN!",
}


func _ready() -> void:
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
	start_round()


func _physics_process(delta: float) -> void:
	tick(delta)


func tick(delta: float) -> void:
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


## Puts everyone back at their starting places.
func start_round() -> void:
	is_over = false
	round_time = 0.0
	_sudden_death_at = SUDDEN_DEATH_TIME
	player.revive(player_start)
	for i in friends.size():
		friends[i].revive(FRIEND_STARTS[i])
	if brute != null:
		brute.go_to_sleep(BRUTE_START)


## Restarts the round, or moves on to the next one if the player is out of it.
func skip() -> void:
	if player.alive and not is_over:
		start_round()
	else:
		_next_round()


## Short advice to show in front of the player, or nothing.
func get_message() -> String:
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
		round_number = 1
		for fighter in _fighters:
			scores[fighter] = 0
	start_round()
