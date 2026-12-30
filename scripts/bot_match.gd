class_name BotMatch
extends Node3D
## Runs the game: everyone votes for a map in the lobby, then plays two short rounds
## on it with the brute hunting them. The last one alive wins each round.

## Everyone is about to be moved to the map with this style.
signal travelling(style: Dictionary)
signal arrived
## Something happened to a guest, whose headset needs to know.
signal told(guest_id: int, kind: String, push: Vector3, amount: int, by_id: int)

enum Phase { LOBBY, TRAVEL, PLAYING, HUB }
enum Mode { LAST_ALIVE, HUNT }

const VOTE_SECONDS := 20.0
## The countdown drops to this once everyone has voted.
const VOTE_CLOSING_SECONDS := 4.0
const RESULT_SECONDS := 3.0
const TRAVEL_SECONDS := 4.0
const ROUNDS := 2
const ROUND_SECONDS := 60.0
const KILL_POINTS := 1
const WIN_POINTS := 3
## When healing stops and the bots turn on everyone.
const SHOWDOWN_TIME := 25.0
## When a random survivor starts losing a plate every few seconds.
const SUDDEN_DEATH_TIME := 45.0
## Sudden death comes this soon after the last player dies, so nobody waits long.
const GHOST_WAIT := 6.0
const BREAK_SECONDS := 6.0
const BRUTE_START := Vector3(-23, 0, -23)
## With fewer players than this, bots make up the numbers.
const FEWEST_FIGHTERS := 4
## Everyone has a number, which is the same on every headset. Players are 1 to
## 99, and the host is always 1.
const HOST_ID := 1
const FIRST_BOT_ID := 101
const BRUTE_ID := 200
## The layout of a fighter in encode().
const ENTRY_SIZE := 8
const FLAG_ALIVE := 1
const FLAG_SAFE := 2
## Where players start in the map. The first is only used if none is set.
const HUMAN_STARTS: Array[Vector3] = [
	Vector3(0, 1, 4), Vector3(-9, 1, 0), Vector3(9, 1, 5), Vector3(-7, 1, 15),
	Vector3(12, 1, 15), Vector3(-10, 1, -16), Vector3(9, 1, -16), Vector3(0, 1, 23)
]
const LOBBY_STARTS: Array[Vector3] = [
	Lobby.PLAYER_START, Vector3(1.5, 1, 62.5), Vector3(-1.5, 1, 62.5), Vector3(3, 1, 63.5),
	Vector3(-3, 1, 63.5), Vector3(1.5, 1, 64.5), Vector3(-1.5, 1, 64.5), Vector3(0, 1, 64.5)
]
const FRIEND_COLORS: Array[Color] = [
	Color(0.9, 0.45, 0.1), Color(0.5, 0.25, 0.75), Color(0.85, 0.7, 0.1)
]
const FRIEND_NAMES: Array[String] = ["Orange", "Purple", "Yellow"]
const FRIEND_STARTS: Array[Vector3] = [Vector3(9, 0, 0), Vector3(-9, 0, 10), Vector3(7, 0, 14)]

var level: GreyboxLevel
var player: ArmPlayer
var player_start := Vector3.ZERO
var brute_enabled := true
## A BruteBot, or a BrutePuppet for guests.
var brute: Node3D
var friends: Array[FriendlyBot] = []
var lobby: Lobby
## The base. Without one, everyone starts in the lobby.
var hub: Hub = null
## The mode this lobby is for, unless the players vote for the other one.
var usual_mode := Mode.LAST_ALIVE
var phase := Phase.LOBBY
var style_index := 0
var mode := Mode.LAST_ALIVE
var hunt := Hunt.new()
var round_count := ROUNDS
var round_number := 1
var round_time := 0.0
var is_over := false
## Points in this match, for the player and each friendly bot.
var scores := {}

var scrap := ScrapPile.new()
## Something to tell the player in the base, such as why they are back.
var notice := ""

