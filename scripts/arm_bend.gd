class_name ArmBend
extends RefCounted
## Finds where an elbow goes. The upper arm and forearm have fixed lengths, so the
## elbow bends more as the hand comes closer. An arm that is asked to reach further
## than it can is stretched evenly.

## Real lengths, in metres, for someone of normal size.
const UPPER := 0.42
const LOWER := 0.44


## `outward` points away from the body, and `backward` behind it.
static func find_elbow(
	shoulder: Vector3, wrist: Vector3, outward: Vector3, backward: Vector3, size: float
) -> Vector3:
	var upper := UPPER * size
	var lower := LOWER * size
	var gap := shoulder.distance_to(wrist)
	if gap < 0.001:
		return shoulder + outward * upper
	var along := shoulder.direction_to(wrist)
	if gap >= (upper + lower) * 0.999:
		return shoulder + along * gap * upper / (upper + lower)
	# Two circles, around the shoulder and the wrist, cross at the elbow.
	var reach := (upper * upper - lower * lower + gap * gap) / (2.0 * gap)
	reach = clampf(reach, -upper, upper)
	var bend := sqrt(maxf(upper * upper - reach * reach, 0.0))
	# Elbows point out and back, and hang down when the hand is raised.
	var way := outward * 0.75 + backward * 0.6 + Vector3.DOWN * 0.6 * maxf(along.y, 0.0)
	way -= along * way.dot(along)
	if way.length() < 0.01:
		way = backward - along * backward.dot(along)
	return shoulder + along * reach + way.normalized() * bend
