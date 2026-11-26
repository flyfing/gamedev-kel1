class_name MightySwordPickup
extends ItemPickup

const DEFAULT_ICON := preload("res://ItemCollectable/mighty_sword.png")

@export_range(1, 200, 1) var sword_damage: int = 30

func _init() -> void:
	item_id = "mighty_sword"
	item_name = "Mighty Sword"
	pickup_amount = 1
	max_stack = 1
	icon_texture = DEFAULT_ICON

func build_item_data() -> RadialItemData:
	var tex: Texture2D = icon_texture if icon_texture != null else DEFAULT_ICON
	var display := item_name if not item_name.is_empty() else "Mighty Sword"
	return RadialItemData.create(
		"mighty_sword",
		display,
		RadialItemData.ItemType.MELEE,
		tex,
		-1,
		0.0,
		sword_damage,
		0
	)
