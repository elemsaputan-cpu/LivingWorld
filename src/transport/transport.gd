extends Node
## Vehicles, fuel, maintenance, parking, buses and how residents choose to travel.
## Every charge goes through the economy's ledger.

const Vehicle := preload("res://src/transport/vehicle.gd")
const Economy := preload("res://src/economy/economy.gd")
const Population := preload("res://src/population/population.gd")
const Person := preload("res://src/population/person.gd")
const Household := preload("res://src/population/household.gd")
const Travel := preload("res://src/population/travel.gd")
const Player := preload("res://src/player/player.gd")
const Lanes := preload("res://src/transport/lanes.gd")
const CONFIG := "res://data/world/transport.json"
const WALK_LIMIT := 180.0
const WALK_PER_MINUTE := 5.0
## Longest a resident without money is away walking.
const LONG_WALK := 240
const BUS_PER_MINUTE := 40.0
const RIDE_SHARE := 22.0
const JEEP_PER_MINUTE := 18.0
const AVERAGE_WAIT := 6
const HEADWAY := 30
const DWELL := 3
const FIRST_BUS := 5 * 60
const LAST_BUS := 23 * 60
const PAID_PARKING := ["metropolis", "city", "commercial"]
const PARKING_FEE := 20
const PARKING_SPACES := 25
const REGISTRATION_FEE := 300
const TOW_FEE := 150
## Parking this close to a settlement centre is on the garage forecourt.
const FORECOURT := 20.0

var world: Node3D
var population: Population
var economy: Economy
var society: Node
var player: Player
var config := {}
var vehicles := {}
## id of the vehicle the player is in, or ""
var driving := ""
## bus journey: line, dir, dep, from, to, riding
var ticket := {}
var trips := {}
var _owned := {}
var _load := {}
var _legs: Array = []
var _lengths: Array = []
var _last := Vector3.ZERO
var _restored := false
var _rng := RandomNumberGenerator.new()


func setup(game_world: Node3D, residents: Population, money: Economy, avatar: Player) -> void:
	world = game_world
	population = residents
	economy = money
	player = avatar


func _ready() -> void:
	add_to_group("persist")
	config = JSON.parse_string(FileAccess.get_file_as_string(CONFIG))
	_build_lines()
	population.transport = self
	economy.transport = self
	reset()
	GameClock.minute_passed.connect(_on_minute)


func reset() -> void:
	vehicles = {}
	_owned = {}
	_load = {}
	ticket = {}
	driving = ""
	trips = {"walk": 0, "jeep": 0, "bus": 0, "scooter": 0, "car": 0}
	_rng.seed = world.data.world_seed + 401
	player.drive_speed = 0.0
	player.riding = false
	player.enclosed = false
	# A third of households already own something to get around on.
	for h in population.households.values():
		if _rng.randf() < 0.35:
			var type := "car" if _rng.randf() < 0.3 else "scooter"
			var home: Dictionary = world.services.record(h.home)
			_add_vehicle(type, h.id, Travel.door_point(home))


func spec(type: String) -> Dictionary:
	return config["vehicles"][type]


func vehicle_of(owner: String) -> Vehicle:
	var id: String = _owned.get(owner, "")
	return vehicles.get(id)


func _add_vehicle(type: String, owner: String, at: Vector3) -> Vehicle:
	var v := Vehicle.new()
	v.id = "v_" + owner
	v.type = type
	v.owner = owner
	v.fuel = float(spec(type)["tank"])
	v.registered_until = economy.last_closed + 30
	v.place(at)
	vehicles[v.id] = v
	_owned[owner] = v.id
	return v


func _tax(amount: int) -> int:
	@warning_ignore("integer_division")
	return amount * int(config["tax_percent"]) / 100


func remove_vehicle(owner: String) -> void:
	vehicles.erase(_owned.get(owner, ""))
	_owned.erase(owner)


# ---- how residents travel

func _congestion(settlement: String) -> float:
	return 1.0 + clampf((int(_load.get(settlement, 0)) - 15) / 40.0, 0.0, 1.0)


