extends RefCounted
## Share fonts, focus styles, and binding labels so menus and prompts stay consistent.

const FONT: Font = preload("res://assets/fonts/Redaction50-Regular.ttf")
const CYAN := Color(0.239, 0.961, 1.0)
const DIM_CYAN := Color(0.36, 0.62, 0.66, 0.85)
const GOLD := Color(1.0, 0.784, 0.271)
const RED := Color(1.0, 0.231, 0.306)
const CHALK := Color(0.88, 0.9, 0.88)
const TEXT := Color(0.86, 0.88, 0.9)
const MUTED := Color(0.55, 0.6, 0.64)
const KEYS_PATH := "user://keys.cfg"
const REBINDABLE := [
	"move_forward", "move_back", "move_left", "move_right", "ping", "jump", "throw", "whisper",
	"interact", "attack", "sneak", "run", "map", "pause",
]
const ACTION_NAMES := {
	"move_forward": "Move forward", "move_back": "Move back", "move_left": "Move left",
	"move_right": "Move right", "ping": "Ping (call out)", "jump": "Jump", "throw": "Throw pebble",
	"whisper": "Whisper ping", "interact": "Interact / play log", "attack": "Strike",
	"sneak": "Sneak", "run": "Run", "map": "Map", "pause": "Pause",
}

static var _keys_loaded := false
static var _spaced: FontVariation
static var using_pad := false

static func spaced_font() -> FontVariation:
	if _spaced == null:
		_spaced = FontVariation.new()
		_spaced.base_font = FONT
		_spaced.spacing_glyph = 3
	return _spaced


static func label(text: String, size: int, color: Color = TEXT, align: HorizontalAlignment = HORIZONTAL_ALIGNMENT_CENTER) -> Label:
	var l := Label.new()
	l.text = text
	l.horizontal_alignment = align
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.add_theme_font_override("font", FONT)
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.add_theme_color_override("font_outline_color", Color(0.0, 0.0, 0.0, 0.85))
	var outline: int = size / 8
	if outline < 2:
		outline = 2
	l.add_theme_constant_override("outline_size", outline)
	return l


static func full_rect(c: Control) -> Control:
	c.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	return c


static func box(color: Color, radius: int = 4, pad: int = 12) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = color
	s.set_corner_radius_all(radius)
	s.content_margin_left = pad
	s.content_margin_right = pad
	s.content_margin_top = pad * 0.6
	s.content_margin_bottom = pad * 0.6
	return s


static func chalk_button(text: String, size: int = 30) -> Button:
	var b := Button.new()
	b.text = text
	b.flat = true
	b.focus_mode = Control.FOCUS_ALL
	b.mouse_filter = Control.MOUSE_FILTER_STOP
	b.alignment = HORIZONTAL_ALIGNMENT_CENTER
	b.add_theme_font_override("font", spaced_font())
	b.add_theme_font_size_override("font_size", size)
	b.add_theme_color_override("font_color", DIM_CYAN)
	b.add_theme_color_override("font_hover_color", Color.WHITE)
	b.add_theme_color_override("font_focus_color", Color.WHITE)
	b.add_theme_color_override("font_pressed_color", CYAN)
	b.add_theme_color_override("font_hover_pressed_color", Color.WHITE)
	b.add_theme_color_override("font_outline_color", Color(0.24, 0.96, 1.0, 0.18))
	b.add_theme_constant_override("outline_size", 6)
	var empty := StyleBoxEmpty.new()
	b.add_theme_stylebox_override("normal", empty)
	b.add_theme_stylebox_override("hover", empty)
	b.add_theme_stylebox_override("pressed", empty)
	b.add_theme_stylebox_override("hover_pressed", empty)
	b.add_theme_stylebox_override("disabled", empty)
	# Use a thin underline instead of Godot's focus box to match the chalk lettering.
	var focus := StyleBoxFlat.new()
	focus.bg_color = Color(0.0, 0.0, 0.0, 0.0)
	focus.border_color = Color(1.0, 1.0, 1.0, 0.35)
	focus.border_width_bottom = 2
	focus.draw_center = false
	b.add_theme_stylebox_override("focus", focus)
	return b


