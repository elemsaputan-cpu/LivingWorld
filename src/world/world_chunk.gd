extends Node3D
## One streamed square of the world. Instances and their child nodes are pooled.

const WorldData := preload("res://src/world/world_data.gd")
const Layout := preload("res://src/world/settlement_layout.gd")
const MeshBuilder := preload("res://src/world/mesh_builder.gd")
const Buildings := preload("res://src/world/building_builder.gd")
const CELLS := [32, 16, 8]
const SKIRT := 8.0
const OCCLUDER_MIN_HEIGHT := 9.0

var key := Vector2i.ZERO
var lod := -1
var _terrain := MeshInstance3D.new()
var _props := MeshInstance3D.new()
var _collider := CollisionShape3D.new()
var _blocks: Array[MeshInstance3D] = []
var _occluders: Array[OccluderInstance3D] = []


func _init() -> void:
	add_child(_terrain)
	add_child(_props)
	var body := StaticBody3D.new()
	body.add_child(_collider)
	add_child(body)


func clear() -> void:
	lod = -1
	_terrain.mesh = null
	_props.mesh = null
	_collider.shape = null
	for block in _blocks:
		block.mesh = null
	for occluder in _occluders:
		occluder.occluder = null


func build(data: WorldData, layout: Layout, chunk: Vector2i, level: int, materials: Dictionary) -> void:
	clear()
	key = chunk
	lod = level
	var faces := PackedVector3Array()
	_build_terrain(data, materials["terrain"], faces)
	_build_props(data, materials["solid"], faces)
	_build_buildings(layout, materials["solid"], faces)
	if lod == 0:
		var shape := ConcavePolygonShape3D.new()
		shape.set_faces(faces)
		_collider.shape = shape


func _build_terrain(data: WorldData, material: Material, faces: PackedVector3Array) -> void:
	var cells: int = CELLS[lod]
	var step := WorldData.CHUNK_SIZE / cells
	var origin := Vector2(key) * WorldData.CHUNK_SIZE
	var row := cells + 3
	var heights := PackedFloat32Array()
	heights.resize(row * row)
	for j in row:
		for i in row:
			heights[j * row + i] = data.height_at(origin.x + (i - 1) * step, origin.y + (j - 1) * step)
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	var indices := PackedInt32Array()
	var side := cells + 1
	for j in side:
		for i in side:
			var at := (j + 1) * row + i + 1
			var p := Vector2(origin.x + i * step, origin.y + j * step)
			vertices.append(Vector3(p.x, heights[at], p.y))
			normals.append(Vector3(heights[at - 1] - heights[at + 1], 2.0 * step, heights[at - row] - heights[at + row]).normalized())
			colors.append(_ground_color(data, p, heights[at]))
	for j in cells:
		for i in cells:
			var a := j * side + i
			for index in [a, a + 1, a + side, a + 1, a + side + 1, a + side]:
				indices.append(index)
				if lod == 0:
					faces.append(vertices[index])
	# Skirts hide the gaps between neighbouring levels of detail.
	for edge in [[0, 1], [side - 1, side], [side * (side - 1), 1], [0, side]]:
		for i in cells:
			var a: int = edge[0] + i * edge[1]
			var b: int = a + edge[1]
			var base := vertices.size()
			for source in [a, b]:
				vertices.append(vertices[source] - Vector3(0, SKIRT, 0))
				normals.append(normals[source])
				colors.append(colors[source])
			for index in [a, b, base, b, base + 1, base]:
				indices.append(index)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh.surface_set_material(0, material)
	_terrain.mesh = mesh


func _ground_color(data: WorldData, p: Vector2, height: float) -> Color:
	if height < 1.5:
		return Color(0.76, 0.69, 0.5)
	var inside := data.settlement_at(p)
	if not inside.is_empty():
		var type: String = inside["type"]
		if type in ["metropolis", "city", "commercial", "industrial"]:
			return Color(0.55, 0.54, 0.5)
		if type == "farming":
			return Color(0.45, 0.48, 0.24)
	if height > 195.0:
		return Color(0.9, 0.92, 0.95)
	if height > 80.0:
		return Color(0.3, 0.38, 0.24).lerp(Color(0.45, 0.42, 0.38), clampf((height - 80.0) / 100.0, 0.0, 1.0))
	return Color(0.3, 0.47, 0.22)


func _build_props(data: WorldData, material: Material, faces: PackedVector3Array) -> void:
	var mesh := MeshBuilder.new()
	for index in data.segments_in_chunk(key):
		_add_road(data, mesh, data.segments[index])
	if lod < 2:
		_add_trees(data, mesh)
	faces.append_array(mesh.faces)
	_props.mesh = null if mesh.is_empty() else mesh.build(material)


