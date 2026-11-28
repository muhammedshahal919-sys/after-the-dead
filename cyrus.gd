extends CharacterBody3D

const WALK_SPEED = 5.0
const RUN_SPEED = 8.0
const JUMP_VELOCITY = 5.0
const GRAVITY = 9.8
const TURN_SPEED = 12.0
const ATTACK_RANGE = 3.5
const ATTACK_COOLDOWN = 0.45
const SWING_DURATION = 0.42
const DODGE_SPEED = 12.0
const DODGE_DURATION = 0.32
const DODGE_COOLDOWN = 1.0
const LOOK_SENSITIVITY = 0.006
const SKILL_COOLDOWN := 8.0

var health: int = 100
var max_health: int = 100
var level := 1
var experience := 0
var experience_to_next := 100
var unspent_level_choices := 0
var attack_damage := 15
var skill_damage_bonus := 0
var blue_magic_unlocked := false
var move_speed_bonus := 0.0
var attack_timer := 0.0
var swing_timer := 0.0
var attack_applied := false
var dodge_timer := 0.0
var dodge_cooldown := 0.0
var skill_cooldown := 0.0
var magic_cooldown := 0.0
var damage_reaction_timer := 0.0
var hud_timer := 0.0
var last_move_direction := Vector3(0.0, 0.0, -1.0)
var dodge_direction := Vector3(0.0, 0.0, -1.0)
var sword_pivot: Node3D
var sword_combo_step := 0
var active_sword_combo_step := 0
var locomotion_time := 0.0
var left_leg: MeshInstance3D
var right_leg: MeshInstance3D
var left_arm: MeshInstance3D
var right_arm: MeshInstance3D
var torso_mesh: MeshInstance3D
var head_mesh: MeshInstance3D
var character_animation: AnimationPlayer
var character_skeleton: Skeleton3D
var sword_rest_rotation := Vector3.ZERO
var idle_animation_name := ""
var run_animation_name := ""
var sword_attack_animation_name := ""
var damage_flash: ColorRect
var damage_flash_tween: Tween
var rigged_character_loaded := false
var external_character_loaded := false
var victory_shown := false
var game_won := false
var defeat_shown := false
var display_name := "Traveler"

@onready var camera: Camera3D = $SpringArm3D/Camera3D
@onready var spring_arm: SpringArm3D = $SpringArm3D
@onready var body: Node3D = $Body
@onready var status_label: Label = get_node_or_null("../HUD/StatusLabel") as Label
@onready var health_bar: ProgressBar = get_node_or_null("../HUD/HealthBar") as ProgressBar
@onready var level_label: Label = get_node_or_null("../HUD/LevelLabel") as Label
@onready var story_label: Label = get_node_or_null("../HUD/StoryLabel") as Label
@onready var touch_controls = get_node_or_null("../HUD/TouchControls")
@onready var game_manager: Node = get_node_or_null("../GameManager")

func _ready() -> void:
	add_to_group("player")
	_create_character_model()
	if not rigged_character_loaded or external_character_loaded:
		_create_sword()
	_setup_health_bar()
	_create_damage_flash()
	call_deferred("_update_status")

func _input(event: InputEvent) -> void:
	if game_won:
		return
	if is_instance_valid(game_manager) and game_manager.get("game_started") != true:
		return
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_J:
			_try_attack()
		elif event.keycode == KEY_K:
			_try_dodge()
		elif event.keycode == KEY_L:
			_try_skill()
		elif event.keycode == KEY_O:
			_try_blue_magic()

func _physics_process(delta: float) -> void:
	if is_instance_valid(game_manager) and game_manager.get("game_started") != true:
		return
	attack_timer = maxf(attack_timer - delta, 0.0)
	swing_timer = maxf(swing_timer - delta, 0.0)
	if swing_timer > 0.0 and not attack_applied and 1.0 - swing_timer / SWING_DURATION >= 0.34:
		_perform_attack()
		attack_applied = true
	dodge_timer = maxf(dodge_timer - delta, 0.0)
	damage_reaction_timer = maxf(damage_reaction_timer - delta, 0.0)
	dodge_cooldown = maxf(dodge_cooldown - delta, 0.0)
	skill_cooldown = maxf(skill_cooldown - delta, 0.0)
	magic_cooldown = maxf(magic_cooldown - delta, 0.0)
	hud_timer -= delta
	if hud_timer <= 0.0:
		_update_status()
		hud_timer = 0.15
	if game_won:
		return

	var touch_dodge_requested := false
	if is_instance_valid(touch_controls):
		var look_delta: Vector2 = touch_controls.consume_look_delta()
		spring_arm.rotation.y = wrapf(spring_arm.rotation.y - look_delta.x * LOOK_SENSITIVITY, -PI, PI)
		spring_arm.rotation.x = clampf(spring_arm.rotation.x - look_delta.y * LOOK_SENSITIVITY, deg_to_rad(-10.0), deg_to_rad(55.0))
		if touch_controls.consume_attack():
			_try_attack()
		if touch_controls.consume_skill():
			_try_skill()
		if touch_controls.consume_magic():
			_try_blue_magic()
		touch_dodge_requested = touch_controls.consume_dodge()

	if not is_on_floor():
		velocity.y -= GRAVITY * delta

	if Input.is_key_pressed(KEY_SPACE) and is_on_floor():
		velocity.y = JUMP_VELOCITY

	# WASD and the on-screen joystick use the same direction values.
	var input_dir := Vector2.ZERO
	if is_instance_valid(touch_controls):
		input_dir = touch_controls.get_move_vector()
	if Input.is_key_pressed(KEY_A):
		input_dir.x -= 1.0
	if Input.is_key_pressed(KEY_D):
		input_dir.x += 1.0
	if Input.is_key_pressed(KEY_W):
		input_dir.y -= 1.0
	if Input.is_key_pressed(KEY_S):
		input_dir.y += 1.0
	input_dir = input_dir.limit_length(1.0)

	var camera_forward := -camera.global_basis.z
	camera_forward.y = 0.0
	camera_forward = camera_forward.normalized()

	var camera_right := camera.global_basis.x
	camera_right.y = 0.0
	camera_right = camera_right.normalized()

	var direction := camera_right * input_dir.x + camera_forward * -input_dir.y
	if direction.length_squared() > 0.0:
		direction = direction.normalized()
		last_move_direction = direction
		var target_yaw := atan2(-direction.x, -direction.z)
		body.rotation.y = lerp_angle(body.rotation.y, target_yaw, minf(TURN_SPEED * delta, 1.0))

	if touch_dodge_requested:
		_try_dodge()
	_update_locomotion(delta, direction.length_squared() > 0.01)

	if dodge_timer > 0.0:
		velocity.x = dodge_direction.x * DODGE_SPEED
		velocity.z = dodge_direction.z * DODGE_SPEED
	else:
		var speed := RUN_SPEED if Input.is_key_pressed(KEY_SHIFT) else WALK_SPEED
		speed += move_speed_bonus
		velocity.x = direction.x * speed
		velocity.z = direction.z * speed

	move_and_slide()
	_update_sword_swing()

