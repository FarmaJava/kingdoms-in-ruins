extends Area2D

@export var speed: float = 400.0
@export var max_range: float = 500.0

# Solo se usan en el proyectil explosivo
@export var split_count: int = 5
@export var split_at_max_range: bool = true

var direction: Vector2 = Vector2.RIGHT
var damage: float = 10.0

var split_on_impact: bool = false
var child_scene: PackedScene
var child_damage: float = 5.0
var child_range: float = 250.0
var ignored_id: int = 0  # cuerpo que esta bola no debe volver a golpear

var traveled_distance: float = 0.0
var is_exploding: bool = false

@onready var animated_sprite: AnimatedSprite2D = $AnimatedSprite2D
@onready var collision_shape: CollisionShape2D = $CollisionShape2D

func _ready() -> void:
	body_entered.connect(_on_body_entered)
	animated_sprite.play("fly")
	animated_sprite.animation_finished.connect(_on_animation_finished)

func _physics_process(delta: float) -> void:
	if is_exploding:
		return

	rotation = direction.angle()
	var step: Vector2 = direction * speed * delta
	global_position += step
	traveled_distance += step.length()

	if traveled_distance >= max_range:
		_explode(null)

func _on_body_entered(body: Node2D) -> void:
	if is_exploding or body.get_instance_id() == ignored_id:
		return

	if body.is_in_group("enemies"):
		body.take_damage(damage)
		_explode(body)
	elif body.is_in_group("obstacles"):
		_explode(body)

func _explode(hit: Node2D) -> void:
	is_exploding = true
	collision_shape.set_deferred("disabled", true)
	animated_sprite.play("impact")

	if split_on_impact and (hit != null or split_at_max_range):
		var hit_id: int = hit.get_instance_id() if hit != null else 0
		# diferido: no se pueden crear cuerpos de física en medio de un callback de colisión
		call_deferred("_spawn_split", global_position, hit_id)

func _spawn_split(pos: Vector2, hit_id: int) -> void:
	if child_scene == null:
		return

	var base_angle: float = direction.angle()
	for i in split_count:
		var angle: float = base_angle + TAU * i / split_count
		var child := child_scene.instantiate()
		get_parent().add_child(child)
		child.global_position = pos
		child.direction = Vector2.from_angle(angle)
		child.damage = child_damage
		child.max_range = child_range
		child.ignored_id = hit_id

func _on_animation_finished() -> void:
	if animated_sprite.animation == "impact":
		queue_free()
