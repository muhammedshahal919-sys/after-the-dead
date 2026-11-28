extends Control

var _move_vector := Vector2.ZERO
var _stick_touch_id := -1
var _look_touch_id := -1
var _look_delta := Vector2.ZERO
var _mouse_stick_active := false
var _mouse_look_active := false
var _attack_requested := false
var _dodge_requested := false
var _skill_requested := false
var _magic_requested := false
var _cooldown_redraw_timer := 0.0
var player: CharacterBody3D

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	player = get_tree().get_first_node_in_group("player") as CharacterBody3D
	queue_redraw()

func _process(delta: float) -> void:
	if not visible:
		return
	_cooldown_redraw_timer -= delta
	if _cooldown_redraw_timer <= 0.0:
		if not is_instance_valid(player):
			player = get_tree().get_first_node_in_group("player") as CharacterBody3D
		queue_redraw()
		_cooldown_redraw_timer = 0.08

func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED:
		queue_redraw()

func _input(event: InputEvent) -> void:
	# Hidden full-screen controls must not consume taps intended for menu buttons
	# or the character-name field.
	if not visible:
		return
	if event is InputEventScreenTouch:
		if event.pressed:
			if _is_attack_button(event.position):
				_attack_requested = true
				get_viewport().set_input_as_handled()
			elif _is_skill_button(event.position):
				_skill_requested = true
				get_viewport().set_input_as_handled()
			elif _is_magic_button(event.position):
				_magic_requested = true
				get_viewport().set_input_as_handled()
			elif _is_dodge_button(event.position):
				_dodge_requested = true
				get_viewport().set_input_as_handled()
			elif _stick_touch_id == -1 and _is_joystick_zone(event.position):
				_stick_touch_id = event.index
				_update_stick(event.position)
				get_viewport().set_input_as_handled()
			elif _look_touch_id == -1 and _is_look_zone(event.position):
				_look_touch_id = event.index
				get_viewport().set_input_as_handled()
		elif event.index == _stick_touch_id:
			_stick_touch_id = -1
			_move_vector = Vector2.ZERO
			queue_redraw()
			get_viewport().set_input_as_handled()
		elif event.index == _look_touch_id:
			_look_touch_id = -1
			get_viewport().set_input_as_handled()
	elif event is InputEventScreenDrag:
		if event.index == _stick_touch_id:
			_update_stick(event.position)
			get_viewport().set_input_as_handled()
		elif event.index == _look_touch_id:
			_look_delta += event.relative
			get_viewport().set_input_as_handled()
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_RIGHT:
		_mouse_look_active = event.pressed
		get_viewport().set_input_as_handled()
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			if _is_attack_button(event.position):
				_attack_requested = true
				get_viewport().set_input_as_handled()
			elif _is_skill_button(event.position):
				_skill_requested = true
				get_viewport().set_input_as_handled()
			elif _is_magic_button(event.position):
				_magic_requested = true
				get_viewport().set_input_as_handled()
			elif _is_dodge_button(event.position):
				_dodge_requested = true
				get_viewport().set_input_as_handled()
			elif not _mouse_stick_active and _is_joystick_zone(event.position):
				_mouse_stick_active = true
				_update_stick(event.position)
				get_viewport().set_input_as_handled()
		elif _mouse_stick_active:
			_mouse_stick_active = false
			_move_vector = Vector2.ZERO
			queue_redraw()
			get_viewport().set_input_as_handled()
	elif event is InputEventMouseMotion and _mouse_look_active:
		_look_delta += event.relative
		get_viewport().set_input_as_handled()
	elif event is InputEventMouseMotion and _mouse_stick_active:
		_update_stick(event.position)
		get_viewport().set_input_as_handled()

func get_move_vector() -> Vector2:
	return _move_vector

func consume_look_delta() -> Vector2:
	var delta := _look_delta
	_look_delta = Vector2.ZERO
	return delta

func consume_attack() -> bool:
	var pressed := _attack_requested
	_attack_requested = false
	return pressed

func consume_dodge() -> bool:
	var pressed := _dodge_requested
	_dodge_requested = false
	return pressed

func consume_skill() -> bool:
	var pressed := _skill_requested
	_skill_requested = false
	return pressed

func consume_magic() -> bool:
	var pressed := _magic_requested
	_magic_requested = false
	return pressed