func _create_character_model() -> void:
	# A VRoid export can be dropped into assets/vroid/ as a GLB. Keep the
	# current animated hero as a fallback until that export is available.
	var model_path := "res://assets/vroid/mc_character.glb"
	if not ResourceLoader.exists(model_path):
		model_path = "res://assets/mc_character.glb"
	var model_resource := load(model_path)
	if model_resource is PackedScene:
		var model := (model_resource as PackedScene).instantiate() as Node3D
		if is_instance_valid(model):
			model.name = "StartingHero"
			model.position = Vector3.ZERO if model_path == "res://assets/vroid/mc_character.glb" else Vector3(0.0, -0.9, 0.0)
			# The Blender/glTF character's face points along local +Z; the controller
			# moves and aims along local -Z, so turn the model around to match it.
			model.rotation.y = PI
			model.scale = Vector3.ONE
			body.add_child(model)
			character_skeleton = model.find_child("Skeleton3D", true, false) as Skeleton3D
			external_character_loaded = model_path == "res://assets/vroid/mc_character.glb"
			character_animation = model.find_child("AnimationPlayer", true, false) as AnimationPlayer
			if is_instance_valid(character_animation):
				idle_animation_name = _find_animation_name("Idle")
				run_animation_name = _find_animation_name("Run")
				sword_attack_animation_name = _find_animation_name("SwordAttack")
				rigged_character_loaded = not idle_animation_name.is_empty() and not run_animation_name.is_empty() and not sword_attack_animation_name.is_empty()
			if rigged_character_loaded:
				character_animation.get_animation(idle_animation_name).loop_mode = Animation.LOOP_LINEAR
				character_animation.get_animation(run_animation_name).loop_mode = Animation.LOOP_LINEAR
				character_animation.play(idle_animation_name)
				return
			if external_character_loaded:
				# VRoid exports are normally models without game animations. Keep
				# the detailed model visible; the controller still supplies movement.
				external_character_loaded = true
				return
			model.queue_free()

	var outfit := _make_material(Color(0.055, 0.06, 0.085, 1.0))
	var dark_trim := _make_material(Color(0.025, 0.028, 0.04, 1.0))
	var white_cloth := _make_material(Color(0.88, 0.89, 0.94, 1.0))
	var silver := _make_material(Color(0.62, 0.66, 0.72, 1.0), 0.35, 0.35)
	var skin := _make_material(Color(0.86, 0.63, 0.48, 1.0))
	var hair := _make_material(Color(0.07, 0.045, 0.035, 1.0))
	var golden_eyes := _make_material(Color(0.9, 0.68, 0.25, 1.0), 0.1, 0.28)

	# The shared starting hero wears a dark school jacket, white shirt, and trousers.
	left_leg = _add_capsule("LeftLeg", 0.12, 0.72, Vector3(-0.15, -0.47, 0.0), dark_trim)
	right_leg = _add_capsule("RightLeg", 0.12, 0.72, Vector3(0.15, -0.47, 0.0), dark_trim)
	_add_box("LeftSneaker", Vector3(0.25, 0.14, 0.34), Vector3(-0.15, -0.82, -0.05), white_cloth)
	_add_box("RightSneaker", Vector3(0.25, 0.14, 0.34), Vector3(0.15, -0.82, -0.05), white_cloth)
	torso_mesh = _add_capsule("SchoolJacket", 0.27, 0.76, Vector3(0.0, 0.03, 0.0), outfit)
	_add_box("WhiteShirt", Vector3(0.25, 0.56, 0.055), Vector3(0.0, 0.02, -0.245), white_cloth)
	_add_box("JacketLeftPanel", Vector3(0.12, 0.61, 0.075), Vector3(-0.16, 0.02, -0.245), outfit)
	_add_box("JacketRightPanel", Vector3(0.12, 0.61, 0.075), Vector3(0.16, 0.02, -0.245), outfit)
	var left_collar_stripe := _add_box("CollarLeftStripe", Vector3(0.055, 0.18, 0.025), Vector3(-0.1, 0.34, -0.286), white_cloth)
	left_collar_stripe.rotation.z = -0.38
	var right_collar_stripe := _add_box("CollarRightStripe", Vector3(0.055, 0.18, 0.025), Vector3(0.1, 0.34, -0.286), white_cloth)
	right_collar_stripe.rotation.z = 0.38
	_add_sphere("JacketButtonTop", 0.026, Vector3(-0.16, 0.25, -0.29), silver)
	_add_sphere("JacketButtonBottom", 0.026, Vector3(-0.16, -0.04, -0.29), silver)

	# Sleeves, gloves, neck, and head.
	left_arm = _add_capsule("LeftSleeve", 0.095, 0.55, Vector3(-0.34, 0.02, 0.0), outfit)
	left_arm.rotation.z = -0.18
	right_arm = _add_capsule("RightSleeve", 0.095, 0.55, Vector3(0.34, 0.02, 0.0), outfit)
	right_arm.rotation.z = 0.18
	_add_box("LeftCuff", Vector3(0.14, 0.08, 0.14), Vector3(-0.36, -0.21, -0.02), white_cloth)
	_add_box("RightCuff", Vector3(0.14, 0.08, 0.14), Vector3(0.36, -0.21, -0.02), white_cloth)
	_add_sphere("LeftHand", 0.095, Vector3(-0.39, -0.28, -0.01), skin)
	_add_sphere("RightHand", 0.095, Vector3(0.39, -0.28, -0.01), skin)
	_add_capsule("Neck", 0.09, 0.20, Vector3(0.0, 0.48, 0.0), skin)
	head_mesh = _add_sphere("Head", 0.19, Vector3(0.0, 0.66, 0.0), skin, Vector3(1.0, 1.0, 0.88))

	# Dark hair cap, bangs, and simple eyes facing forward (-Z).
	_add_sphere("HairCap", 0.205, Vector3(0.0, 0.80, 0.02), hair, Vector3(1.08, 0.76, 0.95))
	_add_sphere("LeftBang", 0.095, Vector3(-0.105, 0.70, -0.14), hair, Vector3(0.8, 1.35, 0.7))
	_add_sphere("RightBang", 0.095, Vector3(0.105, 0.70, -0.14), hair, Vector3(0.8, 1.35, 0.7))
	_add_sphere("LeftEye", 0.025, Vector3(-0.07, 0.66, -0.165), golden_eyes)
	_add_sphere("RightEye", 0.025, Vector3(0.07, 0.66, -0.165), golden_eyes)

