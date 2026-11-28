extends Control
## Draw only player traces and pings so opening the map doesn't reveal unexplored geometry.

const Style = preload("res://scripts/ui_style.gd")
const SAMPLE_EVERY := 0.5
const MIN_MOVE := 0.75
const PING_NEAR := 2.0
const MAX_POINTS := 4000
const MAX_PINGS := 300
const MAX_SCALE := 30.0
const MIN_SCALE := 2.0
const MARGIN_M := 4.0

const KIND_LOUD := 0
const KIND_WHISPER := 1
const KIND_PEBBLE := 2

var player: Node3D
var is_open := false

var _points: Array[Vector2] = []
var _point_start := 0
var _pings: Array[Dictionary] = []  ## Each mark stores a map position, radius, and KIND_* value.
var _timer := 0.0
var _was_paused := false
var _tween: Tween


## Keep the map processing while it owns the game's pause.
func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	visible = false
	modulate.a = 0.0
	if not Game.state_changed.is_connected(_on_state):
		Game.state_changed.connect(_on_state)


func setup(p: Node3D) -> void:
	player = p
	process_mode = Node.PROCESS_MODE_ALWAYS
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	if not Echo.ping_emitted.is_connected(_on_ping):
		Echo.ping_emitted.connect(_on_ping)
	if not Game.state_changed.is_connected(_on_state):
		Game.state_changed.connect(_on_state)


func _on_state(s: int) -> void:
	if s == Game.State.TITLE:
		_points.clear()
		_point_start = 0
		_pings.clear()
		_timer = 0.0
		if is_open:
			_close(true)


## Treat echoes near the player as their own and more distant ones as pebble pings.
func _on_ping(origin: Vector3, radius: float, loud: bool) -> void:
	if player == null or Game.state != Game.State.PLAYING:
		return
	var flat := Vector2(origin.x, origin.z)
	var player_flat := _player_flat()
	var kind := KIND_PEBBLE
	if flat.distance_to(player_flat) <= PING_NEAR:
		if loud:
			kind = KIND_LOUD
		else:
			kind = KIND_WHISPER
	_pings.append({"pos": flat, "r": radius, "kind": kind})
	if _pings.size() > MAX_PINGS:
		_pings.pop_front()


func _player_flat() -> Vector2:
	return Vector2(player.global_position.x, player.global_position.z)


func _process(delta: float) -> void:
	if player == null:
		return
	if Input.is_action_just_pressed("map"):
		if is_open:
			_close(false)
		elif Game.state == Game.State.PLAYING and not get_tree().paused:
			_open()
	if is_open and Game.state != Game.State.PLAYING:
		_close(true)
	if Game.state == Game.State.PLAYING and not get_tree().paused:
		_timer += delta
		if _timer >= SAMPLE_EVERY:
			_timer = 0.0
			_record_point()
	if visible:
		queue_redraw()


func _record_point() -> void:
	var here := _player_flat()
	if not _points.is_empty():
		var last := _point_at(_points.size() - 1)
		if last.distance_to(here) < MIN_MOVE:
			return
	if _points.size() < MAX_POINTS:
		_points.append(here)
	else:
		_points[_point_start] = here
		_point_start = (_point_start + 1) % MAX_POINTS


## Read oldest to newest even after the bounded trace buffer wraps.
func _point_at(index: int) -> Vector2:
	return _points[(_point_start + index) % _points.size()]


## Consume gameplay input while reading the map, but let map and pause close it.
func _input(event: InputEvent) -> void:
	if not is_open:
		return
	if event.is_action("map") or event.is_action("pause"):
		return
	var block := false
	if event is InputEventKey:
		block = true
	elif event is InputEventMouseButton:
		block = true
	elif event is InputEventJoypadButton:
		block = true
	elif event is InputEventMouseMotion:
		block = true
	elif event is InputEventJoypadMotion:
		block = true
	if block:
		get_viewport().set_input_as_handled()


func _open() -> void:
	is_open = true
	_was_paused = get_tree().paused
	get_tree().paused = true
	visible = true
	_fade(1.0)


func _close(instant: bool) -> void:
	is_open = false
	get_tree().paused = _was_paused
	if instant:
		if _tween != null:
			_tween.kill()
		modulate.a = 0.0
		visible = false
	else:
		_fade(0.0)


func _fade(to: float) -> void:
	if _tween != null:
		_tween.kill()
	_tween = create_tween()
	_tween.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	_tween.tween_property(self, "modulate:a", to, 0.2)
	if to <= 0.0:
		_tween.tween_callback(_hide_if_closed)


func _hide_if_closed() -> void:
	if not is_open:
		visible = false


