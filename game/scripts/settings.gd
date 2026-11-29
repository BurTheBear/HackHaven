extends Node
## Call Settings.save() after changing an option; it applies immediately and reports disk failures.

signal changed

const PATH := "user://settings.cfg"
const FPS_LIMITS := [30, 60, 120, 0]  ## The menu stores an index; 0 FPS means no frame cap.
const DIFFICULTIES := ["Easy", "Normal", "Hard"]
const CROSSHAIRS := ["Dot", "Cross", "None"]

# Gameplay
var damage_enabled := false  ## Damage mode adds daggers and health; turning it off restores instant catches.
var difficulty := 1  ## 0 = Easy (assist_mode), 1 = Normal, 2 = Hard (hard_mode).

# Controls
var mouse_sensitivity := 1.0  ## Multiplier on the base mouse sensitivity (0.2-3.0).
var invert_y := false
var toggle_sneak := false
var toggle_run := false
var controller_look_speed := 1.0
var mouse_smoothing := 0.0  ## 0 is raw input; 1 is maximum smoothing.
var vibration := true  ## Use Settings.vibrate() so rumble respects this option.

# Display / video
var fov := 75.0
var fullscreen := false
var vsync := true
var fps_limit := 3  ## Index into FPS_LIMITS, not a frame count.
var show_fps := false
var render_scale := 1.0  ## Viewport scale from 0.5 to 1.0.
var brightness := 1.0  ## Environment brightness multiplier (0.6-1.6).
var particles := true  ## Dust motes and pebble trails; applies immediately to existing effects.
var head_bob := false
var landing_motion := true

# HUD
var crosshair_style := 0  ## 0 = dot, 1 = cross, 2 = hidden.
var hud_scale := 1.0  ## HUD scale from 0.75 to 1.5.
var hud_opacity := 1.0  ## HUD opacity from 0.2 to 1.0.
var presence_bar := true
var damage_numbers := true
var damage_vignette := true

# Audio (linear 0.0 – 1.0)
var volume_master := 1.0
var volume_sfx := 1.0
var volume_ambience := 1.0
var volume_voice := 1.0

# Accessibility
var subtitles := true
var subtitle_size := 1  ## 0 = small, 1 = medium, 2 = large.
var captions := false
var sound_indicator := true
var camera_shake := 1.0  ## Use shake_scale() for the effective 0-1 camera shake intensity.
var reduce_shake := false  ## Sync this legacy flag so older code still respects low shake settings.
var no_flash := false  ## Suppress combat hit flashes and scripted screen flashes.
var skip_jumpscare := false
var hint_glow := 0.0  ## Scale the floor outline near the player; 0 disables it.
var assist_mode := false

var hard_mode := false
var speedrun_timer := false
var skip_intro := false
var seen_warning := false


const KEYS := [
	"damage_enabled", "difficulty",
	"mouse_sensitivity", "invert_y", "toggle_sneak", "toggle_run", "controller_look_speed",
	"mouse_smoothing", "vibration",
	"fov", "fullscreen", "vsync", "fps_limit", "show_fps", "render_scale", "brightness",
	"particles", "head_bob", "landing_motion",
	"crosshair_style", "hud_scale", "hud_opacity", "presence_bar", "damage_numbers", "damage_vignette",
	"volume_master", "volume_sfx", "volume_ambience", "volume_voice",
	"subtitles", "subtitle_size", "captions", "sound_indicator", "camera_shake", "reduce_shake",
	"no_flash", "skip_jumpscare", "hint_glow", "assist_mode",
	"hard_mode", "speedrun_timer", "skip_intro", "seen_warning",
]

var _defaults := {}


func _ready() -> void:
	for key in KEYS:
		_defaults[key] = get(key)
	load_settings()
	apply()
	var tree := get_tree()
	if tree.has_signal("scene_changed"):
		tree.connect("scene_changed", apply_scene)


