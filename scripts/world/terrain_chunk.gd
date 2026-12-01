extends StaticBody2D

## Single 2400px terrain chunk with collision polygon, biome friction, visual strata, props, and pickups.

@onready var collision_poly: CollisionPolygon2D = $CollisionPolygon2D

var chunk_index: int = 0
var start_x: float = 0.0
var biome_data: Dictionary = {}
var surface_points: PackedVector2Array = PackedVector2Array()
var bridge_spans: Array[Dictionary] = []
var props: Array[Dictionary] = []
var distance_signs: Array[Dictionary] = []


func build_chunk(
	p_index: int,
	p_start_x: float,
	p_points: PackedVector2Array,
	p_biome: Dictionary,
	p_bridges: Array[Dictionary],
	p_props: Array[Dictionary],
	p_signs: Array[Dictionary]
) -> void:
	chunk_index = p_index
	start_x = p_start_x
	position = Vector2(p_start_x, 0.0)
	surface_points = p_points
	biome_data = p_biome
	bridge_spans = p_bridges
	props = p_props
	distance_signs = p_signs

	var mat: PhysicsMaterial = PhysicsMaterial.new()
	mat.friction = float(biome_data.get("friction", 1.4))
	mat.rough = true
	mat.bounce = 0.02
	physics_material_override = mat

	var bottom_y: float = _get_max_y() + 1200.0
	var poly: PackedVector2Array = PackedVector2Array()
	for pt: Vector2 in surface_points:
		poly.append(pt)
	poly.append(Vector2(surface_points[surface_points.size() - 1].x, bottom_y))
	poly.append(Vector2(surface_points[0].x, bottom_y))
	collision_poly.polygon = poly

	# Build optional narrow wooden bridge colliders above canyon gaps (1500m+)
	for b: Dictionary in bridge_spans:
		var bx0: float = float(b["x0"])
		var by0: float = float(b["y0"])
		var bx1: float = float(b["x1"])
		var by1: float = float(b["y1"])
		var seg_body: StaticBody2D = StaticBody2D.new()
		seg_body.collision_layer = 1
		seg_body.collision_mask = 0
		seg_body.physics_material_override = mat
		var seg_col: CollisionShape2D = CollisionShape2D.new()
		var seg_shape: SegmentShape2D = SegmentShape2D.new()
		seg_shape.a = Vector2(bx0, by0)
		seg_shape.b = Vector2(bx1, by1)
		seg_col.shape = seg_shape
		seg_body.add_child(seg_col)
		add_child(seg_body)

	# Backstop wall on chunk -1 so vehicle cannot reverse off the start edge
	if chunk_index < 0:
		var wall_col: CollisionShape2D = CollisionShape2D.new()
		var wall_rect: RectangleShape2D = RectangleShape2D.new()
		wall_rect.size = Vector2(80.0, 1400.0)
		wall_col.shape = wall_rect
		wall_col.position = Vector2(1800.0, -300.0)
		add_child(wall_col)

	queue_redraw()


func _get_max_y() -> float:
	var max_v: float = 0.0
	for pt: Vector2 in surface_points:
		max_v = maxf(max_v, pt.y)
	return max_v


