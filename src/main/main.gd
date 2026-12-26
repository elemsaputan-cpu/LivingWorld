extends Node
## Composition root: builds the world, player and HUD and connects them.

const TestWorld := preload("res://src/world/test_world.gd")
const Player := preload("res://src/player/player.gd")
const Hud := preload("res://src/ui/hud.gd")


func _ready() -> void:
	var world := TestWorld.new()
	world.name = "World"
	add_child(world)

	var hud := Hud.new()
	hud.name = "Hud"
	add_child(hud)

	var player := Player.new()
	player.name = "Player"
	player.position = Vector3(0.0, 1.0, 6.0)
	player.hud = hud
	add_child(player)
