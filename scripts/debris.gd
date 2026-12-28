class_name Debris
extends Node3D
## Bolts, plates and springs that fly apart when a robot is destroyed.

const PIECES := 14
const LIFETIME := 2.5

var _parts: Array[MeshInstance3D] = []
var _speeds: Array[Vector3] = []
var _age := 0.0


static func burst(parent: Node, at: Vector3, color: Color) -> void:
	var debris := Debris.new()
	debris.position = at
	parent.add_child(debris)
	debris.build(color)


func build(color: Color) -> void:
	for i in PIECES:
		var mesh := BoxMesh.new()
		mesh.size = Vector3(0.05, 0.05, 0.16) if i % 2 == 0 else Vector3(0.14, 0.1, 0.03)
		var material := StandardMaterial3D.new()
		material.albedo_color = color if i % 3 == 0 else MonkeyAvatar.METAL
		var part := MeshInstance3D.new()
		part.mesh = mesh
		part.material_override = material
		add_child(part)
		_parts.append(part)
		_speeds.append(Vector3(randf_range(-3, 3), randf_range(1, 5), randf_range(-3, 3)))


func _process(delta: float) -> void:
	_age += delta
	if _age > LIFETIME:
		queue_free()
		return
	for i in _parts.size():
		_speeds[i] += Vector3.DOWN * 9.8 * delta
		_parts[i].position += _speeds[i] * delta
		_parts[i].rotate_x(6.0 * delta)
		_parts[i].scale = Vector3.ONE * (1.0 - _age / LIFETIME * 0.9)
