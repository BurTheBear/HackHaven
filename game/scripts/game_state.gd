extends Node

signal state_changed(state: int)
signal pebbles_changed(count: int)
signal player_caught
signal checkpoint_reached
## Reset uncommitted pickups when manual restart restores checkpoint inventory.
signal checkpoint_restored
## Apply persisted pickup identities after checkpoint fields have been restored.
signal checkpoint_loaded
signal game_won
signal subtitle(text: String)
# Signals shared by the UI, player, level, audio, and AI.
## The UI uses the log index for Mara's subtitle and log count.
signal voice_log(index: int, text: String)
signal zone_entered(zone_name: String)
## Request a one-time prompt by ID from the UI prompt table.
signal prompt_requested(id: String)
signal listener_alerted(listener_position: Vector3)
## Caption important sounds so players don't have to rely on hearing them.
signal caption(text: String, world_position: Vector3)
## Named events such as hall_silence let a level cue the director.
signal level_event(event_name: String)
## Falling respawns the player without counting as a Listener catch.
signal player_fell
signal stat_changed(stat_name: String, value: int)
## Record each journal page once even if its pickup triggers again.
signal journal_page(index: int, text: String)
signal health_changed(hp: int, max_hp: int)
signal player_damaged(amount: int, from: Vector3)
signal dagger_picked
signal listener_killed(listener_position: Vector3)
## Lets the HUD place a damage number over the Listener that was hit.
signal listener_damaged(amount: int, world_position: Vector3)

## Append new states so existing state IDs don't shift.
enum State { TITLE, PLAYING, CAUGHT, WON, CUTSCENE }
enum Upgrade { PING_RADIUS, PING_COOLDOWN, MAX_PEBBLES }

const START_PEBBLES := 3
const SAVE_PATH := "user://echo.cfg"
const RUN_SAVE_PATH := "user://save.cfg"

var state: State = State.TITLE
var pebbles := START_PEBBLES
var max_pebbles := 5
var ping_radius := 22.0
var ping_cooldown := 2.0
var checkpoint_position := Vector3.ZERO
var checkpoint_pebbles := START_PEBBLES
var catcher_position := Vector3.ZERO
var times_caught := 0
var run_time := 0.0
var best_time := -1.0
var new_best := false
## Save the player's yaw in radians so respawn restores their facing.
var checkpoint_yaw := 0.0
## Scene index used by main.gd: 0 is level.tscn and 1 is level2.tscn.
var level_index := 0
var current_zone := ""
var stats := {}
var logs_found: Array[int] = []
var crystals_found := 0
## Level-scoped scene paths identify crystals, including ones sharing an upgrade kind.
var collected_crystals := {}
## Saved pile identities match stones already included in checkpoint inventory.
var collected_piles := {}
var player_max_health := 20
var player_health := 20
var has_dagger := false

# --- Added by the UI owner (menus, saves, cutscenes) ---
## The boot cards and click gate only need to run once per session.
var booted := false
## Survives scene reload so Play again and Go deeper can skip the title.
var auto_start := false
## Survives scene reload when Continue needs to open a different level.
var pending_continue := false
var upgrades: Array[int] = []
## Keep the text by log index so it can be reread from pause.
var log_texts := {}
## Challenge choice survives a run reset and checkpoint continuation. Empty means no challenge.
var challenge := ""
var journal_found: Array[int] = []
var journal_texts := {}
## Journal totals are level-specific; the UI counts logs and crystals in the scene.
const JOURNALS_PER_LEVEL := [5, 4]
const LOGS_PER_LEVEL := [8, 7]
const RANK_ORDER := ["LOUD", "SURVIVOR", "ECHO", "SILENT", "GHOST"]
const CHALLENGE_NAMES := {"": "None", "no_ping": "No pings", "one_pebble": "One pebble", "darkness": "Total darkness"}


func add_stat(stat_name: String, amount: int = 1) -> void:
	var old_value: int = get_stat(stat_name)
	var new_value: int = old_value + amount
	stats[stat_name] = new_value
	stat_changed.emit(stat_name, new_value)


func _on_journal_page(index: int, text: String) -> void:
	journal_texts[index] = text
	if not journal_found.has(index):
		journal_found.append(index)
		add_stat("journals")


func journal_total() -> int:
	var last_index: int = JOURNALS_PER_LEVEL.size() - 1
	var index: int = clampi(level_index, 0, last_index)
	return int(JOURNALS_PER_LEVEL[index])


func challenge_name() -> String:
	return str(CHALLENGE_NAMES.get(challenge, "None"))


