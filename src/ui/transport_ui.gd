extends Node
## Vehicles, buses and public services for the player.

const Hud := preload("res://src/ui/hud.gd")
const Transport := preload("res://src/transport/transport.gd")
const PublicServices := preload("res://src/services/public_services.gd")

var hud: Hud
var transport: Transport
var public_services: PublicServices
var panel := PanelContainer.new()
var _text := Label.new()
var _action := Button.new()
var _message := ""
var _destination := 0
var _timer := 0.0


func _ready() -> void:
	hud.add_button("Travel", _toggle)
	panel.visible = false
	panel.add_to_group("hud_panels")
	hud.add_child(panel)
	panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	panel.offset_top = Hud.TOP_BAR_HEIGHT
	var column := VBoxContainer.new()
	panel.add_child(column)
	var buttons := HFlowContainer.new()
	column.add_child(buttons)
	for entry in [
		["Buy scooter", _scooter], ["Buy car", _car], ["Refuel", _refuel], ["Repair", _repair],
		["Tow to me", _tow], ["Sell vehicle", _sell], ["Next stop", _next], ["Take bus", _board], ["Register", _register],
		["Claim benefit", _claim], ["Enroll", _enroll], ["Close", _toggle]]:
		var button := Button.new()
		button.text = entry[0]
		button.custom_minimum_size = Vector2(190, 60)
		button.pressed.connect(entry[1])
		buttons.add_child(button)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(scroll)
	_text.add_theme_font_size_override("font_size", 22)
	_text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	scroll.add_child(_text)
	# One button for whatever can be done right here.
	_action.custom_minimum_size = Vector2(200, 90)
	_action.visible = false
	_action.pressed.connect(_act)
	hud.add_child(_action)
	_action.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT, Control.PRESET_MODE_MINSIZE, 32)


func _process(delta: float) -> void:
	_timer -= delta
	if _timer > 0.0:
		return
	_timer = 0.3
	var label := _action_label()
	_action.visible = label != "" and not hud.panel_open
	_action.text = label
	if panel.visible:
		_text.text = describe()


func _action_label() -> String:
	if transport.driving != "":
		return "Park"
	if not transport.ticket.is_empty():
		return "Get off" if transport.ticket["riding"] else "Stop waiting"
	return "Drive" if transport.near_own_vehicle() else ""


func _act() -> void:
	if transport.driving != "":
		_message = transport.park()
	elif not transport.ticket.is_empty():
		_message = transport.get_off()
	else:
		_message = transport.drive()
	_timer = 0.0


func _chosen() -> String:
	var list := transport.destinations(transport.stop_here())
	return "" if list.is_empty() else str(list[_destination % list.size()])


func _name_of(id: String) -> String:
	return transport.world.data.settlement(id).get("name", "?")


func describe() -> String:
	var lines := PackedStringArray()
	if _message != "":
		lines.append("> " + _message)
	lines.append("Money: wallet %d, bank %d" % [transport.economy.ledger.balance("player:wallet"), transport.economy.ledger.balance("player:bank")])
	var v = transport.vehicle_of("player")
	if v == null:
		lines.append("No vehicle. Scooter %d, car %d, plus %d%% tax" % [transport.spec("scooter")["price"], transport.spec("car")["price"], transport.config["tax_percent"]])
	else:
		var away: float = v.position().distance_to(transport.player.position)
		lines.append("Your %s: fuel %.1f L, condition %d%%, registered to day %d, %d m away, repair %d" % [v.type, v.fuel, int(v.condition), v.registered_until + 1, int(away), transport.repair_cost(v)])
	var stop := transport.stop_here()
	if stop == "":
		lines.append("Buses, fuel and repairs are at settlement centres (yellow post).")
	elif _chosen() != "":
		lines.append("Bus stop %s. Destination: %s (Next stop to change)" % [_name_of(stop), _name_of(_chosen())])
	lines.append("Education level %d%s" % [transport.economy.player_education, ", enrolled: %d of %d minutes" % [public_services.study, public_services.STUDY_MINUTES] if public_services.enrolled != "" else ""])
	lines.append("Town halls register vehicles and pay benefits. Schools enrol you.")
	lines.append("Emergencies: %d reported, %d resolved, %d missed" % [public_services.counts["reported"], public_services.counts["resolved"], public_services.counts["expired"]])
	for incident in public_services.active():
		var place: Dictionary = transport.world.data.settlement_at(Vector2(incident["at"][0], incident["at"][2]))
		lines.append("  %s in %s: %s" % [incident["kind"], place.get("name", "countryside"), incident["state"]])
	lines.append("Resident trips: %s" % str(transport.trips))
	return "\n".join(lines)


func _say(message: String) -> void:
	_message = message
	_timer = 0.0


func _scooter() -> void:
	_say(transport.buy("scooter"))


func _car() -> void:
	_say(transport.buy("car"))


func _refuel() -> void:
	_say(transport.refuel())


func _repair() -> void:
	_say(transport.repair())


func _tow() -> void:
	_say(transport.tow())


func _sell() -> void:
	_say(transport.sell())


func _next() -> void:
	_destination += 1
	_timer = 0.0


func _board() -> void:
	_say(transport.board(_chosen()))


func _register() -> void:
	_say(public_services.register_vehicle())


func _claim() -> void:
	_say(public_services.claim_benefit())


func _enroll() -> void:
	_say(public_services.enroll())


func _toggle() -> void:
	hud.toggle_panel(panel)
	_message = ""
	_timer = 0.0