var _names := {}
var _ids := {}
var _by_id := {}
var _fighters: Array = []
## The local player and any guests, in the order they joined.
var _humans: Array = []
var _sudden_death_at := SUDDEN_DEATH_TIME
var _break_time := 0.0
## How long until sudden death takes the next plate.
var _zap_time := 0.0
var _vote_time := 0.0
var _hub_time := 0.0
var _travel_time := 0.0
var _is_vote_over := false
var _winner: Node3D = null
var _brute_messages := {
	BruteBot.State.INVESTIGATE: "It heard you. Stay quiet!",
	BruteBot.State.SEARCH: "It's searching for you...",
	BruteBot.State.ROAR: "It's after you. RUN!",
	BruteBot.State.TIRED: "It's out of breath. Get away!",
	BruteBot.State.STUNNED: "It's stunned. RUN!",
}


func _ready() -> void:
	if lobby == null:
		lobby = Lobby.new()
		add_child(lobby)
		lobby.build(level)
	lobby.names = _names
	_add_scrap()
	_dress_player(HOST_ID)
	_humans.append(player)
	_add_fighter(player, HOST_ID)
	if brute_enabled:
		brute = BruteBot.new()
		brute.level = level
		brute.position = BRUTE_START + Vector3.UP * 1.5
		brute.prey = _fighters
		add_child(brute)
		_ids[brute] = BRUTE_ID
		_by_id[BRUTE_ID] = brute
	_fill_with_bots()
	if hub != null:
		open_hub()
	else:
		open_lobby()


func _add_scrap() -> void:
	scrap.level = level
	scrap.crashed.connect(_on_scrap_crashed)
	add_child(scrap)
	player.scrap = scrap


func _on_scrap_crashed(at: Vector3, loudness: float) -> void:
	if brute != null:
		brute.hear(at, loudness)


## Lets go of the player, before this match is thrown away.
func shut_down() -> void:
	player.set_locked(false)
	player.set_brute(false)
	player.fists.release(Vector3.ZERO)
	player.fists.rivals = []
	scrap.drop_all(player)
	player.scrap = null
	player.let_go()
	player.died.disconnect(_on_died.bind(player))
	lobby.clear_votes()


func _physics_process(delta: float) -> void:
	tick(delta)


func tick(delta: float) -> void:
	scrap.tick(delta, player.fists.rivals)
	if phase == Phase.HUB:
		_hub_time += delta
		_keep_safe()
		return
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
	if mode == Mode.HUNT:
		round_time += delta
		_update_lock()
		_check_hunt()
		return
	var was_showdown := round_time >= SHOWDOWN_TIME
	round_time += delta
	if round_time >= SHOWDOWN_TIME and not was_showdown:
		_start_showdown()
	if round_time >= _sudden_death_at:
		_zap_time -= delta
		if _zap_time <= 0.0:
			_zap_someone()
			_zap_time = _get_zap_gap()
	_check_for_winner()


## Takes the player to the base, to choose a game.
func open_hub() -> void:
	_clear_match(Phase.HUB)
	_hub_time = 0.0
	player.revive(Hub.pick_start())
	for i in friends.size():
		friends[i].enter_hub(hub, Hub.BOT_STARTS[i])


## In the base, bots go away as real players arrive.
func make_room_in_hub(visitor_count: int) -> void:
	for i in friends.size():
		friends[i].visible = i >= visitor_count
		friends[i].paused = i < visitor_count


## Ends any match, and puts the brute away.
func _clear_match(new_phase: Phase) -> void:
	phase = new_phase
	is_over = false
	round_number = 1
	round_count = ROUNDS
	mode = usual_mode
	hunt.stop()
	_apply_roles()
	_update_lock()
	for fighter in _fighters:
		scores[fighter] = 0
	_fill_with_bots()
	if brute != null:
		brute.go_to_sleep(BRUTE_START)
		brute.paused = true


