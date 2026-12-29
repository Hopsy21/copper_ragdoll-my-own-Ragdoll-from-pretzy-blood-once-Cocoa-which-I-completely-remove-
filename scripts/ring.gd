extends ProgressBar
## Kruhový ukazatel stavu s ikonou uprostřed.
var col := Color.ORANGE
var tex: Texture2D
var _v := 0.0
func _ready() -> void:
	show_percentage = false; custom_minimum_size = Vector2(56, 56); mouse_filter = MOUSE_FILTER_IGNORE
	add_theme_stylebox_override("background", StyleBoxEmpty.new()); add_theme_stylebox_override("fill", StyleBoxEmpty.new())
func _process(dt: float) -> void:
	var n := lerpf(_v, value / max_value, 1.0 - exp(-8.0 * dt))
	if absf(n - _v) > 0.0005: _v = n; queue_redraw()
func _draw() -> void:
	var c := size / 2.0; var r := minf(c.x, c.y) - 4.0
	var hot := _v > 0.75
	if hot: draw_circle(c, r + 3.0, Color(col, 0.22))
	draw_arc(c, r, 0, TAU, 40, Color(0.35, 0.2, 0.1, 0.13), 6.0, true)
	if _v > 0.01: draw_arc(c, r, -PI / 2, -PI / 2 + TAU * _v, 40, col, 6.0, true)
	if tex: var s := r * 1.18; draw_texture_rect(tex, Rect2(c - Vector2.ONE * s / 2, Vector2.ONE * s), false)
