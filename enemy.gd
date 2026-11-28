extends CharacterBody3D

const PROJECTILE_SCENE: PackedScene = preload("res://Projectile.tscn")
const GRAVITY = 9.8
const ATTACK_RANGE = 2.3
const ATTACK_INTERVAL = 1.5
const ARCHER_MIN_DISTANCE = 5.0
const ARCHER_MAX_DISTANCE = 8.5
const ARCHER_FIRE_INTERVAL = 2.2
const HIT_FLASH_DURATION = 0.14
const KNOCKBACK_DECELERATION = 16.0
const CAPTAIN_ATTACK_RANGE = 3.5
const CAPTAIN_WINDUP = 0.85
const BEEMO_FIRE_INTERVAL := 2.3
const BEEMO_WINDUP := 0.72

var wave_level := 1
var raider_type := "melee"
var preview_mode := false
var health: int = 100
var max_health: int = 100
var move_speed := 2.0
var attack_damage := 5
var attack_timer := 0.0
var attack_windup_timer := 0.0
var hit_flash_timer := 0.0
var knockback_velocity := Vector3.ZERO
var is_dead := false
var is_captain_winding_up := false
var beemo_attack_phase := 0
var beemo_winding_up := false
var beemo_windup_timer := 0.0
var beemo_target_position := Vector3.ZERO
var beemo_target_direction := Vector3.FORWARD
var beemo_fire_color := Color(0.36, 0.08, 0.94, 1.0)
var beemo_arm_pivots: Array[Node3D] = []
var beemo_arm_rest_angles: Array[float] = []
var beemo_magic_orbs: Array[MeshInstance3D] = []
var beemo_magic_rings: Array[MeshInstance3D] = []
var beemo_animation_time := 0.0
var original_color := Color(0.78, 0.12, 0.12, 1.0)
var enemy_material: StandardMaterial3D
var health_display: Label3D
var attack_warning: Node3D
var beemo_warning: MeshInstance3D
var boss_health_bar: ProgressBar
var boss_health_title: Label
var boss_health_fill: StyleBoxFlat
var boss_hud: CanvasLayer

@onready var collision_shape: CollisionShape3D = $CollisionShape3D

@onready var player: CharacterBody3D = get_tree().get_first_node_in_group("player") as CharacterBody3D
@onready var body: MeshInstance3D = $Body

func _ready() -> void:
	if preview_mode:
		raider_type = "beemo"
		max_health = 850
		health = max_health
		scale = Vector3.ONE * 1.45
		var preview_material := body.material_override as StandardMaterial3D
		if preview_material != null:
			enemy_material = preview_material.duplicate() as StandardMaterial3D
			enemy_material.albedo_color = Color(0.16, 0.055, 0.32, 1.0)
			body.material_override = enemy_material
			original_color = enemy_material.albedo_color
		_build_beemo_model()
		set_physics_process(false)
		return
	add_to_group("enemies")
	max_health = 100 + (wave_level - 1) * 25
	health = max_health
	move_speed = 2.0 + (wave_level - 1) * 0.25
	attack_damage = 5 + (wave_level - 1) * 2
	if raider_type == "captain":
		max_health = 360
		health = max_health
		move_speed = 1.7
		attack_damage = 18
		scale = Vector3.ONE * 1.35
	elif raider_type == "beemo":
		# Beemo is still a high-health first boss, but the reduced pool keeps a
		# starter sword fight from turning into a long endurance test.
		max_health = 850
		health = max_health
		move_speed = 1.35
		attack_damage = 22
		attack_timer = 1.8
		scale = Vector3.ONE * 1.45
		var demon_mesh := CapsuleMesh.new()
		demon_mesh.radius = 0.54
		demon_mesh.height = 2.25
		body.mesh = demon_mesh
		var demon_shape := CapsuleShape3D.new()
		demon_shape.radius = 0.54
		demon_shape.height = 2.25
		collision_shape.shape = demon_shape
	var source_material := body.material_override as StandardMaterial3D
	if source_material != null:
		enemy_material = source_material.duplicate() as StandardMaterial3D
		body.material_override = enemy_material
		if raider_type == "archer":
			enemy_material.albedo_color = Color(0.08, 0.34, 0.48, 1.0)
		elif raider_type == "captain":
			enemy_material.albedo_color = Color(0.35, 0.11, 0.07, 1.0)
		elif raider_type == "beemo":
			enemy_material.albedo_color = Color(0.16, 0.055, 0.32, 1.0)
		original_color = enemy_material.albedo_color
	if raider_type == "archer":
		_build_bow()
	elif raider_type == "captain":
		_build_captain_armor()
		_create_captain_warning()
	elif raider_type == "beemo":
		_build_beemo_model()
	_create_health_display()
	if raider_type == "beemo":
		_create_beemo_warning()
		_create_boss_hud()

func _process(delta: float) -> void:
	beemo_animation_time += delta
	if is_captain_winding_up and is_instance_valid(attack_warning):
		var pulse := 1.0 + sin(Time.get_ticks_msec() * 0.018) * 0.035
		attack_warning.scale = Vector3.ONE * pulse
	if beemo_winding_up and is_instance_valid(beemo_warning):
		var warning_pulse := 0.88 + sin(Time.get_ticks_msec() * 0.014) * 0.12
		beemo_warning.scale = Vector3(warning_pulse, 1.0, warning_pulse)
	if raider_type == "beemo" and health <= int(max_health * 0.5) and not is_dead:
		body.scale = Vector3.ONE * (1.0 + sin(Time.get_ticks_msec() * 0.012) * 0.035)
	elif raider_type == "beemo" and not is_dead:
		var charge := 0.12 if beemo_winding_up else 0.0
		body.position.y = sin(beemo_animation_time * 2.2) * 0.035 - charge * sin(beemo_animation_time * 8.0)
		body.rotation.z = sin(beemo_animation_time * 1.25) * 0.025
		for index in range(beemo_arm_pivots.size()):
			var pivot := beemo_arm_pivots[index]
			if not is_instance_valid(pivot):
				continue
			var side := -1.0 if index % 2 == 0 else 1.0
			var lift := charge * side * 1.6
			var wave := sin(beemo_animation_time * (2.6 + float(index) * 0.22) + float(index)) * 0.09
			pivot.rotation.z = beemo_arm_rest_angles[index] + wave + lift
		for index in range(beemo_magic_orbs.size()):
			var orb := beemo_magic_orbs[index]
			if is_instance_valid(orb):
				var pulse := 1.0 + sin(beemo_animation_time * 4.0 + float(index)) * 0.12
				orb.scale = Vector3.ONE * pulse
			if index < beemo_magic_rings.size() and is_instance_valid(beemo_magic_rings[index]):
				beemo_magic_rings[index].rotation.y += delta * (1.6 if index == 0 else -1.9)
				beemo_magic_rings[index].rotation.x = sin(beemo_animation_time * 2.0 + float(index)) * 0.34
	if hit_flash_timer > 0.0:
		hit_flash_timer = maxf(hit_flash_timer - delta, 0.0)
		if hit_flash_timer == 0.0 and enemy_material != null:
			enemy_material.albedo_color = original_color

