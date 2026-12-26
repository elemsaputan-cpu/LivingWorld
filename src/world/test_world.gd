extends Node3D
## Placeholder village block used to prove rendering, collision and movement.


func _ready() -> void:
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50.0, 35.0, 0.0)
	sun.shadow_enabled = true
	add_child(sun)

	var sky := Sky.new()
	sky.sky_material = ProceduralSkyMaterial.new()
	var environment := Environment.new()
	environment.background_mode = Environment.BG_SKY
	environment.sky = sky
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	var world_environment := WorldEnvironment.new()
	world_environment.environment = environment
	add_child(world_environment)

	_add_block(Vector3(80, 1, 80), Vector3(0, -0.5, 0), Color(0.29, 0.45, 0.24))
	_add_block(Vector3(6, 0.05, 80), Vector3(0, 0.02, 0), Color(0.2, 0.2, 0.22))
	for i in 4:
		var z := -24.0 + i * 14.0
		_add_block(Vector3(6, 4, 6), Vector3(-9, 2, z), Color(0.75, 0.6, 0.45))
		_add_block(Vector3(6, 3, 8), Vector3(10, 1.5, z), Color(0.55, 0.65, 0.75))


func _add_block(size: Vector3, at: Vector3, color: Color) -> void:
	var body := StaticBody3D.new()
	body.position = at
	var mesh := BoxMesh.new()
	mesh.size = size
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	mesh.material = material
	var visual := MeshInstance3D.new()
	visual.mesh = mesh
	body.add_child(visual)
	var shape := BoxShape3D.new()
	shape.size = size
	var collider := CollisionShape3D.new()
	collider.shape = shape
	body.add_child(collider)
	add_child(body)
