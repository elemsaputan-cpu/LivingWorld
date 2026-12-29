extends Node
## Headless checks: main scene builds, clock advances, save round trip, bad save handling,
## backup recovery, fall recovery, session authority, licence notices and the world.

const TEST_PATH := "user://smoke_test_save.json"
var _failures := 0


func _ready() -> void:
	var main: Node = load("res://scenes/main/main.tscn").instantiate()
	add_child(main)
	# Earlier checks need a still world; the society checks switch these back on.
	main.get_node("Society").events_enabled = false
	main.get_node("Weather").frozen = true
	for i in 60:
		await get_tree().physics_frame

	var player: Node3D = main.get_node("Player")
	_check((player as CharacterBody3D).is_on_floor(), "player stands on the ground")

	var before: int = GameClock.total_minutes
	GameClock.advance(90)
	_check(GameClock.total_minutes == before + 90, "clock advances")

	var saved_minutes: int = GameClock.total_minutes
	var saved_position: Vector3 = player.position
	_check(SaveManager.save_game(TEST_PATH), "save succeeds")
	GameClock.advance(10)
	player.position += Vector3(5, 0, 0)
	_check(SaveManager.load_game(TEST_PATH), "load succeeds")
	_check(GameClock.total_minutes == saved_minutes, "clock restored")
	_check(player.position.is_equal_approx(saved_position), "position restored")

	var file := FileAccess.open(TEST_PATH, FileAccess.WRITE)
	file.store_string("[]")
	file.close()
	DirAccess.remove_absolute(TEST_PATH + ".bak")
	_check(not SaveManager.load_game(TEST_PATH), "invalid save rejected")

	_check(SaveManager.save_game(TEST_PATH), "save over damaged file")
	_check(SaveManager.save_game(TEST_PATH), "second save makes a backup")
	file = FileAccess.open(TEST_PATH, FileAccess.WRITE)
	file.store_string("{broken")
	file.close()
	_check(SaveManager.load_game(TEST_PATH), "backup used when save is damaged")

	GameClock.apply_save_data({"total_minutes": null})
	_check(GameClock.total_minutes == GameClock.START_MINUTES, "bad clock value handled")
	player.apply_save_data({"position": [null, 0, 0], "yaw": "x"})
	_check(true, "bad player values handled")

	player.position = Vector3(0, -20, 0)
	for i in 5:
		await get_tree().physics_frame
	_check(player.position.y > -1.0, "fallen player recovered")

	_check(NetSession.host() == OK, "host starts")
	_check(NetSession.is_authority(), "host is authority")
	NetSession.leave()
	_check(NetSession.join("127.0.0.1") == OK, "client starts")
	_check(not SaveManager.save_game(TEST_PATH), "client cannot save the world")
	NetSession.leave()
	_check(NetSession.is_authority(), "offline is authority")

	var hud: Node = main.get_node("Hud")
	_check(hud._licence_text().contains("Godot"), "licence notices available")

	DirAccess.remove_absolute(TEST_PATH)
	DirAccess.remove_absolute(TEST_PATH + ".bak")

	await _check_world(main)
	await _check_population(main)
	_check_long_term(main.get_node("Population"))
	_check_economy(main)
	_check_integrity(main)
	await _check_transport(main)
	await _check_travel_audit(main)
	await _check_life(main)
	await _check_society(main)

	if _failures == 0:
		print("SMOKE TEST PASSED")
	get_tree().quit(1 if _failures > 0 else 0)


func _check_world(main: Node) -> void:
	var world: Node3D = main.get_node("World")
	var player: CharacterBody3D = main.get_node("Player")
	var data = world.data
	_check(data.settlements.size() == 10, "ten settlements defined")
	var types := {}
	for s in data.settlements:
		types[s["type"]] = true
		var total: Dictionary = world.layout.totals[s["id"]]
		_check(total["households"] > 0 and total["jobs"] > 0, "%s has homes and jobs" % s["id"])
		var center: Vector2 = s["center"]
		_check(data.height_at(center.x, center.y) > 1.0, "%s is above water" % s["id"])
		var goal := Vector3(center.x, s["elevation"], center.y)
		var path: PackedVector3Array = world.roads.route(world.spawn_position(), goal)
		_check(not path.is_empty() and path[path.size() - 1].distance_to(goal) < 5.0, "road route to %s" % s["id"])
	_check(types.size() == 10, "every settlement type present")

	player.apply_save_data({"position": [0, 1, 6]})
	_check(player.position.is_equal_approx(world.spawn_position()), "old test-village save moves to spawn")

	var metro: Vector2 = data.settlement("marisol")["center"]
	await _teleport(world, player, Vector3(metro.x, 9.2, metro.y))
	_check(player.is_on_floor(), "stands in the metropolis after streaming")
	await _settle(world)
	var near := 0
	for chunk in world.chunks.values():
		if chunk.lod == 0:
			near += 1
	_check(near == 9, "nine full-detail chunks around player")

	var bridge := {}
	for seg in data.segments:
		var middle: Vector3 = (seg["a"] + seg["b"]) * 0.5
		if seg["kind"] != "street" and middle.y - data.height_at(middle.x, middle.z) > 5.0:
			bridge = seg
			break
	_check(not bridge.is_empty(), "a bridge exists")
	if not bridge.is_empty():
		var deck: Vector3 = (bridge["a"] + bridge["b"]) * 0.5
		await _teleport(world, player, deck + Vector3(0, 1.2, 0))
		_check(player.position.y > deck.y, "bridge deck holds the player")

	await _check_placement(world)
	await _check_streaming(world, player)
	await _check_interior(world, player)
	_check_services(world)
	print("slowest chunk build on this machine: %d ms" % world.worst_build_ms)


func _check_placement(world: Node3D) -> void:
	var data = world.data
	var ids := {}
	var off_ground := 0
	var kinds := {}
	for list in world.layout.buildings_by_chunk.values():
		for record in list:
			ids[record["id"]] = int(ids.get(record["id"], 0)) + 1
			var place: String = record["settlement"]
			if not kinds.has(place):
				kinds[place] = {}
			kinds[place][record["kind"]] = true
			var at: Vector3 = record["position"]
			var half: Vector3 = record["size"] * 0.5
			for corner in [Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1), Vector2(1, 1)]:
				if absf(data.height_at(at.x + corner.x * half.x, at.z + corner.y * half.z) - at.y) > 0.25:
					off_ground += 1
					break
	_check(off_ground == 0, "every building sits on flat ground (%d do not)" % off_ground)
	_check(ids.values().max() == 1, "building ids are unique")
	for s in data.settlements:
		var found: Dictionary = kinds.get(s["id"], {})
		_check(found.has("house") or found.has("apartment") or found.has("farmhouse"), "%s has a home" % s["id"])
		_check(found.has("shop") or found.has("market"), "%s has a shop" % s["id"])
		_check(found.has("school") or found.has("clinic") or found.has("town_hall") or found.has("market"), "%s has a public building" % s["id"])
	_check(kinds["palayan"].has("field"), "farming community has fields")
	_check(kinds["kalawang"].has("factory"), "industrial park has factories")
	var steepest := 0.0
	for seg in data.segments:
		var a: Vector3 = seg["a"]
		var b: Vector3 = seg["b"]
		if seg["kind"] != "street":
			steepest = maxf(steepest, absf(b.y - a.y) / maxf(Vector2(a.x, a.z).distance_to(Vector2(b.x, b.z)), 0.01))
	_check(steepest < 0.16, "steepest road grade is %.0f%%" % (steepest * 100.0))
	_check(world.roads.junctions > 0, "highways join the streets they cross")
	await get_tree().process_frame


func _settle(world: Node3D) -> void:
	for frame in 600:
		if world.pending_chunks() == 0:
			break
		await get_tree().process_frame


func _check_streaming(world: Node3D, player: CharacterBody3D) -> void:
	var metro: Vector2 = world.data.settlement("marisol")["center"]
	var counts: Array[int] = []
	for trip in 2:
		await _teleport(world, player, Vector3(metro.x + 200.0, 9.2, metro.y))
		await _settle(world)
		var here := Vector2i(1, 0)
		var right_detail := true
		var solid := true
		var occluders := 0
		for key in world.chunks:
			var chunk = world.chunks[key]
			var ring := maxi(absi(key.x - here.x), absi(key.y - here.y))
			var expected := 0 if ring <= 1 else (1 if ring <= 3 else 2)
			right_detail = right_detail and chunk.lod == expected
			solid = solid and (chunk.lod != 0 or chunk._collider.shape != null)
			for occluder in chunk._occluders:
				if occluder.occluder != null:
					occluders += 1
		_check(right_detail, "detail level follows distance")
		_check(solid, "near chunks have collision")
		_check(occluders > 0, "city towers create occluders")
		await _teleport(world, player, world.spawn_position())
		await _settle(world)
		counts.append(world.chunks.size() + world.pool.size())
	_check(counts[0] == counts[1], "chunk nodes are reused on a repeat trip")


