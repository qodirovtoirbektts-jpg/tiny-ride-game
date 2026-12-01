extends Node2D

## Procedural 2D rotating tire and rim renderer.

var radius: float = 22.0
var rim_color: Color = Color("#FFD54F")
var tire_color: Color = Color("#21262B")


func configure(p_radius: float, p_rim_color: Color) -> void:
	radius = p_radius
	rim_color = p_rim_color
	queue_redraw()


func _draw() -> void:
	# Outer tire
	draw_circle(Vector2.ZERO, radius, tire_color)
	draw_arc(Vector2.ZERO, radius - 1.5, 0.0, TAU, 28, Color("#0E1114"), 3.0)

	# Tread notches around perimeter so spin is clearly readable
	var tread_count: int = 8
	for i: int in range(tread_count):
		var a: float = (TAU / float(tread_count)) * float(i)
		var p0: Vector2 = Vector2.from_angle(a) * (radius - 4.0)
		var p1: Vector2 = Vector2.from_angle(a) * (radius + 0.5)
		draw_line(p0, p1, Color("#37474F"), 3.0)

	# Inner alloy rim
	var rim_r: float = radius * 0.56
	draw_circle(Vector2.ZERO, rim_r, Color("#455A64"))
	draw_arc(Vector2.ZERO, rim_r, 0.0, TAU, 20, rim_color, 2.5)

	# 5 Spokes
	for i: int in range(5):
		var a: float = (TAU / 5.0) * float(i)
		draw_line(Vector2.ZERO, Vector2.from_angle(a) * (rim_r - 1.5), rim_color, 2.8)

	# Center hub cap
	draw_circle(Vector2.ZERO, radius * 0.18, Color("#ECEFF1"))
	draw_circle(Vector2.ZERO, radius * 0.08, Color("#263238"))