## The household vehicle, if this person may use it and it can make the trip.
func _usable(p: Person, h: Household, from: Dictionary, distance: float) -> Vehicle:
	var v := vehicle_of(h.id)
	if v == null or p.age < 19.0 or v.condition <= 5.0:
		return null
	if v.busy_until > GameClock.total_minutes and v.user != p.id:
		return null
	if from["id"] != (v.at if v.at != "" else h.home):
		return null
	var needed := distance / 1000.0 * float(spec(v.type)["per_km"])
	var fuel_money: float = economy.ledger.balance("hh:" + h.id) + economy.ledger.balance("sav:" + h.id)
	if v.fuel < needed and fuel_money < needed * int(config["fuel_price"]) * 2.0:
		return null
	return v


func _fare(same_settlement: bool, distance: float) -> int:
	return 8 if same_settlement else 10 + floori(distance / 200.0)


func _plan_mode(p: Person, h: Household, from: Dictionary, to: Dictionary) -> String:
	var distance := Travel.estimate(from, to)
	if distance <= WALK_LIMIT:
		return "walk"
	var v := _usable(p, h, from, distance)
	if v != null:
		return v.type
	var same: bool = from["settlement"] == to["settlement"]
	var funds: int = economy.ledger.balance("hh:" + h.id) + economy.ledger.balance("sav:" + h.id)
	if funds >= _fare(same, distance):
		return "jeep" if same else "bus"
	return "walk"


func _duration(mode: String, from: Dictionary, to: Dictionary) -> int:
	# Bad weather and worn roads slow every journey.
	var distance := Travel.estimate(from, to)
	if society != null:
		distance /= society.weather.factor("travel") * (0.6 + 0.4 * society.government.road_condition / 100.0)
	if mode == "walk":
		return clampi(ceili(distance / WALK_PER_MINUTE), 1, LONG_WALK)
	if mode == "jeep":
		return ceili(distance / JEEP_PER_MINUTE * _congestion(from["settlement"])) + AVERAGE_WAIT
	if mode == "bus":
		return ceili(distance / RIDE_SHARE) + AVERAGE_WAIT
	return maxi(1, ceili(distance / float(spec(mode)["npc_speed"]) * _congestion(from["settlement"])))


## Minutes a trip would take, without paying for it.
func estimate_minutes(p: Person, h: Household, from: Dictionary, to: Dictionary) -> int:
	return _duration(_plan_mode(p, h, from, to), from, to)


## Chooses a mode, pays what it costs and returns the minutes it takes.
func begin_trip(p: Person, h: Household, from: Dictionary, to: Dictionary) -> int:
	var mode := _plan_mode(p, h, from, to)
	var distance := Travel.estimate(from, to)
	var wallet: String = "hh:" + h.id
	var savings: String = "sav:" + h.id
	if mode in ["jeep", "bus"]:
		if not economy.pay(wallet, savings, "gov", _fare(mode == "jeep", distance), "fare"):
			mode = "walk"
	elif mode != "walk":
		var v := vehicle_of(h.id)
		var kind := spec(v.type)
		var needed := distance / 1000.0 * float(kind["per_km"])
		if v.fuel < maxf(needed, float(kind["tank"]) * 0.2):
			_fill(v, wallet, savings)
		if v.fuel < needed:
			mode = "walk"
		else:
			v.fuel -= needed
			v.condition = maxf(v.condition - distance / 1000.0 * float(kind["wear_per_km"]), 0.0)
			if v.condition < 40.0:
				_service(v, wallet, savings)
			v.place(Travel.door_point(to))
			v.at = to["id"]
			v.user = p.id
			v.busy_until = GameClock.total_minutes + _duration(mode, from, to)
			_load[from["settlement"]] = int(_load.get(from["settlement"], 0)) + 1
			var place: Dictionary = world.data.settlement(to["settlement"])
			if place["type"] in PAID_PARKING and to["id"] != h.home:
				economy.pay(wallet, savings, "gov", PARKING_FEE, "parking")
	p.mode = mode
	trips[mode] = int(trips[mode]) + 1
	return _duration(mode, from, to)