## Walks through a real doorway and into the back wall using the movement input.
func _check_interior(world: Node3D, player: CharacterBody3D) -> void:
	var town: Vector2 = world.data.settlement("talisay")["center"]
	var house := {}
	for list in world.layout.buildings_by_chunk.values():
		for record in list:
			if record["settlement"] == "talisay" and record["kind"] == "house" and record["door"] == 1:
				if house.is_empty() or Vector2(record["position"].x, record["position"].z).distance_to(town) < Vector2(house["position"].x, house["position"].z).distance_to(town):
					house = record
	_check(not house.is_empty(), "found a house to enter")
	if house.is_empty():
		return
	var at: Vector3 = house["position"]
	var half: Vector3 = house["size"] * 0.5
	var start := Vector3(at.x, at.y + 1.2, at.z + half.z + 1.2)
	player.apply_save_data({"position": [start.x, start.y, start.z], "yaw": 0.0, "world": 2})
	await _settle(world)
	for i in 30:
		await get_tree().physics_frame
	Input.action_press("ui_up")
	for i in 90:
		await get_tree().physics_frame
	_check(world.building_at(player.position).get("id", "") == house["id"], "walked in through the door")
	for i in 150:
		await get_tree().physics_frame
	Input.action_release("ui_up")
	_check(player.position.z > at.z - half.z, "back wall blocks the player")


func _check_services(world: Node3D) -> void:
	var services = world.services
	var home := ""
	var factory := ""
	for list in world.layout.buildings_by_chunk.values():
		for record in list:
			# Residents already live and work here, so pick unused buildings.
			if record["kind"] == "house" and services.vacancies(record["id"]) == 1:
				home = record["id"]
			elif record["kind"] == "factory" and services.open_jobs(record["id"]) == record["jobs"]:
				factory = record["id"]
	_check(services.move_in(home, "family_a"), "household moves in")
	_check(not services.move_in(home, "family_b"), "full home refuses another household")
	_check(services.hire(factory, "worker_a"), "factory hires")
	_check(not services.hire(factory, "worker_a"), "one job per worker")
	GameClock.advance(60)
	_check(services.stock(factory) == 0, "no free output while the economy runs production")
	services.managed = false
	GameClock.advance(60)
	services.managed = true
	_check(services.stock(factory) == 1, "staffed factory produces")
	_check(services.take_stock(factory, 5) == 1, "stock can be taken once")
	services.add_stock(factory, 3)
	_check(SaveManager.save_game(TEST_PATH), "building state saves")
	services.apply_save_data({})
	_check(SaveManager.load_game(TEST_PATH), "building state loads")
	_check(services.vacancies(home) == 0 and services.stock(factory) == 3, "occupancy and stock restored")
	services.apply_save_data({})
	DirAccess.remove_absolute(TEST_PATH)
	DirAccess.remove_absolute(TEST_PATH + ".bak")


func _check_population(main: Node) -> void:
	var world: Node3D = main.get_node("World")
	var player: CharacterBody3D = main.get_node("Player")
	var population = main.get_node("Population")
	var crowd = main.get_node("Crowd")
	# Start from a known morning; the earlier checks changed services and the clock.
	GameClock.apply_save_data({"total_minutes": 1440 + 360})
	for p in population.people.values():
		p.updated = GameClock.total_minutes
	population.after_load()

	var settled := {}
	var employed := 0
	var adults := 0
	var links_ok := true
	for h in population.households.values():
		settled[h.settlement] = true
		links_ok = links_ok and not population.record(h.home).is_empty()
		for id in h.members:
			links_ok = links_ok and population.people[id].household == h.id
	for p in population.people.values():
		links_ok = links_ok and p.first_name != "" and p.age > 0.0
		for child in p.children:
			links_ok = links_ok and population.people[child].parents.has(p.id)
		if p.stage() == "adult":
			adults += 1
			employed += 1 if p.job != "" else 0
	_check(population.people.size() > 450, "%d individual residents" % population.people.size())
	_check(settled.size() == 10, "every settlement has households")
	_check(links_ok, "homes, households and family links agree")
	_check(employed > adults * 0.7, "%d of %d adults employed" % [employed, adults])

	var home: Dictionary = population.record(population.households.values()[60].home)
	await _teleport(world, player, Vector3(home["position"].x, home["position"].y + 1.2, home["position"].z))
	population.retier()
	_check(population.tier_count(0) > 0 and population.tier_count(2) > 0, "full and statistical levels in use")
	for i in 60:
		await get_tree().process_frame
	_check(not crowd.shown.is_empty(), "nearby residents appear on screen")

	var started := Time.get_ticks_usec()
	GameClock.advance(300)  # to 11:00
	var at_work := 0
	for p in population.people.values():
		if p.activity == "work":
			at_work += 1
	_check(at_work > employed * 0.3, "%d residents working late morning" % at_work)
	GameClock.advance(900)  # to 02:00
	var asleep := 0
	for p in population.people.values():
		if p.activity == "sleep":
			asleep += 1
	_check(asleep > population.people.size() * 0.7, "%d residents asleep at night" % asleep)
	GameClock.advance(2880)
	var per_minute := (Time.get_ticks_usec() - started) / 4080.0 / 1000.0
	print("population cost per game minute on this machine: %.2f ms" % per_minute)
	_check(per_minute < 20.0, "simulation cost stays low")

	var fed := 0.0
	var bounded := true
	var memories := 0
	for p in population.people.values():
		fed += p.hunger
		memories += p.history.size()
		for need in [p.hunger, p.thirst, p.energy, p.hygiene, p.fun, p.health]:
			bounded = bounded and need >= 0.0 and need <= 100.0
	_check(bounded, "needs stay within 0 to 100")
	_check(fed / population.people.size() > 40.0, "residents keep themselves fed")
	_check(population.counters["meals_bought"] > 0, "food was bought")
	_check(population.counters["wages_paid"] > 0.0, "wages were paid")
	_check(population.counters["trips"] > 0, "residents travelled")
	_check(population.counters["friendships"] > 0, "friendships formed")
	_check(memories > 0, "life histories recorded")

	var traveller = population.people.values()[0]
	var from: Dictionary = population.record(population.households[traveller.household].home)
	var work: Dictionary = {}
	for p in population.people.values():
		if p.job != "" and population.households[p.household].home == from["id"]:
			work = population.record(p.job)
	if not work.is_empty():
		var path: PackedVector3Array = load("res://src/population/travel.gd").build(world, from, work)
		_check(path.size() >= 5 and path[path.size() - 1].is_equal_approx(work["position"]), "commute route ends at work")

	var subject = population.people.values()[0]
	var subject_id: String = subject.id
	subject.remember(1, "test memory")
	var expected: Dictionary = subject.to_data()
	var money: float = population.households[subject.household].money
	_check(SaveManager.save_game(TEST_PATH), "population saves")
	GameClock.advance(120)
	subject.first_name = "Changed"
	population.households[subject.household].money = -1.0
	_check(SaveManager.load_game(TEST_PATH), "population loads")
	var restored = population.people[subject_id]
	var same := true
	for field in ["first_name", "last_name", "household", "job", "spouse", "history", "education"]:
		same = same and restored.get(field) == expected[field]
	_check(same, "identity, job, relations and history persist")
	_check(is_equal_approx(population.households[restored.household].money, money), "household money persists")
	DirAccess.remove_absolute(TEST_PATH)
	DirAccess.remove_absolute(TEST_PATH + ".bak")


