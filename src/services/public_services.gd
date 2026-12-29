extends Node
## Police, fire, hospitals, schools and the government counter.
## Incidents are data; a response vehicle takes real travel time to arrive.

const Economy := preload("res://src/economy/economy.gd")
const Population := preload("res://src/population/population.gd")
const Person := preload("res://src/population/person.gd")
const Travel := preload("res://src/population/travel.gd")
const Transport := preload("res://src/transport/transport.gd")
const STATION_FOR := {"fire": "fire", "crime": "police", "parking": "police", "medical": "hospital"}
## chance per settlement per game day
const RATES := {"fire": 0.1, "crime": 0.3, "medical": 0.5}
const UNITS := 2
const STAFF_WANTED := 4
const RESPONSE_PER_MINUTE := 40.0
const GIVE_UP := 240
const CRIME_WINDOW := 45
const MEDICAL_FEE := 200
const FINES := {"parking": 100, "registration": 200}
const TUITION := 500
const STUDY_MINUTES := 600
const BENEFIT := 150
const HISTORY := 40

var world: Node3D
var population: Population
var economy: Economy
var incidents: Array = []
var counts := {}
var next_id := 1
var enrolled := ""
var study := 0
var benefit_day := -1
var _stations := {}
var _restored := false
## incident id -> [route, distances along it]
var _routes := {}
var _rng := RandomNumberGenerator.new()


func setup(game_world: Node3D, residents: Population, money: Economy) -> void:
	world = game_world
	population = residents
	economy = money


func _ready() -> void:
	add_to_group("persist")
	economy.services = self
	for list in world.layout.buildings_by_chunk.values():
		for record in list:
			if record["kind"] in ["police", "fire", "hospital"]:
				if not _stations.has(record["kind"]):
					_stations[record["kind"]] = []
				_stations[record["kind"]].append(record["id"])
	reset()
	GameClock.minute_passed.connect(_on_minute)


func reset() -> void:
	incidents = []
	_routes = {}
	counts = {"reported": 0, "resolved": 0, "expired": 0, "fines": 0}
	next_id = 1
	enrolled = ""
	study = 0
	benefit_day = -1
	_rng.seed = world.data.world_seed + 911
	staff_stations()


func stations(kind: String) -> Array:
	return _stations.get(kind, [])


## Public employers recruit from the nearest suitable residents.
func staff_stations() -> void:
	for kind in _stations:
		for id in _stations[kind]:
			var need: int = STAFF_WANTED - economy.staff(id)
			for i in need:
				population.recruit_public(id)


# ---- emergencies

## Keeps posts filled as people retire or move on.
func daily() -> void:
	staff_stations()
	for list in world.layout.buildings_by_chunk.values():
		for record in list:
			if record["kind"] == "school" and economy.businesses.has(record["id"]) and economy.staff(record["id"]) == 0:
				population.recruit_public(record["id"])


## Responders drive along streets and roads, not through walls.
func _route(incident: Dictionary) -> Array:
	var key := int(incident["id"])
	if not _routes.has(key):
		var from: Dictionary = world.services.record(incident["station"])
		var target: Dictionary = world.services.record(_scene_of(incident))
		var path := PackedVector3Array()
		if target.is_empty():
			var at := Vector3(incident["at"][0], incident["at"][1], incident["at"][2])
			path.append(Travel.door_point(from))
			path.append_array(world.roads.route(from["position"], at))
			path.append(at)
		else:
			path = Travel.build(world, from, target)
		_routes[key] = [path, Travel.distances(path)]
	return _routes[key]


## The building an incident is at, or "" for a roadside one.
func _scene_of(incident: Dictionary) -> String:
	if incident["kind"] == "medical" and population.people.has(incident["target"]):
		return population.people[incident["target"]].location
	return str(incident["target"])


func report(kind: String, target: String, at: Vector3, amount: int = 0) -> Dictionary:
	if not NetSession.is_authority():
		return {}
	# One open ticket per parked vehicle is enough.
	if kind == "parking":
		for ticket in active():
			if ticket["kind"] == "parking" and ticket["target"] == target:
				return ticket
	var incident := {
		"id": next_id, "kind": kind, "target": target, "at": [at.x, at.y, at.z],
		"created": GameClock.total_minutes, "state": "waiting", "station": "",
		"depart": 0, "arrive": 0, "done": 0, "amount": amount,
	}
	next_id += 1
	counts["reported"] += 1
	if kind == "crime":
		var b = economy.business(target)
		var taken := mini(amount, economy.ledger.balance("biz:" + target)) if b != null else 0
		economy.ledger.transfer("biz:" + target, "world", taken, "theft")
		incident["amount"] = taken
	elif kind == "medical" and population.people.has(target):
		var p: Person = population.people[target]
		p.health = minf(p.health, 15.0)
		p.remember(GameClock.total_minutes / 1440 + 1, "had a medical emergency")
	incidents.append(incident)
	_dispatch(incident)
	return incident


