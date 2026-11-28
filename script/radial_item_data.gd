class_name RadialItemData
extends RefCounted

enum ItemType {
	MELEE,      ## Weapon / Melee (stok tak terbatas, tebasan jarak dekat)
	RANGED,     ## Ranged / Projectile (menembakkan proyektil)
	CONSUMABLE, ## Consumable / Stackable (memiliki count, habis saat count == 0)
	COOLDOWN,   ## Cooldown Item (memiliki jeda waktu cooldownDuration sebelum bisa dipakai lagi)
	TOGGLE      ## Toggle / Utility Item (mengubah status is_active true/false, misal Lentera)
}

var id: String = ""
var display_name: String = ""
var item_type: ItemType = ItemType.MELEE
var icon: Texture2D = null

## Jumlah stok item (-1 untuk tak terbatas / infinite, >= 0 untuk consumable)
var count: int = -1
var max_count: int = 10

## Pengaturan cooldown (detik)
var cooldown_duration: float = 0.0
var cooldown_remaining: float = 0.0

## Status aktif untuk item tipe TOGGLE
var is_active: bool = false
## Status slot sudah terbuka / terisi
var unlocked: bool = true

## Parameter nilai efek gameplay
var damage: int = 15
var heal_amount: int = 25
var speed_boost: float = 0.0
var effect_duration: float = 0.0

static func create(
	p_id: String,
	p_name: String,
	p_type: ItemType,
	p_icon: Texture2D = null,
	p_count: int = -1,
	p_cooldown: float = 0.0,
	p_damage: int = 15,
	p_heal: int = 25,
	p_max_count: int = 10,
	p_speed_boost: float = 0.0,
	p_duration: float = 0.0
) -> RadialItemData:
	var d := RadialItemData.new()
	d.id = p_id
	d.display_name = p_name
	d.item_type = p_type
	d.icon = p_icon
	d.count = p_count
	d.max_count = p_max_count
	d.cooldown_duration = p_cooldown
	d.cooldown_remaining = 0.0
	d.is_active = false
	d.damage = p_damage
	d.heal_amount = p_heal
	d.speed_boost = p_speed_boost
	d.effect_duration = p_duration
	return d

func is_on_cooldown() -> bool:
	return cooldown_remaining > 0.0

func is_depleted() -> bool:
	return count == 0 or (item_type == ItemType.CONSUMABLE and count <= 0)

func can_use() -> bool:
	if is_on_cooldown():
		return false
	if is_depleted():
		return false
	return true

func get_cooldown_ratio() -> float:
	if cooldown_duration <= 0.0 or cooldown_remaining <= 0.0:
		return 0.0
	return clampf(cooldown_remaining / cooldown_duration, 0.0, 1.0)

func duplicate_item() -> RadialItemData:
	var copy := RadialItemData.create(
		id, display_name, item_type, icon, count,
		cooldown_duration, damage, heal_amount,
		max_count, speed_boost, effect_duration
	)
	copy.unlocked = unlocked
	copy.is_active = is_active
	copy.cooldown_remaining = cooldown_remaining
	return copy
