class_name GuestMatch
extends BotMatch
## The match as a guest sees it. It decides nothing: the host's headset runs the
## match, and this copies what it says.

## Something this player wants to do to someone, for the host to judge.
signal asked(kind: String, target_id: int, push: Vector3, amount: int)

var player_id := 0

var _has_news := false


func _ready() -> void:
	player.is_guest = true
	player.health.can_heal = false
	player.fell.connect(_on_player_fell)
	scrap.is_guest = true
	_add_scrap()
	scrap.asked.connect(_on_scrap_asked)
	_dress_player(player_id)
	_add_fighter(player, player_id)
	_share_fighters()
	lobby.names = _names
	lobby.clear_votes()
	lobby.highlight(-1, -1)
	player.revive(LOBBY_STARTS[1])


func shut_down() -> void:
	player.fell.disconnect(_on_player_fell)
	player.is_guest = false
	player.health.can_heal = true
	super()


## Only keeps the clocks running between messages.
func tick(delta: float) -> void:
	scrap.tick(delta, [])
	_vote_time = maxf(_vote_time - delta, 0.0)
	round_time += delta
	_update_lock()
	if phase != Phase.LOBBY or _is_vote_over:
		return
	for hand: ArmPlayer.Hand in [player.left, player.right]:
		var board := lobby.find_board(hand.body.global_position)
		if board >= 0 and lobby.vote(player, board):
			asked.emit("vote", 0, Vector3.ZERO, board)


## Guests can't skip for everyone.
func skip() -> void:
	pass


## Copies the host's match. See BotMatch.encode().
func apply(news: Dictionary) -> void:
	_apply_fighters(news.get("f", []))
	_apply_brute(news.get("b"))
	scores.clear()
	for entry: Variant in news.get("f", []):
		if entry is Array and entry.size() == ENTRY_SIZE and _by_id.has(int(entry[0])):
			scores[_by_id[int(entry[0])]] = NetPack.read_int(entry[1])

	round_number = NetPack.read_int(news.get("r"), 1)
	round_time = NetPack.read_float(news.get("rt"), 0.0, 9999.0)
	_sudden_death_at = NetPack.read_float(news.get("sd"), 0.0, 9999.0)
	_vote_time = NetPack.read_float(news.get("vt"), 0.0, 60.0)
	is_over = bool(news.get("o", false))
	_winner = _by_id.get(NetPack.read_int(news.get("w")))
	lobby.set_votes(_read_votes(news.get("v")), _read_votes(news.get("mv")))
	mode = clampi(NetPack.read_int(news.get("m")), 0, 1) as Mode
	hunt.hunter = _by_id.get(NetPack.read_int(news.get("h")))
	round_count = NetPack.read_int(news.get("rc"), ROUNDS)
	scrap.apply(news.get("i"), _by_id)
	var style := clampi(NetPack.read_int(news.get("s")), 0, MapStyles.ALL.size() - 1)
	var vote_over := bool(news.get("vo", false))
	if style != style_index or vote_over != _is_vote_over or not _has_news:
		style_index = style
		_is_vote_over = vote_over
		lobby.highlight(style if vote_over else -1, mode if vote_over else -1)
		level.set_style(MapStyles.ALL[style])
	_apply_phase(clampi(NetPack.read_int(news.get("p")), 0, 2) as Phase)
	_apply_roles()
	_has_news = true


## This player's own role arrives as its own message.
func _apply_roles() -> void:
	for fighter in _fighters:
		if fighter is Puppet:
			fighter.set_brute(phase == Phase.PLAYING and fighter == hunt.hunter)


func _apply_phase(new_phase: Phase) -> void:
	var is_leaving := new_phase != Phase.LOBBY and phase == Phase.LOBBY
	var has_changed := new_phase != phase
	phase = new_phase
	if is_leaving:
		travelling.emit(MapStyles.ALL[style_index])
	if has_changed and phase != Phase.TRAVEL:
		arrived.emit()


func _apply_fighters(entries: Variant) -> void:
	if not entries is Array or entries.size() > 16:
		return
	var present := {}
	for entry: Variant in entries:
		if not entry is Array or entry.size() != ENTRY_SIZE:
			continue
		var id := NetPack.read_int(entry[0])
		if id <= 0 or id == BRUTE_ID:
			continue
		present[id] = true
		if not _by_id.has(id):
			_add_puppet(id)
	for id: int in _by_id.keys():
		if id != player_id and id != BRUTE_ID and not present.has(id):
			remove_fighter(id)
	for entry: Variant in entries:
		if entry is Array and entry.size() == ENTRY_SIZE:
			_apply_condition(entry)


func _apply_condition(entry: Array) -> void:
	var fighter: Node3D = _by_id.get(NetPack.read_int(entry[0]))
	if fighter == null:
		return
	var plates := clampi(NetPack.read_int(entry[2]), 0, Health.MAX_PLATES)
	var flags := NetPack.read_int(entry[3])
	fighter.hold_point = NetPack.read_vector(entry[6], fighter.hold_point)
	if fighter == player:
		# Being hurt, held or revived arrives as its own message.
		player.health.plates = plates
		player.health.safe_time = 0.5 if flags & FLAG_SAFE else 0.0
		return
	var held_by: Node3D = _by_id.get(NetPack.read_int(entry[4]))
	fighter.set_condition(plates, bool(flags & FLAG_ALIVE), bool(flags & FLAG_SAFE), held_by)
	fighter.set_pose(entry[5])
	if fighter.set_look(entry[7]):
		refresh_names()


func _apply_brute(data: Variant) -> void:
	if not data is Array or data.size() != 4:
		if brute != null:
			brute.set_benched(true)
		return
	if brute == null:
		brute = BrutePuppet.new()
		add_child(brute)
		_by_id[BRUTE_ID] = brute
		_ids[brute] = BRUTE_ID
		brute.passed_on.connect(_on_puppet_passed_on.bind(brute))
		_share_fighters()
	brute.set_benched(false)
	var state := clampi(NetPack.read_int(data[0]), 0, BruteBot.State.size() - 1)
	var wake := NetPack.read_float(data[1], 0.0, 60.0)
	brute.set_mood(state, wake, _by_id.get(NetPack.read_int(data[2])))
	brute.set_pose(data[3])


func _read_votes(votes: Variant) -> Dictionary:
	var by_fighter := {}
	if votes is Array:
		for vote: Variant in votes:
			if vote is Array and vote.size() == 2 and _by_id.has(NetPack.read_int(vote[0])):
				by_fighter[_by_id[NetPack.read_int(vote[0])]] = NetPack.read_int(vote[1])
	return by_fighter


func _on_puppet_passed_on(
	kind: String, push: Vector3, amount: int, _by: Node3D, puppet: Node3D
) -> void:
	asked.emit(kind, _ids[puppet], push, amount)


func _on_scrap_asked(kind: String, item_id: int, push: Vector3, hand: int) -> void:
	asked.emit(kind, item_id, push, hand)


func _on_player_fell(plates: int) -> void:
	asked.emit("fell", player_id, Vector3.ZERO, plates)


func _get_ghost_message() -> String:
	return "You're a ghost. Watch the others\nuntil the next round"