## Brings everyone to the lobby for a new match.
func open_lobby() -> void:
	_clear_match(Phase.LOBBY)
	_vote_time = VOTE_SECONDS
	_is_vote_over = false
	lobby.clear_votes()
	lobby.highlight(-1, -1)
	for i in _humans.size():
		_humans[i].revive(LOBBY_STARTS[i % LOBBY_STARTS.size()])
	for i in friends.size():
		friends[i].enter_lobby(lobby, Lobby.BOT_STARTS[i])


## Where to put the player if they ever fall out of the world.
func get_safe_place() -> Vector3:
	if phase == Phase.HUB:
		return Hub.PLAYER_START
	return player_start if phase == Phase.PLAYING else Lobby.PLAYER_START


## Puts everyone back at their starting places.
func start_round() -> void:
	phase = Phase.PLAYING
	is_over = false
	round_time = 0.0
	_sudden_death_at = SUDDEN_DEATH_TIME
	_zap_time = 0.0
	scrap.reset()
	if mode == Mode.HUNT:
		hunt.begin(round_number)
	_apply_roles()
	for i in _humans.size():
		if _humans[i] == hunt.hunter:
			_humans[i].revive(BRUTE_START + Vector3.UP * 1.6)
		else:
			_humans[i].revive(player_start if i == 0 else HUMAN_STARTS[i % HUMAN_STARTS.size()])
	for i in friends.size():
		friends[i].revive(FRIEND_STARTS[i])
	if brute != null:
		if hunt.hunter == null:
			brute.go_to_sleep(BRUTE_START)
		else:
			brute.bench()
	_update_lock()


## Whoever the player should be afraid of, or null.
func get_monster() -> Node3D:
	if hunt.hunter == null:
		return brute
	return null if hunt.hunter == player else hunt.hunter


## Makes the hunter the brute, and everyone else normal.
func _apply_roles() -> void:
	for human in _humans:
		human.set_brute(human == hunt.hunter)
	for friend in friends:
		friend.brute = brute if hunt.hunter == null else hunt.hunter


## Keeps the hunter in the lair while the others hide.
func _update_lock() -> void:
	var is_hunting := phase == Phase.PLAYING and hunt.hunter == player
	player.set_locked(is_hunting and round_time < Hunt.HEAD_START)


func _check_hunt() -> void:
	var survivors := hunt.count_survivors(_fighters)
	if survivors > 0 and round_time < Hunt.HUNT_SECONDS:
		return
	is_over = true
	_break_time = BREAK_SECONDS
	_winner = null
	for fighter in _fighters:
		if fighter != hunt.hunter and fighter.alive:
			scores[fighter] += Hunt.SURVIVE_POINTS
	if survivors == 0 and hunt.hunter != null:
		scores[hunt.hunter] += Hunt.CATCH_ALL_POINTS


## Ends the vote, restarts the round, or moves on to the next one if the player
## is out of it.
func skip() -> void:
	if phase == Phase.LOBBY:
		_vote_time = minf(_vote_time, 0.0)
	elif phase == Phase.TRAVEL or phase == Phase.HUB:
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
		return "%s\n%s" % [_describe_result(), get_scoreboard()]
	if player.stunned_time > 0.0:
		return "You're stunned!"
	if player.held:
		return "SHAKE YOUR HANDS\nTO BREAK FREE!"
	if not player.alive:
		return _get_ghost_message()
	var news := _get_round_news()
	return news if news != "" else _get_brute_message()


func get_fighter(id: int) -> Node3D:
	return _by_id.get(id)


func get_fighters() -> Array:
	return _fighters


## Adds someone who is playing on another headset.
func add_guest(id: int) -> void:
	var guest := _add_puppet(id)
	guest.is_on_host = true
	_humans.append(guest)
	hunt.join(guest)
	if phase == Phase.LOBBY:
		_fill_with_bots()
		guest.revive(LOBBY_STARTS[(_humans.size() - 1) % LOBBY_STARTS.size()])
		if not _is_vote_over:
			_vote_time = maxf(_vote_time, 12.0)
	else:
		# They watch until the next round.
		guest.become_ghost(HUMAN_STARTS[(_humans.size() - 1) % HUMAN_STARTS.size()])