func _physics_process(delta: float) -> void:
	if is_dead or not is_instance_valid(player):
		return

	attack_timer = maxf(attack_timer - delta, 0.0)
	if not is_on_floor():
		velocity.y -= GRAVITY * delta

	var to_player: Vector3 = player.global_position - global_position
	to_player.y = 0.0
	var distance := to_player.length()

	var direction := to_player.normalized()
	if raider_type == "beemo":
		_update_beemo_combat(delta, direction, distance)
	elif raider_type == "archer":
		_update_archer_combat(direction, distance)
	else:
		_update_melee_combat(delta, direction, distance)
	knockback_velocity = knockback_velocity.move_toward(Vector3.ZERO, KNOCKBACK_DECELERATION * delta)

	move_and_slide()

func _update_melee_combat(delta: float, direction: Vector3, distance: float) -> void:
	var strike_range := CAPTAIN_ATTACK_RANGE if raider_type == "captain" else ATTACK_RANGE
	var knocked_back := knockback_velocity.length_squared() > 0.2
	if distance > strike_range or knocked_back:
		is_captain_winding_up = false
		attack_windup_timer = 0.0
		if is_instance_valid(attack_warning):
			attack_warning.hide()
		velocity.x = direction.x * move_speed + knockback_velocity.x
		velocity.z = direction.z * move_speed + knockback_velocity.z
		body.rotation.y = atan2(-direction.x, -direction.z)
	else:
		velocity.x = knockback_velocity.x
		velocity.z = knockback_velocity.z
		body.rotation.y = atan2(-direction.x, -direction.z)
		if is_captain_winding_up:
			attack_windup_timer -= delta
			if attack_windup_timer <= 0.0:
				is_captain_winding_up = false
				if is_instance_valid(attack_warning):
					attack_warning.hide()
				if distance <= strike_range:
					player.call("receive_damage", attack_damage)
				if raider_type == "captain":
					attack_timer = 1.2 if health <= int(max_health * 0.5) else 1.75
				else:
					attack_timer = ATTACK_INTERVAL
		elif attack_timer <= 0.0:
			is_captain_winding_up = true
			attack_windup_timer = CAPTAIN_WINDUP if raider_type == "captain" else 0.28
			if is_instance_valid(attack_warning):
				attack_warning.show()

func _update_archer_combat(direction: Vector3, distance: float) -> void:
	body.rotation.y = atan2(-direction.x, -direction.z)
	if knockback_velocity.length_squared() > 0.2:
		velocity.x = knockback_velocity.x
		velocity.z = knockback_velocity.z
	elif distance > ARCHER_MAX_DISTANCE:
		velocity.x = direction.x * move_speed
		velocity.z = direction.z * move_speed
	elif distance < ARCHER_MIN_DISTANCE:
		velocity.x = -direction.x * move_speed
		velocity.z = -direction.z * move_speed
	else:
		velocity.x = 0.0
		velocity.z = 0.0
		if attack_timer <= 0.0:
			_shoot_projectile(direction)
			attack_timer = ARCHER_FIRE_INTERVAL

func _shoot_projectile(direction: Vector3, projectile_color: Color = Color(0.3, 0.85, 1.0, 1.0), hit_damage: int = -1) -> void:
	var projectile := PROJECTILE_SCENE.instantiate() as Area3D
	var scene_root := get_tree().current_scene
	scene_root.add_child(projectile)
	# Beemo is scaled up and its root sits higher than ordinary raiders. Launching
	# at the shared 1.05m height makes his bolts pass above the player's capsule.
	var launch_height := 0.35 if raider_type == "beemo" else 1.05
	var launch_position := global_position + Vector3(0.0, launch_height, 0.0) + direction * 0.68
	var projectile_damage := attack_damage if hit_damage < 0 else hit_damage
	projectile.call("launch", launch_position, direction, projectile_damage, projectile_color, self)

func _resolve_beemo_blast(target_position: Vector3) -> void:
	if is_dead or not is_instance_valid(player):
		return
	var player_position := player.global_position
	player_position.y = 0.0
	target_position.y = 0.0
	if player_position.distance_to(target_position) <= 1.35:
		player.call("receive_damage", attack_damage)

