extends Node3D
## Draws what the transport and service data say is there: the player's vehicle,
## parked household vehicles, scheduled buses, responders and bus stops.

const Transport := preload("res://src/transport/transport.gd")
const PublicServices := preload("res://src/services/public_services.gd")
const Travel := preload("res://src/population/travel.gd")
const Lanes := preload("res://src/transport/lanes.gd")
const SIGHT := 220.0
const COLORS := {"crime": Color(0.1, 0.2, 0.8), "parking": Color(0.1, 0.2, 0.8), "fire": Color(0.9, 0.1, 0.05), "medical": Color(1.0, 1.0, 1.0)}

var transport: Transport
var public_services: PublicServices
var _own: MeshInstance3D
var _buses: Array[MeshInstance3D] = []
var _parked: Array[MeshInstance3D] = []
var _units: Array[MeshInstance3D] = []
var _timer := 0.0


func _ready() -> void:
	_own = _box(Vector3(1.8, 1.0, 3.6), Color(0.9, 0.75, 0.1))
	for i in 6:
		_buses.append(_box(Vector3(2.4, 2.6, 7.5), Color(0.15, 0.6, 0.35)))
	for i in 12:
		_parked.append(_box(Vector3(1.6, 1.0, 3.2), Color(0.45, 0.47, 0.55)))
	for i in 4:
		_units.append(_box(Vector3(2.0, 1.8, 4.2), Color.WHITE))
	for s in transport.world.data.settlements:
		var post := _box(Vector3(0.3, 3.0, 0.3), Color(0.95, 0.85, 0.1))
		post.position = transport.stop_position(s["id"]) + Vector3(5.5, 1.5, 5.5)
		post.visible = true
		var sign_label := Label3D.new()
		sign_label.text = "BUS STOP\nFuel and garage"
		sign_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		sign_label.position.y = 2.2
		sign_label.pixel_size = 0.008
		sign_label.visibility_range_end = 60.0
		post.add_child(sign_label)


func _box(size: Vector3, color: Color) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	mesh.material = material
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	instance.visible = false
	add_child(instance)
	return instance


func _process(delta: float) -> void:
	var player: Vector3 = transport.player.position
	var now := GameClock.now_precise()
	var v = transport.vehicle_of("player")
	_own.visible = v != null
	if v != null:
		_own.scale = Vector3.ONE * (0.55 if v.type == "scooter" else 1.0)
		_own.position = v.position() + Vector3(0.0, 0.5, 0.0)
		_own.rotation.y = v.yaw
	_draw_buses(player, now)
	_draw_units(player, now)
	_timer -= delta
	if _timer <= 0.0:
		_timer = 1.0
		_draw_parked(player)


func _draw_buses(player: Vector3, now: float) -> void:
	var used := 0
	for line in transport.config["lines"].size():
		for dir in [1, -1]:
			var span := transport.offset(line, dir, transport.stops_of(line, dir).size() - 1)
			var departure := floori(now / transport.HEADWAY) * transport.HEADWAY
			while departure >= now - span and departure >= 0 and used < _buses.size():
				var minute := departure % 1440
				if minute >= transport.FIRST_BUS and minute <= transport.LAST_BUS:
					var at := transport.bus_position(line, dir, departure, now)
					if at.distance_to(player) < SIGHT:
						var bus := _buses[used]
						var heading := transport.bus_heading(line, dir, departure, now)
						bus.rotation.y = atan2(-heading.x, -heading.z)
						var spot := Lanes.place(at, heading, 7.5)
						# The player's own bus is drawn where the player sits.
						if transport.player.riding and int(transport.ticket.get("dep", -1)) == departure and int(transport.ticket.get("line", -1)) == line and int(transport.ticket.get("dir", 0)) == dir:
							spot = at + Lanes.side(heading)
						bus.position = spot + Vector3(0.0, 1.4, 0.0)
						bus.visible = true
						used += 1
				departure -= transport.HEADWAY
	for i in range(used, _buses.size()):
		_buses[i].visible = false


func _draw_units(player: Vector3, now: float) -> void:
	var used := 0
	for incident in public_services.active():
		if used >= _units.size() or incident["station"] == "":
			continue
		var at := public_services.unit_position(incident, now)
		if at.distance_to(player) < SIGHT:
			var unit := _units[used]
			var move := public_services.unit_position(incident, now + 0.2) - at
			move.y = 0.0
			var heading := move.normalized() if move.length() > 0.05 else Vector3.FORWARD
			unit.rotation.y = atan2(-heading.x, -heading.z)
			unit.position = Lanes.place(at, heading, 4.2) + Vector3(0.0, 1.0, 0.0)
			var shape: BoxMesh = unit.mesh
			var material: StandardMaterial3D = shape.material
			material.albedo_color = COLORS[incident["kind"]]
			unit.visible = true
			used += 1
	for i in range(used, _units.size()):
		_units[i].visible = false


## Household vehicles standing outside nearby homes and workplaces.
func _draw_parked(player: Vector3) -> void:
	var used := 0
	for v in transport.vehicles.values():
		if used >= _parked.size():
			break
		# A vehicle still on the road is drawn with its driver, not parked.
		if v.owner == "player" or v.busy_until > GameClock.total_minutes or v.position().distance_to(player) > 80.0:
			continue
		var car := _parked[used]
		car.scale = Vector3.ONE * (0.55 if v.type == "scooter" else 1.0)
		car.position = v.position() + Vector3(2.2, 0.5, 0.0)
		car.visible = true
		used += 1
	for i in range(used, _parked.size()):
		_parked[i].visible = false