func _busy(station: String) -> int:
	var used := 0
	for incident in incidents:
		if incident["station"] == station and incident["state"] in ["enroute", "onscene"]:
			used += 1
	return used


func _dispatch(incident: Dictionary) -> void:
	var at := Vector3(incident["at"][0], incident["at"][1], incident["at"][2])
	var best := ""
	var best_distance := INF
	for id in stations(STATION_FOR[incident["kind"]]):
		if economy.staff(id) < 1 or _busy(id) >= UNITS:
			continue
		var distance: float = world.services.record(id)["position"].distance_to(at)
		if distance < best_distance:
			best_distance = distance
			best = id
	if best == "":
		return
	incident["station"] = best
	incident["state"] = "enroute"
	incident["depart"] = GameClock.total_minutes
	var total: PackedFloat32Array = _route(incident)[1]
	var length: float = total[total.size() - 1] if not total.is_empty() else best_distance
	incident["arrive"] = GameClock.total_minutes + 3 + ceili(length / RESPONSE_PER_MINUTE)


func _arrive(incident: Dictionary, now: int) -> void:
	incident["state"] = "onscene"
	incident["done"] = now + 20
	var target: String = incident["target"]
	var delay := now - int(incident["created"])
	match incident["kind"]:
		"crime":
			if delay <= CRIME_WINDOW:
				economy.ledger.transfer("world", "biz:" + target, int(incident["amount"]), "recovered")
		"fire":
			_charge_damage(target, mini(100, delay * 2) * 20)
		"medical":
			if population.people.has(target):
				var p: Person = population.people[target]
				population.admit(p, incident["station"])
		"parking":
			economy.collect("player:wallet", "player:bank", "gov", FINES["parking"], "fine")
			counts["fines"] += 1


## The business or household in the building pays for fire damage.
func _charge_damage(target: String, cost: int) -> void:
	if economy.businesses.has(target):
		var account: String = "biz:" + target
		economy.ledger.transfer(account, "world", mini(cost, economy.ledger.balance(account)), "fire damage")
		return
	for h in population.households.values():
		if h.home == target:
			economy.collect("hh:" + h.id, "sav:" + h.id, "world", cost, "fire damage")
			return
	economy.ledger.transfer("gov", "world", cost, "fire damage")


func _resolve(incident: Dictionary) -> void:
	incident["state"] = "done"
	counts["resolved"] += 1
	if incident["kind"] == "medical" and population.people.has(incident["target"]):
		var p: Person = population.people[incident["target"]]
		p.health = maxf(p.health, 75.0)
		var hospital: String = incident["station"]
		var b = economy.business(hospital)
		if b != null:
			var before: int = economy.ledger.balance("biz:" + hospital)
			economy.collect("hh:" + p.household, "sav:" + p.household, "biz:" + hospital, MEDICAL_FEE, "medical fee")
			b.income += economy.ledger.balance("biz:" + hospital) - before


## Where a responding vehicle is, for drawing it.
func unit_position(incident: Dictionary, now: float) -> Vector3:
	var route := _route(incident)
	var span := maxf(float(incident["arrive"]) - float(incident["depart"]), 1.0)
	return Travel.point_at(route[0], route[1], (now - float(incident["depart"])) / span)


func active() -> Array:
	return incidents.filter(func(i: Dictionary) -> bool: return i["state"] in ["waiting", "enroute", "onscene"])


func _on_minute(now: int) -> void:
	if not NetSession.is_authority():
		return
	for incident in incidents:
		var state: String = incident["state"]
		if state == "enroute" and now >= int(incident["arrive"]):
			_arrive(incident, now)
		elif state == "onscene" and now >= int(incident["done"]):
			_resolve(incident)
		elif state == "waiting":
			if now - int(incident["created"]) > GIVE_UP:
				incident["state"] = "expired"
				counts["expired"] += 1
			elif now % 5 == 0:
				_dispatch(incident)
	while incidents.size() > HISTORY and not incidents[0]["state"] in ["waiting", "enroute", "onscene"]:
		incidents.pop_front()
	if now % 60 == 0:
		_generate()
		_check_registration()
	_study_tick()