func _add_road(data: WorldData, mesh: MeshBuilder, seg: Dictionary) -> void:
	var kind: String = seg["kind"]
	if lod == 2 and kind == "street":
		return
	var a: Vector3 = seg["a"]
	var b: Vector3 = seg["b"]
	var along := Vector3(b.x - a.x, 0, b.z - a.z).normalized()
	var right := Vector3(-along.z, 0, along.x) * float(seg["width"]) * 0.5
	var lift := Vector3(0, 0.08 if kind == "street" else 0.14, 0)
	var color := Color(0.17, 0.17, 0.19) if kind == "highway" else Color(0.27, 0.27, 0.29)
	mesh.quad(a - right + lift, b - right + lift, b + right + lift, a + right + lift, Vector3.UP, color)
	if lod == 0:
		# Collision has no lift, so road edges never become small walls.
		for v in [a - right, b - right, b + right, a - right, b + right, a + right]:
			mesh.faces.append(v)
	if kind == "highway" and lod < 2:
		var line := right.normalized() * 0.15
		var up := lift + Vector3(0, 0.03, 0)
		mesh.quad(a - line + up, b - line + up, b + line + up, a + line + up, Vector3.UP, Color(0.9, 0.75, 0.15))
	var middle := (a + b) * 0.5
	var ground := data.height_at(middle.x, middle.z)
	if middle.y - ground < 1.5:
		return
	# Bridge: railings on both edges and a pier under the deck.
	var rail := Vector3(0, 1.1, 0)
	for side in [-1.0, 1.0]:
		var edge: Vector3 = right * side
		var normal := edge.normalized()
		mesh.quad(a + edge + rail, b + edge + rail, b + edge, a + edge, normal, Color(0.75, 0.75, 0.72), lod == 0)
		mesh.quad(b + edge + rail, a + edge + rail, a + edge, b + edge, -normal, Color(0.75, 0.75, 0.72), lod == 0)
	var pier := middle.y - ground - 0.2
	mesh.box(Vector3(middle.x, ground + pier * 0.5, middle.z), Vector3(2.0, pier, 2.0), Color(0.6, 0.6, 0.58))


func _add_trees(data: WorldData, mesh: MeshBuilder) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(key) + data.world_seed
	var origin := Vector2(key) * WorldData.CHUNK_SIZE
	for i in 18:
		var p := origin + Vector2(rng.randf(), rng.randf()) * WorldData.CHUNK_SIZE
		if not data.settlement_at(p, 20.0).is_empty() or data.road_clearance(p) < 6.0:
			continue
		var height := data.height_at(p.x, p.y)
		if height > 1.5 and height < 170.0:
			Buildings.tree(mesh, Vector3(p.x, height, p.y), lod)


## One mesh per 64 m block, so frustum and occlusion culling can skip blocks.
func _build_buildings(layout: Layout, material: Material, faces: PackedVector3Array) -> void:
	var groups := {}
	var occluder_count := 0
	for record in layout.buildings_in_chunk(key):
		var at: Vector3 = record["position"]
		# Split into blocks only up close; distant chunks use a single draw call.
		var group := Vector2i(floori(at.x / 64.0), floori(at.z / 64.0)) if lod == 0 else Vector2i.ZERO
		if not groups.has(group):
			groups[group] = MeshBuilder.new()
		Buildings.add(groups[group], record, lod)
		var size: Vector3 = record["size"]
		if lod == 0 and size.y >= OCCLUDER_MIN_HEIGHT and record["kind"] != "park":
			_set_occluder(occluder_count, at, size)
			occluder_count += 1
	var used := 0
	for group in groups:
		var mesh: MeshBuilder = groups[group]
		if mesh.is_empty():
			continue
		if used == _blocks.size():
			var instance := MeshInstance3D.new()
			add_child(instance)
			_blocks.append(instance)
		_blocks[used].mesh = mesh.build(material)
		_blocks[used].cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if lod == 0 else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		faces.append_array(mesh.faces)
		used += 1


## Covers only the solid upper floors, so open ground floors never hide anything.
func _set_occluder(index: int, at: Vector3, size: Vector3) -> void:
	if index == _occluders.size():
		var instance := OccluderInstance3D.new()
		add_child(instance)
		_occluders.append(instance)
	var shape := BoxOccluder3D.new()
	shape.size = Vector3(size.x - 0.4, size.y - 3.6, size.z - 0.4)
	_occluders[index].occluder = shape
	_occluders[index].position = at + Vector3(0, 3.4 + shape.size.y * 0.5, 0)
