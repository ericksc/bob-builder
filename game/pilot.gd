extends Control

var pilot := "iris"
var suit := Color("#aab3ff")
var portrait_size := Vector2(95, 118)

func _ready() -> void:
	custom_minimum_size = portrait_size
	mouse_filter = Control.MOUSE_FILTER_IGNORE

func block(x: float, y: float, w: float, h: float, color: Color) -> void:
	draw_rect(Rect2(x, y, w, h), color)

func _draw() -> void:
	var scale_factor := minf(size.x / 100.0, size.y / 120.0)
	draw_set_transform((size - Vector2(100, 120) * scale_factor) / 2.0, 0, Vector2.ONE * scale_factor)
	var skin := Color("#bb775e") if pilot == "iris" else Color("#e3a47d")
	var light := skin.lightened(0.21)
	var ink := Color("#181935")
	var hair := Color("#24233e") if pilot == "iris" else Color("#584052")
	draw_circle(Vector2(50, 57), 43, suit.darkened(0.75))
	draw_arc(Vector2(50, 57), 45, 0, TAU, 60, suit.darkened(0.35), 1.5, true)
	block(5, 26, 4, 4, suit)
	block(83, 78, 4, 4, suit)
	block(77, 14, 2, 2, suit)
	if pilot == "iris":
		block(27, 31, 46, 51, hair)
		block(21, 61, 16, 27, hair)
		block(63, 59, 15, 27, hair)
	else:
		block(29, 24, 42, 28, hair)
		block(37, 19, 30, 22, hair)
		block(28, 32, 9, 30, hair)
		block(66, 31, 7, 27, hair)
	block(40, 72, 20, 19, skin)
	block(31, 44, 38, 27, skin)
	block(36, 36, 28, 40, light)
	block(38, 45, 26, 20, light)
	block(38, 50, 5, 5, ink)
	block(56, 50, 5, 5, ink)
	block(47, 64, 9, 2, skin.darkened(.34))
	block(34, 39, 12, 8, hair)
	if pilot == "iris":
		block(28, 33, 36, 9, hair)
		block(30, 53, 4, 13, suit.lightened(.35))
		block(65, 52, 4, 13, suit.lightened(.35))
	else:
		block(34, 28, 31, 10, hair)
		block(61, 60, 4, 8, hair)
	block(25, 85, 50, 25, suit)
	block(17, 95, 66, 15, suit)
	block(25, 91, 10, 19, suit.darkened(.28))
	block(65, 91, 10, 19, suit.darkened(.28))
	block(45, 88, 10, 22, ink)
	block(49, 92, 2, 12, suit.lightened(.35))
	block(58, 96, 6, 5, Color("#ffe0a3"))