func remove_guests() -> void:
	for human in _humans.duplicate():
		if human != player:
			remove_fighter(_ids[human])


func remove_fighter(id: int) -> void:
	var fighter: Node3D = _by_id.get(id)
	if fighter == null or fighter == player:
		return
	scrap.drop_all(fighter)
	if player.fists.holding == fighter:
		player.fists.release(Vector3.ZERO)
	for other in _fighters:
		if other.held and other.holder == fighter:
			other.let_go()
		other.health.forget(fighter)
	for friend in friends:
		friend.forget(fighter)
	if brute != null:
		brute.forget(fighter)
	if _winner == fighter:
		_winner = null
	var hunter_left := hunt.leave(fighter)
	if hunter_left and phase == Phase.PLAYING and not is_over:
		# The brute has gone, so the round is over.
		is_over = true
		_break_time = BREAK_SECONDS
	var was_human := _humans.has(fighter)
	_humans.erase(fighter)
	_fighters.erase(fighter)
	_names.erase(fighter)
	scores.erase(fighter)
	_ids.erase(fighter)
	_by_id.erase(id)
	lobby.forget(fighter)
	_share_fighters()
	if hunter_left:
		_apply_roles()
	fighter.queue_free()
	if was_human and phase == Phase.LOBBY:
		_fill_with_bots()


func take_vote(voter: Node3D, board: int) -> void:
	var is_board := board >= 0 and board < Lobby.BOARD_PLACES.size()
	if phase == Phase.LOBBY and not _is_vote_over and is_board:
		lobby.vote(voter, board)


## Everything a guest needs to know, except how other guests are moving.
func encode() -> Dictionary:
	var entries := []
	for fighter in _fighters:
		var flags := FLAG_ALIVE if fighter.alive else 0
		if fighter.health.safe_time > 0.0:
			flags |= FLAG_SAFE
		entries.append([
			_ids[fighter],
			scores[fighter],
			fighter.health.plates,
			flags,
			_ids.get(fighter.holder, 0) if fighter.held else 0,
			0 if fighter is Puppet else NetPack.pack_pose(fighter.avatar),
			NetPack.pack_vector(fighter.hold_point) if fighter.held else 0,
			fighter.look,
		])
	var news := {
		"p": phase,
		"r": round_number,
		"rt": snappedf(round_time, 0.01),
		"sd": snappedf(_sudden_death_at, 0.01),
		"vt": snappedf(maxf(_vote_time, 0.0), 0.01),
		"vo": _is_vote_over,
		"s": style_index,
		"o": is_over,
		"w": _ids.get(_winner, 0),
		"v": _encode_votes(lobby.get_votes()),
		"mv": _encode_votes(lobby.get_mode_votes()),
		"m": mode,
		"h": _ids.get(hunt.hunter, 0),
		"rc": round_count,
		"f": entries,
		"i": scrap.encode(_ids),
	}
	if brute != null and brute.alive:
		news["b"] = [
			brute.state,
			snappedf(brute.seconds_until_awake(), 0.1),
			_ids.get(brute.target, 0),
			NetPack.pack_pose(brute.avatar),
		]
	return news


func _encode_votes(votes: Dictionary) -> Array:
	var entries := []
	for voter in votes:
		entries.append([_ids[voter], votes[voter]])
	return entries


func get_scoreboard() -> String:
	var lines := ""
	for fighter in _fighters:
		lines += "%s %d   " % [_names[fighter], scores[fighter]]
	return lines.strip_edges()


func _get_ghost_message() -> String:
	return "You're a ghost. Watch the others,\nor press B for the next round"


func _get_lobby_message() -> String:
	if phase == Phase.HUB:
		if _hub_time > 8.0:
			return ""
		return (notice + "\n" if notice != "" else "") + "Poke PLAY by a statue"
	if _is_vote_over:
		return "%s\n%s" % [MapStyles.ALL[style_index]["name"], Lobby.MODES[mode]["name"]]
	return "%s\nPoke a map to vote: %d" % [Lobby.MODES[mode]["name"], ceili(_vote_time)]


