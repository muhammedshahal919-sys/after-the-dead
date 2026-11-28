extends Node3D

const FOLLOW_DISTANCE := Vector3(-1.5, 0.0, 1.0)
const ATTACK_INTERVAL := 2.8

var companion_level := 1
var experience := 0
var experience_to_next := 100
var attack_timer := 1.2
var companion_name := "Mira"
var player: Node3D
var orb_material: StandardMaterial3D
var name_tag: Label3D

func _ready() -> void:
	add_to_group("companions")
	player = get_tree().get_first_node_in_group("player") as Node3D
	_build_companion()

func _physics_process(delta: float) -> void:
	if not is_instance_valid(player):
		player = get_tree().get_first_node_in_group("player") as Node3D
		return
	var follow_target := player.global_position + player.global_basis * FOLLOW_DISTANCE
	follow_target.y = player.global_position.y
	global_position = global_position.lerp(follow_target, minf(delta * 3.2, 1.0))
	look_at(Vector3(player.global_position.x, global_position.y, player.global_position.z), Vector3.UP)
	attack_timer = maxf(attack_timer - delta, 0.0)
	if attack_timer <= 0.0:
		var target := _nearest_enemy()
		if is_instance_valid(target):
			_cast_spirit_bolt(target)
			attack_timer = ATTACK_INTERVAL

func _build_companion() -> void:
	var robe := StandardMaterial3D.new()
	robe.albedo_color = Color(0.37, 0.19, 0.58)
	var skin := StandardMaterial3D.new()
	skin.albedo_color = Color(0.9, 0.68, 0.55)
	var glow := StandardMaterial3D.new()
	glow.albedo_color = Color(0.42, 0.82, 1.0)
	glow.emission_enabled = true
	glow.emission = Color(0.18, 0.62, 1.0)
	glow.emission_energy_multiplier = 1.8
	orb_material = glow
	_add_sphere("Robe", 0.32, Vector3(0.0, 0.35, 0.0), robe, Vector3(0.9, 1.3, 0.8))
	_add_sphere("Face", 0.19, Vector3(0.0, 0.86, 0.0), skin, Vector3(0.9, 1.0, 0.85))
	_add_sphere("SpiritOrb", 0.12, Vector3(0.42, 0.45, -0.05), glow)
	name_tag = Label3D.new()
	name_tag.text = "%s  Lv.%d" % [companion_name, companion_level]
	name_tag.position = Vector3(0.0, 1.35, 0.0)
	name_tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	name_tag.font_size = 40
	name_tag.pixel_size = 0.004
	name_tag.outline_size = 9
	name_tag.outline_modulate = Color(0.04, 0.02, 0.08, 1.0)
	name_tag.modulate = Color(0.77, 0.91, 1.0)
	add_child(name_tag)

func _add_sphere(part_name: String, radius: float, part_position: Vector3, material: StandardMaterial3D, part_scale: Vector3 = Vector3.ONE) -> void:
	var part := MeshInstance3D.new()
	part.name = part_name
	var mesh := SphereMesh.new()
	mesh.radius = radius
	mesh.height = radius * 2.0
	part.mesh = mesh
	part.position = part_position
	part.scale = part_scale
	part.material_override = material
	add_child(part)

func _nearest_enemy() -> Node3D:
	var nearest: Node3D
	var nearest_distance := 12.0
	for candidate in get_tree().get_nodes_in_group("enemies"):
		if not is_instance_valid(candidate):
			continue
		var distance := global_position.distance_to(candidate.global_position)
		if distance < nearest_distance:
			nearest = candidate as Node3D
			nearest_distance = distance
	return nearest

func _cast_spirit_bolt(target: Node3D) -> void:
	var bolt := MeshInstance3D.new()
	var mesh := SphereMesh.new()
	mesh.radius = 0.13
	mesh.height = 0.26
	bolt.mesh = mesh
	bolt.material_override = orb_material
	get_tree().current_scene.add_child(bolt)
	bolt.global_position = global_position + Vector3(0.0, 0.8, 0.0)
	var target_position := target.global_position + Vector3(0.0, 0.8, 0.0)
	var tween := create_tween()
	tween.tween_property(bolt, "global_position", target_position, 0.28)
	tween.tween_callback(func() -> void:
		if is_instance_valid(target) and target.is_in_group("enemies"):
			var damage_bonus := 0
			var game_manager := get_node_or_null("../GameManager")
			if is_instance_valid(game_manager):
				damage_bonus = int(game_manager.call("get_companion_damage_bonus"))
			target.call("take_damage", 12 + companion_level * 3 + damage_bonus, global_position)
		bolt.queue_free()
	)

func gain_experience(amount: int) -> void:
	if amount <= 0:
		return
	experience += amount
	while experience >= experience_to_next:
		experience -= experience_to_next
		companion_level += 1
		experience_to_next += 75
	if is_instance_valid(name_tag):
		name_tag.text = "%s  Lv.%d" % [companion_name, companion_level]
	var game_manager := get_node_or_null("../GameManager")
	if is_instance_valid(game_manager):
		game_manager.set("saved_companion_level", companion_level)
		game_manager.set("saved_companion_experience", experience)
		game_manager.set("saved_companion_experience_to_next", experience_to_next)
		game_manager.call("save_profile")