func _update_stick(touch_position: Vector2) -> void:
	var offset := touch_position - _joystick_center()
	_move_vector = (offset / _joystick_radius()).limit_length(1.0)
	queue_redraw()

func _is_joystick_zone(touch_position: Vector2) -> bool:
	var screen_size := get_viewport_rect().size
	return touch_position.x < screen_size.x * 0.52 and touch_position.y > screen_size.y * 0.42

func _is_look_zone(touch_position: Vector2) -> bool:
	var screen_size := get_viewport_rect().size
	var on_pause_button := touch_position.x >= screen_size.x - 96.0 and touch_position.y < 132.0
	return touch_position.x >= screen_size.x * 0.52 and touch_position.y < screen_size.y * 0.9 and not on_pause_button

func _is_attack_button(touch_position: Vector2) -> bool:
	return touch_position.distance_to(_attack_center()) <= _attack_radius() * 1.45

func _is_dodge_button(touch_position: Vector2) -> bool:
	return touch_position.distance_to(_dodge_center()) <= _dodge_radius() * 1.45

func _is_skill_button(touch_position: Vector2) -> bool:
	return touch_position.distance_to(_skill_center()) <= _skill_radius() * 1.45

func _is_magic_button(touch_position: Vector2) -> bool:
	return touch_position.distance_to(_magic_center()) <= _magic_radius() * 1.45

func _ui_scale() -> float:
	var screen_size := get_viewport_rect().size
	# Keep touch targets comfortably tappable on small landscape phones.
	return maxf(minf(screen_size.x / 1152.0, screen_size.y / 648.0), 0.8)

func _joystick_center() -> Vector2:
	var ui_scale_factor := _ui_scale()
	var screen_size := get_viewport_rect().size
	return Vector2(120.0 * ui_scale_factor, screen_size.y - 120.0 * ui_scale_factor)

func _joystick_radius() -> float:
	return 68.0 * _ui_scale()

func _attack_center() -> Vector2:
	var ui_scale_factor := _ui_scale()
	var screen_size := get_viewport_rect().size
	return Vector2(screen_size.x - 120.0 * ui_scale_factor, screen_size.y - 120.0 * ui_scale_factor)

func _attack_radius() -> float:
	return 56.0 * _ui_scale()

func _dodge_center() -> Vector2:
	var ui_scale_factor := _ui_scale()
	var screen_size := get_viewport_rect().size
	return Vector2(screen_size.x - 252.0 * ui_scale_factor, screen_size.y - 120.0 * ui_scale_factor)

func _dodge_radius() -> float:
	return 46.0 * _ui_scale()

func _skill_center() -> Vector2:
	var ui_scale_factor := _ui_scale()
	var screen_size := get_viewport_rect().size
	return Vector2(screen_size.x - 120.0 * ui_scale_factor, screen_size.y - 276.0 * ui_scale_factor)

func _skill_radius() -> float:
	return 42.0 * _ui_scale()

func _magic_center() -> Vector2:
	var ui_scale_factor := _ui_scale()
	var screen_size := get_viewport_rect().size
	return Vector2(screen_size.x - 252.0 * ui_scale_factor, screen_size.y - 276.0 * ui_scale_factor)

func _magic_radius() -> float:
	return 40.0 * _ui_scale()

