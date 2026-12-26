extends Node
## Composition root: builds the world, player and HUD and connects them.

const World := preload("res://src/world/world.gd")
const Player := preload("res://src/player/player.gd")
const Hud := preload("res://src/ui/hud.gd")
const WorldUi := preload("res://src/ui/world_ui.gd")


func _ready() -> void:
	var world := World.new()
	world.name = "World"
	add_child(world)

	var hud := Hud.new()
	hud.name = "Hud"
	add_child(hud)

	var player := Player.new()
	player.name = "Player"
	player.position = world.spawn_position()
	player.hud = hud
	player.world = world
	world.ensure_ground(player.position)
	add_child(player)
	world.focus = player

	var world_ui := WorldUi.new()
	world_ui.name = "WorldUi"
	world_ui.world = world
	world_ui.hud = hud
	world_ui.player = player
	add_child(world_ui)
