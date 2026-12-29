extends Node
## Composition root: builds the world, player, HUD and residents and connects them.

const World := preload("res://src/world/world.gd")
const Player := preload("res://src/player/player.gd")
const Hud := preload("res://src/ui/hud.gd")
const WorldUi := preload("res://src/ui/world_ui.gd")
const Population := preload("res://src/population/population.gd")
const Crowd := preload("res://src/population/crowd.gd")
const PeopleUi := preload("res://src/ui/people_ui.gd")
const Economy := preload("res://src/economy/economy.gd")
const EconomyUi := preload("res://src/ui/economy_ui.gd")
const Transport := preload("res://src/transport/transport.gd")
const PublicServices := preload("res://src/services/public_services.gd")
const TransportView := preload("res://src/transport/transport_view.gd")
const TransportUi := preload("res://src/ui/transport_ui.gd")
const Life := preload("res://src/life/life.gd")
const Signs := preload("res://src/ui/signs.gd")
const CreatorUi := preload("res://src/ui/creator_ui.gd")
const PlayerUi := preload("res://src/ui/player_ui.gd")
const Weather := preload("res://src/society/weather.gd")
const Government := preload("res://src/society/government.gd")
const Society := preload("res://src/society/society.gd")
const Resume := preload("res://src/society/resume.gd")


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

	var population := Population.new()
	population.name = "Population"
	population.setup(world, player)
	add_child(population)

	var economy := Economy.new()
	economy.name = "Economy"
	economy.setup(world, population)
	add_child(economy)

	var crowd := Crowd.new()
	crowd.name = "Crowd"
	crowd.population = population
	add_child(crowd)

	var people_ui := PeopleUi.new()
	people_ui.name = "PeopleUi"
	people_ui.hud = hud
	people_ui.population = population
	add_child(people_ui)

	var economy_ui := EconomyUi.new()
	economy_ui.name = "EconomyUi"
	economy_ui.hud = hud
	economy_ui.economy = economy
	add_child(economy_ui)

	var transport := Transport.new()
	transport.name = "Transport"
	transport.setup(world, population, economy, player)
	add_child(transport)

	var public_services := PublicServices.new()
	public_services.name = "PublicServices"
	public_services.setup(world, population, economy)
	add_child(public_services)

	var view := TransportView.new()
	view.name = "TransportView"
	view.transport = transport
	view.public_services = public_services
	add_child(view)

	var transport_ui := TransportUi.new()
	transport_ui.name = "TransportUi"
	transport_ui.hud = hud
	transport_ui.transport = transport
	transport_ui.public_services = public_services
	add_child(transport_ui)

	var life := Life.new()
	life.name = "Life"
	life.setup(world, population, economy, player)
	add_child(life)

	var signs := Signs.new()
	signs.name = "Signs"
	signs.world = world
	signs.player = player
	add_child(signs)

	var creator := CreatorUi.new()
	creator.name = "CreatorUi"
	creator.hud = hud
	creator.life = life
	add_child(creator)

	var player_ui := PlayerUi.new()
	player_ui.name = "PlayerUi"
	player_ui.hud = hud
	player_ui.life = life
	player_ui.transport = transport
	player_ui.world_ui = world_ui
	player_ui.signs = signs
	player_ui.creator = creator
	add_child(player_ui)

	var weather := Weather.new()
	weather.name = "Weather"
	weather.world = world
	weather.player = player
	add_child(weather)

	var government := Government.new()
	government.name = "Government"
	government.economy = economy
	add_child(government)

	var society := Society.new()
	society.name = "Society"
	society.world = world
	society.economy = economy
	society.population = population
	society.weather = weather
	society.government = government
	society.public_services = public_services
	add_child(society)
	world_ui.society = society
	player_ui.society = society

	# Added last: it restores the automatic save once everything exists.
	var resume := Resume.new()
	resume.name = "Resume"
	resume.population = population
	resume.life = life
	resume.society = society
	resume.hud = hud
	add_child(resume)
