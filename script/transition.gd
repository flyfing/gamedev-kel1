class_name Transition
extends Area2D

## Path ke scene yang dituju (bisa dipilih langsung lewat file dialog di Inspector)
@export_file("*.tscn") var target_scene: String = ""

## Posisi spawn player di scene tujuan (koordinat global X, Y).
## Jika dibiarkan (0, 0) dan target_spawn_point kosong, posisi player bawaan di scene tujuan tidak diubah.
@export var target_spawn_position: Vector2 = Vector2.ZERO

## Nama node penanda spawn di scene tujuan (misal: Marker2D bernama "SpawnPoint" atau "PintuMasuk").
## Jika diisi, player otomatis diposisikan tepat di lokasi node tersebut.
@export var target_spawn_point: String = ""

## Gunakan efek layar hitam (fade out & fade in)
@export var use_fade: bool = true

## Durasi transisi fade dalam detik
@export_range(0.1, 2.0, 0.05) var fade_duration: float = 0.3

## Teks judul area opsional saat transisi (kosongkan agar otomatis mengikuti nama scene, misal "Area 2")
@export var transition_title: String = ""

func _ready() -> void:
	body_entered.connect(_on_body_entered)

func _on_body_entered(body: Node2D) -> void:
	if not _is_player(body):
		return
	
	if has_node("/root/SceneManager") and get_node("/root/SceneManager").is_transitioning:
		return
	
	if target_scene == "":
		push_warning("Transition '%s' belum menentukan 'target_scene' di Inspector!" % name)
		return
	
	# Simpan state map saat ini sebelum berpindah scene
	var map_mgr := get_node_or_null("/root/MapStateManager")
	if map_mgr and get_tree() and get_tree().current_scene:
		map_mgr.save_map_state(get_tree().current_scene)
	
	if has_node("/root/SceneManager"):
		var sm = get_node("/root/SceneManager")
		sm.change_scene(target_scene, target_spawn_position, target_spawn_point, use_fade, fade_duration, false, transition_title)
	else:
		get_tree().change_scene_to_file(target_scene)

func _is_player(body: Node2D) -> bool:
	if body.is_in_group("player"):
		return true
	if body.name == "Player":
		return true
	if body.get_script() and "player" in body.get_script().resource_path.to_lower():
		return true
	return false