func _draw() -> void:
	if surface_points.size() < 2:
		return

	var bottom_y: float = _get_max_y() + 1200.0
	var deep_color: Color = biome_data.get("ground_deep_color", Color("#3E2723")) as Color
	var top_color: Color = biome_data.get("ground_top_color", Color("#6D4C41")) as Color
	var surface_color: Color = biome_data.get("surface_color", Color("#43A047")) as Color
	var trim_color: Color = biome_data.get("trim_color", Color("#7CB342")) as Color

	# Deep earth polygon
	var deep_poly: PackedVector2Array = surface_points.duplicate()
	deep_poly.append(Vector2(surface_points[surface_points.size() - 1].x, bottom_y))
	deep_poly.append(Vector2(surface_points[0].x, bottom_y))
	draw_colored_polygon(deep_poly, deep_color)

	# Upper soil strata band (110 px thick)
	var upper_poly: PackedVector2Array = surface_points.duplicate()
	for i: int in range(surface_points.size() - 1, -1, -1):
		var p: Vector2 = surface_points[i]
		upper_poly.append(Vector2(p.x, p.y + 115.0))
	draw_colored_polygon(upper_poly, top_color)

	# Decorative biome props behind surface line
	var biome_id: String = str(biome_data.get("id", "valley"))
	for pr: Dictionary in props:
		var px: float = float(pr["x"])
		var py: float = float(pr["y"])
		var scale_v: float = float(pr["scale"])
		_draw_prop(biome_id, Vector2(px, py), scale_v)

	# Distance milestone signs
	var font: Font = ThemeDB.fallback_font
	for sign_info: Dictionary in distance_signs:
		var sx: float = float(sign_info["x"])
		var sy: float = float(sign_info["y"])
		var label_txt: String = str(sign_info["label"])
		draw_line(Vector2(sx, sy), Vector2(sx, sy - 64.0), Color("#5D4037"), 6.0)
		draw_rect(Rect2(sx - 34.0, sy - 92.0, 68.0, 30.0), Color("#FFF8E1"))
		draw_rect(Rect2(sx - 34.0, sy - 92.0, 68.0, 30.0), Color("#4E342E"), false, 2.5)
		if font != null:
			draw_string(font, Vector2(sx - 26.0, sy - 71.0), label_txt, HORIZONTAL_ALIGNMENT_CENTER, 52.0, 16, Color("#212121"))

	# Top surface cap + highlight rim
	draw_polyline(surface_points, surface_color, 18.0, true)
	draw_polyline(surface_points, trim_color, 6.0, true)

	# Narrow wooden bridges
	for b: Dictionary in bridge_spans:
		var p0: Vector2 = Vector2(float(b["x0"]), float(b["y0"]))
		var p1: Vector2 = Vector2(float(b["x1"]), float(b["y1"]))
		draw_line(p0, p1, Color("#8D6E63"), 12.0)
		draw_line(p0, p1, Color("#D7CCC8"), 3.0)
		for t_idx: int in range(1, 5):
			var bp: Vector2 = p0.lerp(p1, float(t_idx) / 5.0)
			draw_line(bp, Vector2(bp.x, bp.y + 90.0), Color("#5D4037"), 5.0)


func _draw_prop(biome_id: String, pos: Vector2, s: float) -> void:
	if biome_id == "desert":
		# Saguaro cactus
		draw_line(pos, pos + Vector2(0.0, -48.0 * s), Color("#2E7D32"), 9.0 * s)
		draw_line(pos + Vector2(0.0, -24.0 * s), pos + Vector2(-14.0 * s, -24.0 * s), Color("#2E7D32"), 6.0 * s)
		draw_line(pos + Vector2(-14.0 * s, -24.0 * s), pos + Vector2(-14.0 * s, -38.0 * s), Color("#2E7D32"), 6.0 * s)
		draw_line(pos + Vector2(0.0, -30.0 * s), pos + Vector2(14.0 * s, -30.0 * s), Color("#2E7D32"), 6.0 * s)
		draw_line(pos + Vector2(14.0 * s, -30.0 * s), pos + Vector2(14.0 * s, -42.0 * s), Color("#2E7D32"), 6.0 * s)
	elif biome_id == "arctic":
		# Pine / icy spire
		var tree_pts: PackedVector2Array = PackedVector2Array([
			pos + Vector2(0.0, -58.0 * s),
			pos + Vector2(18.0 * s, -8.0 * s),
			pos + Vector2(-18.0 * s, -8.0 * s),
		])
		draw_colored_polygon(tree_pts, Color("#B3E5FC"))
		draw_line(pos, pos + Vector2(0.0, -10.0 * s), Color("#455A64"), 5.0 * s)
	else:
		# Valley rounded tree
		draw_line(pos, pos + Vector2(0.0, -28.0 * s), Color("#5D4037"), 7.0 * s)
		draw_circle(pos + Vector2(0.0, -42.0 * s), 20.0 * s, Color("#2E7D32"))
		draw_circle(pos + Vector2(-8.0 * s, -36.0 * s), 13.0 * s, Color("#388E3C"))
		draw_circle(pos + Vector2(9.0 * s, -38.0 * s), 14.0 * s, Color("#43A047"))
