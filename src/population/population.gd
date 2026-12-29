extends Node
## Owns every resident and simulates them at three levels of detail.
## FULL: near the player, every game minute, shown on screen.
## SIMPLE: in the player's area, every 10 minutes.
## STATISTICAL: far away, hourly averages; unnamed households are totals only.

const Person := preload("res://src/population/person.gd")
const Household := preload("res://src/population/household.gd")
const Routine := preload("res://src/population/routine.gd")
const Travel := preload("res://src/population/travel.gd")
const Generator := preload("res://src/population/generator.gd")
const Calendar := preload("res://src/world/calendar.gd")
enum Tier { FULL, SIMPLE, STATISTICAL }
const INTERVALS := [1, 10, 60]
const FULL_RADIUS := 160.0
const SIMPLE_RADIUS := 900.0
const FULL_LIMIT := 80
const DAYS_PER_YEAR := Calendar.DAYS_PER_YEAR * 1.0
const WAGES := {"shop": 70, "market": 75, "office": 120, "factory": 85, "warehouse": 80, "barn": 65, "field": 65, "school": 100, "clinic": 110, "town_hall": 100, "police": 110, "fire": 105, "hospital": 130}
const SKILLS := {"shop": "trade", "market": "trade", "office": "administration", "factory": "manufacturing", "warehouse": "logistics", "barn": "farming", "field": "farming", "school": "teaching", "clinic": "care", "town_hall": "administration", "police": "public safety", "fire": "public safety", "hospital": "care"}

var world: Node3D
var player: Node3D
var people := {}
var households := {}
var tiers := {}
## set by the economy node when it joins the scene
var economy: Node
var transport: Node
const NEW_COUNTERS := {"wages_paid": 0.0, "meals_bought": 0, "trips": 0, "friendships": 0, "career_moves": 0, "layoffs": 0}
var counters := NEW_COUNTERS.duplicate()
var households_per_settlement := Generator.HOUSEHOLDS_PER_SETTLEMENT
var worst_minute_usec := 0
var _due: Array = []
var _day := 0
var society: Node
## true while time away is being replayed: everyone uses the cheapest level
var coarse := false
var next_person := 0
var next_household := 0
var _order: Array = []
var _occupants := {}
var _places := {}
var _near_cache := {}
var _rng := RandomNumberGenerator.new()


func setup(game_world: Node3D, focus: Node3D) -> void:
	world = game_world
	player = focus


func _ready() -> void:
	add_to_group("persist")
	_rng.seed = world.data.world_seed
	_index_places()
	_populate()
	GameClock.minute_passed.connect(_on_minute)


func _populate() -> void:
	var generator := Generator.new()
	generator.households_per_settlement = households_per_settlement
	generator.generate(world)
	people = generator.people
	households = generator.households
	next_person = generator.next_person
	next_household = generator.next_household
	counters = NEW_COUNTERS.duplicate()
	tiers = {}
	@warning_ignore("integer_division")
	_day = GameClock.total_minutes / 1440
	for p in people.values():
		p.updated = GameClock.total_minutes
	_register()
	for p in people.values():
		if p.stage() == "adult":
			_find_job(p)
	retier()


## Regenerates residents at another scale. Used to measure performance.
func rebuild(per_settlement: int) -> void:
	households_per_settlement = per_settlement
	world.services.apply_save_data({})
	_populate()
	if economy != null:
		economy.reset()


func total_money() -> float:
	var total := 0.0
	for h in households.values():
		total += h.money
	return total


## Should be zero: the ledger's accounts always sum to nothing.
func ledger_error() -> float:
	return float(economy.ledger.imbalance()) if economy != null else 0.0


func nearest_shop(home: String) -> String:
	return _nearest("shop", home)


func record(id: String) -> Dictionary:
	return world.services.record(id)


## Where a person is right now, including partway through a trip.
func position_of(p: Person) -> Vector3:
	var to := record(p.location)
	if to.is_empty():
		return Vector3.ZERO
	if p.activity != "travel":
		return to["position"]
	var from := record(p.from_location)
	if from.is_empty():
		return to["position"]
	var fraction := clampf((GameClock.now_precise() - p.depart) / maxf(p.arrive - p.depart, 1.0), 0.0, 1.0)
	return from["position"].lerp(to["position"], fraction)


