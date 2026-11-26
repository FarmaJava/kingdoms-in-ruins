extends ProgressBar

func _ready() -> void:
	visible = false
	max_value = 1.0
	show_percentage = false
	var player := get_tree().get_first_node_in_group("player")
	if player:
		player.charge_changed.connect(_on_charge_changed)

func _on_charge_changed(progress: float) -> void:
	value = progress
	visible = progress > 0.0
