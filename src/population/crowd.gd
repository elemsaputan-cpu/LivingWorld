extends Node3D
## Pooled on-screen figures for the nearest residents. Longer trips are shown as a vehicle.

const Person := preload("res://src/population/person.gd")
const Population := preload("res://src/population/population.gd")
const Travel := preload("res://src/population/travel.gd")
const Avatar := preload("res://src/player/avatar.gd")
const Lanes := preload("res://src/transport/lanes.gd")
const POOL_SIZE := 18
const SHOW_RADIUS := 110.0

var population: Population
var shown: Array = []
var _avatars: Array[Node3D] = []
var _paths := {}
var _timer := 0.0


func _ready() -> void:
	var van := BoxMesh.new()
	van.size = Vector3(1.8, 1.6, 3.6)
	for i in POOL_SIZE:
		var avatar := Node3D.new()
		var figure := Avatar.new()
		for part in figure.find_children("*", "MeshInstance3D", true, false):
			part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		avatar.add_child(figure)
		var material := StandardMaterial3D.new()
		material.albedo_color = Color.from_hsv(fmod(i * 0.137, 1.0), 0.55, 0.85)
		var vehicle := MeshInstance3D.new()
		vehicle.mesh = van
		vehicle.position.y = 0.9
		vehicle.material_override = material
		vehicle.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		avatar.add_child(vehicle)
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
		var built := Travel.build(population.world, from, to)
		_paths[p.id] = [key, built, Travel.distances(built)]
	return _paths[p.id][1]


func position_of(p: Person) -> Vector3:
	if p.activity == "travel":
		var path := path_for(p)
		if not path.is_empty():
			return Travel.point_at(path, _paths[p.id][2], _fraction(p))
	var at := population.position_of(p)
	# Spread people out inside a building so they do not stand in one spot.
	var spread := absi(hash(p.id))
	return at + Vector3((spread % 7 - 3) * 0.55, 0, ((spread >> 4) % 5 - 2) * 0.55)


func _fraction(p: Person) -> float:
	return (GameClock.now_precise() - p.depart) / maxf(p.arrive - p.depart, 1.0)


## Direction of travel taken from the route itself, a little way ahead.
func _heading(p: Person) -> Vector3:
	var path := path_for(p)
	if path.is_empty():
		return Vector3.ZERO
	var total: PackedFloat32Array = _paths[p.id][2]
	var now := _fraction(p)
	var step := 1.0 / maxf(total[total.size() - 1], 1.0)
	var heading := Travel.point_at(path, total, now + step) - Travel.point_at(path, total, now - step)
	heading.y = 0.0
	return heading.normalized()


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
		var figure: Avatar = _avatars[i].get_child(0)
		if figure.animation != null:
			figure.animation.active = i < shown.size()


func _place(avatar: Node3D, p: Person) -> void:
	var at := position_of(p)
	var driving: bool = p.activity == "travel" and p.mode != "walk"
	var heading := _heading(p) if p.activity == "travel" else Vector3.ZERO
	if driving and heading != Vector3.ZERO:
		# Right-hand lane, held back behind any vehicle ahead.
		at = Lanes.place(at, heading, 3.6 if p.mode != "scooter" else 1.8)
		var gap := population.player.position - at
		# Traffic stops rather than drive through the player. A figure just taken
		# from the pool is placed first, so it never freezes where another stood.
		if avatar.get_meta("who", "") == p.id and Vector2(gap.x, gap.z).length() < 4.0 and gap.dot(heading) > 0.0:
			return
	avatar.set_meta("who", p.id)
	if heading != Vector3.ZERO:
		avatar.rotation.y = atan2(-heading.x, -heading.z)
	avatar.position = at
	var figure: Avatar = avatar.get_child(0)
	var vehicle: Node3D = avatar.get_child(1)
	if avatar.get_meta("dressed", "") != p.id:
		avatar.set_meta("dressed", p.id)
		figure.apply(Avatar.look_for(hash(p.id)))
		figure.scale = Vector3.ONE * (0.6 if p.age < 12.0 else (0.85 if p.age < 17.0 else 1.0))
	figure.visible = not driving
	var distance := at.distance_to(population.player.position)
	figure.set_detail(distance < 14.0)
	if figure.animation != null:
		figure.animation.active = distance < 45.0
	figure.play("walk" if p.activity == "travel" else "idle")
	vehicle.visible = driving
	vehicle.scale = Vector3.ONE * (0.45 if p.mode == "scooter" else (1.25 if p.mode == "bus" else 1.0))
	var tag: Label3D = avatar.get_child(2)
	var text := "%s\n%s" % [p.first_name, p.activity]
	if tag.text != text:
		tag.text = text