func _update_beemo_combat(delta: float, direction: Vector3, distance: float) -> void:
	body.rotation.y = atan2(-direction.x, -direction.z)
	if distance > 9.0:
		beemo_winding_up = false
		if is_instance_valid(beemo_warning):
			beemo_warning.hide()
		velocity.x = direction.x * move_speed
		velocity.z = direction.z * move_speed
		return
	velocity.x = 0.0
	velocity.z = 0.0
	if beemo_winding_up:
		beemo_windup_timer -= delta
		if beemo_windup_timer <= 0.0:
			beemo_winding_up = false
			if is_instance_valid(beemo_warning):
				beemo_warning.hide()
			var launch_position := global_position + Vector3(0.0, 1.05, 0.0) + beemo_target_direction * 0.68
			var cast_direction := beemo_target_position - launch_position
			cast_direction.y = 0.0
			if cast_direction.length_squared() > 0.001:
				if health <= int(max_health * 0.5) and beemo_attack_phase % 3 == 0:
					var aim := cast_direction.normalized()
					for spread_degrees in [-18.0, 0.0, 18.0]:
						_shoot_projectile(aim.rotated(Vector3.UP, deg_to_rad(spread_degrees)), beemo_fire_color, 0)
				else:
					_shoot_projectile(cast_direction.normalized(), beemo_fire_color, 0)
				# Resolve the aimed spell at its marked ground point. This makes the
				# dodge warning and hit area authoritative instead of relying on a
				# fast projectile's collision callback to damage the player.
				get_tree().create_timer(0.38).timeout.connect(_resolve_beemo_blast.bind(beemo_target_position))
			if is_instance_valid(health_display):
				health_display.text = "BEEMO  %d / %d" % [health, max_health]
			attack_timer = BEEMO_FIRE_INTERVAL if health > int(max_health * 0.5) else BEEMO_FIRE_INTERVAL * 0.72
		return
	if attack_timer <= 0.0:
		beemo_fire_color = Color(0.36, 0.08, 0.94, 1.0) if beemo_attack_phase % 2 == 0 else Color(0.08, 0.48, 1.0, 1.0)
		beemo_target_position = player.global_position
		beemo_target_direction = direction
		beemo_winding_up = true
		beemo_windup_timer = BEEMO_WINDUP
		beemo_attack_phase += 1
		if is_instance_valid(health_display):
			var spell_name := "PURPLE FIRE" if beemo_fire_color.r > 0.2 else "BLUE FIRE"
			health_display.text = "BEEMO CHARGES %s! DODGE!" % spell_name
		if is_instance_valid(beemo_warning):
			var warning_material := beemo_warning.material_override as StandardMaterial3D
			if warning_material != null:
				warning_material.albedo_color = Color(0.5, 0.12, 1.0, 0.48) if beemo_fire_color.r > 0.2 else Color(0.08, 0.48, 1.0, 0.48)
				warning_material.emission = Color(0.36, 0.08, 0.94) if beemo_fire_color.r > 0.2 else Color(0.08, 0.48, 1.0)
			beemo_warning.global_position = Vector3(beemo_target_position.x, 0.22, beemo_target_position.z)
			beemo_warning.show()

func _create_beemo_warning() -> void:
	beemo_warning = MeshInstance3D.new()
	beemo_warning.name = "BeemoSpellWarning"
	beemo_warning.add_to_group("boss_encounter_fx")
	var disc := CylinderMesh.new()
	disc.top_radius = 1.2
	disc.bottom_radius = 1.2
	disc.height = 0.025
	beemo_warning.mesh = disc
	var warning_material := StandardMaterial3D.new()
	warning_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	warning_material.albedo_color = Color(0.5, 0.12, 1.0, 0.48)
	warning_material.emission_enabled = true
	warning_material.emission = Color(0.36, 0.08, 0.94)
	warning_material.emission_energy_multiplier = 1.6
	warning_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	beemo_warning.material_override = warning_material
	get_tree().current_scene.add_child(beemo_warning)
	beemo_warning.hide()

func _create_boss_hud() -> void:
	boss_hud = CanvasLayer.new()
	boss_hud.name = "BeemoBossHUD"
	boss_hud.add_to_group("boss_encounter_fx")
	boss_hud.layer = 5
	get_tree().current_scene.add_child(boss_hud)
	var root := Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	boss_hud.add_child(root)
	var panel := PanelContainer.new()
	panel.name = "BossPanel"
	var bar_width := minf(get_viewport().get_visible_rect().size.x - 32.0, 500.0)
	panel.anchor_left = 0.5
	panel.anchor_right = 0.5
	panel.offset_left = -bar_width * 0.5
	panel.offset_right = bar_width * 0.5
	panel.offset_top = 156.0
	panel.offset_bottom = 224.0
	var panel_style := StyleBoxFlat.new()
	panel_style.bg_color = Color(0.035, 0.025, 0.06, 0.9)
	panel_style.border_color = Color(0.42, 0.18, 0.72, 0.95)
	panel_style.set_border_width_all(2)
	panel_style.set_corner_radius_all(10)
	panel.add_theme_stylebox_override("panel", panel_style)
	root.add_child(panel)
	var layout := VBoxContainer.new()
	layout.add_theme_constant_override("separation", 4)
	panel.add_child(layout)
	boss_health_title = Label.new()
	boss_health_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	boss_health_title.add_theme_font_size_override("font_size", 18)
	boss_health_title.add_theme_color_override("font_color", Color(0.94, 0.82, 1.0))
	layout.add_child(boss_health_title)
	boss_health_bar = ProgressBar.new()
	boss_health_bar.custom_minimum_size = Vector2(bar_width - 28.0, 22.0)
	boss_health_bar.show_percentage = false
	var bar_background := StyleBoxFlat.new()
	bar_background.bg_color = Color(0.12, 0.09, 0.16)
	bar_background.set_corner_radius_all(5)
	boss_health_fill = StyleBoxFlat.new()
	boss_health_fill.bg_color = Color(0.55, 0.2, 0.84)
	boss_health_fill.set_corner_radius_all(5)
	boss_health_bar.add_theme_stylebox_override("background", bar_background)
	boss_health_bar.add_theme_stylebox_override("fill", boss_health_fill)
	layout.add_child(boss_health_bar)
	_update_boss_hud()

func _update_boss_hud() -> void:
	if not is_instance_valid(boss_health_bar) or not is_instance_valid(boss_health_title):
		return
	boss_health_bar.max_value = max_health
	boss_health_bar.value = health
	var enraged := health <= int(max_health * 0.5)
	boss_health_title.text = "%sBEEMO  •  FOUR-HANDED DEVIL  •  %d / %d HP" % ["ENRAGED  |  " if enraged else "", health, max_health]
	if is_instance_valid(boss_health_fill):
		boss_health_fill.bg_color = Color(0.18, 0.48, 1.0) if enraged else Color(0.55, 0.2, 0.84)