## There is no fighting in the base or the lobby.
func _keep_safe() -> void:
	for fighter in _fighters:
		fighter.health.safe_time = 1.0


func _run_vote(delta: float) -> void:
	_keep_safe()
	_vote_time -= delta
	if _is_vote_over:
		if _vote_time <= -RESULT_SECONDS:
			phase = Phase.TRAVEL
			_travel_time = TRAVEL_SECONDS
			travelling.emit(MapStyles.ALL[style_index])
		return
	lobby.poke(player, player.left.body.global_position)
	lobby.poke(player, player.right.body.global_position)
	mode = lobby.pick_mode(usual_mode) as Mode
	if lobby.has_everyone_voted():
		_vote_time = minf(_vote_time, VOTE_CLOSING_SECONDS)
	if _vote_time <= 0.0:
		_is_vote_over = true
		_vote_time = 0.0
		style_index = lobby.pick_winner()
		if mode == Mode.HUNT:
			hunt.plan(_humans)
			round_count = Hunt.ROUNDS
		lobby.highlight(style_index, mode)
		level.set_style(MapStyles.ALL[style_index])


func _get_round_news() -> String:
	if mode == Mode.HUNT:
		return hunt.get_news(player, _names.get(hunt.hunter, ""), round_time)
	if round_time < 5.0:
		return "Round %d of %d\nLast one alive wins" % [round_number, round_count]
	if round_time >= _sudden_death_at:
		return "SUDDEN DEATH!"
	if round_time >= SHOWDOWN_TIME and round_time < SHOWDOWN_TIME + 5.0:
		return "SHOWDOWN!\nNo healing. Trust nobody."
	return ""


func _get_brute_message() -> String:
	if brute == null or hunt.hunter != null:
		return ""
	var wake: float = brute.seconds_until_awake()
	if wake > 0.0:
		return "The brute wakes in %d" % ceili(wake)
	return _brute_messages.get(brute.state, "") if brute.target == player else ""


func _add_fighter(fighter: Node3D, id: int) -> void:
	_fighters.append(fighter)
	_ids[fighter] = id
	_by_id[id] = fighter
	scores[fighter] = 0
	refresh_names()
	fighter.died.connect(_on_died.bind(fighter))


## Players are called by their colour. If two match, the later one gets a number.
func refresh_names() -> void:
	var counts := {}
	for fighter in _fighters:
		var id: int = _ids[fighter]
		if fighter == player:
			_names[fighter] = "You"
			continue
		var is_bot := id >= FIRST_BOT_ID
		var called := FRIEND_NAMES[(id - FIRST_BOT_ID) % FRIEND_NAMES.size()]
		if not is_bot:
			called = PlayerLook.describe(PlayerLook.get_fur(fighter.look))
		counts[called] = counts.get(called, 0) + 1
		_names[fighter] = called if counts[called] == 1 else "%s %d" % [called, counts[called]]


## Call when the player has picked new colours.
func dress_player() -> void:
	_dress_player(_ids[player])
	refresh_names()


func _add_puppet(id: int) -> Puppet:
	var puppet := Puppet.new()
	puppet.set_look(_get_bot_look(id) if id >= FIRST_BOT_ID else PlayerLook.get_default(id))
	add_child(puppet)
	puppet.passed_on.connect(_on_puppet_passed_on.bind(puppet))
	_add_fighter(puppet, id)
	_share_fighters()
	return puppet


func _on_puppet_passed_on(
	kind: String, push: Vector3, amount: int, by: Node3D, puppet: Node3D
) -> void:
	told.emit(_ids[puppet], kind, push, amount, _ids.get(by, 0))


## Gives the player the colours they chose, or some that nobody else starts with.
func _dress_player(id: int) -> void:
	var chosen := player.chosen_look
	player.set_look(chosen if chosen != "" else PlayerLook.get_default(id))