func _find_animation_name(wanted_suffix: String) -> String:
	if not is_instance_valid(character_animation):
		return ""
	for animation_name in character_animation.get_animation_list():
		if animation_name == wanted_suffix or animation_name.ends_with("/" + wanted_suffix):
			return animation_name
	return ""

func _make_material(color: Color, metal: float = 0.0, rough: float = 0.72) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.metallic = metal
	material.roughness = rough
	return material

func _add_capsule(part_name: String, radius: float, height: float, part_position: Vector3, material: StandardMaterial3D) -> MeshInstance3D:
	var part := MeshInstance3D.new()
	part.name = part_name
	var mesh := CapsuleMesh.new()
	mesh.radius = radius
	mesh.height = height
	part.mesh = mesh
	part.position = part_position
	part.material_override = material
	body.add_child(part)
	return part

func _add_box(part_name: String, part_size: Vector3, part_position: Vector3, material: StandardMaterial3D) -> MeshInstance3D:
	var part := MeshInstance3D.new()
	part.name = part_name
	var mesh := BoxMesh.new()
	mesh.size = part_size
	part.mesh = mesh
	part.position = part_position
	part.material_override = material
	body.add_child(part)
	return part

func _add_sphere(part_name: String, radius: float, part_position: Vector3, material: StandardMaterial3D, part_scale: Vector3 = Vector3.ONE) -> MeshInstance3D:
	var part := MeshInstance3D.new()
	part.name = part_name
	var mesh := SphereMesh.new()
	mesh.radius = radius
	mesh.height = radius * 2.0
	part.mesh = mesh
	part.position = part_position
	part.scale = part_scale
	part.material_override = material
	body.add_child(part)
	return part

