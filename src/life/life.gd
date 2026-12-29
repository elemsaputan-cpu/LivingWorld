extends Node
## The player's own life: identity, needs, home, daily actions and friendships.
## Needs only run once a character has been created.

const Economy := preload("res://src/economy/economy.gd")
const Population := preload("res://src/population/population.gd")
const Person := preload("res://src/population/person.gd")
const Player := preload("res://src/player/player.gd")
const Avatar := preload("res://src/player/avatar.gd")
const NEEDS := ["hunger", "thirst", "energy", "hygiene", "fun", "health"]
const RENT := {"house": 100, "farmhouse": 70, "apartment": 90}
const DEPOSIT_DAYS := 3
const WATER_PRICE := 5
const TREATMENT_FEE := 200
const COLLAPSE_FEE := 300
const FRIEND := 40.0

var world: Node3D
var population: Population
var economy: Economy
var player: Player
var created := false
var full_name := "New Resident"
var look := Avatar.DEFAULT.duplicate()
var needs := {}
var home := ""
var friends := {}
var first_person := false
var sleeping := false
## true while time away is replayed, so needs stay as you left them
var away := false
## message for the screen, set when something happens on its own
var notice := ""
var _restored := false


func setup(game_world: Node3D, residents: Population, money: Economy, avatar: Player) -> void:
	world = game_world
	population = residents
	economy = money
	player = avatar


func _ready() -> void:
	add_to_group("persist")
	economy.life = self
	_fresh_needs()
	GameClock.minute_passed.connect(_on_minute)


func _fresh_needs() -> void:
	needs = {"hunger": 90.0, "thirst": 90.0, "energy": 90.0, "hygiene": 90.0, "fun": 80.0, "health": 100.0}


func create(name_text: String, appearance: Dictionary) -> void:
	full_name = name_text.strip_edges().left(32) if name_text.strip_edges() != "" else "New Resident"
	look = appearance.duplicate()
	created = true
	player.avatar.apply(look)


func change(need: String, amount: float) -> void:
	needs[need] = clampf(float(needs[need]) + amount, 0.0, 100.0)
	_apply_effects()


# ---- consequences

func speed_factor() -> float:
	if needs["energy"] < 10.0 or needs["hunger"] < 10.0 or needs["thirst"] < 10.0:
		return 0.6
	return 1.0


func can_work() -> bool:
	return not created or (needs["energy"] >= 10.0 and needs["hunger"] >= 5.0 and needs["thirst"] >= 5.0)


func presentable() -> bool:
	return not created or needs["hygiene"] >= 25.0


func _apply_effects() -> void:
	player.speed_factor = speed_factor() if created else 1.0
	player.can_run = not created or needs["energy"] >= 10.0


func _on_minute(_now: int) -> void:
	if away or not created or not NetSession.is_authority():
		return
	var running: bool = player.mode == 1 and Vector2(player.velocity.x, player.velocity.z).length() > 5.0
	var effort := 2.0 if running else 1.0
	var rest := 0.3 if sleeping else 1.0
	needs["hunger"] = maxf(needs["hunger"] - 0.07 * rest, 0.0)
	needs["thirst"] = maxf(needs["thirst"] - 0.09 * rest, 0.0)
	needs["energy"] = clampf(needs["energy"] + (0.22 if sleeping else -0.06 * effort), 0.0, 100.0)
	needs["hygiene"] = maxf(needs["hygiene"] - 0.04 * effort * rest, 0.0)
	if not sleeping:
		needs["fun"] = maxf(needs["fun"] - 0.04, 0.0)
	if needs["hunger"] < 5.0 or needs["thirst"] < 5.0 or needs["energy"] < 2.0:
		needs["health"] = maxf(needs["health"] - 0.08, 0.0)
	elif needs["hunger"] > 40.0 and needs["thirst"] > 40.0:
		needs["health"] = minf(needs["health"] + 0.01, 100.0)
	_apply_effects()
	if needs["health"] <= 5.0:
		_collapse()


