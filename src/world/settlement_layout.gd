extends RefCounted
## Turns settlement definitions into streets, zoned blocks and building records.
## Records are plain data so residents and the economy can use unloaded areas.

const WorldData := preload("res://src/world/world_data.gd")
const GOODS := ["processed food", "textiles", "building materials", "tools"]
const CROPS := ["rice", "vegetables", "poultry", "fruit"]
const CIVIC := ["school", "clinic", "town_hall", "market"]

var buildings_by_chunk := {}
var totals := {}
var building_count := 0
var _data: WorldData
var _rng := RandomNumberGenerator.new()


func generate(data: WorldData) -> void:
	_data = data
	for s in data.settlements:
		_rng.seed = hash(str(s["id"])) + data.world_seed
		totals[s["id"]] = {"buildings": 0, "households": 0, "jobs": 0}
		var type: Dictionary = data.types[s["type"]]
		_add_streets(s, type)
		_add_blocks(s, type)
	_add_stations()


## Police, fire and hospital buildings take over the central shop premises,
## so no other building moves and existing saves stay valid.
func _add_stations() -> void:
	var config: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://data/world/transport.json"))
	for station in config["stations"]:
		_convert_shop(_data.settlement(station["settlement"]), station["kind"])
	# Every settlement needs somewhere to register and somewhere to study.
	for s in _data.settlements:
		for kind in ["town_hall", "school"]:
			if not _has_kind(s["id"], kind):
				_convert_shop(s, kind)


func _has_kind(settlement: String, kind: String) -> bool:
	for list in buildings_by_chunk.values():
		for record in list:
			if record["settlement"] == settlement and record["kind"] == kind:
				return true
	return false


func _convert_shop(s: Dictionary, kind: String) -> void:
	var jobs := {"police": 12, "fire": 12, "hospital": 30, "town_hall": 15, "school": 15}
	var center: Vector2 = s["center"]
	var best := {}
	var best_distance := INF
	for list in buildings_by_chunk.values():
		for record in list:
			if record["settlement"] != s["id"] or record["kind"] != "shop":
				continue
			var at: Vector3 = record["position"]
			var distance := center.distance_squared_to(Vector2(at.x, at.z))
			if distance < best_distance:
				best_distance = distance
				best = record
	if best.is_empty():
		return
	totals[s["id"]]["jobs"] += int(jobs[kind]) - int(best["jobs"])
	best["kind"] = kind
	best["jobs"] = jobs[kind]
	best["product"] = "public service"


func buildings_in_chunk(key: Vector2i) -> Array:
	return buildings_by_chunk.get(key, [])


func _add_streets(s: Dictionary, type: Dictionary) -> void:
	var center: Vector2 = s["center"]
	var radius: float = s["radius"]
	var block := float(type["block"])
	var count := floori(radius / block)
	for line in range(-count, count + 1):
		for half_step in range(-count * 2, count * 2):
			var from := Vector2(line * block, half_step * block * 0.5)
			var to := Vector2(line * block, (half_step + 1) * block * 0.5)
			_add_street(center, radius, from, to, type, s["elevation"])
			_add_street(center, radius, Vector2(from.y, from.x), Vector2(to.y, to.x), type, s["elevation"])


func _add_street(center: Vector2, radius: float, from: Vector2, to: Vector2, type: Dictionary, elevation: float) -> void:
	if from.length() > radius or to.length() > radius:
		return
	# Keep streets off the river banks; highways and local roads provide the bridges.
	if minf(_data.river_distance(center + from), _data.river_distance(center + to)) < 90.0:
		return
	var a := center + from
	var b := center + to
	_data.add_segment(Vector3(a.x, elevation, a.y), Vector3(b.x, elevation, b.y), float(type["street"]), "street")


func _add_blocks(s: Dictionary, type: Dictionary) -> void:
	var center: Vector2 = s["center"]
	var radius: float = s["radius"]
	var block := float(type["block"])
	var count := floori(radius / block)
	var cells: Array[Vector2] = []
	var inner := block - float(type["street"]) - 4.0
	# Distance from a block's centre to its corner. Whole blocks must be on flat ground.
	var reach := inner * 0.71
	for i in range(-count, count):
		for j in range(-count, count):
			var offset := Vector2(i + 0.5, j + 0.5) * block
			if offset.length() + reach > radius:
				continue
			if _data.river_distance(center + offset) < 90.0 + reach:
				continue
			cells.append(offset)
	cells.sort_custom(_nearer_center)
	# Every settlement needs trade, homes and a public service.
	var required := ["commercial", "residential", "public"]
	if s["type"] == "farming":
		required.append("farm")
	if s["type"] == "industrial":
		required.append("industrial")
	for index in cells.size():
		var zone := ""
		# Essential blocks take the most central cells that no road cuts through.
		if not required.is_empty() and _data.is_clear_of_roads(center + cells[index], reach + 2.0):
			zone = required.pop_front()
		else:
			var ring := "core" if cells[index].length() < radius * 0.35 else "outer"
			zone = _pick(type[ring])
		_fill_block(s, type, center + cells[index], inner, zone, index)


