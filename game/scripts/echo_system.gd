extends Node
## Use separate shader slots for player pings (0-3) and pebble pings (4-7).
## This keeps a pebble from cutting short the player's afterglow.

signal ping_emitted(origin: Vector3, max_radius: float, loud: bool)
## Footsteps can alert Listeners without lighting the cave.
signal noise_made(origin: Vector3, radius: float)

## The landing point draws the echo; the thrower's position lets Listeners learn the lure.
signal pebble_lure(origin: Vector3, thrower: Vector3)

const GROUP_SIZE := 4
const SLOTS := 8
## Keep slots alive beyond their afterglow so the shader can render faint echo memory.
const MAX_AGE := 15.0
const STEP_FADE := 0.5

var _origins: Array[Vector3] = []
var _ages: Array[float] = []
var _radii: Array[float] = []
var _ping_names: Array[StringName] = []
var _radius_names: Array[StringName] = []
var _step_glow := 0.0
var _since_player_ping := 99.0
var _player_ping_radius := 22.0
## Count successful pebble lures so Listeners can learn to ignore them after three.
var lures_fooled := 0
var adapt_announced := false


## A negative age marks a free slot for both this script and the shader.
func _ready() -> void:
	_origins.resize(SLOTS)
	_origins.fill(Vector3.ZERO)
	_ages.resize(SLOTS)
	_ages.fill(-1.0)
	_radii.resize(SLOTS)
	_radii.fill(22.0)
	_ping_names.resize(SLOTS)
	_radius_names.resize(SLOTS)
	for i in SLOTS:
		_ping_names[i] = StringName("ping_" + str(i))
		_radius_names[i] = StringName("ping_radius_" + str(i))


func emit_ping(origin: Vector3, max_radius: float = 22.0, loud: bool = true, is_pebble: bool = false) -> void:
	var first := 0
	if is_pebble:
		first = GROUP_SIZE
	var last := first + GROUP_SIZE

	var slot := first
	var oldest := -1.0
	for i in range(first, last):
		if _ages[i] < 0.0:
			slot = i
			break
		if _ages[i] > oldest:
			oldest = _ages[i]
			slot = i

	_origins[slot] = origin
	_ages[slot] = 0.0
	_radii[slot] = max_radius
	if not is_pebble:
		_since_player_ping = 0.0
		_player_ping_radius = max_radius
	ping_emitted.emit(origin, max_radius, loud)


func challenge() -> String:
	var c: Variant = Game.get("challenge")
	if c == null:
		return ""
	return str(c)


func step() -> void:
	if challenge() == "darkness":
		return
	_step_glow = 1.0


func make_noise(origin: Vector3, radius: float) -> void:
	noise_made.emit(origin, radius)


func clear() -> void:
	for i in SLOTS:
		_ages[i] = -1.0
	_step_glow = 0.0
	_since_player_ping = 99.0


func set_player_position(p: Vector3) -> void:
	RenderingServer.global_shader_parameter_set(&"player_pos", p)


## Dust motes and the HUD share the timing of the latest player ping.
func time_since_player_ping() -> float:
	return _since_player_ping


func last_player_ping_radius() -> float:
	return _player_ping_radius


func _process(delta: float) -> void:
	for i in SLOTS:
		if _ages[i] >= 0.0:
			_ages[i] += delta
			if _ages[i] > MAX_AGE:
				_ages[i] = -1.0
		var origin := _origins[i]
		var ping_value := Vector4(origin.x, origin.y, origin.z, _ages[i])
		RenderingServer.global_shader_parameter_set(_ping_names[i], ping_value)
		RenderingServer.global_shader_parameter_set(_radius_names[i], _radii[i])

	_step_glow = _step_glow - delta / STEP_FADE
	if _step_glow < 0.0:
		_step_glow = 0.0
	_since_player_ping += delta
	RenderingServer.global_shader_parameter_set("step_glow", _step_glow)

	# Zero outline strength disables the floor assist.
	var hint := 0.0
	if challenge() != "darkness":
		hint = clampf(float(Settings.hint_glow), 0.0, 1.0)
	RenderingServer.global_shader_parameter_set("hint_glow", hint)