func _build_beemo_model() -> void:
	var demon_body := CapsuleMesh.new()
	demon_body.radius = 0.43
	demon_body.height = 2.05
	body.mesh = demon_body
	var arm_material := StandardMaterial3D.new()
	arm_material.albedo_color = Color(0.19, 0.055, 0.31, 1.0)
	arm_material.roughness = 0.62
	arm_material.metallic = 0.04
	var claw_material := StandardMaterial3D.new()
	claw_material.albedo_color = Color(0.055, 0.04, 0.09, 1.0)
	claw_material.metallic = 0.18
	claw_material.roughness = 0.3
	var horn_material := StandardMaterial3D.new()
	horn_material.albedo_color = Color(0.22, 0.19, 0.3, 1.0)
	horn_material.metallic = 0.3
	horn_material.roughness = 0.34
	var armor_material := StandardMaterial3D.new()
	armor_material.albedo_color = Color(0.16, 0.11, 0.18, 1.0)
	armor_material.metallic = 0.72
	armor_material.roughness = 0.36
	var gold_material := StandardMaterial3D.new()
	gold_material.albedo_color = Color(0.58, 0.35, 0.12, 1.0)
	gold_material.metallic = 0.78
	gold_material.roughness = 0.29
	var cloth_material := StandardMaterial3D.new()
	cloth_material.albedo_color = Color(0.26, 0.035, 0.095, 1.0)
	cloth_material.roughness = 0.92
	var eye_material := StandardMaterial3D.new()
	eye_material.albedo_color = Color(0.95, 0.08, 0.22, 1.0)
	eye_material.emission_enabled = true
	eye_material.emission = Color(0.9, 0.015, 0.12)
	eye_material.emission_energy_multiplier = 2.0
	var rune_material := StandardMaterial3D.new()
	rune_material.albedo_color = Color(0.28, 0.08, 0.76, 1.0)
	rune_material.emission_enabled = true
	rune_material.emission = Color(0.26, 0.06, 0.9)
	rune_material.emission_energy_multiplier = 1.15
	var chest := MeshInstance3D.new()
	chest.name = "BeemoMuscularChest"
	var chest_mesh := SphereMesh.new()
	chest_mesh.radius = 0.54
	chest_mesh.height = 1.05
	chest.mesh = chest_mesh
	chest.position = Vector3(0.0, 0.18, -0.22)
	chest.scale = Vector3(1.22, 0.86, 0.66)
	chest.material_override = arm_material
	body.add_child(chest)
	for side_index in range(2):
		var side: float = -1.0 if side_index == 0 else 1.0
		var pectoral := MeshInstance3D.new()
		pectoral.name = "BeemoPectoral"
		var pectoral_mesh := SphereMesh.new()
		pectoral_mesh.radius = 0.31
		pectoral_mesh.height = 0.52
		pectoral.mesh = pectoral_mesh
		pectoral.position = Vector3(side * 0.24, 0.31, -0.46)
		pectoral.scale = Vector3(1.18, 0.8, 0.62)
		pectoral.material_override = arm_material
		body.add_child(pectoral)
	for row in range(3):
		for side_index in range(2):
			var side: float = -1.0 if side_index == 0 else 1.0
			var abdominal := MeshInstance3D.new()
			abdominal.name = "BeemoAbdominalPlate_%d_%s" % [row, str(side)]
			var abdominal_mesh := SphereMesh.new()
			abdominal_mesh.radius = 0.14
			abdominal_mesh.height = 0.19
			abdominal.mesh = abdominal_mesh
			abdominal.position = Vector3(side * 0.12, -0.02 - float(row) * 0.16, -0.405)
			abdominal.scale = Vector3(0.9, 0.82, 0.46)
			abdominal.material_override = arm_material
			body.add_child(abdominal)
	# A bright chest rune makes the boss's identity and magic readable from the
	# pulled-back mobile camera.
	_add_body_box("BeemoChestRune", Vector3(0.12, 0.48, 0.055), Vector3(0.0, 0.16, -0.51), rune_material)
	_add_body_box("BeemoRuneCrossbar", Vector3(0.32, 0.075, 0.06), Vector3(0.0, 0.19, -0.54), rune_material)
	var skull := MeshInstance3D.new()
	skull.name = "BeemoSkull"
	var skull_mesh := SphereMesh.new()
	skull_mesh.radius = 0.36
	skull_mesh.height = 0.72
	skull.mesh = skull_mesh
	skull.position = Vector3(0.0, 0.76, -0.20)
	skull.scale = Vector3(1.0, 1.1, 0.9)
	skull.material_override = arm_material
	body.add_child(skull)
	var jaw := MeshInstance3D.new()
	jaw.name = "BeemoAngularJaw"
	var jaw_mesh := SphereMesh.new()
	jaw_mesh.radius = 0.23
	jaw_mesh.height = 0.3
	jaw.mesh = jaw_mesh
	jaw.position = Vector3(0.0, 0.58, -0.44)
	jaw.scale = Vector3(1.05, 0.72, 0.62)
	jaw.material_override = claw_material
	body.add_child(jaw)
	for side_index in range(2):
		var side: float = -1.0 if side_index == 0 else 1.0
		var brow := MeshInstance3D.new()
		brow.name = "BeemoAngryBrow"
		var brow_mesh := BoxMesh.new()
		brow_mesh.size = Vector3(0.22, 0.075, 0.13)
		brow.mesh = brow_mesh
		brow.position = Vector3(side * 0.14, 0.91, -0.535)
		brow.rotation.z = side * 0.25
		brow.material_override = claw_material
		body.add_child(brow)
		var fang := MeshInstance3D.new()
		fang.name = "BeemoFang"
		var fang_mesh := CylinderMesh.new()
		fang_mesh.top_radius = 0.0
		fang_mesh.bottom_radius = 0.035
		fang_mesh.height = 0.16
		fang_mesh.radial_segments = 7
		fang.mesh = fang_mesh
		fang.position = Vector3(side * 0.105, 0.55, -0.55)
		fang.rotation.x = PI
		var fang_material := StandardMaterial3D.new()
		fang_material.albedo_color = Color(0.86, 0.78, 0.62, 1.0)
		fang_material.roughness = 0.42
		fang.material_override = fang_material
		body.add_child(fang)
	# Swept, segmented horns curve out and then back toward the skull.
	for side_index in range(2):
		var side: float = -1.0 if side_index == 0 else 1.0
		_add_beemo_tapered_segment("CurvedHornOuter_%s" % str(side), Vector3(side * 0.2, 1.0, -0.11), Vector3(side * 0.42, 1.36, -0.06), 0.17, 0.125, horn_material)
		_add_beemo_tapered_segment("CurvedHornSweep_%s" % str(side), Vector3(side * 0.42, 1.36, -0.06), Vector3(side * 0.76, 1.44, -0.015), 0.125, 0.075, horn_material)
		_add_beemo_tapered_segment("CurvedHornTip_%s" % str(side), Vector3(side * 0.76, 1.44, -0.015), Vector3(side * 0.84, 1.12, -0.08), 0.075, 0.004, horn_material)
	_add_beemo_arm("UpperLeftArm", -0.47, 0.38, -0.02, -0.38, arm_material, claw_material)
	_add_beemo_arm("UpperRightArm", 0.47, 0.38, -0.02, 0.38, arm_material, claw_material)
	_add_beemo_arm("LowerLeftArm", -0.4, -0.16, 0.05, -0.18, arm_material, claw_material)
	_add_beemo_arm("LowerRightArm", 0.4, -0.16, 0.05, 0.18, arm_material, claw_material)
	for side_index in range(2):
		var side: float = -1.0 if side_index == 0 else 1.0
		var shoulder := MeshInstance3D.new()
		shoulder.name = "BeemoShoulder"
		var shoulder_mesh := SphereMesh.new()
		shoulder_mesh.radius = 0.28
		shoulder_mesh.height = 0.56
		shoulder.mesh = shoulder_mesh
		shoulder.position = Vector3(side * 0.48, 0.36, -0.02)
		shoulder.scale = Vector3(1.0, 0.88, 0.9)
		shoulder.material_override = arm_material
		body.add_child(shoulder)
		var pauldron := MeshInstance3D.new()
		pauldron.name = "BeemoSpikedPauldron"
		var pauldron_mesh := SphereMesh.new()
		pauldron_mesh.radius = 0.34
		pauldron_mesh.height = 0.55
		pauldron.mesh = pauldron_mesh
		pauldron.position = Vector3(side * 0.54, 0.4, -0.13)
		pauldron.scale = Vector3(1.05, 0.8, 0.9)
		pauldron.material_override = armor_material
		body.add_child(pauldron)
		for spike_index in range(3):
			var spike := MeshInstance3D.new()
			spike.name = "BeemoShoulderSpike_%s_%d" % [str(side), spike_index]
			var spike_mesh := CylinderMesh.new()
			spike_mesh.top_radius = 0.0
			spike_mesh.bottom_radius = 0.095 if spike_index == 1 else 0.07
			spike_mesh.height = 0.48 if spike_index == 1 else 0.34
			spike_mesh.radial_segments = 7
			spike.mesh = spike_mesh
			spike.position = Vector3(side * (0.48 + float(spike_index - 1) * 0.19), 0.7 + (0.08 if spike_index == 1 else 0.0), 0.02)
			spike.rotation.z = -side * 0.42
			spike.rotation.x = 0.28
			spike.material_override = gold_material if spike_index == 1 else horn_material
			body.add_child(spike)
		var greave := MeshInstance3D.new()
		greave.name = "BeemoLegGreave"
		var greave_mesh := SphereMesh.new()
		greave_mesh.radius = 0.24
		greave_mesh.height = 0.42
		greave.mesh = greave_mesh
		greave.position = Vector3(side * 0.22, -0.74, -0.12)
		greave.scale = Vector3(0.72, 1.0, 0.72)
		greave.material_override = armor_material
		body.add_child(greave)
		var boot := MeshInstance3D.new()
		boot.name = "BeemoClovenFoot"
		var boot_mesh := SphereMesh.new()
		boot_mesh.radius = 0.23
		boot_mesh.height = 0.34
		boot.mesh = boot_mesh
		boot.position = Vector3(side * 0.22, -1.0, -0.12)
		boot.scale = Vector3(1.05, 0.56, 1.35)
		boot.material_override = claw_material
		body.add_child(boot)
		var loin_flap := MeshInstance3D.new()
		loin_flap.name = "BeemoTornWarcloth_%s" % str(side)
		var flap_mesh := CylinderMesh.new()
		flap_mesh.top_radius = 0.12
		flap_mesh.bottom_radius = 0.26
		flap_mesh.height = 0.78
		flap_mesh.radial_segments = 5
		loin_flap.mesh = flap_mesh
		loin_flap.position = Vector3(side * 0.22, -0.68, -0.28)
		loin_flap.rotation.z = side * -0.12
		loin_flap.material_override = cloth_material
		body.add_child(loin_flap)
		var eye := MeshInstance3D.new()
		var eye_mesh := SphereMesh.new()
		eye_mesh.radius = 0.055
		eye_mesh.height = 0.11
		eye.mesh = eye_mesh
		eye.position = Vector3(side * 0.13, 0.82, -0.53)
		eye.material_override = eye_material
		body.add_child(eye)
		var magic_orb := MeshInstance3D.new()
		magic_orb.name = "BeemoMagicOrb"
		var orb_mesh := SphereMesh.new()
		orb_mesh.radius = 0.17
		orb_mesh.height = 0.34
		magic_orb.mesh = orb_mesh
		magic_orb.position = Vector3(side * 1.54, 0.47, -0.1)
		var orb_material := StandardMaterial3D.new()
		orb_material.albedo_color = Color(0.28, 0.08, 0.76, 1.0) if side < 0.0 else Color(0.06, 0.36, 0.95, 1.0)
		orb_material.emission_enabled = true
		orb_material.emission = orb_material.albedo_color
		orb_material.emission_energy_multiplier = 2.2
		magic_orb.material_override = orb_material
		body.add_child(magic_orb)
		beemo_magic_orbs.append(magic_orb)
		var aura_ring := MeshInstance3D.new()
		aura_ring.name = "BeemoFireHalo"
		var aura_mesh := TorusMesh.new()
		aura_mesh.inner_radius = 0.2
		aura_mesh.outer_radius = 0.24
		aura_mesh.rings = 24
		aura_mesh.ring_segments = 8
		aura_ring.mesh = aura_mesh
		aura_ring.position = magic_orb.position
		aura_ring.rotation.x = PI * 0.5
		aura_ring.material_override = orb_material
		body.add_child(aura_ring)
		beemo_magic_rings.append(aura_ring)
		var magic_light := OmniLight3D.new()
		magic_light.name = "BeemoHandFireLight"
		magic_light.position = magic_orb.position
		magic_light.light_color = orb_material.albedo_color
		magic_light.light_energy = 1.6
		magic_light.omni_range = 4.2
		body.add_child(magic_light)
	# Dark waist armor and segmented back plates break up the single-cylinder look.
	var belt := MeshInstance3D.new()
	belt.name = "BeemoForgedWaistBelt"
	var belt_mesh := CylinderMesh.new()
	belt_mesh.top_radius = 0.42
	belt_mesh.bottom_radius = 0.5
	belt_mesh.height = 0.22
	belt_mesh.radial_segments = 12
	belt.mesh = belt_mesh
	belt.position = Vector3(0.0, -0.47, 0.0)
	belt.material_override = gold_material
	body.add_child(belt)
	var belt_clasp := MeshInstance3D.new()
	belt_clasp.name = "BeemoBeltClasp"
	var clasp_mesh := BoxMesh.new()
	clasp_mesh.size = Vector3(0.28, 0.2, 0.12)
	belt_clasp.mesh = clasp_mesh
	belt_clasp.position = Vector3(0.0, -0.47, -0.47)
	belt_clasp.material_override = rune_material
	body.add_child(belt_clasp)
	for spike_index in range(5):
		var back_spike := MeshInstance3D.new()
		back_spike.name = "BeemoBackSpine_%d" % spike_index
		var back_spike_mesh := CylinderMesh.new()
		back_spike_mesh.top_radius = 0.0
		back_spike_mesh.bottom_radius = 0.085
		back_spike_mesh.height = 0.42
		back_spike_mesh.radial_segments = 7
		back_spike.mesh = back_spike_mesh
		back_spike.position = Vector3(0.0, 0.38 - float(spike_index) * 0.22, 0.46)
		back_spike.rotation.x = PI * 0.42
		back_spike.material_override = horn_material
		body.add_child(back_spike)

