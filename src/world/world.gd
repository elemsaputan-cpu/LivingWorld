extends Node3D
## Owns world data and streams pooled chunks around a focus node.

const WorldData := preload("res://src/world/world_data.gd")
const Layout := preload("res://src/world/settlement_layout.gd")
const RoadNetwork := preload("res://src/world/road_network.gd")
const Chunk := preload("res://src/world/world_chunk.gd")
const Services := preload("res://src/world/building_services.gd")
const DATA_PATH := "res://data/world/world.json"
const VIEW_RADIUS := 5
const BUILD_BUDGET_MS := 6

var data := WorldData.new()
var layout := Layout.new()
var roads := RoadNetwork.new()
var services := Services.new()
var worst_build_ms := 0
var sun: DirectionalLight3D
var sky_settings: Environment
var focus: Node3D
var chunks := {}
var pool: Array = []
var _queue: Array[Vector2i] = []
var _center := Vector2i(1 << 20, 0)
var _materials := {}


func _ready() -> void:
	if not data.load_file(DATA_PATH):
		return
	layout.generate(data)
	roads.build(data.segments)
	services.name = "Services"
	services.setup(layout.buildings_by_chunk)
	add_child(services)
	var solid := StandardMaterial3D.new()
	solid.vertex_color_use_as_albedo = true
	solid.vertex_color_is_srgb = true
	solid.roughness = 0.9
	var terrain: StandardMaterial3D = solid.duplicate()
	terrain.cull_mode = BaseMaterial3D.CULL_DISABLED
	_materials = {"solid": solid, "terrain": terrain}
	_add_sky()
	_add_water()


func _process(_delta: float) -> void:
	if focus == null:
		return
	update_focus(focus.position)
	var start := Time.get_ticks_msec()
	while not _queue.is_empty():
		_build(_queue.pop_front())
		if Time.get_ticks_msec() - start >= BUILD_BUDGET_MS:
			break


func spawn_position() -> Vector3:
	var s := data.settlement(data.spawn_id)
	var center: Vector2 = s["center"]
	return Vector3(center.x, float(s["elevation"]) + 1.2, center.y + 6.0)


## Re-plans which chunks should exist. Far chunks return to the pool.
func update_focus(at: Vector3) -> void:
	var center := WorldData.chunk_key(Vector2(at.x, at.z))
	if center == _center:
		return
	_center = center
	for key in chunks.keys():
		if _ring(key) > VIEW_RADIUS:
			var chunk: Chunk = chunks[key]
			chunks.erase(key)
			chunk.clear()
			chunk.visible = false
			pool.append(chunk)
	_queue.clear()
	var limit := int(WorldData.HALF_SIZE / WorldData.CHUNK_SIZE)
	for x in range(center.x - VIEW_RADIUS, center.x + VIEW_RADIUS + 1):
		for z in range(center.y - VIEW_RADIUS, center.y + VIEW_RADIUS + 1):
			var key := Vector2i(x, z)
			if x < -limit or z < -limit or x >= limit or z >= limit:
				continue
			if not chunks.has(key) or chunks[key].lod != _lod_for(key):
				_queue.append(key)
	_queue.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return _ring(a) < _ring(b))


## Builds the nearby chunks immediately, before anything has to stand on them.
func ensure_ground(at: Vector3) -> void:
	update_focus(at)
	while not _queue.is_empty() and _ring(_queue[0]) <= 1:
		_build(_queue.pop_front())


## Redraws the chunk holding a changed building.
func rebuild_at(at: Vector3) -> void:
	var key := WorldData.chunk_key(Vector2(at.x, at.z))
	if chunks.has(key):
		chunks[key].lod = -1
		_center = Vector2i(1 << 20, 0)


func pending_chunks() -> int:
	return _queue.size()


func building_at(at: Vector3) -> Dictionary:
	var center := WorldData.chunk_key(Vector2(at.x, at.z))
	for x in [-1, 0, 1]:
		for z in [-1, 0, 1]:
			for record in layout.buildings_in_chunk(center + Vector2i(x, z)):
				var p: Vector3 = record["position"]
				var size: Vector3 = record["size"]
				if absf(at.x - p.x) < size.x * 0.5 and absf(at.z - p.z) < size.z * 0.5 and record["kind"] != "park":
					return record
	return {}


func _ring(key: Vector2i) -> int:
	return maxi(absi(key.x - _center.x), absi(key.y - _center.y))


func _lod_for(key: Vector2i) -> int:
	var ring := _ring(key)
	if ring <= 1:
		return 0
	return 1 if ring <= 3 else 2


func _build(key: Vector2i) -> void:
	var chunk: Chunk
	if chunks.has(key):
		chunk = chunks[key]
	elif pool.is_empty():
		chunk = Chunk.new()
		add_child(chunk)
	else:
		chunk = pool.pop_back()
	chunk.visible = true
	chunks[key] = chunk
	var started := Time.get_ticks_msec()
	chunk.build(data, layout, key, _lod_for(key), _materials)
	worst_build_ms = maxi(worst_build_ms, Time.get_ticks_msec() - started)


func _add_sky() -> void:
	sun = DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50.0, 35.0, 0.0)
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 70.0
	add_child(sun)
	var sky := Sky.new()
	sky.sky_material = ProceduralSkyMaterial.new()
	var environment := Environment.new()
	environment.background_mode = Environment.BG_SKY
	environment.sky = sky
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	environment.fog_enabled = true
	environment.fog_mode = Environment.FOG_MODE_DEPTH
	environment.fog_depth_begin = 300.0
	environment.fog_depth_end = 700.0
	environment.fog_light_color = Color(0.68, 0.76, 0.85)
	var world_environment := WorldEnvironment.new()
	world_environment.environment = environment
	add_child(world_environment)
	sky_settings = environment


## A single plane at sea level serves as both the sea and the river.
func _add_water() -> void:
	var mesh := PlaneMesh.new()
	mesh.size = Vector2.ONE * WorldData.HALF_SIZE * 2.0
	var material := StandardMaterial3D.new()
	material.albedo_color = Color(0.1, 0.35, 0.5, 0.85)
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.roughness = 0.2
	mesh.material = material
	var water := MeshInstance3D.new()
	water.mesh = mesh
	add_child(water)