func _update_locomotion(delta: float, is_moving: bool) -> void:
	var active_movement := is_moving and dodge_timer <= 0.0
	var running := active_movement and Input.is_key_pressed(KEY_SHIFT)
	if active_movement:
		locomotion_time += delta * (10.5 if running else 7.0)

	var stride := 0.0
	if active_movement:
		stride = sin(locomotion_time) * (0.48 if running else 0.32)
	var attack_pose := 0.0
	if swing_timer > 0.0:
		attack_pose = sin((1.0 - swing_timer / SWING_DURATION) * PI) * 0.72
	var blend := minf(12.0 * delta, 1.0)
	if rigged_character_loaded:
		var wanted_animation := sword_attack_animation_name if swing_timer > 0.0 else (run_animation_name if active_movement else idle_animation_name)
		if character_animation.current_animation != wanted_animation:
			character_animation.play(wanted_animation, 0.1, 1.4 if wanted_animation == "SwordAttack" else 1.0)
	elif not external_character_loaded:
		left_leg.rotation.x = lerpf(left_leg.rotation.x, stride, blend)
		right_leg.rotation.x = lerpf(right_leg.rotation.x, -stride, blend)
		left_arm.rotation.x = lerpf(left_arm.rotation.x, -stride * 0.65, blend)
		right_arm.rotation.x = lerpf(right_arm.rotation.x, stride * 0.35 - attack_pose, blend)
		if is_instance_valid(torso_mesh):
			var breath := sin(Time.get_ticks_msec() * 0.0022)
			var attack_progress := 1.0 - swing_timer / SWING_DURATION if swing_timer > 0.0 else 0.0
			var torso_sway := sin(locomotion_time * 0.5) * 0.035 if active_movement else 0.0
			torso_mesh.rotation.z = lerpf(torso_mesh.rotation.z, torso_sway + sin(attack_progress * PI) * 0.10 if swing_timer > 0.0 else torso_sway, blend)
			torso_mesh.scale = Vector3(1.0, 1.0 + (breath * 0.012 if not active_movement else 0.0), 1.0)
		if is_instance_valid(head_mesh):
			var head_turn := sin(Time.get_ticks_msec() * 0.0007) * 0.035 if not active_movement and swing_timer <= 0.0 else 0.0
			head_mesh.rotation.y = lerpf(head_mesh.rotation.y, head_turn, blend)

	var target_bob := 0.0
	if active_movement:
		target_bob = absf(sin(locomotion_time * 2.0)) * (0.045 if running else 0.025)
	else:
		target_bob = sin(Time.get_ticks_msec() * 0.0015) * 0.008
	body.position.y = lerpf(body.position.y, target_bob, blend)
	var target_lean := -0.16 if dodge_timer > 0.0 else (-0.075 if running else (-0.035 if active_movement else 0.0))
	body.rotation.x = lerpf(body.rotation.x, target_lean, blend)
	var hit_shake := sin(Time.get_ticks_msec() * 0.075) * 0.10 if damage_reaction_timer > 0.0 else 0.0
	body.rotation.z = lerpf(body.rotation.z, hit_shake, minf(18.0 * delta, 1.0))

func _create_sword() -> void:
	sword_pivot = Node3D.new()
	sword_pivot.name = "SwordPivot"
	sword_rest_rotation = Vector3(0.0, 0.0, PI * 0.5)
	if is_instance_valid(character_skeleton):
		var hand_bone := character_skeleton.find_bone("J_Bip_R_Hand")
		if hand_bone >= 0:
			var hand_attachment := BoneAttachment3D.new()
			hand_attachment.name = "RightHandSwordAttachment"
			hand_attachment.bone_name = character_skeleton.get_bone_name(hand_bone)
			character_skeleton.add_child(hand_attachment)
			sword_pivot.position = Vector3.ZERO
			sword_pivot.rotation = sword_rest_rotation
			hand_attachment.add_child(sword_pivot)
		else:
			body.add_child(sword_pivot)
	else:
		sword_pivot.position = Vector3(0.48, 0.08, -0.12)
		body.add_child(sword_pivot)

	var blade_material := _make_material(Color(0.72, 0.79, 0.84, 1.0), 0.88, 0.24)
	var blade := MeshInstance3D.new()
	blade.name = "ForgedSteelBlade"
	blade.mesh = _make_sword_blade_mesh()
	blade.material_override = blade_material
	sword_pivot.add_child(blade)
	var fuller_material := _make_material(Color(0.27, 0.34, 0.4, 1.0), 0.75, 0.31)
	_add_sword_part("BladeFuller", Vector3(0.018, 0.92, 0.012), Vector3(0.0, 0.72, -0.014), fuller_material)

	var guard_material := _make_material(Color(0.48, 0.31, 0.12, 1.0), 0.74, 0.28)
	_add_sword_part("Crossguard", Vector3(0.42, 0.075, 0.095), Vector3(0.0, 0.13, 0.0), guard_material)
	_add_sword_part("GuardQuillonLeft", Vector3(0.075, 0.14, 0.105), Vector3(-0.19, 0.13, 0.0), guard_material)
	_add_sword_part("GuardQuillonRight", Vector3(0.075, 0.14, 0.105), Vector3(0.19, 0.13, 0.0), guard_material)
	var guard_gem := MeshInstance3D.new()
	guard_gem.name = "GuardGem"
	var gem_mesh := SphereMesh.new()
	gem_mesh.radius = 0.06
	gem_mesh.height = 0.12
	guard_gem.mesh = gem_mesh
	guard_gem.position = Vector3(0.0, 0.16, -0.06)
	guard_gem.material_override = _make_material(Color(0.12, 0.42, 0.8, 1.0), 0.35, 0.2)
	sword_pivot.add_child(guard_gem)

	var grip_material := _make_material(Color(0.105, 0.055, 0.04, 1.0), 0.05, 0.82)
	var grip := MeshInstance3D.new()
	grip.name = "LeatherWrappedGrip"
	var grip_mesh := CylinderMesh.new()
	grip_mesh.top_radius = 0.052
	grip_mesh.bottom_radius = 0.068
	grip_mesh.height = 0.31
	grip.mesh = grip_mesh
	grip.position = Vector3(0.0, -0.105, 0.0)
	grip.material_override = grip_material
	sword_pivot.add_child(grip)
	for wrap_index in range(5):
		var wrap := MeshInstance3D.new()
		wrap.name = "GripWrap%d" % wrap_index
		var wrap_mesh := TorusMesh.new()
		wrap_mesh.inner_radius = 0.047
		wrap_mesh.outer_radius = 0.056
		wrap_mesh.rings = 8
		wrap_mesh.ring_segments = 6
		wrap.mesh = wrap_mesh
		wrap.position.y = -0.23 + float(wrap_index) * 0.055
		wrap.material_override = guard_material
		sword_pivot.add_child(wrap)
	var pommel := MeshInstance3D.new()
	pommel.name = "SteelPommel"
	var pommel_mesh := SphereMesh.new()
	pommel_mesh.radius = 0.075
	pommel_mesh.height = 0.15
	pommel.mesh = pommel_mesh
	pommel.position = Vector3(0.0, -0.29, 0.0)
	pommel.material_override = guard_material
	sword_pivot.add_child(pommel)

