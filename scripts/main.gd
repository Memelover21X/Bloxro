extends Node3D
## Starts VR, or falls back to desktop controls, and feeds poses to the player.

const SPAWN := Vector3(0, 1.0, 4)

## Turn this off to practise moving without being hunted.
@export var brute_enabled := true

var _xr: XRInterface
var _use_xr := false
var _vr_problem := ""
var _reflection := MonkeyAvatar.new()
var _match: BotMatch
var _hub := Hub.new()
var _statue_panels: Array[StatuePanel] = []
var _exit_panel := ExitPanel.new()
## The game that the player is trying to join others for, or -1.
var _wanted_mode := -1
var _lobby := Lobby.new()
var _level: GreyboxLevel
var _online := OnlineGame.new()
var _shared_base := SharedBase.new()
## One in the base and one in the lobby.
var _computers: Array[ComputerPanel] = []
var _settings := GameSettings.new()
var _comfort_view := ComfortView.new()
var _updater := Updater.new()
var _update_panel := UpdatePanel.new()
var _is_update_confirmed := false
var _normal_light := 0.0
var _normal_light_color := Color.WHITE
var _voice: VoiceMeter
var _dread := Dread.new()
var _blood_view := BloodView.new()
var _loading := LoadingScreen.new()
var _is_loaded := false
var _torch_button_down := false
var _skip_button_down := false

@onready var environment: Environment = $WorldEnvironment.environment
@onready var player: ArmPlayer = $Player
@onready var desktop: DesktopInput = $DesktopInput
@onready var camera: XRCamera3D = $Player/XROrigin3D/XRCamera3D
@onready var left_controller: XRController3D = $Player/XROrigin3D/LeftController
@onready var right_controller: XRController3D = $Player/XROrigin3D/RightController
@onready var torch: SpotLight3D = $Player/XROrigin3D/XRCamera3D/Torch
@onready var message_label: Label3D = $Player/XROrigin3D/XRCamera3D/Message
@onready var screen_label: Label = $DesktopHud/Label


func _ready() -> void:
	_xr = XRServer.find_interface("OpenXR")
	# Godot normally starts OpenXR before this scene loads. If not, try once more.
	_use_xr = _xr != null and (_xr.is_initialized() or _xr.initialize())
	if _use_xr:
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
		get_viewport().use_xr = true
		_xr.connect("session_begun", _on_session_begun)
	elif OS.has_feature("android"):
		_vr_problem = _describe_vr_problem()
		push_error(_vr_problem)
	else:
		print("No headset found. Using desktop controls.")
	$DesktopHud.visible = not _use_xr
	screen_label.text = _vr_problem
	player.global_position = Hub.PLAYER_START
	add_child(_loading)
	_loading.setup(camera)
	_load_game()


