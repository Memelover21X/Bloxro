class_name Health
extends RefCounted
## Armour plates, shared by the player and the bots. Losing the last one kills.

const MAX_PLATES := 3
const HEAL_DELAY := 8.0

var plates := MAX_PLATES
## While above zero, nothing can hurt or target this character.
var safe_time := 0.0

var _since_hit := 0.0


func tick(delta: float) -> void:
	safe_time = maxf(safe_time - delta, 0.0)
	_since_hit += delta
	if plates > 0 and plates < MAX_PLATES and _since_hit >= HEAL_DELAY:
		plates += 1
		_since_hit = 0.0


func lose(count: int) -> void:
	plates = maxi(plates - count, 0)
	_since_hit = 0.0


func restore(safe_seconds: float) -> void:
	plates = MAX_PLATES
	safe_time = safe_seconds
