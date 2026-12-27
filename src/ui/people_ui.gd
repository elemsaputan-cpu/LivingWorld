extends Node
## Resident profiles and a time skip for watching routines.

const Hud := preload("res://src/ui/hud.gd")
const Person := preload("res://src/population/person.gd")
const Population := preload("res://src/population/population.gd")

var hud: Hud
var population: Population
var panel := PanelContainer.new()
var _text := Label.new()
var _index := 0
var _timer := 0.0
var _selected := ""


func _ready() -> void:
	hud.add_button("People", _toggle)
	panel.visible = false
	panel.add_to_group("hud_panels")
	hud.add_child(panel)
	panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	panel.offset_top = Hud.TOP_BAR_HEIGHT
	var column := VBoxContainer.new()
	panel.add_child(column)
	var buttons := HBoxContainer.new()
	column.add_child(buttons)
	for entry in [["Next person", _next], ["Skip 1 hour", _skip], ["Close", _toggle]]:
		var button := Button.new()
		button.text = entry[0]
		button.custom_minimum_size = Vector2(220, 72)
		button.pressed.connect(entry[1])
		buttons.add_child(button)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(scroll)
	_text.add_theme_font_size_override("font_size", 22)
	_text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	scroll.add_child(_text)


func _process(delta: float) -> void:
	_timer -= delta
	if panel.visible and _timer <= 0.0:
		_timer = 0.5
		_text.text = describe()


## The residents closest to the player, nearest first.
func _nearby() -> Array:
	var focus := population.player.position
	var list: Array = population.people.values()
	var distances := {}
	for p in list:
		distances[p.id] = population.position_of(p).distance_to(focus)
	list.sort_custom(func(a: Person, b: Person) -> bool: return distances[a.id] < distances[b.id])
	return list.slice(0, 20)


func describe() -> String:
	if not population.people.has(_selected):
		var near := _nearby()
		if near.is_empty():
			return "No residents"
		_selected = near[0].id
	var p: Person = population.people[_selected]
	var h = population.households[p.household]
	var home := population.record(h.home)
	var lines := PackedStringArray()
	lines.append("%s, %d (%s, %s)" % [p.full_name(), int(p.age), p.stage(), ", ".join(p.tags)])
	lines.append("Now: %s%s" % [p.activity, " to " + p.next_activity if p.activity == "travel" else ""])
	lines.append("Home: %s in %s, household of %d" % [home.get("kind", "?"), h.settlement.capitalize(), h.members.size()])
	var work: String = population.record(p.job).get("kind", "")
	lines.append("Job: %s, %d per hour, level %d, earned %d" % [work.replace("_", " "), p.wage, p.job_level, int(p.earned)] if work != "" else "Job: none")
	lines.append("Household money %d, meals stored %d, tidiness %d" % [int(h.money), int(h.pantry), int(h.cleanliness)])
	lines.append("Food %d  Water %d  Rest %d  Hygiene %d  Fun %d  Health %d" % [int(p.hunger), int(p.thirst), int(p.energy), int(p.hygiene), int(p.fun), int(p.health)])
	lines.append("Sociability %d  Diligence %d  Thrift %d  Education %d" % [int(p.traits["sociability"] * 100), int(p.traits["diligence"] * 100), int(p.traits["thrift"] * 100), p.education])
	var skills := PackedStringArray()
	for skill in p.skills:
		skills.append("%s %.1f" % [skill, p.skills[skill]])
	lines.append("Skills: %s" % (", ".join(skills) if not skills.is_empty() else "none yet"))
	var family := PackedStringArray()
	for member in h.members:
		if member != p.id:
			var relation := "partner" if member == p.spouse else ("child" if member in p.children else ("parent" if member in p.parents else "family"))
			family.append("%s (%s)" % [population.people[member].first_name, relation])
	lines.append("Household: %s" % ", ".join(family))
	var friends := PackedStringArray()
	for other in p.friends:
		if population.people.has(other):
			friends.append("%s %d" % [population.people[other].full_name(), int(p.friends[other])])
	lines.append("Acquaintances: %s" % ", ".join(friends))
	lines.append("History:\n" + "\n".join(p.history))
	lines.append("Residents: %d full, %d simplified, %d statistical" % [population.tier_count(0), population.tier_count(1), population.tier_count(2)])
	lines.append("Slowest population minute: %.1f ms" % (population.worst_minute_usec / 1000.0))
	return "\n".join(lines)


func _next() -> void:
	var near := _nearby()
	if near.is_empty():
		return
	_index = (_index + 1) % near.size()
	_selected = near[_index].id
	_timer = 0.0


func _skip() -> void:
	GameClock.advance(60)
	_timer = 0.0


func _toggle() -> void:
	hud.toggle_panel(panel)
	_index = 0
	_selected = ""
	_timer = 0.0
