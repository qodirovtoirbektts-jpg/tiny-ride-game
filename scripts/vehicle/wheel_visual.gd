extends Node2D

## Realistic 2D rotating tire with sidewall depth, alloy dish rim, brake disc, and red caliper.

var radius: float = 22.0
var rim_color: Color = Color("#FFD54F")
var tire_color: Color = Color("#1B1F23")


func configure(p_radius: float, p_rim_color: Color) -> void:
	radius = p_radius
	rim_color = p_rim_color
	queue_redraw()


func _draw() -> void:
	# Outer rubber tire + sidewall highlight ring
	draw_circle(Vector2.ZERO, radius, tire_color)
	draw_arc(Vector2.ZERO, radius - 1.5, 0.0, TAU, 32, Color("#0A0D10"), 3.2)
	draw_arc(Vector2.ZERO, radius * 0.78, 0.0, TAU, 24, Color("#2E353D"), 2.0)

	# Deep off-road tread lugs around perimeter
	var tread_count: int = 10
	for i: int in range(tread_count):
		var a: float = (TAU / float(tread_count)) * float(i)
		var p0: Vector2 = Vector2.from_angle(a) * (radius - 4.5)
		var p1: Vector2 = Vector2.from_angle(a) * (radius + 0.8)
		draw_line(p0, p1, Color("#37474F"), 3.6)

	# Ventilated brake rotor & red caliper behind spokes
	var rim_r: float = radius * 0.57
	draw_circle(Vector2.ZERO, rim_r * 0.82, Color("#78909C"))
	draw_arc(Vector2.ZERO, rim_r * 0.56, 0.0, TAU, 16, Color("#546E7A"), 1.6)
	draw_arc(Vector2.ZERO, rim_r * 0.72, -0.7, 0.5, 8, Color("#D32F2F"), 4.2)

	# Recessed alloy wheel rim + spokes
	draw_circle(Vector2.ZERO, rim_r * 0.38, Color("#37474F"))
	draw_arc(Vector2.ZERO, rim_r, 0.0, TAU, 24, rim_color, 3.0)
	for i: int in range(5):
		var a: float = (TAU / 5.0) * float(i)
		draw_line(Vector2.ZERO, Vector2.from_angle(a) * (rim_r - 1.5), rim_color, 3.0)
		draw_circle(Vector2.from_angle(a + 0.3) * (radius * 0.16), 1.6, Color("#CFD8DC"))

	# Center axle lock nut
	draw_circle(Vector2.ZERO, radius * 0.19, Color("#CFD8DC"))
	draw_circle(Vector2.ZERO, radius * 0.09, Color("#263238"))
