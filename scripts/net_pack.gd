class_name NetPack
extends RefCounted
## Turns poses and positions into short lists of numbers and back. Anything
## received comes from someone else's headset, so it is checked before use.

const FURTHEST := 200.0


static func pack_vector(value: Vector3) -> Array:
	return [snappedf(value.x, 0.001), snappedf(value.y, 0.001), snappedf(value.z, 0.001)]


## Returns `fallback` if the data isn't a sensible position.
static func read_vector(data: Variant, fallback := Vector3.ZERO) -> Vector3:
	if not _is_numbers(data, 3):
		return fallback
	return Vector3(data[0], data[1], data[2])


## A head, two hands, the surfaces that the hands are on, and their fingers.
static func pack_pose(avatar: MonkeyAvatar) -> Array:
	var turn := avatar.head_pose.basis.get_rotation_quaternion()
	var packed := pack_vector(avatar.head_pose.origin)
	for part: float in [turn.x, turn.y, turn.z, turn.w]:
		packed.append(snappedf(part, 0.001))
	packed.append_array(pack_vector(avatar.left_hand - avatar.head_pose.origin))
	packed.append_array(pack_vector(avatar.right_hand - avatar.head_pose.origin))
	packed.append_array(pack_vector(avatar.left_normal))
	packed.append_array(pack_vector(avatar.right_normal))
	for fingers: Vector3 in [avatar.left_fingers, avatar.right_fingers]:
		for bend: float in [fingers.x, fingers.y, fingers.z]:
			packed.append(snappedf(bend, 0.1))
	return packed


static func is_pose(data: Variant) -> bool:
	return _is_numbers(data, 25)


static func read_head(data: Array) -> Transform3D:
	var turn := Quaternion(data[3], data[4], data[5], data[6])
	if turn.length() < 0.5:
		turn = Quaternion.IDENTITY
	return Transform3D(Basis(turn.normalized()), Vector3(data[0], data[1], data[2]))


## Hands are sent compared with the head. Nobody's arms are longer than this.
static func read_hand(data: Array, start: int, longest: float) -> Vector3:
	return Vector3(data[start], data[start + 1], data[start + 2]).limit_length(longest)


static func read_normal(data: Array, start: int) -> Vector3:
	return Vector3(data[start], data[start + 1], data[start + 2]).normalized()


static func read_fingers(data: Array, start: int) -> Vector3:
	var bends := Vector3(data[start], data[start + 1], data[start + 2])
	return bends.clamp(Vector3.ZERO, Vector3.ONE)


static func read_int(data: Variant, fallback := 0) -> int:
	return int(data) if _is_number(data) else fallback


static func read_float(data: Variant, lowest: float, highest: float) -> float:
	return clampf(data, lowest, highest) if _is_number(data) else lowest


static func _is_number(data: Variant) -> bool:
	return (data is float or data is int) and is_finite(data)


static func _is_numbers(data: Variant, count: int) -> bool:
	if not data is Array or data.size() != count:
		return false
	for item: Variant in data:
		if not _is_number(item) or absf(item) > FURTHEST:
			return false
	return true
