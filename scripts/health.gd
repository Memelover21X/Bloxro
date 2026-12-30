class_name Health
extends RefCounted
## How much a player or bot can take. Each hit opens wounds in their flesh, and
## losing the last of it kills them.

const MAX_LIFE := 3
const HEAL_DELAY := 8.0
## Someone who hurt or shoved you this recently gets credit if you die.
const BLAME_SECONDS := 8.0
## Hitting a surface this fast, in m/s, hurts. A drop of 7 m does it.
const HARD_LANDING := 9.2
## And this hurts twice as much: a drop of 12 m.
const DEADLY_LANDING := 12.0
## Someone who was thrown has no control, so it takes much less.
const THROWN_LANDING := 6.0

var life := MAX_LIFE
var can_heal := true
## While above zero, nothing can hurt or target this character.
var safe_time := 0.0
## While above zero, fists can't hit this character again.
var stagger := 0.0

var _since_hit := 0.0
var _attacker: Node3D = null
var _blame_time := 0.0


func tick(delta: float) -> void:
	safe_time = maxf(safe_time - delta, 0.0)
	stagger = maxf(stagger - delta, 0.0)
	_blame_time = maxf(_blame_time - delta, 0.0)
	_since_hit += delta
	if can_heal and life > 0 and life < MAX_LIFE and _since_hit >= HEAL_DELAY:
		life += 1
		_since_hit = 0.0


## How much life is lost by hitting a surface at `speed`.
static func get_impact_damage(speed: float, was_thrown: bool) -> int:
	if speed >= DEADLY_LANDING:
		return 2
	return 1 if speed >= (THROWN_LANDING if was_thrown else HARD_LANDING) else 0


func lose(count: int) -> void:
	life = maxi(life - count, 0)
	_since_hit = 0.0


## The brute never takes the credit from whoever pushed someone into its hands.
func blame(attacker: Node3D) -> void:
	if attacker != null and attacker.size > 1.5:
		return
	_attacker = attacker
	_blame_time = BLAME_SECONDS


## Drops someone who has left the game.
func forget(attacker: Node3D) -> void:
	if _attacker == attacker:
		_attacker = null


## Whoever should get the credit for a death right now, or null.
func get_killer() -> Node3D:
	return _attacker if _blame_time > 0.0 else null


func restore(safe_seconds: float) -> void:
	life = MAX_LIFE
	safe_time = safe_seconds
	stagger = 0.0
	can_heal = true
	_blame_time = 0.0