## Builds the game one part at a time, so that the loading screen keeps moving.
## In VR, a frozen picture is unpleasant.
func _load_game() -> void:
	_loading.open(LoadingScreen.TITLE, "Unlocking the doors...")
	await _wait(1.0)
	MonkeyModel.prepare()
	_level = GreyboxLevel.new()
	add_child(_level)
	_loading.set_progress(0.15, "Building the backrooms...")
	await _wait(0.4)
	_level.prepare_map(GreyboxLevel.BACKROOMS)
	await _wait(0.1)
	add_child(_lobby)
	_lobby.build(_level)
	add_child(_exit_panel)
	_exit_panel.build(_level)
	add_child(_hub)
	_hub.build(_level)
	_build_statue_panels()
	_settings.load_file()
	_settings.apply_to_player(player)
	_build_computers()
	add_child(_update_panel)
	_update_panel.build(_level)
	add_child(_updater)
	_updater.status_changed.connect(_update_panel.set_status)
	_updater.installed.connect(_on_update_installed)
	_update_panel.update_pressed.connect(_on_update_pressed)
	_updater.check()
	_loading.set_progress(0.3, "Failing the lights...")
	await _wait(1.0)

	_dread.heartbeat.connect(_on_heartbeat)
	add_child(_dread)
	for i in BloodArt.COUNT:
		BloodArt.prepare_next()
		await _wait(0.1)
	_loading.set_progress(0.55, "Waking the others...")
	await _wait(1.0)

	player.hand_touched.connect(_on_hand_touched)
	player.hurt.connect(_on_player_hurt)
	player.struck.connect(_on_player_struck)
	player.wounded.connect(_on_player_wounded)
	camera.add_child(_blood_view)
	camera.add_child(_comfort_view)
	add_child(_reflection)
	_reflection.set_hand_materials(player.left.material, player.right.material)
	_start_match(0)
	_match.process_mode = Node.PROCESS_MODE_DISABLED
	_loading.set_progress(0.8, "Feeding the brute...")
	await _wait(1.0)

	_normal_light = environment.ambient_light_energy
	_normal_light_color = environment.ambient_light_color
	_settings.changed.connect(_on_settings_changed)
	_apply_settings()
	_loading.set_progress(1.0, "It knows you're here.")
	await _wait(1.6)
	_match.process_mode = Node.PROCESS_MODE_INHERIT
	add_child(_online)
	add_child(_shared_base)
	_shared_base.crowd_changed.connect(_on_crowd_changed)
	_online.match_needed.connect(_start_match)
	_online.hosting.connect(_on_hosting)
	_online.failed.connect(_on_connect_failed)
	for computer in _computers:
		_online.status_changed.connect(computer.set_status)
		_online.room_changed.connect(computer.set_room)
		computer.join_pressed.connect(_on_join_pressed)
	_exit_panel.exit_pressed.connect(_on_exit_pressed)
	_is_loaded = true
	_loading.close()


func _build_computers() -> void:
	var left_wall := Vector3(-Hub.HALF_WIDTH + 0.35, 0, 107.6)
	var right_wall := Vector3(Lobby.HALF_WIDTH - 0.35, 0, 57.3)
	for is_base: bool in [true, false]:
		var computer := ComputerPanel.new()
		add_child(computer)
		if is_base:
			computer.build(_level, _settings, left_wall, PI / 2.0, true)
		else:
			computer.build(_level, _settings, right_wall, -PI / 2.0, false)
		_computers.append(computer)


func _build_statue_panels() -> void:
	# The brute stands on the left, and the fighters on the right.
	for mode in Lobby.MODES.size():
		var panel := StatuePanel.new()
		add_child(panel)
		panel.build(_level, mode, Hub.STATUE_X if mode == 0 else -Hub.STATUE_X)
		panel.play_pressed.connect(_on_play_pressed)
		_statue_panels.append(panel)


func _on_play_pressed(mode: int, is_alone: bool) -> void:
	if is_alone:
		_enter_lobby(mode)
		return
	_wanted_mode = mode
	_loading.open(Lobby.MODES[mode]["name"], "Looking for players...")
	_loading.set_progress(0.6, "Looking for players...")
	_online.join_public(mode)


func _on_join_pressed(code: String) -> void:
	if code == _online.room:
		return
	_online.leave()
	_wanted_mode = -1
	_loading.open("ROOM " + code, "Looking for your friends...")
	_loading.set_progress(0.6, "Looking for your friends...")
	_online.join_private(code)


## Nobody else was there, so this headset starts the room.
func _on_hosting() -> void:
	_enter_lobby(maxi(_wanted_mode, 0))


## Playing against bots is better than nothing, unless friends are waiting.
func _on_connect_failed(_why: String) -> void:
	if _wanted_mode >= 0:
		_enter_lobby(_wanted_mode)
	else:
		_loading.close()


func _enter_lobby(mode: int) -> void:
	_loading.open(Lobby.MODES[mode]["name"], "Entering the lobby...")
	_loading.set_progress(1.0, "Entering the lobby...")
	_match.usual_mode = mode as BotMatch.Mode
	_match.open_lobby()
	await _wait(1.5)
	_loading.close()


