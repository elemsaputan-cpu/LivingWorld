extends RefCounted
## Collects vertex-coloured triangles into one mesh plus optional collision faces.

var vertices := PackedVector3Array()
var normals := PackedVector3Array()
var colors := PackedColorArray()
var faces := PackedVector3Array()


## Corners are clockwise as seen from the visible side (Godot's front face).
func quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, normal: Vector3, color: Color, collide: bool = false) -> void:
	for v in [a, b, c, a, c, d]:
		vertices.append(v)
		normals.append(normal)
		colors.append(color)
		if collide:
			faces.append(v)


func box(center: Vector3, size: Vector3, color: Color, collide: bool = false) -> void:
	var h := size * 0.5
	_face(center, Vector3(0, 0, h.z), Vector3(h.x, 0, 0), Vector3(0, h.y, 0), color, collide)
	_face(center, Vector3(0, 0, -h.z), Vector3(-h.x, 0, 0), Vector3(0, h.y, 0), color, collide)
	_face(center, Vector3(h.x, 0, 0), Vector3(0, 0, -h.z), Vector3(0, h.y, 0), color, collide)
	_face(center, Vector3(-h.x, 0, 0), Vector3(0, 0, h.z), Vector3(0, h.y, 0), color, collide)
	_face(center, Vector3(0, h.y, 0), Vector3(h.x, 0, 0), Vector3(0, 0, -h.z), color, collide)
	_face(center, Vector3(0, -h.y, 0), Vector3(h.x, 0, 0), Vector3(0, 0, h.z), color, collide)


func _face(center: Vector3, out: Vector3, right: Vector3, up: Vector3, color: Color, collide: bool) -> void:
	var c := center + out
	quad(c - right + up, c + right + up, c + right - up, c - right - up, out.normalized(), color, collide)


func is_empty() -> bool:
	return vertices.is_empty()


func build(material: Material) -> ArrayMesh:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colors
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh.surface_set_material(0, material)
	return mesh
