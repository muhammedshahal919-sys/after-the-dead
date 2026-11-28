@tool
extends Node

const ENEMY_SCENE: PackedScene = preload("res://Enemy.tscn")
const FLAGSTONE_ALBEDO: Texture2D = preload("res://assets/environments/flagstone_albedo.png")
const TOTAL_WAVES := 1
const INTERMISSION := 2.5
const PROFILE_PATH := "user://player_profile.cfg"

var current_wave := 0
var current_level := 1
var unlocked_level := 1
var earned_spins := 0
var intermission_timer := 0.0
var changing_wave := false
var campaign_complete := false
var gate_built := false
var game_started := false
var pause_overlay: Control
var pause_button: Button
var splash_overlay: Control
var splash_prompt: Label
var splash_time := 0.0
var intro_playing := false
var intro_layer: Control
var intro_caption: Label
var intro_tween: Tween
var intro_camera_tween: Tween
var intro_flash_tween: Tween
var intro_flash: ColorRect
var intro_art: TextureRect
var intro_camera_start_yaw := 0.0
var rebirth_intro_seen := false
var level_up_open := false
var player_name_input: LineEdit
var account_service: Node
var account_status_label: Label
var account_email_input: LineEdit
var account_password_input: LineEdit
var character_name_input: LineEdit
var offline_preview_mode := false
var saved_account_id := ""
var level_preview_beemo: Node3D
var briefing_level_id := 1
var reward_spin_used := false
var companion_count := 0
var wave_reward_opened := false
var has_saved_profile := false
var owned_gear: Array = ["Worn Iron Sword", "Plain Clothes"]
var equipped_weapon := "Worn Iron Sword"
var equipped_armor := "Plain Clothes"
var equipped_charm := ""
var selected_inventory_gear := ""
var inventory_info_label: Label
var inventory_stats_label: Label
var inventory_loadout_label: Label
var inventory_equip_button: Button
var inventory_item_buttons: Array[Button] = []
var saved_companion_level := 1
var saved_companion_experience := 0
var saved_companion_experience_to_next := 100
var environment_time := 0.0
var torch_fx: Array[Dictionary] = []

@onready var wave_label: Label = get_node("../HUD/WaveLabel")
@onready var story_label: Label = get_node("../HUD/StoryLabel")
@onready var objective_label: Label = get_node("../HUD/ObjectiveLabel")
@onready var player: CharacterBody3D = get_node("../cyrus")

func _ready() -> void:
	if Engine.is_editor_hint():
		_clear_editor_arena_preview()
		_create_atmosphere()
		_build_ruined_gate()
		for child in get_children():
			child.set_meta("editor_arena_preview", true)
		return
	process_mode = Node.PROCESS_MODE_ALWAYS
	_create_atmosphere()
	_build_ruined_gate()
	account_service = load("res://account_service.gd").new()
	account_service.name = "AccountService"
	add_child(account_service)
	account_service.completed.connect(_on_account_completed)
	_load_profile()
	story_label.text = "STORY  The ruined gate is the only road through the deadlands."
	objective_label.text = "OBJECTIVE  Choose MAIN, then enter Level 1."
	wave_label.text = "CHAPTER I  |  THE RUINED GATE"
	_create_pause_button()
	var touch_controls := get_node_or_null("../HUD/TouchControls")
	if is_instance_valid(touch_controls):
		touch_controls.hide()
	_open_splash_screen()

func _process(delta: float) -> void:
	if Engine.is_editor_hint():
		return
	_animate_environment(delta)
	if is_instance_valid(level_preview_beemo) and level_preview_beemo.is_inside_tree():
		level_preview_beemo.rotation.y += delta * 0.12
	if is_instance_valid(splash_prompt):
		splash_time += delta
		splash_prompt.modulate.a = 0.74 + 0.26 * sin(splash_time * 2.4)
	if campaign_complete or not game_started or get_tree().paused:
		return
	if changing_wave:
		intermission_timer -= delta
		if intermission_timer <= 0.0:
			changing_wave = false
			_start_next_wave()
		return
	var enemies := get_tree().get_nodes_in_group("enemies")
	if not enemies.is_empty():
		_update_mission_objective(enemies[0])
		return

	if current_wave >= TOTAL_WAVES:
		campaign_complete = true
		objective_label.text = "OBJECTIVE COMPLETE  •  Return to the level map for your rewards."
		objective_label.add_theme_color_override("font_color", Color(1.0, 0.82, 0.38))
		story_label.text = "LEVEL %d COMPLETE  •  %s has defeated the boss." % [current_level, str(player.get("display_name"))]
		player.call("finish_campaign")
		return
	if not wave_reward_opened:
		wave_reward_opened = true
		show_level_reward()
		return

	changing_wave = true
	intermission_timer = INTERMISSION
	wave_label.text = "WAVE %d CLEAR  |  NEXT WAVE INCOMING" % current_wave
	story_label.text = "STORY  More raiders are coming through the ruined gate. Prepare yourself."

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_ESCAPE:
		_toggle_pause()
		get_viewport().set_input_as_handled()

func _input(event: InputEvent) -> void:
	if is_instance_valid(splash_overlay):
		var enter_splash := false
		if event is InputEventScreenTouch and event.pressed:
			enter_splash = true
		elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
			enter_splash = true
		elif event is InputEventKey and event.pressed and not event.echo:
			enter_splash = event.keycode == KEY_ENTER or event.keycode == KEY_KP_ENTER or event.keycode == KEY_SPACE
		if enter_splash:
			_enter_from_splash()
			get_viewport().set_input_as_handled()
		return
	if intro_playing:
		if event is InputEventKey and event.pressed and not event.echo:
			_finish_rebirth_intro()
			get_viewport().set_input_as_handled()
		elif event is InputEventMouseButton and event.pressed:
			_finish_rebirth_intro()
			get_viewport().set_input_as_handled()
		elif event is InputEventScreenTouch and event.pressed:
			_finish_rebirth_intro()
			get_viewport().set_input_as_handled()
		return
	if game_started:
		return
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_ENTER or event.keycode == KEY_KP_ENTER:
			if is_instance_valid(account_email_input):
				_submit_account_form(false)
			elif is_instance_valid(character_name_input):
				_submit_character_name()
			get_viewport().set_input_as_handled()

func _open_splash_screen() -> void:
	var hud := get_node_or_null("../HUD")
	if not is_instance_valid(hud):
		_open_account_gate()
		return
	splash_overlay = Control.new()
	splash_overlay.name = "SplashScreen"
	splash_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	splash_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	splash_overlay.process_mode = Node.PROCESS_MODE_ALWAYS
	hud.add_child(splash_overlay)

	var artwork := TextureRect.new()
	artwork.name = "OpeningArtwork"
	artwork.texture = load("res://assets/cinematics/title_shadow_key_art.png") as Texture2D
	artwork.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	artwork.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	artwork.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	artwork.mouse_filter = Control.MOUSE_FILTER_IGNORE
	splash_overlay.add_child(artwork)

	var shade := ColorRect.new()
	shade.name = "ArtworkShade"
	shade.color = Color(0.012, 0.016, 0.035, 0.14)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	splash_overlay.add_child(shade)

	var title := Label.new()
	title.name = "GameTitle"
	title.text = "AFTER THE DEAD"
	title.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	title.anchor_top = 0.025
	title.anchor_bottom = 0.135
	title.offset_left = 12.0
	title.offset_right = -12.0
	title.offset_top = 0.0
	title.offset_bottom = 0.0
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", clampi(roundi(get_viewport().get_visible_rect().size.x / 23.0), 30, 56))
	title.add_theme_color_override("font_color", Color(1.0, 0.88, 0.66))
	title.add_theme_color_override("font_outline_color", Color(0.025, 0.018, 0.03, 1.0))
	title.add_theme_constant_override("outline_size", 7)
	title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	splash_overlay.add_child(title)

	splash_prompt = Label.new()
	splash_prompt.name = "TapToEnterPrompt"
	splash_prompt.text = "TAP TO ENTER"
	splash_prompt.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	splash_prompt.anchor_top = 0.79
	splash_prompt.anchor_bottom = 0.89
	splash_prompt.offset_left = 16.0
	splash_prompt.offset_right = -16.0
	splash_prompt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	splash_prompt.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	splash_prompt.add_theme_font_size_override("font_size", clampi(roundi(get_viewport().get_visible_rect().size.x / 34.0), 20, 34))
	splash_prompt.add_theme_color_override("font_color", Color(1.0, 0.83, 0.44))
	splash_prompt.add_theme_color_override("font_outline_color", Color(0.02, 0.015, 0.03, 1.0))
	splash_prompt.add_theme_constant_override("outline_size", 5)
	splash_prompt.mouse_filter = Control.MOUSE_FILTER_IGNORE
	splash_overlay.add_child(splash_prompt)

	var hint := Label.new()
	hint.name = "InputHint"
	hint.text = "TOUCH ANYWHERE  •  CLICK OR PRESS ENTER"
	hint.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	hint.anchor_top = 0.875
	hint.anchor_bottom = 0.94
	hint.offset_left = 16.0
	hint.offset_right = -16.0
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	hint.add_theme_font_size_override("font_size", clampi(roundi(get_viewport().get_visible_rect().size.x / 86.0), 10, 16))
	hint.add_theme_color_override("font_color", Color(0.92, 0.91, 0.94))
	hint.add_theme_color_override("font_outline_color", Color(0.02, 0.015, 0.03, 1.0))
	hint.add_theme_constant_override("outline_size", 4)
	hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	splash_overlay.add_child(hint)

	splash_time = 0.0

func _enter_from_splash() -> void:
	if not is_instance_valid(splash_overlay):
		return
	splash_overlay.queue_free()
	splash_overlay = null
	splash_prompt = null
	_open_account_gate()

func _open_title_screen() -> void:
	_show_character_hall()

func _open_account_gate() -> void:
	_clear_navigation_screens()
	offline_preview_mode = false
	var has_account_email := not str(account_service.get("registered_email")).is_empty()
	var status_text := "Create an account once, then sign in on later visits."
	if has_account_email:
		status_text = "Sign in to continue as %s." % str(account_service.get("registered_email"))
	if not account_service.call("is_configured"):
		status_text = "Online name reservation is not connected yet. You can preview the screens offline; that preview cannot reserve a name."
	var overlay := _make_overlay("PLAYER ACCOUNT", status_text)
	overlay.name = "AccountGateOverlay"
	var contents := _overlay_contents(overlay)
	if account_service.call("is_configured"):
		if has_account_email:
			var sign_in := _make_menu_button("SIGN IN")
			sign_in.pressed.connect(_open_account_form.bind(false))
			contents.add_child(sign_in)
		else:
			var create := _make_menu_button("CREATE ACCOUNT")
			create.pressed.connect(_open_account_form.bind(true))
			contents.add_child(create)
			var sign_in := _make_menu_button("I ALREADY HAVE AN ACCOUNT")
			sign_in.pressed.connect(_open_account_form.bind(false))
			contents.add_child(sign_in)
	else:
		var setup_note := _make_body_label("To enable real account creation and globally unique names, connect the online service using ACCOUNT_SETUP.md.")
		contents.add_child(setup_note)
	if OS.is_debug_build():
		var preview := _make_menu_button("OFFLINE PREVIEW  •  NAME NOT RESERVED ONLINE")
		preview.pressed.connect(_open_character_name_screen.bind(true))
		contents.add_child(preview)
	var quit_button := _make_menu_button("EXIT")
	quit_button.pressed.connect(func() -> void: get_tree().quit())
	contents.add_child(quit_button)

func _open_account_form(create_account: bool) -> void:
	_clear_navigation_screens()
	var title := "CREATE ACCOUNT" if create_account else "SIGN IN"
	var message := "Use an email and password. Your account is created only once." if create_account else "Sign in to load your character and continue."
	var overlay := _make_overlay(title, message)
	overlay.name = "AccountFormOverlay"
	var contents := _overlay_contents(overlay)
	account_email_input = LineEdit.new()
	account_email_input.placeholder_text = "Email address"
	account_email_input.virtual_keyboard_type = LineEdit.KEYBOARD_TYPE_EMAIL_ADDRESS
	account_email_input.max_length = 254
	account_email_input.custom_minimum_size = Vector2(minf(440.0, get_viewport().get_visible_rect().size.x - 120.0), 50)
	account_email_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	account_email_input.text = str(account_service.get("registered_email"))
	contents.add_child(account_email_input)
	account_password_input = LineEdit.new()
	account_password_input.placeholder_text = "Password (at least 8 characters)"
	account_password_input.secret = true
	account_password_input.max_length = 128
	account_password_input.custom_minimum_size = Vector2(minf(440.0, get_viewport().get_visible_rect().size.x - 120.0), 50)
	account_password_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	contents.add_child(account_password_input)
	account_status_label = _make_body_label("")
	account_status_label.add_theme_color_override("font_color", Color(0.82, 0.74, 0.57))
	contents.add_child(account_status_label)
	var submit := _make_menu_button("CREATE ACCOUNT" if create_account else "SIGN IN")
	submit.pressed.connect(_submit_account_form.bind(create_account))
	contents.add_child(submit)
	var back := _make_menu_button("BACK")
	back.pressed.connect(_open_account_gate)
	contents.add_child(back)
	account_email_input.grab_focus()

func _submit_account_form(create_account: bool) -> void:
	if not is_instance_valid(account_email_input) or not is_instance_valid(account_password_input):
		return
	if is_instance_valid(account_status_label):
		account_status_label.text = "Connecting securely…"
	if create_account:
		account_service.call("create_account", account_email_input.text, account_password_input.text)
	else:
		account_service.call("sign_in", account_email_input.text, account_password_input.text)

