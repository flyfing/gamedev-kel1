class_name LanternPickup
extends ItemPickup

const DEFAULT_ICON := preload("res://assets/images/ui/icon_lantern.png")

func _init() -> void:
	item_id = "lantern"
	item_name = "Lentera Cahaya"
	pickup_amount = 1
	max_stack = 1
	icon_texture = DEFAULT_ICON

func build_item_data() -> RadialItemData:
	var tex: Texture2D = icon_texture if icon_texture != null else DEFAULT_ICON
	var display := item_name if not item_name.is_empty() else "Lentera Cahaya"
	return RadialItemData.create(
		"lantern",
		display,
		RadialItemData.ItemType.TOGGLE,
		tex,
		-1,
		0.0,
		0,
		0
	)