## Buys as much fuel as the tank takes and the account can pay for.
func _fill(v: Vehicle, wallet: String, savings: String) -> int:
	var price := int(config["fuel_price"])
	var funds: int = economy.ledger.balance(wallet) + economy.ledger.balance(savings)
	var per_litre := price + price * int(config["tax_percent"]) / 100.0
	var litres := mini(floori(float(spec(v.type)["tank"]) - v.fuel), floori(funds / per_litre))
	if litres <= 0:
		return 0
	var cost := litres * price
	if not economy.pay(wallet, savings, "world", cost, "fuel"):
		return 0
	economy.pay(wallet, savings, "gov", _tax(cost), "fuel tax")
	v.fuel += litres
	return litres


func repair_cost(v: Vehicle) -> int:
	return ceili((100.0 - v.condition) * int(spec(v.type)["repair"]))


func _service(v: Vehicle, wallet: String, savings: String) -> bool:
	var cost := repair_cost(v)
	if cost <= 0 or not economy.pay(wallet, savings, "world", cost, "maintenance"):
		return false
	v.condition = 100.0
	return true


## Once a day: registrations, public transport running costs and new purchases.
func daily(day: int) -> void:
	_load = {}
	economy.ledger.transfer("gov", "world", 600 * _legs.size(), "transit operations", "transit:%d" % day)
	var bought := 0
	for h in population.households.values():
		var wallet: String = "hh:" + h.id
		var savings: String = "sav:" + h.id
		var v := vehicle_of(h.id)
		if v != null:
			# Overnight the household brings the vehicle home and mends it if it can.
			v.at = ""
			v.place(Travel.door_point(world.services.record(h.home)))
			if v.condition < 40.0:
				_service(v, wallet, savings)
			if v.registered_until < day and economy.pay(wallet, savings, "gov", REGISTRATION_FEE, "registration"):
				v.registered_until = day + 30
			continue
		var funds: int = economy.ledger.balance(wallet) + economy.ledger.balance(savings)
		var type := "car" if funds > 20000 else "scooter"
		var price := int(spec(type)["price"])
		if bought < 3 and funds > price * 2 and economy.pay(wallet, savings, "world", price, "vehicle"):
			economy.pay(wallet, savings, "gov", _tax(price), "vehicle tax")
			_add_vehicle(type, h.id, Travel.door_point(world.services.record(h.home)))
			bought += 1


# ---- the player's vehicle

func buy(type: String) -> String:
	if not NetSession.is_authority():
		return "Only the host can sell"
	if vehicle_of("player") != null:
		return "You already own a vehicle"
	if _indoors():
		return "Step outside first"
	var price := int(spec(type)["price"])
	var funds: int = economy.ledger.balance("player:wallet") + economy.ledger.balance("player:bank")
	if funds < price + _tax(price):
		return "A %s costs %d" % [type, price + _tax(price)]
	economy.pay("player:wallet", "player:bank", "world", price, "vehicle")
	economy.pay("player:wallet", "player:bank", "gov", _tax(price), "vehicle tax")
	_add_vehicle(type, "player", player.position + Vector3(2.0, -0.9, 0.0))
	return "Bought a %s. Close this panel and tap DRIVE at the bottom right" % type


func sale_value(v: Vehicle) -> int:
	return floori(int(spec(v.type)["price"]) * 0.5 * v.condition / 100.0)


func sell() -> String:
	var v := vehicle_of("player")
	if v == null or driving != "" or not NetSession.is_authority():
		return "Park your vehicle before selling it"
	var value := sale_value(v)
	economy.ledger.transfer("world", "player:wallet", value, "vehicle sale")
	vehicles.erase(v.id)
	_owned.erase("player")
	return "Sold for %d" % value


func _indoors() -> bool:
	return not world.building_at(player.position).is_empty() and world.building_at(player.position)["kind"] != "field"


func near_own_vehicle() -> bool:
	var v := vehicle_of("player")
	return v != null and Vector2(v.x - player.position.x, v.z - player.position.z).length() < 10.0


