extends CanvasLayer
## Mobile HUD: drag the left half to walk, the right half to look around.

signal look_dragged(relative: Vector2)

const STICK_RADIUS := 100.0
const TOP_BAR_HEIGHT := 110.0

var move_vector := Vector2.ZERO
var _move_finger := -1
var _look_finger := -1
var _origin := Vector2.ZERO
var _clock_label: Label
var _status_label: Label
var _licence_panel: PanelContainer
var _bar := HBoxContainer.new()
## True while a full-screen panel is open, so touches do not walk or look.
var panel_open := false


func _ready() -> void:
	var bar := _bar
	bar.position = Vector2(32, 24)
	bar.add_theme_constant_override("separation", 12)
	add_child(bar)
	_clock_label = Label.new()
	_clock_label.add_theme_font_size_override("font_size", 28)
	bar.add_child(_clock_label)
	_add_button(bar, "Save", _on_save)
	_add_button(bar, "Load", _on_load)
	_add_button(bar, "Licences", _toggle_licences)
	_status_label = Label.new()
	_status_label.add_theme_font_size_override("font_size", 24)
	bar.add_child(_status_label)


func _process(_delta: float) -> void:
	_clock_label.text = GameClock.formatted()


func _input(event: InputEvent) -> void:
	if panel_open or (_licence_panel != null and _licence_panel.visible):
		return
	if event is InputEventScreenTouch:
		if event.pressed:
			if event.position.y < TOP_BAR_HEIGHT:
				return
			var left: bool = event.position.x < get_viewport().get_visible_rect().size.x * 0.5
			if left and _move_finger == -1:
				_move_finger = event.index
				_origin = event.position
			elif not left and _look_finger == -1:
				_look_finger = event.index
		elif event.index == _move_finger:
			_move_finger = -1
			move_vector = Vector2.ZERO
		elif event.index == _look_finger:
			_look_finger = -1
	elif event is InputEventScreenDrag:
		if event.index == _move_finger:
			move_vector = ((event.position - _origin) / STICK_RADIUS).limit_length(1.0)
		elif event.index == _look_finger:
			look_dragged.emit(event.relative)


func _notification(what: int) -> void:
	# A release can be lost when the app is backgrounded.
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		_move_finger = -1
		_look_finger = -1
		move_vector = Vector2.ZERO


## Adds a top bar button before the status text.
func add_button(text: String, action: Callable) -> Button:
	var button := _add_button(_bar, text, action)
	_bar.move_child(_status_label, -1)
	return button


## Shows one full-screen panel at a time, or closes it if already open.
func toggle_panel(panel: Control) -> void:
	var opening := not panel.visible
	close_licences()
	for other in get_tree().get_nodes_in_group("hud_panels"):
		other.visible = false
	panel.visible = opening
	panel_open = opening
	_move_finger = -1
	_look_finger = -1
	move_vector = Vector2.ZERO


func close_licences() -> void:
	if _licence_panel != null:
		_licence_panel.visible = false


func _add_button(parent: Control, text: String, action: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size = Vector2(108, 64)
	button.pressed.connect(action)
	parent.add_child(button)
	return button


func _on_save() -> void:
	_status_label.text = "Saved" if SaveManager.save_game() else "Save failed"


func _on_load() -> void:
	_status_label.text = "Loaded" if SaveManager.load_game() else "No valid save"


func _toggle_licences() -> void:
	_move_finger = -1
	_look_finger = -1
	move_vector = Vector2.ZERO
	if _licence_panel != null:
		_licence_panel.visible = not _licence_panel.visible
		return
	_licence_panel = PanelContainer.new()
	add_child(_licence_panel)
	_licence_panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_licence_panel.offset_top = TOP_BAR_HEIGHT
	var scroll := ScrollContainer.new()
	_licence_panel.add_child(scroll)
	var label := Label.new()
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.text = _licence_text()
	scroll.add_child(label)


func _licence_text() -> String:
	var parts := PackedStringArray(["Made with Godot Engine.", Engine.get_license_text()])
	for component in Engine.get_copyright_info():
		parts.append(str(component["name"]))
		for part in component["parts"]:
			parts.append("%s\n%s" % ["\n".join(part["copyright"]), part["license"]])
	var licences := Engine.get_license_info()
	for key in licences:
		parts.append("%s\n%s" % [key, licences[key]])
	return "\n\n".join(parts)
