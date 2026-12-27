extends RefCounted
## World definition and terrain heights. Pure data: no scene nodes.

const CHUNK_SIZE := 128.0
const HALF_SIZE := 4096.0
const PAD_BLEND := 200.0
const ROAD_STEP := 16.0
const MAX_GRADE := 0.12
const ROAD_WIDTHS := {"highway": 14.0, "local": 9.0}

var world_seed := 0
var spawn_id := ""
var types := {}
var settlements: Array = []
var river := PackedVector2Array()
var segments: Array = []
var coast_x := -3350.0
var _mountain_center := Vector2.ZERO
var _mountain_height := 0.0
var _noise := FastNoiseLite.new()
var _road_grid := {}
var _segment_grid := {}


func load_file(path: String) -> bool:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not parsed is Dictionary:
		push_error("World file missing or invalid: " + path)
		return false
	world_seed = int(parsed["seed"])
	spawn_id = str(parsed["spawn"])
	types = parsed["types"]
	coast_x = float(parsed["coast_x"])
	_mountain_center = Vector2(float(parsed["mountain"]["x"]), float(parsed["mountain"]["z"]))
	_mountain_height = float(parsed["mountain"]["height"])
	_noise.seed = world_seed
	_noise.frequency = 0.0017
	for point in parsed["river"]:
		river.append(Vector2(float(point[0]), float(point[1])))
	for entry in parsed["settlements"]:
		entry["center"] = Vector2(float(entry["x"]), float(entry["z"]))
		entry["radius"] = float(entry["radius"])
		entry["elevation"] = float(entry["elevation"])
		settlements.append(entry)
	for road in parsed["roads"]:
		_add_road(road)
	return true


func settlement(id: String) -> Dictionary:
	for s in settlements:
		if s["id"] == id:
			return s
	return {}


## The settlement whose area contains p (with margin), or an empty dictionary.
func settlement_at(p: Vector2, margin: float = 0.0) -> Dictionary:
	for s in settlements:
		var center: Vector2 = s["center"]
		if p.distance_to(center) <= float(s["radius"]) + margin:
			return s
	return {}


static func chunk_key(p: Vector2) -> Vector2i:
	return Vector2i(floori(p.x / CHUNK_SIZE), floori(p.y / CHUNK_SIZE))


func pad_height(p: Vector2) -> float:
	var inside := settlement_at(p)
	if not inside.is_empty():
		return inside["elevation"]
	var height := 7.0 + _noise.get_noise_2d(p.x, p.y) * 6.0
	var mountain := 1.0 - smoothstep(300.0, 1800.0, p.distance_to(_mountain_center))
	height += mountain * (_mountain_height + _noise.get_noise_2d(p.x * 4.0, p.y * 4.0) * 25.0)
	for s in settlements:
		var center: Vector2 = s["center"]
		var outside: float = p.distance_to(center) - float(s["radius"])
		if outside < PAD_BLEND:
			height = lerpf(height, s["elevation"], 1.0 - smoothstep(0.0, PAD_BLEND, outside))
	return height


func river_distance(p: Vector2) -> float:
	var best := INF
	for i in river.size() - 1:
		var near := Geometry2D.get_closest_point_to_segment(p, river[i], river[i + 1])
		best = minf(best, p.distance_to(near))
	return best


## Distance from p to the nearest highway or local road edge (streets excluded).
func road_clearance(p: Vector2) -> float:
	var best := INF
	for index in _road_grid.get(chunk_key(p), []):
		var seg: Dictionary = segments[index]
		var a: Vector3 = seg["a"]
		var b: Vector3 = seg["b"]
		var near := Geometry2D.get_closest_point_to_segment(p, Vector2(a.x, a.z), Vector2(b.x, b.z))
		best = minf(best, p.distance_to(near) - float(seg["width"]) * 0.5)
	return best


func height_at(x: float, z: float) -> float:
	var p := Vector2(x, z)
	var height := pad_height(p)
	if settlement_at(p).is_empty():
		var best := 26.0
		var road_height := height
		for index in _road_grid.get(chunk_key(p), []):
			var seg: Dictionary = segments[index]
			var a: Vector3 = seg["a"]
			var b: Vector3 = seg["b"]
			var start := Vector2(a.x, a.z)
			var end := Vector2(b.x, b.z)
			var near := Geometry2D.get_closest_point_to_segment(p, start, end)
			var gap: float = p.distance_to(near) - float(seg["width"]) * 0.5 - 4.0
			if gap < best:
				best = gap
				road_height = lerpf(a.y, b.y, start.distance_to(near) / maxf(start.distance_to(end), 0.01))
		height = lerpf(height, road_height, 1.0 - smoothstep(0.0, 26.0, best))
	var coast := coast_x + sin(z * 0.004) * 60.0
	height = lerpf(-8.0, height, smoothstep(coast - 60.0, coast + 160.0, x))
	var river_gap := river_distance(p)
	if river_gap < 90.0:
		height = lerpf(-4.0, height, smoothstep(22.0, 90.0, river_gap))
	return height