## Too ill to go on: taken to the nearest hospital and billed.
func _collapse() -> void:
	var hospital := nearest_building("hospital")
	if not hospital.is_empty():
		if economy.transport != null and economy.transport.driving != "":
			economy.transport.park()
		player.position = hospital["position"] + Vector3(0.0, 1.2, 0.0)
		player.velocity = Vector3.ZERO
		world.ensure_ground(player.position)
	economy.collect("player:wallet", "player:bank", "gov", COLLAPSE_FEE, "medical fee")
	needs["health"] = 60.0
	for need in ["hunger", "thirst", "energy"]:
		needs[need] = maxf(needs[need], 60.0)
	_apply_effects()
	notice = "You collapsed and woke up in hospital. Fee: %d" % COLLAPSE_FEE


# ---- places

func inside() -> Dictionary:
	return world.building_at(player.position)


func nearest_building(kind: String, vacant: bool = false) -> Dictionary:
	var best := {}
	var best_distance := INF
	for list in world.layout.buildings_by_chunk.values():
		for record in list:
			if record["kind"] != kind or (vacant and world.services.vacancies(record["id"]) <= 0):
				continue
			var distance: float = player.position.distance_squared_to(record["position"])
			if distance < best_distance:
				best_distance = distance
				best = record
	return best


func at_home() -> bool:
	return home != "" and inside().get("id", "") == home


func in_park() -> bool:
	var at := Vector2(player.position.x, player.position.z)
	var center: Vector2i = world.data.chunk_key(at)
	# A park may spill into the neighbouring chunk.
	for x in [-1, 0, 1]:
		for z in [-1, 0, 1]:
			for record in world.layout.buildings_in_chunk(center + Vector2i(x, z)):
				var p: Vector3 = record["position"]
				var size: Vector3 = record["size"]
				if record["kind"] == "park" and absf(at.x - p.x) < size.x * 0.5 and absf(at.y - p.z) < size.z * 0.5:
					return true
	return false


# ---- daily actions

func eat() -> String:
	if economy.player_food < 1:
		return "You have no meals. Buy food at a shop"
	economy.player_food -= 1
	change("hunger", 40.0)
	change("thirst", 5.0)
	return "You ate a meal"


func buy_meal() -> String:
	var here := inside()
	if here.is_empty() or economy.sell(here["id"], "player:wallet", "food", 1) != 1:
		return "No meal available here"
	change("hunger", 40.0)
	change("thirst", 25.0)
	return "You bought a meal and ate it"


## Water is free at home, in parks and public buildings, and sold in shops.
func drink() -> String:
	var here := inside()
	var kind: String = here.get("kind", "")
	if at_home() or in_park() or kind in ["school", "town_hall", "hospital", "clinic"]:
		change("thirst", 60.0)
		return "You drank some water"
	if kind in ["shop", "market"] and economy.business(here["id"]) != null:
		if economy.pay("player:wallet", "player:bank", "biz:" + here["id"], WATER_PRICE, "sale"):
			change("thirst", 60.0)
			return "You bought a drink for %d" % WATER_PRICE
		return "You cannot afford a drink"
	return "There is no water here"


func sleep() -> String:
	var indoors := at_home()
	if not indoors and not in_park():
		return "Sleep at your home, or rough in a park"
	var minute := GameClock.total_minutes % 1440
	var until := (390 - minute + 1440) % 1440
	var length := clampi(until, 120, 480) if indoors else 240
	sleeping = true
	GameClock.advance(length)
	sleeping = false
	if not indoors:
		needs["energy"] = minf(needs["energy"], 70.0)
		change("hygiene", -20.0)
		change("health", -3.0)
		return "You slept rough for %d hours" % (length / 60)
	return "You slept for %d hours" % (length / 60)


func shower() -> String:
	if not at_home():
		return "You need your own home to wash"
	GameClock.advance(15)
	change("hygiene", 100.0)
	return "You washed"


