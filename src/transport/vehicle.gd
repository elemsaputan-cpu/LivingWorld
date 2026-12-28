extends RefCounted
## An owned vehicle. It exists as data whether or not it is on screen.

const FIELDS := ["id", "type", "owner", "fuel", "condition", "x", "y", "z", "yaw", "registered_until", "at", "busy_until", "user"]

var id := ""
var type := "scooter"
## "player" or a household id
var owner := ""
var fuel := 0.0
var condition := 100.0
var x := 0.0
var y := 0.0
var z := 0.0
var yaw := 0.0
## last game day the registration covers
var registered_until := 30
## building where a household vehicle is parked; "" means at home
var at := ""
var busy_until := 0
var user := ""


func position() -> Vector3:
	return Vector3(x, y, z)


func place(at: Vector3) -> void:
	x = at.x
	y = at.y
	z = at.z


func to_data() -> Dictionary:
	var data := {}
	for field in FIELDS:
		data[field] = get(field)
	return data


func apply_data(data: Dictionary) -> void:
	for field in FIELDS:
		var value: Variant = data.get(field)
		var current: Variant = get(field)
		if current is int and value is float:
			set(field, int(value))
		elif typeof(value) == typeof(current):
			set(field, value)