func drive() -> String:
	if driving != "" or player.riding or not near_own_vehicle():
		return "Stand next to your vehicle"
	var v := vehicle_of("player")
	if _indoors():
		return "Step outside first"
	if v.condition <= 0.0:
		return "It has broken down. Repair it first"
	driving = v.id
	player.enclosed = v.type == "car"
	_last = player.position
	_update_speed(v)
	return "Driving"


func park() -> String:
	if driving == "":
		return "You are not driving"
	var v: Vehicle = vehicles[driving]
	v.place(player.position + Vector3(0.0, -0.9, 0.0))
	v.yaw = player.camera_yaw()
	driving = ""
	player.drive_speed = 0.0
	player.enclosed = false
	var at := Vector2(v.x, v.z)
	var place: Dictionary = world.data.settlement_at(at)
	var illegal: bool = world.data.road_clearance(at) < 0.0
	for s in world.data.settlements:
		if at.distance_to(s["center"]) < FORECOURT:
			illegal = false
	if not place.is_empty() and place["type"] in PAID_PARKING:
		if lot_used(place["id"]) >= PARKING_SPACES:
			illegal = true
		else:
			economy.pay("player:wallet", "player:bank", "gov", PARKING_FEE, "parking")
	if illegal and economy.services != null:
		economy.services.report("parking", v.id, v.position())
		return "Parked illegally"
	return "Parked"


## Spaces taken by residents who drove in and are still away from home.
func lot_used(settlement: String) -> int:
	var used := 0
	for p in population.people.values():
		if p.mode in ["car", "scooter"] and p.location != population.households[p.household].home:
			if world.services.record(p.location).get("settlement", "") == settlement:
				used += 1
	return used


func _update_speed(v: Vehicle) -> void:
	var speed := float(spec(v.type)["speed"])
	if v.fuel <= 0.0 or v.condition <= 0.0 or player.position.y < -0.3:
		speed = 1.5
	elif v.condition < 30.0:
		speed *= 0.5
	player.drive_speed = speed


## Within 20 m of a settlement centre there is a fuel pump and garage.
func at_garage() -> bool:
	var v := vehicle_of("player")
	if v == null:
		return false
	for s in world.data.settlements:
		var center: Vector2 = s["center"]
		if center.distance_to(Vector2(v.x, v.z) if driving == "" else Vector2(player.position.x, player.position.z)) < 20.0:
			return true
	return false


func refuel() -> String:
	if not NetSession.is_authority() or not at_garage():
		return "Take your vehicle to a settlement centre"
	var v := vehicle_of("player")
	var litres := _fill(v, "player:wallet", "player:bank")
	if driving != "":
		_update_speed(v)
	return "Added %d litres" % litres if litres > 0 else "No fuel bought"


func repair() -> String:
	if not NetSession.is_authority() or not at_garage():
		return "Take your vehicle to a settlement centre"
	var v := vehicle_of("player")
	var cost := repair_cost(v)
	if not _service(v, "player:wallet", "player:bank"):
		return "Repair costs %d" % cost
	if driving != "":
		_update_speed(v)
	return "Repaired for %d" % cost


func tow() -> String:
	var v := vehicle_of("player")
	if v == null or driving != "" or not NetSession.is_authority():
		return "Nothing to tow"
	if _indoors():
		return "Step outside first"
	if not economy.pay("player:wallet", "player:bank", "world", TOW_FEE, "towing"):
		return "Towing costs %d" % TOW_FEE
	v.place(player.position + Vector3(2.0, -0.9, 0.0))
	return "Your vehicle was brought to you"


# ---- buses

func _build_lines() -> void:
	_legs = []
	_lengths = []
	for line in config["lines"]:
		var legs: Array = []
		var stops: Array = line["stops"]
		for i in stops.size() - 1:
			var path: PackedVector3Array = world.roads.route(stop_position(stops[i]), stop_position(stops[i + 1]))
			legs.append([path, maxi(1, ceili(Travel.length_of(path) / BUS_PER_MINUTE)), Travel.distances(path)])
		_legs.append(legs)


func stop_position(settlement: String) -> Vector3:
	var s: Dictionary = world.data.settlement(settlement)
	var center: Vector2 = s["center"]
	return Vector3(center.x, float(s["elevation"]), center.y)


