class_name Lobby
extends Node3D
## The waiting room, outside the main map, where everyone votes for a map by
## poking one of the boards, and for a way to play on the boards beside them.

const MIDDLE := Vector3(0, 0, 60)
const HALF_WIDTH := 7.0
const HALF_DEPTH := 6.0
const HEIGHT := 5.0
const PLAYER_START := Vector3(0, 1.0, 62.5)
const BOT_STARTS: Array[Vector3] = [Vector3(-4, 0, 61), Vector3(4, 0, 62), Vector3(-2, 0, 64)]
const BOARD_SIZE := Vector3(1.7, 1.5, 0.25)
## Where each board is along the wall. The maps come first, then the modes.
const BOARD_PLACES: Array[float] = [-2.3, 0.0, 2.3, -4.9, 4.9]
const FIRST_MODE := 3
const MODES: Array[Dictionary] = [
	{"name": "LAST ONE ALIVE", "about": "Fight until one is left"},
	{"name": "BE THE BRUTE", "about": "Take turns to hunt"},
]
const MODE_COLOR := Color(0.55, 0.3, 0.75)
const BOARD_HEIGHT := 0.95
## How close a hand has to be to a board to count as poking it.
const POKE_DISTANCE := 0.12

## What each voter is called on the boards.
var names := {}

## Which board each voter has chosen.
var _votes := {}
## Which mode each player has chosen. The bots leave that to the players.
var _mode_votes := {}
var _labels: Array[Label3D] = []
var _materials: Array[StandardMaterial3D] = []


## Adds the room to `level`, so that players can touch it.
func build(level: GreyboxLevel) -> void:
	var width := HALF_WIDTH * 2.0
	var depth := HALF_DEPTH * 2.0
	level.add_box(MIDDLE + Vector3.DOWN, Vector3(width, 1, depth))
	level.add_box(MIDDLE + Vector3.UP * HEIGHT, Vector3(width, 0.5, depth))
	for side: float in [-1.0, 1.0]:
		var across := Vector3.RIGHT * side * (HALF_WIDTH + 0.25)
		var along := Vector3.BACK * side * (HALF_DEPTH + 0.25)
		level.add_box(MIDDLE + across, Vector3(0.5, HEIGHT, depth))
		level.add_box(MIDDLE + along, Vector3(width, HEIGHT, 0.5))
	# Something to climb while waiting.
	level.add_box(
		MIDDLE + Vector3(5.5, 0, 4.5), Vector3(3, 3, 3), GreyboxLevel.Surface.CLIMBABLE
	)
	for i in BOARD_PLACES.size():
		_build_board(level, i)
	for side: float in [-1.0, 1.0]:
		var lamp := FailingLamp.new()
		lamp.position = MIDDLE + Vector3(3.5 * side, 4.2, -1.0)
		add_child(lamp)
	var title := _make_label("VOTE FOR A MAP", 0.006)
	title.position = _get_board_front(1) + Vector3(0, 1.35, 0.02)
	title.modulate = Color(0.85, 0.12, 0.08)
	for i in MODES.size():
		var heading := _make_label("GAME MODE", 0.004)
		heading.position = _get_board_front(FIRST_MODE + i) + Vector3(0, 1.0, 0.02)
		heading.modulate = MODE_COLOR


func clear_votes() -> void:
	_votes.clear()
	_mode_votes.clear()
	_refresh()


## Votes if `hand` is touching a board. Returns true if that changed the vote.
func poke(voter: Node3D, hand: Vector3) -> bool:
	var board := find_board(hand)
	return board >= 0 and vote(voter, board)


## The board that `hand` is touching, or -1.
func find_board(hand: Vector3) -> int:
	for i in BOARD_PLACES.size():
		var gap := hand - _get_board_front(i)
		var is_over := absf(gap.x) < BOARD_SIZE.x * 0.5 and absf(gap.y) < BOARD_SIZE.y * 0.5
		if is_over and absf(gap.z) < POKE_DISTANCE:
			return i
	return -1


func vote(voter: Node3D, index: int) -> bool:
	var votes := _mode_votes if index >= FIRST_MODE else _votes
	if votes.get(voter, -1) == index:
		return false
	votes[voter] = index
	_refresh()
	return true