## Watches three days and checks each worker actually lived a routine.
func _check_long_term(population: Node) -> void:
	var seen := {}
	for step in 432:
		GameClock.advance(10)
		for p in population.people.values():
			if not seen.has(p.id):
				seen[p.id] = {}
			var home: String = population.households[p.household].home
			var where := "@home" if p.location == home else ("@job" if p.location == p.job else "")
			seen[p.id][p.activity + where] = true
	var workers := 0
	var routines := 0
	for p in population.people.values():
		if p.stage() == "adult" and p.job != "" and p.health >= 30.0:
			workers += 1
			var diary: Dictionary = seen[p.id]
			if diary.has("sleep@home") and diary.has("work@job") and p.hunger > 10.0:
				routines += 1
	_check(routines > workers * 0.9, "%d of %d workers slept at home and worked at their job" % [routines, workers])

	GameClock.advance(1440 * 14)
	var sick := 0
	var dirty := 0.0
	var debtors := 0
	for p in population.people.values():
		sick += 1 if p.health < 30.0 else 0
	for h in population.households.values():
		dirty += h.cleanliness
		debtors += 1 if h.money < 0.0 else 0
	_check(sick < population.people.size() * 0.05, "%d residents sick after two weeks" % sick)
	_check(dirty / population.households.size() > 30.0, "homes are still being cleaned")
	_check(debtors < population.households.size() * 0.3, "%d households in debt" % debtors)
	_check(absf(population.ledger_error()) < 5.0, "money ledger balances (error %.2f)" % population.ledger_error())
	_check_consistency(population)

	var oldest := GameClock.total_minutes
	for p in population.people.values():
		oldest = mini(oldest, p.updated)
	_check(GameClock.total_minutes - oldest <= 120, "no resident is left without updates")

	# A damaged save must not create duplicate or ghost residents.
	var data: Dictionary = population.get_save_data().duplicate(true)
	data["people"].append(data["people"][0])
	# Damage one side of a partnership; the other side must restore it.
	var wife := {}
	for entry in data["people"]:
		if entry["spouse"] != "":
			wife = entry
			break
	var wife_id: String = wife["id"]
	var partner_id: String = wife["spouse"]
	wife["spouse"] = "p999999"
	data["households"][0]["members"].append("p999999")
	data["households"][1]["members"].append(data["households"][0]["members"][0])
	var count: int = population.people.size()
	population.apply_save_data(data)
	population.after_load()
	_check(population.people.size() == count, "duplicate save entries are merged")
	_check(population.people[wife_id].spouse == partner_id, "one-sided partnership is restored")
	_check_consistency(population)

	for size in [30, 90]:
		population.rebuild(size)
		population.worst_minute_usec = 0
		var started := Time.get_ticks_usec()
		GameClock.advance(720)
		var cost := (Time.get_ticks_usec() - started) / 720.0 / 1000.0
		print("scale %d households: %d residents, %.2f ms per game minute, worst %.1f ms" % [size, population.people.size(), cost, population.worst_minute_usec / 1000.0])
		_check(cost < 40.0, "cost stays acceptable at %d residents" % population.people.size())
		_check_consistency(population)
	population.rebuild(30)


func _check_consistency(population: Node) -> void:
	var listed := {}
	var sound := true
	for h in population.households.values():
		for id in h.members:
			listed[id] = int(listed.get(id, 0)) + 1
			sound = sound and population.people.has(id) and population.people[id].household == h.id
	for p in population.people.values():
		sound = sound and int(listed.get(p.id, 0)) == 1
		sound = sound and (p.spouse == "" or population.people[p.spouse].spouse == p.id)
		for child in p.children:
			sound = sound and population.people[child].parents.has(p.id)
		if p.job != "":
			sound = sound and population.world.services.is_employed_at(p.id, p.job)
	_check(sound, "each resident is in one household, with matching family and job records")


func _check_economy(main: Node) -> void:
	var population = main.get_node("Population")
	var economy = main.get_node("Economy")
	var world: Node3D = main.get_node("World")
	var player: CharacterBody3D = main.get_node("Player")
	GameClock.apply_save_data({"total_minutes": 1440 * 2 + 420})
	population.rebuild(30)
	var books = economy.ledger
	_check(books.audit(), "books balance at the start")

	_check(economy.deposit(200) and economy.withdraw(100), "deposit and withdraw")
	_check(books.balance("player:wallet") == 900 and books.balance("player:bank") == 4100, "balances are exact")
	_check(not economy.deposit(100000), "overdraft refused")
	_check(not economy.deposit(-50), "negative amount refused")
	var household: String = "hh:" + population.households.keys()[0]
	_check(not economy.request_transfer("player", household, "player:wallet", 10), "cannot take another account's money")
	_check(books.transfer("player:wallet", household, 10, "test", "once"), "keyed payment succeeds")
	_check(not books.transfer("player:wallet", household, 10, "test", "once"), "duplicate payment refused")
	_check(economy.borrow("player:wallet", 1000) and economy.repay("player:wallet", 400), "loan and repayment")
	_check(int(economy.loans["player:wallet"]) == 600, "loan balance is exact")
	_check(not economy.borrow("player:wallet", 20000), "loan limit enforced")

	var shop := ""
	for b in economy.businesses.values():
		if b.type == "shop":
			shop = b.id
	_check(shop != "", "shops are trading")
	var shop_stock: int = economy.businesses[shop].food
	books.transfer("world", "player:wallet", 100000, "test funds")
	var bought: int = economy.shop_for_player(shop, "food", 3)
	_check(bought == 3 and economy.player_food == 3 and economy.businesses[shop].food == shop_stock - 3, "buying reduces stock")
	_check(not economy.set_price(shop, "food", 50), "cannot price a business you do not own")
	_check(economy.buy_business(shop), "player buys a shop")
	_check(economy.set_price(shop, "food", 55) and economy.businesses[shop].price_food == 55, "owner sets prices")
	_check(economy.request_transfer("player", "biz:" + shop, "player:wallet", 100), "owner draws cash")
	var had: int = economy.staff(shop)
	if had > 0:
		_check(economy.manage_staff(shop, false) and economy.staff(shop) == had - 1, "owner dismisses a worker")
	if world.services.open_jobs(shop) > 0:
		var before_hire: int = economy.staff(shop)
		var hired: bool = economy.manage_staff(shop, true)
		_check(economy.staff(shop) == before_hire + (1 if hired else 0), "owner hiring is recorded")

	var job := ""
	for id in economy.listings(player.position, 40):
		var kind: String = world.services.record(id)["kind"]
		if kind in ["office", "warehouse", "factory", "shop"]:
			job = id
			break
	_check(job != "", "job listings available")
	var reply: String = economy.apply_for_job(job)
	_check(economy.player_job == job, "application accepted: " + reply)
	player.position = world.services.record(job)["position"] + Vector3(0, 1.2, 0)
	var wages_before: int = books.total("wages")
	var wallet_before: int = books.balance("player:wallet")
	GameClock.advance(1440)
	_check(books.balance("player:wallet") > wallet_before, "salary received")
	_check(books.total("wages") > wages_before, "wages recorded")
	var paid: int = books.balance("player:wallet")
	var last: int = economy.last_closed
	economy.close_day(last)
	_check(books.balance("player:wallet") == paid, "a day cannot be closed twice")
	economy.resign()
	_check(economy.player_job == "", "player resigns")

	var clean := true
	for week in 5:
		GameClock.advance(1440 * 7)
		clean = clean and books.audit()
		for b in economy.businesses.values():
			clean = clean and b.food >= 0 and b.goods >= 0 and b.price_food >= 10 and b.price_food <= 120
			clean = clean and world.services.stock(b.id) >= 0
		var cash := 0
		for h in population.households.values():
			cash += books.balance("hh:" + h.id) + books.balance("sav:" + h.id)
		print("week %d: unemployment %.0f%%, businesses %d, household money %d, loans %d, layoffs %d" % [week + 1, economy.unemployment() * 100.0, economy.businesses.size(), cash, economy.loans.size(), population.counters["layoffs"]])
	_check(clean, "five weeks: balanced books, no negative stock, sane prices")
	_check(economy.unemployment() < 0.3, "employment holds up")
	_check(economy.loans.size() < population.households.size() * 0.3, "most households avoid debt")
	for kind in ["wages", "sale", "town sales", "wholesale", "transport", "import", "services", "rent", "utilities", "income tax", "sales tax", "profit tax"]:
		_check(books.total(kind) > 0, "money flowed as " + kind)
	var profitable := 0
	for b in economy.businesses.values():
		profitable += 1 if not b.profits.is_empty() and b.profits[-1] > 0 else 0
	_check(profitable > 0, "%d businesses made a profit" % profitable)

	var sequence: int = books.sequence
	var wallet: int = books.balance("player:wallet")
	var shop_cash: int = books.balance("biz:" + shop)
	_check(SaveManager.save_game(TEST_PATH), "economy saves")
	GameClock.advance(1440)
	_check(SaveManager.load_game(TEST_PATH), "economy loads")
	_check(books.sequence == sequence and books.balance("player:wallet") == wallet and books.balance("biz:" + shop) == shop_cash, "balances and records restored")
	_check(economy.businesses[shop].owner == "player" and int(economy.loans["player:wallet"]) >= 600, "ownership and loan restored")
	_check(books.audit(), "books balance after loading")

	# A save from before the economy opens fresh books around the saved money.
	economy.after_load()
	_check(economy.ledger.audit() and economy.ledger.balance("player:bank") == 4000, "older save migrates")
	DirAccess.remove_absolute(TEST_PATH)
	DirAccess.remove_absolute(TEST_PATH + ".bak")


