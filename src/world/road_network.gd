extends RefCounted
## Navigation graph over every road and street, joined wherever they cross.

const WorldData := preload("res://src/world/world_data.gd")

var junctions := 0
var _astar := AStar3D.new()
var _ids := {}


func build(segments: Array) -> void:
	var cells := {}
	for index in segments.size():
		var seg: Dictionary = segments[index]
		if seg["kind"] == "street":
			continue
		for end in [seg["a"], seg["b"]]:
			var cell := WorldData.chunk_key(Vector2(end.x, end.z))
			if not cells.has(cell):
				cells[cell] = {}
			cells[cell][index] = true
	var cuts := {}
	for index in segments.size():
		var street: Dictionary = segments[index]
		if street["kind"] != "street":
			continue
		var a: Vector3 = street["a"]
		var b: Vector3 = street["b"]
		var near := {}
		for end in [a, b]:
			near.merge(cells.get(WorldData.chunk_key(Vector2(end.x, end.z)), {}))
		for other in near:
			var c: Vector3 = segments[other]["a"]
			var d: Vector3 = segments[other]["b"]
			var hit: Variant = Geometry2D.segment_intersects_segment(
				Vector2(a.x, a.z), Vector2(b.x, b.z), Vector2(c.x, c.z), Vector2(d.x, d.z))
			if hit == null:
				continue
			var point := Vector3(hit.x, a.y, hit.y)
			for cut in [index, other]:
				if not cuts.has(cut):
					cuts[cut] = []
				cuts[cut].append(point)
			junctions += 1
	for index in segments.size():
		var seg: Dictionary = segments[index]
		var start: Vector3 = seg["a"]
		var chain: Array = cuts.get(index, []).duplicate()
		chain.sort_custom(func(p: Vector3, q: Vector3) -> bool: return start.distance_squared_to(p) < start.distance_squared_to(q))
		chain.append(seg["b"])
		var previous := _point(start)
		for at in chain:
			var next := _point(at)
			if next != previous:
				_astar.connect_points(previous, next)
			previous = next


func route(from: Vector3, to: Vector3) -> PackedVector3Array:
	if _ids.is_empty():
		return PackedVector3Array()
	return _astar.get_point_path(_astar.get_closest_point(from), _astar.get_closest_point(to))


func _point(at: Vector3) -> int:
	var key := Vector2i(roundi(at.x), roundi(at.z))
	if not _ids.has(key):
		var id := _ids.size()
		_ids[key] = id
		_astar.add_point(id, at)
	return _ids[key]
