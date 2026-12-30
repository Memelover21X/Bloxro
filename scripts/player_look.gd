class_name PlayerLook
extends RefCounted
## The colours of a monkey's fur and face. They are kept, and sent to other
## players, as 12 hexadecimal digits. Players never have to see those.

## What players and bots get until they choose, in order of their numbers.
const PLAYER_FURS: Array[Color] = [
	Color(0.16, 0.5, 0.53), Color(0.75, 0.1, 0.1), Color(0.12, 0.25, 0.8), Color(0.15, 0.6, 0.2),
	Color(0.9, 0.4, 0.6), Color(0.85, 0.85, 0.85), Color(0.45, 0.28, 0.15), Color(0.6, 0.85, 0.1)
]
const LENGTH := 12
const GREY_FACE := Color(0.62, 0.62, 0.62)
## Where each colour's name starts around the rainbow, from 0 to 1.
const HUE_NAMES := {
	0.0: "Red", 0.035: "Orange", 0.12: "Yellow", 0.2: "Lime", 0.28: "Green", 0.45: "Teal",
	0.55: "Blue", 0.7: "Purple", 0.83: "Pink", 0.96: "Red",
}


static func pack(fur: Color, face: Color) -> String:
	return fur.to_html(false) + face.to_html(false)


## Checks something that came from a file or another headset.
static func is_valid(look: Variant) -> bool:
	if not look is String or look.length() != LENGTH:
		return false
	return Color.html_is_valid(look.substr(0, 6)) and Color.html_is_valid(look.substr(6, 6))


static func get_fur(look: String) -> Color:
	return Color.html(look.substr(0, 6))


static func get_face(look: String) -> Color:
	return Color.html(look.substr(6, 6))


## A face that suits some fur: grey, or a lighter grey on grey fur.
static func match_face(fur: Color) -> Color:
	var is_too_close := fur.s < 0.16 and absf(fur.v - GREY_FACE.v) < 0.2
	return GREY_FACE.lightened(0.6) if is_too_close else GREY_FACE


static func get_default(player_id: int) -> String:
	var fur := PLAYER_FURS[(player_id - 1) % PLAYER_FURS.size()]
	return pack(fur, match_face(fur))


## The everyday name of a colour, for telling players apart.
static func describe(color: Color) -> String:
	if color.v < 0.18:
		return "Black"
	if color.s < 0.16:
		return "White" if color.v > 0.72 else "Grey"
	if color.h > 0.02 and color.h < 0.12 and color.v < 0.62:
		return "Brown"
	var found := "Red"
	for start: float in HUE_NAMES:
		if color.h >= start:
			found = HUE_NAMES[start]
	return found