## Only the few nearest need sorting. Each person keeps the same update slot,
## so changing tiers never starves anyone of updates.
func retier() -> void:
	var focus := player.position
	var near: Array = []
	_due = []
	for interval in INTERVALS:
		var slots: Array = []
		for i in interval:
			slots.append([])
		_due.append(slots)
	for p in people.values():
		var distance := position_of(p).distance_to(focus)
		if coarse:
			tiers[p.id] = Tier.STATISTICAL
		elif distance <= FULL_RADIUS:
			near.append([distance, p.id])
		else:
			tiers[p.id] = Tier.SIMPLE if distance <= SIMPLE_RADIUS else Tier.STATISTICAL
	near.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	for i in near.size():
		tiers[near[i][1]] = Tier.FULL if i < FULL_LIMIT else Tier.SIMPLE
	for id in people:
		var tier: int = tiers[id]
		_due[tier][int(id.substr(1)) % int(INTERVALS[tier])].append(id)


func tier_count(tier: int) -> int:
	return tiers.values().count(tier)


func _on_minute(now: int) -> void:
	if not NetSession.is_authority():
		return
	@warning_ignore("integer_division")
	var day := now / 1440
	if day > _day:
		_day = day
		_new_day()
	var started := Time.get_ticks_usec()
	if now % 10 == 0:
		retier()
	# Each slower tier is split into slots so no minute updates everyone.
	for tier in _due.size():
		for id in _due[tier][now % int(INTERVALS[tier])]:
			if tier == Tier.STATISTICAL:
				_average(people[id], now)
			else:
				_simulate(people[id], now)
	worst_minute_usec = maxi(worst_minute_usec, Time.get_ticks_usec() - started)


func _simulate(p: Person, now: int) -> void:
	var h: Household = households[p.household]
	var elapsed := clampi(now - p.updated, 0, 180)
	p.updated = now
	_apply_time(p, h, now, elapsed)
	if p.activity == "travel":
		if now < p.arrive:
			return
		_begin(p, h, p.next_activity, p.next_minutes, now)
		return
	# Urgent needs may interrupt; otherwise finish what was started.
	if now < p.until and p.thirst > 15.0 and p.hunger > 10.0:
		return
	var places := _places_for(p, h)
	var kind: String = record(p.job).get("kind", "")
	var choice := Routine.choose(p, h, now, places, kind)
	var target: String = choice[1]
	if target == p.location or record(p.location).is_empty():
		p.location = target
		_begin(p, h, choice[0], choice[2], now)
	else:
		_leave(p)
		p.from_location = p.location
		p.location = target
		p.next_activity = choice[0]
		p.next_minutes = choice[2]
		p.activity = "travel"
		p.depart = now
		if transport != null:
			p.arrive = now + transport.begin_trip(p, h, record(p.from_location), record(target))
		else:
			p.arrive = now + Travel.minutes(Travel.estimate(record(p.from_location), record(target)))
		counters["trips"] += 1


## Effects of the time just spent on whatever the person was doing.
func _apply_time(p: Person, h: Household, now: int, elapsed: int) -> void:
	var asleep := p.activity == "sleep"
	p.hunger = clampf(p.hunger - elapsed * (0.05 if asleep else 0.1), 0.0, 100.0)
	p.thirst = clampf(p.thirst - elapsed * (0.05 if asleep else 0.14), 0.0, 100.0)
	p.energy = clampf(p.energy + elapsed * (0.22 if asleep else -0.085), 0.0, 100.0)
	p.hygiene = clampf(p.hygiene - elapsed * 0.05, 0.0, 100.0)
	p.fun = clampf(p.fun - elapsed * (0.0 if asleep else 0.06), 0.0, 100.0)
	match p.activity:
		"socialise":
			p.fun = minf(p.fun + elapsed * 1.0, 100.0)
			_meet(p, elapsed * 0.4)
		"relax", "rest", "play":
			p.fun = minf(p.fun + elapsed * 0.4, 100.0)
		"work":
			_work(p, h, elapsed)
		"study", "study at school":
			# A school without teachers teaches nothing.
			if p.activity == "study" or world.services.open_jobs(p.location) < int(record(p.location).get("jobs", 0)):
				_learn(p, elapsed)
			if p.activity == "study at school":
				_meet(p, elapsed * 0.1)
		"hospital care":
			p.health = minf(p.health + elapsed * 0.5, 100.0)
		"see a doctor":
			p.health = minf(p.health + elapsed * 1.0, 100.0)
	if p.hunger < 5.0 or p.energy < 5.0:
		p.health = maxf(p.health - elapsed * 0.02, 1.0)
	elif p.hunger > 40.0 and p.energy > 30.0:
		p.health = minf(p.health + elapsed * 0.005, 100.0)


