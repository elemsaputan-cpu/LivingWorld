extends Node
## Once a day: government, population changes, construction, disasters and festivals.

const Calendar := preload("res://src/world/calendar.gd")
const Economy := preload("res://src/economy/economy.gd")
const Population := preload("res://src/population/population.gd")
const Weather := preload("res://src/society/weather.gd")
const Government := preload("res://src/society/government.gd")
const PublicServices := preload("res://src/services/public_services.gd")
const NEWS_LIMIT := 40
const BUILD_DAYS := 4
const BUILDERS_PAY := 4000
const MATERIALS := 60
const FESTIVAL_COST := 2000

var world: Node3D
var economy: Economy
var population: Population
var weather: Weather
var government: Government
var public_services: PublicServices
var events_enabled := true
## [day, text], newest last
var news: Array = []
## {"id", "done", "finished"}
var projects: Array = []
var _originals := {}
var _restored := false
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	add_to_group("persist")
	_rng.seed = world.data.world_seed + 2600
	economy.society = self
	economy.transport.society = self
	population.society = self


func reset() -> void:
	news = []
	_revert()
	projects = []
	government.reset()


func record(text: String) -> void:
	if text == "":
		return
	@warning_ignore("integer_division")
	news.append([GameClock.total_minutes / 1440, text])
	while news.size() > NEWS_LIMIT:
		news.pop_front()


func headline() -> String:
	var now := GameClock.total_minutes
	@warning_ignore("integer_division")
	return "%s | %s, %d C" % [Calendar.text(now / 1440), weather.current.capitalize(), roundi(weather.temperature(now))]


func report() -> String:
	var lines := PackedStringArray()
	lines.append("Income tax %d%%, sales tax %d%%, minimum wage %d, roads %d%%" % [government.income_tax, government.sales_tax, government.minimum_wage, int(government.road_condition)])
	lines.append("Residents %d in %d households" % [population.people.size(), population.households.size()])
	lines.append("News:")
	for i in range(news.size() - 1, maxi(news.size() - 9, -1), -1):
		lines.append("  Day %d: %s" % [int(news[i][0]) + 1, news[i][1]])
	return "\n".join(lines)


func daily(day: int) -> void:
	if not events_enabled:
		return
	record(government.daily(day))
	for line in population.life_events():
		record(line)
	construction(day)
	if weather.current == "typhoon":
		disaster("Typhoon")
	elif _rng.randf() < 0.01:
		disaster("Earthquake")
	if day % 7 == 6:
		festival(day)


# ---- construction

## Unused houses are rebuilt as apartments, using materials from local industry.
func construction(day: int) -> void:
	for project in projects:
		if not project["finished"] and day >= int(project["done"]):
			_finish(project)
	var active := projects.filter(func(p: Dictionary) -> bool: return not p["finished"])
	if day % BUILD_DAYS == 0 and active.size() < 2 and projects.size() < 60:
		start_project(day)


func start_project(day: int) -> String:
	var choices: Array = []
	for list in world.layout.buildings_by_chunk.values():
		for building in list:
			if building["kind"] == "house" and not building.get("site", false) and world.services.vacancies(building["id"]) == 1:
				choices.append(building)
	if choices.is_empty() or economy.ledger.balance("gov") <= government.CREDIT_LIMIT:
		return ""
	var site: Dictionary = choices[_rng.randi() % choices.size()]
	economy.ledger.transfer("gov", "world", BUILDERS_PAY, "construction wages")
	var needed := MATERIALS
	for b in economy.businesses.values():
		if needed > 0 and b.type == "factory" and world.services.record(b.id)["product"] == "building materials":
			var taken: int = world.services.take_stock(b.id, needed)
			if taken > 0 and economy.ledger.transfer("gov", b.account(), taken * economy.FACTORY_GOODS_PRICE, "building materials"):
				b.income += taken * economy.FACTORY_GOODS_PRICE
				needed -= taken
	if needed > 0:
		economy.ledger.transfer("gov", "world", needed * economy.IMPORT_GOODS, "import")
	projects.append({"id": site["id"], "done": day + BUILD_DAYS, "finished": false})
	_mark(site["id"])
	record("Construction began in %s" % str(site["settlement"]).capitalize())
	return site["id"]