## Attacks on the books: each must fail without changing anything.
func _check_integrity(main: Node) -> void:
	var population = main.get_node("Population")
	var economy = main.get_node("Economy")
	var world: Node3D = main.get_node("World")
	GameClock.apply_save_data({"total_minutes": 1440 * 3 + 600})
	population.rebuild(30)
	var books = economy.ledger
	var h = population.households.values()[0]
	var wallet: String = "hh:" + h.id

	var sequence: int = books.sequence
	_check(not economy.request_transfer("player", "player:wallet", "hh:nobody", 5), "unknown recipient refused")
	_check(not economy.request_transfer("player", "player:wallet", "gov", 5), "outside account refused")
	_check(not economy.request_transfer("stranger", "player:wallet", wallet, 5), "unknown actor refused")
	_check(not economy.borrow("gov", 100), "only real accounts can borrow")
	_check(not books.transfer(wallet, "player:wallet", books.balance(wallet) + 1, "test"), "overdraft fails")
	_check(not books.transfer(wallet, wallet, 1, "test"), "transfer to self fails")
	h.money = 999999.0
	_check(int(h.money) == books.balance(wallet), "a household balance cannot be assigned")
	NetSession.mode = NetSession.Mode.CLIENT
	var refused: bool = not economy.deposit(10) and not economy.borrow("player:wallet", 10) and economy.sell(population.nearest_shop(h.home), "player:wallet", "food", 1) == 0
	economy.resign()
	economy.close_day(economy.last_closed + 1)
	NetSession.mode = NetSession.Mode.OFFLINE
	_check(refused, "a client cannot change money")
	_check(books.sequence == sequence, "failed actions leave no records")

	var shop = economy.business(population.nearest_shop(h.home))
	books.transfer("world", "player:wallet", 50000, "test funds")
	var sales_before: int = shop.sales
	var charged: int = shop.price_food
	_check(economy.sell(shop.id, "player:wallet", "food", 2) == 2, "sale completes")
	shop.price_food = 10
	_check(shop.sales - sales_before == 2 * charged, "sales are taxed at the price charged")
	shop.price_food = charged
	var cheap: float = economy.demand_at(40, 40, 100.0) * 40.0
	var dear: float = economy.demand_at(40, 120, 100.0) * 120.0
	_check(dear < cheap, "overcharging lowers revenue")
	var held: int = shop.food
	var taken: int = economy.sell(shop.id, "player:wallet", "food", 100000)
	_check(shop.food >= 0 and taken <= maxi(held, 100040), "inventory cannot go negative")

	# Unpaid bills are remembered and collected exactly once.
	books.transfer(wallet, "world", books.balance(wallet), "test")
	books.transfer("sav:" + h.id, "world", books.balance("sav:" + h.id), "test")
	economy.borrow(wallet, 10000 - int(economy.loans.get(wallet, 0)))
	books.transfer(wallet, "world", books.balance(wallet), "test")
	var key: String = wallet + "|landlords|rent"
	economy._charge(wallet, "sav:" + h.id, "landlords", 100, "rent")
	_check(int(economy.arrears.get(key, 0)) == 100, "unpaid rent is recorded")
	books.transfer("world", wallet, 150, "test funds")
	economy._collect_arrears(wallet, "sav:" + h.id)
	economy._collect_arrears(wallet, "sav:" + h.id)
	_check(not economy.arrears.has(key) and books.balance(wallet) == 50, "arrears collected once")

	# Wages an employer cannot pay stay that employer's debt.
	var worker = null
	for p in population.people.values():
		if p.job != "" and not economy.business(p.job).type in ["school", "town_hall", "clinic"]:
			worker = p
			break
	var employer: String = worker.job
	var account: String = "biz:" + employer
	books.transfer(account, "world", books.balance(account), "test")
	worker.due = 500.0
	economy.separate(worker)
	_check(int(worker.owed.get(employer, 0)) == 500 and worker.due < 1.0, "unpaid wages stay with the employer")
	var before: int = books.balance("hh:" + worker.household)
	books.transfer("world", account, 1000, "test funds")
	economy.pay_owed(worker)
	_check(books.balance("hh:" + worker.household) == before + 450 and worker.owed.is_empty(), "back pay arrives once, after tax")

	var factory = null
	for b in economy.businesses.values():
		if b.type == "factory":
			factory = b
			break
	if factory != null:
		world.services.add_stock(factory.id, 100000)
		factory.hours = 50.0
		var cash: int = books.balance(factory.account())
		economy._produce()
		_check(books.balance(factory.account()) == cash, "a full store buys no wasted inputs")
		_check(world.services.take_stock(factory.id, 100000) <= 5000, "stock limit holds")

	_check(books.audit() and economy.loan_error() == 0, "books and loans balance after attacks")

	var clean := true
	for week in 8:
		GameClock.advance(1440 * 7)
		clean = clean and books.audit() and economy.loan_error() == 0
		for b in economy.businesses.values():
			clean = clean and b.food >= 0 and b.goods >= 0 and world.services.stock(b.id) >= 0
		for value in economy.arrears.values():
			clean = clean and value > 0
	_check(clean, "eight more weeks stay consistent")

	DirAccess.remove_absolute(TEST_PATH)
	DirAccess.remove_absolute(TEST_PATH + ".bak")
	var digest := _digest(economy)
	_check(SaveManager.save_game(TEST_PATH), "books save")
	GameClock.advance(1440 * 2)
	_check(SaveManager.load_game(TEST_PATH) and _digest(economy) == digest, "every balance, loan and stock restored")

	var data: Dictionary = economy.get_save_data().duplicate(true)
	_check(economy.validate_save_data(data), "honest books accepted")
	data["ledger"]["accounts"]["player:wallet"][0] += 1000
	_check(not economy.validate_save_data(data), "edited balance rejected")
	var file_data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(TEST_PATH))
	file_data["sections"]["economy"]["ledger"]["accounts"]["player:wallet"][0] = 99999999
	var file := FileAccess.open(TEST_PATH, FileAccess.WRITE)
	file.store_string(JSON.stringify(file_data))
	file.close()
	var wallet_now: int = books.balance("player:wallet")
	_check(not SaveManager.load_game(TEST_PATH) and books.balance("player:wallet") == wallet_now, "tampered save file changes nothing")
	DirAccess.remove_absolute(TEST_PATH)


func _digest(economy: Node) -> String:
	var parts := PackedStringArray()
	var accounts: Array = economy.ledger.accounts.keys()
	accounts.sort()
	for id in accounts:
		parts.append("%s=%d" % [id, economy.ledger.balance(id)])
	var ids: Array = economy.businesses.keys()
	ids.sort()
	for id in ids:
		var b = economy.businesses[id]
		parts.append("%s:%s:%d:%d:%d:%d:%d" % [id, b.owner, b.food, b.goods, b.price_food, b.price_goods, economy.world.services.stock(id)])
	var loans: Array = economy.loans.keys()
	loans.sort()
	for id in loans:
		parts.append("%s~%d" % [id, economy.loans[id]])
	parts.append("%d/%d/%d" % [economy.ledger.sequence, economy.last_closed, economy.arrears.size()])
	return ",".join(parts)


