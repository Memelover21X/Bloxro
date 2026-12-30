class_name ComputerFont
extends RefCounted
## The typeface on the computers: Outfit, by the Outfit Project Authors. It is
## kept as text, in base64, so that the updater can bring it along.

const FILE := "res://scenes/computer_font.txt"

static var _font: FontFile = null


## Returns null, for Godot's usual typeface, if the file can't be read.
static func get_font() -> FontFile:
	if _font == null:
		var text := FileAccess.get_file_as_string(FILE).replace("\n", "").replace("\r", "")
		if text == "":
			return null
		_font = FontFile.new()
		_font.data = Marshalls.base64_to_raw(text)
	return _font