func _generate() -> void:
	var shops := {}
	for b in economy.businesses.values():
		if b.type in ["shop", "restaurant", "factory"]:
			if not shops.has(b.settlement):
				shops[b.settlement] = []
			shops[b.settlement].append(b.id)
	for kind in RATES:
		for s in world.data.settlements:
			var risk: float = economy.society.weather.factor("fire") if kind == "fire" and economy.society != null else 1.0
			if _rng.randf() >= float(RATES[kind]) * risk / 24.0:
				continue
			if kind == "medical":
				var ids: Array = population.people.keys()
				var p: Person = population.people[ids[_rng.randi() % ids.size()]]
				var home: Dictionary = world.services.record(p.location)
				if not home.is_empty():
					report(kind, p.id, home["position"])
			elif shops.has(s["id"]):
				var list: Array = shops[s["id"]]
				var target: String = list[_rng.randi() % list.size()]
				report(kind, target, world.services.record(target)["position"], _rng.randi_range(100, 500))


## Police stop unregistered vehicles being driven in town.
func _check_registration() -> void:
	var transport = economy.transport
	if transport == null or transport.driving == "":
		return
	var v = transport.vehicles[transport.driving]
	@warning_ignore("integer_division")
	var today := GameClock.total_minutes / 1440
	if v.registered_until < today and not world.data.settlement_at(Vector2(v.x, v.z)).is_empty():
		economy.collect("player:wallet", "player:bank", "gov", FINES["registration"], "fine")
		counts["fines"] += 1


# ---- government counter and school

## The kind of building the player is standing in.
func _inside() -> Dictionary:
	return world.building_at(population.player.position)


func register_vehicle() -> String:
	var transport = economy.transport
	var v = transport.vehicle_of("player")
	if v == null or _inside().get("kind", "") != "town_hall":
		return "Own a vehicle and visit a town hall"
	if not NetSession.is_authority() or not economy.pay("player:wallet", "player:bank", "gov", Transport.REGISTRATION_FEE, "registration"):
		return "Registration costs %d" % Transport.REGISTRATION_FEE
	@warning_ignore("integer_division")
	var today := GameClock.total_minutes / 1440
	v.registered_until = maxi(v.registered_until, today) + 30
	return "Registered until day %d" % (v.registered_until + 1)


func claim_benefit() -> String:
	@warning_ignore("integer_division")
	var today := GameClock.total_minutes / 1440
	if _inside().get("kind", "") != "town_hall":
		return "Claim at a town hall"
	if economy.player_job != "" or benefit_day >= today or not NetSession.is_authority():
		return "Not eligible today"
	if not economy.ledger.transfer("gov", "player:wallet", BENEFIT, "benefit", "benefit:player:%d" % today):
		return "Not eligible today"
	benefit_day = today
	return "Received %d" % BENEFIT


func enroll() -> String:
	var here := _inside()
	# A school without a teacher hires one when somebody wants to study.
	if here.get("kind", "") == "school" and economy.staff(here["id"]) < 1:
		population.recruit_public(here["id"])
	if here.get("kind", "") != "school" or economy.staff(here["id"]) < 1:
		return "Visit a school that has teachers"
	if enrolled != "":
		return "Already enrolled"
	if economy.player_education >= 4:
		return "You have the highest level"
	if not NetSession.is_authority() or not economy.pay("player:wallet", "player:bank", "gov", TUITION, "tuition"):
		return "Tuition costs %d" % TUITION
	enrolled = here["id"]
	study = 0
	return "Enrolled. Attend for %d minutes" % STUDY_MINUTES


func _study_tick() -> void:
	if enrolled == "" or economy.staff(enrolled) < 1 or _inside().get("id", "") != enrolled:
		return
	study += 1
	if study >= STUDY_MINUTES:
		economy.player_education += 1
		enrolled = ""


# ---- persistence

func save_id() -> String:
	return "public"


func get_save_data() -> Dictionary:
	return {"incidents": incidents.duplicate(true), "counts": counts.duplicate(), "next_id": next_id,
		"enrolled": enrolled, "study": study, "benefit_day": benefit_day, "rng": str(_rng.state)}


func apply_save_data(data: Dictionary) -> void:
	incidents = []
	_routes = {}
	for entry in data.get("incidents", []):
		if entry is Dictionary and STATION_FOR.has(entry.get("kind", "")):
			incidents.append(entry.duplicate(true))
	var saved: Dictionary = data.get("counts", {})
	for key in saved:
		counts[key] = int(saved[key])
	next_id = int(data.get("next_id", 1))
	enrolled = str(data.get("enrolled", ""))
	study = int(data.get("study", 0))
	benefit_day = int(data.get("benefit_day", -1))
	_rng.state = str(data.get("rng", "0")).to_int()
	_restored = true


func after_load() -> void:
	if not _restored:
		reset()
	_restored = false
