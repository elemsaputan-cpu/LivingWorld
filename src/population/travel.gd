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
		# Between settlements the road graph leads the whole way, over bridges.
		path.append_array(world.roads.route(Vector3(start.x, y, start_street), Vector3(goal.x, float(t["elevation"]), goal_street)))
	path.append(Vector3(goal.x, float(t["elevation"]), goal_street))
	# Grid streets stop at the river, so a route that would wade uses the road graph.
	if from["settlement"] == to["settlement"] and _wades(world, path):
		var near := Vector3(start.x, y, start_street)
		var far := Vector3(goal.x, y, goal_street)
		path = PackedVector3Array([indoor_point(from), door_point(from), near])
		path.append_array(world.roads.route(near, far))
		path.append(far)
	path.append(goal)
	path.append(indoor_point(to))
	return path


## True when part of a path is over water with no road or bridge under it.
static func _wades(world: Node3D, path: PackedVector3Array) -> bool:
	for i in path.size() - 1:
		var steps := maxi(1, ceili(path[i].distance_to(path[i + 1]) / 12.0))
		for step in steps + 1:
			var at := path[i].lerp(path[i + 1], float(step) / steps)
			var p := Vector2(at.x, at.z)
			if world.data.river_distance(p) < 50.0 and world.data.road_clearance(p) > 1.0:
				return true
	return false


## Distance from the start to each point, so positions can be found quickly.
static func distances(path: PackedVector3Array) -> PackedFloat32Array:
	var total := PackedFloat32Array()
	var sum := 0.0
	for i in path.size():
		if i > 0:
			sum += path[i - 1].distance_to(path[i])
		total.append(sum)
	return total


static func point_at(path: PackedVector3Array, total: PackedFloat32Array, fraction: float) -> Vector3:
	if path.is_empty():
		return Vector3.ZERO
	var wanted := total[total.size() - 1] * clampf(fraction, 0.0, 1.0)
	var i := total.bsearch(wanted)
	if i <= 0:
		return path[0]
	if i >= path.size():
		return path[path.size() - 1]
	var span := total[i] - total[i - 1]
	return path[i - 1].lerp(path[i], (wanted - total[i - 1]) / span if span > 0.0 else 0.0)


static func _street_z(world: Node3D, s: Dictionary, door: Vector3, side: int) -> float:
	var block := float(world.data.types[s["type"]]["block"])
	var center: Vector2 = s["center"]
	var line := (door.z - center.y) / block
	return center.y + (ceilf(line) if side > 0 else floorf(line)) * block
