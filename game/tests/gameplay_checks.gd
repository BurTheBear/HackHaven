extends SceneTree
## Use a disposable project so the checks cannot overwrite player saves.
var game: Node
var settings: Node
var echo_system: Node
var failures: Array[String] = []
var checks := 0
var baseline := false

func _initialize() -> void:
	baseline = OS.get_cmdline_user_args().has("--baseline")
	call_deferred("run")

func check(condition: bool, label: String) -> void:
	checks += 1
	if not condition:
		failures.append(label)
		push_error(label)

func _write_record_fixture(data: PackedByteArray) -> bool:
	var file := FileAccess.open(game.SAVE_PATH, FileAccess.WRITE)
	if file == null:
		push_error("Cannot write record fixture: %s" % error_string(FileAccess.get_open_error()))
		return false
	file.store_buffer(data)
	file.close()
	return true

func _make_crystal_fixture(world: Node3D) -> Node3D:
	var fixture := Node3D.new()
	fixture.name = "CrystalPersistence"
	world.add_child(fixture)
	for crystal_name in ["FirstRadius", "SecondRadius"]:
		var crystal = load("res://scripts/trigger.gd").new()
		crystal.name = crystal_name
		crystal.kind = crystal.Kind.CRYSTAL
		crystal.upgrade = game.Upgrade.PING_RADIUS
		crystal.build_visual = false
		fixture.add_child(crystal)
	return fixture

func _make_pile_fixture(world: Node3D) -> Node3D:
	var fixture := Node3D.new()
	fixture.name = "PilePersistence"
	world.add_child(fixture)
	for pile_name in ["CommittedPile", "LaterPile"]:
		var pile = load("res://scripts/trigger.gd").new()
		pile.name = pile_name
		pile.kind = pile.Kind.PEBBLES
		pile.pebble_amount = 2
		pile.build_visual = false
		fixture.add_child(pile)
	return fixture

func _make_checkpoint_fixture(world: Node3D) -> Node3D:
	var fixture := Node3D.new()
	fixture.name = "CheckpointPersistence"
	world.add_child(fixture)
	for order in [1, 5, 8]:
		var checkpoint = load("res://scripts/trigger.gd").new()
		checkpoint.name = "Checkpoint%d" % order
		checkpoint.kind = checkpoint.Kind.CHECKPOINT
		checkpoint.route_order = order
		checkpoint.position = Vector3(order * 3.0, 1.0, 0.0)
		checkpoint.build_visual = false
		fixture.add_child(checkpoint)
	return fixture

func _make_discovery_fixture(world: Node3D) -> Node3D:
	var fixture := Node3D.new()
	fixture.name = "DiscoveryPersistence"
	world.add_child(fixture)
	var names := ["ReadJournal", "UnreadJournal", "ReadLog", "UnreadLog"]
	for index in names.size():
		var discovery = load("res://scripts/trigger.gd").new()
		discovery.name = names[index]
		discovery.kind = discovery.Kind.JOURNAL if index < 2 else discovery.Kind.VOICE_LOG
		discovery.journal_index = 4 + index
		discovery.log_index = 4 + index
		discovery.build_visual = index >= 2
		fixture.add_child(discovery)
	return fixture