func _make_sword_blade_mesh() -> ArrayMesh:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rings: Array = [
		[Vector3(-0.065, 0.16, 0.0), Vector3(0.0, 0.16, -0.018), Vector3(0.065, 0.16, 0.0), Vector3(0.0, 0.16, 0.018)],
		[Vector3(-0.058, 0.3, 0.0), Vector3(0.0, 0.3, -0.016), Vector3(0.058, 0.3, 0.0), Vector3(0.0, 0.3, 0.016)],
		[Vector3(-0.038, 1.1, 0.0), Vector3(0.0, 1.1, -0.012), Vector3(0.038, 1.1, 0.0), Vector3(0.0, 1.1, 0.012)],
		[Vector3(-0.024, 1.34, 0.0), Vector3(0.0, 1.34, -0.009), Vector3(0.024, 1.34, 0.0), Vector3(0.0, 1.34, 0.009)]
	]
	for ring_index in range(rings.size() - 1):
		var lower: Array = rings[ring_index]
		var upper: Array = rings[ring_index + 1]
		for side_index in range(4):
			var next_side := (side_index + 1) % 4
			_append_mesh_triangle(surface, lower[side_index], lower[next_side], upper[next_side])
			_append_mesh_triangle(surface, lower[side_index], upper[next_side], upper[side_index])
	var last_ring: Array = rings[rings.size() - 1]
	var tip := Vector3(0.0, 1.43, 0.0)
	for side_index in range(4):
		_append_mesh_triangle(surface, last_ring[side_index], last_ring[(side_index + 1) % 4], tip)
	var base_ring: Array = rings[0]
	var base_center := Vector3(0.0, 0.16, 0.0)
	for side_index in range(4):
		_append_mesh_triangle(surface, base_ring[(side_index + 1) % 4], base_ring[side_index], base_center)
	surface.generate_normals()
	return surface.commit()

func _append_mesh_triangle(surface: SurfaceTool, first: Vector3, second: Vector3, third: Vector3) -> void:
	surface.add_vertex(first)
	surface.add_vertex(second)
	surface.add_vertex(third)

func _add_sword_part(part_name: String, part_size: Vector3, piece_position: Vector3, material: StandardMaterial3D) -> void:
	var part := MeshInstance3D.new()
	part.name = part_name
	var mesh := BoxMesh.new()
	mesh.size = part_size
	part.mesh = mesh
	part.position = piece_position
	part.material_override = material
	sword_pivot.add_child(part)

func _update_sword_swing() -> void:
	if not is_instance_valid(sword_pivot):
		return
	if swing_timer <= 0.0:
		sword_pivot.rotation = sword_rest_rotation
		return

	var progress := 1.0 - swing_timer / SWING_DURATION
	var windup := 0.0
	var follow_through := 0.0
	if progress < 0.22:
		windup = progress / 0.22
	elif progress < 0.72:
		follow_through = (progress - 0.22) / 0.5
	else:
		follow_through = 1.0 - (progress - 0.72) / 0.28
	var swing := sin(clampf(follow_through, 0.0, 1.0) * PI)
	sword_pivot.rotation = sword_rest_rotation
	match active_sword_combo_step:
		0:
			# A horizontal cut: chamber, rotate through the hips, then recover.
			sword_pivot.rotation.y = lerpf(0.62, -0.88, swing)
			sword_pivot.rotation.x = -0.16 * swing
		1:
			# Overhead descending cut.
			sword_pivot.rotation.x = lerpf(-0.75, 0.92, swing)
			sword_pivot.rotation.y = -0.34 * swing
			sword_pivot.rotation.z = sword_rest_rotation.z - 0.24 * swing
		_:
			# Rising diagonal cut, the reverse of the overhead strike.
			sword_pivot.rotation.x = lerpf(0.72, -0.78, swing)
			sword_pivot.rotation.y = 0.4 * swing
			sword_pivot.rotation.z = sword_rest_rotation.z + 0.32 * swing

