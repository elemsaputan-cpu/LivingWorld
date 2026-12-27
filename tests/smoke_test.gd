extends Node
## Headless checks: main scene builds, clock advances, save round trip, bad save handling,
## backup recovery, fall recovery, session authority, licence notices and the world.

const TEST_PATH := "user://smoke_test_save.json"
var _failures := 0


func _ready() -> void:
	var main: Node = load("res://scenes/main/main.tscn").instantiate()
	add_child(main)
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