func _draw() -> void:
	var ui_scale_factor := _ui_scale()
	var joystick := _joystick_center()
	var radius := _joystick_radius()
	var attack := _attack_center()
	var attack_radius := _attack_radius()
	var dodge := _dodge_center()
	var dodge_radius := _dodge_radius()
	var skill := _skill_center()
	var skill_radius := _skill_radius()
	var magic := _magic_center()
	var magic_radius := _magic_radius()
	var font := ThemeDB.fallback_font
	var font_size := maxi(13, int(17.0 * ui_scale_factor))

	draw_circle(joystick, radius, Color(0.05, 0.07, 0.10, 0.48))
	draw_arc(joystick, radius, 0.0, TAU, 48, Color(0.85, 0.90, 1.0, 0.85), 3.0 * ui_scale_factor, true)
	draw_circle(joystick + _move_vector * radius * 0.55, radius * 0.38, Color(0.65, 0.75, 0.90, 0.78))
	draw_string(font, joystick + Vector2(-42.0 * ui_scale_factor, radius + 27.0 * ui_scale_factor), "MOVE", HORIZONTAL_ALIGNMENT_CENTER, 84.0 * ui_scale_factor, font_size, Color.WHITE)

	var dodge_cooldown := _player_cooldown("dodge_cooldown")
	_draw_action_button(dodge, dodge_radius, "DODGE", dodge_cooldown, 1.0, Color(0.16, 0.34, 0.62, 0.72), ui_scale_factor, font_size)

	draw_circle(attack, attack_radius, Color(0.65, 0.08, 0.08, 0.68))
	draw_arc(attack, attack_radius, 0.0, TAU, 48, Color(1.0, 0.85, 0.85, 0.95), 3.0 * ui_scale_factor, true)
	draw_string(font, attack + Vector2(-54.0 * ui_scale_factor, 6.0 * ui_scale_factor), "ATTACK", HORIZONTAL_ALIGNMENT_CENTER, 108.0 * ui_scale_factor, font_size, Color.WHITE)
	var skill_cooldown := _player_cooldown("skill_cooldown")
	_draw_action_button(skill, skill_radius, "SKILL", skill_cooldown, 8.0, Color(0.08, 0.38, 0.62, 0.74), ui_scale_factor, font_size)
	var magic_locked: bool = is_instance_valid(player) and player.get("blue_magic_unlocked") != true
	var magic_cooldown := _player_cooldown("magic_cooldown")
	_draw_action_button(magic, magic_radius, "MAGIC", magic_cooldown, 6.0, Color(0.10, 0.27, 0.68, 0.72), ui_scale_factor, font_size, magic_locked)
	draw_string(font, Vector2(get_viewport_rect().size.x * 0.52, get_viewport_rect().size.y - 24.0 * ui_scale_factor), "DRAG TO LOOK", HORIZONTAL_ALIGNMENT_CENTER, get_viewport_rect().size.x * 0.25, maxi(11, int(14.0 * ui_scale_factor)), Color(0.9, 0.92, 1.0, 0.72))

func _player_cooldown(property_name: String) -> float:
	if not is_instance_valid(player):
		return 0.0
	return maxf(float(player.get(property_name)), 0.0)

func _draw_action_button(center: Vector2, radius: float, label: String, cooldown: float, cooldown_max: float, base_color: Color, scale_factor: float, font_size: int, locked: bool = false) -> void:
	var unavailable := locked or cooldown > 0.0
	var fill := Color(base_color.r * 0.48, base_color.g * 0.48, base_color.b * 0.58, 0.86) if unavailable else base_color
	var outline := Color(0.58, 0.63, 0.73, 0.8) if unavailable else Color(0.78, 0.9, 1.0, 0.95)
	draw_circle(center, radius, fill)
	draw_arc(center, radius, 0.0, TAU, 48, outline, 3.0 * scale_factor, true)
	if not locked and cooldown > 0.0:
		var progress := 1.0 - clampf(cooldown / cooldown_max, 0.0, 1.0)
		draw_arc(center, radius + 5.0 * scale_factor, -PI * 0.5, -PI * 0.5 + TAU * progress, 48, Color(0.98, 0.76, 0.28, 0.98), 4.0 * scale_factor, true)
	var button_text := "LOCKED" if locked else label
	if locked:
		draw_string(ThemeDB.fallback_font, center + Vector2(-38.0 * scale_factor, 6.0 * scale_factor), button_text, HORIZONTAL_ALIGNMENT_CENTER, 76.0 * scale_factor, maxi(11, int(font_size * 0.78)), Color(0.8, 0.83, 0.9, 0.9))
	else:
		draw_string(ThemeDB.fallback_font, center + Vector2(-46.0 * scale_factor, 6.0 * scale_factor), label, HORIZONTAL_ALIGNMENT_CENTER, 92.0 * scale_factor, font_size, Color.WHITE)
		if cooldown > 0.0:
			draw_string(ThemeDB.fallback_font, center + Vector2(-30.0 * scale_factor, -12.0 * scale_factor), "%ds" % ceili(cooldown), HORIZONTAL_ALIGNMENT_CENTER, 60.0 * scale_factor, maxi(11, int(font_size * 0.82)), Color(1.0, 0.84, 0.42, 1.0))
