class_name LevelMap
extends RefCounted
## One map: everything in it, and what the bots and the match need to know about
## it. GreyboxLevel shows one at a time.

## Holds the map's nodes. It is out of the scene while another map is in use.
var root := Node3D.new()
## Every solid box except the outer walls, for the bots to plan with.
var boxes: Array[AABB] = []
## Good places to run to: tunnels, back rooms and tower tops.
var escape_spots: Array[Vector3] = []
var lamps: Array[FailingLamp] = []
## Nobody can stand on top of anything, so bots needn't try to climb.
var is_flat := false
## Only in the backrooms.
var backrooms: Backrooms = null

var small_grid := AStarGrid2D.new()
var big_grid := AStarGrid2D.new()

## Where players start each round. The host is first.
var player_starts: Array[Vector3] = []
var bot_starts: Array[Vector3] = []
var brute_start := Vector3.ZERO
var scrap_spots: Array[Vector3] = []
