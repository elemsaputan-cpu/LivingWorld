extends Control
## Overview map. Tapping a settlement chooses it as the travel destination.

signal destination_chosen(id: String)

const World := preload("res://src/world/world.gd")

var world: World
var player: Node3D
var route := PackedVector3Array()


func _process(_delta: float) -> void:
	if visible:
		queue_redraw()


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.08, 0.1, 0.12, 0.95))
	var side := minf(size.x, size.y)
	var area := Rect2((size - Vector2(side, side)) * 0.5, Vector2(side, side))
	draw_rect(area, Color(0.25, 0.4, 0.22))
	draw_rect(Rect2(area.position, Vector2(_to_map(Vector2(-3350, 0)).x - area.position.x, side)), Color(0.1, 0.35, 0.5))
	var river := PackedVector2Array()
	for p in world.data.river:
		river.append(_to_map(p))
	draw_polyline(river, Color(0.2, 0.55, 0.8), 6.0)
	for seg in world.data.segments:
		if seg["kind"] != "street":
			var a: Vector3 = seg["a"]
			var b: Vector3 = seg["b"]
			draw_line(_to_map(Vector2(a.x, a.z)), _to_map(Vector2(b.x, b.z)), Color(0.85, 0.85, 0.8), 3.0 if seg["kind"] == "highway" else 1.5)
	for i in route.size() - 1:
		draw_line(_to_map(Vector2(route[i].x, route[i].z)), _to_map(Vector2(route[i + 1].x, route[i + 1].z)), Color(1.0, 0.8, 0.1), 5.0)
	var font := ThemeDB.fallback_font
	for s in world.data.settlements:
		var at := _to_map(s["center"])
		draw_circle(at, maxf(7.0, float(s["radius"]) / 8192.0 * side), Color(0.95, 0.6, 0.3))
		draw_string(font, at + Vector2(10, -8), s["name"], HORIZONTAL_ALIGNMENT_LEFT, -1, 20)
	draw_circle(_to_map(Vector2(player.position.x, player.position.z)), 8.0, Color.RED)


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed:
		for s in world.data.settlements:
			if _to_map(s["center"]).distance_to(event.position) < 40.0:
				destination_chosen.emit(s["id"])
				return


func _to_map(p: Vector2) -> Vector2:
	var side := minf(size.x, size.y)
	return (size - Vector2(side, side)) * 0.5 + (p / 8192.0 + Vector2(0.5, 0.5)) * side
