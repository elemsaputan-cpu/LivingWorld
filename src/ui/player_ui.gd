extends Node
## Need bars, context actions, the Find and Life panels, camera switch and menu.

const Hud := preload("res://src/ui/hud.gd")
const Life := preload("res://src/life/life.gd")
const Transport := preload("res://src/transport/transport.gd")
const WorldUi := preload("res://src/ui/world_ui.gd")
const Signs := preload("res://src/ui/signs.gd")
const CreatorUi := preload("res://src/ui/creator_ui.gd")
const LABELS := {"hunger": "Food", "thirst": "Water", "energy": "Energy", "hygiene": "Clean", "fun": "Fun", "health": "Health"}
const PLACES := [["Town hall", "town_hall"], ["School", "school"], ["Shop", "shop"], ["Hospital", "hospital"],
	["Police", "police"], ["Home to rent", "rent"], ["My home", "home"], ["My job", "job"],
	["My vehicle", "vehicle"], ["Bus stop", "stop"]]

var hud: Hud
var life: Life
var transport: Transport
var world_ui: WorldUi
var signs: Signs
var creator: CreatorUi
var society: Node
var find_panel := PanelContainer.new()
var life_panel := PanelContainer.new()
var _life_text := Label.new()
var _bars := {}
var _box := VBoxContainer.new()
var _timer := 0.0


func _ready() -> void:
	hud.add_button("Find", func() -> void: hud.toggle_panel(find_panel))
	hud.add_button("View", _switch_view)
	hud.add_button("Life", func() -> void: hud.toggle_panel(life_panel))
	hud.add_menu_item("Character", creator.open)
	_build_bars()
	var places := _panel(find_panel)
	for entry in PLACES:
		_button(places, entry[0], find.bind(entry[0], entry[1]))
	_button(places, "Close", func() -> void: hud.toggle_panel(find_panel))
	var actions := _panel(life_panel)
	_button(actions, "Eat a meal", func() -> void: hud.notify(life.eat()))
	_button(actions, "Drink", func() -> void: hud.notify(life.drink()))
	_button(actions, "Move out", func() -> void: hud.notify(life.leave_home()))
	_button(actions, "Close", func() -> void: hud.toggle_panel(life_panel))
	_life_text.add_theme_font_size_override("font_size", 24)
	_life_text.custom_minimum_size = Vector2(900, 0)
	_life_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	life_panel.get_child(0).add_child(scroll)
	scroll.add_child(_life_text)


func _panel(panel: PanelContainer) -> HFlowContainer:
	panel.visible = false
	panel.add_to_group("hud_panels")
	hud.add_child(panel)
	panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	panel.offset_top = Hud.TOP_BAR_HEIGHT
	var column := VBoxContainer.new()
	panel.add_child(column)
	var flow := HFlowContainer.new()
	column.add_child(flow)
	return flow


func _button(parent: Control, text: String, action: Callable) -> void:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size = Vector2(230, 80)
	button.pressed.connect(action)
	parent.add_child(button)


func _build_bars() -> void:
	_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud.add_child(_box)
	for need in LABELS:
		var row := HBoxContainer.new()
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var label := Label.new()
		label.text = LABELS[need]
		label.custom_minimum_size = Vector2(80, 0)
		label.add_theme_constant_override("outline_size", 6)
		label.add_theme_color_override("font_outline_color", Color.BLACK)
		row.add_child(label)
		var bar := ProgressBar.new()
		bar.custom_minimum_size = Vector2(130, 20)
		bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		bar.show_percentage = false
		bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(bar)
		_box.add_child(row)
		_bars[need] = bar


func _process(delta: float) -> void:
	_timer -= delta
	if _timer > 0.0:
		return
	_timer = 0.3
	var margins := hud.safe_margins()
	var width := get_viewport().get_visible_rect().size.x
	_box.position = Vector2(width - 250.0 - margins.z, Hud.TOP_BAR_HEIGHT + 8.0)
	_box.visible = life.created and not hud.panel_open
	for need in _bars:
		var bar: ProgressBar = _bars[need]
		bar.value = life.needs[need]
		bar.modulate = Color(1.0, 0.35, 0.3) if life.needs[need] < 20.0 else Color.WHITE
	if life.notice != "":
		hud.notify(life.notice)
		life.notice = ""
	hud.set_actions([] if hud.panel_open else actions())
	if life_panel.visible:
		_life_text.text = describe()