## Highways and local roads shape the terrain; streets lie on flat settlement pads.
func add_segment(a: Vector3, b: Vector3, width: float, kind: String) -> void:
	var index := segments.size()
	segments.append({"a": a, "b": b, "width": width, "kind": kind})
	var middle := (a + b) * 0.5
	var key := chunk_key(Vector2(middle.x, middle.z))
	if not _segment_grid.has(key):
		_segment_grid[key] = []
	_segment_grid[key].append(index)
	if kind == "street":
		return
	var reach := width * 0.5 + 40.0
	var low := chunk_key(Vector2(minf(a.x, b.x) - reach, minf(a.z, b.z) - reach))
	var high := chunk_key(Vector2(maxf(a.x, b.x) + reach, maxf(a.z, b.z) + reach))
	for cx in range(low.x, high.x + 1):
		for cz in range(low.y, high.y + 1):
			var cell := Vector2i(cx, cz)
			if not _road_grid.has(cell):
				_road_grid[cell] = []
			_road_grid[cell].append(index)


## Segments whose midpoint lies in this chunk, so each is drawn exactly once.
func segments_in_chunk(key: Vector2i) -> Array:
	return _segment_grid.get(key, [])


func _add_road(road: Dictionary) -> void:
	var corners: Array = [settlement(road["from"])["center"]]
	for via in road.get("via", []):
		corners.append(Vector2(float(via[0]), float(via[1])))
	corners.append(settlement(road["to"])["center"])
	var points := PackedVector2Array([corners[0]])
	for i in corners.size() - 1:
		var from: Vector2 = corners[i]
		var to: Vector2 = corners[i + 1]
		var steps := maxi(1, ceili(from.distance_to(to) / ROAD_STEP))
		for step in range(1, steps + 1):
			points.append(from.lerp(to, float(step) / steps))
	var heights := PackedFloat32Array()
	for point in points:
		heights.append(pad_height(point))
	for smoothing in 8:
		for i in range(1, heights.size() - 1):
			heights[i] = (heights[i - 1] + heights[i] + heights[i + 1]) / 3.0
	for i in points.size():
		var inside := settlement_at(points[i])
		if not inside.is_empty():
			heights[i] = inside["elevation"]
	_limit_grade(points, heights)
	var kind: String = road["kind"]
	for i in points.size() - 1:
		add_segment(
			Vector3(points[i].x, heights[i], points[i].y),
			Vector3(points[i + 1].x, heights[i + 1], points[i + 1].y),
			ROAD_WIDTHS[kind], kind)


## Keeps climbs drivable. Points inside settlements stay at their pad height.
func _limit_grade(points: PackedVector2Array, heights: PackedFloat32Array) -> void:
	var adjustable: Array[bool] = []
	for point in points:
		adjustable.append(settlement_at(point).is_empty())
	for sweep in 12:
		for i in range(1, points.size() - 1):
			if adjustable[i]:
				var rise := MAX_GRADE * points[i].distance_to(points[i - 1])
				heights[i] = clampf(heights[i], heights[i - 1] - rise, heights[i - 1] + rise)
		for i in range(points.size() - 2, 0, -1):
			if adjustable[i]:
				var rise := MAX_GRADE * points[i].distance_to(points[i + 1])
				heights[i] = clampf(heights[i], heights[i + 1] - rise, heights[i + 1] + rise)


## True when no highway or local road comes within distance of p.
func is_clear_of_roads(p: Vector2, distance: float) -> bool:
	for seg in segments:
		if seg["kind"] == "street":
			continue
		var a: Vector3 = seg["a"]
		var b: Vector3 = seg["b"]
		var near := Geometry2D.get_closest_point_to_segment(p, Vector2(a.x, a.z), Vector2(b.x, b.z))
		if p.distance_to(near) - float(seg["width"]) * 0.5 < distance:
			return false
	return true
