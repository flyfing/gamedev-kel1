class_name ItemPickup
extends Area2D

signal picked_up(item_id: String, amount_taken: int, player: Node2D)

const SFX_COLLECT_ITEM := preload("res://assets/sounds/collect_item.wav")

@export_enum("heal_potion", "speed_potion", "bow", "bomb", "lantern", "sword", "mighty_sword") var item_id: String = "heal_potion":
	set(value):
		item_id = value
		_update_visuals()

@export var item_name: String = ""
@export_range(1, 99, 1) var pickup_amount: int = 1:
	set(value):
		pickup_amount = maxi(1, value)
		_update_amount_label()

@export_range(1, 99, 1) var max_stack: int = 10
@export var icon_texture: Texture2D = null:
	set(value):
		icon_texture = value
		_update_visuals()

@export var auto_collect_on_touch: bool = true
@export var respawn_on_pickup: bool = false
@export_range(1.0, 120.0, 0.5) var respawn_delay: float = 10.0
## ID unik opsional dalam satu map; jika kosong otomatis memakai path relatif terhadap root map
@export var entity_id: String = ""

@onready var sprite: Sprite2D = $Sprite2D
@onready var prompt_label: Label = get_node_or_null("PromptLabel") as Label
@onready var amount_label: Label = get_node_or_null("AmountLabel") as Label

var _player_in_range: Node2D = null
var _time: float = 0.0
var _base_sprite_y: float = -6.0
var _initial_pickup_amount: int = 1
var _respawning: bool = false

var _icons := {
	"sword": preload("res://assets/images/ui/icon_sword.png"),
	"mighty_sword": preload("res://ItemCollectable/mighty_sword.png"),
	"bow": preload("res://assets/images/ui/icon_bow.png"),
	"heal_potion": preload("res://assets/images/ui/icon_potion.png"),
	"potion": preload("res://assets/images/ui/icon_potion.png"),
	"speed_potion": preload("res://assets/images/ui/icon_speed_potion.png"),
	"bomb": preload("res://assets/images/ui/icon_bomb.png"),
	"lantern": preload("res://assets/images/ui/icon_lantern.png")
}

func _ready() -> void:
	add_to_group("item_pickup")
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	input_pickable = true
	_initial_pickup_amount = pickup_amount
	_update_visuals()
	_update_amount_label()
	if prompt_label:
		prompt_label.visible = false
	body_entered.connect(_on_body_entered)
	body_exited.connect(_on_body_exited)

func _update_visuals() -> void:
	if not is_inside_tree():
		return
	if not sprite:
		sprite = get_node_or_null("Sprite2D") as Sprite2D
	if not sprite:
		return
	if icon_texture != null:
		sprite.texture = icon_texture
	elif _icons.has(item_id):
		sprite.texture = _icons[item_id]

func _update_amount_label() -> void:
	if not is_inside_tree():
		return
	if not amount_label:
		amount_label = get_node_or_null("AmountLabel") as Label
	if amount_label:
		amount_label.visible = pickup_amount > 1
		amount_label.text = "x%d" % pickup_amount

func _process(delta: float) -> void:
	if not visible:
		return
	_time += delta
	if sprite:
		sprite.position.y = _base_sprite_y + sin(_time * 3.5) * 2.5
	queue_redraw()

func _draw() -> void:
	if not visible:
		return
	# Bayangan / aura pixel-art kecil di tanah
	var r := 10.0 + sin(_time * 3.5) * 1.2
	draw_circle(Vector2(0, 4), r, Color(1.0, 0.92, 0.55, 0.22))
	draw_arc(Vector2(0, 4), r, 0.0, TAU, 16, Color(1.0, 1.0, 1.0, 0.55), 1.5)

func _unhandled_input(event: InputEvent) -> void:
	if _respawning or not visible:
		return
	if _player_in_range and event is InputEventKey and event.pressed and not event.echo:
		var code: int = event.physical_keycode if event.physical_keycode != KEY_NONE else event.keycode
		if code == KEY_F:
			if _try_claim(_player_in_range):
				get_viewport().set_input_as_handled()

func _input_event(_viewport: Viewport, event: InputEvent, _shape_idx: int) -> void:
	if _respawning or not visible:
		return
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		var target := _player_in_range
		if not target and get_tree():
			target = get_tree().get_first_node_in_group("player") as Node2D
		if target:
			_try_claim(target)