static func small_button(text: String, size: int = 20) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_ALL
	b.add_theme_font_override("font", FONT)

	b.add_theme_font_size_override("font_size", size)
	b.add_theme_color_override("font_color", TEXT)
	b.add_theme_color_override("font_focus_color", Color.WHITE)
	b.add_theme_color_override("font_hover_color", Color.WHITE)
	var normal := box(Color(0.173, 0.095, 0.213, 0.9), 3, 10)
	#var hover := box(Color(0.321, 0.169, 0.359, 0.95), 3, 10)
	var focus := box(Color(0.339, 0.21, 0.414, 0.95), 3, 10)
	focus.border_color = CYAN
	focus.set_border_width_all(2)
	b.add_theme_stylebox_override("normal", normal)
	#b.add_theme_stylebox_override("hover", hover)
	#b.add_theme_stylebox_override("pressed", hover)
	b.add_theme_stylebox_override("focus", focus)
	return b


static func link_focus(controls: Array) -> void:
	# Exclude hidden controls so navigation can't focus an unavailable item.
	var list: Array[Control] = []
	for item in controls:
		if not (item is Control):
			continue
		var control: Control = item
		if control.visible:
			list.append(control)
	var count: int = list.size()
	for i in range(count):
		var prev_index: int = wrapi(i - 1, 0, count)
		var next_index: int = wrapi(i + 1, 0, count)
		var current: Control = list[i]
		var prev: Control = list[prev_index]
		var next: Control = list[next_index]
		current.focus_neighbor_top = current.get_path_to(prev)
		current.focus_neighbor_bottom = current.get_path_to(next)
		current.focus_previous = current.get_path_to(prev)
		current.focus_next = current.get_path_to(next)


static func format_time(seconds: float, tenths: bool = false) -> String:
	var t: float = maxf(seconds, 0.0)
	var whole_seconds: int = int(t)
	var minutes: int = whole_seconds / 60
	var secs: int = whole_seconds % 60
	if tenths:
		var tenth: int = int(t * 10.0) % 10
		return "%d:%02d.%d" % [minutes, secs, tenth]
	return "%d:%02d" % [minutes, secs]


# ---------------------------------------------------------------- Key names

static func event_name(ev: InputEvent) -> String:
	if ev is InputEventKey:
		var key: InputEventKey = ev
		var code: int = _key_code(key)
		var text: String = OS.get_keycode_string(code as Key)
		if text == "":
			return "?"
		return text
	if ev is InputEventMouseButton:
		var mb: InputEventMouseButton = ev
		match mb.button_index:
			MOUSE_BUTTON_LEFT: return "LMB"
			MOUSE_BUTTON_RIGHT: return "RMB"
			MOUSE_BUTTON_MIDDLE: return "MMB"
			MOUSE_BUTTON_WHEEL_UP: return "Wheel up"
			MOUSE_BUTTON_WHEEL_DOWN: return "Wheel down"
		return "Mouse %d" % mb.button_index
	if ev is InputEventJoypadButton:
		var jb: InputEventJoypadButton = ev
		match jb.button_index:
			JOY_BUTTON_A: return "A"
			JOY_BUTTON_B: return "B"
			JOY_BUTTON_X: return "X"
			JOY_BUTTON_Y: return "Y"
			JOY_BUTTON_BACK: return "View"
			JOY_BUTTON_START: return "Menu"
			JOY_BUTTON_LEFT_STICK: return "L3"
			JOY_BUTTON_RIGHT_STICK: return "R3"
			JOY_BUTTON_LEFT_SHOULDER: return "LB"
			JOY_BUTTON_RIGHT_SHOULDER: return "RB"
		return "Pad %d" % jb.button_index
	if ev is InputEventJoypadMotion:
		var jm: InputEventJoypadMotion = ev
		match jm.axis:
			JOY_AXIS_TRIGGER_LEFT: return "LT"
			JOY_AXIS_TRIGGER_RIGHT: return "RT"
		return "Stick"
	return "?"


static func key_name(action: String) -> String:
	if not InputMap.has_action(action):
		return ""
	var names := PackedStringArray()
	for ev in InputMap.action_get_events(action):
		# Show only the bindings for the active device to keep prompts short.
		if _is_pad(ev) != using_pad:
			continue
		var event_text: String = event_name(ev)
		if not names.has(event_text):
			names.append(event_text)
		if names.size() >= 2:
			break
	if names.is_empty():
		return ""
	return "[" + " / ".join(names) + "]"