func run() -> void:
	game = root.get_node("Game")
	settings = root.get_node("Settings")
	echo_system = root.get_node("Echo")
	settings.reset_to_defaults()
	check(settings.damage_enabled == false or baseline, "Combat defaults off")
	var menu = load("res://scripts/menu_settings.gd").new()
	root.add_child(menu)
	var modes: OptionButton = menu._controls["damage_enabled"]
	check(modes.get_item_text(0) == "No Damage" and modes.selected == 0, "No Damage mode selected by default")
	menu._on_option(1, "damage_enabled")
	check(settings.damage_enabled, "Damage mode can be selected")
	menu._on_option(0, "damage_enabled")
	check(not settings.damage_enabled, "No Damage mode can be selected")
	menu.open()
	menu._select_tab(1, false)
	var rebind_button: Button = menu._key_buttons["ping"]
	var bindings_before_cancel: Array[InputEvent] = InputMap.action_get_events("ping")
	var pad_cancel := InputEventJoypadButton.new()
	pad_cancel.button_index = JOY_BUTTON_START
	pad_cancel.pressed = true
	check(pad_cancel.is_action_pressed("pause"), "Controller cancel fixture matches the configured menu back action")
	menu._start_waiting("ping", rebind_button)
	menu._input(pad_cancel)
	check(menu._waiting_action == "ping", "Rebind activation debounce ignores the opening controller input")
	menu._wait_start = Time.get_ticks_msec() - 200
	pad_cancel.pressed = false
	menu._input(pad_cancel)
	check(menu._waiting_action == "ping", "Rebind cancellation ignores controller button releases")
	pad_cancel.pressed = true
	menu._input(pad_cancel)
	check(menu.visible and menu._waiting_action == "" and rebind_button.has_focus() and rebind_button.text != "Press a key...", "Controller menu-back action cancels rebinding without closing settings and restores binding-button focus")
	check(InputMap.action_get_events("ping") == bindings_before_cancel, "Controller rebind cancellation preserves every keyboard and controller binding")
	menu._start_waiting("ping", rebind_button)
	menu._wait_start = Time.get_ticks_msec() - 200
	var keyboard_cancel := InputEventKey.new()
	keyboard_cancel.physical_keycode = KEY_ESCAPE
	keyboard_cancel.pressed = true
	menu._input(keyboard_cancel)
	check(menu._waiting_action == "" and menu.visible, "Keyboard Escape still cancels rebinding without closing settings")
	menu.queue_free()
	var settings_fixture := ConfigFile.new()
	settings_fixture.set_value("settings", "fov", NAN)
	settings_fixture.set_value("settings", "mouse_sensitivity", INF)
	settings_fixture.set_value("settings", "damage_enabled", {})
	settings_fixture.set_value("settings", "fps_limit", [])
	settings_fixture.set_value("settings", "volume_master", "loud")
	settings_fixture.set_value("settings", "subtitles", false)
	check(settings_fixture.save(settings.PATH) == OK, "Malformed settings fixture writes in the disposable save root")
	settings.load_settings()
	check(is_equal_approx(settings.fov, 75.0) and is_equal_approx(settings.mouse_sensitivity, 1.0), "Non-finite saved settings cannot poison camera or input values")
	check(not settings.damage_enabled and settings.fps_limit == 3 and is_equal_approx(settings.volume_master, 1.0), "Wrong-type saved settings retain their existing typed values")
	check(not settings.subtitles, "Valid settings still load alongside rejected malformed fields")
	settings_fixture = ConfigFile.new()
	settings_fixture.set_value("settings", "fov", 90)
	settings_fixture.set_value("settings", "fps_limit", 1)
	settings_fixture.set_value("settings", "damage_enabled", true)
	settings_fixture.set_value("settings", "reduce_shake", true)
	check(settings_fixture.save(settings.PATH) == OK, "Compatible typed settings fixture writes")
	settings.load_settings()
	check(is_equal_approx(settings.fov, 90.0) and settings.fps_limit == 1 and settings.damage_enabled and is_equal_approx(settings.camera_shake, 0.3), "Integer-valued float settings, typed options and legacy shake migration still load")
	settings.reset_to_defaults()
	check(DirAccess.remove_absolute(settings.PATH) == OK, "Settings fixtures clear before normal gameplay checks")
	check(DirAccess.make_dir_absolute(settings.PATH) == OK, "Blocked settings save-path fixture prepares")
	var settings_applied := [0]
	var count_settings_applied := func(): settings_applied[0] += 1
	settings.changed.connect(count_settings_applied)
	settings.fps_limit = 1
	var failed_settings_save: Variant = settings.save()
	check(failed_settings_save == false and settings_applied[0] == 1 and Engine.max_fps == 60, "Failed settings persistence reports failure but still applies the user's live option")
	check(DirAccess.remove_absolute(settings.PATH) == OK, "Blocked settings save-path fixture clears")
	var recovered_settings_save: Variant = settings.save()
	var saved_settings := ConfigFile.new()
	check(recovered_settings_save == true and saved_settings.load(settings.PATH) == OK and saved_settings.get_value("settings", "fps_limit", -1) == 1 and settings_applied[0] == 2, "Settings persistence retries successfully and saves the actual chosen value after path recovery")
	settings.changed.disconnect(count_settings_applied)
	settings.reset_to_defaults()
	check(DirAccess.remove_absolute(settings.PATH) == OK, "Recovered settings fixture clears")
	game.reset(Vector3.ZERO)
	game.start()
	var world := Node3D.new()
	root.add_child(world)
	current_scene = world
	var floor_body := StaticBody3D.new()
	var floor_shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(160, 1, 160)
	floor_shape.shape = box
	floor_body.add_child(floor_shape)
	floor_body.position.y = -0.5
	world.add_child(floor_body)
	var player = load("res://scenes/player.tscn").instantiate()
	world.add_child(player)
	player.set_physics_process(false)
	player.set_process(false)
	player.position = Vector3(60, 0, 60)
	var monster = load("res://scenes/listener.tscn").instantiate()
	world.add_child(monster)
	monster.set_physics_process(false)
	monster.set_process(false)
	monster.patrol_offset = Vector3.ZERO
	await physics_frame
	await physics_frame
	echo_system.clear()
	player.ping_cooldown = 0.0
	player.try_ping()
	var first_count: int = game.get_stat("pings")
	check(first_count == 1, "First ripple emits")
	player.try_ping()
	check(game.get_stat("pings") == first_count, "Immediate repeat blocked")
	player._actions(game.ping_cooldown - 0.01, false)
	player.try_ping()
	check(game.get_stat("pings") == first_count, "Repeat blocked just before cooldown boundary")
	player._actions(0.02, false)
	player.try_ping()
	check(game.get_stat("pings") == first_count + 1, "Ripple ready after cooldown boundary")
	player.ping_cooldown = 0.05
	player._ping_buffered = true
	player._actions(0.06, true)
	check(game.get_stat("pings") == first_count + 2, "Buffered ripple fires once when ready")
	player._actions(0.0, true)
	check(game.get_stat("pings") == first_count + 2, "Buffered ripple cannot repeat")
	# Use the upgraded cooldown for loud pings without changing the whisper cooldown.
	game.ping_cooldown = 0.8
	player.ping_cooldown = 0.0
	player.try_ping()
	check(is_equal_approx(player.ping_cooldown, 0.8), "Ripple uses upgraded cooldown")
	player.whisper_cooldown = 0.0
	player.try_whisper()
	player.try_whisper()
	check(game.get_stat("whispers") == 1, "Whisper cooldown blocks repeats")
	game.challenge = "no_ping"
	player.ping_cooldown = 0.0
	var count: int = game.get_stat("pings")
	player.try_ping()
	check(game.get_stat("pings") == count, "No-ping challenge remains enforced")
	game.challenge = ""
	# Keep a pebble from evicting an active player ripple.
	echo_system.clear()
	echo_system.emit_ping(Vector3(1, 0, 1))
	for i in 6: echo_system.emit_ping(Vector3(i, 0, 2), 10.0, true, true)
	check(echo_system._origins[0] == Vector3(1, 0, 1), "Pebble echoes preserve player ripple")
	# Repeated noise must not delay a ripple that's already on its way.
	monster._hear_delay = -1.0
	monster._deaf = 0.0
	monster._on_ping(Vector3(0, 0, -18), 22.0, true)
	check(is_equal_approx(monster._hear_delay, 1.0), "Hearing respects ripple travel time")
	monster._hear_delay = 0.4
	monster._on_ping(Vector3(10, 0, -12), 22.0, true)
	print("PENDING_DELAY=", monster._hear_delay)
	check(monster._hear_delay <= 0.4 or baseline, "Repeated sounds cannot postpone hearing")
	# Check actual movement and search so a state change alone can't pass.
	monster._heard_origin = Vector3(-10, 0, -8)
	monster._heard_lure = false
	monster._hear_delay = -1.0
	monster._hear()
	check(monster._target.is_equal_approx(Vector3(-10, 0, -8)), "Investigates the sound's origin")
	monster._alert = 0.0
	monster._do_alert(0.01)
	var initial_distance: float = monster.position.distance_to(monster._target)
	for i in 90:
		monster._physics_process(1.0 / 60.0)
		await physics_frame
	check(monster.position.distance_to(monster._target) < initial_distance - 2.0, "Monster walks toward the sound")
	monster.position = monster._target
	monster._do_investigate(0.01, 1.0)
	check(monster.mode == monster.Mode.SEARCH, "Searches after reaching sound")
	# Keep the last known position so a Listener cannot track the player through rock.
	monster._pursuing = true
	monster._seen = false
	monster._sight_check = 99.0
	monster._lose = 3.0
	monster._target = Vector3(-4, 0, -3)
	monster._update_pursuit(0.1)
	print("LOST_SIGHT_TARGET=", monster._target)
	check(monster._target == Vector3(-4, 0, -3) or baseline, "No live tracking after losing sight")
	monster._update_pursuit(3.1)
	check(not monster._pursuing, "Pursuit gives up after existing grace period")
	game.has_dagger = false
	game.pick_dagger()
	check(not game.has_dagger or baseline, "No dagger pickup with combat off")
	game.has_dagger = true
	check(not player.can_attack(), "No dagger strike with combat off")
	var hp: int = game.player_health
	game.damage_player(5)
	check(game.player_health == hp or baseline, "No health damage with combat off")
	hp = monster.health
	monster.take_damage(5)
	check(monster.health == hp or baseline, "No monster damage with combat off")
	var pickup = load("res://scripts/trigger.gd").new()
	pickup.kind = pickup.Kind.DAGGER
	world.add_child(pickup)
	check(not pickup.visible or baseline, "Dagger pickup hidden with combat off")
	check(not pickup._can_use_now() or baseline, "Dagger pickup inactive with combat off")
	settings.damage_enabled = true
	settings.changed.emit()
	check(not pickup.visible and not pickup._can_use_now(), "Combat toggle does not reopen an already-owned dagger")
	game.has_dagger = false
	settings.changed.emit()
	check(pickup.visible, "Combat toggle restores uncollected dagger")
	game.has_dagger = true
	settings.changed.emit()
	check(player.can_attack(), "Dagger strike available with combat on")
	game.player_health = game.player_max_health
	game.damage_player(2)
	check(game.player_health == game.player_max_health - 2, "Damage mode still applies player damage")
	monster.health = monster.max_health
	monster.take_damage(5)
	check(monster.health == 10, "Dagger still deals five damage")
	monster.take_damage(5)
	monster.take_damage(5)
	check(monster.is_dead, "Three five-damage hits still kill Listener")
	# Contact should still catch the player without combat; respawn must restore pebbles.
	settings.damage_enabled = false
	game.start()
	player.position = monster.position + Vector3(0.7, 0, 0)
	monster._catch_grace = 0.0
	monster._check_catch()
	check(game.state == game.State.CAUGHT, "Stealth mode retains instant catch")
	game.checkpoint_pebbles = 2
	game.pebbles = 0
	game.respawned()
	check(game.pebbles == 2 and game.state == game.State.PLAYING, "Respawn restores checkpoint inventory")
	check(not InputMap.has_action("chalk") or baseline, "Chalk/F action removed")
	var map: Control = load("res://scripts/ui_map.gd").new()
	world.add_child(map)
	map.set_process(false)
	map.player = player
	var original_position: Vector3 = player.position
	for i in map.MAX_POINTS * 2 + 3:
		player.position = Vector3(60 + i, 0, 60)
		map._record_point()
	check(map._points.size() == map.MAX_POINTS, "Map trace remains bounded after repeated wrap")
	var oldest := Vector2(60 + map.MAX_POINTS + 3, 60)
	var newest := Vector2(60 + map.MAX_POINTS * 2 + 2, 60)
	check(map._point_at(0) == oldest, "Map evicts the oldest trace point")
	check(map._point_at(map.MAX_POINTS - 1) == newest, "Map retains chronological newest point")
	player.position.x += 0.1
	map._record_point()
	check(map._point_at(0) == oldest and map._point_at(map.MAX_POINTS - 1) == newest, "Map compares movement against newest point after wrap")
	map._on_state(game.State.TITLE)
	map._record_point()
	check(map._points.size() == 1 and map._point_at(0) == Vector2(player.position.x, player.position.z), "New run clears wrapped map history")
	player.position = original_position
	map.queue_free()
	var indicators: Control = load("res://scripts/ui_indicators.gd").new()
	var redraws: Array[int] = [0]
	indicators.draw.connect(func(): redraws[0] += 1)
	world.add_child(indicators)
	indicators.set_process(false)
	await process_frame
	await process_frame
	var initial_redraws: int = redraws[0]
	indicators._process(0.1)
	await process_frame
	await process_frame
	check(redraws[0] == initial_redraws, "Empty sound indicators do not redraw every frame")
	indicators._on_alert(Vector3.ZERO)
	indicators._process(0.1)
	await process_frame
	await process_frame
	check(redraws[0] > initial_redraws, "Active sound indicators still redraw")
	var active_redraws: int = redraws[0]
	indicators._process(3.0)
	await process_frame
	await process_frame
	check(indicators._arcs.is_empty() and redraws[0] > active_redraws, "Expired sound indicators redraw once to clear")
	var cleared_redraws: int = redraws[0]
	indicators._process(0.1)
	await process_frame
	await process_frame
	check(redraws[0] == cleared_redraws, "Cleared sound indicators remain idle")
	indicators._on_alert(Vector3.ZERO)
	indicators._on_state(game.State.TITLE)
	await process_frame
	await process_frame
	check(indicators._arcs.is_empty() and redraws[0] > cleared_redraws, "Title reset explicitly clears indicator drawing")
	indicators.queue_free()
	var records := ConfigFile.new()
	records.set_value("ranks", "L0_none", "GHOST")
	records.set_value("ranks", "L1_no_ping", "SILENT")
	records.set_value("run", "best_time", 60.0)
	check(records.save(game.SAVE_PATH) == OK, "Rank record fixture saves")
	game.best_time = 60.0
	game.run_time = 42.0
	game.start()
	game.win()
	records = ConfigFile.new()
	check(records.load(game.SAVE_PATH) == OK, "Winning records remain readable")
	check(records.get_value("ranks", "L0_none", "") == "GHOST", "New best time preserves existing level rank")
	check(records.get_value("ranks", "L1_no_ping", "") == "SILENT", "New best time preserves other level challenge rank")
	check(records.get_value("run", "best_time", -1.0) == 42.0 and game.state == game.State.WON, "New best time is saved and win completes")
	var checkpoint := ConfigFile.new()
	checkpoint.set_value("save", "checkpoint_position", Vector3(3, 0, 7))
	checkpoint.set_value("save", "upgrades", 3)
	checkpoint.set_value("save", "logs_found", 2)
	checkpoint.set_value("save", "journal_found", 4)
	checkpoint.set_value("save", "stats", {"pings": 9})
	check(checkpoint.save(game.RUN_SAVE_PATH) == OK, "Malformed collection fixture saves")
	game.reset(Vector3.ZERO)
	check(game.load_save(), "Checkpoint with malformed collections still loads")
	check(game.upgrades.is_empty(), "Malformed upgrades cannot fabricate unlocks")
	check(game.logs_found.is_empty(), "Malformed logs cannot fabricate discoveries")
	check(game.journal_found.is_empty(), "Malformed journals cannot fabricate discoveries")
	check(game.checkpoint_position == Vector3(3, 0, 7) and game.get_stat("pings") == 9, "Malformed collections do not discard valid checkpoint fields")
	checkpoint.set_value("save", "upgrades", [1, 2])
	checkpoint.set_value("save", "logs_found", [3])
	checkpoint.set_value("save", "journal_found", [4])
	check(checkpoint.save(game.RUN_SAVE_PATH) == OK, "Valid collection fixture saves")
	game.reset(Vector3.ZERO)
	check(game.load_save() and game.upgrades == [1, 2] and game.logs_found == [3] and game.journal_found == [4], "Valid saved collections retain their values")
	var previous_position: Vector3 = game.checkpoint_position
	var previous_level: int = game.level_index
	for invalid_position in [Vector3(NAN, 0, 0), Vector3(INF, 0, 0), "not a position"]:
		checkpoint.set_value("save", "level_index", 1)
		checkpoint.set_value("save", "checkpoint_position", invalid_position)
		check(checkpoint.save(game.RUN_SAVE_PATH) == OK, "Invalid position fixture saves")
		check(not game.has_save(), "Invalid checkpoint position is not offered for continuation")
		check(not game.load_save() and game.checkpoint_position == previous_position and game.level_index == previous_level, "Invalid checkpoint position is rejected before changing run state")
		game.checkpoint_position = previous_position
		game.level_index = previous_level
	checkpoint.set_value("save", "level_index", previous_level)
	for valid_position in [Vector3.ZERO, previous_position]:
		checkpoint.set_value("save", "checkpoint_position", valid_position)
		check(checkpoint.save(game.RUN_SAVE_PATH) == OK and game.has_save() and game.load_save() and game.checkpoint_position == valid_position, "Finite checkpoint positions remain available and loadable")
	var previous_yaw: float = game.checkpoint_yaw
	var previous_yaw_challenge: String = game.challenge
	checkpoint.set_value("save", "level_index", 1)
	checkpoint.set_value("save", "challenge", "darkness")
	for invalid_yaw in [NAN, INF, -INF, "not a yaw", Vector3.ZERO]:
		checkpoint.set_value("save", "checkpoint_yaw", invalid_yaw)
		check(checkpoint.save(game.RUN_SAVE_PATH) == OK, "Invalid yaw fixture saves")
		var invalid_yaw_available: bool = game.has_save()
		check(not invalid_yaw_available, "Non-finite or nonnumeric checkpoint yaw is not offered for continuation")
		# Do not attempt invalid casts on the unfixed implementation.
		if not invalid_yaw_available:
			check(not game.load_save() and game.checkpoint_yaw == previous_yaw and game.level_index == previous_level and game.challenge == previous_yaw_challenge, "Invalid checkpoint yaw is rejected before mutating run state")
	checkpoint.set_value("save", "level_index", previous_level)
	checkpoint.set_value("save", "challenge", previous_yaw_challenge)
	for valid_yaw in [0, 1.25, -2.4]:
		checkpoint.set_value("save", "checkpoint_yaw", valid_yaw)
		check(checkpoint.save(game.RUN_SAVE_PATH) == OK and game.has_save() and game.load_save() and is_equal_approx(game.checkpoint_yaw, float(valid_yaw)), "Finite numeric checkpoint yaw remains loadable")
	checkpoint.erase_section_key("save", "checkpoint_yaw")
	check(checkpoint.save(game.RUN_SAVE_PATH) == OK and game.has_save() and game.load_save() and game.checkpoint_yaw == 0.0, "Legacy checkpoints without yaw retain the default facing")
	for invalid_level in [-1, 2, 1.5, "1", [], {}]:
		checkpoint.set_value("save", "level_index", invalid_level)
		checkpoint.set_value("save", "challenge", "darkness")
		check(checkpoint.save(game.RUN_SAVE_PATH) == OK, "Invalid level checkpoint fixture saves")
		var invalid_level_available: bool = game.has_save()
		check(not invalid_level_available, "Unsupported or noninteger checkpoint level is not offered for continuation")
		# Avoid invalid casts on the unfixed implementation.
		if not invalid_level_available:
			check(not game.load_save() and game.level_index == previous_level and game.challenge == previous_yaw_challenge, "Invalid checkpoint level is rejected before mutating run state")
	checkpoint.set_value("save", "challenge", previous_yaw_challenge)
	for valid_level in [0, 1]:
		checkpoint.set_value("save", "level_index", valid_level)
		check(checkpoint.save(game.RUN_SAVE_PATH) == OK and game.has_save() and game.saved_level_index() == valid_level and game.load_save() and game.level_index == valid_level, "Supported checkpoint level remains available and loads its exact level")
	checkpoint.erase_section_key("save", "level_index")
	check(checkpoint.save(game.RUN_SAVE_PATH) == OK and game.has_save() and game.load_save() and game.level_index == 0, "Legacy checkpoints without a level retain level one")
	game.level_index = previous_level
	var key_style := preload("res://scripts/ui_style.gd")
	var focus_host := Control.new()
	root.add_child(focus_host)
	var focus_buttons: Array[Button] = []
	for button_name in ["First", "Hidden", "Middle", "Last"]:
		var focus_button := Button.new()
		focus_button.name = button_name
		focus_host.add_child(focus_button)
		focus_buttons.append(focus_button)
	focus_buttons[1].hide()
	key_style.link_focus([focus_buttons[0], null, focus_buttons[1], focus_buttons[2], focus_buttons[3]])
	check(focus_buttons[0].get_node(focus_buttons[0].focus_neighbor_top) == focus_buttons[3] and focus_buttons[0].get_node(focus_buttons[0].focus_previous) == focus_buttons[3], "Upward and previous focus wrap from first to last visible control")
	check(focus_buttons[3].get_node(focus_buttons[3].focus_neighbor_bottom) == focus_buttons[0] and focus_buttons[3].get_node(focus_buttons[3].focus_next) == focus_buttons[0], "Downward and next focus wrap from last to first visible control")
	check(focus_buttons[2].get_node(focus_buttons[2].focus_neighbor_top) == focus_buttons[0] and focus_buttons[2].get_node(focus_buttons[2].focus_neighbor_bottom) == focus_buttons[3], "Interior focus skips hidden controls and non-control entries")
	key_style.link_focus([focus_buttons[0]])
	check(focus_buttons[0].get_node(focus_buttons[0].focus_neighbor_top) == focus_buttons[0] and focus_buttons[0].get_node(focus_buttons[0].focus_neighbor_bottom) == focus_buttons[0], "Single-control focus remains a closed navigation ring")
	key_style.link_focus([])
	focus_host.free()
	var original_bindings: Array[InputEvent] = InputMap.action_get_events("ping")
	var original_keys_loaded: bool = key_style._keys_loaded
	var pad_bindings: Array[InputEvent] = []
	for event in original_bindings:
		if key_style._is_pad(event):
			pad_bindings.append(event)
	var keys := ConfigFile.new()
	keys.set_value("keys", "ping", [
		42, {"type": "unknown"},
		{"type": "key", "code": 0}, {"type": "mouse", "button": 0},
		{"type": "key", "code": {}}, {"type": "mouse", "button": []},
		{"type": "key", "code": "P"}, {"type": "mouse", "button": true},
	])
	check(keys.save(key_style.KEYS_PATH) == OK, "Malformed key fixture saves")
	key_style._keys_loaded = false
	key_style.load_keys()
	check(InputMap.action_get_events("ping") == original_bindings, "Malformed saved bindings preserve working controls")
	keys.set_value("keys", "ping", [
		{"type": "key", "code": []}, {"type": "key", "code": KEY_P},
		{"type": "mouse", "button": {}}, {"type": "mouse", "button": MOUSE_BUTTON_RIGHT},
	])
	check(keys.save(key_style.KEYS_PATH) == OK, "Mixed key fixture saves")
	key_style._keys_loaded = false
	key_style.load_keys()
	var non_pad_bindings: Array[InputEvent] = []
	var restored_pads: Array[InputEvent] = []
	for event in InputMap.action_get_events("ping"):
		if key_style._is_pad(event):
			restored_pads.append(event)
		else:
			non_pad_bindings.append(event)
	check(non_pad_bindings.size() == 2 and non_pad_bindings[0] is InputEventKey and non_pad_bindings[0].physical_keycode == KEY_P and non_pad_bindings[1] is InputEventMouseButton and non_pad_bindings[1].button_index == MOUSE_BUTTON_RIGHT, "Valid saved key and mouse survive malformed neighboring entry")
	check(restored_pads == pad_bindings, "Loading saved keys preserves controller bindings")
	keys.set_value("keys", "ping", [])
	check(keys.save(key_style.KEYS_PATH) == OK, "Empty key fixture saves")
	key_style._keys_loaded = false
	key_style.load_keys()
	check(InputMap.action_get_events("ping") == pad_bindings, "Explicit empty bindings still clear keyboard and mouse")
	InputMap.action_erase_events("ping")
	for event in original_bindings:
		InputMap.action_add_event("ping", event)
	key_style._keys_loaded = original_keys_loaded
	check(DirAccess.remove_absolute(key_style.KEYS_PATH) == OK, "Key fixture is removed")
	check(DirAccess.make_dir_absolute(key_style.KEYS_PATH) == OK, "Blocked key save-path fixture prepares")
	var rebound_key := InputEventKey.new()
	rebound_key.physical_keycode = KEY_P
	key_style.rebind("ping", rebound_key)
	var key_persistence: Variant = key_style
	var failed_key_save: Variant = key_persistence.save_keys()
	check(failed_key_save == false and InputMap.action_has_event("ping", rebound_key), "Failed key persistence reports failure but keeps the live rebinding")
	check(DirAccess.remove_absolute(key_style.KEYS_PATH) == OK, "Blocked key save-path fixture clears")
	var recovered_key_save: Variant = key_persistence.save_keys()
	var saved_keys := ConfigFile.new()
	check(recovered_key_save == true and saved_keys.load(key_style.KEYS_PATH) == OK and saved_keys.get_value("keys", "ping", []) == [{"type": "key", "code": KEY_P}], "Key persistence retries successfully and records the actual keyboard binding without controller events")
	InputMap.action_erase_events("ping")
	for event in original_bindings:
		InputMap.action_add_event("ping", event)
	check(DirAccess.remove_absolute(key_style.KEYS_PATH) == OK, "Recovered key fixture clears")
	var original_particles: bool = settings.particles
	settings.particles = false
	settings.apply()
	var particle_level = load("res://scripts/level.gd").new()
	world.add_child(particle_level)
	particle_level.set_process(false)
	var trail_pebble = load("res://scenes/pebble.tscn").instantiate()
	world.add_child(trail_pebble)
	trail_pebble.set_physics_process(false)
	trail_pebble.position = Vector3(60, 2, 60)
	trail_pebble.linear_velocity = Vector3(2, 0, 0)
	check(not particle_level._motes.emitting and not trail_pebble._trail.emitting, "Disabled particle setting is respected when effects are created")
	trail_pebble._physics_process(0.0)
	check(not trail_pebble._trail.emitting, "Moving pebbles do not emit disabled trails")
	settings.particles = true
	settings.apply()
	trail_pebble._physics_process(0.0)
	echo_system.emit_ping(player.global_position, 22.0)
	echo_system._process(0.1)
	particle_level._update_motes(player, false)
	check(particle_level._motes.visible and particle_level._motes.emitting and trail_pebble._trail.emitting, "Enabled particles retain echo-lit motes and moving trails")
	settings.particles = false
	settings.apply()
	check(not particle_level._motes.visible and not particle_level._motes.emitting and not trail_pebble._trail.visible and not trail_pebble._trail.emitting, "Disabling particles immediately hides and stops both effects")
	particle_level._update_motes(player, false)
	trail_pebble._physics_process(0.0)
	check(not particle_level._motes.visible and not trail_pebble._trail.emitting, "Effect updates cannot reactivate disabled particles")
	settings.particles = true
	settings.apply()
	trail_pebble.linear_velocity = Vector3(0.5, 0, 0)
	trail_pebble._physics_process(0.0)
	check(particle_level._motes.emitting and not trail_pebble._trail.emitting, "Reenabled particles retain the existing trail speed threshold")
	trail_pebble.linear_velocity = Vector3(2, 0, 0)
	trail_pebble._fade_out()
	settings.particles = false
	settings.apply()
	settings.particles = true
	settings.apply()
	check(not trail_pebble._trail.emitting, "Changing particle settings does not restart a fading pebble trail")
	settings.particles = original_particles
	settings.apply()
	var original_cutscene_state: int = game.state
	var cutscene = load("res://scripts/ui_cutscene.gd").new()
	world.add_child(cutscene)
	cutscene.setup(player, null)
	cutscene._begin()
	cutscene.set_process(false)
	cutscene.set_process_input(false)
	var held_key := InputEventKey.new()
	held_key.physical_keycode = KEY_SPACE
	held_key.pressed = true
	cutscene._input(held_key)
	cutscene._process(0.6)
	var other_key := InputEventKey.new()
	other_key.physical_keycode = KEY_ENTER
	other_key.pressed = true
	cutscene._input(other_key)
	other_key.pressed = false
	cutscene._input(other_key)
	cutscene._process(0.39)
	check(not cutscene._skip and is_equal_approx(cutscene._hold_time, 0.99), "Releasing another key preserves skip progress without skipping early")
	cutscene._process(0.02)
	check(cutscene._skip, "A continuously held key skips after the hold threshold")
	cutscene._begin()
	var pad_button := InputEventJoypadButton.new()
	pad_button.button_index = JOY_BUTTON_A
	pad_button.pressed = true
	pad_button.device = 0
	cutscene._input(pad_button)
	pad_button.device = 1
	cutscene._input(pad_button)
	pad_button.device = 0
	pad_button.pressed = false
	cutscene._input(pad_button)
	cutscene._process(1.01)
	check(cutscene._skip, "Releasing one controller cannot cancel another controller's held button")
	cutscene._begin()
	cutscene._process(1.01)
	check(not cutscene._skip, "New cutscenes clear previously held skip inputs")
	var mouse_button := InputEventMouseButton.new()
	mouse_button.button_index = MOUSE_BUTTON_LEFT
	mouse_button.pressed = true
	cutscene._input(mouse_button)
	cutscene._process(0.6)
	mouse_button.pressed = false
	cutscene._input(mouse_button)
	cutscene._process(0.1)
	check(not cutscene._skip and is_equal_approx(cutscene._hold_time, 0.4), "Releasing the last held mouse button retains skip-progress decay")
	held_key.echo = true
	cutscene._input(held_key)
	cutscene._process(0.3)
	check(not cutscene._skip and is_zero_approx(cutscene._hold_time), "Keyboard echoes do not start a skip hold")
	cutscene._do_skip()
	await cutscene._end("checks", true)
	game.state = original_cutscene_state
	var original_camera_shake: float = settings.camera_shake
	cutscene.shake_amount = 0.1
	for shake_setting in [-0.5, 0.0, 0.3, 0.75, 1.0, 2.0]:
		settings.camera_shake = shake_setting
		settings.apply()
		var expected_shake: float = 0.1 * clampf(shake_setting, 0.0, 1.0)
		if shake_setting <= 0.4:
			expected_shake *= 0.2
		seed(918)
		var expected_horizontal := randf_range(-expected_shake, expected_shake)
		var expected_vertical := randf_range(-expected_shake, expected_shake)
		seed(918)
		cutscene._update_camera()
		check(is_equal_approx(cutscene._cam.h_offset, expected_horizontal) and is_equal_approx(cutscene._cam.v_offset, expected_vertical), "Cutscene camera respects clamped shake intensity and legacy reduction at %s" % shake_setting)
	settings.camera_shake = original_camera_shake
	settings.apply()
	var original_overlap_state: int = game.state
	var overlap_prompts: Array[int] = [0]
	var count_overlap_prompt := func(id: String) -> void:
		if id == "overlap_regression":
			overlap_prompts[0] += 1
	game.prompt_requested.connect(count_overlap_prompt)
	game.start()
	var overlap_trigger = load("res://scripts/trigger.gd").new()
	overlap_trigger.kind = overlap_trigger.Kind.HINT
	overlap_trigger.prompt_id = "overlap_regression"
	overlap_trigger.build_visual = false
	overlap_trigger.collision_layer = 0
	overlap_trigger.collision_mask = 2
	var overlap_shape := CollisionShape3D.new()
	var overlap_sphere := SphereShape3D.new()
	overlap_sphere.radius = 2.0
	overlap_shape.shape = overlap_sphere
	overlap_trigger.add_child(overlap_shape)
	world.add_child(overlap_trigger)
	overlap_trigger.global_position = player.global_position + Vector3.UP
	game.begin_cutscene()
	for frame in 3:
		await physics_frame
	check(overlap_trigger.get_overlapping_bodies().has(player), "Overlap fixture contains the actual player during the cutscene")
	check(overlap_prompts[0] == 0, "Pending spawn overlap cannot activate a trigger during a cutscene")
	game.end_cutscene()
	check(overlap_prompts[0] == 0, "Resumed spawn overlap still waits for physics synchronization")
	for frame in 3:
		await physics_frame
	check(overlap_prompts[0] == 1, "Interrupted spawn-overlap checks retry when gameplay resumes")
	game.begin_cutscene()
	game.end_cutscene()
	for frame in 3:
		await physics_frame
	check(overlap_prompts[0] == 1, "Successful spawn-overlap checks do not replay a used hint")
	game.prompt_requested.disconnect(count_overlap_prompt)
	game.state = original_overlap_state
	var original_death_checkpoint: Vector3 = game.checkpoint_position
	game.checkpoint_position = Vector3(60, 0, 60)
	var dying_listener = load("res://scenes/listener.tscn").instantiate()
	dying_listener.position = Vector3(60, 0, 80)
	world.add_child(dying_listener)
	dying_listener.set_process(false)
	dying_listener.set_physics_process(false)
	dying_listener.global_position = Vector3(61, 0, 60)
	var death_position: Vector3 = dying_listener.global_position
	var living_listener = load("res://scenes/listener.tscn").instantiate()
	living_listener.position = Vector3(60, 0, 90)
	world.add_child(living_listener)
	living_listener.set_process(false)
	living_listener.set_physics_process(false)
	living_listener.global_position = Vector3(62, 0, 60)
	dying_listener._on_player_caught()
	living_listener._on_player_caught()
	dying_listener.die()
	dying_listener._sounds_ready = false
	dying_listener._start_sounds()
	check(not dying_listener.breath.playing, "Delayed sound-bank readiness cannot restart a dead Listener's breathing")
	await create_timer(1.1).timeout
	check(dying_listener.global_position == death_position, "A respawn relocation queued before death cannot move the corpse")
	check(living_listener.global_position == living_listener._home, "Living Listeners still move away from the respawn checkpoint")
	dying_listener.global_position = death_position
	dying_listener._on_player_caught()
	await create_timer(1.1).timeout
	check(dying_listener.global_position == death_position, "Catch events after death cannot schedule corpse relocation")
	game.checkpoint_position = original_death_checkpoint
	var original_record_data := FileAccess.get_file_as_bytes(game.SAVE_PATH)
	var original_rank_level: int = game.level_index
	var original_rank_challenge: String = game.challenge
	var malformed_records := "[broken\n".to_utf8_buffer()
	check(_write_record_fixture(malformed_records), "Unreadable rank fixture saves")
	check(game.record_rank("GHOST") == "", "Unreadable rank records cannot claim a newly persisted best")
	check(FileAccess.get_file_as_bytes(game.SAVE_PATH) == malformed_records, "Rank recording does not overwrite unreadable record data")
	check(_write_record_fixture(original_record_data), "Original rank fixture restores")
	game.level_index = 1
	game.challenge = "no_ping"
	var improved_rank: String = game.record_rank("GHOST")
	var updated_records := ConfigFile.new()
	check(improved_rank == "GHOST" and updated_records.load(game.SAVE_PATH) == OK and updated_records.get_value("ranks", "L1_no_ping", "") == "GHOST" and updated_records.get_value("ranks", "L0_none", "") == "GHOST" and updated_records.get_value("run", "best_time", -1.0) == 42.0, "Successful rank improvements retain other ranks and best time")
	var before_worse_rank := FileAccess.get_file_as_bytes(game.SAVE_PATH)
	check(game.record_rank("LOUD") == "GHOST" and FileAccess.get_file_as_bytes(game.SAVE_PATH) == before_worse_rank, "Worse ranks leave the saved best unchanged")
	check(DirAccess.remove_absolute(game.SAVE_PATH) == OK and DirAccess.make_dir_absolute(game.SAVE_PATH) == OK, "Blocked rank-path fixture prepares")
	check(game.record_rank("GHOST") == "", "An inaccessible record path cannot claim a persisted rank")
	check(DirAccess.remove_absolute(game.SAVE_PATH) == OK, "Blocked rank-path fixture clears")
	var first_rank: String = game.record_rank("GHOST")
	var first_records := ConfigFile.new()
	check(first_rank == "GHOST" and first_records.load(game.SAVE_PATH) == OK and first_records.get_value("ranks", "L1_no_ping", "") == "GHOST", "Missing record files still allow the first rank to be saved")
	var original_best_time: float = game.best_time
	var original_new_best: bool = game.new_best
	var original_win_time: float = game.run_time
	var original_win_state: int = game.state
	check(_write_record_fixture(malformed_records), "Unreadable best-time fixture saves")
	game.best_time = 60.0
	game.run_time = 30.0
	game.new_best = false
	game.start()
	game.win()
	check(game.best_time == 60.0 and not game.new_best and game.state == game.State.WON, "Unreadable records cannot claim a saved best time but still complete the win")
	check(FileAccess.get_file_as_bytes(game.SAVE_PATH) == malformed_records, "Failed best-time recording preserves unreadable file data")
	check(DirAccess.remove_absolute(game.SAVE_PATH) == OK and DirAccess.make_dir_absolute(game.SAVE_PATH) == OK, "Blocked best-time path fixture prepares")
	game.best_time = -1.0
	game.new_best = false
	game.start()
	game.win()
	check(game.best_time == -1.0 and not game.new_best and game.state == game.State.WON, "Inaccessible records cannot claim a first saved best time but still complete the win")
	check(DirAccess.remove_absolute(game.SAVE_PATH) == OK, "Blocked best-time path fixture clears")
	game.start()
	game.win()
	var first_time_records := ConfigFile.new()
	check(first_time_records.load(game.SAVE_PATH) == OK and first_time_records.get_value("run", "best_time", -1.0) == 30.0 and game.best_time == 30.0 and game.new_best, "First best time is announced only when its record is saved")
	game.best_time = original_best_time
	game.new_best = original_new_best
	game.run_time = original_win_time
	game.state = original_win_state
	check(_write_record_fixture(original_record_data), "Record fixtures restore their original data")
	game.level_index = original_rank_level
	game.challenge = original_rank_challenge
	var original_flash_damage: bool = settings.damage_enabled
	settings.damage_enabled = true
	settings.apply()
	var flash_listener = load("res://scenes/listener.tscn").instantiate()
	flash_listener.position = Vector3(30, 0, 30)
	world.add_child(flash_listener)
	flash_listener.set_process(false)
	flash_listener.set_physics_process(false)
	flash_listener.take_damage(flash_listener.max_health)
	flash_listener._process(0.0)
	var initial_flash: Color = flash_listener._material.get_shader_parameter("echo_color")
	check(initial_flash.is_equal_approx(Color(1.6, 1.6, 1.6)), "Lethal hits retain their initial visual hit flash")
	flash_listener._process(0.1)
	var fading_flash: Color = flash_listener._material.get_shader_parameter("echo_color")
	var expected_flash: Color = (flash_listener.RED * 0.6).lerp(Color(1.6, 1.6, 1.6), 0.6)
	check(fading_flash.is_equal_approx(expected_flash), "Dead Listener hit flashes fade at the existing rate without physics updates")
	flash_listener._process(0.2)
	var settled_flash: Color = flash_listener._material.get_shader_parameter("echo_color")
	check(settled_flash.is_equal_approx(flash_listener.RED * 0.6), "Dead Listener hit flashes clear instead of staying permanently bright")
	living_listener.global_position = Vector3(30, 0, 35)
	living_listener.take_damage(1)
	living_listener._physics_process(0.1)
	living_listener._process(0.1)
	check(is_equal_approx(living_listener._flash, 0.6), "Living Listener flashes decay once per frame, not once per callback")
	settings.damage_enabled = original_flash_damage
	settings.apply()
	var original_smoothing: float = settings.mouse_smoothing
	settings.mouse_smoothing = 1.0
	# Headless runs cannot capture the mouse; seed the accumulated rotation from an 80/40px motion.
	player.rotation.y = 0.0
	player.head.rotation.x = 0.0
	player._look_pending = Vector2(-0.2, -0.1)
	player._apply_smoothed_look(0.1)
	var expected_look: Vector2 = Vector2(-0.2, -0.1) * (1.0 - exp(-0.8))
	check(is_equal_approx(player.rotation.y, expected_look.x) and is_equal_approx(player.head.rotation.x, expected_look.y), "Ordinary smoothed input still rotates the view at the configured rate")
	player._look_pending = Vector2(-0.2, -0.1)
	player.respawn(Vector3(60, 0, 60), 0.75)
	player._apply_smoothed_look(0.1)
	check(is_equal_approx(player.rotation.y, 0.75) and is_zero_approx(player.head.rotation.x), "Respawn yaw and level view do not drift from pre-respawn smoothed input")
	player._look_pending = Vector2(-0.2, -0.1)
	player.rotation.y = -0.4
	player.head.rotation.x = 0.2
	player.respawn(Vector3(60, 0, 60))
	player._apply_smoothed_look(0.1)
	check(is_equal_approx(player.rotation.y, -0.4) and is_equal_approx(player.head.rotation.x, 0.2), "Respawn without a saved yaw retains the current view but discards stale mouse motion")
	var hiding_spot := Area3D.new()
	hiding_spot.position = Vector3(61, 1, 60)
	hiding_spot.collision_layer = 0
	hiding_spot.collision_mask = 2
	hiding_spot.set_meta("yaw", 90.0)
	hiding_spot.add_to_group("hiding_spot")
	var hiding_shape := CollisionShape3D.new()
	var hiding_box := BoxShape3D.new()
	hiding_box.size = Vector3(4, 3, 4)
	hiding_shape.shape = hiding_box
	hiding_spot.add_child(hiding_shape)
	world.add_child(hiding_spot)
	for _frame in 3:
		await physics_frame
	check(player._find_hiding_spot() == hiding_spot, "Hiding fixture overlaps the real player body")
	player._look_pending = Vector2(-0.2, -0.1)
	Input.action_press("interact")
	await physics_frame
	player._update_hiding(true)
	Input.action_release("interact")
	player._apply_smoothed_look(0.1)
	check(player.is_hidden() and player.global_position.is_equal_approx(Vector3(61, 0, 60)) and is_equal_approx(player.rotation.y, PI / 2.0) and is_zero_approx(player.head.rotation.x), "Entering a hiding spot keeps its scripted facing without pre-entry smoothed-look drift")
	var before_hiding_look := Vector2(player.rotation.y, player.head.rotation.x)
	player._look_pending = Vector2(-0.2, -0.1)
	player._apply_smoothed_look(0.1)
	check(is_equal_approx(player.rotation.y, before_hiding_look.x + expected_look.x) and is_equal_approx(player.head.rotation.x, before_hiding_look.y + expected_look.y), "New mouse motion still turns the view normally while hiding")
	player.respawn(Vector3(60, 0, 60))
	hiding_spot.queue_free()
	settings.mouse_smoothing = original_smoothing
	var original_saved_challenge: String = game.challenge
	for saved_challenge in ["", "no_ping", "one_pebble", "darkness"]:
		game.challenge = saved_challenge
		game.save_checkpoint()
		game.challenge = "darkness" if saved_challenge == "" else ""
		check(game.load_save() and game.challenge == saved_challenge and game._rank_key() == "L%d_%s" % [game.level_index, "none" if saved_challenge == "" else saved_challenge], "Checkpoint restores challenge '%s' and its rank category across sessions" % saved_challenge)
		if saved_challenge == "no_ping":
			var before_saved_ping: int = game.get_stat("pings")
			player.ping_cooldown = 0.0
			player.try_ping()
			check(game.get_stat("pings") == before_saved_ping, "Continued no-ping challenge still blocks loud pings")
		elif saved_challenge == "one_pebble":
			var before_saved_max: int = game.max_pebbles
			var before_saved_pebbles: int = game.pebbles
			game.max_pebbles = 5
			game.pebbles = 3
			player._enforce_one_pebble()
			check(game.max_pebbles == 1 and game.pebbles == 1, "Continued one-pebble challenge still enforces its inventory limit")
			game.max_pebbles = before_saved_max
			game.pebbles = before_saved_pebbles
		elif saved_challenge == "darkness":
			echo_system._step_glow = 0.0
			echo_system.step()
			check(echo_system._step_glow == 0.0, "Continued darkness challenge still disables step glow")
	var challenge_fixture := ConfigFile.new()
	check(challenge_fixture.load(game.RUN_SAVE_PATH) == OK, "Challenge checkpoint fixture remains readable")
	challenge_fixture.erase_section_key("save", "challenge")
	check(challenge_fixture.save(game.RUN_SAVE_PATH) == OK, "Legacy challenge checkpoint fixture saves")
	game.challenge = "no_ping"
	check(game.load_save() and game.challenge == "no_ping", "Legacy checkpoints without a challenge retain the current choice")
	for invalid_challenge in ["unknown_challenge", 7]:
		challenge_fixture.set_value("save", "challenge", invalid_challenge)
		check(challenge_fixture.save(game.RUN_SAVE_PATH) == OK, "Invalid challenge checkpoint fixture saves")
		check(game.load_save() and game.challenge == "no_ping", "Invalid checkpoint challenges cannot replace the current choice")
	game.challenge = original_saved_challenge
	game.clear_save()
	var vocal_listener = load("res://scenes/listener.tscn").instantiate()
	world.add_child(vocal_listener)
	vocal_listener.set_process(false)
	vocal_listener.set_physics_process(false)
	var sound_bank: Node = root.get_node("Sfx")
	vocal_listener._sniff()
	check(vocal_listener._mouth.playing and vocal_listener._mouth.stream == sound_bank.call("stream", "sniff"), "Living Listeners still play their sniff through the mouth channel")
	vocal_listener._gave_chase = true
	vocal_listener._end_search()
	check(vocal_listener._mouth.playing and vocal_listener._mouth.stream == sound_bank.call("stream", "exhale"), "Living Listeners still exhale after giving up their search")
	vocal_listener.die()
	check(not vocal_listener._mouth.playing, "Listener death stops the mouth sound along with other living audio")
	var original_pile_pebbles: int = game.pebbles
	var original_pile_max: int = game.max_pebbles
	var original_pile_checkpoint: int = game.checkpoint_pebbles
	var original_pile_catches: int = game.times_caught
	var original_pile_state: int = game.state
	game.max_pebbles = 5
	game.checkpoint_pebbles = 1
	game.pebbles = 1
	game.start()
	var restart_pile = load("res://scripts/trigger.gd").new()
	restart_pile.kind = restart_pile.Kind.PEBBLES
	restart_pile.build_visual = false
	world.add_child(restart_pile)
	restart_pile._activate()
	check(game.pebbles == 3 and restart_pile._used and not restart_pile.visible, "Pebble pile pickup adds inventory and hides the consumed pile")
	game.respawned()
	check(game.pebbles == 1 and not restart_pile._used and restart_pile.visible and restart_pile._can_use_now(), "Manual checkpoint restart restores uncommitted piles with the checkpoint inventory")
	var catch_pile = load("res://scripts/trigger.gd").new()
	catch_pile.kind = catch_pile.Kind.PEBBLES
	catch_pile.build_visual = false
	world.add_child(catch_pile)
	catch_pile._activate()
	game.catch_player()
	check(not catch_pile._used and catch_pile.visible, "Listener catches still restore uncommitted pebble piles immediately")
	game.respawned()
	catch_pile._activate()
	game.checkpoint_pebbles = game.pebbles
	game.checkpoint_reached.emit()
	game.respawned()
	check(catch_pile._used and not catch_pile.visible and game.pebbles == 3, "Checkpoint-committed piles stay consumed when their collected inventory is restored")
	game.pebbles = original_pile_pebbles
	game.max_pebbles = original_pile_max
	game.checkpoint_pebbles = original_pile_checkpoint
	game.times_caught = original_pile_catches
	game.state = original_pile_state
	var original_no_flash: bool = settings.no_flash
	var original_no_flash_damage: bool = settings.damage_enabled
	settings.damage_enabled = true
	settings.no_flash = false
	var no_flash_listener = load("res://scenes/listener.tscn").instantiate()
	world.add_child(no_flash_listener)
	no_flash_listener.set_process(false)
	no_flash_listener.set_physics_process(false)
	no_flash_listener._pulse = 0.4
	no_flash_listener._process(0.0)
	var unflashed_color: Color = no_flash_listener._material.get_shader_parameter("echo_color")
	no_flash_listener.take_damage(1)
	no_flash_listener._process(0.0)
	var default_hit_color: Color = no_flash_listener._material.get_shader_parameter("echo_color")
	check(default_hit_color.is_equal_approx(Color(1.6, 1.6, 1.6)), "Default combat mode still displays the white Listener hit flash")
	settings.no_flash = true
	no_flash_listener._process(0.0)
	var accessible_hit_color: Color = no_flash_listener._material.get_shader_parameter("echo_color")
	check(accessible_hit_color.is_equal_approx(unflashed_color) and no_flash_listener.health == no_flash_listener.max_health - 1, "No flashing suppresses the white hit effect without hiding the normal outline or preventing damage")
	no_flash_listener._process(0.3)
	var decayed_accessible_color: Color = no_flash_listener._material.get_shader_parameter("echo_color")
	settings.no_flash = false
	no_flash_listener._process(0.0)
	var reenabled_color: Color = no_flash_listener._material.get_shader_parameter("echo_color")
	check(is_zero_approx(no_flash_listener._flash) and reenabled_color.is_equal_approx(decayed_accessible_color), "Disabled hit flashes still expire rather than replaying when the option changes")
	settings.no_flash = true
	no_flash_listener.take_damage(no_flash_listener.max_health)
	no_flash_listener._process(0.0)
	var accessible_death_color: Color = no_flash_listener._material.get_shader_parameter("echo_color")
	check(accessible_death_color.is_equal_approx(no_flash_listener.RED * 0.6), "No flashing also suppresses lethal-hit flashes while retaining the dead outline")
	settings.no_flash = original_no_flash
	settings.damage_enabled = original_no_flash_damage
	var nav_cave := CSGCombiner3D.new()
	nav_cave.name = "Cave"
	var nav_floor := CSGBox3D.new()
	nav_floor.size = Vector3(10, 1, 10)
	nav_floor.position.y = -0.5
	nav_cave.add_child(nav_floor)
	world.add_child(nav_cave)
	var nav_map: RID = world.get_world_3d().navigation_map
	var original_nav_active: bool = NavigationServer3D.map_is_active(nav_map)
	NavigationServer3D.map_set_active(nav_map, false)
	var timed_out_nav = load("res://scripts/ai_nav.gd").new()
	world.add_child(timed_out_nav)
	for _frame in 240:
		await physics_frame
	check(is_instance_valid(timed_out_nav._region) and timed_out_nav._region.navigation_mesh.get_polygon_count() > 0, "Navigation timeout fixture bakes real walkable geometry")
	check(not timed_out_nav.nav_ready, "Unsynchronized navigation map is not reported ready after the synchronization timeout")
	check(timed_out_nav.find_path(Vector3(-2, 0, 0), Vector3(2, 0, 0)).is_empty(), "Timed-out navigation retains the documented straight-line fallback")
	if is_instance_valid(timed_out_nav._region):
		timed_out_nav._region.queue_free()
	timed_out_nav.queue_free()
	NavigationServer3D.map_set_active(nav_map, true)
	await physics_frame
	await physics_frame
	var synchronized_nav = load("res://scripts/ai_nav.gd").new()
	world.add_child(synchronized_nav)
	for _frame in 240:
		await physics_frame
		if synchronized_nav.nav_ready:
			break
	check(synchronized_nav.nav_ready and synchronized_nav.find_path(Vector3(-2, 0, 0), Vector3(2, 0, 0)).size() >= 2, "Synchronized navigation still becomes ready and returns an actual floor path")
	if is_instance_valid(synchronized_nav._region):
		synchronized_nav._region.queue_free()
	synchronized_nav.queue_free()
	NavigationServer3D.map_set_active(nav_map, original_nav_active)
	game.reset(Vector3(60, 0, 60))
	game.start()
	var crystal_fixture := _make_crystal_fixture(world)
	var first_radius = crystal_fixture.get_node("FirstRadius")
	first_radius._activate()
	var saved_crystal_radius: float = game.ping_radius
	check(game.crystals_found == 1 and game.upgrades == [game.Upgrade.PING_RADIUS] and not first_radius.visible, "First radius crystal applies its upgrade and is consumed")
	game.save_checkpoint()
	check(game.has_save(), "Collected crystal checkpoint saves")
	crystal_fixture.queue_free()
	await process_frame
	game.reset(Vector3.ZERO)
	crystal_fixture = _make_crystal_fixture(world)
	first_radius = crystal_fixture.get_node("FirstRadius")
	var second_radius = crystal_fixture.get_node("SecondRadius")
	check(game.load_save(), "Collected crystal checkpoint continues into freshly created pickup nodes")
	game.start()
	check(first_radius._used and not first_radius.visible and not first_radius._can_use_now() and second_radius.visible and second_radius._can_use_now(), "Continuation hides only the exact collected crystal, not a different crystal with the same upgrade")
	first_radius._activate()
	check(game.crystals_found == 1 and is_equal_approx(game.ping_radius, saved_crystal_radius) and game.upgrades.size() == 1, "Saved crystals cannot duplicate their upgrade or collection count after continuation")
	second_radius._activate()
	check(game.crystals_found == 2 and is_equal_approx(game.ping_radius, saved_crystal_radius * 1.2) and game.upgrades.size() == 2, "An uncollected same-kind crystal still grants its separate upgrade")
	crystal_fixture.queue_free()
	await process_frame
	game.reset(Vector3.ZERO)
	crystal_fixture = _make_crystal_fixture(world)
	check(crystal_fixture.get_node("FirstRadius")._can_use_now() and crystal_fixture.get_node("SecondRadius")._can_use_now(), "A fresh run does not inherit consumed crystal identities from the previous run")
	var legacy_crystals := ConfigFile.new()
	check(legacy_crystals.load(game.RUN_SAVE_PATH) == OK, "Legacy crystal checkpoint fixture loads")
	if legacy_crystals.has_section_key("save", "collected_crystals"):
		legacy_crystals.erase_section_key("save", "collected_crystals")
	check(legacy_crystals.save(game.RUN_SAVE_PATH) == OK and game.load_save() and is_equal_approx(game.ping_radius, saved_crystal_radius) and game.crystals_found == 1, "Legacy checkpoints without crystal identities still retain their saved upgrades and counts")
	game.clear_save()
	var original_dagger_damage: bool = settings.damage_enabled
	settings.damage_enabled = true
	game.reset(Vector3(60, 0, 60))
	game.start()
	var dagger_events := [0]
	var count_daggers := func(): dagger_events[0] += 1
	game.dagger_picked.connect(count_daggers)
	game.pick_dagger()
	game.pick_dagger()
	check(game.has_dagger and game.get_stat("daggers_found") == 1 and dagger_events[0] == 1, "Already-owned daggers cannot repeat ownership notifications or discovery statistics")
	game.save_checkpoint()
	game.reset(Vector3.ZERO)
	var continued_dagger = load("res://scripts/trigger.gd").new()
	continued_dagger.kind = continued_dagger.Kind.DAGGER
	continued_dagger.build_visual = false
	world.add_child(continued_dagger)
	check(game.load_save(), "Dagger ownership checkpoint continues")
	game.start()
	check(not continued_dagger.visible and not continued_dagger._can_use_now(), "Continued dagger ownership hides and disables a fresh dagger pickup")
	continued_dagger._activate()
	check(game.get_stat("daggers_found") == 1 and dagger_events[0] == 1, "Reentering an already-owned dagger pickup cannot duplicate its saved discovery")
	game.reset(Vector3.ZERO)
	game.start()
	check(continued_dagger.visible and continued_dagger._can_use_now(), "Fresh run state reopens unconsumed dagger pickups after clearing ownership")
	continued_dagger._activate()
	check(game.has_dagger and game.get_stat("daggers_found") == 1 and dagger_events[0] == 2 and continued_dagger._used and not continued_dagger.visible, "Fresh dagger pickup still grants ownership once and consumes the pickup")
	game.dagger_picked.disconnect(count_daggers)
	settings.damage_enabled = original_dagger_damage
	settings.apply()
	game.clear_save()
	game.reset(Vector3(60, 0, 60))
	game.pebbles = 1
	game.start()
	var pile_fixture := _make_pile_fixture(world)
	pile_fixture.get_node("CommittedPile")._activate()
	game.reach_checkpoint(Vector3(60, 0, 60), 0.0)
	check(game.checkpoint_pebbles == 3 and game.has_save(), "Collected pile inventory commits to a checkpoint")
	pile_fixture.queue_free()
	await process_frame
	game.reset(Vector3.ZERO)
	pile_fixture = _make_pile_fixture(world)
	var committed_pile = pile_fixture.get_node("CommittedPile")
	var later_pile = pile_fixture.get_node("LaterPile")
	check(game.load_save(), "Pile checkpoint loads into newly created pickup nodes")
	game.start()
	check(committed_pile._used and not committed_pile.visible and not committed_pile._can_use_now() and later_pile.visible, "Continuation preserves the consumed checkpoint pile but leaves uncollected piles available")
	committed_pile._activate()
	check(game.pebbles == 3, "Continuing cannot collect stones already included in checkpoint inventory twice")
	later_pile._activate()
	check(game.pebbles == 5, "A separate uncommitted pile still adds its stones")
	game.catch_player()
	game.respawned()
	check(game.pebbles == 3 and not committed_pile.visible and committed_pile._used and later_pile.visible and later_pile._can_use_now(), "Catch restoration keeps saved piles consumed while restoring post-checkpoint piles")
	later_pile._activate()
	game.respawned()
	check(game.pebbles == 3 and later_pile.visible and later_pile._can_use_now() and not committed_pile.visible, "Manual restart also restores only post-checkpoint piles after continuation")
	var legacy_piles := ConfigFile.new()
	check(legacy_piles.load(game.RUN_SAVE_PATH) == OK, "Legacy pile checkpoint fixture loads")
	if legacy_piles.has_section_key("save", "collected_piles"):
		legacy_piles.erase_section_key("save", "collected_piles")
	check(legacy_piles.save(game.RUN_SAVE_PATH) == OK and game.load_save() and game.pebbles == 3 and committed_pile._can_use_now() and later_pile._can_use_now(), "Legacy checkpoints without pile identities preserve inventory and previous pickup availability")
	game.clear_save()
	game.reset(Vector3.ZERO)
	game.start()
	var checkpoint_fixture := _make_checkpoint_fixture(world)
	checkpoint_fixture.get_node("Checkpoint5")._activate()
	var saved_checkpoint_position: Vector3 = game.checkpoint_position
	var saved_checkpoint := ConfigFile.new()
	check(saved_checkpoint.load(game.RUN_SAVE_PATH) == OK, "Later route checkpoint fixture saves")
	checkpoint_fixture.queue_free()
	await process_frame
	game.reset(Vector3.ZERO)
	checkpoint_fixture = _make_checkpoint_fixture(world)
	check(game.load_save(), "Later route checkpoint continues into newly created triggers")
	game.start()
	var earlier_checkpoint = checkpoint_fixture.get_node("Checkpoint1")
	check(not earlier_checkpoint._can_use_now(), "Continuation prevents a lower-order checkpoint from replacing the saved later checkpoint")
	earlier_checkpoint._activate()
	check(game.checkpoint_position.is_equal_approx(saved_checkpoint_position), "Backtracking after continuation preserves the saved respawn position")
	checkpoint_fixture.get_node("Checkpoint8")._activate()
	check(game.checkpoint_position.is_equal_approx(Vector3(24, 0.1, 0)) and not checkpoint_fixture.get_node("Checkpoint5")._can_use_now(), "Continuing still allows forward checkpoint progression and rejects backtracking afterward")
	# Older saves contain the respawn transform but no explicit checkpoint route order.
	if saved_checkpoint.has_section_key("save", "checkpoint_order"):
		saved_checkpoint.erase_section_key("save", "checkpoint_order")
	check(saved_checkpoint.save(game.RUN_SAVE_PATH) == OK, "Legacy route checkpoint fixture writes")
	checkpoint_fixture.queue_free()
	await process_frame
	game.reset(Vector3.ZERO)
	checkpoint_fixture = _make_checkpoint_fixture(world)
	check(game.load_save() and not checkpoint_fixture.get_node("Checkpoint1")._can_use_now() and checkpoint_fixture.get_node("Checkpoint8")._can_use_now(), "Legacy checkpoint transforms also restore route ordering without blocking forward progression")
	game.clear_save()
	game.reset(Vector3.ZERO)
	game.start()
	var checkpoint_messages: Array[String] = []
	var capture_checkpoint_message := func(text: String): checkpoint_messages.append(text)
	game.subtitle.connect(capture_checkpoint_message)
	check(DirAccess.make_dir_absolute(game.RUN_SAVE_PATH) == OK, "Blocked checkpoint save-path fixture prepares")
	var failed_checkpoint_position := Vector3(7, 0.1, -9)
	game.pebbles = 2
	game.reach_checkpoint(failed_checkpoint_position, 1.25)
	var failed_checkpoint_save: Variant = game.save_checkpoint()
	check(failed_checkpoint_save == false and not game.has_save(), "Checkpoint write failure is reported rather than claiming persisted progress")
	check(checkpoint_messages.any(func(text: String): return text.contains("could not be saved")), "Failed checkpoint persistence notifies the player")
	game.pebbles = 0
	game.respawned()
	check(game.checkpoint_position == failed_checkpoint_position and is_equal_approx(game.checkpoint_yaw, 1.25) and game.pebbles == 2 and game.state == game.State.PLAYING, "A failed disk write preserves the usable in-memory checkpoint")
	check(DirAccess.remove_absolute(game.RUN_SAVE_PATH) == OK, "Blocked checkpoint save-path fixture clears")
	checkpoint_messages.clear()
	var successful_checkpoint_save: Variant = game.save_checkpoint()
	var recovered_checkpoint := ConfigFile.new()
	check(successful_checkpoint_save == true and recovered_checkpoint.load(game.RUN_SAVE_PATH) == OK and recovered_checkpoint.get_value("save", "checkpoint_position", Vector3.ZERO) == failed_checkpoint_position and recovered_checkpoint.get_value("save", "pebbles", 0) == 2, "Checkpoint persistence can retry successfully after the path recovers")
	game.reach_checkpoint(Vector3(8, 0.1, -10), 0.5)
	check(checkpoint_messages.is_empty() and game.has_save(), "Successful checkpoint writes do not show a failure notification")
	game.subtitle.disconnect(capture_checkpoint_message)
	game.clear_save()
	game.reset(Vector3.ZERO)
	game.start()
	var discovery_fixture := _make_discovery_fixture(world)
	discovery_fixture.get_node("ReadJournal")._activate()
	discovery_fixture.get_node("ReadLog")._play_log()
	game.reach_checkpoint(Vector3.ZERO, 0.0)
	check(game.journal_found == [4] and game.logs_found == [6] and game.has_save(), "Journal and voice-log discoveries commit to a checkpoint")
	discovery_fixture.queue_free()
	await process_frame
	game.reset(Vector3.ZERO)
	discovery_fixture = _make_discovery_fixture(world)
	check(game.load_save(), "Discovery checkpoint continues into fresh journal and log nodes")
	game.start()
	var read_journal = discovery_fixture.get_node("ReadJournal")
	var unread_journal = discovery_fixture.get_node("UnreadJournal")
	var read_log = discovery_fixture.get_node("ReadLog")
	var unread_log = discovery_fixture.get_node("UnreadLog")
	check(not read_journal.visible and not read_journal._can_use_now() and unread_journal.visible and unread_journal._can_use_now(), "Continuation consumes only the journal pages already saved as discovered")
	read_log._time = 0.0
	unread_log._time = 0.0
	read_log._animate(0.0)
	unread_log._animate(0.0)
	check(read_log.visible and unread_log.visible and read_log._material.albedo_color.r < unread_log._material.albedo_color.r, "Continued read logs retain their dim read indicator while unread logs remain highlighted")
	read_log._play_log()
	check(game.logs_found == [6] and game.get_stat("logs") == 1 and read_log._replay_wait > 0.0, "Read voice logs remain replayable without duplicating their saved discovery")
	unread_journal._activate()
	unread_log._play_log()
	check(game.journal_found == [4, 5] and game.logs_found == [6, 7] and game.get_stat("journals") == 2 and game.get_stat("logs") == 2, "New journal pages and logs still count as separate discoveries after continuation")
	var legacy_discoveries := ConfigFile.new()
	check(legacy_discoveries.load(game.RUN_SAVE_PATH) == OK, "Legacy discovery checkpoint fixture loads")
	for key in ["journal_found", "logs_found"]:
		legacy_discoveries.erase_section_key("save", key)
	check(legacy_discoveries.save(game.RUN_SAVE_PATH) == OK and game.load_save() and read_journal.visible and read_journal._can_use_now() and not read_log._used and read_log.visible, "Legacy checkpoints without discovery lists preserve journal availability and unread log indicators")
	game.clear_save()
	world.queue_free()
	await process_frame
	await process_frame
	print("GAMEPLAY_CHECKS: ", checks, " checks, ", failures.size(), " failures")
	quit(0 if failures.is_empty() else 1)
