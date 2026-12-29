extends CanvasLayer
## Mobile HUD: drag the left half to walk, the right half to look around.

signal look_dragged(relative: Vector2)

const STICK_RADIUS := 100.0
const TOP_BAR_HEIGHT := 110.0
## Space between screen edges and panel text. Raise these if a phone cuts text off.
const PANEL_MARGIN_SIDE := 56.0
const PANEL_MARGIN_END := 20.0
## Left inset of the top bar and status text.
const EDGE := 40.0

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
var menu_panel := PanelContainer.new()
var _menu := HFlowContainer.new()
var _actions := VBoxContainer.new()
var _action_labels := PackedStringArray()
var _toast := Label.new()
var _toast_time := 0.0
var _margins := Vector4.ZERO
var _margin_age := 0.0
var _stick := Control.new()


func _ready() -> void:
	var bar := _bar
	bar.position = Vector2(32, 24)
	bar.add_theme_constant_override("separation", 8)
	add_child(bar)
	_clock_label = Label.new()
	_clock_label.add_theme_font_size_override("font_size", 28)
	bar.add_child(_clock_label)
	_add_button(bar, "Menu", func() -> void: toggle_panel(menu_panel))
	_status_label = Label.new()
	_status_label.add_theme_font_size_override("font_size", 24)
	bar.add_child(_status_label)
	_stick.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_stick.draw.connect(_draw_stick)
	add_child(_stick)
	_actions.alignment = BoxContainer.ALIGNMENT_END
	_actions.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_actions.add_theme_constant_override("separation", 14)
	add_child(_actions)
	_toast.add_theme_font_size_override("font_size", 28)
	_toast.add_theme_color_override("font_outline_color", Color.BLACK)
	_toast.add_theme_constant_override("outline_size", 8)
	_toast.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_toast.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_toast.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_toast)
	menu_panel.visible = false
	menu_panel.add_to_group("hud_panels")
	add_child(menu_panel)
	menu_panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	menu_panel.offset_top = TOP_BAR_HEIGHT
	menu_panel.add_child(_menu)
	add_menu_item("Save", _on_save)
	add_menu_item("Load", _on_load)
	add_menu_item("Licences", _toggle_licences)
	add_menu_item("Close", func() -> void: toggle_panel(menu_panel))


func add_menu_item(text: String, action: Callable) -> void:
	var button := _add_button(_menu, text, action)
	button.custom_minimum_size = Vector2(260, 88)


## A short message in the middle of the screen.
func notify(text: String) -> void:
	# Keep messages above any open panel.
	move_child(_toast, -1)
	_toast.text = text
	_toast_time = 5.0


## Space lost to notches and rounded corners: left, top, right, bottom.
func safe_margins() -> Vector4:
	return _margins


## Solid background with padding, so panel text never touches a screen edge.
func pad_panel(panel: Control) -> void:
	if not panel is PanelContainer:
		return
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.07, 0.08, 0.11, 0.97)
	style.content_margin_left = PANEL_MARGIN_SIDE + _margins.x
	style.content_margin_right = PANEL_MARGIN_SIDE + _margins.z
	style.content_margin_top = PANEL_MARGIN_END + _margins.y
	style.content_margin_bottom = PANEL_MARGIN_END + _margins.w
	panel.add_theme_stylebox_override("panel", style)


func _measure_margins() -> Vector4:
	var window := Vector2(DisplayServer.window_get_size())
	var safe := DisplayServer.get_display_safe_area()
	if window.x <= 0.0 or window.y <= 0.0 or safe.size.x <= 0:
		return Vector4.ZERO
	var ratio := get_viewport().get_visible_rect().size / window
	return Vector4(
		clampf(safe.position.x * ratio.x, 0.0, 90.0), clampf(safe.position.y * ratio.y, 0.0, 60.0),
		clampf((window.x - safe.end.x) * ratio.x, 0.0, 90.0), clampf((window.y - safe.end.y) * ratio.y, 0.0, 60.0))


## The large context buttons at the bottom right. Rebuilt only when they change.
func set_actions(list: Array) -> void:
	var labels := PackedStringArray()
	for entry in list:
		labels.append(entry[0])
	if labels == _action_labels:
		return
	_action_labels = labels
	for child in _actions.get_children():
		_actions.remove_child(child)
		child.queue_free()
	for entry in list:
		var button := _add_button(_actions, entry[0], entry[1])
		button.custom_minimum_size = Vector2(250, 92)
		button.add_theme_font_size_override("font_size", 28)


func action_labels() -> PackedStringArray:
	return _action_labels


func _draw_stick() -> void:
	if panel_open:
		return
	var margins := safe_margins()
	var base := _origin
	if _move_finger == -1:
		base = Vector2(180.0 + margins.x, _stick.get_viewport_rect().size.y - 170.0 - margins.w)
	_stick.draw_circle(base, STICK_RADIUS, Color(1, 1, 1, 0.14))
	_stick.draw_arc(base, STICK_RADIUS, 0.0, TAU, 48, Color(1, 1, 1, 0.5), 3.0)
	_stick.draw_circle(base + move_vector * STICK_RADIUS, 44.0, Color(1, 1, 1, 0.55))


func _process(delta: float) -> void:
	_clock_label.text = GameClock.formatted()
	_margin_age -= delta
	if _margin_age <= 0.0:
		_margin_age = 1.0
		_margins = _measure_margins()
	var margins := safe_margins()
	var view := get_viewport().get_visible_rect().size
	_bar.position = Vector2(EDGE + margins.x, 20.0 + margins.y)
	_actions.position = Vector2(view.x - 274.0 - margins.z, view.y - 440.0 - margins.w)
	_actions.size = Vector2(250.0, 416.0)
	_toast.position = Vector2(view.x * 0.22, view.y - 190.0 - margins.w)
	_toast.size = Vector2(view.x * 0.5, 80.0)
	_toast_time -= delta
	_toast.visible = _toast_time > 0.0
	_stick.queue_redraw()


func _input(event: InputEvent) -> void:
	if panel_open or (_licence_panel != null and _licence_panel.visible):
		return
	if event is InputEventScreenTouch:
		if event.pressed:
			if event.position.y < TOP_BAR_HEIGHT:
				return
			# Touching a context button must not also turn the camera.
			for button in _actions.get_children():
				if button.get_global_rect().has_point(event.position):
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
	if opening:
		pad_panel(panel)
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
	button.custom_minimum_size = Vector2(100, 64)
	button.pressed.connect(action)
	parent.add_child(button)
	return button


func _on_save() -> void:
	notify("Saved" if SaveManager.save_game() else "Save failed")


func _on_load() -> void:
	notify("Loaded" if SaveManager.load_game() else "No valid save")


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
	pad_panel(_licence_panel)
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