func relax() -> String:
	var park := in_park()
	if not park and not at_home():
		return "Relax at home or in a park"
	GameClock.advance(60)
	change("fun", 40.0 if park else 20.0)
	return "You relaxed for an hour"


func treat() -> String:
	var here := inside()
	if not here.get("kind", "") in ["hospital", "clinic"]:
		return "Visit a hospital or clinic"
	if economy.business(here["id"]) == null or not economy.pay("player:wallet", "player:bank", "biz:" + here["id"], TREATMENT_FEE, "medical fee"):
		return "Treatment costs %d" % TREATMENT_FEE
	change("health", 100.0)
	return "You were treated for %d" % TREATMENT_FEE


## The closest resident within speaking distance, or null.
func neighbour() -> Person:
	var best: Person = null
	var best_distance := 6.0
	for p in population.people.values():
		if population.tiers.get(p.id, 2) != 0:
			continue
		var distance: float = population.position_of(p).distance_to(player.position)
		if distance < best_distance:
			best_distance = distance
			best = p
	return best


func chat() -> String:
	var p := neighbour()
	if p == null:
		return "Nobody is close enough to talk to"
	GameClock.advance(10)
	var gain := 8.0 if needs["hygiene"] >= 20.0 else 2.0
	friends[p.id] = minf(float(friends.get(p.id, 0.0)) + gain, 100.0)
	p.fun = minf(p.fun + 5.0, 100.0)
	change("fun", 8.0)
	var bond := "friend" if friends[p.id] >= FRIEND else "acquaintance"
	return "You chatted with %s (%s %d)" % [p.full_name(), bond, int(friends[p.id])]


# ---- home

func rent_of(record: Dictionary) -> int:
	return int(RENT.get(record.get("kind", ""), 0))


func rent(id: String) -> String:
	var record: Dictionary = world.services.record(id)
	var price := rent_of(record)
	if price <= 0 or world.services.vacancies(id) <= 0:
		return "Nothing to rent here"
	if home != "":
		return "Give up your current home first"
	if not economy.pay("player:wallet", "player:bank", "landlords", price * DEPOSIT_DAYS, "deposit"):
		return "You need a deposit of %d" % (price * DEPOSIT_DAYS)
	if not world.services.move_in(id, "player"):
		return "Nothing to rent here"
	home = id
	return "This is now your home. Rent is %d a day" % price


func leave_home() -> String:
	if home == "" or not NetSession.is_authority():
		return "You have no home to leave"
	world.services.move_out("player")
	home = ""
	return "You moved out"


## Called once a day by the economy.
func daily() -> void:
	if home != "":
		economy.collect("player:wallet", "player:bank", "landlords", rent_of(world.services.record(home)), "rent")


func reregister() -> void:
	if home != "":
		world.services.move_in(home, "player")


# ---- persistence

func save_id() -> String:
	return "life"


func get_save_data() -> Dictionary:
	return {"created": created, "name": full_name, "look": look.duplicate(), "needs": needs.duplicate(),
		"home": home, "friends": friends.duplicate(), "first_person": first_person}


func apply_save_data(data: Dictionary) -> void:
	created = bool(data.get("created", false))
	full_name = str(data.get("name", full_name))
	var saved_look: Variant = data.get("look")
	if saved_look is Dictionary:
		look = saved_look.duplicate()
	_fresh_needs()
	var saved_needs: Variant = data.get("needs")
	if saved_needs is Dictionary:
		for need in NEEDS:
			var value: Variant = saved_needs.get(need)
			if value is float or value is int:
				needs[need] = clampf(float(value), 0.0, 100.0)
	home = str(data.get("home", ""))
	var saved_friends: Variant = data.get("friends")
	friends = saved_friends.duplicate() if saved_friends is Dictionary else {}
	first_person = bool(data.get("first_person", false))
	_restored = true


func after_load() -> void:
	# A save from before this feature keeps the current character, without a home.
	if not _restored:
		home = ""
	_restored = false
	reregister()
	player.avatar.apply(look)
	player.set_first_person(first_person)
	_apply_effects()