func _mark(id: String) -> void:
	var building: Dictionary = world.services.record(id)
	building["site"] = true
	world.rebuild_at(building["position"])


func _finish(project: Dictionary) -> void:
	project["finished"] = true
	_upgrade(project["id"])
	record("New apartments opened in %s" % str(world.services.record(project["id"])["settlement"]).capitalize())


func _upgrade(id: String) -> void:
	var building: Dictionary = world.services.record(id)
	if building.is_empty() or _originals.has(id):
		return
	_originals[id] = {"kind": building["kind"], "size": building["size"], "households": building["households"]}
	var size: Vector3 = building["size"]
	building["kind"] = "apartment"
	building["size"] = Vector3(size.x, 9.6, size.z)
	building["households"] = 12
	building["site"] = false
	world.layout.totals[building["settlement"]]["households"] += 11
	world.rebuild_at(building["position"])


func _revert() -> void:
	for project in projects:
		var building: Dictionary = world.services.record(project["id"])
		if not building.is_empty():
			building["site"] = false
	for id in _originals:
		var building: Dictionary = world.services.record(id)
		var old: Dictionary = _originals[id]
		world.layout.totals[building["settlement"]]["households"] -= int(building["households"]) - int(old["households"])
		for key in old:
			building[key] = old[key]
		world.rebuild_at(building["position"])
	_originals = {}


# ---- disasters and community

## Damages businesses and farm stock, injures someone and wears the roads.
func disaster(title: String) -> void:
	var places: Array = world.data.settlements
	var s: Dictionary = places[_rng.randi() % places.size()]
	var hit := 0
	for b in economy.businesses.values():
		if b.settlement != s["id"] or hit >= 5:
			continue
		hit += 1
		var cost := mini(_rng.randi_range(300, 1500), economy.ledger.balance(b.account()))
		if economy.ledger.transfer(b.account(), "world", cost, "disaster repairs"):
			b.costs += cost
			@warning_ignore("integer_division")
			economy.ledger.transfer("gov", b.account(), cost / 2, "disaster relief")
		if b.type in ["field", "barn"]:
			@warning_ignore("integer_division")
			world.services.take_stock(b.id, world.services.stock(b.id) / 2)
	government.road_condition = maxf(government.road_condition - 12.0, 20.0)
	for p in population.people.values():
		if population.households[p.household].settlement == s["id"]:
			public_services.report("medical", p.id, world.services.record(p.location)["position"])
			break
	record("%s struck %s" % [title, s["name"]])


## A weekly celebration that lifts spirits and brings neighbours together.
func festival(day: int) -> void:
	var places: Array = world.data.settlements
	@warning_ignore("integer_division")
	var s: Dictionary = places[(day / 7) % places.size()]
	if weather.current in ["storm", "typhoon"]:
		record("Bad weather cancelled the festival in %s" % s["name"])
		return
	if not economy.ledger.transfer("gov", "world", FESTIVAL_COST, "festival", "festival:%d" % day):
		return
	var guests: Array = []
	for p in population.people.values():
		if population.households[p.household].settlement == s["id"]:
			guests.append(p)
	for i in guests.size():
		var p = guests[i]
		p.fun = minf(p.fun + 25.0, 100.0)
		if guests.size() > 1:
			p.bond(guests[(i + 3) % guests.size()].id, 6.0)
	record("%s held a festival" % s["name"])


# ---- persistence

func save_id() -> String:
	return "society"


func get_save_data() -> Dictionary:
	return {"news": news.duplicate(true), "projects": projects.duplicate(true), "rng": str(_rng.state)}


func apply_save_data(data: Dictionary) -> void:
	_revert()
	news = []
	for row in data.get("news", []):
		if row is Array and row.size() == 2:
			news.append([int(row[0]), str(row[1])])
	projects = []
	for entry in data.get("projects", []):
		if entry is Dictionary and not world.services.record(str(entry.get("id", ""))).is_empty():
			var project := {"id": str(entry["id"]), "done": int(entry.get("done", 0)), "finished": bool(entry.get("finished", false))}
			projects.append(project)
			if project["finished"]:
				_upgrade(project["id"])
			else:
				_mark(project["id"])
	_rng.state = str(data.get("rng", "0")).to_int()
	_restored = true


func after_load() -> void:
	# A save from before this feature starts with a fresh society.
	if not _restored:
		reset()
	_restored = false
