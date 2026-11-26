class_name SpeedBoostPickup
extends ItemPickup

const DEFAULT_ICON := preload("res://assets/images/ui/icon_speed_potion.png")

@export_range(10.0, 300.0, 5.0) var speed_boost_amount: float = 80.0
@export_range(0.5, 30.0, 0.5) var speed_boost_duration: float = 5.0

func _init() -> void:
	item_id = "speed_potion"
	item_name = "Speed Boost Potion"
	pickup_amount = 1
	max_stack = 10
	icon_texture = DEFAULT_ICON

func build_item_data() -> RadialItemData:
	var tex: Texture2D = icon_texture if icon_texture != null else DEFAULT_ICON
	var limit: int = clampi(max_stack, 1, 10)
	var display := item_name if not item_name.is_empty() else "Speed Boost Potion"
	return RadialItemData.create(
		item_id,
		display,
		RadialItemData.ItemType.CONSUMABLE,
		tex,
		pickup_amount,
		0.0,
		0,
		0,
		limit,
		speed_boost_amount,
		speed_boost_duration
	)