static func _nearer_center(a: Vector2, b: Vector2) -> bool:
	if a.length_squared() == b.length_squared():
		return a < b
	return a.length_squared() < b.length_squared()


func _pick(weights: Dictionary) -> String:
	var total := 0.0
	for key in weights:
		total += float(weights[key])
	var roll := _rng.randf() * total
	for key in weights:
		roll -= float(weights[key])
		if roll <= 0.0:
			return key
	return weights.keys()[0]


func _fill_block(s: Dictionary, type: Dictionary, middle: Vector2, inner: float, zone: String, index: int) -> void:
	var quarter := inner * 0.25
	var floors: Array = type["floors"]
	match zone:
		"residential":
			var columns := maxi(1, floori(inner / 12.5))
			var cell := inner / columns
			for row in [-1, 1]:
				for column in columns:
					var at: Vector2 = middle + Vector2(-inner * 0.5 + cell * (column + 0.5), row * quarter)
					_add(s, "house", at, Vector3(cell - 3.5, 3.2 if _rng.randf() < 0.7 else 6.2, minf(10.0, inner * 0.4)), row)
		"apartments", "commercial":
			for row in [-1, 1]:
				for column in [-1, 1]:
					var levels := _rng.randi_range(2, int(floors[0])) if zone == "commercial" else _rng.randi_range(int(floors[0]), int(floors[1]) / 2 + 2)
					var at: Vector2 = middle + Vector2(column * quarter, row * quarter)
					_add(s, "shop" if zone == "commercial" else "apartment", at, Vector3(inner * 0.4, levels * 3.2, inner * 0.36), row)
		"towers":
			var levels := _rng.randi_range(int(floors[0]), int(floors[1]))
			_add(s, "office", middle, Vector3(inner * 0.65, levels * 3.2, inner * 0.65), 1)
		"industrial":
			for row in [-1, 1]:
				_add(s, "factory" if row < 0 else "warehouse", middle + Vector2(0, row * quarter), Vector3(inner * 0.8, 8.0, inner * 0.36), row)
		"farm":
			_add(s, "farmhouse", middle + Vector2(-quarter, -quarter), Vector3(10.0, 3.2, 8.0), -1)
			_add(s, "barn", middle + Vector2(quarter, -quarter), Vector3(12.0, 5.0, 10.0), -1)
			_add(s, "field", middle + Vector2(0, quarter), Vector3(inner, 0.2, inner * 0.45), 1)
		"public":
			_add(s, CIVIC[(index + _data.settlements.find(s)) % CIVIC.size()], middle + Vector2(0, -quarter), Vector3(inner * 0.7, 6.4, inner * 0.36), -1)
			_add(s, "park", middle + Vector2(0, quarter), Vector3(inner, 0.1, inner * 0.45), 1)
		"park":
			_add(s, "park", middle, Vector3(inner, 0.1, inner), 1)


func _add(s: Dictionary, kind: String, at: Vector2, size: Vector3, door: int) -> void:
	# Leave room wherever a highway or local road cuts through the settlement.
	if _data.road_clearance(at) < Vector2(size.x, size.z).length() * 0.5 + 2.0:
		return
	var households := 0
	var jobs := 0
	var product := ""
	match kind:
		"house", "farmhouse":
			households = 1
		"apartment":
			households = roundi(size.y / 3.2) * 4
		"shop":
			jobs = 4
			product = "retail goods"
		"market":
			jobs = 12
			product = "retail goods"
		"office":
			jobs = roundi(size.y / 3.2) * 12
			product = "services"
		"factory":
			jobs = 30
			product = GOODS[_rng.randi() % GOODS.size()]
		"warehouse":
			jobs = 8
			product = "storage"
		"barn":
			jobs = 2
			product = "livestock and storage"
		"field":
			jobs = 3
			product = CROPS[_rng.randi() % CROPS.size()]
		"school", "clinic", "town_hall":
			jobs = 15
			product = "public service"
	building_count += 1
	var record := {
		# Position-based, so editing one road does not renumber other buildings.
		"id": "%s:%d:%d" % [s["id"], roundi(at.x), roundi(at.y)],
		"settlement": s["id"], "kind": kind,
		"position": Vector3(at.x, s["elevation"], at.y), "size": size, "door": door,
		"households": households, "jobs": jobs, "product": product,
	}
	totals[s["id"]]["buildings"] += 1
	totals[s["id"]]["households"] += households
	totals[s["id"]]["jobs"] += jobs
	var key := WorldData.chunk_key(at)
	if not buildings_by_chunk.has(key):
		buildings_by_chunk[key] = []
	buildings_by_chunk[key].append(record)
