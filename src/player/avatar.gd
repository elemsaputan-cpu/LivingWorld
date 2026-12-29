extends Node3D
## The skinned character model with its appearance options and animations.

const PATH := "res://assets/characters/person.glb"
const HAIR := ["short", "long", "bun", "curly", "none"]
const PALETTE := {
	"skin": [Color(0.95, 0.80, 0.68), Color(0.85, 0.66, 0.50), Color(0.72, 0.50, 0.36), Color(0.54, 0.36, 0.24), Color(0.35, 0.22, 0.15)],
	"hair_color": [Color(0.07, 0.04, 0.03), Color(0.25, 0.13, 0.06), Color(0.55, 0.30, 0.10), Color(0.80, 0.65, 0.35), Color(0.55, 0.55, 0.57)],
	"shirt": [Color(0.20, 0.38, 0.62), Color(0.70, 0.16, 0.16), Color(0.18, 0.48, 0.28), Color(0.90, 0.88, 0.82), Color(0.85, 0.65, 0.12), Color(0.35, 0.22, 0.50)],
	"pants": [Color(0.16, 0.18, 0.24), Color(0.22, 0.30, 0.45), Color(0.45, 0.38, 0.26), Color(0.08, 0.08, 0.08), Color(0.35, 0.36, 0.34)],
	"shoes": [Color(0.08, 0.06, 0.05), Color(0.35, 0.20, 0.10), Color(0.85, 0.85, 0.85), Color(0.55, 0.10, 0.10)],
}
const DEFAULT := {"skin": 2, "hair": 0, "hair_color": 0, "shirt": 0, "pants": 0, "shoes": 0}

## Shared between every figure, so a crowd needs only a handful of materials.
static var _materials := {}

var look := {}
var model: Node3D
var animation: AnimationPlayer
var _meshes := {}
var _head_visible := true
var _playing := ""


func _init() -> void:
	var scene: PackedScene = load(PATH)
	model = scene.instantiate()
	add_child(model)
	for node in model.find_children("*", "MeshInstance3D", true, false):
		_meshes[str(node.name)] = node
	var players := model.find_children("*", "AnimationPlayer", true, false)
	if not players.is_empty():
		animation = players[0]
		for clip in animation.get_animation_list():
			animation.get_animation(clip).loop_mode = Animation.LOOP_LINEAR
	apply(DEFAULT)
	play("idle")


static func choices(key: String) -> int:
	return HAIR.size() if key == "hair" else PALETTE[key].size()


## A stable appearance for a resident.
static func look_for(number: int) -> Dictionary:
	var result := {}
	var rest := absi(number)
	for key in DEFAULT:
		result[key] = rest % choices(key)
		rest = rest / 7 + 13
	return result


func apply(values: Dictionary) -> void:
	look = {}
	for key in DEFAULT:
		look[key] = clampi(int(values.get(key, DEFAULT[key])), 0, choices(key) - 1)
	for key in ["skin", "shirt", "pants", "shoes"]:
		_tint(key, PALETTE[key][look[key]])
	_tint("head", PALETTE["skin"][look["skin"]])
	_tint("eyes", Color(0.03, 0.02, 0.02))
	_tint("lips", Color(0.45, 0.20, 0.18))
	_tint("hair_base", PALETTE["hair_color"][look["hair_color"]])
	for style in 4:
		_tint("hair_" + HAIR[style], PALETTE["hair_color"][look["hair_color"]])
	_show_head()


## Hair and face are hidden when the camera sits inside the head.
func set_head_visible(shown: bool) -> void:
	_head_visible = shown
	_show_head()


func play(clip: String) -> void:
	if clip != _playing and animation != null and animation.has_animation(clip):
		animation.play(clip, 0.2)
		_playing = clip


func mesh(name_of_part: String) -> MeshInstance3D:
	return _meshes.get(name_of_part)


## Small features are not worth drawing on distant figures.
func set_detail(near: bool) -> void:
	for part in ["eyes", "lips", "hair_base"]:
		var node := mesh(part)
		if node != null:
			node.visible = near and _head_visible


func _show_head() -> void:
	for style in 4:
		var hair := mesh("hair_" + HAIR[style])
		if hair != null:
			hair.visible = _head_visible and look["hair"] == style
	for part in ["head", "eyes", "lips", "hair_base"]:
		var node := mesh(part)
		if node != null:
			node.visible = _head_visible


func _tint(part: String, color: Color) -> void:
	var node := mesh(part)
	if node == null:
		return
	var key := color.to_html()
	if not _materials.has(key):
		var material := StandardMaterial3D.new()
		material.albedo_color = color
		material.roughness = 0.85
		material.cull_mode = BaseMaterial3D.CULL_DISABLED if part.begins_with("hair") else BaseMaterial3D.CULL_BACK
		_materials[key] = material
	node.material_override = _materials[key]