func _work(p: Person, h: Household, elapsed: int) -> void:
	# Earned now, paid by the employer at the daily close.
	# Qualifications earn more; poor health gets less done.
	var floor_wage: int = society.government.minimum_wage if society != null else 0
	var pay: float = maxi(p.wage, floor_wage) * elapsed / 60.0 * (1.0 + 0.06 * maxi(p.education - 1, 0))
	p.due += pay
	p.earned += pay
	if economy != null:
		economy.add_hours(p.job, elapsed / 60.0 * (1.0 if p.health >= 50.0 else 0.6))
	p.experience += elapsed
	var skill: String = SKILLS.get(record(p.job).get("kind", ""), "general")
	p.skills[skill] = float(p.skills.get(skill, 0.0)) + elapsed / 600.0
	if p.experience >= 2400.0 * (p.job_level + 1) and p.job_level < 5:
		p.job_level += 1
		p.wage = roundi(p.wage * 1.1)
		p.remember(_day + 1, "promoted to level %d" % p.job_level)
	_meet(p, elapsed * 0.08)


func _learn(p: Person, elapsed: int) -> void:
	p.study += elapsed
	if p.study >= 3000.0 and p.education < 4:
		p.study = 0.0
		p.education += 1
		p.remember(_day + 1, "reached education level %d" % p.education)


## One-off effects at the start of an activity.
func _begin(p: Person, h: Household, activity: String, length: int, now: int) -> void:
	p.activity = activity
	p.until = now + length
	_enter(p)
	match activity:
		"drink":
			p.thirst = 100.0
		"eat":
			if h.pantry >= 1.0:
				h.pantry -= 1.0
				p.hunger = minf(p.hunger + 65.0, 100.0)
			elif economy != null and economy.sell(_nearest("shop", h.home), "hh:" + h.id, "food", 1) == 1:
				p.hunger = minf(p.hunger + 55.0, 100.0)
			else:
				p.hunger = minf(p.hunger + 35.0, 100.0)
				p.remember(_day + 1, "relied on food relief")
			p.thirst = minf(p.thirst + 30.0, 100.0)
		"buy food":
			_shop(h, p.location)
			p.hunger = minf(p.hunger + 10.0, 100.0)
		"see a doctor":
			if economy != null:
				economy.pay_fee("hh:" + h.id, p.location, 60)
		"wash":
			p.hygiene = 100.0
		"clean the house":
			h.cleanliness = minf(h.cleanliness + 45.0, 100.0)


func _shop(h: Household, shop: String) -> void:
	if economy == null:
		return
	var meals: int = economy.sell(shop, "hh:" + h.id, "food", h.members.size() * 6)
	h.pantry += meals
	counters["meals_bought"] += meals
	if h.supplies < h.members.size() * 2.0:
		h.supplies += economy.sell(shop, "hh:" + h.id, "goods", h.members.size() * 2)


func _meet(p: Person, amount: float) -> void:
	var here: Dictionary = _occupants.get(p.location, {})
	if here.size() < 2:
		return
	var ids := here.keys()
	var other_id: String = ids[_rng.randi() % ids.size()]
	if other_id == p.id:
		return
	var other: Person = people[other_id]
	if other.household == p.household:
		return
	var warmth := 0.5 + float(p.traits["sociability"])
	if p.bond(other.id, amount * warmth):
		p.remember(_day + 1, "became friends with %s" % other.full_name())
		counters["friendships"] += 1
	if other.bond(p.id, amount * warmth):
		other.remember(_day + 1, "became friends with %s" % p.full_name())
	if p.spouse == "" and other.spouse == "" and p.age >= 20.0 and other.age >= 20.0 and absf(p.age - other.age) < 10.0 and float(p.friends.get(other.id, 0.0)) >= 85.0:
		p.spouse = other.id
		other.spouse = p.id
		p.remember(_day + 1, "began a partnership with %s" % other.full_name())
		other.remember(_day + 1, "began a partnership with %s" % p.full_name())