## Vehicles, travel choices, buses and public services, end to end.
func _check_transport(main: Node) -> void:
	var population = main.get_node("Population")
	var economy = main.get_node("Economy")
	var transport = main.get_node("Transport")
	var public = main.get_node("PublicServices")
	var world: Node3D = main.get_node("World")
	var player: CharacterBody3D = main.get_node("Player")
	GameClock.apply_save_data({"total_minutes": 1440 * 4 + 480})
	population.rebuild(30)
	var books = economy.ledger

	for kind in ["police", "fire", "hospital"]:
		var staffed := 0
		for id in public.stations(kind):
			staffed += 1 if economy.staff(id) > 0 else 0
		_check(staffed > 0 and staffed == public.stations(kind).size(), "%d %s stations, all staffed" % [staffed, kind])

	# Residents choose by distance, ownership and money, and pay for it.
	var h = null
	var adult = null
	for candidate in population.households.values():
		if transport.vehicle_of(candidate.id) == null:
			h = candidate
			break
	adult = population.people[h.members[0]]
	var home: Dictionary = world.services.record(h.home)
	var station: Dictionary = world.services.record(public.stations("police")[0])
	var far: Dictionary = home
	for id in public.stations("hospital"):
		var record: Dictionary = world.services.record(id)
		if record["position"].distance_to(home["position"]) > far["position"].distance_to(home["position"]):
			far = record
	books.transfer("world", "hh:" + h.id, 500, "test funds")
	var wallet: int = books.balance("hh:" + h.id)
	transport.begin_trip(adult, h, home, far)
	_check(adult.mode in ["bus", "jeep"] and books.balance("hh:" + h.id) < wallet, "no vehicle: pays a fare")
	books.transfer("hh:" + h.id, "world", books.balance("hh:" + h.id), "test")
	books.transfer("sav:" + h.id, "world", books.balance("sav:" + h.id), "test")
	transport.begin_trip(adult, h, home, far)
	_check(adult.mode == "walk", "no money: walks")
	var car = transport._add_vehicle("car", h.id, home["position"])
	car.fuel = 1.0
	books.transfer("world", "hh:" + h.id, 2000, "test funds")
	var fuel_paid: int = books.total("fuel")
	transport.begin_trip(adult, h, home, far)
	_check(adult.mode == "car" and books.total("fuel") > fuel_paid and car.condition < 100.0, "drives, buys fuel and wears the car")
	_check(station["kind"] == "police", "station buildings carry their purpose")

	# Buying and driving the player's vehicle.
	books.transfer("player:wallet", "world", books.balance("player:wallet"), "test")
	books.transfer("player:bank", "world", books.balance("player:bank"), "test")
	var town: Vector3 = transport.stop_position("talisay")
	# Stand outdoors, so a refusal can only be about money.
	await _teleport(world, player, town + Vector3(0.0, 1.2, 14.0))
	_check(transport.buy("scooter").begins_with("A scooter costs"), "cannot buy without money")
	books.transfer("world", "player:wallet", 20000, "test funds")
	transport.buy("scooter")
	var v = transport.vehicle_of("player")
	_check(v != null and books.balance("player:wallet") == 20000 - 3300, "scooter bought with tax")
	transport.drive()
	_check(transport.driving == v.id and player.drive_speed > 4.5, "driving is faster than walking")
	player.apply_save_data({"position": [player.position.x, player.position.y, player.position.z], "yaw": 0.0, "world": 2})
	var fuel: float = v.fuel
	var start := player.position
	Input.action_press("ui_up")
	for i in 90:
		await get_tree().physics_frame
	Input.action_release("ui_up")
	_check(start.distance_to(player.position) > 8.0 and v.fuel < fuel and v.condition < 100.0, "driving uses fuel and wears the scooter")
	await _teleport(world, player, town + Vector3(0.0, 1.2, 6.0))
	v.condition = 50.0
	v.fuel = 1.0
	_check(transport.refuel().begins_with("Added") and v.fuel > 1.0, "refuels at a garage")
	_check(transport.repair().begins_with("Repaired") and v.condition == 100.0, "repairs at a garage")
	transport.park()
	_check(transport.driving == "" and player.drive_speed == 0.0, "vehicle parked")

	# Bus: wait, board, pay, ride, arrive.
	await _teleport(world, player, town + Vector3(0.0, 1.2, 0.0))
	_check(transport.stop_here() == "talisay" and "bagong_silang" in transport.destinations("talisay"), "bus stop with a route")
	var fares: int = books.total("fare")
	_check(transport.board("bagong_silang").begins_with("Waiting"), "waits for the scheduled bus")
	var rode := false
	for i in 200:
		GameClock.advance(1)
		await get_tree().physics_frame
		rode = rode or player.riding
		if transport.ticket.is_empty():
			break
	var there: Vector3 = transport.stop_position("bagong_silang")
	_check(rode and books.total("fare") > fares and Vector2(player.position.x - there.x, player.position.z - there.z).length() < 10.0, "bus carried the player for a fare")

	# Emergencies: real dispatch, travel time and consequences.
	var shop = null
	for b in economy.businesses.values():
		if b.type == "shop" and b.settlement == "talisay":
			shop = b
			break
	var at: Vector3 = world.services.record(shop.id)["position"]
	books.transfer("world", "biz:" + shop.id, 1000, "test funds")
	var cash: int = books.balance("biz:" + shop.id)
	var crime: Dictionary = public.report("crime", shop.id, at, 300)
	_check(books.balance("biz:" + shop.id) == cash - 300 and crime["state"] == "enroute", "theft reported and police dispatched")
	GameClock.advance(int(crime["arrive"]) - GameClock.total_minutes + 25)
	_check(crime["state"] == "done" and books.total("recovered") >= 300, "police arrived and recovered the money")
	var fire: Dictionary = public.report("fire", shop.id, at)
	var damage: int = books.total("fire damage")
	GameClock.advance(60)
	_check(fire["state"] == "done" and books.total("fire damage") > damage, "fire put out; damage paid for")
	var patient = population.people.values()[0]
	var medical: Dictionary = public.report("medical", patient.id, world.services.record(patient.location)["position"])
	_check(patient.health <= 15.0, "medical emergency harms the patient")
	GameClock.advance(int(medical["arrive"]) - GameClock.total_minutes + 25)
	_check(medical["state"] == "done" and patient.health >= 70.0 and books.total("medical fee") > 0, "hospital treated and billed the patient")

	# School needs a teacher; the government counter works in person.
	var school := ""
	for list in world.layout.buildings_by_chunk.values():
		for record in list:
			if record["kind"] == "school" and school == "":
				school = record["id"]
	var pupil = population.people.values()[1]
	var was_at: String = pupil.location
	# Each call dismisses one worker.
	while population.lay_off(school):
		pass
	var studied: float = pupil.study
	pupil.activity = "study at school"
	pupil.location = school
	population._apply_time(pupil, population.households[pupil.household], GameClock.total_minutes, 60)
	_check(pupil.study == studied, "no teacher, no learning")
	population.recruit_public(school)
	population._apply_time(pupil, population.households[pupil.household], GameClock.total_minutes, 60)
	_check(pupil.study > studied, "a staffed school teaches")
	pupil.location = was_at
	pupil.activity = "rest"
	player.position = world.services.record(school)["position"] + Vector3(0.0, 1.2, 0.0)
	_check(public.enroll().begins_with("Enrolled"), "player enrols")
	var level: int = economy.player_education
	GameClock.advance(601)
	_check(economy.player_education == level + 1, "attending raises education")

	GameClock.advance(1440 * 10)
	var total_trips := 0
	for mode in transport.trips:
		total_trips += int(transport.trips[mode])
	print("trips %s, emergencies %s" % [str(transport.trips), str(public.counts)])
	_check(total_trips > 1000 and transport.trips["walk"] > 0 and transport.trips["bus"] + transport.trips["jeep"] > 0 and transport.trips["scooter"] + transport.trips["car"] > 0, "residents walk, ride and drive")
	_check(public.counts["resolved"] > public.counts["expired"], "most emergencies are answered")
	for kind in ["fare", "fuel", "fuel tax", "parking", "transit operations"]:
		_check(books.total(kind) > 0, "money flowed as " + kind)
	_check(books.audit() and economy.loan_error() == 0, "books balance with transport and services")

	DirAccess.remove_absolute(TEST_PATH)
	DirAccess.remove_absolute(TEST_PATH + ".bak")
	var owned: int = transport.vehicles.size()
	var tank: float = v.fuel
	_check(SaveManager.save_game(TEST_PATH), "transport saves")
	transport.vehicles.clear()
	economy.player_education = 0
	_check(SaveManager.load_game(TEST_PATH), "transport loads")
	_check(transport.vehicles.size() == owned and is_equal_approx(transport.vehicle_of("player").fuel, tank) and economy.player_education == level + 1, "vehicles and education restored")
	DirAccess.remove_absolute(TEST_PATH)


