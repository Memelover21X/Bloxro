extends Node3D
## Checks the backrooms: routes, hiding places, and a hunt in them. Run with:
##   godot --headless --path . res://tests/test_backrooms.tscn

const DT := 1.0 / 72.0

var _level: GreyboxLevel
var _match: BotMatch
var _player: ArmPlayer
var _failures := 0


func _ready() -> void:
	_level = GreyboxLevel.new()
	add_child(_level)
	_player = (load("res://scenes/player.tscn") as PackedScene).instantiate()
	add_child(_player)
	for i in 3:
		await get_tree().physics_frame
	_match = BotMatch.new()
	_match.level = _level
	_match.player = _player
	_match.player_start = Vector3(0, 0.76, 4)
	add_child(_match)

	_test_swapping()
	_test_routes()
	_test_starts()
	_test_lights()
	_test_brute_stays_out_of_closets()
	_test_round()
	print("%d check(s) failed" % _failures if _failures else "All backrooms checks passed")
	get_tree().quit(1 if _failures else 0)


func _test_swapping() -> void:
	var factory_boxes := _level.boxes.size()
	_level.set_style(MapStyles.ALL[3])
	_check("the fourth board is the backrooms", _level.map_index == GreyboxLevel.BACKROOMS)
	_check("with its own walls", _level.boxes.size() > 100)
	_level.set_style(MapStyles.ALL[0])
	_check("and the factory comes back", _level.boxes.size() == factory_boxes)
	_level.use_map(GreyboxLevel.BACKROOMS)


func _test_routes() -> void:
	var lair := _level.map.brute_start
	var small_ok := true
	var big_ok := true
	var closets_ok := true
	for row in Backrooms.CELLS:
		for column in Backrooms.CELLS:
			var room := Vector2i(column, row)
			var middle := _level.map.backrooms._get_middle(room)
			if not _can_walk(lair, middle, false):
				small_ok = false
			if room in Backrooms.CLOSETS:
				if _level.nearest_free(middle, true).distance_to(middle) < 4.0:
					closets_ok = false
			elif not _can_walk(lair, middle, true):
				big_ok = false
	_check("players can reach every room", small_ok)
	_check("the brute can reach all but the closets", big_ok)
	_check("and never plans to enter those", closets_ok)


func _can_walk(start: Vector3, end: Vector3, is_big: bool) -> bool:
	var path := _level.find_path(start, end, is_big)
	return path.size() > 0 and path[path.size() - 1].distance_to(end) < 1.0


func _test_starts() -> void:
	var map := _level.map
	var all_clear := true
	var spots: Array[Vector3] = [map.brute_start]
	spots.append_array(map.player_starts)
	spots.append_array(map.bot_starts)
	spots.append_array(map.scrap_spots)
	spots.append_array(map.escape_spots)
	for spot in spots:
		var ground := Vector3(spot.x, 0, spot.z)
		if _level.nearest_free(ground, false).distance_to(ground) > 0.5:
			all_clear = false
	_check("nothing starts inside a wall", all_clear)
	var nearest := INF
	for start in map.player_starts:
		nearest = minf(nearest, start.distance_to(map.brute_start))
	_check("nobody starts next to the brute", nearest > 12.0)


func _test_lights() -> void:
	_check("the lights start on", Backrooms.get_power(0.0) == 1.0)
	_check("fail twice", Backrooms.get_power(18.0) < 0.1 and Backrooms.get_power(40.0) < 0.1)
	_check("and come back", Backrooms.get_power(30.0) == 1.0)


## Someone hides in a closet while the brute hears them.
func _test_brute_stays_out_of_closets() -> void:
	_start_round()
	var hider := _match.friends[0]
	var closet := _level.map.escape_spots[0]
	hider.global_position = closet
	hider.paused = true
	_match.brute.prey = [hider]
	_match.brute.state = BruteBot.State.PROWL
	var got_in := false
	for i in roundi(25.0 / DT):
		hider.noise = 25.0
		_match.brute.tick(DT)
		var gap: Vector3 = _match.brute.global_position - closet
		if absf(gap.x) < 4.0 and absf(gap.z) < 4.0:
			got_in = true
	_check("the brute can't get into a closet", not got_in)


func _test_round() -> void:
	_start_round()
	_match.brute.prey = _match.get_fighters()
	_check("the player starts in the maze", _player.global_position.distance_to(
		_level.map.player_starts[0]) < 0.5)
	var is_stuck := false
	var has_escaped := false
	for i in roundi(40.0 / DT):
		_match.brute.tick(DT)
		for friend in _match.friends:
			friend.tick(DT)
			var place := friend.global_position
			if friend.alive and _level.box_at(place) >= 0:
				is_stuck = true
			if absf(place.x) > 28.0 or absf(place.z) > 28.0 or place.y > Backrooms.HEIGHT:
				has_escaped = true
		if _level.box_at(_match.brute.global_position) >= 0:
			is_stuck = true
	_check("nobody walks into walls", not is_stuck)
	_check("or through the ceiling", not has_escaped)
	_check("and the brute left its lair",
			_match.brute.global_position.distance_to(_level.map.brute_start) > 3.0)


func _start_round() -> void:
	_match.start_round()
	for fighter in _match.get_fighters():
		fighter.health.safe_time = 0.0


func _check(what: String, passed: bool) -> void:
	print("%s  %s" % ["ok  " if passed else "FAIL", what])
	if not passed:
		_failures += 1