# ---------------------------------------------------------------- Rebinding

static func _is_pad(ev: InputEvent) -> bool:
	if ev is InputEventJoypadButton:
		return true
	if ev is InputEventJoypadMotion:
		return true
	return false


## Fall back to the logical keycode if the event has no physical keycode.
static func _key_code(key: InputEventKey) -> int:
	if key.physical_keycode != 0:
		return int(key.physical_keycode)
	return int(key.keycode)


static func _encode(ev: InputEvent) -> Dictionary:
	if ev is InputEventKey:
		var key: InputEventKey = ev
		return {"type": "key", "code": _key_code(key)}
	if ev is InputEventMouseButton:
		var mb: InputEventMouseButton = ev
		return {"type": "mouse", "button": int(mb.button_index)}
	return {}


static func _decode(d: Dictionary) -> InputEvent:
	match str(d.get("type", "")):
		"key":
			var saved_code: Variant = d.get("code", 0)
			if not (saved_code is int):
				return null
			var k := InputEventKey.new()
			k.physical_keycode = int(saved_code) as Key
			if k.physical_keycode == 0:
				return null
			return k
		"mouse":
			var saved_button: Variant = d.get("button", 1)
			if not (saved_button is int):
				return null
			var m := InputEventMouseButton.new()
			m.button_index = int(saved_button) as MouseButton
			if m.button_index == 0:
				return null
			return m
	return null


## Load remapped keys and mouse buttons once; keep the project bindings for controllers.
static func load_keys() -> void:
	if _keys_loaded:
		return
	_keys_loaded = true
	var cfg := ConfigFile.new()
	if cfg.load(KEYS_PATH) != OK:
		return
	for action in REBINDABLE:
		if not InputMap.has_action(action):
			continue
		if not cfg.has_section_key("keys", action):
			continue
		var list: Variant = cfg.get_value("keys", action, [])
		if not (list is Array):
			continue
		var decoded: Array[InputEvent] = []
		for saved in list:
			var new_event: InputEvent = null
			if saved is Dictionary:
				new_event = _decode(saved)
			if new_event != null:
				decoded.append(new_event)
			else:
				push_warning("UiStyle: ignoring invalid saved binding for '%s'." % action)
		# An unusable record must not remove working controls; an explicit empty list still can.
		if not list.is_empty() and decoded.is_empty():
			continue
		for ev in InputMap.action_get_events(action):
			if not _is_pad(ev):
				InputMap.action_erase_event(action, ev)
		for new_event in decoded:
			InputMap.action_add_event(action, new_event)


static func save_keys() -> bool:
	var cfg := ConfigFile.new()
	for action in REBINDABLE:
		if not InputMap.has_action(action):
			continue
		var list: Array = []
		for ev in InputMap.action_get_events(action):
			if _is_pad(ev):
				continue
			var data: Dictionary = _encode(ev)
			if not data.is_empty():
				list.append(data)
		cfg.set_value("keys", action, list)
	var save_error := cfg.save(KEYS_PATH)
	if save_error != OK:
		push_error("UiStyle: could not save key bindings (%s)." % error_string(save_error))
	return save_error == OK


static func rebind(action: String, ev: InputEvent) -> void:
	if not InputMap.has_action(action):
		return
	# Copy only the binding so transient event state isn't saved.
	var encoded: Dictionary = _encode(ev)
	var fresh: InputEvent = _decode(encoded)
	if fresh == null:
		return
	var events: Array[InputEvent] = InputMap.action_get_events(action)
	var kept: Array[InputEvent] = []
	var replaced: bool = false
	for old_event in events:
		if not replaced and not _is_pad(old_event):
			replaced = true
			kept.append(fresh)
		else:
			kept.append(old_event)
	if not replaced:
		kept.push_front(fresh)
	InputMap.action_erase_events(action)
	for new_event in kept:
		InputMap.action_add_event(action, new_event)
	save_keys()


static func reset_keys() -> void:
	InputMap.load_from_project_settings()
	save_keys()


static func primary_name(action: String) -> String:
	if not InputMap.has_action(action):
		return "-"
	for ev in InputMap.action_get_events(action):
		if not _is_pad(ev):
			return event_name(ev)
	return "-"
