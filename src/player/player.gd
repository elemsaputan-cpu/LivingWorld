extends CharacterBody3D
## Third-person character. Touch input comes from the HUD; arrow keys work on desktop.

const SPEED := 4.5
const GRAVITY := 9.8
const LOOK_SENSITIVITY := 0.005
const FALL_LIMIT := -10.0

var hud: CanvasLayer
var _pivot: Node3D
var _spawn_position := Vector3.ZERO


func _ready() -> void:
	add_to_group("persist")
	_spawn_position = position

	var shape := CapsuleShape3D.new()
	shape.radius = 0.35
	shape.height = 1.8
	var collider := CollisionShape3D.new()
	collider.shape = shape
	add_child(collider)

	var mesh := CapsuleMesh.new()
	mesh.radius = 0.35
	mesh.height = 1.8
	var visual := MeshInstance3D.new()
	visual.mesh = mesh
	add_child(visual)

	_pivot = Node3D.new()
	_pivot.position.y = 0.8
	_pivot.rotation.x = -0.3
	add_child(_pivot)
	var arm := SpringArm3D.new()
	arm.spring_length = 5.0
	arm.add_excluded_object(get_rid())
	_pivot.add_child(arm)
	var camera := Camera3D.new()
	camera.current = true
	arm.add_child(camera)

	if hud != null:
		hud.look_dragged.connect(_on_look_dragged)


func _physics_process(delta: float) -> void:
	var input := Input.get_vector("ui_left", "ui_right", "ui_up", "ui_down")
	if hud != null and hud.move_vector != Vector2.ZERO:
		input = hud.move_vector
	var direction := Vector3(input.x, 0.0, input.y).rotated(Vector3.UP, _pivot.rotation.y)
	velocity.x = direction.x * SPEED
	velocity.z = direction.z * SPEED
	velocity.y = 0.0 if is_on_floor() else velocity.y - GRAVITY * delta
	move_and_slide()
	# The test ground has no walls, so recover anyone who walks off it.
	if position.y < FALL_LIMIT:
		position = _spawn_position
		velocity = Vector3.ZERO


func _on_look_dragged(relative: Vector2) -> void:
	_pivot.rotation.y -= relative.x * LOOK_SENSITIVITY
	_pivot.rotation.x = clampf(_pivot.rotation.x - relative.y * LOOK_SENSITIVITY, -1.1, 0.3)


func save_id() -> String:
	return "player"


func get_save_data() -> Dictionary:
	return {"position": [position.x, position.y, position.z], "yaw": _pivot.rotation.y}


func apply_save_data(data: Dictionary) -> void:
	var p: Variant = data.get("position")
	if p is Array and p.size() == 3 and p.all(_is_number):
		position = Vector3(float(p[0]), float(p[1]), float(p[2]))
		velocity = Vector3.ZERO
	var yaw: Variant = data.get("yaw")
	if _is_number(yaw):
		_pivot.rotation.y = float(yaw)


func _is_number(value: Variant) -> bool:
	return value is float or value is int
