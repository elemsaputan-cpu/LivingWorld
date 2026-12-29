extends Node
## Character creation with a live 3D preview.

const Hud := preload("res://src/ui/hud.gd")
const Life := preload("res://src/life/life.gd")
const Avatar := preload("res://src/player/avatar.gd")
const LABELS := {"skin": "Skin", "hair": "Hair style", "hair_color": "Hair colour", "shirt": "Shirt", "pants": "Trousers", "shoes": "Shoes"}

var hud: Hud
var life: Life
var panel := PanelContainer.new()
var preview: Avatar
var _name := LineEdit.new()
var _look := {}


func _ready() -> void:
	panel.visible = false
	panel.add_to_group("hud_panels")
	hud.add_child(panel)
	panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 32)
	panel.add_child(row)
	var holder := SubViewportContainer.new()
	holder.custom_minimum_size = Vector2(420, 620)
	row.add_child(holder)
	var view := SubViewport.new()
	view.size = Vector2i(420, 620)
	view.own_world_3d = true
	holder.add_child(view)
	preview = Avatar.new()
	view.add_child(preview)
	var camera := Camera3D.new()
	camera.position = Vector3(0.0, 1.0, -3.1)
	camera.rotation.y = PI
	camera.fov = 40.0
	view.add_child(camera)
	var light := DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-35.0, 155.0, 0.0)
	view.add_child(light)
	var fill := DirectionalLight3D.new()
	fill.rotation_degrees = Vector3(-10.0, -140.0, 0.0)
	fill.light_energy = 0.5
	view.add_child(fill)
	var column := VBoxContainer.new()
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	column.add_theme_constant_override("separation", 10)
	row.add_child(column)
	var title := Label.new()
	title.text = "Create your character"
	title.add_theme_font_size_override("font_size", 34)
	column.add_child(title)
	_name.placeholder_text = "Your name"
	_name.max_length = 32
	_name.custom_minimum_size = Vector2(420, 64)
	column.add_child(_name)
	var grid := GridContainer.new()
	grid.columns = 2
	column.add_child(grid)
	for key in LABELS:
		var button := Button.new()
		button.text = "%s  >" % LABELS[key]
		button.custom_minimum_size = Vector2(260, 76)
		button.pressed.connect(_cycle.bind(key))
		grid.add_child(button)
	var done := Button.new()
	done.text = "Start life"
	done.custom_minimum_size = Vector2(420, 88)
	done.pressed.connect(confirm)
	column.add_child(done)
	var load_button := Button.new()
	load_button.text = "Load saved game"
	load_button.custom_minimum_size = Vector2(420, 72)
	load_button.pressed.connect(_load)
	column.add_child(load_button)
	if not life.created:
		_open_if_new.call_deferred()


## A resumed save may have supplied the character in the meantime.
func _open_if_new() -> void:
	if not life.created:
		open()


func open() -> void:
	_look = life.look.duplicate()
	_name.text = life.full_name if life.created else ""
	preview.apply(_look)
	if not panel.visible:
		hud.toggle_panel(panel)


func _process(delta: float) -> void:
	if panel.visible:
		preview.rotation.y += delta * 0.6


func _cycle(key: String) -> void:
	_look[key] = (int(_look.get(key, 0)) + 1) % Avatar.choices(key)
	preview.apply(_look)


func _load() -> void:
	if not SaveManager.load_game():
		hud.notify("No valid save")
		return
	# A save from before characters existed still needs one to be made.
	if life.created:
		if panel.visible:
			hud.toggle_panel(panel)
	else:
		hud.notify("Game loaded. Now create your character")


func confirm() -> void:
	life.create(_name.text, _look)
	if panel.visible:
		hud.toggle_panel(panel)
