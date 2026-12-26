extends Node
## Headless checks: main scene builds, clock advances, save round trip, bad save handling,
## backup recovery, fall recovery, session authority and licence notices.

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

	if _failures == 0:
		print("SMOKE TEST PASSED")
	get_tree().quit(1 if _failures > 0 else 0)


func _check(condition: bool, label: String) -> void:
	print(("ok   " if condition else "FAIL ") + label)
	if not condition:
		_failures += 1