func _try_attack() -> void:
	if attack_timer > 0.0 or game_won:
		return
	attack_timer = ATTACK_COOLDOWN
	swing_timer = SWING_DURATION
	attack_applied = false
	active_sword_combo_step = sword_combo_step
	_face_nearest_enemy()
	_spawn_sword_slash(active_sword_combo_step)
	var lunge := create_tween()
	lunge.tween_property(body, "position:z", -0.22, 0.09)
	lunge.tween_property(body, "position:z", 0.0, 0.18)
	sword_combo_step = (sword_combo_step + 1) % 3

func _spawn_sword_slash(style: int) -> void:
	var slash := MeshInstance3D.new()
	slash.name = "MartialSwordSlash"
	slash.mesh = _make_sword_slash_mesh()
	slash.position = Vector3(0.0, 0.86, -1.0)
	slash.rotation.z = [-0.1, -0.52, 0.48][style]
	var slash_material := StandardMaterial3D.new()
	slash_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	slash_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	slash_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	slash_material.albedo_color = [Color(0.82, 0.92, 1.0, 0.78), Color(0.58, 0.84, 1.0, 0.82), Color(0.76, 0.65, 1.0, 0.82)][style]
	slash_material.emission_enabled = true
	slash_material.emission = slash_material.albedo_color
	slash_material.emission_energy_multiplier = 1.65
	slash.material_override = slash_material
	body.add_child(slash)
	var trail_tween := create_tween()
	trail_tween.parallel().tween_property(slash, "scale", Vector3(1.14, 1.12, 1.0), 0.28)
	trail_tween.parallel().tween_property(slash_material, "albedo_color:a", 0.0, 0.28)
	trail_tween.tween_callback(slash.queue_free)

func _make_sword_slash_mesh() -> ArrayMesh:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var segment_count := 24
	var start_angle := -1.2
	var end_angle := 1.2
	var inner_radius := 0.8
	var outer_radius := 1.1
	for index in range(segment_count):
		var angle_a := lerpf(start_angle, end_angle, float(index) / segment_count)
		var angle_b := lerpf(start_angle, end_angle, float(index + 1) / segment_count)
		var inner_a := Vector3(sin(angle_a) * inner_radius, cos(angle_a) * inner_radius * 0.62, 0.0)
		var outer_a := Vector3(sin(angle_a) * outer_radius, cos(angle_a) * outer_radius * 0.62, 0.0)
		var inner_b := Vector3(sin(angle_b) * inner_radius, cos(angle_b) * inner_radius * 0.62, 0.0)
		var outer_b := Vector3(sin(angle_b) * outer_radius, cos(angle_b) * outer_radius * 0.62, 0.0)
		_append_mesh_triangle(surface, inner_a, outer_a, outer_b)
		_append_mesh_triangle(surface, inner_a, outer_b, inner_b)
	surface.generate_normals()
	return surface.commit()

func _face_nearest_enemy() -> void:
	var target_direction := Vector3.ZERO
	var nearest_distance := ATTACK_RANGE + 1.5
	for enemy in get_tree().get_nodes_in_group("enemies"):
		if not is_instance_valid(enemy):
			continue
		var to_enemy: Vector3 = enemy.global_position - global_position
		to_enemy.y = 0.0
		if to_enemy.length() < nearest_distance:
			nearest_distance = to_enemy.length()
			target_direction = to_enemy.normalized()
	if target_direction.length_squared() > 0.0:
		body.rotation.y = atan2(-target_direction.x, -target_direction.z)

func _try_dodge() -> void:
	if dodge_cooldown > 0.0:
		return
	dodge_direction = last_move_direction.normalized()
	if dodge_direction.length_squared() == 0.0:
		dodge_direction = -body.global_basis.z
		dodge_direction.y = 0.0
		dodge_direction = dodge_direction.normalized()
	dodge_timer = DODGE_DURATION
	dodge_cooldown = DODGE_COOLDOWN

func _try_skill() -> void:
	if skill_cooldown > 0.0 or game_won:
		return
	skill_cooldown = SKILL_COOLDOWN
	_face_nearest_enemy()
	if is_instance_valid(sword_pivot):
		var sword_tween := create_tween()
		sword_tween.tween_property(sword_pivot, "rotation:z", sword_rest_rotation.z - 0.65, 0.12)
		sword_tween.tween_property(sword_pivot, "rotation:z", sword_rest_rotation.z, 0.24)
	var slash := MeshInstance3D.new()
	slash.name = "SkillSlash"
	var slash_mesh := BoxMesh.new()
	slash_mesh.size = Vector3(4.2, 0.08, 0.18)
	slash.mesh = slash_mesh
	slash.position = Vector3(0.0, 0.75, -1.8)
	var slash_material := _make_material(Color(0.48, 0.84, 1.0, 0.82), 0.25, 0.2)
	slash_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	slash_material.emission_enabled = true
	slash_material.emission = Color(0.18, 0.58, 1.0)
	slash.material_override = slash_material
	body.add_child(slash)
	var effect_tween := create_tween()
	effect_tween.tween_property(slash, "position:z", -3.4, 0.24)
	effect_tween.parallel().tween_property(slash, "scale", Vector3(1.0, 1.0, 2.4), 0.24)
	effect_tween.parallel().tween_property(slash, "transparency", 1.0, 0.24)
	effect_tween.tween_callback(slash.queue_free)
	var forward := -body.global_basis.z
	forward.y = 0.0
	forward = forward.normalized()
	for enemy in get_tree().get_nodes_in_group("enemies"):
		if not is_instance_valid(enemy):
			continue
		var offset: Vector3 = enemy.global_position - global_position
		offset.y = 0.0
		if offset.length() <= 5.2 and offset.length_squared() > 0.001 and forward.dot(offset.normalized()) > 0.15:
			enemy.call("take_damage", attack_damage * 3 + skill_damage_bonus, global_position)

