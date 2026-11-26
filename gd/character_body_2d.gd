extends CharacterBody2D

signal health_changed(current: float, max_hp: float)
signal mana_changed(current: float, max_mp: float)
signal xp_changed(current: float, needed: float, player_level: int)
signal skills_changed(levels: Dictionary, points: int)
signal charge_changed(progress: float)
signal ability_unlocked(ability_name: String)
signal died

@export var map_rect: Rect2 = Rect2(0, 0, 3000, 3000)
@export var margin: float = 16.0  # mitad del tamaño del jugador, aprox.

# Ataque básico
@export var fireball_scene: PackedScene
@export var base_damage: float = 10.0
@export var damage_per_level: float = 4.0
@export var fireball_mana_cost: float = 20.0
@export var base_fireball_range: float = 500.0

# Proyectil explosivo (clic derecho)
@export var cluster_scene: PackedScene
@export var cluster_unlock_level: int = 5
@export var cluster_mana_cost: float = 20.0
@export var cluster_child_damage_multiplier: float = 0.6

# Onda expansiva (mantener E)
@export var shockwave_effect_scene: PackedScene
@export var shockwave_unlock_level: int = 11
@export var shockwave_mana_cost: float = 50.0
@export var shockwave_charge_time: float = 1.5
@export var shockwave_radius: float = 250.0
@export var shockwave_damage_multiplier: float = 2.0

# Velocidad
@export var base_speed: float = 200.0
@export var speed_per_level: float = 12.0

# Vida
@export var base_max_health: float = 100.0
@export var health_per_level: float = 15.0
@export var invulnerability_time: float = 0.5

# Maná
@export var base_max_mana: float = 50.0
@export var mana_per_level: float = 12.0
@export var base_mana_regen: float = 8.0
@export var mana_regen_per_level: float = 1.5

# Idle
@export var idle_delay: float = 2.0  # segundos quieto antes de iniciar la animación idle

var speed: float
var max_health: float
var health: float
var max_mana: float
var mana: float
var mana_regen: float
var fireball_range: float

var invulnerable_timer: float = 0.0
var is_leveling_up: bool = false
var is_dead: bool = false
var special_anim_id: int = 0

var still_time: float = 0.0
var facing: String = "down"

# Carga de la onda expansiva
var is_charging: bool = false
var charge_time: float = 0.0
var needs_release: bool = false

# Estadísticas de la partida
var survival_time: float = 0.0
var kills: int = 0

var xp: float = 0.0
var xp_to_next: float = 50.0
var player_level: int = 1
var skill_points: int = 0

var skill_levels := {
	"damage": 1,
	"speed": 1,
	"health": 1,
	"mana": 1,
}

@onready var camera: Camera2D = $Camera2D
@onready var hurtbox: Area2D = $Hurtbox
@onready var animated_sprite: AnimatedSprite2D = $AnimatedSprite2D

func _ready() -> void:
	add_to_group("player")

	speed = base_speed
	max_health = base_max_health
	health = max_health
	max_mana = base_max_mana
	mana = max_mana
	mana_regen = base_mana_regen
	fireball_range = base_fireball_range

	camera.limit_left = int(map_rect.position.x)
	camera.limit_top = int(map_rect.position.y)
	camera.limit_right = int(map_rect.end.x)
	camera.limit_bottom = int(map_rect.end.y)

	health_changed.emit(health, max_health)
	mana_changed.emit(mana, max_mana)
	xp_changed.emit(xp, xp_to_next, player_level)
	skills_changed.emit(skill_levels, skill_points)

	# Pose inicial para que el mago se vea desde el primer frame
	animated_sprite.animation = "walk_down"
	animated_sprite.frame = 0
	animated_sprite.stop()

func _unhandled_input(event: InputEvent) -> void:
	if is_dead:
		return
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		_shoot(get_global_mouse_position())
	elif event.is_action_pressed("attack_cluster"):
		_shoot_cluster(get_global_mouse_position())

