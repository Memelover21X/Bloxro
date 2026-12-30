class_name Updater
extends Node
## Gets new versions of the game from GitHub, and puts them in this project's own
## folder. It works while the game is run from Godot, not in an exported app.
##
## It only downloads when the player asks, checks everything before changing
## anything, and only touches the files that are listed in files.txt.

signal status_changed(text: String)
## The new version is in place, and starts the next time the game is run.
signal installed(version: int)

const REPOSITORY := "Memelover21X/Bloxro"
## Where new versions appear. The one with the highest version is used.
const BRANCHES: Array[String] = ["claude/blissful-pascal-9qxcxe", "main"]
const DOWNLOAD := "user://update.zip"
const FILE_LIST := "files.txt"
const PROJECT_FILE := "project.godot"
const FOLDERS: Array[String] = ["scripts", "scenes", "tests", "tools"]
const LOOSE_FILES: Array[String] = [
	"project.godot", "export_presets.cfg", "README.md", "files.txt"
]
const FILE_TYPES: Array[String] = [
	"gd", "tscn", "tres", "godot", "cfg", "md", "txt", "sh", "png", "jpg", "ogg", "wav",
	"glb", "ttf", "otf"
]
const MOST_FILES := 2000
const BIGGEST_DOWNLOAD := 200 * 1024 * 1024
const TIMEOUT := 60.0

## Where the game's files are. Tests use a copy.
var root := "res://"
## The newest version found, or 0 if it hasn't been looked for.
var newest := 0

var _branch := ""
var _is_busy := false
var _http := HTTPRequest.new()


func _ready() -> void:
	_http.use_threads = true
	_http.timeout = TIMEOUT
	_http.body_size_limit = BIGGEST_DOWNLOAD
	add_child(_http)


func has_update() -> bool:
	return newest > get_current()


func get_current() -> int:
	return NetConfig.get_version().to_int()


## Looks for a newer version, without downloading it.
func check() -> void:
	if _is_busy:
		return
	if not OS.has_feature("editor"):
		status_changed.emit("Updates only work when\nthe game is run from Godot")
		return
	_is_busy = true
	status_changed.emit("Looking for updates...")
	newest = 0
	for branch in BRANCHES:
		var address := "https://raw.githubusercontent.com/%s/%s/%s" % [
			REPOSITORY, branch, PROJECT_FILE
		]
		var reply: PackedByteArray = await _fetch(address)
		var version := read_version(reply.get_string_from_utf8())
		if version > newest:
			newest = version
			_branch = branch
	_is_busy = false
	if newest == 0:
		status_changed.emit("Couldn't reach GitHub.\nPoke to try again")
	elif has_update():
		status_changed.emit("Version %d is ready!\nPoke to get it" % newest)
	else:
		status_changed.emit("You have the newest version")


## Downloads the newest version and installs it.
func update() -> void:
	if _is_busy or not has_update():
		return
	_is_busy = true
	status_changed.emit("Downloading version %d..." % newest)
	_http.download_file = DOWNLOAD
	var address := "https://codeload.github.com/%s/zip/refs/heads/%s" % [REPOSITORY, _branch]
	await _fetch(address)
	_http.download_file = ""
	var problem := install(DOWNLOAD)
	DirAccess.remove_absolute(DOWNLOAD)
	_is_busy = false
	if problem == "":
		status_changed.emit("Version %d is installed!" % newest)
		installed.emit(newest)
	else:
		status_changed.emit(problem + "\nNothing was changed")


## Finds the version number in the text of a project.godot file, or 0.
static func read_version(text: String) -> int:
	for line in text.split("\n"):
		if line.begins_with("config/version="):
			return line.get_slice("\"", 1).to_int()
	return 0


## True for the kinds of files and places that belong to the game.
static func is_game_file(path: String) -> bool:
	if path.contains("..") or path.contains("\\") or path.contains(":") or path.begins_with("/"):
		return false
	if not path.get_extension() in FILE_TYPES:
		return false
	return path in LOOSE_FILES or path.get_slice("/", 0) in FOLDERS and path.contains("/")


## Replaces the game's files with those in a zip from GitHub. Returns what went
## wrong, or an empty string.
func install(zip_path: String) -> String:
	var files := {}
	var problem := _read_zip(zip_path, files)
	if problem != "":
		return problem
	var old_list := _read_list(FileAccess.get_file_as_bytes(root + FILE_LIST))
	var backup := {}
	for path: String in files:
		if FileAccess.file_exists(root + path):
			backup[path] = FileAccess.get_file_as_bytes(root + path)
	if not _write_all(files):
		_write_all(backup)
		for path: String in files:
			if not backup.has(path):
				DirAccess.remove_absolute(root + path)
		return "Godot didn't let the game\nchange its own files"
	# Files that the new version no longer has could clash with it.
	for path in old_list:
		if not files.has(path) and is_game_file(path):
			DirAccess.remove_absolute(root + path)
			if FileAccess.file_exists(root + path + ".uid"):
				DirAccess.remove_absolute(root + path + ".uid")
	return ""


## Fills `files` with everything to install, after checking that it's all there.
func _read_zip(zip_path: String, files: Dictionary) -> String:
	var zip := ZIPReader.new()
	if zip.open(zip_path) != OK:
		return "The download didn't work"
	var names := zip.get_files()
	if names.is_empty() or names.size() > MOST_FILES:
		zip.close()
		return "The download looks wrong"
	# GitHub puts everything inside one folder.
	var folder := names[0].get_slice("/", 0) + "/"
	var problem := ""
	for path in _read_list(zip.read_file(folder + FILE_LIST)):
		if not is_game_file(path) or not names.has(folder + path):
			problem = "The download looks wrong"
			break
		files[path] = zip.read_file(folder + path)
	zip.close()
	if problem == "" and not files.has(PROJECT_FILE):
		problem = "The download looks wrong"
	if problem == "":
		var project: PackedByteArray = files[PROJECT_FILE]
		if read_version(project.get_string_from_utf8()) <= get_current():
			problem = "GitHub isn't ready yet.\nTry again in 5 minutes"
	return problem


## The project file goes last, so that a half-finished update still says that it
## is the old version.
func _write_all(files: Dictionary) -> bool:
	for path: String in files:
		if path != PROJECT_FILE and not _write(path, files[path]):
			return false
	return not files.has(PROJECT_FILE) or _write(PROJECT_FILE, files[PROJECT_FILE])


func _write(path: String, content: PackedByteArray) -> bool:
	DirAccess.make_dir_recursive_absolute((root + path).get_base_dir())
	var file := FileAccess.open(root + path, FileAccess.WRITE)
	if file == null:
		return false
	file.store_buffer(content)
	var is_written := file.get_error() == OK
	file.close()
	return is_written


static func _read_list(content: PackedByteArray) -> PackedStringArray:
	return content.get_string_from_utf8().replace("\r", "").split("\n", false)


## Returns what a web address says, or nothing if that didn't work.
func _fetch(address: String) -> PackedByteArray:
	if _http.request(address) != OK:
		return PackedByteArray()
	var reply: Array = await _http.request_completed
	var is_good: bool = reply[0] == HTTPRequest.RESULT_SUCCESS and reply[1] == 200
	return reply[3] if is_good else PackedByteArray()