func _add_beemo_arm(part_name: String, x: float, y: float, z: float, angle: float, arm_material: StandardMaterial3D, claw_material: StandardMaterial3D) -> void:
	var pivot := Node3D.new()
	pivot.name = part_name + "Pivot"
	pivot.position = Vector3(x, y, z)
	pivot.rotation.z = angle
	body.add_child(pivot)
	beemo_arm_pivots.append(pivot)
	beemo_arm_rest_angles.append(angle)
	var side := signf(x)
	var arm_length := 0.82 if y > 0.0 else 0.64
	var elbow := Vector3(side * arm_length * 0.48, -0.1, 0.0)
	var wrist := Vector3(side * arm_length, -0.22 if y > 0.0 else -0.31, -0.035)
	_add_beemo_capsule_between(pivot, part_name + "UpperBicep", Vector3.ZERO, elbow, 0.205 if y > 0.0 else 0.17, arm_material)
	_add_beemo_capsule_between(pivot, part_name + "Forearm", elbow, wrist, 0.165 if y > 0.0 else 0.14, arm_material)
	var elbow_joint := MeshInstance3D.new()
	elbow_joint.name = part_name + "ElbowJoint"
	var joint_mesh := SphereMesh.new()
	joint_mesh.radius = 0.19
	joint_mesh.height = 0.3
	elbow_joint.mesh = joint_mesh
	elbow_joint.position = elbow
	elbow_joint.scale = Vector3(1.0, 0.88, 0.86)
	elbow_joint.material_override = arm_material
	pivot.add_child(elbow_joint)
	var bracer := MeshInstance3D.new()
	bracer.name = part_name + "SpikedBracer"
	var bracer_mesh := SphereMesh.new()
	bracer_mesh.radius = 0.185
	bracer_mesh.height = 0.3
	bracer.mesh = bracer_mesh
	bracer.position = wrist - Vector3(side * 0.12, 0.025, 0.0)
	bracer.scale = Vector3(0.85, 0.62, 1.05)
	bracer.material_override = _make_beemo_armor_material()
	pivot.add_child(bracer)
	var palm := MeshInstance3D.new()
	palm.name = part_name + "ClawedPalm"
	var palm_mesh := SphereMesh.new()
	palm_mesh.radius = 0.17
	palm_mesh.height = 0.3
	palm.mesh = palm_mesh
	palm.position = wrist + Vector3(side * 0.13, -0.01, -0.025)
	palm.scale = Vector3(1.05, 0.8, 0.68)
	palm.material_override = claw_material
	pivot.add_child(palm)
	for finger_index in range(4):
		var finger_offset := (float(finger_index) - 1.5) * 0.073
		var finger_start := palm.position + Vector3(side * 0.08, finger_offset, -0.015)
		var finger_end := finger_start + Vector3(side * (0.23 if finger_index == 0 or finger_index == 3 else 0.29), -0.095, -0.025)
		_add_beemo_tapered_segment(part_name + "Claw%d" % finger_index, finger_start, finger_end, 0.045, 0.004, claw_material, pivot)
	var thumb_end := palm.position + Vector3(-side * 0.1, -0.17, -0.02)
	_add_beemo_tapered_segment(part_name + "ThumbClaw", palm.position + Vector3(-side * 0.03, -0.04, 0.0), thumb_end, 0.055, 0.006, claw_material, pivot)

