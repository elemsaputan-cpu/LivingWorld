extends Node3D
## Name boards over nearby public buildings and shops, and a destination beacon.

const NAMES := {"town_hall": "TOWN HALL", "school": "SCHOOL", "police": "POLICE", "fire": "FIRE STATION",
	"hospital": "HOSPITAL", "clinic": "CLINIC", "market": "MARKET", "shop": "SHOP"}
const COUNT := 16

var world: Node3D
var player: Node3D
var labels: Array[Label3D] = []
var beacon := MeshInstance3D.new()
var _timer := 0.0


func _ready() -> void:
	for i in COUNT:
		var label := Label3D.new()
		label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		label.font_size = 64
		label.pixel_size = 0.012
		label.outline_size = 16
		label.visible = false
		add_child(label)
		labels.append(label)
	var mesh := BoxMesh.new()
	mesh.size = Vector3(0.6, 60.0, 0.6)
	var material := StandardMaterial3D.new()
	material.albedo_color = Color(1.0, 0.85, 0.1, 0.6)
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mesh.material = material
	beacon.mesh = mesh
	beacon.visible = false
	add_child(beacon)


func point_to(at: Vector3) -> void:
	beacon.position = at + Vector3(0.0, 30.0, 0.0)
	beacon.visible = true


func _process(delta: float) -> void:
	if beacon.visible and Vector2(player.position.x - beacon.position.x, player.position.z - beacon.position.z).length() < 8.0:
		beacon.visible = false
	_timer -= delta
	if _timer <= 0.0:
		_timer = 1.0
		refresh()


func refresh() -> void:
	var at := player.position
	var found: Array = []
	var center: Vector2i = world.data.chunk_key(Vector2(at.x, at.z))
	for x in [-1, 0, 1]:
		for z in [-1, 0, 1]:
			for record in world.layout.buildings_in_chunk(center + Vector2i(x, z)):
				if not NAMES.has(record["kind"]) and not record.get("site", false):
					continue
				var distance: float = at.distance_to(record["position"])
				# Public buildings are announced from farther away than shops.
				var shop: bool = record["kind"] == "shop"
				if distance < (45.0 if shop else 180.0):
					found.append([distance + (1000.0 if shop else 0.0), record])
	found.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	for i in COUNT:
		labels[i].visible = i < found.size()
		if i < found.size():
			var record: Dictionary = found[i][1]
			labels[i].text = "UNDER CONSTRUCTION" if record.get("site", false) else NAMES[record["kind"]]
			labels[i].position = record["position"] + Vector3(0.0, record["size"].y + 1.6, 0.0)