func _on_exit_pressed() -> void:
	var was_guest := _match is GuestMatch
	_online.leave()
	if not was_guest:
		_match.open_hub()  # Guests get a new match, which starts there.


## Swaps the match for one of our own, or for a copy of the host's when
## `guest_id` is above zero.
func _start_match(guest_id: int) -> void:
	if _match != null:
		_match.shut_down()
		remove_child(_match)
		_match.queue_free()
	if guest_id > 0:
		var guest_match := GuestMatch.new()
		guest_match.player_id = guest_id
		_match = guest_match
	else:
		_match = BotMatch.new()
		_match.notice = _online.why_ended
	_match.level = _level
	_match.lobby = _lobby
	_match.hub = _hub
	_match.player = player
	_match.player_start = SPAWN
	_match.brute_enabled = brute_enabled
	_match.travelling.connect(_on_travelling)
	_match.arrived.connect(_loading.close)
	add_child(_match)
	_online.follow(_match)
	_show_look()
	if _is_loaded:
		_loading.close()


func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout


func _physics_process(delta: float) -> void:
	if not _is_loaded:
		return
	if _use_xr:
		player.left.fingers = _read_fingers(left_controller)
		player.right.fingers = _read_fingers(right_controller)
		player.turn(right_controller.get_vector2("primary").x, delta)
		player.step(
			delta,
			camera.transform,
			left_controller.position,
			right_controller.position,
			left_controller.get_float("grip") > 0.5,
			right_controller.get_float("grip") > 0.5
		)
		_pulse_failing_grip()
	else:
		desktop.update(delta)
		camera.transform = desktop.head
		player.left.fingers = Vector3.ONE * float(desktop.grip)
		player.right.fingers = player.left.fingers
		player.step(delta, desktop.head, desktop.left, desktop.right, desktop.grip, desktop.grip)

	if _voice != null and player.alive:
		player.make_noise(_voice.get_loudness() * player.max_noise)
	if player.global_position.y < -5.0:
		player.teleport(_match.get_safe_place())
	_shared_base.tick(delta, _match)
	_comfort_view.tick(delta, player.get_travel_speed())
	_clear_the_air()
	_poke_panels()
	_check_buttons()
	_dread.tick(delta, player.global_position, _get_brute_distance())
	_update_reflection()
	_update_labels()


## Sets the fog and the light for wherever the player is.
func _clear_the_air() -> void:
	var style := MapStyles.ALL[0]
	var fog: float = 0.012  # The base is big, so it has less.
	if _match.phase == BotMatch.Phase.LOBBY:
		fog = 0.03
	elif _match.phase != BotMatch.Phase.HUB:
		style = MapStyles.ALL[_match.style_index]
		fog = style["fog_density"]
	environment.fog_density = fog
	environment.fog_light_color = style["fog_color"]

	var light := _normal_light
	var backrooms := _level.map.backrooms
	if style.has("room_light") and backrooms != null:
		var power := Backrooms.get_power(_match.round_time)
		backrooms.show_power(power)
		light = style["room_light"] * power
		environment.fog_light_color = style["fog_color"] * power
		environment.ambient_light_color = style["room_color"]
	else:
		environment.ambient_light_color = _normal_light_color
		if backrooms != null:
			backrooms.silence()
	environment.ambient_light_energy = minf(light * _settings.get_light(), 1.1)


func _poke_panels() -> void:
	var hands: Array[Vector3] = [player.left.body.global_position, player.right.body.global_position]
	var was_pressed := false
	if not _loading.visible:
		for panel in _get_panels():
			was_pressed = panel.poke(hands) or was_pressed
	if was_pressed:
		for is_left: bool in [true, false]:
			_on_hand_touched(is_left, 0.6)