func _on_account_completed(event_name: String, message: String, character_name: String) -> void:
	if event_name == "error":
		if is_instance_valid(account_status_label):
			account_status_label.text = message
		else:
			var overlay := _make_overlay("ACCOUNT", message)
			overlay.name = "AccountMessageOverlay"
			var back := _make_menu_button("BACK TO ACCOUNT")
			back.pressed.connect(_open_account_gate)
			_overlay_contents(overlay).add_child(back)
		return
	if event_name == "email_confirmation":
		_clear_navigation_screens()
		var overlay := _make_overlay("VERIFY YOUR EMAIL", message)
		overlay.name = "EmailConfirmationOverlay"
		var continue_button := _make_menu_button("CONTINUE TO SIGN IN")
		continue_button.pressed.connect(_open_account_form.bind(false))
		_overlay_contents(overlay).add_child(continue_button)
		return
	if event_name == "name_required":
		var account_id := str(account_service.get("user_id"))
		if not account_id.is_empty() and saved_account_id != account_id:
			_reset_profile_for_account()
			saved_account_id = account_id
		_open_character_name_screen(false)
		return
	if event_name == "name_claimed":
		_finish_character_creation(character_name)
		return
	if event_name == "signed_in":
		var account_id := str(account_service.get("user_id"))
		if saved_account_id != account_id:
			_reset_profile_for_account()
		saved_account_id = account_id
		player.set("display_name", character_name)
		has_saved_profile = true
		_save_profile()
		player.call("_update_status")
		_show_character_hall()

func _open_character_name_screen(offline: bool) -> void:
	_clear_navigation_screens()
	offline_preview_mode = offline
	var message := "Choose a name. It will be checked against all players before it is accepted."
	if offline:
		message = "OFFLINE PREVIEW — this name is saved only on this device and is not reserved online."
	var overlay := _make_overlay("CHARACTER NAME", message)
	overlay.name = "CharacterNameOverlay"
	var contents := _overlay_contents(overlay)
	character_name_input = LineEdit.new()
	character_name_input.placeholder_text = "3–16 letters, numbers, or underscores"
	character_name_input.max_length = 16
	character_name_input.custom_minimum_size = Vector2(minf(440.0, get_viewport().get_visible_rect().size.x - 120.0), 52)
	character_name_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	character_name_input.alignment = HORIZONTAL_ALIGNMENT_CENTER
	contents.add_child(character_name_input)
	account_status_label = _make_body_label("")
	contents.add_child(account_status_label)
	var submit := _make_menu_button("CLAIM NAME" if not offline else "CONTINUE PREVIEW")
	submit.pressed.connect(_submit_character_name)
	contents.add_child(submit)
	var back := _make_menu_button("BACK")
	back.pressed.connect(_open_account_gate)
	contents.add_child(back)
	character_name_input.grab_focus()

func _submit_character_name() -> void:
	if not is_instance_valid(character_name_input):
		return
	var chosen_name := character_name_input.text.strip_edges()
	var valid_name := RegEx.new()
	valid_name.compile("^[A-Za-z0-9_]{3,16}$")
	if valid_name.search(chosen_name) == null:
		if is_instance_valid(account_status_label):
			account_status_label.text = "Use 3–16 letters, numbers, or underscores."
		return
	if offline_preview_mode:
		_finish_character_creation(chosen_name)
	else:
		if is_instance_valid(account_status_label):
			account_status_label.text = "Checking whether that name is available…"
		account_service.call("claim_character_name", chosen_name)

func _finish_character_creation(chosen_name: String) -> void:
	player.set("display_name", chosen_name)
	if not offline_preview_mode:
		saved_account_id = str(account_service.get("user_id"))
	has_saved_profile = true
	# The rebirth artwork and continue step are in place; the animated sequence will be added later.
	rebirth_intro_seen = true
	_save_profile()
	player.call("_update_status")
	_open_rebirth_transition()

func _open_rebirth_transition() -> void:
	_clear_navigation_screens()
	var overlay := ColorRect.new()
	overlay.name = "RebirthTransitionOverlay"
	overlay.color = Color(0.01, 0.014, 0.04, 0.96)
	overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	overlay.process_mode = Node.PROCESS_MODE_ALWAYS
	get_node("../HUD").add_child(overlay)
	var art := TextureRect.new()
	art.texture = load("res://assets/cinematics/rebirth_key_art.png") as Texture2D
	art.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	art.modulate = Color(0.72, 0.72, 0.88, 0.62)
	art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	overlay.add_child(art)
	var shade := ColorRect.new()
	shade.color = Color(0.015, 0.012, 0.04, 0.47)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	overlay.add_child(shade)
	var title := _make_screen_label("REBIRTH", 44, Color(0.84, 0.72, 1.0))
	title.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	title.anchor_top = 0.62
	title.anchor_bottom = 0.74
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	overlay.add_child(title)
	var continue_button := _make_menu_button("CONTINUE TO HERO HALL")
	continue_button.anchor_left = 0.5
	continue_button.anchor_right = 0.5
	continue_button.anchor_top = 0.82
	continue_button.anchor_bottom = 0.82
	continue_button.offset_left = -190.0
	continue_button.offset_right = 190.0
	continue_button.offset_top = 0.0
	continue_button.offset_bottom = 58.0
	continue_button.pressed.connect(_finish_rebirth_transition)
	overlay.add_child(continue_button)

func _finish_rebirth_transition() -> void:
	var overlay := get_node_or_null("../HUD/RebirthTransitionOverlay")
	if is_instance_valid(overlay):
		overlay.queue_free()
	_show_character_hall()

func _show_character_hall() -> void:
	_clear_navigation_screens()
	var size := get_viewport().get_visible_rect().size
	var portrait := size.x < size.y
	var overlay := ColorRect.new()
	overlay.name = "HomeHallOverlay"
	overlay.color = Color(0.012, 0.016, 0.034, 1.0)
	overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	overlay.process_mode = Node.PROCESS_MODE_ALWAYS
	get_node("../HUD").add_child(overlay)
	var backdrop := TextureRect.new()
	backdrop.texture = load("res://assets/environments/beemo_battlefield.png") as Texture2D
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	backdrop.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	backdrop.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	backdrop.modulate = Color(0.38, 0.36, 0.58, 0.27)
	backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	overlay.add_child(backdrop)
	_create_character_hall_viewport(overlay, portrait, size)
	var panel := PanelContainer.new()
	panel.name = "HeroHallPanel"
	panel.add_theme_stylebox_override("panel", _make_panel_style(Color(0.018, 0.023, 0.043, 0.82), Color(0.68, 0.48, 0.23, 0.92)))
	if portrait:
		panel.anchor_left = 0.035
		panel.anchor_right = 0.965
		panel.anchor_top = 0.6
		panel.anchor_bottom = 0.985
	else:
		panel.anchor_left = 0.035
		panel.anchor_right = 0.42
		panel.anchor_top = 0.12
		panel.anchor_bottom = 0.83
	overlay.add_child(panel)
	var content := VBoxContainer.new()
	content.add_theme_constant_override("separation", 10)
	panel.add_child(content)
	var title := _make_screen_label("AFTER THE DEAD", 28, Color(1.0, 0.82, 0.47))
	content.add_child(title)
	var name_label := _make_screen_label(str(player.get("display_name")).to_upper(), 24, Color(0.94, 0.93, 1.0))
	content.add_child(name_label)
	var detail := _make_body_label("LEVEL %d   •   XP %d / %d\nWORN IRON SWORD   •   PLAIN CLOTHES" % [int(player.get("level")), int(player.get("experience")), int(player.get("experience_to_next"))])
	detail.add_theme_color_override("font_color", Color(0.72, 0.79, 0.91))
	content.add_child(detail)
	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	content.add_child(spacer)
	var main_button := _make_menu_button("MAIN  •  CHAPTERS & LEVELS")
	main_button.pressed.connect(_show_level_select)
	content.add_child(main_button)
	var character_button := _make_menu_button("CHARACTER  •  PARTY & GEAR")
	character_button.pressed.connect(_show_inventory)
	content.add_child(character_button)
	var treasure_button := _make_menu_button("TREASURE VAULT  •  %d SPINS" % earned_spins)
	treasure_button.pressed.connect(_open_treasure_room)
	content.add_child(treasure_button)
	main_button.grab_focus()

func _create_character_hall_viewport(parent: Control, portrait: bool, screen_size: Vector2) -> void:
	var holder := SubViewportContainer.new()
	holder.name = "HeroHallThreeD"
	if portrait:
		holder.anchor_left = 0.0
		holder.anchor_right = 1.0
		holder.anchor_top = 0.0
		holder.anchor_bottom = 0.67
	else:
		holder.anchor_left = 0.35
		holder.anchor_right = 1.0
		holder.anchor_top = 0.015
		holder.anchor_bottom = 0.99
	holder.stretch = true
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(holder)
	var viewport := SubViewport.new()
	viewport.size = Vector2i(maxi(400, int(screen_size.x * (0.65 if not portrait else 1.0))), maxi(360, int(screen_size.y * (0.7 if portrait else 1.0))))
	viewport.own_world_3d = true
	viewport.transparent_bg = true
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	holder.add_child(viewport)
	var world := Node3D.new()
	viewport.add_child(world)
	var environment_node := WorldEnvironment.new()
	var environment := Environment.new()
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = Color(0.018, 0.022, 0.043, 0.0)
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color(0.66, 0.64, 0.85)
	environment.ambient_light_energy = 0.78
	environment_node.environment = environment
	world.add_child(environment_node)
	var camera := Camera3D.new()
	camera.position = Vector3(0.0, 1.75, 5.2)
	camera.look_at(Vector3(0.0, 1.05, 0.0), Vector3.UP)
	camera.current = true
	camera.fov = 37.0
	world.add_child(camera)
	var key_light := DirectionalLight3D.new()
	key_light.rotation_degrees = Vector3(-18.0, -30.0, 0.0)
	key_light.light_color = Color(1.0, 0.84, 0.68)
	key_light.light_energy = 2.0
	key_light.shadow_enabled = true
	world.add_child(key_light)
	var rim_light := OmniLight3D.new()
	rim_light.position = Vector3(-1.6, 2.8, -1.3)
	rim_light.light_color = Color(0.42, 0.21, 1.0)
	rim_light.light_energy = 1.8
	rim_light.omni_range = 5.5
	world.add_child(rim_light)
	var floor := MeshInstance3D.new()
	var floor_mesh := CylinderMesh.new()
	floor_mesh.top_radius = 1.12
	floor_mesh.bottom_radius = 1.25
	floor_mesh.height = 0.12
	floor_mesh.radial_segments = 48
	floor.mesh = floor_mesh
	floor.position.y = 0.06
	floor.material_override = _make_material(Color(0.065, 0.075, 0.11), 0.48, 0.46)
	world.add_child(floor)
	var ring := MeshInstance3D.new()
	var ring_mesh := TorusMesh.new()
	ring_mesh.inner_radius = 1.09
	ring_mesh.outer_radius = 1.13
	ring_mesh.rings = 48
	ring_mesh.ring_segments = 10
	ring.mesh = ring_mesh
	ring.rotation.x = PI * 0.5
	ring.position.y = 0.13
	var ring_material := _make_material(Color(0.5, 0.25, 0.9), 0.55, 0.28)
	ring_material.emission_enabled = true
	ring_material.emission = Color(0.23, 0.08, 0.56)
	ring_material.emission_energy_multiplier = 1.15
	ring.material_override = ring_material
	world.add_child(ring)
	var hero := (player.get_node("Body") as Node3D).duplicate() as Node3D
	hero.name = "CurrentPlayerDisplay"
	hero.position = Vector3(0.0, 0.9, 0.0)
	hero.rotation.y = PI
	world.add_child(hero)
	var companion := get_tree().get_first_node_in_group("companions")
	if is_instance_valid(companion):
		var companion_preview := companion.duplicate() as Node3D
		companion_preview.set_script(null)
		companion_preview.remove_from_group("companions")
		companion_preview.position = Vector3(-0.82, 0.72, 0.1)
		companion_preview.rotation.y = PI
		companion_preview.scale = Vector3.ONE * 0.78
		world.add_child(companion_preview)

func _clear_navigation_screens() -> void:
	for overlay_name in ["AccountGateOverlay", "AccountFormOverlay", "AccountMessageOverlay", "EmailConfirmationOverlay", "CharacterNameOverlay", "RebirthTransitionOverlay", "HomeHallOverlay", "ChapterSelectOverlay", "TitleOverlay", "LevelSelectOverlay", "MissionBriefingOverlay"]:
		var overlay := get_node_or_null("../HUD/" + overlay_name)
		if is_instance_valid(overlay):
			overlay.queue_free()
	level_preview_beemo = null