## Cheap hourly estimate for people far from the player.
func _average(p: Person, now: int) -> void:
	var h: Household = households[p.household]
	var elapsed := clampi(now - p.updated, 0, 180)
	p.updated = now
	# A patient stays in hospital until treatment ends, however far away.
	if p.activity == "hospital care" and now < p.until:
		p.health = minf(p.health + elapsed * 0.5, 100.0)
		return
	_leave(p)
	var minute := now % 1440
	var work := _workplace(p)
	var busy := work != "" and Routine.is_at_work_hours(p, record(p.job).get("kind", ""), now)
	var night := minute >= Routine.SLEEP_FROM or minute < Routine.SLEEP_TO
	p.activity = "sleep" if night else ("work" if busy and p.job != "" else ("study at school" if busy else "rest"))
	var previous := p.location
	p.location = work if busy else h.home
	# Far residents change place at once, but still pay their way there.
	if transport != null and previous != p.location and not record(previous).is_empty() and not record(p.location).is_empty():
		transport.begin_trip(p, h, record(previous), record(p.location))
	p.until = now
	_enter(p)
	if p.activity == "work":
		_work(p, h, elapsed)
	elif p.activity == "study at school" and world.services.open_jobs(p.location) < int(record(p.location).get("jobs", 0)):
		_learn(p, elapsed)
	# Far away, recovery, chores and errands are averaged rather than acted out.
	if p.hunger > 20.0:
		p.health = minf(p.health + elapsed * (0.03 if p.health < 40.0 else 0.005), 100.0)
	var evening := minute >= 18 * 60 and minute < 21 * 60
	if evening and h.members[0] == p.id:
		if h.cleanliness < 50.0:
			h.cleanliness += 45.0
		if h.supplies < h.members.size() and minute < 19 * 60:
			_shop(h, _nearest("shop", h.home))
	p.hunger = clampf(p.hunger - elapsed * 0.1, 0.0, 100.0)
	if p.hunger < 45.0 and not night:
		if h.pantry < 1.0:
			_shop(h, _nearest("shop", h.home))
		_begin(p, h, "eat", 0, now)
		p.activity = "work" if busy and p.job != "" else "rest"
	p.thirst = 80.0
	p.energy = move_toward(p.energy, 90.0 if night else 55.0, elapsed * 0.15)
	p.hygiene = move_toward(p.hygiene, 75.0, elapsed * 0.1)
	p.fun = move_toward(p.fun, 65.0, elapsed * 0.05)


func _new_day() -> void:
	for p in people.values():
		var before: String = p.stage()
		p.age += 1.0 / DAYS_PER_YEAR
		if p.stage() != before:
			p.remember(_day + 1, "is now %s" % p.stage())
		if p.stage() == "elder":
			if p.job != "":
				_separate(p)
				world.services.quit(p.id)
				p.job = ""
				p.remember(_day + 1, "retired")
		elif p.stage() == "adult":
			if p.job == "":
				_find_job(p)
			elif _rng.randf() < 0.1:
				_seek_better_job(p)
		if _rng.randf() < 0.01:
			p.health = maxf(p.health - _rng.randf_range(20.0, 70.0), 5.0)
			p.remember(_day + 1, "fell ill")
	if economy != null:
		economy.close_day(_day)


func _separate(p: Person) -> void:
	if economy != null:
		economy.separate(p)


## Dismisses the most recently listed worker at a building.
func lay_off(building: String) -> bool:
	var found: Person = null
	for p in people.values():
		if p.job == building:
			found = p
	if found == null:
		return false
	_separate(found)
	world.services.quit(found.id)
	found.job = ""
	counters["layoffs"] += 1
	found.remember(_day + 1, "was laid off")
	return true


## Offers a vacancy to the closest unemployed adult.
func hire_for(building: String) -> bool:
	var best: Person = null
	var best_distance := INF
	for p in people.values():
		if p.stage() == "adult" and p.job == "":
			var distance := Travel.estimate(record(households[p.household].home), record(building))
			if distance < best_distance:
				best_distance = distance
				best = p
	if best == null or not world.services.hire(building, best.id):
		return false
	best.job = building
	best.wage = WAGES.get(record(building)["kind"], 60)
	best.remember(_day + 1, "was hired at a %s" % str(record(building)["kind"]).replace("_", " "))
	return true