## What can be done right here, most important first.
func actions() -> Array:
	var list: Array = []
	if transport.driving != "":
		list.append(["PARK", _do.bind(transport.park)])
	elif not transport.ticket.is_empty():
		list.append(["GET OFF" if transport.ticket["riding"] else "STOP WAITING", _do.bind(transport.get_off)])
	elif transport.near_own_vehicle():
		list.append(["DRIVE", _do.bind(transport.drive)])
	if transport.driving != "" or not transport.ticket.is_empty() or not life.created:
		return list
	var here := life.inside()
	if life.at_home():
		list.append(["Sleep", _do.bind(life.sleep)])
		list.append(["Wash", _do.bind(life.shower)])
		list.append(["Drink", _do.bind(life.drink)])
		list.append(["Eat", _do.bind(life.eat)])
	elif not here.is_empty():
		var kind: String = here["kind"]
		if life.home == "" and life.rent_of(here) > 0 and life.world.services.vacancies(here["id"]) > 0:
			list.append(["Rent (%d a day)" % life.rent_of(here), _do.bind(life.rent.bind(here["id"]))])
		if kind in ["shop", "market"]:
			list.append(["Buy meal", _do.bind(life.buy_meal)])
			list.append(["Drink", _do.bind(life.drink)])
		if kind in ["hospital", "clinic"]:
			list.append(["Treatment", _do.bind(life.treat)])
	elif life.in_park():
		list.append(["Relax", _do.bind(life.relax)])
		list.append(["Sleep rough", _do.bind(life.sleep)])
		list.append(["Drink", _do.bind(life.drink)])
	if life.neighbour() != null:
		list.append(["Chat", _do.bind(life.chat)])
	return list.slice(0, 4)


func _do(action: Callable) -> void:
	hud.notify(str(action.call()))
	_timer = 0.0


## Guides the player to the nearest place of a kind.
func find(title: String, kind: String) -> bool:
	var at := Vector3.ZERO
	var found := false
	if kind == "stop":
		var best := INF
		for s in life.world.data.settlements:
			var stop: Vector3 = transport.stop_position(s["id"])
			if stop.distance_to(life.player.position) < best:
				best = stop.distance_to(life.player.position)
				at = stop
				found = true
	elif kind == "vehicle":
		var v = transport.vehicle_of("player")
		if v != null:
			at = v.position()
			found = true
	else:
		var record := {}
		if kind == "home" or kind == "job":
			record = life.world.services.record(life.home if kind == "home" else life.economy.player_job)
		elif kind == "rent":
			for type in ["house", "apartment", "farmhouse"]:
				var candidate := life.nearest_building(type, true)
				if not candidate.is_empty() and (record.is_empty() or life.player.position.distance_to(candidate["position"]) < life.player.position.distance_to(record["position"])):
					record = candidate
		else:
			record = life.nearest_building(kind)
		if not record.is_empty():
			at = record["position"]
			found = true
	if find_panel.visible:
		hud.toggle_panel(find_panel)
	if not found:
		hud.notify("You do not have one yet")
		return false
	world_ui.guide_to(at, title, 8.0)
	signs.point_to(at)
	hud.notify("%s marked with a yellow beam, %d m away" % [title, int(life.player.position.distance_to(at))])
	return true


func _switch_view() -> void:
	life.first_person = not life.first_person
	life.player.set_first_person(life.first_person)


func describe() -> String:
	var lines := PackedStringArray()
	lines.append(life.full_name)
	var home: Dictionary = life.world.services.record(life.home)
	lines.append("Home: %s" % ("%s, rent %d a day" % [home["kind"], life.rent_of(home)] if not home.is_empty() else "none (Find > Home to rent)"))
	var job: Dictionary = life.world.services.record(life.economy.player_job)
	lines.append("Job: %s" % (str(job["kind"]).replace("_", " ") if not job.is_empty() else "none"))
	lines.append("Meals %d, goods %d, education level %d" % [life.economy.player_food, life.economy.player_goods, life.economy.player_education])
	var people: Array = []
	for id in life.friends:
		if life.population.people.has(id):
			people.append("%s %d" % [life.population.people[id].full_name(), int(life.friends[id])])
	lines.append("People you know: %s" % (", ".join(PackedStringArray(people)) if not people.is_empty() else "nobody yet"))
	if society != null:
		lines.append(society.report())
	return "\n".join(lines)