func _make_screen_label(text_value: String, font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = text_value
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	label.add_theme_color_override("font_outline_color", Color(0.008, 0.008, 0.02, 0.95))
	label.add_theme_constant_override("outline_size", 3)
	return label

func _make_body_label(text_value: String) -> Label:
	var label := _make_screen_label(text_value, clampi(roundi(get_viewport().get_visible_rect().size.x / 76.0), 14, 19), Color(0.86, 0.87, 0.92))
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	return label

func _begin_rebirth() -> void:
	_show_character_hall()

func _show_level_select() -> void:
	_clear_navigation_screens()
	var overlay := ColorRect.new()
	overlay.name = "ChapterSelectOverlay"
	overlay.color = Color(0.012, 0.016, 0.036, 1.0)
	overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	overlay.process_mode = Node.PROCESS_MODE_ALWAYS
	get_node("../HUD").add_child(overlay)
	var battlefield_art := TextureRect.new()
	battlefield_art.texture = load("res://assets/environments/beemo_battlefield.png") as Texture2D
	battlefield_art.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	battlefield_art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	battlefield_art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	battlefield_art.modulate = Color(0.68, 0.68, 0.88, 0.24)
	battlefield_art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	overlay.add_child(battlefield_art)
	_create_battlefield_preview(overlay)
	var size := get_viewport().get_visible_rect().size
	var portrait := size.x < size.y
	var panel := PanelContainer.new()
	panel.name = "ChapterCard"
	panel.anchor_left = 0.035
	panel.anchor_right = 0.48 if not portrait else 0.965
	panel.anchor_top = 0.13 if not portrait else 0.52
	panel.anchor_bottom = 0.9 if not portrait else 0.965
	panel.offset_left = 0.0
	panel.offset_right = 0.0
	panel.offset_top = 0.0
	panel.offset_bottom = 0.0
	panel.add_theme_stylebox_override("panel", _make_panel_style(Color(0.025, 0.026, 0.055, 0.9), Color(0.53, 0.38, 0.82, 0.94)))
	overlay.add_child(panel)
	var card := VBoxContainer.new()
	card.add_theme_constant_override("separation", 12)
	panel.add_child(card)
	var chapter := _make_screen_label("CHAPTER I", 20, Color(0.66, 0.76, 1.0))
	card.add_child(chapter)
	var heading := _make_screen_label("THE RUINED GATE", 32, Color(1.0, 0.82, 0.47))
	card.add_child(heading)
	var description := _make_body_label("A four-handed devil waits inside the shattered keep.\n\nBeemo • High health • Purple and blue fire\n\nVICTORY REWARD\nExperience • Blue Fire magic • Treasure spin chance")
	description.add_theme_font_size_override("font_size", clampi(roundi(size.x / 70.0), 14, 19))
	card.add_child(description)
	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	card.add_child(spacer)
	var enter := _make_menu_button("BEEMO  •  LEVEL 1  •  TAP TO ENTER")
	enter.pressed.connect(_start_level.bind(1))
	card.add_child(enter)
	if unlocked_level >= 2:
		var next_level := _make_menu_button("CHAPTER II  •  ENTER LEVEL 2")
		next_level.pressed.connect(_start_level.bind(2))
		card.add_child(next_level)
	else:
		var future := _make_body_label("CHAPTER II  •  LOCKED")
		future.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		future.add_theme_color_override("font_color", Color(0.58, 0.59, 0.69))
		card.add_child(future)
	var back := _make_menu_button("BACK TO HERO HALL")
	back.pressed.connect(_return_to_home)
	card.add_child(back)
	enter.grab_focus()

func _create_battlefield_preview(parent: Control) -> void:
	var screen_size := get_viewport().get_visible_rect().size
	var holder := SubViewportContainer.new()
	holder.name = "ThreeDBattlefield"
	holder.anchor_right = 1.0
	holder.anchor_bottom = 1.0
	holder.offset_left = 0.0
	holder.offset_top = 0.0
	holder.offset_right = 0.0
	holder.offset_bottom = 0.0
	holder.stretch = true
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(holder)
	holder.move_to_front()
	var viewport := SubViewport.new()
	viewport.size = Vector2i(maxi(640, int(screen_size.x)), maxi(360, int(screen_size.y)))
	viewport.own_world_3d = true
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	holder.add_child(viewport)
	var world := Node3D.new()
	world.name = "ArenaPreviewWorld"
	viewport.add_child(world)
	var source_environment := get_node_or_null("DeadlandsAtmosphere") as WorldEnvironment
	if is_instance_valid(source_environment):
		world.add_child(source_environment.duplicate())
	var source_ground := get_node_or_null("../Ground") as MeshInstance3D
	if is_instance_valid(source_ground):
		world.add_child(source_ground.duplicate())
	var source_sun := get_node_or_null("../DirectionalLight3D") as DirectionalLight3D
	if is_instance_valid(source_sun):
		world.add_child(source_sun.duplicate())
	for source in get_children():
		if source is StaticBody3D or source is MeshInstance3D or source is OmniLight3D or source is GPUParticles3D:
			if source.is_in_group("enemies") or source.is_in_group("boss_encounter_fx"):
				continue
			var copy := source.duplicate() as Node3D
			if not is_instance_valid(copy):
				continue
			_strip_preview_collisions(copy)
			world.add_child(copy)
	var preview_light := DirectionalLight3D.new()
	preview_light.rotation_degrees = Vector3(-32.0, -24.0, -8.0)
	preview_light.light_color = Color(0.8, 0.76, 1.0)
	preview_light.light_energy = 1.2
	preview_light.shadow_enabled = true
	world.add_child(preview_light)
	var camera := Camera3D.new()
	camera.position = Vector3(0.0, 8.0, 17.0)
	camera.look_at(Vector3(0.0, 3.0, -11.0), Vector3.UP)
	camera.fov = 49.0
	camera.current = true
	world.add_child(camera)
	var beemo := ENEMY_SCENE.instantiate() as CharacterBody3D
	beemo.name = "BeemoLevelPreview"
	beemo.set("raider_type", "beemo")
	beemo.set("preview_mode", true)
	beemo.position = Vector3(1.15, 1.62, -5.4)
	world.add_child(beemo)
	level_preview_beemo = beemo

func _strip_preview_collisions(node: Node) -> void:
	for child in node.get_children():
		if child is CollisionShape3D or child is CollisionPolygon3D:
			node.remove_child(child)
			child.free()
		else:
			_strip_preview_collisions(child)

func _open_mission_briefing(level_id: int) -> void:
	if level_id <= unlocked_level:
		_start_level(level_id)

func _back_to_level_select() -> void:
	_show_level_select()

func _start_level(level_id: int) -> void:
	if level_id > unlocked_level:
		return
	current_level = level_id
	current_wave = 0
	changing_wave = false
	intermission_timer = 0.0
	campaign_complete = false
	wave_reward_opened = false
	reward_spin_used = false
	game_started = false
	player.set("game_won", false)
	player.set("victory_shown", false)
	player.set("defeat_shown", false)
	player.set("health", int(player.get("max_health")))
	player.set("velocity", Vector3.ZERO)
	player.global_position = Vector3(0.0, 0.9, 0.0)
	for child in get_children():
		if child.has_method("take_damage"):
			child.queue_free()
	for overlay_name in ["ChapterSelectOverlay", "LevelSelectOverlay", "MissionBriefingOverlay", "HomeHallOverlay", "TitleOverlay", "AccountGateOverlay", "AccountFormOverlay", "AccountMessageOverlay", "EmailConfirmationOverlay", "CharacterNameOverlay", "RebirthTransitionOverlay"]:
		var old_overlay := get_node_or_null("../HUD/" + overlay_name)
		if is_instance_valid(old_overlay):
			old_overlay.queue_free()
	level_preview_beemo = null
	var touch_controls := get_node_or_null("../HUD/TouchControls")
	if is_instance_valid(touch_controls):
		touch_controls.hide()
	if is_instance_valid(pause_button):
		pause_button.hide()
	story_label.text = "LEVEL %d  •  %s" % [current_level, "BEEMO APPROACHES" if current_level == 1 else "THE NEXT CHALLENGE"]
	objective_label.text = "OBJECTIVE  Defeat Beemo. Dodge out of the purple and blue fire warning circle." if current_level == 1 else "OBJECTIVE  Defeat the Gate Captain. Move out of his red strike zone."
	objective_label.add_theme_color_override("font_color", Color(0.72, 0.88, 1.0))
	if current_level == 1 and not rebirth_intro_seen:
		_play_rebirth_intro()
	else:
		_start_campaign()

func _update_mission_objective(enemy: Node) -> void:
	if not is_instance_valid(objective_label):
		return
	var enemy_type := str(enemy.get("raider_type"))
	if enemy_type == "beemo":
		var enraged := int(enemy.get("health")) <= int(enemy.get("max_health")) / 2
		objective_label.text = "OBJECTIVE  DEFEAT BEEMO%s  •  DODGE HIS PURPLE / BLUE FIRE" % ("  |  ENRAGED" if enraged else "")
		objective_label.add_theme_color_override("font_color", Color(0.77, 0.63, 1.0) if enraged else Color(0.72, 0.88, 1.0))
	else:
		objective_label.text = "OBJECTIVE  DEFEAT THE GATE CAPTAIN  •  DODGE THE RED STRIKE ZONE"
		objective_label.add_theme_color_override("font_color", Color(1.0, 0.68, 0.46))

func _play_rebirth_intro() -> void:
	if intro_playing or game_started:
		return
	intro_playing = true
	var title_overlay := get_node_or_null("../HUD/TitleOverlay")
	if is_instance_valid(title_overlay):
		title_overlay.queue_free()
	var touch_controls := get_node_or_null("../HUD/TouchControls")
	if is_instance_valid(touch_controls):
		touch_controls.hide()

	intro_layer = ColorRect.new()
	intro_layer.name = "RebirthCinematic"
	intro_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	intro_layer.color = Color(0.015, 0.02, 0.035, 0.78)
	intro_layer.mouse_filter = Control.MOUSE_FILTER_STOP
	intro_layer.process_mode = Node.PROCESS_MODE_ALWAYS
	get_node("../HUD").add_child(intro_layer)

	intro_art = TextureRect.new()
	intro_art.name = "RebirthKeyArt"
	intro_art.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	intro_art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	intro_art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	intro_art.texture = load("res://assets/cinematics/rebirth_key_art.png") as Texture2D
	intro_art.modulate = Color(1.0, 1.0, 1.0, 0.94)
	intro_art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	intro_art.pivot_offset = get_viewport().get_visible_rect().size * 0.5
	intro_layer.add_child(intro_art)

	intro_caption = Label.new()
	intro_caption.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	intro_caption.offset_left = -500.0
	intro_caption.offset_top = -55.0
	intro_caption.offset_right = 500.0
	intro_caption.offset_bottom = 55.0
	intro_caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	intro_caption.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	intro_caption.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	intro_caption.add_theme_font_size_override("font_size", 30)
	intro_caption.add_theme_color_override("font_color", Color(1.0, 0.9, 0.72))
	intro_caption.add_theme_color_override("font_outline_color", Color(0.0, 0.0, 0.0, 1.0))
	intro_caption.add_theme_constant_override("outline_size", 6)
	intro_caption.modulate.a = 0.0
	intro_layer.add_child(intro_caption)

	intro_flash = ColorRect.new()
	intro_flash.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	intro_flash.color = Color.WHITE
	intro_flash.modulate.a = 0.0
	intro_flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	intro_layer.add_child(intro_flash)

	var skip_button := _make_menu_button("SKIP INTRO")
	skip_button.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	skip_button.offset_left = -190.0
	skip_button.offset_top = -86.0
	skip_button.offset_right = -24.0
	skip_button.offset_bottom = -28.0
	skip_button.process_mode = Node.PROCESS_MODE_ALWAYS
	skip_button.pressed.connect(_finish_rebirth_intro)
	intro_layer.add_child(skip_button)

	var camera_arm := player.get_node("SpringArm3D") as SpringArm3D
	intro_camera_start_yaw = camera_arm.rotation.y
	intro_camera_tween = create_tween()
	intro_camera_tween.tween_property(intro_art, "scale", Vector2(1.08, 1.08), 5.4).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	await _play_intro_line("I died before I could draw my sword.", 1.8)
	if not intro_playing:
		return
	await _play_intro_line("Then the deadlands gave me another life.", 2.0)
	if not intro_playing:
		return
	intro_flash_tween = create_tween()
	intro_flash_tween.tween_property(intro_flash, "modulate:a", 0.9, 0.12)
	intro_flash_tween.tween_property(intro_flash, "modulate:a", 0.0, 0.7)
	await _play_intro_line("No powers. One sword. A life to rebuild.", 2.0)
	if not intro_playing:
		return
	await _play_intro_line("LEVEL 1  •  THE RUINED GATE", 1.4)
	if intro_playing:
		_finish_rebirth_intro()

func _play_intro_line(line: String, hold_seconds: float) -> void:
	intro_caption.text = line
	intro_caption.modulate.a = 0.0
	intro_tween = create_tween()
	intro_tween.tween_property(intro_caption, "modulate:a", 1.0, 0.45)
	await get_tree().create_timer(hold_seconds).timeout
	if not intro_playing:
		return
	intro_tween = create_tween()
	intro_tween.tween_property(intro_caption, "modulate:a", 0.0, 0.35)
	await intro_tween.finished

func _finish_rebirth_intro() -> void:
	if not intro_playing:
		return
	intro_playing = false
	if is_instance_valid(intro_tween):
		intro_tween.kill()
	if is_instance_valid(intro_camera_tween):
		intro_camera_tween.kill()
	if is_instance_valid(intro_flash_tween):
		intro_flash_tween.kill()
	var camera_arm := player.get_node("SpringArm3D") as SpringArm3D
	camera_arm.rotation.y = intro_camera_start_yaw
	if is_instance_valid(intro_layer):
		intro_layer.queue_free()
	rebirth_intro_seen = true
	_save_profile()
	_start_campaign()

func _start_campaign() -> void:
	if game_started:
		return
	game_started = true
	if is_instance_valid(pause_button):
		pause_button.show()
	var overlay := get_node_or_null("../HUD/TitleOverlay")
	if is_instance_valid(overlay):
		overlay.queue_free()
	var touch_controls := get_node_or_null("../HUD/TouchControls")
	if is_instance_valid(touch_controls):
		touch_controls.show()
	if companion_count > 0:
		_spawn_companion()
	story_label.text = "STORY  The gate groans. Beemo blocks your path." if current_level == 1 else "STORY  The ash gate opens. The Captain comes for you."
	objective_label.text = "OBJECTIVE  Defeat Beemo. Dodge out of the purple and blue fire warning circle." if current_level == 1 else "OBJECTIVE  Defeat the Gate Captain. Move out of his red strike zone."
	_start_next_wave()
	if int(player.get("unspent_level_choices")) > 0:
		call_deferred("show_level_up")

func _create_pause_button() -> void:
	pause_button = Button.new()
	pause_button.name = "PauseButton"
	pause_button.text = "Ⅱ"
	pause_button.custom_minimum_size = Vector2(54, 48)
	pause_button.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	pause_button.offset_left = -72.0
	pause_button.offset_top = 66.0
	pause_button.offset_right = -18.0
	pause_button.offset_bottom = 114.0
	pause_button.process_mode = Node.PROCESS_MODE_ALWAYS
	pause_button.add_theme_font_size_override("font_size", 24)
	pause_button.pressed.connect(_toggle_pause)
	get_node("../HUD").add_child(pause_button)
	pause_button.hide()

func _toggle_pause() -> void:
	if not game_started or campaign_complete or level_up_open:
		return
	if get_tree().paused:
		get_tree().paused = false
		if is_instance_valid(pause_overlay):
			pause_overlay.queue_free()
		pause_overlay = null
		var touch_controls := get_node_or_null("../HUD/TouchControls")
		if is_instance_valid(touch_controls):
			touch_controls.show()
		return

	get_tree().paused = true
	var touch_controls := get_node_or_null("../HUD/TouchControls")
	if is_instance_valid(touch_controls):
		touch_controls.hide()
	pause_overlay = _make_overlay("PAUSED", "Take a breath, %s. The raiders are waiting." % str(player.get("display_name")))
	pause_overlay.name = "PauseOverlay"
	var contents := _overlay_contents(pause_overlay)
	var resume_button := _make_menu_button("RESUME")
	resume_button.pressed.connect(_toggle_pause)
	contents.add_child(resume_button)
	var restart_button := _make_menu_button("RESTART CHAPTER")
	restart_button.pressed.connect(_restart_chapter)
	contents.add_child(restart_button)
	var levels_button := _make_menu_button("LEVEL SELECT")
	levels_button.pressed.connect(_return_to_level_select)
	contents.add_child(levels_button)
	var inventory_button := _make_menu_button("PARTY & GEAR")
	inventory_button.pressed.connect(_show_inventory)
	contents.add_child(inventory_button)

func _show_inventory() -> void:
	var existing := get_node_or_null("../HUD/InventoryOverlay")
	if is_instance_valid(existing):
		return
	selected_inventory_gear = ""
	inventory_info_label = null
	inventory_stats_label = null
	inventory_loadout_label = null
	inventory_equip_button = null
	inventory_item_buttons.clear()
	var overlay := ColorRect.new()
	overlay.name = "InventoryOverlay"
	overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	overlay.color = Color(0.012, 0.018, 0.03, 0.92)
	overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	overlay.process_mode = Node.PROCESS_MODE_ALWAYS
	get_node("../HUD").add_child(overlay)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	overlay.add_child(center)
	var viewport_size := get_viewport().get_visible_rect().size
	var compact_layout := viewport_size.x < 900.0 or viewport_size.y < 620.0
	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(minf(1030.0, viewport_size.x - 24.0), minf(570.0, viewport_size.y - 24.0))
	panel.add_theme_stylebox_override("panel", _make_panel_style(Color(0.035, 0.045, 0.065, 0.99), Color(0.73, 0.5, 0.19, 1.0)))
	center.add_child(panel)
	var content_scroll := ScrollContainer.new()
	content_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	content_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	panel.add_child(content_scroll)
	var layout: Container
	if compact_layout:
		layout = VBoxContainer.new()
	else:
		layout = HBoxContainer.new()
	(layout as BoxContainer).add_theme_constant_override("separation", 16 if compact_layout else 22)
	content_scroll.add_child(layout)
	_build_character_preview(layout)
	_build_inventory_details(layout, overlay)

func _open_treasure_room() -> void:
	var old_home := get_node_or_null("../HUD/TitleOverlay")
	if is_instance_valid(old_home):
		old_home.queue_free()
	var message := "You have %d treasure spin(s). Gear goes into your inventory; equip it from CHARACTER.\n\nBefore Mira joins: Mira 20%%, Dawnfang 10%%, reinforced sword 30%%, vitality charm 25%%, Ashen Guard Coat 15%%.\nAfter Mira joins: Dawnfang 25%%, reinforced sword 35%%, vitality charm 25%%, Ashen Guard Coat 15%%." % earned_spins
	if earned_spins <= 0:
		message = "No spins yet. Defeat a level boss to earn a treasure spin."
	var overlay := _make_overlay("TREASURE VAULT", message)
	overlay.name = "TreasureOverlay"
	var contents := _overlay_contents(overlay)
	if earned_spins > 0:
		var spin_button := _make_menu_button("SPIN FOR TREASURE")
		spin_button.pressed.connect(_spin_for_reward.bind(true))
		contents.add_child(spin_button)
	var back := _make_menu_button("BACK TO MAIN MENU")
	back.pressed.connect(_return_to_home)
	contents.add_child(back)

func _build_character_preview(parent: Container) -> void:
	var viewport_size := get_viewport().get_visible_rect().size
	var compact_layout := viewport_size.x < 900.0 or viewport_size.y < 620.0
	var column := VBoxContainer.new()
	column.custom_minimum_size = Vector2(0.0 if compact_layout else 330.0, 0.0)
	column.add_theme_constant_override("separation", 10)
	parent.add_child(column)
	var title := Label.new()
	title.text = "%s  •  LEVEL %d" % [str(player.get("display_name")).to_upper(), int(player.get("level"))]
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_color_override("font_color", Color(0.94, 0.78, 0.47))
	title.add_theme_font_size_override("font_size", 19)
	column.add_child(title)
	var holder := SubViewportContainer.new()
	holder.custom_minimum_size = Vector2(minf(320.0, viewport_size.x - 84.0), 220.0 if compact_layout else 455.0)
	holder.size_flags_vertical = Control.SIZE_SHRINK_CENTER if compact_layout else Control.SIZE_EXPAND_FILL
	holder.stretch = true
	column.add_child(holder)
	var viewport := SubViewport.new()
	viewport.size = Vector2i(320, 260) if compact_layout else Vector2i(420, 520)
	viewport.own_world_3d = true
	viewport.transparent_bg = true
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	holder.add_child(viewport)
	var world := Node3D.new()
	viewport.add_child(world)
	var environment_node := WorldEnvironment.new()
	var environment := Environment.new()
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = Color(0.025, 0.035, 0.055, 0.0)
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color(0.54, 0.62, 0.78)
	environment.ambient_light_energy = 0.75
	environment_node.environment = environment
	world.add_child(environment_node)
	var camera := Camera3D.new()
	camera.position = Vector3(0.0, 1.08, 3.8)
	camera.look_at(Vector3(0.0, 0.92, 0.0), Vector3.UP)
	camera.current = true
	camera.fov = 38.0
	world.add_child(camera)
	var light := DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-24.0, -32.0, 0.0)
	light.light_energy = 2.0
	light.shadow_enabled = true
	world.add_child(light)
	var pedestal := MeshInstance3D.new()
	var pedestal_mesh := CylinderMesh.new()
	pedestal_mesh.top_radius = 0.72
	pedestal_mesh.bottom_radius = 0.82
	pedestal_mesh.height = 0.16
	pedestal.mesh = pedestal_mesh
	pedestal.position.y = 0.08
	pedestal.material_override = _make_material(Color(0.13, 0.16, 0.2), 0.4, 0.4)
	world.add_child(pedestal)
	var hero := (player.get_node("Body") as Node3D).duplicate() as Node3D
	hero.position = Vector3(0.35, 0.9, 0.0)
	hero.rotation.y = PI
	world.add_child(hero)
	var companion := get_tree().get_first_node_in_group("companions")
	if is_instance_valid(companion):
		var companion_preview := companion.duplicate() as Node3D
		companion_preview.set_script(null)
		companion_preview.remove_from_group("companions")
		companion_preview.position = Vector3(-0.72, 0.72, 0.1)
		companion_preview.rotation.y = PI
		companion_preview.scale = Vector3.ONE * 0.82
		world.add_child(companion_preview)