func compute_rank() -> String:
	var pings := get_stat("pings")
	if times_caught == 0 and pings <= 10:
		return "GHOST"
	if times_caught == 0:
		return "SILENT"
	if pings >= 50 or times_caught >= 6:
		return "LOUD"
	if times_caught <= 3:
		return "ECHO"
	return "SURVIVOR"


## Include both the level and challenge in the rank key so records don't overwrite each other.
func _rank_key() -> String:
	var challenge_part: String = challenge
	if challenge_part == "":
		challenge_part = "none"
	return "L%d_%s" % [level_index, challenge_part]


func best_rank() -> String:
	var cfg := ConfigFile.new()
	if cfg.load(SAVE_PATH) != OK:
		return ""
	return str(cfg.get_value("ranks", _rank_key(), ""))


## Keep the better rank for this level and challenge, even after a worse run.
## Never overwrite unreadable records or claim a new best after a failed write.
func record_rank(rank: String) -> String:
	var cfg := ConfigFile.new()
	var load_error := cfg.load(SAVE_PATH)
	if load_error != OK and load_error != ERR_FILE_NOT_FOUND:
		push_error("Game: could not read rank records (%s); keeping the existing file." % error_string(load_error))
		return ""
	var old: String = str(cfg.get_value("ranks", _rank_key(), ""))
	var best: String = old
	var is_better: bool = false
	if old == "":
		is_better = true
	elif RANK_ORDER.find(rank) > RANK_ORDER.find(old):
		is_better = true
	if is_better:
		cfg.set_value("ranks", _rank_key(), rank)
		var save_error := cfg.save(SAVE_PATH)
		if save_error != OK:
			push_error("Game: could not save rank records (%s)." % error_string(save_error))
			return old
		best = rank
	return best


## A stat that hasn't occurred yet reads as zero.
func get_stat(stat_name: String) -> int:
	return int(stats.get(stat_name, 0))


func _ready() -> void:
	journal_page.connect(_on_journal_page)
	var cfg := ConfigFile.new()
	if cfg.load(SAVE_PATH) == OK:
		best_time = cfg.get_value("run", "best_time", -1.0)


func reset(spawn: Vector3) -> void:
	pebbles = START_PEBBLES
	max_pebbles = 5
	ping_radius = 22.0
	ping_cooldown = 2.0
	checkpoint_position = spawn
	checkpoint_pebbles = START_PEBBLES
	times_caught = 0
	run_time = 0.0
	new_best = false
	checkpoint_yaw = 0.0
	current_zone = ""
	stats = {}
	logs_found.clear()
	crystals_found = 0
	collected_crystals = {}
	collected_piles = {}
	upgrades.clear()
	log_texts = {}
	journal_found.clear()
	journal_texts = {}
	has_dagger = false
	player_health = player_max_health
	health_changed.emit(player_health, player_max_health)
	if challenge == "one_pebble":
		max_pebbles = 1
		pebbles = 1
		checkpoint_pebbles = 1
	_set_state(State.TITLE)
	pebbles_changed.emit(pebbles)


func start() -> void:
	_set_state(State.PLAYING)


## A cutscene can take control from the title or during play.
func begin_cutscene() -> void:
	if state == State.PLAYING or state == State.TITLE:
		_set_state(State.CUTSCENE)


func end_cutscene() -> void:
	if state == State.CUTSCENE:
		_set_state(State.PLAYING)


func use_pebble() -> bool:
	if pebbles <= 0:
		return false
	pebbles -= 1
	pebbles_changed.emit(pebbles)
	return true


func add_pebbles(amount: int) -> void:
	pebbles = pebbles + amount
	if pebbles > max_pebbles:
		pebbles = max_pebbles
	pebbles_changed.emit(pebbles)


## Return the upgrade message so pickups can show the result without duplicating this logic.
func apply_upgrade(kind: int) -> String:
	upgrades.append(kind)
	match kind:
		Upgrade.PING_RADIUS:
			ping_radius *= 1.2
			return "Echo crystal: your call carries further."
		Upgrade.PING_COOLDOWN:
			ping_cooldown = ping_cooldown - 0.4
			if ping_cooldown < 0.8:
				ping_cooldown = 0.8
			return "Echo crystal: you can call again sooner."
		_:
			max_pebbles += 1
			add_pebbles(1)
			return "Echo crystal: you can carry one more stone."


## Save the respawn position and, when provided, its facing.
func reach_checkpoint(pos: Vector3, yaw: float = NAN) -> void:
	checkpoint_position = pos
	if not is_nan(yaw):
		checkpoint_yaw = yaw
	checkpoint_pebbles = pebbles
	checkpoint_reached.emit()
	if not save_checkpoint():
		show_subtitle("Checkpoint reached. Progress could not be saved.")


