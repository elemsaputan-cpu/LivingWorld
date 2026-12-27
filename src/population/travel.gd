extends RefCounted
## Door-to-door routes along the street grid and between settlements.
## Time is in game minutes; on screen a minute is two seconds.

const WALK_PER_MINUTE := 5.0
const RIDE_PER_MINUTE := 30.0
const WALK_LIMIT := 180.0


static func indoor_point(record: Dictionary) -> Vector3:
	return record["position"]


static func door_point(record: Dictionary) -> Vector3:
	var at: Vector3 = record["position"]
	return at + Vector3(0, 0, float(record["door"]) * (record["size"].z * 0.5 + 1.2))


static func ride(length: float) -> bool:
	return length > WALK_LIMIT


static func minutes(length: float) -> int:
	return maxi(1, ceili(length / (RIDE_PER_MINUTE if ride(length) else WALK_PER_MINUTE)))


static func estimate(from: Dictionary, to: Dictionary) -> float:
	var a: Vector3 = from["position"]
	var b: Vector3 = to["position"]
	return absf(a.x - b.x) + absf(a.z - b.z)


static func length_of(path: PackedVector3Array) -> float:
	var total := 0.0
	for i in path.size() - 1:
		total += path[i].distance_to(path[i + 1])
	return total


static func point_along(path: PackedVector3Array, fraction: float) -> Vector3:
	if path.is_empty():
		return Vector3.ZERO
	var left := length_of(path) * clampf(fraction, 0.0, 1.0)
	for i in path.size() - 1:
		var step := path[i].distance_to(path[i + 1])
		if left <= step and step > 0.0:
			return path[i].lerp(path[i + 1], left / step)
		left -= step
	return path[path.size() - 1]


## Leaves by the door, follows street lines and enters the destination door.
static func build(world: Node3D, from: Dictionary, to: Dictionary) -> PackedVector3Array:
	var path := PackedVector3Array([indoor_point(from), door_point(from)])
	var start: Vector3 = door_point(from)
	var goal: Vector3 = door_point(to)
	var s: Dictionary = world.data.settlement(from["settlement"])
	var t: Dictionary = world.data.settlement(to["settlement"])
	var start_street := _street_z(world, s, start, int(from["door"]))
	var goal_street := _street_z(world, t, goal, int(to["door"]))
	var y: float = s["elevation"]
	path.append(Vector3(start.x, y, start_street))
	if from["settlement"] == to["settlement"]:
		if not is_equal_approx(start_street, goal_street):
			var block := float(world.data.types[s["type"]]["block"])
			var center: Vector2 = s["center"]
			var cross := center.x + roundf((start.x - center.x) / block) * block
			path.append(Vector3(cross, y, start_street))
			path.append(Vector3(cross, y, goal_street))
	else:
		var from_center: Vector2 = s["center"]
		var to_center: Vector2 = t["center"]
		var a := Vector3(from_center.x, y, from_center.y)
		var b := Vector3(to_center.x, float(t["elevation"]), to_center.y)
		path.append(Vector3(a.x, y, start_street))
		path.append_array(world.roads.route(a, b))
		path.append(Vector3(b.x, b.y, goal_street))
	path.append(Vector3(goal.x, float(t["elevation"]), goal_street))
	path.append(goal)
	path.append(indoor_point(to))
	return path


static func _street_z(world: Node3D, s: Dictionary, door: Vector3, side: int) -> float:
	var block := float(world.data.types[s["type"]]["block"])
	var center: Vector2 = s["center"]
	var line := (door.z - center.y) / block
	return center.y + (ceilf(line) if side > 0 else floorf(line)) * block