## Moves to a clearly better paid job nearby when one is open.
func _seek_better_job(p: Person) -> void:
	var h: Household = households[p.household]
	var best := _best_job(p, h, _places["work_in"].get(h.settlement, []))
	if best == "" or best == p.job:
		return
	var new_wage: int = WAGES.get(record(best)["kind"], 60)
	if new_wage < float(WAGES.get(record(p.job).get("kind", ""), 60)) * 1.15:
		return
	_separate(p)
	world.services.quit(p.id)
	if world.services.hire(best, p.id):
		p.job = best
		p.wage = roundi(new_wage * pow(1.1, p.job_level))
		counters["career_moves"] += 1
		p.remember(_day + 1, "moved to a better job at a %s" % str(record(best)["kind"]).replace("_", " "))
	else:
		p.job = ""


## Looks in the home settlement first and commutes only when nothing is open there.
func _find_job(p: Person) -> void:
	var h: Household = households[p.household]
	var best := _best_job(p, h, _places["work_in"].get(h.settlement, []))
	if best == "":
		best = _best_job(p, h, _places["work"])
	if best != "" and world.services.hire(best, p.id):
		p.job = best
		p.wage = WAGES.get(record(best)["kind"], 60)
		p.remember(_day + 1, "started work at a %s" % str(record(best)["kind"]).replace("_", " "))


func _best_job(p: Person, h: Household, options: Array) -> String:
	var home := record(h.home)
	var best := ""
	var best_cost := INF
	for id in options:
		if world.services.open_jobs(id) <= 0 or (economy != null and not economy.is_hiring(id)):
			continue
		var building := record(id)
		if building["kind"] in ["office", "school", "clinic", "town_hall", "police", "fire", "hospital"] and p.education < 2:
			continue
		var cost: float = Travel.estimate(home, building) - WAGES.get(building["kind"], 60) * 2.0
		if cost < best_cost:
			best_cost = cost
			best = id
	return best


func _index_places() -> void:
	_places = {"work": [], "work_in": {}, "shop": {}, "park": {}, "clinic": {}, "school": {}, "all_shops": []}
	for list in world.layout.buildings_by_chunk.values():
		for building in list:
			var kind: String = building["kind"]
			var id: String = building["id"]
			if building["jobs"] > 0:
				_places["work"].append(id)
				if not _places["work_in"].has(building["settlement"]):
					_places["work_in"][building["settlement"]] = []
				_places["work_in"][building["settlement"]].append(id)
			var group := "shop" if kind == "market" else kind
			if group == "hospital":
				group = "clinic"
			if group in ["shop", "park", "clinic", "school"]:
				if not _places[group].has(building["settlement"]):
					_places[group][building["settlement"]] = []
				_places[group][building["settlement"]].append(id)
			if group == "shop":
				_places["all_shops"].append(id)
	_places["work"].sort()
	for list in _places["work_in"].values():
		list.sort()
	_places["all_shops"].sort()


## Nearest building of a group, preferring the same settlement.
func _nearest(group: String, from_id: String) -> String:
	var from := record(from_id)
	if from.is_empty():
		return ""
	# Buildings never move, so each answer is worked out once.
	var key := group + "|" + from_id
	if _near_cache.has(key):
		return _near_cache[key]
	var options: Array = _places[group].get(from["settlement"], [])
	if options.is_empty():
		for list in _places[group].values():
			options = options + list
	var best := ""
	var best_distance := INF
	for id in options:
		var distance := Travel.estimate(from, record(id))
		if distance < best_distance:
			best_distance = distance
			best = id
	_near_cache[key] = best
	return best


func _workplace(p: Person) -> String:
	if p.stage() == "student":
		return _nearest("school", households[p.household].home)
	return p.job


func _places_for(p: Person, h: Household) -> Dictionary:
	var friend := ""
	for other_id in p.friends:
		if float(p.friends[other_id]) >= 40.0 and people.has(other_id):
			friend = households[people[other_id].household].home
			break
	var work := _workplace(p)
	var commute := 0
	if work != "" and not record(work).is_empty():
		if transport != null:
			commute = transport.estimate_minutes(p, h, record(h.home), record(work))
		else:
			commute = Travel.minutes(Travel.estimate(record(h.home), record(work)))
	return {
		"work": work, "commute": commute, "friend": friend,
		"shop": _nearest("shop", h.home), "park": _nearest("park", h.home), "clinic": _nearest("clinic", h.home),
	}


func _enter(p: Person) -> void:
	if not _occupants.has(p.location):
		_occupants[p.location] = {}
	_occupants[p.location][p.id] = true


