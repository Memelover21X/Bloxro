class_name VoiceMeter
extends Node
## Measures how loudly the player is talking, so that the brute can hear them.
## Only the volume is read. Nothing is recorded, saved or sent anywhere.

const BUS := "VoiceMeter"
const SILENT_BUS := "VoiceMeterSilent"
## Quieter than this is treated as background noise, in decibels.
const QUIET_DB := -32.0
const LOUD_DB := -8.0

var _microphone := AudioStreamPlayer.new()


func _ready() -> void:
	# The voice goes through a bus that is measured, into one that is muted.
	_add_bus(SILENT_BUS, "Master")
	AudioServer.set_bus_mute(AudioServer.get_bus_index(SILENT_BUS), true)
	_add_bus(BUS, SILENT_BUS)
	_microphone.stream = AudioStreamMicrophone.new()
	_microphone.bus = BUS
	add_child(_microphone)
	if OS.has_feature("android") and not OS.request_permission("RECORD_AUDIO"):
		get_tree().on_request_permissions_result.connect(_on_permission_result)
	else:
		_microphone.play()


## From 0 for silence to 1 for shouting.
func get_loudness() -> float:
	if not _microphone.playing:
		return 0.0
	var bus := AudioServer.get_bus_index(BUS)
	var volume := AudioServer.get_bus_peak_volume_left_db(bus, 0)
	return clampf(inverse_lerp(QUIET_DB, LOUD_DB, volume), 0.0, 1.0)


func _add_bus(bus_name: String, send_to: String) -> void:
	if AudioServer.get_bus_index(bus_name) >= 0:
		return  # Still there from last time.
	var index := AudioServer.bus_count
	AudioServer.add_bus(index)
	AudioServer.set_bus_name(index, bus_name)
	AudioServer.set_bus_send(index, send_to)


func _on_permission_result(permission: String, granted: bool) -> void:
	if granted and permission.ends_with("RECORD_AUDIO"):
		_microphone.play()