func _get_bot_look(id: int) -> String:
	var fur := FRIEND_COLORS[(id - FIRST_BOT_ID) % FRIEND_COLORS.size()]
	return PlayerLook.pack(fur, PlayerLook.match_face(fur))


## Adds or removes bots, depending on how many people are playing.
func _fill_with_bots() -> void:
	var wanted := clampi(FEWEST_FIGHTERS - _humans.size(), 0, FRIEND_COLORS.size())
	while friends.size() > wanted:
		var extra: FriendlyBot = friends.pop_back()
		remove_fighter(_ids[extra])
	while friends.size() < wanted:
		var i := friends.size()
		var friend := FriendlyBot.new()
		friend.level = level
		friend.player = player
		friend.brute = brute
		friend.rivals = _fighters
		friend.set_look(_get_bot_look(FIRST_BOT_ID + i))
		friend.position = FRIEND_STARTS[i] + Vector3.UP * 0.75
		add_child(friend)
		friends.append(friend)
		_add_fighter(friend, FIRST_BOT_ID + i)
		if phase == Phase.LOBBY:
			friend.enter_lobby(lobby, Lobby.BOT_STARTS[i])
	_share_fighters()


## Lets the player's hands touch everyone.
func _share_fighters() -> void:
	player.fists.rivals = _fighters.duplicate()
	if brute != null:
		player.fists.rivals.append(brute)


func _on_died(victim: Node3D) -> void:
	if mode == Mode.HUNT:
		if hunt.hunter != null and victim != hunt.hunter:
			scores[hunt.hunter] += Hunt.KILL_POINTS
		return
	var killer: Node3D = victim.health.get_killer()
	if killer != null and killer != victim and scores.has(killer):
		scores[killer] += KILL_POINTS
	if not _is_any_human_alive():
		_sudden_death_at = minf(_sudden_death_at, round_time + GHOST_WAIT)


func _is_any_human_alive() -> bool:
	return _humans.any(func(human: Node3D) -> bool: return human.alive)


func _start_showdown() -> void:
	for fighter in _fighters:
		fighter.health.can_heal = false
	for friend in friends:
		friend.is_showdown = true


## Spreads out the plates that are left, so that the round ends on time.
func _get_zap_gap() -> float:
	var plates := 0
	for fighter in _fighters:
		if fighter.alive:
			plates += fighter.health.plates
	var time_left := maxf(ROUND_SECONDS - round_time, 0.0)
	return clampf(time_left / maxi(plates, 1), 0.2, 3.0)


## One at a time, so that somebody is always left to win.
func _zap_someone() -> void:
	var survivors := _fighters.filter(func(fighter: Node3D) -> bool: return fighter.alive)
	if survivors.is_empty():
		return
	var victim: Node3D = survivors.pick_random()
	victim.lose_plate()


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
	_winner = winner
	if winner != null:
		scores[winner] += WIN_POINTS


func _describe_result() -> String:
	var text := "Nobody survived"
	if mode == Mode.HUNT:
		text = _describe_hunt()
	elif _winner == player:
		text = "You win the round!"
	elif _winner != null:
		text = "%s wins the round" % _names[_winner]
	if round_number >= round_count:
		text += "\nThat's the match! " + _describe_champion()
	return text


func _describe_hunt() -> String:
	var survivors := hunt.count_survivors(_fighters)
	if survivors == 1:
		return "1 survived the hunt"
	if survivors > 1:
		return "%d survived the hunt" % survivors
	if hunt.hunter == player:
		return "You got everyone!"
	return "%s got everyone!" % _names.get(hunt.hunter, "The brute")


func _describe_champion() -> String:
	var best: int = scores.values().max()
	var champions := ""
	for fighter in _fighters:
		if scores[fighter] == best:
			champions += (" and " if champions != "" else "") + _names[fighter]
	return "Top score: " + champions


func _next_round() -> void:
	round_number += 1
	if round_number > round_count:
		open_lobby()
	else:
		start_round()