## Use defaults for keys absent from old or partial settings files.
func load_settings() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(PATH) != OK:
		return
	for key in KEYS:
		var current_value: Variant = get(key)
		var saved_value: Variant = cfg.get_value("settings", key, current_value)
		var valid := typeof(saved_value) == typeof(current_value)
		if current_value is float:
			valid = (saved_value is float or saved_value is int) and is_finite(float(saved_value))
		if not valid:
			push_warning("Settings: ignoring invalid saved value for '%s'." % key)
			continue
		set(key, saved_value)
	# Migrate older saves that store reduce_shake but not camera_shake.
	if not cfg.has_section_key("settings", "camera_shake") and reduce_shake:
		camera_shake = 0.3


func save() -> bool:
	var cfg := ConfigFile.new()
	for key in KEYS:
		cfg.set_value("settings", key, get(key))
	var save_error := cfg.save(PATH)
	if save_error != OK:
		push_error("Settings: could not save options (%s)." % error_string(save_error))
	apply()
	return save_error == OK


## Keep the warning acknowledgment when resetting options.
func reset_to_defaults() -> void:
	for key in KEYS:
		if key == "seen_warning":
			continue
		if _defaults.has(key):
			set(key, _defaults[key])
	apply()


func set_difficulty(index: int) -> void:
	difficulty = clampi(index, 0, 2)
	assist_mode = (difficulty == 0)
	hard_mode = (difficulty == 2)


func shake_scale() -> float:
	return clampf(camera_shake, 0.0, 1.0)


func vibrate(weak: float, strong: float, seconds: float, device: int = 0) -> void:
	if not vibration:
		return
	var weak_strength: float = clampf(weak, 0.0, 1.0)
	var strong_strength: float = clampf(strong, 0.0, 1.0)
	Input.start_joy_vibration(device, weak_strength, strong_strength, seconds)


func apply() -> void:
	reduce_shake = (camera_shake <= 0.4)
	if hard_mode:
		difficulty = 2
	elif assist_mode:
		difficulty = 0
	else:
		difficulty = 1
	_set_bus("Master", volume_master)
	_set_bus("Cave", volume_sfx)
	_set_bus("Ambience", volume_ambience)
	_set_bus("Voice", volume_voice)
	_apply_window()
	var last_fps_index: int = FPS_LIMITS.size() - 1
	var fps_index: int = clampi(fps_limit, 0, last_fps_index)
	Engine.max_fps = int(FPS_LIMITS[fps_index])
	apply_scene()
	changed.emit()


## Skip window settings in web and headless runs, which don't use a desktop window.
func _apply_window() -> void:
	if OS.get_name() == "Web":
		return
	if DisplayServer.get_name() == "headless":
		return
	var want_mode: DisplayServer.WindowMode = DisplayServer.WINDOW_MODE_WINDOWED
	if fullscreen:
		want_mode = DisplayServer.WINDOW_MODE_FULLSCREEN
	if DisplayServer.window_get_mode() != want_mode:
		DisplayServer.window_set_mode(want_mode)
	var want_vsync: DisplayServer.VSyncMode = DisplayServer.VSYNC_DISABLED
	if vsync:
		want_vsync = DisplayServer.VSYNC_ENABLED
	if DisplayServer.window_get_vsync_mode() != want_vsync:
		DisplayServer.window_set_vsync_mode(want_vsync)


func apply_scene(_scene: Variant = null) -> void:
	if not is_inside_tree():
		return
	var viewport: Viewport = get_viewport()
	if viewport != null:
		viewport.scaling_3d_scale = clampf(render_scale, 0.5, 1.0)
	var scene: Node = get_tree().current_scene
	if scene == null:
		return
	var world_env: WorldEnvironment = scene.get_node_or_null("WorldEnvironment") as WorldEnvironment
	if world_env == null:
		return
	if world_env.environment == null:
		return
	var env: Environment = world_env.environment
	var bright: float = clampf(brightness, 0.5, 2.0)
	var is_default_brightness: bool = absf(bright - 1.0) < 0.001
	if is_default_brightness and not env.adjustment_enabled:
		return
	env.adjustment_enabled = true
	env.adjustment_brightness = bright


func _set_bus(bus_name: String, linear: float) -> void:
	var bus_index: int = AudioServer.get_bus_index(bus_name)
	if bus_index < 0:
		return
	var safe_linear: float = maxf(linear, 0.0001)
	AudioServer.set_bus_volume_db(bus_index, linear_to_db(safe_linear))