func get_votes() -> Dictionary:
	return _votes


func get_mode_votes() -> Dictionary:
	return _mode_votes


func set_votes(votes: Dictionary, mode_votes: Dictionary) -> void:
	if votes != _votes or mode_votes != _mode_votes:
		_votes = votes
		_mode_votes = mode_votes
		_refresh()


## Takes back the vote of someone who has left.
func forget(voter: Node3D) -> void:
	_votes.erase(voter)
	_mode_votes.erase(voter)
	_refresh()


## True when nobody needs more time. `player_count` leaves out the bots.
func has_everyone_voted(player_count: int) -> bool:
	return _votes.size() >= names.size() and _mode_votes.size() >= player_count


func count_votes(index: int) -> int:
	var votes := _mode_votes if index >= FIRST_MODE else _votes
	return votes.values().count(index)


## The map with the most votes. Ties, and no votes at all, are settled by luck.
func pick_winner() -> int:
	var best: Array[int] = []
	var most := -1
	for i in MapStyles.ALL.size():
		var count := count_votes(i)
		if count > most:
			most = count
			best.clear()
		if count == most:
			best.append(i)
	return best.pick_random()


## The mode with more votes. If it's equal, it's the usual one.
func pick_mode() -> int:
	return 1 if count_votes(FIRST_MODE + 1) > count_votes(FIRST_MODE) else 0


## Lights up the winning map and mode, or nothing for -1.
func highlight(map: int, mode: int) -> void:
	for i in _materials.size():
		var is_winner := i == map or (mode >= 0 and i == FIRST_MODE + mode)
		_materials[i].emission_energy_multiplier = 0.5 if is_winner else 0.0


## Where a bot should stand to poke a board.
func get_voting_spot(index: int) -> Vector3:
	return _get_board_front(index) + Vector3(-0.25, 0.75 - BOARD_HEIGHT, 0.85)


func get_random_spot() -> Vector3:
	return MIDDLE + Vector3(randf_range(-5.5, 3.0), 0.75, randf_range(-3.0, 4.5))


## The middle of a board's front face.
func _get_board_front(index: int) -> Vector3:
	return MIDDLE + Vector3(BOARD_PLACES[index], BOARD_HEIGHT, -HALF_DEPTH + BOARD_SIZE.z)


func _build_board(level: GreyboxLevel, index: int) -> void:
	var front := _get_board_front(index)
	var base := front + Vector3(0, -BOARD_SIZE.y * 0.5, -BOARD_SIZE.z * 0.5)
	level.add_box(base, BOARD_SIZE)
	var color := MODE_COLOR
	if index < FIRST_MODE:
		color = MapStyles.ALL[index]["lamp_color"]
	var material := StandardMaterial3D.new()
	material.albedo_color = color.darkened(0.8)
	material.emission_enabled = true
	material.emission = color
	material.emission_energy_multiplier = 0.0
	_materials.append(material)
	var mesh := BoxMesh.new()
	mesh.size = Vector3(BOARD_SIZE.x - 0.1, BOARD_SIZE.y - 0.1, 0.01)
	var screen := MeshInstance3D.new()
	screen.mesh = mesh
	screen.material_override = material
	screen.position = front + Vector3.BACK * 0.005
	add_child(screen)
	var label := _make_label("", 0.0028)
	label.position = front + Vector3.BACK * 0.03
	_labels.append(label)


func _refresh() -> void:
	for i in _labels.size():
		var votes := _mode_votes if i >= FIRST_MODE else _votes
		var about: Dictionary = MODES[i - FIRST_MODE] if i >= FIRST_MODE else MapStyles.ALL[i]
		var voters := ""
		for voter in votes:
			if votes[voter] == i:
				voters += "%s\n" % names.get(voter, "?")
		var count := count_votes(i)
		_labels[i].text = "%s\n%s\n\n%d %s\n%s" % [
			about["name"],
			about["about"],
			count,
			"vote" if count == 1 else "votes",
			voters,
		]


func _make_label(text: String, pixel_size: float) -> Label3D:
	var label := Label3D.new()
	label.text = text
	label.pixel_size = pixel_size
	label.font_size = 48
	label.outline_size = 10
	add_child(label)
	return label
