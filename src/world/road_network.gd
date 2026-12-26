extends RefCounted
## Navigation graph over every road and street. Used for directions now, NPCs later.

var _astar := AStar3D.new()
var _ids := {}


func build(segments: Array) -> void:
	for seg in segments:
		var a := _point(seg["a"])
		var b := _point(seg["b"])
		if a != b:
			_astar.connect_points(a, b)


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