func _add_beemo_capsule_between(parent: Node3D, part_name: String, start: Vector3, finish: Vector3, radius: float, material: StandardMaterial3D) -> MeshInstance3D:
	var segment := MeshInstance3D.new()
	segment.name = part_name
	var mesh := CapsuleMesh.new()
	var direction := finish - start
	mesh.radius = radius
	mesh.height = direction.length() + radius * 1.7
	segment.mesh = mesh
	segment.position = (start + finish) * 0.5
	if direction.length_squared() > 0.0001:
		segment.quaternion = Quaternion(Vector3.UP, direction.normalized())
	segment.material_override = material
	parent.add_child(segment)
	return segment

func _add_beemo_tapered_segment(part_name: String, start: Vector3, finish: Vector3, base_radius: float, tip_radius: float, material: StandardMaterial3D, target_parent: Node3D = null) -> MeshInstance3D:
	var segment := MeshInstance3D.new()
	segment.name = part_name
	var mesh := CylinderMesh.new()
	mesh.bottom_radius = base_radius
	mesh.top_radius = tip_radius
	mesh.height = start.distance_to(finish)
	mesh.radial_segments = 8
	segment.mesh = mesh
	segment.position = (start + finish) * 0.5
	var direction := finish - start
	if direction.length_squared() > 0.0001:
		segment.quaternion = Quaternion(Vector3.UP, direction.normalized())
	segment.material_override = material
	var parent := body if target_parent == null else target_parent
	parent.add_child(segment)
	return segment

