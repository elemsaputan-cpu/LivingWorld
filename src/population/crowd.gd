extends Node3D
## Pooled on-screen figures for the nearest residents. Longer trips are shown as a vehicle.

const Person := preload("res://src/population/person.gd")
const Population := preload("res://src/population/population.gd")
const Travel := preload("res://src/population/travel.gd")
const POOL_SIZE := 30
const SHOW_RADIUS := 110.0

var population: Population
var shown: Array = []
var _avatars: Array[Node3D] = []
var _paths := {}
var _timer := 0.0


func _ready() -> void:
	var body := CapsuleMesh.new()
	body.radius = 0.28
	body.height = 1.4
	var head := SphereMesh.new()
	head.radius = 0.19
	head.height = 0.38
	var van := BoxMesh.new()
	van.size = Vector3(1.8, 1.6, 3.6)
	for i in POOL_SIZE:
		var avatar := Node3D.new()
		var material := StandardMaterial3D.new()
		material.albedo_color = Color.from_hsv(fmod(i * 0.137, 1.0), 0.55, 0.85)
		for part in [[body, 0.7], [head, 1.55], [van, 0.9]]:
			var instance := MeshInstance3D.new()
			instance.mesh = part[0]
			instance.position.y = part[1]
			instance.material_override = material
			instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			avatar.add_child(instance)
		var tag := Label3D.new()
		tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		tag.position.y = 2.1
		tag.pixel_size = 0.006
		tag.visibility_range_end = 16.0
		avatar.add_child(tag)
		avatar.visible = false
		add_child(avatar)
		_avatars.append(avatar)


func _process(delta: float) -> void:
	_timer -= delta
	if _timer <= 0.0:
		_timer = 0.5
		_choose()
	for i in shown.size():
		_place(_avatars[i], shown[i])


## The person's route is built once per trip and dropped afterwards.
func path_for(p: Person) -> PackedVector3Array:
	var key := "%s|%s|%d" % [p.from_location, p.location, p.depart]
	if not _paths.has(p.id) or _paths[p.id][0] != key:
		var from := population.record(p.from_location)
		var to := population.record(p.location)
		if from.is_empty() or to.is_empty():
			return PackedVector3Array()
		_paths[p.id] = [key, Travel.build(population.world, from, to)]
	return _paths[p.id][1]


func position_of(p: Person) -> Vector3:
	if p.activity == "travel":
		var path := path_for(p)
		if not path.is_empty():
			return Travel.point_along(path, (GameClock.now_precise() - p.depart) / maxf(p.arrive - p.depart, 1.0))
	var at := population.position_of(p)
	# Spread people out inside a building so they do not stand in one spot.
	var spread := absi(hash(p.id))
	return at + Vector3((spread % 7 - 3) * 0.55, 0, ((spread >> 4) % 5 - 2) * 0.55)


func _choose() -> void:
	var focus := population.player.position
	var near: Array = []
	for id in population.people:
		if population.tiers.get(id, Population.Tier.STATISTICAL) != Population.Tier.FULL:
			_paths.erase(id)
			continue
		var p: Person = population.people[id]
		var distance := population.position_of(p).distance_to(focus)
		if distance < SHOW_RADIUS:
			near.append([distance, p])
	near.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	shown = []
	for i in mini(near.size(), POOL_SIZE):
		shown.append(near[i][1])
	for i in POOL_SIZE:
		_avatars[i].visible = i < shown.size()


func _place(avatar: Node3D, p: Person) -> void:
	var at := position_of(p)
	var driving := false
	if p.activity == "travel":
		driving = Travel.ride(Travel.estimate(population.record(p.from_location), population.record(p.location)))
	var move := at - avatar.position
	move.y = 0.0
	if move.length_squared() > 0.0001 and move.length_squared() < 100.0:
		avatar.rotation.y = atan2(-move.x, -move.z)
	avatar.position = at
	avatar.get_child(0).visible = not driving
	avatar.get_child(1).visible = not driving
	avatar.get_child(2).visible = driving
	var tag: Label3D = avatar.get_child(3)
	var text := "%s\n%s" % [p.first_name, p.activity]
	if tag.text != text:
		tag.text = text
