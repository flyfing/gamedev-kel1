class_name BombPickup
extends ItemPickup

const DEFAULT_ICON := preload("res://assets/images/ui/icon_bomb.png")

@export_range(1, 200, 1) var bomb_damage: int = 30
@export_range(0.5, 20.0, 0.5) var bomb_cooldown: float = 4.0

func _init() -> void:
	item_id = "bomb"
	item_name = "Bomb"
	pickup_amount = 1
	max_stack = 10
	icon_texture = DEFAULT_ICON

func build_item_data() -> RadialItemData:
	var tex: Texture2D = icon_texture if icon_texture != null else DEFAULT_ICON
	var limit: int = clampi(max_stack, 1, 10)
	var display := item_name if not item_name.is_empty() else "Bomb"
	return RadialItemData.create(
		"bomb",
		display,
		RadialItemData.ItemType.COOLDOWN,
		tex,
		pickup_amount,
		bomb_cooldown,
		bomb_damage,
		0,
		limit
	)