func _make_beemo_armor_material() -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = Color(0.22, 0.16, 0.21, 1.0)
	material.metallic = 0.72
	material.roughness = 0.36
	return material

func _build_bow() -> void:
	var bow_material := StandardMaterial3D.new()
	bow_material.albedo_color = Color(0.35, 0.22, 0.1, 1.0)
	var grip := MeshInstance3D.new()
	grip.name = "BowGrip"
	var grip_mesh := BoxMesh.new()
	grip_mesh.size = Vector3(0.08, 0.72, 0.08)
	grip.mesh = grip_mesh
	grip.position = Vector3(-0.42, 0.12, -0.04)
	grip.material_override = bow_material
	body.add_child(grip)
	var bowstring := MeshInstance3D.new()
	bowstring.name = "BowString"
	var string_mesh := BoxMesh.new()
	string_mesh.size = Vector3(0.035, 0.62, 0.035)
	bowstring.mesh = string_mesh
	bowstring.position = Vector3(-0.34, 0.12, -0.04)
	var string_material := StandardMaterial3D.new()
	string_material.albedo_color = Color(0.78, 0.76, 0.68, 1.0)
	bowstring.material_override = string_material
	body.add_child(bowstring)

func _build_captain_armor() -> void:
	var armor_material := StandardMaterial3D.new()
	armor_material.albedo_color = Color(0.075, 0.075, 0.09, 1.0)
	armor_material.metallic = 0.35
	var trim_material := StandardMaterial3D.new()
	trim_material.albedo_color = Color(0.9, 0.55, 0.12, 1.0)
	_add_body_box("CaptainChestPlate", Vector3(0.5, 0.58, 0.11), Vector3(0.0, 0.12, -0.31), armor_material)
	_add_body_box("CaptainLeftPauldron", Vector3(0.34, 0.24, 0.32), Vector3(-0.38, 0.34, 0.0), trim_material)
	_add_body_box("CaptainRightPauldron", Vector3(0.34, 0.24, 0.32), Vector3(0.38, 0.34, 0.0), trim_material)
	_add_body_box("CaptainCrest", Vector3(0.42, 0.12, 0.14), Vector3(0.0, 0.72, -0.02), trim_material)

func _add_body_box(part_name: String, part_size: Vector3, part_position: Vector3, material: StandardMaterial3D) -> void:
	var part := MeshInstance3D.new()
	part.name = part_name
	var mesh := BoxMesh.new()
	mesh.size = part_size
	part.mesh = mesh
	part.position = part_position
	part.material_override = material
	body.add_child(part)

func _create_captain_warning() -> void:
	attack_warning = Node3D.new()
	attack_warning.name = "HeavyStrikeWarning"
	attack_warning.position.y = -0.87
	attack_warning.hide()
	add_child(attack_warning)
	var warning_material := StandardMaterial3D.new()
	warning_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	warning_material.albedo_color = Color(1.0, 0.08, 0.025, 0.82)
	warning_material.emission_enabled = true
	warning_material.emission = Color(0.9, 0.035, 0.01, 1.0)
	warning_material.emission_energy_multiplier = 1.2
	_add_warning_bar("WarningFront", Vector3(5.2, 0.035, 0.07), Vector3(0.0, 0.0, -2.6), warning_material)
	_add_warning_bar("WarningBack", Vector3(5.2, 0.035, 0.07), Vector3(0.0, 0.0, 2.6), warning_material)
	_add_warning_bar("WarningLeft", Vector3(0.07, 0.035, 5.2), Vector3(-2.6, 0.0, 0.0), warning_material)
	_add_warning_bar("WarningRight", Vector3(0.07, 0.035, 5.2), Vector3(2.6, 0.0, 0.0), warning_material)

func _add_warning_bar(bar_name: String, bar_size: Vector3, bar_position: Vector3, material: StandardMaterial3D) -> void:
	var bar := MeshInstance3D.new()
	bar.name = bar_name
	var mesh := BoxMesh.new()
	mesh.size = bar_size
	bar.mesh = mesh
	bar.position = bar_position
	bar.material_override = material
	attack_warning.add_child(bar)