func _on_body_entered(body: Node2D) -> void:
	if _respawning or not visible:
		return
	if body.is_in_group("player") or body is Player:
		_player_in_range = body
		if auto_collect_on_touch:
			if _try_claim(body):
				return
		if prompt_label:
			prompt_label.visible = true

func _on_body_exited(body: Node2D) -> void:
	if body == _player_in_range:
		_player_in_range = null
		if prompt_label:
			prompt_label.visible = false

func build_item_data() -> RadialItemData:
	var normalized_id := item_id.to_lower()
	if normalized_id == "potion":
		normalized_id = "heal_potion"
	var tex: Texture2D = icon_texture if icon_texture != null else _icons.get(normalized_id, null)
	var limit: int = maxi(1, max_stack)
	if normalized_id == "heal_potion" or normalized_id == "speed_potion":
		limit = mini(limit, 10)
	match normalized_id:
		"sword":
			var s_name := item_name if not item_name.is_empty() else "Pedang Besi"
			return RadialItemData.create("sword", s_name, RadialItemData.ItemType.MELEE, tex, -1, 0.0, 15, 0)
		"mighty_sword":
			var ms_name := item_name if not item_name.is_empty() else "Mighty Sword"
			return RadialItemData.create("mighty_sword", ms_name, RadialItemData.ItemType.MELEE, tex, -1, 0.0, 30, 0)
		"bow":
			var b_name := item_name if not item_name.is_empty() else "Busur Kayu"
			return RadialItemData.create("bow", b_name, RadialItemData.ItemType.RANGED, tex, -1, 0.35, 12, 0)
		"heal_potion":
			var h_name := item_name if not item_name.is_empty() else "Heal Potion"
			return RadialItemData.create("heal_potion", h_name, RadialItemData.ItemType.CONSUMABLE, tex, pickup_amount, 0.0, 0, 25, limit, 0.0, 0.0)
		"speed_potion":
			var sp_name := item_name if not item_name.is_empty() else "Speed Potion"
			return RadialItemData.create("speed_potion", sp_name, RadialItemData.ItemType.CONSUMABLE, tex, pickup_amount, 0.0, 0, 0, limit, 80.0, 5.0)
		"bomb":
			var bm_name := item_name if not item_name.is_empty() else "Bom Api"
			return RadialItemData.create("bomb", bm_name, RadialItemData.ItemType.COOLDOWN, tex, -1, 4.0, 30, 0)
		"lantern":
			var l_name := item_name if not item_name.is_empty() else "Lentera Jiwa"
			return RadialItemData.create("lantern", l_name, RadialItemData.ItemType.TOGGLE, tex, -1, 0.0, 0, 0)
	return null

func _try_claim(player: Node2D) -> bool:
	if _respawning or not visible or not is_instance_valid(player):
		return false
	var radial := player.get_node_or_null("RadialItemBarUI") as RadialItemBarUI
	if not radial and get_tree():
		radial = get_tree().root.find_child("RadialItemBarUI", true, false) as RadialItemBarUI
	if not radial:
		return false
	
	var data := build_item_data()
	if data == null:
		return false
	
	var added: int = radial.claim_item_with_remainder(data)
	if added <= 0:
		return false
	
	_play_collect_sfx(player)
	picked_up.emit(data.id, added, player)
	if data.item_type == RadialItemData.ItemType.CONSUMABLE and added < pickup_amount:
		pickup_amount -= added
		_update_amount_label()
		return true
	
	if respawn_on_pickup:
		_start_respawn()
	else:
		var map_mgr := get_node_or_null("/root/MapStateManager")
		if map_mgr:
			map_mgr.mark_item_collected(self)
		queue_free()
	return true

func _play_collect_sfx(player: Node2D) -> void:
	if is_instance_valid(player) and player.has_method("play_collect_item_sfx"):
		player.play_collect_item_sfx()
		return
	if is_inside_tree() and get_tree().current_scene:
		var sfx := AudioStreamPlayer.new()
		sfx.stream = SFX_COLLECT_ITEM
		get_tree().current_scene.add_child(sfx)
		sfx.finished.connect(sfx.queue_free)
		sfx.play()

func _start_respawn() -> void:
	_respawning = true
	visible = false
	if prompt_label:
		prompt_label.visible = false
	set_deferred("monitoring", false)
	set_deferred("monitorable", false)
	if is_inside_tree():
		await get_tree().create_timer(respawn_delay).timeout
	if not is_inside_tree():
		return
	pickup_amount = _initial_pickup_amount
	_update_amount_label()
	_respawning = false
	visible = true
	set_deferred("monitoring", true)
	set_deferred("monitorable", true)