func _build_inventory_details(parent: Container, overlay: Control) -> void:
	var viewport_size := get_viewport().get_visible_rect().size
	var compact_layout := viewport_size.x < 900.0 or viewport_size.y < 620.0
	var details := VBoxContainer.new()
	details.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	details.add_theme_constant_override("separation", 10)
	parent.add_child(details)
	var row := HBoxContainer.new()
	details.add_child(row)
	var heading := Label.new()
	heading.text = "HERO PROFILE"
	heading.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	heading.add_theme_color_override("font_color", Color(0.94, 0.78, 0.47))
	heading.add_theme_font_size_override("font_size", 20 if compact_layout else 26)
	row.add_child(heading)
	var close := _make_menu_button("CLOSE")
	close.custom_minimum_size = Vector2(112, 44)
	close.pressed.connect(func() -> void: overlay.queue_free())
	row.add_child(close)
	var stats := Label.new()
	stats.text = "LEVEL %d     XP %d / %d     ATTACK %d     SKILL +%d     HEALTH %d / %d" % [int(player.get("level")), int(player.get("experience")), int(player.get("experience_to_next")), int(player.get("attack_damage")), int(player.get("skill_damage_bonus")), int(player.get("health")), int(player.get("max_health"))]
	stats.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	stats.add_theme_color_override("font_color", Color(0.79, 0.84, 0.91))
	details.add_child(stats)
	inventory_stats_label = stats
	var loadout := Label.new()
	loadout.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	loadout.add_theme_color_override("font_color", Color(0.52, 0.86, 1.0))
	details.add_child(loadout)
	inventory_loadout_label = loadout
	_refresh_inventory_summary()
	var section := Label.new()
	section.text = "OWNED GEAR  •  TAP TO INSPECT, THEN EQUIP"
	section.add_theme_color_override("font_color", Color(0.84, 0.68, 0.39))
	section.add_theme_font_size_override("font_size", 16 if compact_layout else 18)
	details.add_child(section)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	details.add_child(scroll)
	var grid := GridContainer.new()
	grid.columns = 1 if compact_layout else 2
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 10)
	scroll.add_child(grid)
	var info := Label.new()
	info.custom_minimum_size = Vector2(0, 60)
	info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	info.add_theme_color_override("font_color", Color(0.72, 0.83, 0.92))
	details.add_child(info)
	for index in range(owned_gear.size()):
		var item_name := str(owned_gear[index])
		var item := Button.new()
		item.text = "%02d   %s" % [index + 1, item_name.to_upper()]
		item.custom_minimum_size = Vector2(minf(245.0, viewport_size.x - 96.0), 58.0)
		item.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		item.add_theme_stylebox_override("normal", _make_panel_style(Color(0.075, 0.09, 0.12, 1.0), Color(0.35, 0.41, 0.48, 1.0)))
		item.add_theme_stylebox_override("hover", _make_panel_style(Color(0.11, 0.14, 0.18, 1.0), Color(0.81, 0.62, 0.31, 1.0)))
		item.set_meta("gear_name", item_name)
		item.pressed.connect(_select_inventory_gear.bind(item_name))
		grid.add_child(item)
		inventory_item_buttons.append(item)
	inventory_info_label = info
	var equip_button := _make_menu_button("SELECT EQUIPMENT")
	equip_button.disabled = true
	equip_button.pressed.connect(_equip_selected_gear)
	details.add_child(equip_button)
	inventory_equip_button = equip_button
	var party_title := Label.new()
	party_title.text = "PARTY"
	party_title.add_theme_color_override("font_color", Color(0.84, 0.68, 0.39))
	party_title.add_theme_font_size_override("font_size", 18)
	details.add_child(party_title)
	var party := Label.new()
	if companion_count > 0:
		party.text = "MIRA     LEVEL %d   •   XP %d / %d     •   SPIRIT BOLT" % [saved_companion_level, saved_companion_experience, saved_companion_experience_to_next]
	else:
		party.text = "No companion yet — keep clearing levels and spin for a recruit."
	party.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	party.add_theme_color_override("font_color", Color(0.75, 0.84, 0.92))
	details.add_child(party)

func _select_inventory_gear(item_name: String) -> void:
	selected_inventory_gear = item_name
	_show_gear_details(item_name)
	if is_instance_valid(inventory_equip_button):
		var slot := str(_gear_definition(item_name).get("slot", ""))
		var already_equipped := item_name in [equipped_weapon, equipped_armor, equipped_charm]
		if already_equipped:
			inventory_equip_button.text = "EQUIPPED"
		elif slot.is_empty():
			inventory_equip_button.text = "ALREADY UNLOCKED"
		else:
			inventory_equip_button.text = "EQUIP %s" % slot.to_upper()
		inventory_equip_button.disabled = slot.is_empty() or already_equipped

func _show_gear_details(item_name: String) -> void:
	var definition := _gear_definition(item_name)
	var description := str(definition.get("description", "A collected ability or reward."))
	var slot := str(definition.get("slot", ""))
	if not slot.is_empty():
		description += "\nSlot: %s." % slot.capitalize()
	if item_name == "Mira's Spirit Charm":
		description += " Increases Mira's Spirit Bolt damage by 8."
	if item_name == "Ashen Guard Coat":
		description += " Reduces incoming damage by 20%."
	if is_instance_valid(inventory_info_label):
		inventory_info_label.text = "%s\n%s" % [item_name.to_upper(), description]

func _equip_selected_gear() -> void:
	if selected_inventory_gear.is_empty() or not owned_gear.has(selected_inventory_gear):
		return
	var definition := _gear_definition(selected_inventory_gear)
	var slot := str(definition.get("slot", ""))
	if slot.is_empty():
		return
	match slot:
		"weapon":
			equipped_weapon = selected_inventory_gear
		"armor":
			equipped_armor = selected_inventory_gear
		"charm":
			equipped_charm = selected_inventory_gear
	_apply_equipment_change()
	_refresh_inventory_summary()
	_show_gear_details(selected_inventory_gear)
	if is_instance_valid(inventory_equip_button):
		inventory_equip_button.text = "EQUIPPED"
		inventory_equip_button.disabled = true
	_save_profile()

func _refresh_inventory_summary() -> void:
	if is_instance_valid(inventory_loadout_label):
		var armor_effect := " (-20% damage)" if get_equipment_damage_reduction() > 0.0 else ""
		var charm_effect := " (+8 Mira bolt damage)" if get_companion_damage_bonus() > 0 else ""
		inventory_loadout_label.text = "EQUIPPED  •  Weapon: %s  |  Armor: %s%s  |  Charm: %s%s" % [equipped_weapon, equipped_armor, armor_effect, equipped_charm if not equipped_charm.is_empty() else "None", charm_effect]
	if is_instance_valid(inventory_stats_label):
		inventory_stats_label.text = "LEVEL %d     XP %d / %d     ATTACK %d     SKILL +%d     HEALTH %d / %d" % [int(player.get("level")), int(player.get("experience")), int(player.get("experience_to_next")), int(player.get("attack_damage")), int(player.get("skill_damage_bonus")), int(player.get("health")), int(player.get("max_health"))]
	for item in inventory_item_buttons:
		if not is_instance_valid(item):
			continue
		var item_name := str(item.get_meta("gear_name", ""))
		var marker := "  ✓" if item_name in [equipped_weapon, equipped_armor, equipped_charm] else ""
		item.text = "%02d   %s%s" % [inventory_item_buttons.find(item) + 1, item_name.to_upper(), marker]