## Stops in travel order; dir is 1 outward, -1 back.
func stops_of(line: int, dir: int) -> Array:
	var stops: Array = config["lines"][line]["stops"].duplicate()
	if dir < 0:
		stops.reverse()
	return stops


func _leg(line: int, dir: int, index: int) -> Array:
	var legs: Array = _legs[line]
	return legs[index] if dir > 0 else legs[legs.size() - 1 - index]


## Minutes after departure at which a bus reaches the numbered stop.
func offset(line: int, dir: int, index: int) -> int:
	var total := 0
	for i in index:
		total += DWELL + int(_leg(line, dir, i)[1])
	return total


func bus_position(line: int, dir: int, departure: int, now: float) -> Vector3:
	var elapsed := now - departure
	var count: int = _legs[line].size()
	for i in count:
		if elapsed < DWELL:
			return stop_position(stops_of(line, dir)[i])
		elapsed -= DWELL
		var leg := _leg(line, dir, i)
		if elapsed < int(leg[1]):
			var fraction: float = elapsed / int(leg[1])
			return Travel.point_at(leg[0], leg[2], fraction if dir > 0 else 1.0 - fraction)
		elapsed -= int(leg[1])
	return stop_position(stops_of(line, dir)[count])


## Direction a bus faces, looking past its wait when it is standing at a stop.
func bus_heading(line: int, dir: int, departure: int, now: float) -> Vector3:
	for span in [0.2, 1.0, 4.0]:
		var move := bus_position(line, dir, departure, now + span) - bus_position(line, dir, departure, now - 0.2)
		move.y = 0.0
		if move.length() > 0.5:
			return move.normalized()
	return Vector3.FORWARD


## The first departure still to leave the given stop, within service hours.
func next_departure(line: int, dir: int, index: int, now: int) -> int:
	var reach := offset(line, dir, index) + DWELL
	var departure := floori(float(now - reach) / HEADWAY) * HEADWAY + HEADWAY
	while departure % 1440 < FIRST_BUS or departure % 1440 > LAST_BUS:
		departure += HEADWAY
	return departure


## The stop the player is standing at, or "".
func stop_here() -> String:
	for s in world.data.settlements:
		var center: Vector2 = s["center"]
		if center.distance_to(Vector2(player.position.x, player.position.z)) < 16.0:
			return s["id"]
	return ""


## Settlements reachable by one bus from a stop.
func destinations(from: String) -> Array:
	var found: Array = []
	for line in config["lines"]:
		if from in line["stops"]:
			for stop in line["stops"]:
				if stop != from and not stop in found:
					found.append(stop)
	return found


func board(to: String) -> String:
	var from := stop_here()
	if from == "" or driving != "" or not ticket.is_empty():
		return "Stand at a bus stop (settlement centre)"
	for line in config["lines"].size():
		var stops: Array = config["lines"][line]["stops"]
		var a := stops.find(from)
		var b := stops.find(to)
		if a < 0 or b < 0 or a == b:
			continue
		var dir := 1 if b > a else -1
		var ai: int = a if dir > 0 else stops.size() - 1 - a
		var bi: int = b if dir > 0 else stops.size() - 1 - b
		var departure := next_departure(line, dir, ai, GameClock.total_minutes)
		ticket = {"line": line, "dir": dir, "dep": departure, "from": ai, "to": bi, "riding": false}
		var wait := maxi(departure + offset(line, dir, ai) - GameClock.total_minutes, 0)
		return "Waiting: bus in %d minutes" % wait
	return "No direct bus there"


func get_off() -> String:
	if ticket.is_empty():
		return "You are not travelling by bus"
	if ticket["riding"]:
		_leave_bus(player.position)
		return "You got off"
	ticket = {}
	return "You stopped waiting"


func _leave_bus(at: Vector3) -> void:
	ticket = {}
	player.riding = false
	var ground: float = world.data.height_at(at.x, at.z)
	player.position = Vector3(at.x, maxf(at.y, ground) + 1.2, at.z)
	player.velocity = Vector3.ZERO
	world.ensure_ground(player.position)