func _leave(p: Person) -> void:
	if _occupants.has(p.location):
		_occupants[p.location].erase(p.id)


## Moves a suitable nearby resident into a public post.
func recruit_public(building: String) -> bool:
	if world.services.open_jobs(building) <= 0:
		return false
	var best: Person = null
	var best_cost := INF
	for p in people.values():
		if p.stage() != "adult" or p.education < 2:
			continue
		if p.job != "" and record(p.job).get("kind", "") in ["school", "clinic", "town_hall", "police", "fire", "hospital"]:
			continue
		var cost := Travel.estimate(record(households[p.household].home), record(building))
		if cost < best_cost:
			best_cost = cost
			best = p
	if best == null:
		return false
	_separate(best)
	world.services.quit(best.id)
	if not world.services.hire(building, best.id):
		best.job = ""
		return false
	best.job = building
	best.wage = WAGES[record(building)["kind"]]
	best.remember(_day + 1, "joined the %s service" % record(building)["kind"])
	return true


## Takes a patient into hospital.
func admit(p: Person, hospital: String) -> void:
	_leave(p)
	p.location = hospital
	p.activity = "hospital care"
	p.until = GameClock.total_minutes + 60
	_enter(p)


# ---- births, deaths and newcomers

## One day of population change. Returns news lines.
func life_events() -> Array:
	var lines: Array = []
	for h in households.values():
		if h.members.size() >= 5 or people.size() >= households.size() * 4:
			continue
		for id in h.members:
			var p: Person = people[id]
			if p.age >= 20.0 and p.age < 40.0 and p.spouse in h.members:
				if _rng.randf() < 0.004:
					var baby := birth(h, p)
					lines.append("%s was born" % baby.full_name())
				break
	for p in people.values():
		if p.age > 72.0 and _rng.randf() < (p.age - 72.0) * 0.001:
			lines.append("%s died aged %d" % [p.full_name(), int(p.age)])
			remove_resident(p)
	var places: Array = world.data.settlements
	var s: Dictionary = places[_rng.randi() % places.size()]
	var living := 0
	for h in households.values():
		living += 1 if h.settlement == s["id"] else 0
	if living < households_per_settlement + 6 and _rng.randf() < 0.25 and immigrate(s["id"]):
		lines.append("A new household moved to %s" % s["name"])
	if not lines.is_empty():
		retier()
	return lines


func birth(h: Household, parent: Person) -> Person:
	var p := Person.new()
	p.id = "p%d" % next_person
	next_person += 1
	p.first_name = Generator.FIRST[_rng.randi() % Generator.FIRST.size()]
	p.last_name = parent.last_name
	p.age = 0.0
	p.household = h.id
	p.traits = {"sociability": _rng.randf(), "diligence": _rng.randf(), "thrift": _rng.randf()}
	p.location = h.home
	p.updated = GameClock.total_minutes
	people[p.id] = p
	h.members.append(p.id)
	for id in [parent.id, parent.spouse]:
		if people.has(id) and id != p.id:
			p.parents.append(id)
			people[id].children.append(p.id)
			people[id].remember(_day + 1, "welcomed %s" % p.first_name)
	_enter(p)
	return p


## Removes someone who has died and settles everything that referred to them.
func remove_resident(p: Person) -> void:
	_separate(p)
	world.services.quit(p.id)
	_leave(p)
	var h: Household = households[p.household]
	h.members.erase(p.id)
	people.erase(p.id)
	tiers.erase(p.id)
	for other in people.values():
		if other.spouse == p.id:
			other.spouse = ""
			other.remember(_day + 1, "lost %s" % p.first_name)
		other.parents.erase(p.id)
		other.children.erase(p.id)
		other.friends.erase(p.id)
	if h.members.is_empty():
		if economy != null:
			economy.close_household(h)
		world.services.move_out(h.id)
		households.erase(h.id)


