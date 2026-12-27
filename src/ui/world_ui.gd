extends Node
## Location readout, map, travel speed and road directions.

const World := preload("res://src/world/world.gd")
const WorldMap := preload("res://src/ui/world_map.gd")
const Hud := preload("res://src/ui/hud.gd")
const Player := preload("res://src/player/player.gd")

var world: World
var hud: Hud
var player: Player
var destination := ""
var map := WorldMap.new()
var _info := Label.new()
var _speed_button: Button
var _timer := 0.0


func _ready() -> void:
	hud.add_button("Map", _toggle_map)
	_speed_button = hud.add_button("Walk", _cycle_speed)
	map.world = world
	map.player = player
	map.visible = false
	hud.add_child(map)
	map.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	map.offset_top = Hud.TOP_BAR_HEIGHT
	map.destination_chosen.connect(set_destination)
	_info.add_theme_font_size_override("font_size", 24)
	_info.add_theme_color_override("font_outline_color", Color.BLACK)
	_info.add_theme_constant_override("outline_size", 6)
	hud.add_child(_info)
	_info.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT, Control.PRESET_MODE_MINSIZE, 24)
	_info.grow_vertical = Control.GROW_DIRECTION_BEGIN


func _process(delta: float) -> void:
	_timer -= delta
	if _timer > 0.0:
		return
	_timer = 0.25
	_speed_button.text = player.mode_name()
	_info.text = describe(player.position)


func set_destination(id: String) -> void:
	destination = id
	map.route = _route_to(id)
	map.visible = false
	hud.panel_open = false
	_timer = 0.0


func describe(at: Vector3) -> String:
	var lines := PackedStringArray()
	var here := world.data.settlement_at(Vector2(at.x, at.z), 40.0)
	if here.is_empty():
		lines.append("Open country")
	else:
		var total: Dictionary = world.layout.totals[here["id"]]
		lines.append("%s (%s): %d homes, %d jobs" % [here["name"], here["type"], total["households"], total["jobs"]])
	var building := world.building_at(at)
	if not building.is_empty():
		var id: String = building["id"]
		var detail := ""
		if building["households"] > 0:
			detail = "%d of %d homes vacant" % [world.services.vacancies(id), building["households"]]
		else:
			detail = "%d of %d jobs open, %s, stock %d" % [world.services.open_jobs(id), building["jobs"], building["product"], world.services.stock(id)]
		lines.append("At %s: %s" % [str(building["kind"]).replace("_", " "), detail])
	if destination != "":
		lines.append(_directions(at))
	lines.append("FPS %d, slowest area build %d ms" % [Engine.get_frames_per_second(), world.worst_build_ms])
	return "\n".join(lines)


func _route_to(id: String) -> PackedVector3Array:
	var center: Vector2 = world.data.settlement(id)["center"]
	return world.roads.route(player.position, Vector3(center.x, float(world.data.settlement(id)["elevation"]), center.y))


func _directions(at: Vector3) -> String:
	var s := world.data.settlement(destination)
	var center: Vector2 = s["center"]
	if Vector2(at.x, at.z).distance_to(center) < 40.0:
		return "Arrived at %s" % s["name"]
	var route := map.route
	var nearest := 0
	for i in route.size():
		if at.distance_squared_to(route[i]) < at.distance_squared_to(route[nearest]):
			nearest = i
	if route.is_empty() or at.distance_to(route[nearest]) > 60.0:
		map.route = _route_to(destination)
		route = map.route
		nearest = 0
	if route.is_empty():
		return "No route to %s" % s["name"]
	var left := 0.0
	for i in range(nearest, route.size() - 1):
		left += route[i].distance_to(route[i + 1])
	var target := route[mini(nearest + 3, route.size() - 1)] - at
	var angle := wrapf(atan2(target.x, -target.z) + player.camera_yaw(), -PI, PI)
	var turn := "straight ahead"
	if absf(angle) > 2.4:
		turn = "behind you"
	elif absf(angle) > 0.4:
		turn = "to your right" if angle > 0.0 else "to your left"
	return "%s: %.1f km by road, %s" % [s["name"], left / 1000.0, turn]


func _toggle_map() -> void:
	map.visible = not map.visible
	hud.close_licences()
	hud.panel_open = map.visible


func _cycle_speed() -> void:
	player.cycle_mode()
	_speed_button.text = player.mode_name()