## The panels in the room that the player is in.
func _get_panels() -> Array[PokePanel]:
	var panels: Array[PokePanel] = []
	if _match.phase == BotMatch.Phase.LOBBY:
		panels = [_exit_panel, _computers[1], _computers[1].keyboard]
	elif _match.phase == BotMatch.Phase.HUB:
		panels = [_update_panel, _computers[0], _computers[0].keyboard]
		for statue_panel in _statue_panels:
			panels.append(statue_panel)
	return panels


func _on_crowd_changed(player_count: int) -> void:
	_computers[0].set_room("base" if player_count > 0 else "none", player_count)


## The first poke asks, in case it was an accident.
func _on_update_pressed() -> void:
	if not _updater.has_update():
		_updater.check()
	elif _is_update_confirmed:
		_is_update_confirmed = false
		_updater.update()
	else:
		_is_update_confirmed = true
		_update_panel.set_status(
			"Get version %d?\nThe game will close after.\nPoke again for yes" % _updater.newest
		)


## Half of the old version may still be waiting to load, so the game has to stop.
func _on_update_installed(version: int) -> void:
	_is_loaded = false
	_match.process_mode = Node.PROCESS_MODE_DISABLED
	_online.leave()
	_shared_base.leave()
	_loading.open("UPDATED", "Version %d is ready. Press Play again." % version)
	_loading.set_progress(1.0, "Version %d is ready. Press Play again." % version)
	await _wait(6.0)
	get_tree().quit()


func _on_settings_changed() -> void:
	_settings.save_file()
	_apply_settings()


## Shows the player's colours in the mirror and by the computer.
func _show_look() -> void:
	_reflection.set_look(player.look)
	for computer in _computers:
		computer.show_look(player.look)


func _apply_settings() -> void:
	_settings.apply_to_player(player)
	_match.dress_player()
	_show_look()
	_comfort_view.strength = _settings.get_comfort()
	# The microphone is only opened if the player wants to be heard.
	var is_heard := brute_enabled and _settings.get_index("voice") == 1
	if is_heard and _voice == null:
		_voice = VoiceMeter.new()
		add_child(_voice)
	elif not is_heard and _voice != null:
		_voice.queue_free()
		_voice = null


## Hides the move from the lobby to the map behind the loading screen.
func _on_travelling(style: Dictionary) -> void:
	_loading.open(style["name"], "Entering...")
	_loading.set_progress(1.0, "Entering...")


## Poses the copy behind the mirror frame, while the player stands near it.
func _update_reflection() -> void:
	var head := player.get_head()
	var gap := head.origin.x - GreyboxLevel.MIRROR_X
	var is_near := gap > 0.0 and gap < 5.0 and absf(head.origin.z - 4.0) < 2.5
	is_near = is_near and _level.map_index == GreyboxLevel.FACTORY
	_reflection.visible = is_near and player.alive and not player.is_brute
	if not _reflection.visible:
		return
	var flip := Vector3(-1, 1, 1)
	var facing := Basis.looking_at(-head.basis.z * flip, head.basis.y * flip)
	_reflection.show_wounds(player.health.life)
	# A reflection's left hand is the player's right hand.
	_reflection.pose(
		Transform3D(facing, _mirrored(head.origin)),
		_mirrored(player.right.body.global_position),
		_mirrored(player.left.body.global_position)
	)


func _mirrored(point: Vector3) -> Vector3:
	return Vector3(2.0 * GreyboxLevel.MIRROR_X - point.x, point.y, point.z)


## Details to show on a headset, where the log is awkward to reach.
func _describe_vr_problem() -> String:
	return "VR didn't start.\nOpenXR: %s\nOpenXR setting: %s\nGodot %s, %s, %s\n\n" % [
		"missing from this Godot" if _xr == null else "found, but failed to start",
		"on" if ProjectSettings.get_setting("xr/openxr/enabled", false) else "off",
		Engine.get_version_info()["string"],
		RenderingServer.get_current_rendering_method(),
		OS.get_model_name(),
	]


