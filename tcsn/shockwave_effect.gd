extends Node2D

var radius: float = 0.0
var alpha: float = 1.0
var duration: float = 0.4

func start(max_radius: float) -> void:
	var tween := create_tween().set_parallel(true)
	tween.tween_property(self, "radius", max_radius, duration)
	tween.tween_property(self, "alpha", 0.0, duration)
	tween.chain().tween_callback(queue_free)

func _process(_delta: float) -> void:
	queue_redraw()

func _draw() -> void:
	draw_circle(Vector2.ZERO, radius, Color(0.6, 0.8, 1.0, alpha * 0.15))
	draw_arc(Vector2.ZERO, radius, 0.0, TAU, 64, Color(0.6, 0.8, 1.0, alpha), 6.0)