func _gear_definition(item_name: String) -> Dictionary:
	match item_name:
		"Worn Iron Sword":
			return {"slot": "weapon", "attack": 0, "skill": 0, "health": 0, "description": "Your plain starting sword. It has no bonus stats."}
		"Reinforced Starter Sword":
			return {"slot": "weapon", "attack": 10, "skill": 0, "health": 0, "description": "A sturdier sword that adds 10 attack damage."}
		"Dawnfang":
			return {"slot": "weapon", "attack": 8, "skill": 18, "health": 0, "description": "A unique sword that adds 8 attack damage and 18 special-skill damage."}
		"Plain Clothes":
			return {"slot": "armor", "attack": 0, "skill": 0, "health": 0, "description": "Your basic shirt and trousers. No defensive bonus."}
		"Ashen Guard Coat":
			return {"slot": "armor", "attack": 0, "skill": 0, "health": 0, "damage_reduction": 0.2, "description": "A heavy coat that reduces incoming damage by 20%."}
		"Vitality Charm":
			return {"slot": "charm", "attack": 0, "skill": 0, "health": 25, "description": "A protective charm that adds 25 maximum health."}
		"Mira's Spirit Charm":
			return {"slot": "charm", "attack": 0, "skill": 0, "health": 0, "companion_damage": 8, "description": "A spirit charm that strengthens Mira's Spirit Bolt."}
		_:
			return {"slot": "", "description": "This is an ability or collection item. Its effect is already unlocked."}

func _apply_equipment_change() -> void:
	var old_weapon := _gear_definition(str(player.get_meta("equipped_weapon", "Worn Iron Sword")))
	var old_charm := _gear_definition(str(player.get_meta("equipped_charm", "")))
	var new_weapon := _gear_definition(equipped_weapon)
	var new_charm := _gear_definition(equipped_charm)
	player.set("attack_damage", maxi(1, int(player.get("attack_damage")) + int(new_weapon.get("attack", 0)) - int(old_weapon.get("attack", 0))))
	player.set("skill_damage_bonus", maxi(0, int(player.get("skill_damage_bonus")) + int(new_weapon.get("skill", 0)) - int(old_weapon.get("skill", 0))))
	var health_delta := int(new_charm.get("health", 0)) - int(old_charm.get("health", 0))
	player.set("max_health", maxi(1, int(player.get("max_health")) + health_delta))
	player.set("health", clampi(int(player.get("health")) + health_delta, 1, int(player.get("max_health"))))
	player.set_meta("equipped_weapon", equipped_weapon)
	player.set_meta("equipped_charm", equipped_charm)
	player.call("_update_status")

func get_equipment_damage_reduction() -> float:
	return float(_gear_definition(equipped_armor).get("damage_reduction", 0.0))

func get_companion_damage_bonus() -> int:
	return int(_gear_definition(equipped_charm).get("companion_damage", 0))

func _make_panel_style(background: Color, border: Color) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = background
	style.border_color = border
	style.set_border_width_all(2)
	style.set_corner_radius_all(8)
	style.set_content_margin_all(10)
	return style

func _make_material(color: Color, metal: float = 0.0, rough: float = 0.72) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.metallic = metal
	material.roughness = rough
	return material

func _restart_chapter() -> void:
	get_tree().paused = false
	get_tree().reload_current_scene()

func show_player_defeat() -> void:
	game_started = false
	campaign_complete = false
	_clear_active_encounter()
	get_tree().paused = true
	if is_instance_valid(pause_button):
		pause_button.hide()
	if is_instance_valid(pause_overlay):
		pause_overlay.queue_free()
	pause_overlay = null
	var touch_controls := get_node_or_null("../HUD/TouchControls")
	if is_instance_valid(touch_controls):
		touch_controls.hide()
	var old_overlay := get_node_or_null("../HUD/DefeatOverlay")
	if is_instance_valid(old_overlay):
		old_overlay.queue_free()
	var overlay := _make_overlay("DEFEATED", "%s was defeated in Level %d. You can retry this level or choose another unlocked level." % [str(player.get("display_name")), current_level])
	overlay.name = "DefeatOverlay"
	var contents := _overlay_contents(overlay)
	var retry_button := _make_menu_button("RETRY LEVEL %d" % current_level)
	retry_button.pressed.connect(_restart_current_level)
	contents.add_child(retry_button)
	var levels_button := _make_menu_button("LEVEL SELECT")
	levels_button.pressed.connect(_return_to_level_select)
	contents.add_child(levels_button)

func _restart_current_level() -> void:
	var overlay := get_node_or_null("../HUD/DefeatOverlay")
	if is_instance_valid(overlay):
		overlay.queue_free()
	var pause := get_node_or_null("../HUD/PauseOverlay")
	if is_instance_valid(pause):
		pause.queue_free()
	get_tree().paused = false
	_start_level(current_level)

func _make_overlay(title_text: String, message_text: String) -> ColorRect:
	var overlay := ColorRect.new()
	overlay.name = "TitleOverlay"
	overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	overlay.color = Color(0.015, 0.02, 0.04, 0.78)
	overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	overlay.process_mode = Node.PROCESS_MODE_ALWAYS
	get_node("../HUD").add_child(overlay)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	overlay.add_child(center)
	var panel := PanelContainer.new()
	if title_text == "AFTER THE DEAD":
		panel.custom_minimum_size = Vector2(600, 560)
	elif title_text in ["PLAYER ACCOUNT", "CREATE ACCOUNT", "SIGN IN", "CHARACTER NAME", "VERIFY YOUR EMAIL", "ACCOUNT"]:
		panel.custom_minimum_size = Vector2(620, 510)
	elif title_text == "PARTY & GEAR":
		panel.custom_minimum_size = Vector2(620, 580)
	elif title_text == "LEVEL SELECT":
		panel.custom_minimum_size = Vector2(620, 440)
	elif title_text == "TREASURE VAULT":
		panel.custom_minimum_size = Vector2(620, 440)
	elif title_text == "LEVEL CLEARED":
		panel.custom_minimum_size = Vector2(620, 470)
	else:
		panel.custom_minimum_size = Vector2(520, 350)
	var viewport_size := get_viewport().get_visible_rect().size
	panel.custom_minimum_size = Vector2(
		minf(panel.custom_minimum_size.x, maxf(viewport_size.x - 24.0, 280.0)),
		minf(panel.custom_minimum_size.y, maxf(viewport_size.y - 24.0, 260.0))
	)
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.055, 0.075, 0.12, 0.98)
	style.border_color = Color(0.82, 0.58, 0.20, 1.0)
	style.set_border_width_all(3)
	style.set_corner_radius_all(12)
	style.set_content_margin_all(30)
	panel.add_theme_stylebox_override("panel", style)
	center.add_child(panel)
	var scroll := ScrollContainer.new()
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	panel.add_child(scroll)
	var contents := VBoxContainer.new()
	contents.name = "Contents"
	contents.add_theme_constant_override("separation", 18)
	scroll.add_child(contents)
	var title := Label.new()
	title.text = title_text
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var title_size := clampi(roundi(viewport_size.x / 16.0), 24, 36)
	title.add_theme_font_size_override("font_size", title_size if title_text == "AFTER THE DEAD" else mini(title_size, 32))
	title.add_theme_color_override("font_color", Color(1.0, 0.82, 0.38))
	contents.add_child(title)
	var message := Label.new()
	message.text = message_text
	message.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	message.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	message.add_theme_font_size_override("font_size", clampi(roundi(viewport_size.x / 22.0), 14, 18))
	contents.add_child(message)
	return overlay

func _overlay_contents(overlay: Control) -> VBoxContainer:
	return overlay.find_child("Contents", true, false) as VBoxContainer

func _make_menu_button(button_text: String) -> Button:
	var button := Button.new()
	button.text = button_text
	button.custom_minimum_size = Vector2(0, 54)
	var viewport_width := get_viewport().get_visible_rect().size.x
	button.add_theme_font_size_override("font_size", clampi(roundi(viewport_width / 24.0), 15, 21))
	return button

func show_level_up() -> void:
	if level_up_open or not game_started or campaign_complete:
		return
	level_up_open = true
	get_tree().paused = true
	var touch_controls := get_node_or_null("../HUD/TouchControls")
	if is_instance_valid(touch_controls):
		touch_controls.hide()
	var overlay := _make_overlay("LEVEL %d" % int(player.get("level")), "Choose one permanent upgrade for %s." % str(player.get("display_name")))
	overlay.name = "LevelUpOverlay"
	var contents := _overlay_contents(overlay)
	var blade_button := _make_menu_button("SWORD TRAINING  |  +5 DAMAGE")
	blade_button.pressed.connect(_choose_level_upgrade.bind("blade"))
	contents.add_child(blade_button)
	var vitality_button := _make_menu_button("VITALITY  |  +25 MAX HEALTH")
	vitality_button.pressed.connect(_choose_level_upgrade.bind("vitality"))
	contents.add_child(vitality_button)
	var agility_button := _make_menu_button("AGILITY  |  MOVE FASTER")
	agility_button.pressed.connect(_choose_level_upgrade.bind("agility"))
	contents.add_child(agility_button)

func _choose_level_upgrade(upgrade: String) -> void:
	player.call("apply_level_upgrade", upgrade)
	var overlay := get_node_or_null("../HUD/LevelUpOverlay")
	if is_instance_valid(overlay):
		overlay.queue_free()
	level_up_open = false
	if int(player.get("unspent_level_choices")) > 0:
		show_level_up()
		return
	get_tree().paused = false
	var touch_controls := get_node_or_null("../HUD/TouchControls")
	if is_instance_valid(touch_controls):
		touch_controls.show()

func show_level_reward() -> void:
	if current_level == 1:
		player.set("blue_magic_unlocked", true)
		unlocked_level = maxi(unlocked_level, 2)
		if not owned_gear.has("Blue Fire"):
			owned_gear.append("Blue Fire")
	earned_spins += 1
	reward_spin_used = false
	_save_profile()
	if is_instance_valid(pause_button):
		pause_button.hide()
	get_tree().paused = true
	var cleared_text := "Level %d cleared!\n\nYou earned 180 XP and one Treasure Spin." % current_level
	if current_level == 1:
		cleared_text = "BEEMO DEFEATED\n\nYou earned 500 XP and unlocked Blue Fire. Level 2 is now open. You earned a treasure spin."
	var overlay := _make_overlay("LEVEL CLEARED", cleared_text)
	overlay.name = "RewardOverlay"
	var contents := _overlay_contents(overlay)
	var spin_button := _make_menu_button("SPIN FOR TREASURE  •  %d" % earned_spins)
	spin_button.pressed.connect(_spin_for_reward.bind(false))
	contents.add_child(spin_button)
	var levels_button := _make_menu_button("RETURN TO LEVELS")
	levels_button.pressed.connect(_return_to_level_select)
	contents.add_child(levels_button)

func _spin_for_reward(from_treasure_room: bool) -> void:
	if earned_spins <= 0 or reward_spin_used:
		return
	reward_spin_used = true
	earned_spins -= 1
	var roll := randi_range(1, 100)
	var reward_text := ""
	var reward_name := ""
	if roll <= 20 and companion_count == 0:
		companion_count += 1
		saved_companion_level = 1
		saved_companion_experience = 0
		saved_companion_experience_to_next = 100
		_spawn_companion()
		owned_gear.append("Mira's Spirit Charm")
		reward_name = "MIRA JOINS YOUR TEAM"
		reward_text = "MIRA JOINS YOUR TEAM!\n\nShe follows you and fires spirit bolts at nearby enemies. Her Spirit Charm is in your inventory; equip it to add 8 damage to each bolt."
	elif (companion_count == 0 and roll <= 30) or (companion_count > 0 and roll <= 25):
		owned_gear.append("Dawnfang")
		reward_name = "UNIQUE GEAR: DAWNFANG"
		reward_text = "UNIQUE GEAR: DAWNFANG\n\nEquip it from CHARACTER to gain 8 attack damage and 18 special-skill damage."
	elif (companion_count == 0 and roll <= 60) or (companion_count > 0 and roll <= 60):
		owned_gear.append("Reinforced Starter Sword")
		reward_name = "REINFORCED STARTER SWORD"
		reward_text = "REINFORCED STARTER SWORD\n\nEquip it from CHARACTER to gain 10 attack damage."
	elif roll <= 85:
		owned_gear.append("Vitality Charm")
		reward_name = "VITALITY CHARM"
		reward_text = "VITALITY CHARM\n\nEquip it from CHARACTER to gain 25 maximum health."
	else:
		owned_gear.append("Ashen Guard Coat")
		reward_name = "ASHEN GUARD COAT"
		reward_text = "ASHEN GUARD COAT\n\nEquip it from CHARACTER to reduce incoming damage by 20%."
	var reward_overlay := get_node_or_null("../HUD/RewardOverlay")
	if is_instance_valid(reward_overlay):
		reward_overlay.queue_free()
	var treasure_overlay := get_node_or_null("../HUD/TreasureOverlay")
	if is_instance_valid(treasure_overlay):
		treasure_overlay.queue_free()
	await _play_treasure_spin(reward_name)
	_save_profile()
	var result := _make_overlay("REWARD WON", reward_text)
	result.name = "RewardResultOverlay"
	var next_button := _make_menu_button("RETURN TO MAIN MENU" if from_treasure_room else "RETURN TO LEVELS")
	next_button.pressed.connect(_after_treasure_spin.bind(from_treasure_room))
	_overlay_contents(result).add_child(next_button)