func catch_player(from: Vector3 = Vector3.ZERO) -> void:
	if state != State.PLAYING:
		return
	catcher_position = from
	times_caught += 1
	_set_state(State.CAUGHT)
	player_caught.emit()


func respawned() -> void:
	pebbles = checkpoint_pebbles
	pebbles_changed.emit(pebbles)
	checkpoint_restored.emit()
	player_health = player_max_health
	health_changed.emit(player_health, player_max_health)
	_set_state(State.PLAYING)


func win() -> void:
	if state != State.PLAYING:
		return
	var is_new_best: bool = false
	if best_time < 0.0:
		is_new_best = true
	elif run_time < best_time:
		is_new_best = true
	if is_new_best:
		var cfg := ConfigFile.new()
		# Best times and ranks share this file, so retain the existing sections.
		var error := cfg.load(SAVE_PATH)
		if error == OK or error == ERR_FILE_NOT_FOUND:
			cfg.set_value("run", "best_time", run_time)
			error = cfg.save(SAVE_PATH)
			if error == OK:
				# Failed persistence must not announce a record or prevent a later retry.
				best_time = run_time
				new_best = true
			else:
				push_error("Game: cannot save best time: %s" % error_string(error))
		else:
			push_error("Game: cannot load records; best time was not saved: %s" % error_string(error))
	clear_save()
	_set_state(State.WON)
	game_won.emit()


# Combat rules (optional damage mode)

## With damage mode off, a Listener's catch skips health damage.
func damage_enabled() -> bool:
	return Settings.damage_enabled


func health_fraction() -> float:
	var max_health: int = player_max_health
	if max_health < 1:
		max_health = 1
	return float(player_health) / float(max_health)


## Hits do less damage at low health to give the player a chance to recover.
## Assist mode halves the hit, but it never does zero damage.
func listener_hit_damage() -> int:
	var health: float = health_fraction()
	var damage: float = 2.0
	if health <= 0.3:
		damage = 1.0
	elif health <= 0.5:
		damage = 1.0 + (health - 0.3) / 0.2
	var whole_damage: int = floori(damage)
	if Settings.assist_mode:
		whole_damage = int(whole_damage * 0.5)
	if whole_damage < 1:
		whole_damage = 1
	return whole_damage


## A critically hurt player deals 4 damage per stab instead of 5.
func dagger_damage() -> int:
	if health_fraction() <= 0.3:
		return 4
	return 5


## Zero health uses the same catch and respawn flow as a normal catch.
func damage_player(amount: int, from: Vector3 = Vector3.ZERO) -> void:
	if not damage_enabled() or state != State.PLAYING or amount <= 0:
		return
	player_health = player_health - amount
	if player_health < 0:
		player_health = 0
	add_stat("damage_taken", amount)
	player_damaged.emit(amount, from)
	health_changed.emit(player_health, player_max_health)
	if player_health <= 0:
		catch_player(from)


func pick_dagger() -> void:
	if not damage_enabled() or has_dagger:
		return
	has_dagger = true
	add_stat("daggers_found")
	dagger_picked.emit()


func show_subtitle(text: String) -> void:
	subtitle.emit(text)


func _process(delta: float) -> void:
	if state == State.PLAYING:
		run_time += delta


func _set_state(new_state: State) -> void:
	state = new_state
	state_changed.emit(new_state)


# Checkpoint persistence

## Offer continuation only for a supported level and usable respawn transform.
func has_save() -> bool:
	var cfg := ConfigFile.new()
	if cfg.load(RUN_SAVE_PATH) != OK:
		return false
	return _has_valid_checkpoint(cfg)


func _has_valid_checkpoint(cfg: ConfigFile) -> bool:
	var saved_level: Variant = cfg.get_value("save", "level_index", 0)
	if not (saved_level is int and saved_level >= 0 and saved_level < LOGS_PER_LEVEL.size()):
		return false
	var saved_position: Variant = cfg.get_value("save", "checkpoint_position", null)
	if not (saved_position is Vector3 and saved_position.is_finite()):
		return false
	var saved_yaw: Variant = cfg.get_value("save", "checkpoint_yaw", 0.0)
	return (saved_yaw is float or saved_yaw is int) and is_finite(float(saved_yaw))


func saved_level_index() -> int:
	var cfg := ConfigFile.new()
	if cfg.load(RUN_SAVE_PATH) != OK:
		return 0
	return int(cfg.get_value("save", "level_index", 0))