func _physics_process(delta: float) -> void:
	if is_dead:
		return

	survival_time += delta

	var dir := Input.get_vector("move_left", "move_right", "move_up", "move_down")
	velocity = dir * speed
	move_and_slide()
	_update_animation(dir, delta)
	_update_shockwave(delta)

	global_position = global_position.clamp(
		map_rect.position + Vector2(margin, margin),
		map_rect.end - Vector2(margin, margin)
	)

	mana = min(mana + mana_regen * delta, max_mana)
	mana_changed.emit(mana, max_mana)

	invulnerable_timer = max(invulnerable_timer - delta, 0.0)
	if invulnerable_timer == 0.0:
		_check_contact_damage()

# ---------- Utilidades ----------

func get_time_text() -> String:
	var minutes := floori(survival_time / 60.0)
	var seconds := int(survival_time) % 60
	return "%02d:%02d" % [minutes, seconds]

func get_damage() -> float:
	return base_damage + (skill_levels["damage"] - 1) * damage_per_level

# ---------- Animación ----------

func _update_animation(dir: Vector2, delta: float) -> void:
	if is_leveling_up:
		still_time = 0.0
		return

	# Animación opcional "charge" (con Loop activado) mientras carga la onda
	if is_charging and animated_sprite.sprite_frames.has_animation("charge"):
		still_time = 0.0
		animated_sprite.play("charge")
		return

	if dir == Vector2.ZERO:
		still_time += delta
		if still_time >= idle_delay:
			var idle_name := "idle_" + facing
			if not animated_sprite.sprite_frames.has_animation(idle_name):
				idle_name = "idle"
			animated_sprite.play(idle_name)
		else:
			animated_sprite.animation = "walk_" + facing
			animated_sprite.frame = 0
			animated_sprite.stop()
		return

	still_time = 0.0
	if abs(dir.x) > abs(dir.y):
		facing = "right" if dir.x > 0 else "left"
	else:
		facing = "down" if dir.y > 0 else "up"
	animated_sprite.play("walk_" + facing)

func _play_special_animation(anim_name: String) -> void:
	var frames := animated_sprite.sprite_frames
	if not frames.has_animation(anim_name):
		print("FALTA la animación: ", anim_name)
		return

	var duration: float = frames.get_frame_count(anim_name) / frames.get_animation_speed(anim_name)

	is_leveling_up = true
	special_anim_id += 1
	invulnerable_timer = max(invulnerable_timer, duration)
	animated_sprite.play(anim_name)
	get_tree().create_timer(duration).timeout.connect(_end_special_animation.bind(special_anim_id), CONNECT_ONE_SHOT)

func _end_special_animation(id: int) -> void:
	if id == special_anim_id:
		is_leveling_up = false

# ---------- Ataque básico ----------

func _shoot(target_position: Vector2) -> void:
	if mana < fireball_mana_cost:
		return

	mana -= fireball_mana_cost
	mana_changed.emit(mana, max_mana)

	var fireball := fireball_scene.instantiate()
	get_parent().add_child(fireball)
	fireball.global_position = global_position
	fireball.direction = global_position.direction_to(target_position)
	fireball.damage = get_damage()
	fireball.max_range = fireball_range

# ---------- Proyectil explosivo ----------

func _shoot_cluster(target_position: Vector2) -> void:
	if player_level < cluster_unlock_level or cluster_scene == null:
		return
	if mana < cluster_mana_cost:
		return

	mana -= cluster_mana_cost
	mana_changed.emit(mana, max_mana)

	var shot := cluster_scene.instantiate()
	get_parent().add_child(shot)
	shot.global_position = global_position
	shot.direction = global_position.direction_to(target_position)
	shot.damage = get_damage()
	shot.max_range = fireball_range
	shot.split_on_impact = true
	shot.child_scene = fireball_scene
	shot.child_damage = get_damage() * cluster_child_damage_multiplier
	shot.child_range = fireball_range * 0.5

# ---------- Onda expansiva ----------