func _physics_process(_delta: float) -> void:
	if driving != "":
		_drive_tick()
	if ticket.is_empty():
		return
	var line := int(ticket["line"])
	var dir := int(ticket["dir"])
	var departure := int(ticket["dep"])
	var now := GameClock.now_precise()
	var leaves := departure + offset(line, dir, int(ticket["from"]))
	if not ticket["riding"]:
		if now < leaves:
			return
		# Time can be skipped past a bus. It does not wait; take the next one.
		if now > leaves + DWELL + 1:
			ticket["dep"] = next_departure(line, dir, int(ticket["from"]), GameClock.total_minutes)
			return
		var from := stop_position(stops_of(line, dir)[int(ticket["from"])])
		# Missing the bus by walking away cancels the ticket.
		if from.distance_to(Vector3(player.position.x, from.y, player.position.z)) > 25.0:
			ticket = {}
			return
		var away := from.distance_to(stop_position(stops_of(line, dir)[int(ticket["to"])]))
		if not economy.pay("player:wallet", "player:bank", "gov", _fare(false, away), "fare"):
			ticket = {}
			return
		ticket["riding"] = true
		player.riding = true
	if now >= departure + offset(line, dir, int(ticket["to"])):
		_leave_bus(stop_position(stops_of(line, dir)[int(ticket["to"])]) + Vector3(3.0, 0.0, 3.0))
	else:
		player.position = bus_position(line, dir, departure, now) + Lanes.side(bus_heading(line, dir, departure, now)) + Vector3(0.0, 1.6, 0.0)


func _drive_tick() -> void:
	var v: Vehicle = vehicles[driving]
	# Vehicles do not fit through doorways.
	if _indoors():
		player.position = Vector3(_last.x, player.position.y, _last.z)
		player.velocity = Vector3.ZERO
	var moved := Vector2(player.position.x - _last.x, player.position.z - _last.z).length()
	_last = player.position
	v.place(player.position + Vector3(0.0, -0.9, 0.0))
	v.yaw = player.camera_yaw()
	# Loading or recovery jumps are not driving.
	if moved > 5.0:
		return
	var kind := spec(v.type)
	v.fuel = maxf(v.fuel - moved / 1000.0 * float(kind["per_km"]), 0.0)
	v.condition = maxf(v.condition - moved / 1000.0 * float(kind["wear_per_km"]), 0.0)
	_update_speed(v)


func _on_minute(now: int) -> void:
	if now % 30 == 0:
		_load = {}


# ---- persistence

func save_id() -> String:
	return "transport"


func get_save_data() -> Dictionary:
	var list: Array = []
	for v in vehicles.values():
		list.append(v.to_data())
	return {"vehicles": list, "driving": driving, "ticket": ticket.duplicate(), "trips": trips.duplicate()}


func validate_save_data(data: Dictionary) -> bool:
	if not data.get("vehicles") is Array:
		return false
	for entry in data["vehicles"]:
		if not entry is Dictionary or float(entry.get("fuel", 0.0)) < 0.0:
			return false
		if not config["vehicles"].has(entry.get("type", "")):
			return false
	return true


func apply_save_data(data: Dictionary) -> void:
	vehicles = {}
	_owned = {}
	for entry in data["vehicles"]:
		var v := Vehicle.new()
		v.apply_data(entry)
		vehicles[v.id] = v
		_owned[v.owner] = v.id
	var saved_trips: Dictionary = data.get("trips", {})
	for mode in saved_trips:
		trips[mode] = int(saved_trips[mode])
	ticket = data.get("ticket", {}).duplicate()
	if not ticket.is_empty() and (int(ticket.get("line", -1)) < 0 or int(ticket.get("line", -1)) >= _legs.size()):
		ticket = {}
	driving = str(data.get("driving", ""))
	if not vehicles.has(driving):
		driving = ""
	_restored = true


func after_load() -> void:
	if not _restored:
		reset()
	_restored = false
	player.drive_speed = 0.0
	player.enclosed = driving != "" and vehicles[driving].type == "car"
	player.riding = not ticket.is_empty() and bool(ticket["riding"])
	_last = player.position
	if driving != "":
		_update_speed(vehicles[driving])