func _draw() -> void:
	if player == null:
		return
	draw_rect(Rect2(Vector2.ZERO, size), Color(0, 0, 0, 0.88))
	var player_pos := _player_flat()
	var scale_px := _map_scale(player_pos)
	var centre := size * 0.5 + Vector2(0, 6)
	_draw_pings(centre, player_pos, scale_px)
	_draw_path(centre, player_pos, scale_px)
	_draw_player_arrow(centre)
	_draw_labels()


## Set the scale from all recorded points so the explored route fits on screen.
func _map_scale(player_pos: Vector2) -> float:
	var half_x := MARGIN_M
	var half_y := MARGIN_M
	for v in _points:
		half_x = maxf(half_x, absf(v.x - player_pos.x) + MARGIN_M)
		half_y = maxf(half_y, absf(v.y - player_pos.y) + MARGIN_M)
	for pg in _pings:
		var pv: Vector2 = pg["pos"]
		half_x = maxf(half_x, absf(pv.x - player_pos.x) + MARGIN_M)
		half_y = maxf(half_y, absf(pv.y - player_pos.y) + MARGIN_M)
	var scale_x := size.x * 0.42 / half_x
	var scale_y := size.y * 0.40 / half_y
	var result := minf(scale_x, scale_y)
	return clampf(result, MIN_SCALE, MAX_SCALE)


func _draw_pings(centre: Vector2, player_pos: Vector2, scale_px: float) -> void:
	var t := Time.get_ticks_msec() / 1000.0
	for pg in _pings:
		var pv: Vector2 = pg["pos"]
		var kind: int = pg["kind"]
		var p := centre + (pv - player_pos) * scale_px
		var col := Style.CYAN
		var rad := 9.0
		if kind == KIND_WHISPER:
			rad = 5.0
		elif kind == KIND_PEBBLE:
			col = Style.GOLD
			rad = 6.0
		# Offset ripple phases by position so the markers don't pulse in unison.
		var ph := fposmod(t * 0.5 + pv.x * 0.13 + pv.y * 0.07, 1.0)
		draw_arc(p, rad * 0.5, 0.0, TAU, 24, Color(col, 0.35), 1.0, true)
		draw_arc(p, rad * (0.5 + ph), 0.0, TAU, 28, Color(col, 0.28 * (1.0 - ph)), 1.5, true)
		draw_circle(p, 1.5, Color(col, 0.6))


func _draw_path(centre: Vector2, player_pos: Vector2, scale_px: float) -> void:
	if _points.size() <= 1:
		return
	var line := PackedVector2Array()
	for i in range(_point_start, _points.size()):
		var v := _points[i]
		line.append(centre + (v - player_pos) * scale_px)
	for i in _point_start:
		var v := _points[i]
		line.append(centre + (v - player_pos) * scale_px)
	line.append(centre)
	draw_polyline(line, Color(Style.CYAN, 0.75), 1.5, true)


## Point the arrow up for yaw 0 (-Z).
func _draw_player_arrow(centre: Vector2) -> void:
	var yaw: float = player.rotation.y
	var fwd := Vector2(-sin(yaw), -cos(yaw))
	var side := Vector2(-fwd.y, fwd.x)
	var arrow := PackedVector2Array()
	arrow.append(centre + fwd * 11.0)
	arrow.append(centre - fwd * 7.0 + side * 7.0)
	arrow.append(centre - fwd * 3.0)
	arrow.append(centre - fwd * 7.0 - side * 7.0)
	draw_colored_polygon(arrow, Color.WHITE)


func _draw_labels() -> void:
	var font: Font = ThemeDB.fallback_font
	var sz := size
	draw_string(font, Vector2(0, 52), "EXPLORED", HORIZONTAL_ALIGNMENT_CENTER, sz.x, 26, Style.CYAN)
	draw_string(font, Vector2(sz.x - 60, 36), "N", HORIZONTAL_ALIGNMENT_CENTER, 24, 18, Style.MUTED)
	draw_line(Vector2(sz.x - 48, 46), Vector2(sz.x - 48, 70), Style.MUTED, 1.5)
	var ly := sz.y - 70.0
	var lx := 40.0
	draw_line(Vector2(lx, ly), Vector2(lx + 22, ly), Style.CYAN, 2.0)
	draw_string(font, Vector2(lx + 30, ly + 5), "Path", HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Style.TEXT)
	draw_arc(Vector2(lx + 11, ly + 24), 7.0, 0.0, TAU, 20, Style.CYAN, 1.5, true)
	draw_string(font, Vector2(lx + 30, ly + 29), "Ping", HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Style.TEXT)
	draw_arc(Vector2(lx + 11, ly + 48), 5.0, 0.0, TAU, 20, Style.GOLD, 1.5, true)
	draw_string(font, Vector2(lx + 30, ly + 53), "Pebble", HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Style.TEXT)
	draw_string(font, Vector2(0, sz.y - 36), "[M] close", HORIZONTAL_ALIGNMENT_CENTER, sz.x, 18, Style.MUTED)