func _play_treasure_spin(reward_name: String) -> void:
	var overlay := _make_overlay("TREASURE SPIN", "Your reward is being decided…")
	overlay.name = "SpinAnimationOverlay"
	var contents := _overlay_contents(overlay)
	var wheel := Label.new()
	wheel.text = "✦"
	wheel.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	wheel.add_theme_font_size_override("font_size", 84)
	wheel.add_theme_color_override("font_color", Color(1.0, 0.78, 0.26))
	contents.add_child(wheel)
	var reel := Label.new()
	reel.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	reel.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	reel.custom_minimum_size = Vector2(0.0, 58.0)
	reel.add_theme_font_size_override("font_size", 22)
	reel.add_theme_color_override("font_color", Color(0.84, 0.92, 1.0))
	contents.add_child(reel)
	var candidates := ["MIRA — TEAMMATE", "DAWNFANG — UNIQUE SWORD", "REINFORCED SWORD", "VITALITY CHARM", "ASHEN GUARD COAT", "DAWNFANG — UNIQUE SWORD"]
	if companion_count > 0:
		candidates = ["DAWNFANG — UNIQUE SWORD", "REINFORCED SWORD", "VITALITY CHARM", "ASHEN GUARD COAT"]
	var spin_tween := create_tween()
	spin_tween.tween_property(wheel, "rotation", TAU * 7.0, 3.0).set_trans(Tween.TRANS_QUINT).set_ease(Tween.EASE_OUT)
	for step in range(24):
		reel.text = candidates[randi_range(0, candidates.size() - 1)]
		var progress := float(step) / 23.0
		var pause_duration := lerpf(0.055, 0.22, progress * progress)
		await get_tree().create_timer(pause_duration, true).timeout
		if not is_instance_valid(overlay):
			return
	reel.text = "★  " + reward_name + "  ★"
	reel.add_theme_color_override("font_color", Color(1.0, 0.82, 0.34))
	await get_tree().create_timer(0.45, true).timeout
	if is_instance_valid(overlay):
		overlay.queue_free()

func _after_treasure_spin(from_treasure_room: bool) -> void:
	var result := get_node_or_null("../HUD/RewardResultOverlay")
	if is_instance_valid(result):
		result.queue_free()
	get_tree().paused = false
	reward_spin_used = false
	wave_reward_opened = false
	if from_treasure_room:
		_return_to_home()
	else:
		_return_to_level_select()

func _return_to_level_select() -> void:
	get_tree().paused = false
	game_started = false
	campaign_complete = false
	_clear_active_encounter()
	for overlay_name in ["RewardOverlay", "RewardResultOverlay", "DefeatOverlay", "PauseOverlay", "ChapterSelectOverlay", "LevelSelectOverlay", "MissionBriefingOverlay"]:
		var overlay := get_node_or_null("../HUD/" + overlay_name)
		if is_instance_valid(overlay):
			overlay.queue_free()
	var touch_controls := get_node_or_null("../HUD/TouchControls")
	if is_instance_valid(touch_controls):
		touch_controls.hide()
	if is_instance_valid(pause_button):
		pause_button.hide()
	_show_level_select()

func _return_to_home() -> void:
	get_tree().paused = false
	game_started = false
	campaign_complete = false
	_clear_active_encounter()
	for overlay_name in ["RewardResultOverlay", "TreasureOverlay", "SpinAnimationOverlay", "LevelClearedOverlay", "LevelSelectOverlay", "ChapterSelectOverlay", "MissionBriefingOverlay", "InventoryOverlay", "DefeatOverlay", "PauseOverlay"]:
		var overlay := get_node_or_null("../HUD/" + overlay_name)
		if is_instance_valid(overlay):
			overlay.queue_free()
	var touch_controls := get_node_or_null("../HUD/TouchControls")
	if is_instance_valid(touch_controls):
		touch_controls.hide()
	if is_instance_valid(pause_button):
		pause_button.hide()
	_show_character_hall()

func _clear_active_encounter() -> void:
	for enemy in get_tree().get_nodes_in_group("enemies"):
		if is_instance_valid(enemy):
			enemy.queue_free()
	for effect in get_tree().get_nodes_in_group("boss_encounter_fx"):
		if is_instance_valid(effect):
			effect.queue_free()

func _spawn_companion() -> void:
	if not get_tree().get_nodes_in_group("companions").is_empty():
		return
	var companion := Node3D.new()
	companion.name = "Mira"
	companion.set_script(load("res://companion.gd"))
	companion.set("companion_level", saved_companion_level)
	companion.set("experience", saved_companion_experience)
	companion.set("experience_to_next", saved_companion_experience_to_next)
	get_parent().add_child(companion)
	companion.global_position = player.global_position + Vector3(-1.6, 0.0, 0.4)

func _load_profile() -> void:
	var profile := ConfigFile.new()
	if profile.load(PROFILE_PATH) != OK:
		return
	has_saved_profile = true
	saved_account_id = str(profile.get_value("account", "user_id", ""))
	player.set("display_name", str(profile.get_value("player", "name", "Traveler")))
	player.set("level", maxi(1, int(profile.get_value("player", "level", 1))))
	player.set("experience", maxi(0, int(profile.get_value("player", "experience", 0))))
	player.set("experience_to_next", maxi(100, int(profile.get_value("player", "experience_to_next", 100))))
	player.set("unspent_level_choices", maxi(0, int(profile.get_value("player", "unspent_level_choices", 0))))
	player.set("attack_damage", maxi(15, int(profile.get_value("player", "attack_damage", 15))))
	player.set("skill_damage_bonus", maxi(0, int(profile.get_value("player", "skill_damage_bonus", 0))))
	player.set("max_health", maxi(100, int(profile.get_value("player", "max_health", 100))))
	player.set("health", int(player.get("max_health")))
	player.set("move_speed_bonus", maxf(0.0, float(profile.get_value("player", "move_speed_bonus", 0.0))))
	companion_count = clampi(int(profile.get_value("party", "mira_count", 0)), 0, 1)
	current_level = 1
	unlocked_level = clampi(int(profile.get_value("progress", "unlocked_level", 1)), 1, 2)
	earned_spins = maxi(0, int(profile.get_value("progress", "earned_spins", 0)))
	player.set("blue_magic_unlocked", profile.get_value("progress", "blue_magic_unlocked", false) == true)
	rebirth_intro_seen = profile.get_value("progress", "rebirth_intro_seen", false) == true
	saved_companion_level = maxi(1, int(profile.get_value("party", "mira_level", 1)))
	saved_companion_experience = maxi(0, int(profile.get_value("party", "mira_experience", 0)))
	saved_companion_experience_to_next = maxi(100, int(profile.get_value("party", "mira_experience_to_next", 100)))
	var loaded_gear: Variant = profile.get_value("inventory", "gear", ["Worn Iron Sword", "Plain Clothes"])
	owned_gear.clear()
	if loaded_gear is Array:
		for item in loaded_gear:
			owned_gear.append(str(item))
	var equipment_schema := int(profile.get_value("inventory", "equipment_schema", 0))
	if equipment_schema == 0:
		# Existing prototype saves already had loot bonuses baked into their stats.
		# Remove those old cumulative bonuses before applying one equipped item per slot.
		var old_attack_bonus := 0
		var old_skill_bonus := 0
		var old_health_bonus := 0
		for item_name in owned_gear:
			var old_item := _gear_definition(str(item_name))
			old_attack_bonus += int(old_item.get("attack", 0))
			old_skill_bonus += int(old_item.get("skill", 0))
			old_health_bonus += int(old_item.get("health", 0))
		player.set("attack_damage", maxi(15, int(player.get("attack_damage")) - old_attack_bonus))
		player.set("skill_damage_bonus", maxi(0, int(player.get("skill_damage_bonus")) - old_skill_bonus))
		player.set("max_health", maxi(100, int(player.get("max_health")) - old_health_bonus))
		equipped_weapon = "Worn Iron Sword"
		if owned_gear.has("Dawnfang"):
			equipped_weapon = "Dawnfang"
		elif owned_gear.has("Reinforced Starter Sword"):
			equipped_weapon = "Reinforced Starter Sword"
		equipped_armor = "Ashen Guard Coat" if owned_gear.has("Ashen Guard Coat") else "Plain Clothes"
		equipped_charm = "Vitality Charm" if owned_gear.has("Vitality Charm") else ("Mira's Spirit Charm" if owned_gear.has("Mira's Spirit Charm") else "")
		var equipped_weapon_stats := _gear_definition(equipped_weapon)
		var equipped_charm_stats := _gear_definition(equipped_charm)
		player.set("attack_damage", int(player.get("attack_damage")) + int(equipped_weapon_stats.get("attack", 0)))
		player.set("skill_damage_bonus", int(player.get("skill_damage_bonus")) + int(equipped_weapon_stats.get("skill", 0)))
		player.set("max_health", int(player.get("max_health")) + int(equipped_charm_stats.get("health", 0)))
		player.set("health", int(player.get("max_health")))
	else:
		equipped_weapon = str(profile.get_value("inventory", "equipped_weapon", "Worn Iron Sword"))
		equipped_armor = str(profile.get_value("inventory", "equipped_armor", "Plain Clothes"))
		equipped_charm = str(profile.get_value("inventory", "equipped_charm", ""))
	player.set_meta("equipped_weapon", equipped_weapon)
	player.set_meta("equipped_charm", equipped_charm)
	player.call("_update_status")
	if equipment_schema == 0:
		_save_profile()

func _reset_profile_for_account() -> void:
	player.set("display_name", "Traveler")
	player.set("level", 1)
	player.set("experience", 0)
	player.set("experience_to_next", 100)
	player.set("unspent_level_choices", 0)
	player.set("attack_damage", 15)
	player.set("skill_damage_bonus", 0)
	player.set("max_health", 100)
	player.set("health", 100)
	player.set("move_speed_bonus", 0.0)
	player.set("blue_magic_unlocked", false)
	companion_count = 0
	saved_companion_level = 1
	saved_companion_experience = 0
	saved_companion_experience_to_next = 100
	for companion in get_tree().get_nodes_in_group("companions"):
		if is_instance_valid(companion):
			companion.queue_free()
	owned_gear = ["Worn Iron Sword", "Plain Clothes"]
	equipped_weapon = "Worn Iron Sword"
	equipped_armor = "Plain Clothes"
	equipped_charm = ""
	player.set_meta("equipped_weapon", equipped_weapon)
	player.set_meta("equipped_charm", equipped_charm)
	unlocked_level = 1
	earned_spins = 0
	rebirth_intro_seen = true
	player.call("_update_status")

func save_profile() -> void:
	_save_profile()

func _save_profile() -> void:
	var profile := ConfigFile.new()
	profile.set_value("account", "user_id", saved_account_id)
	profile.set_value("player", "name", str(player.get("display_name")))
	profile.set_value("player", "level", int(player.get("level")))
	profile.set_value("player", "experience", int(player.get("experience")))
	profile.set_value("player", "experience_to_next", int(player.get("experience_to_next")))
	profile.set_value("player", "unspent_level_choices", int(player.get("unspent_level_choices")))
	profile.set_value("player", "attack_damage", int(player.get("attack_damage")))
	profile.set_value("player", "skill_damage_bonus", int(player.get("skill_damage_bonus")))
	profile.set_value("player", "max_health", int(player.get("max_health")))
	profile.set_value("player", "move_speed_bonus", float(player.get("move_speed_bonus")))
	profile.set_value("party", "mira_count", companion_count)
	profile.set_value("party", "mira_level", saved_companion_level)
	profile.set_value("party", "mira_experience", saved_companion_experience)
	profile.set_value("party", "mira_experience_to_next", saved_companion_experience_to_next)
	profile.set_value("inventory", "gear", owned_gear)
	profile.set_value("inventory", "equipment_schema", 1)
	profile.set_value("inventory", "equipped_weapon", equipped_weapon)
	profile.set_value("inventory", "equipped_armor", equipped_armor)
	profile.set_value("inventory", "equipped_charm", equipped_charm)
	profile.set_value("progress", "unlocked_level", unlocked_level)
	profile.set_value("progress", "earned_spins", earned_spins)
	profile.set_value("progress", "blue_magic_unlocked", player.get("blue_magic_unlocked") == true)
	profile.set_value("progress", "rebirth_intro_seen", rebirth_intro_seen)
	var result := profile.save(PROFILE_PATH)
	if result != OK:
		push_warning("Could not save player progress. Error code: %d" % result)

func _start_next_wave() -> void:
	current_wave += 1
	wave_label.text = "LEVEL %d  |  %s" % [current_level, "BEEMO" if current_level == 1 else "BOSS CHALLENGE"]
	var raider := ENEMY_SCENE.instantiate() as CharacterBody3D
	raider.set("wave_level", current_level)
	if current_level == 1:
		raider.set("raider_type", "beemo")
	else:
		raider.set("raider_type", "captain")
	add_child(raider)
	var boss_side_offset := 1.8 if current_level == 1 else 0.0
	raider.global_position = Vector3(boss_side_offset, 1.62, -7.0)
	