func take_damage(amount: int, source_position: Vector3 = Vector3.ZERO) -> void:
	if is_dead:
		return
	health = maxi(health - amount, 0)
	if raider_type == "captain" and health <= int(max_health * 0.5):
		move_speed = 2.2
		attack_damage = 24
	elif raider_type == "beemo" and health <= int(max_health * 0.5):
		move_speed = 1.8
		attack_damage = 28
		if enemy_material != null:
			enemy_material.emission_enabled = true
			enemy_material.emission = Color(0.28, 0.035, 0.72)
			enemy_material.emission_energy_multiplier = 1.35
	if is_instance_valid(health_display):
		var health_title := "BEEMO" if raider_type == "beemo" else ("CAPTAIN" if raider_type == "captain" else "HP")
		health_display.text = "%s  %d / %d" % [health_title, health, max_health]
	if raider_type == "beemo":
		_update_boss_hud()
	_spawn_hit_sparks()
	_show_damage_number(amount)
	if source_position != Vector3.ZERO:
		var away_from_attacker := global_position - source_position
		away_from_attacker.y = 0.0
		if away_from_attacker.length_squared() > 0.001:
			knockback_velocity = away_from_attacker.normalized() * 5.0
	if enemy_material != null:
		enemy_material.albedo_color = Color(1.0, 0.84, 0.28, 1.0)
		hit_flash_timer = HIT_FLASH_DURATION
	if health == 0:
		if raider_type == "captain" or raider_type == "beemo":
			_surrender()
		else:
			_die()

func _spawn_hit_sparks() -> void:
	var sparks := CPUParticles3D.new()
	sparks.name = "BossHitSparks"
	sparks.amount = 10 if raider_type == "beemo" else 7
	sparks.lifetime = 0.34
	sparks.one_shot = true
	sparks.explosiveness = 0.95
	sparks.direction = Vector3(0.0, 0.45, -1.0)
	sparks.spread = 150.0
	sparks.gravity = Vector3(0.0, -2.2, 0.0)
	sparks.initial_velocity_min = 1.1
	sparks.initial_velocity_max = 3.0
	sparks.scale_amount_min = 0.045
	sparks.scale_amount_max = 0.11
	var spark_color := Color(0.42, 0.22, 1.0, 1.0) if raider_type == "beemo" else Color(1.0, 0.72, 0.26, 1.0)
	sparks.color = spark_color
	var spark_mesh := SphereMesh.new()
	spark_mesh.radius = 0.07
	spark_mesh.height = 0.14
	var spark_material := StandardMaterial3D.new()
	spark_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	spark_material.albedo_color = spark_color
	spark_material.emission_enabled = true
	spark_material.emission = spark_color
	spark_material.emission_energy_multiplier = 1.8
	spark_mesh.material = spark_material
	sparks.mesh = spark_mesh
	get_tree().current_scene.add_child(sparks)
	sparks.global_position = global_position + Vector3(0.0, 0.95, 0.0)
	get_tree().create_timer(0.7).timeout.connect(sparks.queue_free)

func _surrender() -> void:
	is_dead = true
	is_captain_winding_up = false
	beemo_winding_up = false
	attack_windup_timer = 0.0
	remove_from_group("enemies")
	_grant_experience()
	attack_timer = 0.0
	velocity = Vector3.ZERO
	if is_instance_valid(attack_warning):
		attack_warning.hide()
	if is_instance_valid(beemo_warning):
		beemo_warning.queue_free()
	if is_instance_valid(boss_hud):
		boss_hud.queue_free()
	collision_shape.set_deferred("disabled", true)
	if is_instance_valid(health_display):
		health_display.text = "BEEMO DEFEATED" if raider_type == "beemo" else "CAPTAIN DEFEATED"
	var tween := create_tween()
	tween.tween_property(body, "rotation:z", -0.48, 0.3)
	tween.parallel().tween_property(body, "position:y", -0.18, 0.3)
	tween.tween_callback(queue_free)

func _create_health_display() -> void:
	health_display = Label3D.new()
	health_display.name = "HealthDisplay"
	health_display.position = Vector3(0.0, 1.25, 0.0)
	health_display.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	health_display.font_size = 48
	health_display.pixel_size = 0.004
	health_display.outline_size = 10
	health_display.outline_modulate = Color(0.02, 0.02, 0.03, 1.0)
	health_display.modulate = Color(1.0, 0.94, 0.83, 1.0)
	if raider_type == "beemo":
		health_display.text = "BEEMO  %d / %d" % [health, max_health]
	elif raider_type == "captain":
		health_display.text = "CAPTAIN  %d / %d" % [health, max_health]
	else:
		health_display.text = "HP  %d / %d" % [health, max_health]
	add_child(health_display)

func _show_damage_number(amount: int) -> void:
	var popup := Label3D.new()
	popup.text = "-%d" % amount
	popup.position = Vector3(randf_range(-0.16, 0.16), 1.65, 0.0)
	popup.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	popup.font_size = 56
	popup.pixel_size = 0.004
	popup.outline_size = 12
	popup.outline_modulate = Color(0.08, 0.015, 0.01, 1.0)
	popup.modulate = Color(1.0, 0.34, 0.18, 1.0)
	add_child(popup)
	var tween := create_tween()
	tween.tween_property(popup, "position", popup.position + Vector3(0.0, 0.75, 0.0), 0.65)
	tween.parallel().tween_property(popup, "modulate:a", 0.0, 0.65)
	tween.tween_callback(popup.queue_free)

func _die() -> void:
	is_dead = true
	remove_from_group("enemies")
	_grant_experience()
	attack_timer = ATTACK_INTERVAL
	velocity = Vector3.ZERO
	collision_shape.set_deferred("disabled", true)
	if is_instance_valid(beemo_warning):
		beemo_warning.queue_free()
	if is_instance_valid(boss_hud):
		boss_hud.queue_free()
	var tween := create_tween().set_parallel(true)
	tween.tween_property(body, "scale", Vector3(0.02, 0.02, 0.02), 0.32)
	tween.tween_property(body, "rotation:z", -1.1, 0.32)
	tween.tween_property(health_display, "modulate:a", 0.0, 0.18)
	tween.chain().tween_callback(queue_free)

func _grant_experience() -> void:
	if not is_instance_valid(player):
		return
	var reward := 35 + wave_level * 15
	if raider_type == "archer":
		reward += 10
	elif raider_type == "captain":
		reward = 180
	elif raider_type == "beemo":
		reward = 500
	player.call("gain_experience", reward)
	for companion in get_tree().get_nodes_in_group("companions"):
		if is_instance_valid(companion) and companion.has_method("gain_experience"):
			companion.call("gain_experience", reward)
