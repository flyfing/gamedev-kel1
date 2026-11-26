class_name HealPotionPickup
extends ItemPickup

const DEFAULT_ICON := preload("res://assets/images/ui/icon_potion.png")

@export_range(1, 100, 1) var heal_amount: int = 25

func _init() -> void:
	item_id = "heal_potion"
	item_name = "Heal Potion"
	pickup_amount = 1
	max_stack = 10
	icon_texture = DEFAULT_ICON

func build_item_data() -> RadialItemData:
	var tex: Texture2D = icon_texture if icon_texture != null else DEFAULT_ICON
	var limit: int = clampi(max_stack, 1, 10)
	var display := item_name if not item_name.is_empty() else "Heal Potion"
	return RadialItemData.create(
		item_id,
		display,
		RadialItemData.ItemType.CONSUMABLE,
		tex,
		pickup_amount,
		0.0,
		0,
		heal_amount,
		limit,
		0.0,
		0.0
	)