## Routes between real places, vehicle limits and the faults found by audit.
func _check_travel_audit(main: Node) -> void:
	var population = main.get_node("Population")
	var economy = main.get_node("Economy")
	var transport = main.get_node("Transport")
	var public = main.get_node("PublicServices")
	var world: Node3D = main.get_node("World")
	var player: CharacterBody3D = main.get_node("Player")
	var travel: GDScript = load("res://src/population/travel.gd")
	GameClock.apply_save_data({"total_minutes": 1440 * 5 + 600})
	population.rebuild(30)
	var books = economy.ledger

	for line in transport.config["lines"].size():
		var stops: Array = transport.stops_of(line, 1)
		for i in stops.size() - 1:
			var from: Vector3 = transport.stop_position(stops[i])
			var to: Vector3 = transport.stop_position(stops[i + 1])
			var leg: PackedVector3Array = world.roads.route(from, to)
			_check(leg.size() > 1 and leg[0].distance_to(from) < 5.0 and leg[leg.size() - 1].distance_to(to) < 5.0, "bus leg %s to %s is connected" % [stops[i], stops[i + 1]])

	# Home to work, shop, hospital and school for a spread of residents.
	var places := {"shop": [], "hospital": [], "school": []}
	for list in world.layout.buildings_by_chunk.values():
		for record in list:
			if places.has(record["kind"]):
				places[record["kind"]].append(record)
	var routes := 0
	var broken := 0
	var wading := 0
	var through := 0
	var homes: Array = population.households.values()
	for n in 40:
		var h = homes[(n * 7) % homes.size()]
		var home: Dictionary = world.services.record(h.home)
		var targets: Array = []
		var job: String = population.people[h.members[0]].job
		if job != "":
			targets.append(world.services.record(job))
		for kind in places:
			var best: Dictionary = places[kind][0]
			for record in places[kind]:
				if record["position"].distance_squared_to(home["position"]) < best["position"].distance_squared_to(home["position"]):
					best = record
			targets.append(best)
		for target in targets:
			var path: PackedVector3Array = travel.build(world, home, target)
			routes += 1
			if path.size() < 4 or not path[path.size() - 1].is_equal_approx(target["position"]):
				broken += 1
				continue
			var wet := false
			var hit := false
			for i in path.size() - 1:
				var steps := maxi(1, ceili(path[i].distance_to(path[i + 1]) / 4.0))
				for step in steps + 1:
					var at := path[i].lerp(path[i + 1], float(step) / steps)
					var flat := Vector2(at.x, at.z)
					wet = wet or (world.data.height_at(at.x, at.z) < -0.5 and world.data.road_clearance(flat) > 2.0)
					var inside: Dictionary = world.building_at(at)
					hit = hit or (not inside.is_empty() and inside["kind"] != "field" and inside["id"] != home["id"] and inside["id"] != target["id"])
			wading += 1 if wet else 0
			through += 1 if hit else 0
	_check(broken == 0, "%d routes reach their destination" % routes)
	_check(wading <= routes / 100, "%d routes cross water off a road" % wading)
	_check(through <= routes / 100, "%d routes pass through another building" % through)

	var total: PackedFloat32Array = travel.distances(PackedVector3Array([Vector3.ZERO, Vector3(10, 0, 0), Vector3(10, 0, 10)]))
	var mid: Vector3 = travel.point_at(PackedVector3Array([Vector3.ZERO, Vector3(10, 0, 0), Vector3(10, 0, 10)]), total, 0.75)
	_check(mid.is_equal_approx(Vector3(10, 0, 5)), "positions along a route are exact")

	# A household vehicle is in one place with one driver.
	var h = null
	for candidate in population.households.values():
		if candidate.members.size() >= 2 and transport.vehicle_of(candidate.id) == null:
			var second = population.people[candidate.members[1]]
			if second.age >= 19.0:
				h = candidate
				break
	_check(h != null, "found a two-adult household")
	var first = population.people[h.members[0]]
	var other = population.people[h.members[1]]
	var home: Dictionary = world.services.record(h.home)
	var hospital: Dictionary = places["hospital"][0]
	for record in places["hospital"]:
		if record["position"].distance_squared_to(home["position"]) > hospital["position"].distance_squared_to(home["position"]):
			hospital = record
	var car = transport._add_vehicle("car", h.id, home["position"])
	books.transfer("world", "hh:" + h.id, 3000, "test funds")
	transport.begin_trip(first, h, home, hospital)
	transport.begin_trip(other, h, home, hospital)
	_check(first.mode == "car" and other.mode != "car", "one car cannot make two trips at once")
	car.condition = 10.0
	transport.daily(economy.last_closed)
	_check(car.condition == 100.0 and car.at == "", "household vehicle comes home and is repaired")

	# Player vehicle: walls, forecourt parking, roadside parking and selling.
	books.transfer("world", "player:wallet", 20000, "test funds")
	var town: Vector3 = transport.stop_position("talisay")
	await _teleport(world, player, town + Vector3(0.0, 1.2, 8.0))
	transport.buy("scooter")
	transport.drive()
	var house := {}
	for list in world.layout.buildings_by_chunk.values():
		for record in list:
			if house.is_empty() and record["settlement"] == "talisay" and record["kind"] == "house" and record["door"] == 1:
				house = record
	var door: Vector3 = house["position"] + Vector3(0.0, 1.2, house["size"].z * 0.5 + 2.0)
	transport.park()
	transport.vehicle_of("player").place(door)
	await _teleport(world, player, door)
	transport.drive()
	player.apply_save_data({"position": [door.x, door.y, door.z], "yaw": 0.0, "world": 2})
	Input.action_press("ui_up")
	for i in 40:
		await get_tree().physics_frame
	Input.action_release("ui_up")
	_check(world.building_at(player.position).is_empty(), "a vehicle cannot drive indoors")
	transport.park()
	await _teleport(world, player, town + Vector3(0.0, 1.2, 8.0))
	transport.vehicle_of("player").place(player.position)
	transport.drive()
	var before: int = public.active().size()
	_check(transport.park() == "Parked" and public.active().size() == before, "parking at the garage is legal")
	var road := Vector3.ZERO
	for seg in world.data.segments:
		if seg["kind"] == "highway":
			var mid_point: Vector3 = (seg["a"] + seg["b"]) * 0.5
			if world.data.settlement_at(Vector2(mid_point.x, mid_point.z), 100.0).is_empty() and world.data.height_at(mid_point.x, mid_point.z) > mid_point.y - 1.0:
				road = mid_point
				break
	await _teleport(world, player, road + Vector3(0.0, 1.2, 0.0))
	transport.vehicle_of("player").place(player.position)
	transport.drive()
	_check(transport.park() == "Parked illegally", "stopping on a highway is an offence")
	_check(transport.sell().begins_with("Sold") and transport.vehicle_of("player") == null, "vehicle sold")

	# A skipped bus is not boarded afterwards.
	await _teleport(world, player, town + Vector3(0.0, 1.2, 0.0))
	transport.board("bagong_silang")
	GameClock.advance(200)
	await get_tree().physics_frame
	await get_tree().physics_frame
	var current := false
	if not transport.ticket.is_empty():
		var leaves: int = int(transport.ticket["dep"]) + transport.offset(int(transport.ticket["line"]), int(transport.ticket["dir"]), int(transport.ticket["from"]))
		current = GameClock.total_minutes <= leaves + 4
	_check(current, "a skipped bus is replaced by the next one")
	transport.get_off()

	# Response follows roads and posts stay staffed.
	var station: String = public.stations("fire")[0]
	while population.lay_off(station):
		pass
	_check(economy.staff(station) == 0, "station emptied")
	public.daily()
	_check(economy.staff(station) > 0, "station restaffed")
	var patient = population.people.values()[3]
	var call: Dictionary = public.report("medical", patient.id, world.services.record(patient.location)["position"])
	if call["state"] == "enroute":
		GameClock.advance(maxi(int(call["arrive"]) - GameClock.total_minutes, 1))
		_check(patient.activity == "hospital care", "patient is in hospital")
		population._average(patient, GameClock.total_minutes)
		_check(patient.activity == "hospital care", "distant patients stay until treated")
	GameClock.advance(1440 * 7)
	var attended := 0
	var workers := 0
	var seen := {}
	for step in 288:
		GameClock.advance(10)
		for p in population.people.values():
			if p.activity == "work" and p.location == p.job:
				seen[p.id] = true
	for p in population.people.values():
		if p.stage() == "adult" and p.job != "" and p.health >= 30.0:
			workers += 1
			attended += 1 if seen.has(p.id) else 0
	_check(attended > workers * 0.6, "%d of %d workers reached work over two days" % [attended, workers])
	_check(books.audit() and economy.loan_error() == 0, "books balance after the travel audit")