func _try_blue_magic() -> void:
	if not blue_magic_unlocked or magic_cooldown > 0.0 or game_won:
		return
	var target: Node3D
	var nearest_distance := 16.0
	for enemy in get_tree().get_nodes_in_group("enemies"):
		if not is_instance_valid(enemy):
			continue
		var distance := global_position.distance_to(enemy.global_position)
		if distance < nearest_distance:
			target = enemy as Node3D
			nearest_distance = distance
	if not is_instance_valid(target):
		return
	magic_cooldown = 6.0
	var orb := MeshInstance3D.new()
	var orb_mesh := SphereMesh.new()
	orb_mesh.radius = 0.24
	orb_mesh.height = 0.48
	orb.mesh = orb_mesh
	var orb_material := _make_material(Color(0.15, 0.58, 1.0, 1.0), 0.1, 0.25)
	orb_material.emission_enabled = true
	orb_material.emission = Color(0.08, 0.42, 1.0)
	orb_material.emission_energy_multiplier = 2.5
	orb.material_override = orb_material
	get_tree().current_scene.add_child(orb)
	orb.global_position = global_position + Vector3(0.0, 0.9, 0.0)
	var target_position := target.global_position + Vector3(0.0, 0.8, 0.0)
	var spell_tween := create_tween()
	spell_tween.tween_property(orb, "global_position", target_position, 0.34)
	spell_tween.tween_callback(func() -> void:
		if is_instance_valid(target) and target.is_in_group("enemies"):
			target.call("take_damage", 70 + level * 8, global_position)
		orb.queue_free()
	)

func _perform_attack() -> void:
	var forward := -body.global_basis.z
	forward.y = 0.0
	forward = forward.normalized()
	for enemy in get_tree().get_nodes_in_group("enemies"):
		if not is_instance_valid(enemy):
			continue
		var to_enemy: Vector3 = enemy.global_position - global_position
		to_enemy.y = 0.0
		var distance := to_enemy.length()
		if distance > ATTACK_RANGE or distance <= 0.001:
			continue
		if forward.dot(to_enemy.normalized()) < 0.0:
			continue
		enemy.call("take_damage", attack_damage, global_position)

func receive_damage(amount: int) -> void:
	if amount <= 0 or dodge_timer > 0.0 or game_won:
		return
	var damage_reduction := 0.0
	if is_instance_valid(game_manager):
		damage_reduction = float(game_manager.call("get_equipment_damage_reduction"))
	var final_damage := maxi(1, roundi(float(amount) * (1.0 - damage_reduction)))
	health = maxi(health - final_damage, 0)
	damage_reaction_timer = 0.24
	_show_damage_flash()
	_update_status()
	if health == 0 and not defeat_shown:
		_show_defeat()

func _create_damage_flash() -> void:
	var hud := get_node_or_null("../HUD") as CanvasLayer
	if not is_instance_valid(hud):
		return
	damage_flash = ColorRect.new()
	damage_flash.name = "PlayerDamageFlash"
	damage_flash.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	damage_flash.color = Color(0.72, 0.025, 0.02, 0.0)
	damage_flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	damage_flash.z_index = 90
	hud.add_child(damage_flash)

func _show_damage_flash() -> void:
	if not is_instance_valid(damage_flash):
		return
	if is_instance_valid(damage_flash_tween) and damage_flash_tween.is_running():
		damage_flash_tween.kill()
	damage_flash.color.a = 0.28
	damage_flash_tween = create_tween()
	damage_flash_tween.tween_property(damage_flash, "color:a", 0.0, 0.26)

func gain_experience(amount: int) -> void:
	if game_won or amount <= 0:
		return
	experience += amount
	while experience >= experience_to_next:
		experience -= experience_to_next
		level += 1
		unspent_level_choices += 1
		experience_to_next = 100 + (level - 1) * 60
	_update_status()
	if is_instance_valid(game_manager):
		game_manager.call("save_profile")
	if unspent_level_choices > 0 and is_instance_valid(game_manager):
		game_manager.call("show_level_up")

func apply_level_upgrade(upgrade: String) -> void:
	if unspent_level_choices <= 0:
		return
	unspent_level_choices -= 1
	match upgrade:
		"blade":
			attack_damage += 5
		"vitality":
			max_health += 25
			health = mini(health + 25, max_health)
		"agility":
			move_speed_bonus += 0.6
	_update_status()
	if is_instance_valid(game_manager):
		game_manager.call("save_profile")

func _setup_health_bar() -> void:
	if not is_instance_valid(health_bar):
		return
	var background := StyleBoxFlat.new()
	background.bg_color = Color(0.06, 0.07, 0.09, 0.94)
	background.set_corner_radius_all(4)
	var fill := StyleBoxFlat.new()
	fill.bg_color = Color(0.78, 0.14, 0.13, 1.0)
	fill.set_corner_radius_all(4)
	health_bar.add_theme_stylebox_override("background", background)
	health_bar.add_theme_stylebox_override("fill", fill)
	health_bar.max_value = max_health
	health_bar.value = health