func _build_ruined_gate() -> void:
	if gate_built:
		return
	gate_built = true
	var stone := StandardMaterial3D.new()
	stone.albedo_color = Color(0.31, 0.32, 0.39)
	stone.metallic = 0.04
	stone.roughness = 0.88
	var dark_stone := StandardMaterial3D.new()
	dark_stone.albedo_color = Color(0.17, 0.18, 0.25)
	dark_stone.metallic = 0.02
	dark_stone.roughness = 0.97
	_add_ruin_block("GateLeft", Vector3(1.1, 5.0, 1.1), Vector3(-5.0, 2.5, -11.0), stone)
	_add_ruin_block("GateRight", Vector3(1.1, 5.0, 1.1), Vector3(5.0, 2.5, -11.0), stone)
	_add_ruin_block("BrokenLintel", Vector3(7.8, 0.8, 1.2), Vector3(-0.6, 4.7, -11.0), dark_stone, Vector3(0.0, 0.0, -0.12))
	# A thick raised ring gives the entrance a ruined arch silhouette at a distance.
	var stone_arch := MeshInstance3D.new()
	stone_arch.name = "AncientGateStoneArch"
	var arch_mesh := TorusMesh.new()
	arch_mesh.inner_radius = 3.25
	arch_mesh.outer_radius = 3.78
	arch_mesh.rings = 48
	arch_mesh.ring_segments = 12
	stone_arch.mesh = arch_mesh
	stone_arch.position = Vector3(0.0, 3.55, -11.75)
	stone_arch.rotation.x = PI * 0.5
	stone_arch.material_override = stone
	add_child(stone_arch)
	_add_ruin_block("GateButtressLeft", Vector3(1.8, 6.1, 1.9), Vector3(-7.1, 3.05, -12.4), dark_stone, Vector3(0.0, 0.0, 0.035))
	_add_ruin_block("GateButtressRight", Vector3(1.8, 5.3, 1.9), Vector3(7.1, 2.65, -12.4), stone, Vector3(0.0, 0.0, -0.045))
	_add_ruin_block("FallenStone", Vector3(3.0, 0.65, 1.4), Vector3(3.2, 0.35, -8.5), stone, Vector3(0.0, 0.0, 0.17))
	_add_ruin_block("LeftCover", Vector3(2.0, 1.25, 1.6), Vector3(-7.0, 0.62, -3.0), dark_stone, Vector3(0.0, 0.15, 0.0))
	_add_ruin_block("RightCover", Vector3(2.0, 1.0, 1.7), Vector3(7.0, 0.5, -5.5), dark_stone, Vector3(0.0, -0.1, 0.0))
	_build_arena_floor(stone, dark_stone)
	_add_ruin_block("BrokenPillarLeft", Vector3(1.25, 3.2, 1.35), Vector3(-9.0, 1.6, -13.0), dark_stone, Vector3(0.0, 0.0, 0.11))
	_add_ruin_block("BrokenPillarRight", Vector3(1.0, 2.5, 1.2), Vector3(9.0, 1.25, -12.0), stone, Vector3(0.0, 0.0, -0.14))
	_build_castle_backdrop(stone, dark_stone)
	_add_torch(Vector3(-4.0, 3.1, -10.2), Color(0.36, 0.12, 0.95))
	_add_torch(Vector3(4.0, 3.1, -10.2), Color(0.08, 0.43, 1.0))
	_add_torch(Vector3(-7.8, 1.8, -2.4), Color(0.2, 0.58, 1.0))
	_add_torch(Vector3(7.8, 1.8, -6.0), Color(0.6, 0.12, 0.92))

func _clear_editor_arena_preview() -> void:
	for child in get_children():
		if child.has_meta("editor_arena_preview"):
			remove_child(child)
			child.free()
	gate_built = false
	torch_fx.clear()

func _build_castle_backdrop(stone: StandardMaterial3D, dark_stone: StandardMaterial3D) -> void:
	# Build a real segmented arch and layered fortress wall so the arena has depth
	# from the player camera instead of reading as a flat sky backdrop.
	var gate_z := -17.2
	var arch_radius := 3.9
	var arch_segments := 16
	for index in range(arch_segments + 1):
		var angle := PI - float(index) * PI / float(arch_segments)
		var arch_position := Vector3(cos(angle) * arch_radius, 0.48 + sin(angle) * arch_radius, gate_z)
		var arch_rotation := Vector3(0.0, 0.0, PI * 0.5 - angle)
		var arch_material := stone if index % 3 != 0 else dark_stone
		_add_ruin_block("SegmentedGateArch_%02d" % index, Vector3(1.03, 0.88, 1.4), arch_position, arch_material, arch_rotation)
	for side_index in range(2):
		var side: float = -1.0 if side_index == 0 else 1.0
		_add_ruin_block("GatePierBase_%s" % str(side), Vector3(1.7, 0.75, 1.8), Vector3(side * 4.05, 0.39, gate_z), dark_stone)
		_add_ruin_block("GatePier_%s" % str(side), Vector3(1.12, 5.8, 1.45), Vector3(side * 4.05, 3.2, gate_z), stone)
		_add_ruin_block("GatePierCapital_%s" % str(side), Vector3(1.55, 0.48, 1.8), Vector3(side * 4.05, 6.05, gate_z), dark_stone)
		_add_ruin_block("GateWallInner_%s" % str(side), Vector3(5.1, 7.2, 1.25), Vector3(side * 7.1, 4.05, gate_z - 0.2), dark_stone if side < 0 else stone)
		_add_ruin_block("GateWallTop_%s" % str(side), Vector3(4.6, 0.7, 1.55), Vector3(side * 7.2, 7.9, gate_z - 0.18), stone)
		# Tall, broken towers frame the violet gateway like the reference image.
		for tower_level in range(6):
			var width := 2.7 - float(tower_level) * 0.17
			var tower_y := 1.0 + float(tower_level) * 1.62
			var tower_z := gate_z - 0.85
			_add_ruin_block("GateTower_%s_%d" % [str(side), tower_level], Vector3(width, 1.7, 2.25), Vector3(side * 10.1, tower_y, tower_z), stone if tower_level % 2 == 0 else dark_stone)
		for merlon in range(3):
			var merlon_x: float = side * (9.25 + float(merlon) * 0.86)
			var merlon_height: float = 0.72 if merlon != 1 else 0.38
			_add_ruin_block("TowerMerlon_%s_%d" % [str(side), merlon], Vector3(0.62, merlon_height, 0.68), Vector3(merlon_x, 11.4, gate_z - 0.82), dark_stone)
		_add_castle_staircase(side, stone, dark_stone, gate_z)
		_add_castle_banner(Vector3(side * 5.8, 5.35, gate_z - 1.05), side)
	# Silhouette towers and a broken causeway continue toward the storm-lit keep.
	for index in range(5):
		var side: float = -1.0 if index % 2 == 0 else 1.0
		var x: float = side * (12.0 + float(index % 3) * 2.1)
		var height: float = 4.4 + float((index * 7) % 4) * 1.15
		var z: float = gate_z - 4.0 - float(index % 2) * 1.2
		_add_ruin_block("DistantKeepTower_%d" % index, Vector3(1.65, height, 1.75), Vector3(x, height * 0.5, z), stone if index % 2 == 0 else dark_stone)
		var roof := MeshInstance3D.new()
		roof.name = "BrokenTowerCrown_%d" % index
		var roof_mesh := CylinderMesh.new()
		roof_mesh.top_radius = 0.12
		roof_mesh.bottom_radius = 1.15
		roof_mesh.height = 1.65
		roof_mesh.radial_segments = 8
		roof.mesh = roof_mesh
		roof.position = Vector3(x, height + 0.8, z)
		roof.material_override = dark_stone
		add_child(roof)
	_add_ruin_block("FarCastleWall", Vector3(28.0, 2.9, 1.0), Vector3(0.0, 1.45, gate_z - 5.2), dark_stone)
	# A layered keep and faceted mountain ridge give the portal a full 3D skyline
	# when viewed from the mobile third-person camera.
	_add_ruin_block("StormKeepLowerWall", Vector3(19.0, 6.1, 3.4), Vector3(0.0, 3.05, gate_z - 16.6), dark_stone)
	_add_keep_tower("StormKeepCentralTower", 0.0, gate_z - 11.5, 18.0, 6.2, stone, dark_stone)
	_add_keep_tower("StormKeepLeftTower", -8.0, gate_z - 10.0, 12.0, 4.0, stone, dark_stone)
	_add_keep_tower("StormKeepRightTower", 8.0, gate_z - 10.0, 13.0, 4.1, stone, dark_stone)
	var mountain_materials: Array[StandardMaterial3D] = [
		_make_material(Color(0.105, 0.095, 0.17, 1.0), 0.0, 1.0),
		_make_material(Color(0.13, 0.11, 0.2, 1.0), 0.0, 1.0),
		_make_material(Color(0.085, 0.09, 0.16, 1.0), 0.0, 1.0)
	]
	for mountain_index in range(5):
		var mountain := MeshInstance3D.new()
		mountain.name = "StormRidgePeak_%d" % mountain_index
		var mountain_mesh := CylinderMesh.new()
		mountain_mesh.top_radius = 0.12
		mountain_mesh.bottom_radius = 10.0 if mountain_index % 2 == 0 else 7.8
		mountain_mesh.height = 15.0 + float((mountain_index * 7) % 5) * 2.0
		mountain_mesh.radial_segments = 6
		mountain_mesh.rings = 2
		mountain.mesh = mountain_mesh
		var mountain_x: float = -27.0 + float(mountain_index) * 13.5
		mountain.position = Vector3(mountain_x, mountain_mesh.height * 0.5 - 0.1, gate_z - 30.0 - float(mountain_index % 2) * 5.0)
		mountain.material_override = mountain_materials[mountain_index % mountain_materials.size()]
		add_child(mountain)

func _add_keep_tower(tower_name: String, x: float, z: float, height: float, width: float, stone: StandardMaterial3D, dark_stone: StandardMaterial3D) -> void:
	_add_ruin_block(tower_name, Vector3(width, height, 3.6), Vector3(x, height * 0.5, z), stone)
	var crown := MeshInstance3D.new()
	crown.name = tower_name + "BrokenCrown"
	var crown_mesh := CylinderMesh.new()
	crown_mesh.top_radius = 0.12
	crown_mesh.bottom_radius = width * 0.58
	crown_mesh.height = 2.1
	crown_mesh.radial_segments = 7
	crown.mesh = crown_mesh
	crown.position = Vector3(x, height + 1.05, z)
	crown.material_override = dark_stone
	add_child(crown)
	var slit := MeshInstance3D.new()
	slit.name = tower_name + "Window"
	var slit_mesh := BoxMesh.new()
	slit_mesh.size = Vector3(0.46, 1.75, 0.08)
	slit.mesh = slit_mesh
	slit.position = Vector3(x, height * 0.72, z - 1.84)
	slit.material_override = dark_stone
	add_child(slit)

func _add_castle_staircase(side: float, stone: StandardMaterial3D, dark_stone: StandardMaterial3D, gate_z: float) -> void:
	for step_index in range(7):
		var step_depth := 0.82
		var step_y := 0.16 + float(step_index) * 0.28
		var step_z := gate_z + 1.8 - float(step_index) * step_depth
		var step_width := 3.5 - float(step_index) * 0.12
		var step_material := stone if step_index % 2 == 0 else dark_stone
		_add_ruin_block("GateStair_%s_%d" % [str(side), step_index], Vector3(step_width, 0.38, step_depth + 0.12), Vector3(side * 6.35, step_y, step_z), step_material)
	var rail := _make_material(Color(0.22, 0.22, 0.3, 1.0), 0.06, 0.92)
	for step_index in range(4):
		var rail_y := 1.1 + float(step_index) * 0.6
		_add_ruin_block("StairRail_%s_%d" % [str(side), step_index], Vector3(0.55, 0.7, 1.1), Vector3(side * 8.4, rail_y, gate_z + 0.5 - float(step_index) * 1.4), rail)

func _add_castle_banner(flag_position: Vector3, side: float) -> void:
	var banner_pole := MeshInstance3D.new()
	banner_pole.name = "DeadlandsBannerPole"
	var pole_mesh := CylinderMesh.new()
	pole_mesh.top_radius = 0.035
	pole_mesh.bottom_radius = 0.06
	pole_mesh.height = 4.2
	banner_pole.mesh = pole_mesh
	banner_pole.position = flag_position + Vector3(0.0, 1.5, 0.0)
	banner_pole.material_override = _make_material(Color(0.34, 0.25, 0.17, 1.0), 0.52, 0.42)
	add_child(banner_pole)
	var cloth := MeshInstance3D.new()
	cloth.name = "TornOxbloodBanner"
	var cloth_mesh := ArrayMesh.new()
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var columns := 5
	var rows := 6
	for row in range(rows):
		for column in range(columns):
			var p00 := _banner_point(column, row, columns, rows, side)
			var p10 := _banner_point(column + 1, row, columns, rows, side)
			var p01 := _banner_point(column, row + 1, columns, rows, side)
			var p11 := _banner_point(column + 1, row + 1, columns, rows, side)
			var red := Color(0.25, 0.025, 0.055, 1.0) if (row + column) % 3 != 0 else Color(0.32, 0.035, 0.065, 1.0)
			_add_banner_triangle(surface, p00, p01, p11, red)
			_add_banner_triangle(surface, p00, p11, p10, red)
	surface.generate_normals()
	cloth_mesh = surface.commit()
	cloth.mesh = cloth_mesh
	var cloth_material := StandardMaterial3D.new()
	cloth_material.vertex_color_use_as_albedo = true
	cloth_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	cloth_material.roughness = 0.94
	cloth.material_override = cloth_material
	cloth.position = flag_position + Vector3(0.0, 3.25, -0.04)
	add_child(cloth)

func _banner_point(column: int, row: int, columns: int, rows: int, side: float) -> Vector3:
	var x := float(column) / columns * 1.8
	var y := -float(row) / rows * 3.0
	var wave := sin(float(column) / columns * PI * 2.0 + float(row) * 0.55) * 0.16
	if row == rows:
		y += 0.12 if column % 2 == 0 else -0.28
	return Vector3(x, y, wave * side)

func _add_banner_triangle(surface: SurfaceTool, first: Vector3, second: Vector3, third: Vector3, color: Color) -> void:
	surface.set_color(color)
	surface.add_vertex(first)
	surface.add_vertex(second)
	surface.add_vertex(third)