## Report disk failure without discarding the checkpoint used for in-session respawns.
func save_checkpoint() -> bool:
	var cfg := ConfigFile.new()
	cfg.set_value("save", "level_index", level_index)
	cfg.set_value("save", "challenge", challenge)
	cfg.set_value("save", "checkpoint_position", checkpoint_position)
	cfg.set_value("save", "checkpoint_yaw", checkpoint_yaw)
	cfg.set_value("save", "pebbles", checkpoint_pebbles)
	cfg.set_value("save", "max_pebbles", max_pebbles)
	cfg.set_value("save", "ping_radius", ping_radius)
	cfg.set_value("save", "ping_cooldown", ping_cooldown)
	cfg.set_value("save", "upgrades", Array(upgrades))
	cfg.set_value("save", "logs_found", Array(logs_found))
	cfg.set_value("save", "log_texts", log_texts)
	cfg.set_value("save", "crystals_found", crystals_found)
	cfg.set_value("save", "collected_crystals", collected_crystals)
	cfg.set_value("save", "collected_piles", collected_piles)
	cfg.set_value("save", "journal_found", Array(journal_found))
	cfg.set_value("save", "journal_texts", journal_texts)
	cfg.set_value("save", "stats", stats)
	cfg.set_value("save", "times_caught", times_caught)
	cfg.set_value("save", "run_time", run_time)
	cfg.set_value("save", "current_zone", current_zone)
	cfg.set_value("save", "has_dagger", has_dagger)
	var save_error := cfg.save(RUN_SAVE_PATH)
	if save_error != OK:
		push_error("Game: could not save checkpoint (%s)." % error_string(save_error))
		return false
	return true


## Call after a reset so omitted fields keep their defaults.
## Validate the level and respawn transform before applying any saved fields.
func load_save() -> bool:
	var cfg := ConfigFile.new()
	if cfg.load(RUN_SAVE_PATH) != OK:
		return false
	if not _has_valid_checkpoint(cfg):
		push_warning("Game: ignoring save with an unsupported level or invalid checkpoint transform.")
		return false
	var saved_challenge: Variant = cfg.get_value("save", "challenge", challenge)
	if saved_challenge is String and CHALLENGE_NAMES.has(saved_challenge):
		challenge = saved_challenge
	else:
		push_warning("Game: ignoring invalid checkpoint challenge.")
	level_index = int(cfg.get_value("save", "level_index", 0))
	checkpoint_position = cfg.get_value("save", "checkpoint_position", Vector3.ZERO)
	checkpoint_yaw = float(cfg.get_value("save", "checkpoint_yaw", 0.0))
	checkpoint_pebbles = int(cfg.get_value("save", "pebbles", START_PEBBLES))
	max_pebbles = int(cfg.get_value("save", "max_pebbles", 5))
	ping_radius = float(cfg.get_value("save", "ping_radius", 22.0))
	ping_cooldown = float(cfg.get_value("save", "ping_cooldown", 2.0))
	upgrades.clear()
	for value in _read_array(cfg, "upgrades"):
		upgrades.append(int(value))
	logs_found.clear()
	for value in _read_array(cfg, "logs_found"):
		logs_found.append(int(value))
	log_texts = _read_dictionary(cfg, "log_texts")
	crystals_found = int(cfg.get_value("save", "crystals_found", 0))
	collected_crystals = _read_dictionary(cfg, "collected_crystals")
	collected_piles = _read_dictionary(cfg, "collected_piles")
	journal_found.clear()
	for value in _read_array(cfg, "journal_found"):
		journal_found.append(int(value))
	journal_texts = _read_dictionary(cfg, "journal_texts")
	stats = _read_dictionary(cfg, "stats")
	times_caught = int(cfg.get_value("save", "times_caught", 0))
	run_time = float(cfg.get_value("save", "run_time", 0.0))
	current_zone = str(cfg.get_value("save", "current_zone", ""))
	has_dagger = bool(cfg.get_value("save", "has_dagger", false))
	pebbles = checkpoint_pebbles
	pebbles_changed.emit(pebbles)
	checkpoint_loaded.emit()
	return true


## Integers are iterable in GDScript, but are not saved collection data.
func _read_array(cfg: ConfigFile, key: String) -> Array:
	var value: Variant = cfg.get_value("save", key, [])
	if value is Array:
		return value
	push_warning("Game: ignoring non-array checkpoint field '%s'." % key)
	return []


## Treat a missing or invalid field as empty so the rest of the checkpoint can load.
func _read_dictionary(cfg: ConfigFile, key: String) -> Dictionary:
	var value: Variant = cfg.get_value("save", key, {})
	if value is Dictionary:
		return value
	return {}


func clear_save() -> void:
	if FileAccess.file_exists(RUN_SAVE_PATH):
		DirAccess.remove_absolute(RUN_SAVE_PATH)