func _update_shockwave(delta: float) -> void:
	if not Input.is_action_pressed("attack_shockwave"):
		needs_release = false
		_cancel_charge()
		return

	if needs_release or player_level < shockwave_unlock_level:
		return

	if not is_charging:
		if mana < shockwave_mana_cost:
			return
		is_charging = true
		charge_time = 0.0

	charge_time += delta
	charge_changed.emit(charge_time / shockwave_charge_time)

	if charge_time >= shockwave_charge_time:
		_cast_shockwave()

func _cancel_charge() -> void:
	if is_charging:
		is_charging = false
		charge_time = 0.0
		charge_changed.emit(0.0)

func _cast_shockwave() -> void:
	is_charging = false
	charge_time = 0.0
	needs_release = true  # hay que soltar E antes de poder cargar otra
	charge_changed.emit(0.0)

	if mana < shockwave_mana_cost:
		return  # el maná se gastó durante la carga

	mana -= shockwave_mana_cost
	mana_changed.emit(mana, max_mana)

	var damage := get_damage() * shockwave_damage_multiplier
	var radius_sq := shockwave_radius * shockwave_radius
	for enemy in get_tree().get_nodes_in_group("enemies"):
		if global_position.distance_squared_to(enemy.global_position) <= radius_sq:
			enemy.take_damage(damage)

	if shockwave_effect_scene:
		var fx := shockwave_effect_scene.instantiate()
		get_parent().add_child(fx)
		fx.global_position = global_position
		fx.start(shockwave_radius)

# ---------- Vida ----------

func _check_contact_damage() -> void:
	for body in hurtbox.get_overlapping_bodies():
		if body.is_in_group("enemies"):
			take_damage(body.contact_damage)
			return

func take_damage(amount: float) -> void:
	if is_dead:
		return

	health -= amount
	invulnerable_timer = invulnerability_time
	health_changed.emit(health, max_health)

	animated_sprite.modulate = Color.RED
	create_tween().tween_property(animated_sprite, "modulate", Color.WHITE, 0.3)

	if health <= 0:
		is_dead = true
		_cancel_charge()
		died.emit()

func increase_max_health(amount: float) -> void:
	max_health += amount
	health += amount
	health_changed.emit(health, max_health)

# ---------- Experiencia y habilidades ----------

func add_xp(amount: float) -> void:
	xp += amount
	var old_level := player_level
	while xp >= xp_to_next:
		xp -= xp_to_next
		player_level += 1
		skill_points += 1
		xp_to_next *= 1.2
		fireball_range *= 1.15
	xp_changed.emit(xp, xp_to_next, player_level)
	skills_changed.emit(skill_levels, skill_points)

	if player_level > old_level:
		_play_special_animation("level_up")
		_check_unlocks(old_level)

func _check_unlocks(old_level: int) -> void:
	if old_level < cluster_unlock_level and player_level >= cluster_unlock_level:
		ability_unlocked.emit("Proyectil explosivo")
		print("¡Desbloqueaste el proyectil explosivo! (clic derecho)")
	if old_level < shockwave_unlock_level and player_level >= shockwave_unlock_level:
		ability_unlocked.emit("Onda expansiva")
		print("¡Desbloqueaste la onda expansiva! (mantené E)")

func level_up_skill(skill_name: String) -> void:
	if skill_points <= 0 or not skill_levels.has(skill_name):
		return

	skill_points -= 1
	skill_levels[skill_name] += 1

	match skill_name:
		"speed":
			speed = base_speed + (skill_levels["speed"] - 1) * speed_per_level
		"health":
			var old_max := max_health
			max_health = base_max_health + (skill_levels["health"] - 1) * health_per_level
			health += (max_health - old_max)
			health_changed.emit(health, max_health)
		"mana":
			var old_max_mana := max_mana
			max_mana = base_max_mana + (skill_levels["mana"] - 1) * mana_per_level
			mana_regen = base_mana_regen + (skill_levels["mana"] - 1) * mana_regen_per_level
			mana += (max_mana - old_max_mana)
			mana_changed.emit(mana, max_mana)
		"damage":
			pass

	skills_changed.emit(skill_levels, skill_points)
	_play_special_animation("skill_" + skill_name)