func _build_arena_floor(stone: StandardMaterial3D, dark_stone: StandardMaterial3D) -> void:
	# Broad, individually varied flagstones make the entire fight surface read as
	# one weathered 3D castle courtyard on both desktop and phone.
	var dais := MeshInstance3D.new()
	dais.name = "RuinedGateArenaDais"
	var dais_mesh := CylinderMesh.new()
	dais_mesh.top_radius = 12.0
	dais_mesh.bottom_radius = 12.0
	dais_mesh.height = 0.12
	dais_mesh.radial_segments = 48
	dais.mesh = dais_mesh
	dais.position = Vector3(0.0, 0.015, -5.5)
	dais.material_override = dark_stone
	add_child(dais)
	var paving := MeshInstance3D.new()
	paving.name = "HandLaidFlagstoneCourtyard"
	paving.mesh = _make_flagstone_mesh()
	var paving_material := StandardMaterial3D.new()
	paving_material.albedo_texture = FLAGSTONE_ALBEDO
	paving_material.vertex_color_use_as_albedo = true
	paving_material.roughness = 0.78
	paving_material.metallic = 0.02
	paving_material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	paving.material_override = paving_material
	add_child(paving)
	var rune_material := StandardMaterial3D.new()
	rune_material.albedo_color = Color(0.24, 0.13, 0.35, 1.0)
	rune_material.metallic = 0.48
	rune_material.roughness = 0.32
	rune_material.emission_enabled = true
	rune_material.emission = Color(0.28, 0.09, 0.62)
	rune_material.emission_energy_multiplier = 0.42
	for ring_index in range(3):
		var rune_ring := MeshInstance3D.new()
		rune_ring.name = "AncientArenaRuneRing%d" % ring_index
		var ring_mesh := TorusMesh.new()
		ring_mesh.inner_radius = 3.1 + float(ring_index) * 0.5
		ring_mesh.outer_radius = 3.16 + float(ring_index) * 0.5
		ring_mesh.rings = 64
		ring_mesh.ring_segments = 8
		rune_ring.mesh = ring_mesh
		rune_ring.rotation.x = PI * 0.5
		rune_ring.position = Vector3(0.0, 0.275, -5.5)
		rune_ring.material_override = rune_material
		add_child(rune_ring)
	var slab_positions: Array[Vector3] = [
		Vector3(-9.0, 0.105, -8.5), Vector3(-7.2, 0.105, -12.1), Vector3(-3.5, 0.105, -14.0),
		Vector3(0.5, 0.105, -14.7), Vector3(4.6, 0.105, -13.5), Vector3(8.1, 0.105, -10.7),
		Vector3(9.7, 0.105, -6.5), Vector3(8.6, 0.105, -1.5), Vector3(5.3, 0.105, 2.8),

		Vector3(0.5, 0.105, 4.6), Vector3(-4.3, 0.105, 3.3), Vector3(-8.1, 0.105, 0.0)
	]
	for index in range(slab_positions.size()):
		var slab := MeshInstance3D.new()
		slab.name = "ArenaBoundaryStone%d" % index
		var slab_mesh := BoxMesh.new()
		slab_mesh.size = Vector3(1.5, 0.16, 0.62) if index % 2 == 0 else Vector3(1.15, 0.13, 0.72)
		slab.mesh = slab_mesh
		slab.position = slab_positions[index]
		slab.rotation.y = atan2(slab.position.x, slab.position.z + 4.5)
		slab.rotation.z = 0.025 if index % 2 == 0 else -0.035
		slab.material_override = stone if index % 3 == 0 else dark_stone
		add_child(slab)
	var rubble_positions: Array[Vector3] = [
		Vector3(-7.1, 0.18, -6.8), Vector3(-5.8, 0.16, -9.1), Vector3(6.8, 0.18, -8.0),
		Vector3(7.2, 0.16, -3.2), Vector3(-7.8, 0.16, -2.4), Vector3(4.7, 0.16, 1.8)
	]
	for index in range(rubble_positions.size()):
		var rubble := MeshInstance3D.new()
		rubble.name = "ArenaRubble%d" % index
		var rubble_mesh := BoxMesh.new()
		rubble_mesh.size = Vector3(0.72, 0.28, 0.5) if index % 2 == 0 else Vector3(0.48, 0.2, 0.66)
		rubble.mesh = rubble_mesh
		rubble.position = rubble_positions[index]
		rubble.rotation = Vector3(0.08 * float(index % 3), 0.43 * float(index), 0.12 * float(index % 2))
		rubble.material_override = stone if index % 2 == 0 else dark_stone
		add_child(rubble)

func _make_flagstone_mesh() -> ArrayMesh:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rng := RandomNumberGenerator.new()
	rng.seed = 472902
	var columns := 15
	var rows := 17
	var cell_width := 1.32
	var cell_depth := 1.32
	var start_x := -float(columns) * cell_width * 0.5
	var start_z := -16.7
	var colors: Array[Color] = [Color(0.93, 0.91, 0.94), Color(0.82, 0.84, 0.91), Color(0.72, 0.76, 0.85), Color(0.88, 0.82, 0.84)]
	for row in range(rows):
		for column in range(columns):
			var center_x := start_x + (float(column) + 0.5) * cell_width + rng.randf_range(-0.045, 0.045)
			var center_z := start_z + (float(row) + 0.5) * cell_depth + rng.randf_range(-0.045, 0.045)
			var half_width := cell_width * rng.randf_range(0.435, 0.475)
			var half_depth := cell_depth * rng.randf_range(0.425, 0.47)
			var top_y := 0.25 + rng.randf_range(-0.012, 0.012)
			var nw := Vector3(center_x - half_width, top_y, center_z - half_depth)
			var sw := Vector3(center_x - half_width, top_y, center_z + half_depth)
			var se := Vector3(center_x + half_width, top_y, center_z + half_depth)
			var ne := Vector3(center_x + half_width, top_y, center_z - half_depth)
			var tint := colors[rng.randi_range(0, colors.size() - 1)].lightened(rng.randf_range(-0.06, 0.06))
			var seam := tint.darkened(0.4)
			_add_flagstone_triangle(surface, nw, sw, se, tint)
			_add_flagstone_triangle(surface, nw, se, ne, tint)
			var bottom_nw := nw - Vector3(0.0, 0.075, 0.0)
			var bottom_sw := sw - Vector3(0.0, 0.075, 0.0)
			var bottom_se := se - Vector3(0.0, 0.075, 0.0)
			var bottom_ne := ne - Vector3(0.0, 0.075, 0.0)
			_add_flagstone_triangle(surface, sw, nw, bottom_nw, seam)
			_add_flagstone_triangle(surface, sw, bottom_nw, bottom_sw, seam)
			_add_flagstone_triangle(surface, ne, se, bottom_se, seam)
			_add_flagstone_triangle(surface, ne, bottom_se, bottom_ne, seam)
			_add_flagstone_triangle(surface, nw, ne, bottom_ne, seam)
			_add_flagstone_triangle(surface, nw, bottom_ne, bottom_nw, seam)
			_add_flagstone_triangle(surface, se, sw, bottom_sw, seam)
			_add_flagstone_triangle(surface, se, bottom_sw, bottom_se, seam)
	surface.generate_normals()
	return surface.commit()

func _add_flagstone_triangle(surface: SurfaceTool, first: Vector3, second: Vector3, third: Vector3, color: Color) -> void:
	surface.set_color(color)
	# World-aligned UVs keep the stone pattern continuous across each hand-laid slab.
	surface.set_uv(Vector2(first.x * 0.22, first.z * 0.22))
	surface.add_vertex(first)
	surface.set_uv(Vector2(second.x * 0.22, second.z * 0.22))
	surface.add_vertex(second)
	surface.set_uv(Vector2(third.x * 0.22, third.z * 0.22))
	surface.add_vertex(third)

func _create_atmosphere() -> void:
	var world := WorldEnvironment.new()
	world.name = "DeadlandsAtmosphere"
	var atmosphere := Environment.new()
	var sky := Sky.new()
	var sky_colors := ProceduralSkyMaterial.new()
	sky_colors.sky_top_color = Color(0.035, 0.025, 0.12, 1.0)
	sky_colors.sky_horizon_color = Color(0.54, 0.29, 0.25, 1.0)
	sky_colors.sky_curve = 0.31
	sky_colors.ground_bottom_color = Color(0.025, 0.025, 0.055, 1.0)
	sky_colors.ground_horizon_color = Color(0.23, 0.15, 0.19, 1.0)
	sky_colors.ground_curve = 0.2
	sky_colors.energy_multiplier = 1.05
	sky.sky_material = sky_colors
	atmosphere.background_mode = Environment.BG_SKY
	atmosphere.sky = sky
	atmosphere.ambient_light_color = Color(0.36, 0.32, 0.48, 1.0)
	atmosphere.ambient_light_energy = 0.64
	atmosphere.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	atmosphere.fog_enabled = true
	atmosphere.fog_light_color = Color(0.28, 0.19, 0.29, 1.0)
	atmosphere.fog_density = 0.0018
	world.environment = atmosphere
	add_child(world)
	var sunlight := get_node_or_null("../DirectionalLight3D") as DirectionalLight3D
	if is_instance_valid(sunlight):
		sunlight.rotation = Vector3(deg_to_rad(-38.0), deg_to_rad(-28.0), deg_to_rad(-12.0))
		sunlight.light_color = Color(0.82, 0.72, 0.76)
		sunlight.light_energy = 1.15
		sunlight.shadow_enabled = true
		sunlight.directional_shadow_max_distance = 48.0
	var violet_fill := OmniLight3D.new()
	violet_fill.name = "GateVioletBounce"
	violet_fill.position = Vector3(0.0, 6.0, -16.5)
	violet_fill.light_color = Color(0.46, 0.19, 0.92)
	violet_fill.light_energy = 2.2
	violet_fill.omni_range = 17.0
	add_child(violet_fill)
	var blue_fill := OmniLight3D.new()
	blue_fill.name = "BlueFireBounce"
	blue_fill.position = Vector3(-7.0, 3.1, -7.0)
	blue_fill.light_color = Color(0.12, 0.4, 1.0)
	blue_fill.light_energy = 1.25
	blue_fill.omni_range = 12.0
	add_child(blue_fill)

func _add_ruin_block(block_name: String, size: Vector3, block_position: Vector3, material: StandardMaterial3D, block_rotation: Vector3 = Vector3.ZERO) -> void:
	var block := StaticBody3D.new()
	block.name = block_name
	block.position = block_position
	block.rotation = block_rotation
	var mesh_instance := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	mesh_instance.mesh = mesh
	mesh_instance.material_override = material
	block.add_child(mesh_instance)
	var collision := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	collision.shape = shape
	block.add_child(collision)
	add_child(block)

func _add_torch(torch_position: Vector3, flame_color: Color = Color(1.0, 0.47, 0.12)) -> void:
	var bronze := StandardMaterial3D.new()
	bronze.albedo_color = Color(0.19, 0.14, 0.12, 1.0)
	bronze.metallic = 0.72
	bronze.roughness = 0.34
	var pedestal := MeshInstance3D.new()
	pedestal.name = "CarvedBrazierPedestal"
	var pedestal_mesh := CylinderMesh.new()
	pedestal_mesh.top_radius = 0.22
	pedestal_mesh.bottom_radius = 0.35
	pedestal_mesh.height = 0.66
	pedestal_mesh.radial_segments = 8
	pedestal.mesh = pedestal_mesh
	pedestal.position = torch_position + Vector3(0.0, -0.55, 0.0)
	pedestal.material_override = bronze
	add_child(pedestal)
	var bowl := MeshInstance3D.new()
	bowl.name = "BrazierBowl"
	var bowl_mesh := CylinderMesh.new()
	bowl_mesh.top_radius = 0.38
	bowl_mesh.bottom_radius = 0.22
	bowl_mesh.height = 0.18
	bowl_mesh.radial_segments = 10
	bowl.mesh = bowl_mesh
	bowl.position = torch_position + Vector3(0.0, -0.12, 0.0)
	bowl.material_override = bronze
	add_child(bowl)
	var torch := OmniLight3D.new()
	torch.name = "RuinedGateTorchLight"
	torch.position = torch_position
	torch.light_color = flame_color
	torch.light_energy = 2.4
	torch.omni_range = 9.0
	add_child(torch)
	var flame := MeshInstance3D.new()
	flame.name = "RuinedGateFlame"
	var flame_mesh := CapsuleMesh.new()
	flame_mesh.radius = 0.16
	flame_mesh.height = 0.62
	flame.mesh = flame_mesh
	flame.position = torch_position + Vector3(0.0, -0.05, 0.0)
	var flame_material := StandardMaterial3D.new()
	flame_material.albedo_color = flame_color
	flame_material.emission_enabled = true
	flame_material.emission = flame_color
	flame_material.emission_energy_multiplier = 2.2
	flame.material_override = flame_material
	add_child(flame)
	var embers := CPUParticles3D.new()
	embers.name = "GateTorchEmbers"
	embers.position = torch_position
	embers.amount = 10
	embers.lifetime = 1.35
	embers.emitting = true
	embers.direction = Vector3(0.0, 1.0, 0.0)
	embers.spread = 24.0
	embers.gravity = Vector3(0.0, 0.32, 0.0)
	embers.initial_velocity_min = 0.25
	embers.initial_velocity_max = 0.72
	embers.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	embers.emission_sphere_radius = 0.18
	embers.scale_amount_min = 0.025
	embers.scale_amount_max = 0.055
	embers.color = flame_color.lightened(0.25)
	var ember_mesh := SphereMesh.new()
	ember_mesh.radius = 0.07
	ember_mesh.height = 0.14
	var ember_material := StandardMaterial3D.new()
	ember_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ember_material.albedo_color = flame_color
	ember_material.emission_enabled = true
	ember_material.emission = flame_color
	ember_mesh.material = ember_material
	embers.mesh = ember_mesh
	add_child(embers)
	torch_fx.append({"light": torch, "flame": flame, "phase": float(torch_fx.size()) * 1.7, "energy": 2.4})

func _animate_environment(delta: float) -> void:
	environment_time += delta
	for effect in torch_fx:
		var light := effect["light"] as OmniLight3D
		var flame := effect["flame"] as MeshInstance3D
		var phase := float(effect["phase"])
		var flicker := 0.88 + 0.12 * sin(environment_time * 8.0 + phase) + 0.06 * sin(environment_time * 15.0 + phase * 1.8)
		if is_instance_valid(light):
			light.light_energy = float(effect.get("energy", 2.4)) * flicker
		if is_instance_valid(flame):
			flame.scale = Vector3(0.92 + 0.12 * flicker, 0.88 + 0.16 * flicker, 0.92 + 0.12 * flicker)
			flame.rotation.z = sin(environment_time * 3.2 + phase) * 0.08