## A new household takes a vacant home, bringing savings from elsewhere.
func immigrate(settlement: String) -> bool:
	var home := ""
	for list in world.layout.buildings_by_chunk.values():
		for building in list:
			if home == "" and building["settlement"] == settlement and building["kind"] in Generator.HOME_KINDS and world.services.vacancies(building["id"]) > 0:
				home = building["id"]
	if home == "":
		return false
	var generator := Generator.new()
	generator._rng.seed = _rng.randi()
	generator.people = people
	generator.households = households
	generator.next_person = next_person
	generator.next_household = next_household
	generator._add_household(settlement, home)
	var h: Household = households["h%d" % next_household]
	next_person = generator.next_person
	next_household = generator.next_household
	if economy != null:
		economy.bind_households()
	world.services.move_in(home, h.id)
	for id in h.members:
		var p: Person = people[id]
		p.updated = GameClock.total_minutes
		_enter(p)
		if p.stage() == "adult":
			_find_job(p)
	return true


## Re-records homes and jobs in the building registry.
func _register() -> void:
	_occupants = {}
	for h in households.values():
		world.services.move_in(h.home, h.id)
	for p in people.values():
		if p.job != "" and not world.services.hire(p.job, p.id) and not world.services.is_employed_at(p.id, p.job):
			p.job = ""
		if p.activity != "travel":
			_enter(p)


func save_id() -> String:
	return "population"


func get_save_data() -> Dictionary:
	var person_list: Array = []
	for p in people.values():
		person_list.append(p.to_data())
	var household_list: Array = []
	for h in households.values():
		household_list.append(h.to_data())
	return {
		"people": person_list, "households": household_list, "day": _day,
		"counters": counters.duplicate(), "next_person": next_person, "next_household": next_household,
	}


func apply_save_data(data: Dictionary) -> void:
	var person_list: Variant = data.get("people")
	var household_list: Variant = data.get("households")
	if not person_list is Array or not household_list is Array or person_list.is_empty():
		return
	people = {}
	households = {}
	for entry in household_list:
		var h := Household.new()
		h.apply_data(entry)
		households[h.id] = h
	for entry in person_list:
		var p := Person.new()
		p.apply_data(entry)
		if households.has(p.household):
			people[p.id] = p
	_repair()
	next_person = int(data.get("next_person", 0))
	next_household = int(data.get("next_household", 0))
	for id in people:
		next_person = maxi(next_person, int(id.substr(1)) + 1)
	for id in households:
		next_household = maxi(next_household, int(id.substr(1)) + 1)
	_day = int(data.get("day", 0))
	var saved_counters: Variant = data.get("counters")
	counters = NEW_COUNTERS.duplicate()
	if saved_counters is Dictionary:
		counters.merge(saved_counters, true)


## Drops broken references so a damaged save cannot create duplicate or ghost residents.
func _repair() -> void:
	for h in households.values():
		h.members = []
	for p in people.values():
		households[p.household].members.append(p.id)
		if not people.has(p.spouse):
			p.spouse = ""
		p.parents = p.parents.filter(func(id: Variant) -> bool: return people.has(id))
		p.children = p.children.filter(func(id: Variant) -> bool: return people.has(id))
		for other in p.friends.keys():
			if not people.has(other):
				p.friends.erase(other)
		if record(p.location).is_empty():
			p.location = households[p.household].home
			p.activity = "rest"
		if p.activity == "travel" and record(p.from_location).is_empty():
			p.activity = "rest"
	_restore_two_way_links()
	for id in households.keys():
		if households[id].members.is_empty():
			households.erase(id)


## A relationship lost on one side is restored from the other. A claim on someone
## who already has a different partner is dropped.
func _restore_two_way_links() -> void:
	for p in people.values():
		if p.spouse != "":
			var partner: Person = people[p.spouse]
			if partner.spouse == "" and partner.id != p.id:
				partner.spouse = p.id
			elif partner.spouse != p.id or partner.id == p.id:
				p.spouse = ""
		for child_id in p.children:
			if not people[child_id].parents.has(p.id):
				people[child_id].parents.append(p.id)
		for parent_id in p.parents:
			if not people[parent_id].children.has(p.id):
				people[parent_id].children.append(p.id)


## Called by SaveManager once every section, including buildings and the clock, is loaded.
func after_load() -> void:
	@warning_ignore("integer_division")
	var today := GameClock.total_minutes / 1440
	_day = mini(_day, today)
	for p in people.values():
		# The clock may have gone backwards, so nobody waits on a future time.
		p.updated = mini(p.updated, GameClock.total_minutes)
		p.until = mini(p.until, GameClock.total_minutes + 60)
		p.arrive = mini(p.arrive, GameClock.total_minutes + 180)
	_register()
	tiers = {}
	if economy != null:
		economy.bind_households()
	retier()