## B skips the round, and A switches the headlamp.
func _check_buttons() -> void:
	var skip := Input.is_physical_key_pressed(KEY_R)
	var torch_button := Input.is_physical_key_pressed(KEY_F)
	if _use_xr:
		skip = right_controller.is_button_pressed("by_button")
		torch_button = right_controller.is_button_pressed("ax_button")
	if skip and not _skip_button_down:
		_match.skip()
	if torch_button and not _torch_button_down:
		torch.visible = not torch.visible
	_skip_button_down = skip
	_torch_button_down = torch_button


func _get_brute_distance() -> float:
	var monster := _match.get_monster()
	if monster == null or not monster.is_dangerous() or not player.alive:
		return INF
	return player.global_position.distance_to(monster.global_position)


## Run physics once per displayed frame, so hands don't stutter in the headset.
func _on_session_begun() -> void:
	var rate: float = _xr.call("get_display_refresh_rate")
	if rate > 0.0:
		Engine.physics_ticks_per_second = roundi(rate)


func _on_hand_touched(is_left: bool, strength: float) -> void:
	if player.is_brute and strength > 0.5:
		_dread.stomp(player.global_position + Vector3.DOWN * 1.4)
	if _use_xr:
		var controller := left_controller if is_left else right_controller
		controller.trigger_haptic_pulse("haptic", 0.0, strength, 0.04, 0.0)


func _on_player_hurt() -> void:
	if _use_xr:
		for controller: XRController3D in [left_controller, right_controller]:
			controller.trigger_haptic_pulse("haptic", 0.0, 1.0, 0.25, 0.0)


func _on_player_wounded(life: int) -> void:
	_blood_view.splash(1.0 if player.health.life <= 0 else 0.35 + 0.25 * life)


func _on_player_struck(is_left: bool) -> void:
	if _use_xr:
		var controller := left_controller if is_left else right_controller
		controller.trigger_haptic_pulse("haptic", 0.0, 1.0, 0.12, 0.0)


func _on_heartbeat(strength: float) -> void:
	if _use_xr:
		for controller: XRController3D in [left_controller, right_controller]:
			controller.trigger_haptic_pulse("haptic", 0.0, 0.1 + 0.3 * strength, 0.06, 0.0)


func _pulse_failing_grip() -> void:
	if not player.is_gripping() or player.grip_left > 0.3:
		return
	# Pulses speed up as the meter runs out.
	var interval := 4 + int(player.grip_left * 80.0)
	if Engine.get_physics_frames() % interval == 0:
		for controller: XRController3D in [left_controller, right_controller]:
			controller.trigger_haptic_pulse("haptic", 0.0, 0.5, 0.03, 0.0)


## How far each finger is bent. The trigger bends the first finger and the grip the
## second. The thumb tucks in when it rests on a button or the stick.
func _read_fingers(controller: XRController3D) -> Vector3:
	var is_thumb_down := false
	for place: String in ["ax_touch", "by_touch", "primary_touch"]:
		is_thumb_down = is_thumb_down or controller.is_button_pressed(place)
	var thumb := 1.0 if is_thumb_down else 0.0
	return Vector3(controller.get_float("trigger"), controller.get_float("grip"), thumb)


## The details are only for the desktop window.
func _update_labels() -> void:
	message_label.text = _match.get_message()
	if _use_xr:
		return
	var layout := (
		"Bloxro v%s\n%.1f m/s\nheight %.1f m\ngrip %d%%"
		+ "\nhealth %d\nnoise %d m\nround %d, score %d"
	)
	var stats := layout % [
		ProjectSettings.get_setting("application/config/version", "?"),
		player.get_travel_speed(),
		player.global_position.y,
		roundi(player.grip_left * 100.0),
		player.health.life,
		roundi(player.noise),
		_match.round_number,
		_match.scores.get(player, 0),
	]
	screen_label.text = (
		_vr_problem
		+ stats
		+ "\n\nMouse: look   W: run   Space: push down with both hands"
		+ "\nLeft / right mouse: reach that hand forward"
		+ "\nShift: grip   R: next round   F: torch   Esc: free the mouse"
	)
