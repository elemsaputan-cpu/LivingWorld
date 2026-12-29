extends RefCounted
## Creates the individually simulated households, the same way for the same world.

const Person := preload("res://src/population/person.gd")
const Household := preload("res://src/population/household.gd")
const HOUSEHOLDS_PER_SETTLEMENT := 30
const HOME_KINDS := ["house", "farmhouse", "apartment"]
const FIRST := ["Alon", "Maria", "Jose", "Amara", "Kai", "Lina", "Mateo", "Sofia", "Niko", "Ines", "Ravi", "Mei", "Omar", "Ana", "Luis", "Tala", "Paolo", "Rosa", "Dante", "Yumi", "Carlo", "Bea", "Andres", "Liwa", "Marco", "Nadia", "Elias", "Joy", "Ramon", "Clara"]
const LAST := ["Santos", "Reyes", "Cruz", "Lim", "Garcia", "Tan", "Flores", "Navarro", "Okafor", "Silva", "Mendoza", "Aquino", "Rivera", "Kim", "Torres", "Ramos", "Haddad", "Castro", "Villar", "Ocampo", "Salazar", "Ng", "Morales", "Bautista"]
const TAGS := ["cheerful", "quiet", "curious", "practical", "generous", "cautious", "ambitious", "patient", "funny", "tidy"]

var households_per_settlement := HOUSEHOLDS_PER_SETTLEMENT
var people := {}
var households := {}
## ids are never reused, even after someone dies
var next_person := 0
var next_household := 0
var _rng := RandomNumberGenerator.new()


func generate(world: Node3D) -> void:
	for s in world.data.settlements:
		_rng.seed = world.data.world_seed + hash(str(s["id"]))
		var homes: Array = []
		for list in world.layout.buildings_by_chunk.values():
			for record in list:
				if record["settlement"] == s["id"] and record["kind"] in HOME_KINDS:
					homes.append(record["id"])
		homes.sort()
		var count := mini(households_per_settlement, homes.size())
		for i in count:
			@warning_ignore("integer_division")
			var home: String = homes[i * homes.size() / count]
			_add_household(str(s["id"]), home)


func _add_household(settlement: String, home: String) -> void:
	var h := Household.new()
	h.id = "h%d" % next_household
	next_household += 1
	h.settlement = settlement
	h.home = home
	h.money = _rng.randf_range(2000.0, 7000.0)
	households[h.id] = h
	var family: String = LAST[_rng.randi() % LAST.size()]
	var roll := _rng.randf()
	var first := _add_person(h, family, _rng.randf_range(22.0, 58.0))
	if roll > 0.2 and roll <= 0.4 or roll > 0.48:
		var partner := _add_person(h, family, clampf(first.age + _rng.randf_range(-5.0, 5.0), 20.0, 70.0))
		first.spouse = partner.id
		partner.spouse = first.id
	if roll > 0.4 and roll <= 0.88:
		for i in _rng.randi_range(1, 3 if roll <= 0.8 else 2):
			var child := _add_person(h, family, _rng.randf_range(2.0, minf(17.0, first.age - 19.0)))
			for adult_id in h.members:
				var adult: Person = people[adult_id]
				if adult.age >= 20.0 and adult.id != child.id and adult.age - child.age >= 17.0:
					child.parents.append(adult.id)
					adult.children.append(child.id)
	elif roll > 0.88:
		var elder := _add_person(h, family, maxf(66.0, first.age + _rng.randf_range(22.0, 32.0)))
		first.parents.append(elder.id)
		elder.children.append(first.id)
	h.pantry = h.members.size() * 4.0


func _add_person(h: Household, family: String, age: float) -> Person:
	var p := Person.new()
	p.id = "p%d" % next_person
	next_person += 1
	p.first_name = FIRST[_rng.randi() % FIRST.size()]
	p.last_name = family
	p.age = age
	p.household = h.id
	p.traits = {"sociability": _rng.randf(), "diligence": _rng.randf(), "thrift": _rng.randf()}
	p.tags = [TAGS[_rng.randi() % TAGS.size()]]
	if age >= 19.0:
		p.education = _rng.randi_range(1, 3)
	elif age >= 12.0:
		p.education = 1
	p.location = h.home
	p.hunger = _rng.randf_range(55.0, 95.0)
	p.thirst = _rng.randf_range(55.0, 95.0)
	p.energy = _rng.randf_range(60.0, 100.0)
	p.hygiene = _rng.randf_range(60.0, 100.0)
	p.fun = _rng.randf_range(50.0, 90.0)
	people[p.id] = p
	h.members.append(p.id)
	return p