func _update_status() -> void:
	var enemies := get_tree().get_nodes_in_group("enemies")
	if is_instance_valid(health_bar):
		health_bar.max_value = max_health
		health_bar.value = health
	if is_instance_valid(level_label):
		var skill_text := "READY"
		if skill_cooldown > 0.0:
			skill_text = "%ds" % ceili(skill_cooldown)
		level_label.text = "%s  |  LEVEL %d  |  XP %d / %d  |  DAMAGE %d  |  SKILL %s" % [display_name, level, experience, experience_to_next, attack_damage, skill_text]
	if is_instance_valid(status_label):
		if enemies.is_empty():
			if is_instance_valid(game_manager) and game_manager.get("game_started") != true:
				status_label.text = "%s  |  HP %d / %d    Ready at the ruined gate" % [display_name, health, max_health]
			else:
				status_label.text = "%s  |  HP %d / %d    Wave clear!" % [display_name, health, max_health]
		else:
			var enemy_type := str(enemies[0].get("raider_type"))
			var enemy_name := "BEEMO HP" if enemy_type == "beemo" else ("CAPTAIN HP" if enemy_type == "captain" else "Enemy HP")
			var magic_text := "READY" if blue_magic_unlocked else "LOCKED"
			status_label.text = "%s  |  HP %d / %d    %s: %d    BLUE MAGIC %s\nMove  |  Attack J  |  Dodge K  |  Skill L  |  Blue Magic O" % [display_name, health, max_health, enemy_name, int(enemies[0].get("health")), magic_text]

	if not is_instance_valid(story_label):
		return
	if enemies.is_empty():
		return

	var enemy := enemies[0] as Node3D
	var distance := global_position.distance_to(enemy.global_position)
	if enemy.get("raider_type") == "beemo":
		if distance < 5.5:
			story_label.text = "BEEMO: Your second life ends here!"
		else:
			story_label.text = "STORY  Beemo, the four-handed devil, blocks the ruined gate."
	elif enemy.get("raider_type") == "captain":
		story_label.text = "GATE CAPTAIN: This is where your road ends!"
	elif distance < 5.5:
		story_label.text = "RAIDER: You won't pass the ruined gate!  |  %s: Then move." % display_name
	else:
		story_label.text = "STORY  Find the raider at the ruined gate."

func finish_campaign() -> void:
	if victory_shown or defeat_shown:
		return
	victory_shown = true
	game_won = true
	velocity = Vector3.ZERO
	if is_instance_valid(touch_controls):
		touch_controls.hide()
	if is_instance_valid(game_manager):
		game_manager.call("show_level_reward")
	else:
		_show_victory()

func _show_victory() -> void:
	victory_shown = true
	game_won = true
	velocity = Vector3.ZERO
	if is_instance_valid(touch_controls):
		touch_controls.hide()
	_show_end_screen("VictoryOverlay", "CAMPAIGN COMPLETE", "All three waves are defeated.\nThe road to the fortress is open.", "PLAY AGAIN", Color(1.0, 0.82, 0.38))

func _show_defeat() -> void:
	defeat_shown = true
	game_won = true
	velocity = Vector3.ZERO
	if is_instance_valid(touch_controls):
		touch_controls.hide()
	if is_instance_valid(story_label):
		story_label.text = "STORY  %s has fallen at the ruined gate." % display_name
	if is_instance_valid(game_manager):
		game_manager.call("show_player_defeat")
	else:
		_show_end_screen("DefeatOverlay", "DEFEATED", "%s was overwhelmed at the ruined gate.\nTry again." % display_name, "TRY AGAIN", Color(0.96, 0.34, 0.28))

func _show_end_screen(layer_name: String, title_text: String, message_text: String, button_text: String, title_color: Color) -> void:
	var layer := ColorRect.new()
	layer.name = layer_name
	layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	layer.color = Color(0.015, 0.02, 0.04, 0.76)
	layer.mouse_filter = Control.MOUSE_FILTER_STOP
	get_node("../HUD").add_child(layer)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	layer.add_child(center)

	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(420, 250)
	var panel_style := StyleBoxFlat.new()
	panel_style.bg_color = Color(0.055, 0.075, 0.12, 0.98)
	panel_style.border_color = Color(0.82, 0.58, 0.20, 1.0)
	panel_style.set_border_width_all(3)
	panel_style.set_corner_radius_all(12)
	panel_style.set_content_margin_all(28)
	panel.add_theme_stylebox_override("panel", panel_style)
	center.add_child(panel)

	var contents := VBoxContainer.new()
	contents.add_theme_constant_override("separation", 18)
	panel.add_child(contents)

	var title := Label.new()
	title.text = title_text
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 34)
	title.add_theme_color_override("font_color", title_color)
	contents.add_child(title)

	var message := Label.new()
	message.text = message_text
	message.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	message.add_theme_font_size_override("font_size", 20)
	contents.add_child(message)

	var restart := Button.new()
	restart.text = button_text
	restart.custom_minimum_size = Vector2(0, 54)
	restart.add_theme_font_size_override("font_size", 21)
	restart.pressed.connect(_restart_game)
	contents.add_child(restart)

func _restart_game() -> void:
	get_tree().reload_current_scene()
