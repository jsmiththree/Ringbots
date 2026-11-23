extends RefCounted

## Stand-in ranged shot. A real arm part fills these fields later.
## range_meters is measured from the attacker's center along the aim.
## scope_degrees is the aiming cone. The source names this Scope and gives no angle.
## The shot itself is a line. The first body on that line is the one it meets, including an ally.
class Mark extends RefCounted:
	var end: Vector3 = Vector3.ZERO
	var body_index: int = -1


var range_meters: float = 8.0
var scope_degrees: float = 30.0
var startup_frames: int = 2
var active_frames: int = 8
var wind_down_frames: int = 8


static func mark(origin: Vector3, aim_yaw: float, reach: float, centers: PackedVector3Array, radii: PackedFloat32Array, skip: int) -> Mark:
	var result: Mark = Mark.new()
	var flat_origin: Vector3 = origin
	flat_origin.y = 0.0
	var yaw: float = deg_to_rad(aim_yaw)
	var direction: Vector3 = Vector3(sin(yaw), 0.0, cos(yaw))
	var best: float = reach
	var chosen: int = -1
	for index: int in centers.size():
		if index == skip:
			continue
		var center: Vector3 = centers[index]
		center.y = 0.0
		var radius: float = radii[index]
		var offset: Vector3 = center - flat_origin
		var along: float = offset.dot(direction)
		var lateral_sq: float = offset.length_squared() - along * along
		if lateral_sq < 0.0:
			lateral_sq = 0.0
		var radius_sq: float = radius * radius
		if lateral_sq > radius_sq:
			continue
		var half_chord: float = sqrt(radius_sq - lateral_sq)
		var entry: float = along - half_chord
		if entry > reach:
			continue
		if along + half_chord < 0.0:
			continue
		if entry < 0.0:
			entry = 0.0
		if entry < best - 0.0001:
			best = entry
			chosen = index
	result.end = flat_origin + direction * best
	result.body_index = chosen
	return result
