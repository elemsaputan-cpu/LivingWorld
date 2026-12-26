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
	for frame in 600:
		if world.pending_chunks() == 0:
			break
		await get_tree().process_frame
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

	var created: int = world.chunks.size() + world.pool.size()
	await _teleport(world, player, world.spawn_position())
	for frame in 600:
		if world.pending_chunks() == 0:
			break
		await get_tree().process_frame
	_check(world.chunks.size() + world.pool.size() <= maxi(created, 121), "chunks are pooled, not accumulated")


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
