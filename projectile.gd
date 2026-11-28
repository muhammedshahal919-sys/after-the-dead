extends Area3D

const SPEED := 11.0
const LIFETIME := 4.0

var direction := Vector3.FORWARD
var damage := 8
var time_left := LIFETIME
var source_rid := RID()
var hit_resolved := false

func _ready() -> void:
	body_entered.connect(_on_body_entered)

func launch(start_position: Vector3, travel_direction: Vector3, hit_damage: int, spell_color: Color = Color(0.3, 0.85, 1.0, 1.0), source: CollisionObject3D = null) -> void:
	global_position = start_position
	direction = travel_direction.normalized()
	damage = hit_damage
	if is_instance_valid(source):
		source_rid = source.get_rid()
	var bolt_mesh := get_node_or_null("BoltMesh") as MeshInstance3D
	if is_instance_valid(bolt_mesh):
		var bolt_material := (bolt_mesh.material_override as StandardMaterial3D).duplicate() as StandardMaterial3D
		bolt_material.albedo_color = spell_color
		bolt_material.emission = spell_color * 0.65
		bolt_mesh.material_override = bolt_material
	if direction.length_squared() > 0.001:
		look_at(global_position + direction, Vector3.UP)

func _physics_process(delta: float) -> void:
	if hit_resolved:
		return
	time_left -= delta
	if time_left <= 0.0:
		queue_free()
		return
	var previous_position := global_position
	var next_position := previous_position + direction * SPEED * delta
	var query := PhysicsRayQueryParameters3D.create(previous_position, next_position, collision_mask)
	query.exclude = [source_rid] if source_rid.is_valid() else []
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	if not hit.is_empty():
		var hit_body := hit.get("collider") as Node3D
		if is_instance_valid(hit_body) and hit_body.is_in_group("player"):
			_apply_damage(hit_body)
			return
		if is_instance_valid(hit_body) and not hit_body.is_in_group("enemies"):
			hit_resolved = true
			queue_free()
			return
	global_position = next_position

func _on_body_entered(hit_body: Node3D) -> void:
	if hit_resolved:
		return
	if hit_body.is_in_group("player"):
		_apply_damage(hit_body)
	elif not hit_body.is_in_group("enemies"):
		hit_resolved = true
		queue_free()

func _apply_damage(hit_body: Node3D) -> void:
	if hit_resolved:
		return
	hit_resolved = true
	if hit_body.has_method("receive_damage"):
		hit_body.call("receive_damage", damage)
	queue_free()
