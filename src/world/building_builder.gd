extends RefCounted
## Draws a building record at a level of detail. LOD 0 buildings can be entered.

const MeshBuilder := preload("res://src/world/mesh_builder.gd")
const WALL := 0.3
const COLORS := {
	"house": Color(0.85, 0.72, 0.55), "farmhouse": Color(0.82, 0.76, 0.6),
	"apartment": Color(0.72, 0.56, 0.48), "shop": Color(0.42, 0.62, 0.72),
	"market": Color(0.85, 0.6, 0.3), "office": Color(0.5, 0.6, 0.72),
	"factory": Color(0.6, 0.6, 0.58), "warehouse": Color(0.5, 0.52, 0.5),
	"barn": Color(0.62, 0.25, 0.2), "school": Color(0.9, 0.8, 0.45),
	"clinic": Color(0.92, 0.94, 0.95), "town_hall": Color(0.8, 0.78, 0.7),
	"police": Color(0.16, 0.25, 0.55), "fire": Color(0.8, 0.12, 0.1), "hospital": Color(0.98, 0.98, 1.0),
}
const ROOF := Color(0.35, 0.2, 0.17)
const FLOOR := Color(0.55, 0.47, 0.38)
const GLASS := Color(0.16, 0.22, 0.3)
const WOOD := Color(0.45, 0.3, 0.18)


static func add(mesh: MeshBuilder, record: Dictionary, lod: int) -> void:
	var at: Vector3 = record["position"]
	var size: Vector3 = record["size"]
	var kind: String = record["kind"]
	if kind == "field":
		if lod < 2:
			for i in 6:
				var z := -size.z * 0.5 + size.z * (i + 0.5) / 6.0
				mesh.box(at + Vector3(0, 0.15, z), Vector3(size.x, 0.3, size.z / 12.0), Color(0.45, 0.62, 0.2))
		return
	if kind == "park":
		if lod < 2:
			mesh.box(at + Vector3(0, 0.03, 0), Vector3(size.x, 0.06, size.z), Color(0.3, 0.55, 0.25))
			for corner in [Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1), Vector2(1, 1)]:
				tree(mesh, at + Vector3(corner.x * size.x * 0.35, 0, corner.y * size.z * 0.35), lod)
			mesh.box(at + Vector3(0, 0.3, 0), Vector3(3.0, 0.6, 0.8), WOOD, lod == 0)
		return
	var color: Color = COLORS[kind]
	if lod > 0:
		if lod == 1 or size.y > 12.0:
			mesh.box(at + Vector3(0, size.y * 0.5, 0), size, color)
			mesh.box(at + Vector3(0, size.y + 0.15, 0), Vector3(size.x, 0.3, size.z), ROOF)
		return
	_add_enterable(mesh, record, color)


static func tree(mesh: MeshBuilder, at: Vector3, lod: int) -> void:
	if lod == 0:
		mesh.box(at + Vector3(0, 1.2, 0), Vector3(0.4, 2.4, 0.4), WOOD, true)
	mesh.box(at + Vector3(0, 3.6, 0), Vector3(2.6, 2.6, 2.6), Color(0.18, 0.4, 0.2))


static func _add_enterable(mesh: MeshBuilder, record: Dictionary, color: Color) -> void:
	var at: Vector3 = record["position"]
	var size: Vector3 = record["size"]
	var kind: String = record["kind"]
	var door := float(record["door"])
	var tall := kind == "factory" or kind == "warehouse" or kind == "barn"
	var wall_height := size.y if tall else 3.2
	var door_width := 4.0 if tall else 1.8
	var door_height := 4.0 if tall else 2.5
	var half := size * 0.5
	mesh.box(at + Vector3(0, 0.03, 0), Vector3(size.x, 0.06, size.z), FLOOR)
	var y := at.y + wall_height * 0.5
	mesh.box(Vector3(at.x, y, at.z - door * (half.z - WALL * 0.5)), Vector3(size.x, wall_height, WALL), color, true)
	for side in [-1.0, 1.0]:
		mesh.box(Vector3(at.x + side * (half.x - WALL * 0.5), y, at.z), Vector3(WALL, wall_height, size.z), color, true)
		var piece := (size.x - door_width) * 0.5
		mesh.box(Vector3(at.x + side * (door_width + piece) * 0.5, y, at.z + door * (half.z - WALL * 0.5)), Vector3(piece, wall_height, WALL), color, true)
	var lintel := wall_height - door_height
	mesh.box(Vector3(at.x, at.y + door_height + lintel * 0.5, at.z + door * (half.z - WALL * 0.5)), Vector3(door_width, lintel, WALL), color, true)
	if size.y > wall_height + 0.1:
		var upper := size.y - wall_height
		mesh.box(at + Vector3(0, wall_height + upper * 0.5, 0), Vector3(size.x, upper, size.z), color, true)
		for level in range(1, roundi(size.y / 3.2)):
			mesh.box(at + Vector3(0, level * 3.2 + 1.7, 0), Vector3(size.x + 0.08, 1.2, size.z * 0.8), GLASS)
	mesh.box(at + Vector3(0, size.y + 0.15, 0), Vector3(size.x + 0.4, 0.3, size.z + 0.4), ROOF, true)
	_add_furniture(mesh, kind, at, half, door)


## Furniture sits at the sides and back, leaving the doorway clear.
static func _add_furniture(mesh: MeshBuilder, kind: String, at: Vector3, half: Vector3, door: float) -> void:
	var back := -door * (half.z - 1.2)
	var left := -half.x + 1.3
	var right := half.x - 1.3
	match kind:
		"house", "farmhouse", "apartment":
			mesh.box(at + Vector3(left, 0.3, back), Vector3(1.6, 0.6, 2.0), Color(0.3, 0.4, 0.75), true)
			mesh.box(at + Vector3(right, 0.4, back), Vector3(1.4, 0.8, 1.0), WOOD, true)
		"shop", "market":
			mesh.box(at + Vector3(right - 0.3, 0.55, door * 0.8), Vector3(2.0, 1.1, 0.8), WOOD, true)
			for x in [left, right]:
				mesh.box(at + Vector3(x, 0.9, back), Vector3(1.8, 1.8, 0.7), Color(0.75, 0.3, 0.25), true)
		"factory":
			for x in [left + 1.0, right - 1.0]:
				mesh.box(at + Vector3(x, 1.0, back * 0.6), Vector3(3.0, 2.0, 2.0), Color(0.85, 0.65, 0.1), true)
		"warehouse", "barn":
			for x in [left + 0.5, right - 0.5]:
				mesh.box(at + Vector3(x, 0.9, back), Vector3(2.0, 1.8, 1.8), Color(0.7, 0.55, 0.3), true)
		_:
			for x in [left + 0.4, right - 0.4]:
				mesh.box(at + Vector3(x, 0.4, back), Vector3(1.8, 0.8, 0.9), WOOD, true)
