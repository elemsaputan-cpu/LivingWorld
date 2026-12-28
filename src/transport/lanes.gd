extends RefCounted
## Keeps drawn vehicles to the right of the road and apart from one another.

const OFFSET := 2.2

static var _frame := -1
static var _placed: Array = []


static func side(heading: Vector3) -> Vector3:
	return Vector3(-heading.z, 0.0, heading.x) * OFFSET


## Returns where to draw a vehicle. A follower is held back behind the one ahead.
static func place(at: Vector3, heading: Vector3, length: float) -> Vector3:
	if Engine.get_process_frames() != _frame:
		_frame = Engine.get_process_frames()
		_placed.clear()
	var spot := at + side(heading)
	for attempt in 6:
		var blocked := false
		for other in _placed:
			var same_way: bool = other[1].dot(heading) > 0.5
			if same_way and other[0].distance_to(spot) < (length + float(other[2])) * 0.5 + 1.0:
				blocked = true
				break
		if not blocked:
			break
		spot -= heading * 3.0
	_placed.append([spot, heading, length])
	return spot


static func forget() -> void:
	_placed.clear()