## The player's character, needs, home, actions and touch interface.
func _check_life(main: Node) -> void:
	var population = main.get_node("Population")
	var economy = main.get_node("Economy")
	var transport = main.get_node("Transport")
	var life = main.get_node("Life")
	var ui = main.get_node("PlayerUi")
	var creator = main.get_node("CreatorUi")
	var world_ui = main.get_node("WorldUi")
	var signs = main.get_node("Signs")
	var hud = main.get_node("Hud")
	var world: Node3D = main.get_node("World")
	var player: CharacterBody3D = main.get_node("Player")
	var person = main.get_node("Player")
	GameClock.apply_save_data({"total_minutes": 1440 * 10 + 600})
	population.rebuild(30)
	var books = economy.ledger

	# The model, its skeleton and its animations.
	var rigs: Array = person.avatar.find_children("*", "Skeleton3D", true, false)
	_check(rigs.size() == 1 and rigs[0].get_bone_count() >= 12, "character has a skeleton")
	var clips := true
	for clip in ["idle", "walk", "run", "sit"]:
		clips = clips and person.avatar.animation != null and person.avatar.animation.has_animation(clip)
	_check(clips, "idle, walk, run and sit animations")
	var parts := true
	for part in ["skin", "shirt", "pants", "shoes", "hair_short", "hair_long", "hair_bun", "hair_curly"]:
		parts = parts and person.avatar.mesh(part) != null
	_check(parts, "appearance parts present")

	_check(creator.panel.visible and not life.created, "new players are asked to create a character")
	var shirt: Color = person.avatar.mesh("shirt").material_override.albedo_color
	creator._cycle("shirt")
	creator._name.text = "Tala Cruz"
	creator.confirm()
	_check(life.created and life.full_name == "Tala Cruz" and not creator.panel.visible, "character created")
	_check(person.avatar.mesh("shirt").material_override.albedo_color != shirt, "clothing choice applied")

	ui._switch_view()
	_check(person.camera_distance() == 0.0 and not person.avatar.mesh("hair_short").visible, "first-person view")
	ui._switch_view()
	_check(person.camera_distance() > 3.0 and person.avatar.mesh("hair_short").visible, "third-person view")

	var town: Vector3 = transport.stop_position("talisay")
	await _teleport(world, player, town + Vector3(0.0, 1.2, 14.0))
	Input.action_press("ui_up")
	for i in 30:
		await get_tree().physics_frame
	_check(person.avatar._playing == "walk", "walking is animated")
	Input.action_release("ui_up")
	for i in 30:
		await get_tree().physics_frame
	_check(person.avatar._playing == "idle", "standing is animated")

	# Needs and their consequences.
	GameClock.advance(200)
	_check(life.needs["hunger"] < 90.0 and life.needs["thirst"] < 90.0, "needs fall with time")
	economy.player_food = 0
	_check(life.eat().begins_with("You have no meals"), "cannot eat without food")
	economy.player_food = 1
	var hunger: float = life.needs["hunger"]
	life.needs["hunger"] = 30.0
	life.eat()
	_check(life.needs["hunger"] == 70.0 and economy.player_food == 0 and hunger > 0.0, "eating uses a meal")
	life.needs["energy"] = 5.0
	life.change("energy", 0.0)
	_check(person.speed_factor < 1.0 and not person.can_run and not life.can_work(), "exhaustion slows, stops running and work")
	life.needs["energy"] = 80.0
	life.needs["hygiene"] = 10.0
	life.change("energy", 0.0)
	var any_job: String = economy.listings(player.position, 1)[0]
	_check(economy.apply_for_job(any_job) == "Wash before applying for a job", "hygiene matters to employers")

	# Finding public buildings.
	var served := 0
	for s in world.data.settlements:
		var found := {}
		for list in world.layout.buildings_by_chunk.values():
			for record in list:
				if record["settlement"] == s["id"]:
					found[record["kind"]] = true
		served += 1 if found.has("town_hall") and found.has("school") else 0
	_check(served == 10, "every settlement has a town hall and a school")
	_check(ui.find("Town hall", "town_hall") and world_ui.destination == "Town hall", "finds the nearest town hall")
	_check(not world_ui.map.route.is_empty() and signs.beacon.visible, "route and beacon shown")

	# Renting a home and living in it.
	books.transfer("world", "player:wallet", 20000, "test funds")
	var house: Dictionary = life.nearest_building("house", true)
	var home_id: String = house["id"]
	await _teleport(world, player, house["position"] + Vector3(0.0, 1.2, 0.0))
	signs.refresh()
	var vacant: int = world.services.vacancies(home_id)
	_check(life.rent(home_id).begins_with("This is now your home"), "home rented with a deposit")
	_check(life.home == home_id and world.services.vacancies(home_id) == vacant - 1, "home is occupied")
	var offered: Array = []
	for entry in ui.actions():
		offered.append(entry[0])
	_check("Sleep" in offered and "Wash" in offered, "home offers sleep and washing")
	life.needs["energy"] = 20.0
	var before_sleep := GameClock.total_minutes
	life.sleep()
	_check(life.needs["energy"] > 40.0 and GameClock.total_minutes - before_sleep >= 120, "sleeping restores energy and time passes")
	life.shower()
	_check(life.needs["hygiene"] > 99.0, "washing restores hygiene")
	life.needs["thirst"] = 10.0
	life.drink()
	_check(life.needs["thirst"] >= 69.0, "drinking restores thirst")
	var rent_paid: int = books.total("rent")
	life.daily()
	_check(books.total("rent") > rent_paid, "rent is charged")

	# Out in the town.
	var park := {}
	var shop := {}
	for list in world.layout.buildings_by_chunk.values():
		for record in list:
			if record["settlement"] == "talisay" and record["kind"] == "park" and park.is_empty():
				park = record
			if record["settlement"] == "talisay" and record["kind"] == "shop" and shop.is_empty():
				shop = record
	await _teleport(world, player, park["position"] + Vector3(0.0, 1.2, 3.0))
	life.needs["fun"] = 20.0
	life.relax()
	_check(life.needs["fun"] > 50.0, "a park restores recreation")
	await _teleport(world, player, shop["position"] + Vector3(0.0, 1.2, 0.0))
	life.needs["hunger"] = 20.0
	_check(life.buy_meal().begins_with("You bought a meal") and life.needs["hunger"] > 50.0, "buys a meal at a shop")
	var friend = population.people.values()[5]
	await _teleport(world, player, population.position_of(friend) + Vector3(1.0, 1.2, 0.0))
	player.position = population.position_of(friend) + Vector3(1.0, 1.2, 0.0)
	population.retier()
	_check(life.chat().begins_with("You chatted") and life.friends.size() == 1, "talking to a resident builds friendship")

	var hospital: Dictionary = life.nearest_building("hospital")
	var fees: int = books.total("medical fee")
	life.needs["health"] = 1.0
	GameClock.advance(1)
	_check(life.needs["health"] >= 60.0 and books.total("medical fee") > fees, "collapse means hospital and a bill")
	_check(player.position.distance_to(hospital["position"]) < 80.0, "wakes at a hospital")

	# The drive button appears on screen after buying.
	await _teleport(world, player, town + Vector3(0.0, 1.2, 14.0))
	transport.buy("scooter")
	for i in 40:
		await get_tree().process_frame
	_check("DRIVE" in hud.action_labels(), "a DRIVE button is offered beside the vehicle")

	var lanes: GDScript = load("res://src/transport/lanes.gd")
	lanes.forget()
	var north: Vector3 = lanes.place(Vector3.ZERO, Vector3.FORWARD, 4.0)
	var south: Vector3 = lanes.place(Vector3.ZERO, Vector3.BACK, 4.0)
	var behind: Vector3 = lanes.place(Vector3.ZERO, Vector3.FORWARD, 4.0)
	_check(north.distance_to(south) >= 4.0, "opposing vehicles use separate lanes")
	_check(north.distance_to(behind) >= 3.0, "a following vehicle keeps its distance")

	DirAccess.remove_absolute(TEST_PATH)
	DirAccess.remove_absolute(TEST_PATH + ".bak")
	_check(SaveManager.save_game(TEST_PATH), "life saves")
	life.full_name = "Changed"
	life.home = ""
	life.needs["fun"] = 1.0
	_check(SaveManager.load_game(TEST_PATH), "life loads")
	_check(life.full_name == "Tala Cruz" and life.home == home_id and life.needs["fun"] > 1.0 and life.look["shirt"] == 1, "identity, home, needs and looks restored")
	_check(books.audit() and economy.loan_error() == 0, "books balance after daily life")
	life.leave_home()
	life.created = false
	DirAccess.remove_absolute(TEST_PATH)


## Calendar, weather, government, population change, building and time away.
func _check_society(main: Node) -> void:
	var population = main.get_node("Population")
	var economy = main.get_node("Economy")
	var transport = main.get_node("Transport")
	var society = main.get_node("Society")
	var weather = main.get_node("Weather")
	var government = main.get_node("Government")
	var resume = main.get_node("Resume")
	var life = main.get_node("Life")
	var world: Node3D = main.get_node("World")
	GameClock.apply_save_data({"total_minutes": 1440 * 60 + 480})
	population.rebuild(30)
	society.events_enabled = true
	weather.frozen = false
	var books = economy.ledger

	var calendar: GDScript = load("res://src/world/calendar.gd")
	_check(calendar.text(0) == "Mon 1 Jan, Year 1, Spring", "calendar starts correctly")
	_check(calendar.year(60) == 2 and calendar.season(15) == 1 and calendar.season(45) == 3, "years and seasons advance")

	var seen := {}
	for i in 60:
		GameClock.advance(360)
		seen[weather.current] = true
	_check(seen.size() >= 3, "weather changes: %s" % str(seen.keys()))
	GameClock.apply_save_data({"total_minutes": 1440 * 80 + 720})
	weather.current = "clear"
	weather.apply_light()
	var noon: float = world.sun.light_energy
	GameClock.apply_save_data({"total_minutes": 1440 * 80 + 60})
	weather.apply_light()
	_check(noon > 0.8 and world.sun.light_energy < 0.2, "day and night")

	var h = population.households.values()[0]
	var home: Dictionary = world.services.record(h.home)
	var far: Dictionary = world.services.record(population.households.values()[population.households.size() - 1].home)
	var dry: int = transport._duration("car", home, far)
	weather.current = "typhoon"
	_check(transport._duration("car", home, far) > dry, "storms slow travel")
	weather.current = "clear"

	# Government reacts to the treasury.
	government.reset()
	books.transfer("gov", "world", books.balance("gov") + 500000, "test")
	government.review()
	_check(government.income_tax == 11 and economy.income_tax == 11, "a deficit raises taxes")
	books.transfer("world", "gov", 1500000, "test")
	government.review()
	_check(economy.income_tax == 10, "a surplus lowers them")

	# Births, deaths and newcomers keep every record consistent.
	var parent = null
	var family = null
	for candidate in population.households.values():
		var first = population.people[candidate.members[0]]
		if first.spouse in candidate.members:
			parent = first
			family = candidate
			break
	var count: int = population.people.size()
	var baby = population.birth(family, parent)
	_check(population.people.size() == count + 1 and baby.parents.has(parent.id), "a child is born into a family")
	_check_consistency(population)

	var doomed = population.households.values()[3]
	var doomed_id: String = doomed.id
	transport._add_vehicle("scooter", doomed_id, world.services.record(doomed.home)["position"])
	economy.borrow("hh:" + doomed_id, 500)
	var doomed_home: String = doomed.home
	var vacancies: int = world.services.vacancies(doomed_home)
	for id in doomed.members.duplicate():
		population.remove_resident(population.people[id])
	population.retier()
	_check(not population.households.has(doomed_id) and world.services.vacancies(doomed_home) > vacancies, "an emptied home becomes free")
	_check(transport.vehicle_of(doomed_id) == null and books.balance("hh:" + doomed_id) == 0, "their vehicle and money are settled")
	_check(books.audit() and economy.loan_error() == 0, "books balance after a household ends")
	_check_consistency(population)

	var households: int = population.households.size()
	_check(population.immigrate("talisay") and population.households.size() == households + 1, "newcomers move in")
	_check_consistency(population)

	# Construction adds real housing.
	var site: String = society.start_project(82)
	_check(site != "" and world.services.record(site).get("site", false), "construction starts")
	society.construction(86)
	var built: Dictionary = world.services.record(site)
	_check(built["kind"] == "apartment" and world.services.vacancies(site) == 12, "new apartments can be lived in")

	var roads: float = government.road_condition
	society.disaster("Typhoon")
	_check(government.road_condition < roads and books.total("disaster repairs") > 0, "disasters cause damage")
	var guest = null
	for p in population.people.values():
		if population.households[p.household].settlement == "marisol":
			guest = p
			break
	guest.fun = 10.0
	weather.current = "clear"
	society.festival(706)
	_check(guest.fun >= 35.0 and books.total("festival") > 0, "festivals are held and paid for")

	# Half a year of independent life.
	count = population.people.size()
	var sound := true
	for month in 6:
		GameClock.advance(1440 * 5)
		sound = sound and books.audit() and economy.loan_error() == 0
		for b in economy.businesses.values():
			sound = sound and b.food >= 0 and b.goods >= 0 and world.services.stock(b.id) >= 0
		print("month %d: %d residents, %d households, unemployment %.0f%%, income tax %d%%, weather %s" % [month + 1, population.people.size(), population.households.size(), economy.unemployment() * 100.0, economy.income_tax, weather.current])
	_check(sound, "books and stock stay sound for six months")
	_check(population.people.size() > count * 0.8 and population.people.size() < count * 1.6, "population stays believable")
	_check(economy.unemployment() < 0.3, "work remains available")
	_check(not society.news.is_empty(), "the world reports its events")
	_check_consistency(population)

	var tax: int = government.income_tax
	var reports: int = society.news.size()
	count = population.people.size()
	DirAccess.remove_absolute(TEST_PATH)
	DirAccess.remove_absolute(TEST_PATH + ".bak")
	_check(SaveManager.save_game(TEST_PATH), "society saves")
	government.income_tax = 1
	society.news.clear()
	_check(SaveManager.load_game(TEST_PATH), "society loads")
	_check(government.income_tax == tax and society.news.size() == reports and population.people.size() == count, "policy, news and people restored")
	_check(world.services.record(site)["kind"] == "apartment", "new buildings survive loading")

	# Closing and reopening.
	life.create("Test Resident", life.look)
	resume.path = "user://autosave_test.json"
	DirAccess.remove_absolute(resume.path)
	_check(resume.autosave(), "automatic save written")
	var thirst: float = life.needs["thirst"]
	var clock: int = GameClock.total_minutes
	_check(resume.catch_up(100000.0) == 2880, "time away is capped at two days")
	_check(resume.catch_up(100000.0) == 0 and not resume.autosave(), "it cannot be applied twice at once")
	for i in 400:
		await get_tree().process_frame
		if resume.pending == 0:
			break
	var passed: int = GameClock.total_minutes - clock
	_check(resume.pending == 0 and passed >= 2880 and passed < 2940, "offline progress completed")
	_check(not population.coarse and absf(life.needs["thirst"] - thirst) < 1.0, "the player was not starved while away")
	_check(resume.catch_up(-500.0) == 0 and resume.catch_up(20.0) == 0, "no progress for a short or backwards clock")

	_check(resume.autosave(), "saved on leaving")
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(resume.path))
	data["sections"]["meta"]["saved_at"] = resume.now_seconds() - 600.0
	var file := FileAccess.open(resume.path, FileAccess.WRITE)
	file.store_string(JSON.stringify(data))
	file.close()
	clock = GameClock.total_minutes
	_check(resume.restore() and resume.pending >= 290 and resume.pending <= 310, "reopening replays the absence")
	for i in 100:
		await get_tree().process_frame
		if resume.pending == 0:
			break
	clock = GameClock.total_minutes
	_check(resume.restore() and resume.pending == 0, "the same absence is not replayed again")
	_check(books.audit() and economy.loan_error() == 0, "books balance after time away")
	_check_consistency(population)

	DirAccess.remove_absolute(resume.path)
	DirAccess.remove_absolute(resume.path + ".bak")
	DirAccess.remove_absolute(TEST_PATH)
	DirAccess.remove_absolute(TEST_PATH + ".bak")
	life.created = false


func _teleport(world: Node3D, player: CharacterBody3D, at: Vector3) -> void:
	player.position = at
	player.velocity = Vector3.ZERO
	world.ensure_ground(at)
	for i in 60:
		await get_tree().physics_frame


func _check(condition: bool, label: String) -> void:
	print(("ok   " if condition else "FAIL ") + label)
	if not condition:
		_failures += 1
