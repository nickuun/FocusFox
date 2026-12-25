extends Node
class_name DesktopFox

const FOX_SCENE: PackedScene = preload("res://src/planetoid/planetoid.tscn")
# The break-time toy: a ball of yarn (assets/den_items/balls/src/yarn-ball.aseprite). The PNG is
# padded so the round part sits dead centre, with the loose strand trailing off to the right;
# BALL_SPRITE_PX is that round part's diameter, which is all the physics sees.
const BALL_TEXTURE: Texture2D = preload("res://assets/den_items/balls/yarn-ball.png")
const BALL_SPRITE_PX := 22.0

@export var fox_window_size := Vector2i(320, 320)
@export var fox_window_padding := Vector2i(128, 128)
@export var use_usable_screen_area := true
@export var fox_edge_padding := 2.0
@export var sit_height := 48.0  # pixels the fox's feet rest above the screen bottom
@export var fox_gravity := 2450.0
@export var fox_bounce := 0.18
@export var throw_boost := 0.72
@export var max_throw_speed := 1850.0
@export var floor_friction := 6.5
@export var hover_modulate := Color(1.12, 1.08, 1.16, 1.0)
@export var landing_offset := 16.0
@export var floor_snap_tolerance := 2.0
@export var rest_velocity_threshold := 24.0

@export_group("Break play")
@export var trot_speed := 360.0
@export var pounce_range := 220.0   # distance the fox leaps from to land on the ball
@export var pounce_duration := 0.52
@export var pounce_height := 95.0   # arc peak, multiplied by fox scale
@export var settle_min := 2.0
@export var settle_max := 4.5
@export var play_gap_min := 6.0
@export var play_gap_max := 12.0
@export var thrown_chase_seconds := 4.0
@export var thrown_chase_speed_multiplier := 1.55
@export var thrown_chase_lead_seconds := 0.22
@export var ball_relative_scale := 2.0  # whole multiples keep its pixels even
@export var ball_window_padding := 56
@export var ball_gravity := 2600.0
@export var ball_bounce := 0.62
@export var ball_floor_friction := 2.4
@export var ball_throw_boost := 0.85
@export var ball_max_throw_speed := 2600.0
@export var ball_rest_threshold := 28.0
@export var ball_kick_up := 540.0
@export var ball_kick_side := 360.0

const CHASE_STUCK_SECONDS := 0.45
const CHASE_REACHED_PADDING := 8.0

## "Fox size" in notches, 1-4. One notch is one size regardless of art style.
var fox_scale := 1.0
var fox_opacity := 1.0
var click_through_enabled := false
var hover_fade_enabled := false
var body_speed_multiplier := 1.0

## The window that owns every overlay, so they stay out of the taskbar and
## alt-tab. This is the launcher (root) window; see OverlayWindow. Set by World
## before use.
var overlay_owner: Window

var _overlay_window: Window
var _overlay_root: Node2D
var _fox: RigidBody2D
var _fox_screen_position := Vector2.ZERO
var _fox_velocity := Vector2.ZERO
var _last_mouse_screen_position := Vector2.ZERO
var _mouse_velocity := Vector2.ZERO
var _dragging := false
var _drag_screen_offset := Vector2.ZERO
var _hovering := false
var _resting_on_floor := false
## Picked up or thrown since it last came to rest. Only then does its speed count for
## Zoomies: a plain fall from mid-screen to the taskbar passes the threshold by itself,
## which unlocked the secret achievement on every first launch.
var _flung := false
# Rendered footprint of the fox sprite at body scale 1 (texture * sprite's own
# scale). Cached from the fox/preview so the overlay window always fits the fox.
var _fox_sprite_base := Vector2(160.0, 160.0)

var _activity := "idle"  # idle / working / break
var _ball_window: Window
var _ball_root: Node2D
var _ball_sprite: Sprite2D
var _ball_active := false
var _ball_screen_position := Vector2.ZERO
var _ball_velocity := Vector2.ZERO
var _ball_dragging := false
var _ball_drag_offset := Vector2.ZERO
var _ball_resting := false
var _ball_px := 60.0
var _play_state := "none"  # none / trot / pounce / settle / gap
var _settle_timer := 0.0
var _gap_timer := 0.0
var _chase_reached_timer := 0.0
var _player_throw_chase_timer := 0.0
var _pounce_t := 0.0
var _pounce_start := Vector2.ZERO
var _pounce_target := Vector2.ZERO
var _pounce_peak := 0.0

## Physical pixels per design unit inside the launcher window. The overlay windows have
## no equivalent, so this is the factor between the two — see _fox_preview_scale().
const OVERLAY_PIXEL_SCALE := 2.0

## Body scale per notch of "Fox size", per art style. Whole numbers only — see
## _fox_pixel_scale() for why these two values, and why they differ.
const STYLE_SIZE_STEP := {
	"classic": 2.0,
	"drawn": 1.0,
}

## Which art the fox is drawn in: "drawn" (the hand-drawn set, the default) or
## "classic" (the 32px sheet). Pushed onto every fox alongside the palette, since both
## are cosmetic settings the player owns. See planetoid.gd on why the two differ in size.
var fox_style := "drawn"

var fox_palette := "default"
## What the drawn fox wears: an id from assets/fox/accessories/accessories.json, or "".
var fox_accessory := ""
var fox_accessory_colourway := "original"
var _palettes := {
	"default": [Color("d67941"), Color("9d5021")],
	"red": [Color("d6534a"), Color("9e2c22")],
	"gray": [Color("b0b0b0"), Color("6b6b6b")],
	"lightbrown": [Color("c89b6a"), Color("936a3c")],
	"darkbrown": [Color("8a5a30"), Color("543313")],
	"black": [Color("4a4a4a"), Color("1e1e1e")],
}

signal fox_spawned_changed(active: bool)
signal status_changed(message: String)
signal fox_clicked  ## Emitted when the player clicks/pets the fox body.


func initialize() -> void:
	_last_mouse_screen_position = Vector2(DisplayServer.mouse_get_position())


func physics_step(delta: float) -> void:
	if not is_instance_valid(_fox):
		return

	var mouse_screen_position := Vector2(DisplayServer.mouse_get_position())
	_mouse_velocity = (mouse_screen_position - _last_mouse_screen_position) / maxf(delta, 0.001)
	_last_mouse_screen_position = mouse_screen_position

	if _dragging:
		_fox_screen_position = (mouse_screen_position + _drag_screen_offset).round()
		_fox_velocity = _mouse_velocity
	else:
		var skip_gravity := false
		if _play_state != "none":
			skip_gravity = _update_ball_play(delta)
		if not skip_gravity:
			_apply_gravity(delta)
		_update_hover(mouse_screen_position)

	_apply_screen_bounds()
	_fox_screen_position = _fox_screen_position.round()
	_sync_overlay_window()

	if _ball_active:
		_update_ball_physics(delta, mouse_screen_position)
		_sync_ball_window()

	# Report fox speed for the "Zoomies" achievement every frame — speed the player
	# caused, not gravity's.
	if _dragging or _flung:
		Achievements.on_fox_speed(_fox_velocity.length())


func handle_overlay_input(event: InputEvent) -> void:
	if click_through_enabled:
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		var mouse_screen_position := Vector2(DisplayServer.mouse_get_position())
		if event.pressed:
			if _local_position_hits_fox(event.position):
				fox_clicked.emit()
				Achievements.on_fox_petted()
				_start_drag(mouse_screen_position)
				get_viewport().set_input_as_handled()
		elif _dragging:
			_release_drag()
			get_viewport().set_input_as_handled()


func apply_visual_settings() -> void:
	_apply_fox_visual_state()
	_apply_click_through_mode()
	_apply_fox_settings(_fox)
	# Full cosmetics, not just style and palette: changing "Fox size" while the fox is out
	# has to resize its body AND its overlay window. Updating one without the other left
	# the window at the old size while everything positional used the new scale, which
	# clipped the fox against the window edge.
	apply_cosmetics_to(_fox)


## `in_design_space` is true for the foxes that live inside the launcher (the menu room
## and the settings preview) and false for the one out on the desktop. It only changes the
## body scale — see _fox_preview_scale() for why the two differ.
func apply_cosmetics_to(node: RigidBody2D, in_design_space := false) -> void:
	if not is_instance_valid(node):
		return
	# Style first: the body scale depends on it, and so do the palette and the size cache,
	# which all read whichever sprite the style selected.
	_apply_style_to(node)
	var pixel_scale := _fox_preview_scale() if in_design_space else _fox_pixel_scale()
	node.scale = Vector2.ONE * pixel_scale
	node.call("set_body_theme", "fox")
	node.call("set_body_rotation_speed", body_speed_multiplier)
	_apply_palette_to(node)
	if node.has_method("set_accessory"):
		node.call("set_accessory", fox_accessory, fox_accessory_colourway)
	_cache_sprite_base(node)
	_update_window_size_for_scale(pixel_scale)


func _apply_style_to(node: RigidBody2D) -> void:
	if is_instance_valid(node) and node.has_method("set_fox_style_name"):
		node.call("set_fox_style_name", fox_style)


func _apply_palette_to(node: RigidBody2D) -> void:
	if not is_instance_valid(node) or not node.has_method("set_palette"):
		return
	var is_rainbow := fox_palette == "rainbow"
	var pair: Array = _palettes.get(fox_palette, _palettes["default"])
	node.call("set_palette", pair[0], pair[1], is_rainbow)


func _cache_sprite_base(node: RigidBody2D) -> void:
	if not is_instance_valid(node) or not node.has_method("get_sprite_pixel_size"):
		return
	var size: Variant = node.call("get_sprite_pixel_size")
	if size is Vector2 and (size as Vector2).x > 0.0 and (size as Vector2).y > 0.0:
		_fox_sprite_base = size


func spawn_fox(spawn_position: Vector2) -> void:
	_create_overlay_window()
	if not is_instance_valid(_fox):
		_fox = FOX_SCENE.instantiate() as RigidBody2D
		_overlay_root.add_child(_fox)
		_fox.position = Vector2(_get_window_size_for_scale()) * 0.5
		_fox.mass = 1.0
		_fox.freeze = true
		_fox.linear_velocity = Vector2.ZERO
		_fox.angular_velocity = 0.0
		_fox.call("set_highlight", false, hover_modulate)
		apply_cosmetics_to(_fox)
	_fox_screen_position = spawn_position
	_fox_velocity = Vector2.ZERO
	_flung = false
	_dragging = false
	_hovering = false
	_overlay_window.show()
	OverlayWindow.claim(_overlay_window)
	_apply_click_through_mode()
	_sync_overlay_window()
	_apply_activity()
	fox_spawned_changed.emit(true)


func spawn_at_screen_center() -> void:
	var screen_rect := _get_target_screen_rect()
	spawn_fox(Vector2(screen_rect.get_center()))
	status_changed.emit("Fox spawned")


func despawn_fox() -> void:
	_end_ball_play()
	if is_instance_valid(_overlay_window):
		_overlay_window.hide()
	if is_instance_valid(_fox):
		_fox.queue_free()
		_fox = null
	_dragging = false
	_hovering = false
	fox_spawned_changed.emit(false)
	status_changed.emit("Fox hidden")


func celebrate() -> void:
	# A little happy bounce — used when a session starts or completes.
	if is_instance_valid(_fox):
		_resting_on_floor = false
		_fox_velocity.y = -560.0 * _fox_pixel_scale()
		_fox.call("pulse_click")


# --- Activity / behaviour --------------------------------------------------

func set_activity(activity: String) -> void:
	# "idle" (resting), "working" (sleeps while you focus), "break" (plays with a ball).
	_activity = activity
	_apply_activity()


func _apply_activity() -> void:
	if not is_instance_valid(_fox):
		return
	match _activity:
		"working":
			_end_ball_play()
			_fox.call("set_base_state", "sleep")
		"break":
			_fox.call("set_base_state", "idle")
			if _play_state == "none":
				_start_ball_play()
		_:
			_end_ball_play()
			_fox.call("set_base_state", "idle")


func _start_ball_play() -> void:
	# One ball for the whole break; the fox keeps going back to play with it,
	# and the player can grab and throw it at any time.
	_spawn_ball()
	_begin_chase()


func _begin_chase() -> void:
	if not is_instance_valid(_fox):
		return
	_play_state = "trot"
	_chase_reached_timer = 0.0
	_chase_anim = ""
	_update_chase_anim()


## The chase's gait. A ball you threw is chased faster (thrown_chase_speed_multiplier),
## so the fox runs for it; her own ball play stays a trot. Re-checked every chase frame,
## since the throw window can run out mid-chase, and only switched on a change so the
## clip isn't restarted 60 times a second.
var _chase_anim := ""


func _update_chase_anim() -> void:
	var gait := "run" if _player_throw_chase_timer > 0.0 else "trot"
	if gait != _chase_anim and is_instance_valid(_fox):
		_chase_anim = gait
		_fox.call("set_loop_anim", gait)


func _update_ball_play(delta: float) -> bool:
	# Returns true when it has fully taken over the fox's position this frame
	# (during the scripted pounce arc), so the caller skips gravity.
	_player_throw_chase_timer = maxf(0.0, _player_throw_chase_timer - delta)
	match _play_state:
		"trot":
			if not _ball_active:
				_play_state = "none"
				return false
			_update_chase_anim()
			var ball_dx_before := _ball_screen_position.x - _fox_screen_position.x
			var chase_x := _ball_chase_target_x()
			var chase_dx_before := chase_x - _fox_screen_position.x
			_fox.call("set_facing", _pounce_direction(chase_dx_before, ball_dx_before))
			_fox_screen_position.x = move_toward(_fox_screen_position.x, chase_x, _current_chase_speed() * delta)
			_fox_velocity.x = 0.0
			var ball_dx_after := _ball_screen_position.x - _fox_screen_position.x
			var reached_ball := absf(ball_dx_after) <= _chase_reached_distance()
			var ball_ready := _ball_ready_for_pounce()
			if ball_ready and (absf(ball_dx_before) <= pounce_range or absf(ball_dx_after) <= pounce_range):
				_begin_pounce(_pounce_direction(ball_dx_before, ball_dx_after))
			elif _player_throw_chase_timer > 0.0 and _ball_ready_for_moving_pounce(ball_dx_after):
				_begin_pounce(_pounce_direction(ball_dx_before, ball_dx_after))
			elif reached_ball and not _ball_dragging:
				_chase_reached_timer += delta
				if _chase_reached_timer >= CHASE_STUCK_SECONDS and _ball_can_be_forced_to_rest():
					_ball_screen_position.y = _ball_floor_y(_ball_px)
					_ball_velocity = Vector2.ZERO
					_ball_resting = true
					_begin_pounce(_pounce_direction(ball_dx_before, ball_dx_after))
			else:
				_chase_reached_timer = 0.0
			return false
		"pounce":
			_pounce_t += delta / maxf(0.1, pounce_duration)
			var t := clampf(_pounce_t, 0.0, 1.0)
			var arc := -_pounce_peak * 4.0 * t * (1.0 - t)
			_fox_screen_position = Vector2(
				lerpf(_pounce_start.x, _pounce_target.x, t),
				lerpf(_pounce_start.y, _pounce_target.y, t) + arc
			)
			_fox_velocity = Vector2.ZERO
			_resting_on_floor = false
			if t >= 1.0:
				_fox_screen_position = _pounce_target
				_resting_on_floor = true
				_enter_settle()
			return true
		"settle":
			_settle_timer -= delta
			if _settle_timer <= 0.0:
				_begin_gap()
			return false
		"gap":
			_gap_timer -= delta
			# Player throws get chased while they bounce; autonomous play waits
			# for the ball to settle before looping back in.
			if _ball_active and not _ball_dragging and (_player_throw_chase_timer > 0.0 or (_gap_timer <= 0.0 and _ball_resting)):
				_begin_chase()
			return false
	return false


func _current_chase_speed() -> float:
	if _player_throw_chase_timer > 0.0:
		return trot_speed * thrown_chase_speed_multiplier
	return trot_speed


func _ball_chase_target_x() -> float:
	var target_x := _ball_screen_position.x
	if _player_throw_chase_timer > 0.0 and not _ball_resting:
		target_x += _ball_velocity.x * thrown_chase_lead_seconds
	var rect := _get_target_screen_rect()
	var half := _fox_visual_half()
	return clampf(target_x, float(rect.position.x) + half.x, float(rect.end.x) - half.x)


func _ball_ready_for_pounce() -> bool:
	return _ball_resting and not _ball_dragging and _fox_ready_to_pounce()


func _ball_ready_for_moving_pounce(ball_dx: float) -> bool:
	if _ball_dragging or _ball_resting or not _fox_ready_to_pounce():
		return false
	var floor_y := _ball_floor_y(_ball_px)
	var floor_distance := absf(_ball_screen_position.y - floor_y)
	var floor_window := maxf(_ball_radius() * 1.35, pounce_height * _fox_pixel_scale() * 0.45)
	var not_rising_fast := _ball_velocity.y >= -ball_rest_threshold * 2.0
	return absf(ball_dx) <= pounce_range * 0.7 and floor_distance <= floor_window and not_rising_fast


func _ball_can_be_forced_to_rest() -> bool:
	if _ball_dragging or not _fox_ready_to_pounce():
		return false
	var floor_y := _ball_floor_y(_ball_px)
	var floor_distance := absf(_ball_screen_position.y - floor_y)
	var floor_tolerance := maxf(floor_snap_tolerance * 2.0, _ball_radius() * 0.35)
	return floor_distance <= floor_tolerance and absf(_ball_velocity.y) <= ball_rest_threshold * 2.0


func _fox_ready_to_pounce() -> bool:
	if _resting_on_floor:
		return true
	return absf(_fox_screen_position.y - _floor_center_y()) <= floor_snap_tolerance * 2.0


func _chase_reached_distance() -> float:
	return _ball_radius() + CHASE_REACHED_PADDING * _fox_pixel_scale()


func _pounce_direction(primary_dx: float, fallback_dx: float = 0.0) -> float:
	var direction := signf(primary_dx)
	if direction == 0.0:
		direction = signf(fallback_dx)
	if direction == 0.0:
		direction = 1.0
	return direction


func _begin_pounce(direction: float) -> void:
	_play_state = "pounce"
	_chase_reached_timer = 0.0
	_resting_on_floor = false
	_fox_velocity = Vector2.ZERO
	_pounce_t = 0.0
	_pounce_start = _fox_screen_position
	_pounce_target = Vector2(_ball_screen_position.x, _floor_center_y())
	_pounce_peak = pounce_height * _fox_pixel_scale()
	_fox.call("set_facing", direction)
	_fox.call("play_pounce", pounce_duration)
	Achievements.on_ball_chased()


func _floor_center_y() -> float:
	var rect := _get_target_screen_rect()
	return float(rect.end.y) - _get_floor_offset() - _fox_visual_half().y + landing_offset * _fox_pixel_scale()


func _enter_settle() -> void:
	_play_state = "settle"
	_settle_timer = randf_range(settle_min, settle_max)
	_fox.call("set_base_state", "idle")
	_kick_ball()


func _kick_ball() -> void:
	# The fox boops the ball as it lands, popping it into a little bounce.
	if not _ball_active or _ball_dragging:
		return
	var dir := signf(_ball_screen_position.x - _fox_screen_position.x)
	if dir == 0.0:
		dir = 1.0 if randf() < 0.5 else -1.0
	_ball_velocity = Vector2(dir * ball_kick_side, -ball_kick_up)
	_ball_resting = false


func _begin_gap() -> void:
	_play_state = "gap"
	_gap_timer = randf_range(play_gap_min, play_gap_max)


func _end_ball_play() -> void:
	_play_state = "none"
	_despawn_ball()


# --- Ball overlay window ---------------------------------------------------

func handle_ball_input(event: InputEvent) -> void:
	if click_through_enabled or not _ball_active:
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		var mouse := Vector2(DisplayServer.mouse_get_position())
		if event.pressed:
			if _ball_local_hits(event.position):
				_start_ball_drag(mouse)
				get_viewport().set_input_as_handled()
		elif _ball_dragging:
			_release_ball_drag()
			get_viewport().set_input_as_handled()


func _ball_local_hits(local_position: Vector2) -> bool:
	return local_position.distance_to(Vector2(_ball_window.size) * 0.5) <= _ball_radius()


func _start_ball_drag(mouse_screen_position: Vector2) -> void:
	_ball_dragging = true
	_ball_resting = false
	_player_throw_chase_timer = 0.0
	_ball_drag_offset = _ball_screen_position - mouse_screen_position
	_ball_velocity = Vector2.ZERO
	if is_instance_valid(_fox):
		_fox.call("pulse_click")


func _release_ball_drag() -> void:
	_ball_dragging = false
	_ball_resting = false
	_ball_velocity = (_mouse_velocity * ball_throw_boost).limit_length(ball_max_throw_speed)
	_begin_player_throw_chase()


func _begin_player_throw_chase() -> void:
	if _activity != "break" or not _ball_active or not is_instance_valid(_fox):
		return
	_player_throw_chase_timer = thrown_chase_seconds
	_chase_reached_timer = 0.0
	if _play_state in ["none", "trot", "settle", "gap"]:
		_begin_chase()


func _update_ball_physics(delta: float, mouse_screen_position: Vector2) -> void:
	if _ball_dragging:
		_ball_screen_position = mouse_screen_position + _ball_drag_offset
		_ball_velocity = _mouse_velocity
		_ball_resting = false
	elif not _ball_resting:
		_ball_velocity.y += ball_gravity * delta
		_ball_screen_position += _ball_velocity * delta
	_apply_ball_bounds(delta)
	_ball_screen_position = _ball_screen_position.round()


func _apply_ball_bounds(delta: float) -> void:
	var rect := _get_target_screen_rect()
	var r := _ball_radius()
	var min_x := float(rect.position.x) + r
	var max_x := float(rect.end.x) - r
	var min_y := float(rect.position.y) + r
	var floor_y := _ground_contact_y() - r
	var on_floor := false

	if _ball_screen_position.x < min_x:
		_ball_screen_position.x = min_x
		_ball_velocity.x = absf(_ball_velocity.x) * ball_bounce
	elif _ball_screen_position.x > max_x:
		_ball_screen_position.x = max_x
		_ball_velocity.x = -absf(_ball_velocity.x) * ball_bounce

	if _ball_screen_position.y < min_y:
		_ball_screen_position.y = min_y
		_ball_velocity.y = absf(_ball_velocity.y) * ball_bounce
	elif _ball_screen_position.y >= floor_y:
		_ball_screen_position.y = floor_y
		on_floor = true
		if absf(_ball_velocity.y) > ball_rest_threshold:
			_ball_velocity.y = -absf(_ball_velocity.y) * ball_bounce
		else:
			_ball_velocity.y = 0.0
		_ball_velocity.x = move_toward(_ball_velocity.x, 0.0, ball_floor_friction * 100.0 * delta)

	if _ball_dragging:
		_ball_resting = false
	elif on_floor and absf(_ball_velocity.y) <= ball_rest_threshold and absf(_ball_velocity.x) <= ball_rest_threshold:
		_ball_velocity = Vector2.ZERO
		_ball_resting = true
	elif not on_floor:
		_ball_resting = false


func _ball_radius() -> float:
	return _ball_px * 0.5


func _ensure_ball_window() -> void:
	if is_instance_valid(_ball_window):
		return
	var window := OverlayWindow.create(overlay_owner, "FocusFoxBall", Vector2i(64, 64))
	window.window_input.connect(handle_ball_input)
	var root := Node2D.new()
	root.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	window.add_child(root)
	var sprite := Sprite2D.new()
	sprite.texture = BALL_TEXTURE
	root.add_child(sprite)
	_ball_window = window
	_ball_root = root
	_ball_sprite = sprite


func _spawn_ball() -> void:
	_ensure_ball_window()
	_ball_px = BALL_SPRITE_PX * _fox_pixel_scale() * ball_relative_scale
	# Sized for the whole texture, not just the round part, so the strand isn't clipped.
	var drawn_px := float(BALL_TEXTURE.get_width()) * _fox_pixel_scale() * ball_relative_scale
	var win := int(ceil(maxf(_ball_px, drawn_px))) + ball_window_padding
	_ball_window.size = Vector2i(win, win)
	_ball_sprite.scale = Vector2.ONE * (_fox_pixel_scale() * ball_relative_scale)
	_ball_sprite.position = Vector2(_ball_window.size) * 0.5

	var rect := _get_target_screen_rect()
	var half := _fox_visual_half()
	var min_x := float(rect.position.x) + half.x
	var max_x := float(rect.end.x) - half.x
	var mid := (min_x + max_x) * 0.5
	var ball_x: float
	if _fox_screen_position.x < mid:
		ball_x = randf_range(mid + (max_x - mid) * 0.2, max_x)
	else:
		ball_x = randf_range(min_x, mid - (mid - min_x) * 0.2)
	_ball_screen_position = Vector2(ball_x, _ball_floor_y(_ball_px))
	_ball_velocity = Vector2.ZERO
	_ball_resting = true
	_ball_dragging = false
	_ball_active = true
	_ball_window.show()
	OverlayWindow.claim(_ball_window)
	_apply_ball_passthrough()
	_sync_ball_window()


func _despawn_ball() -> void:
	_ball_active = false
	_ball_dragging = false
	if is_instance_valid(_ball_window):
		_ball_window.hide()


func _apply_ball_passthrough() -> void:
	if not is_instance_valid(_ball_window):
		return
	var id := _ball_window.get_window_id()
	_ball_window.mouse_passthrough = false
	DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_MOUSE_PASSTHROUGH, false, id)
	var polygon := _ball_full_polygon() if click_through_enabled else _ball_circle_polygon()
	_ball_window.mouse_passthrough_polygon = polygon
	DisplayServer.window_set_mouse_passthrough(polygon, id)


func _ball_full_polygon() -> PackedVector2Array:
	var size := Vector2(_ball_window.size)
	return PackedVector2Array([Vector2.ZERO, Vector2(size.x, 0.0), size, Vector2(0.0, size.y)])


func _ball_circle_polygon() -> PackedVector2Array:
	var center := Vector2(_ball_window.size) * 0.5
	var radius := _ball_radius()
	var points := PackedVector2Array()
	for index in range(20):
		var angle := TAU * float(index) / 20.0
		points.append(center + Vector2(cos(angle), sin(angle)) * radius)
	return points


func _ground_contact_y() -> float:
	# The screen-space line where things visually rest on the floor. The fox's feet
	# land here (see _floor_center_y / _resolve_fox_bounds), so the ball must share it
	# to sit on the same taskbar-aware ground instead of floating above it.
	return float(_get_target_screen_rect().end.y) - _get_floor_offset() + landing_offset * _fox_pixel_scale()


func _ball_floor_y(ball_px: float) -> float:
	return _ground_contact_y() - ball_px * 0.5


func _sync_ball_window() -> void:
	if is_instance_valid(_ball_window):
		_ball_window.position = Vector2i((_ball_screen_position - Vector2(_ball_window.size) * 0.5).round())


## Rebuilds the overlay OS windows and re-claims their ownership. Windows hides a
## window's owned children while the owner is minimized and Godot never learns
## about it, so re-showing is the only reliable way back. World calls this after it
## un-minimizes the launcher behind the OS's back (Win+D, show-desktop). Rare
## enough that the cost of recreating the windows doesn't matter.
func reassert_overlays() -> void:
	if not is_instance_valid(_fox) or not is_instance_valid(_overlay_window):
		return
	_overlay_window.hide()
	_overlay_window.show()
	OverlayWindow.claim(_overlay_window)
	if _ball_active and is_instance_valid(_ball_window):
		_ball_window.hide()
		_ball_window.show()
		OverlayWindow.claim(_ball_window)
	# Recreated windows lose their passthrough region and position.
	_apply_click_through_mode()
	_sync_overlay_window()
	_sync_ball_window()


func reset_fox_position() -> void:
	if not is_instance_valid(_fox):
		return
	var screen_rect := _get_target_screen_rect()
	var visual_half := _fox_visual_half()
	_fox_screen_position = Vector2(screen_rect.position.x + screen_rect.size.x * 0.5, screen_rect.end.y - _get_floor_offset() - visual_half.y + landing_offset * _fox_pixel_scale())
	_fox_velocity = Vector2.ZERO
	_dragging = false
	_sync_overlay_window()
	status_changed.emit("Fox position reset")


func is_spawned() -> bool:
	return is_instance_valid(_fox)


func get_fox_radius(preview_fox: RigidBody2D) -> float:
	if is_instance_valid(_fox):
		var radius: Variant = _fox.call("get_pick_radius")
		if typeof(radius) == TYPE_FLOAT or typeof(radius) == TYPE_INT:
			return float(radius)
	if is_instance_valid(preview_fox):
		var preview_radius: Variant = preview_fox.call("get_pick_radius")
		if typeof(preview_radius) == TYPE_FLOAT or typeof(preview_radius) == TYPE_INT:
			return float(preview_radius)
	return 64.0


func get_preview_screen_position(preview_fox: RigidBody2D) -> Vector2:
	var window := get_window()
	var viewport_size := get_tree().root.get_visible_rect().size
	var window_size := Vector2(window.size)
	var scale := Vector2.ONE
	if viewport_size.x > 0.0 and viewport_size.y > 0.0:
		scale = Vector2(window_size.x / viewport_size.x, window_size.y / viewport_size.y)
	return Vector2(window.position) + preview_fox.global_position * scale


func _apply_fox_settings(fox_node: RigidBody2D) -> void:
	if not is_instance_valid(fox_node):
		return
	# Through _fox_pixel_scale() like everything else: this used to round fox_scale itself
	# and so ignored the per-style step, which only went unnoticed because the caller
	# happens to run apply_cosmetics_to() straight afterwards and overwrite it.
	fox_node.scale = Vector2.ONE * _fox_pixel_scale()
	_apply_fox_visual_state()


func _apply_fox_visual_state() -> void:
	var target_alpha := fox_opacity
	if hover_fade_enabled:
		target_alpha = fox_opacity if (_hovering or _dragging) else 1.0
	if is_instance_valid(_fox):
		_fox.modulate.a = target_alpha


func _apply_click_through_mode() -> void:
	if not is_instance_valid(_overlay_window):
		return
	_overlay_window.mouse_passthrough = false
	DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_MOUSE_PASSTHROUGH, false, _overlay_window.get_window_id())
	var active_polygon := _get_full_window_polygon() if click_through_enabled else _get_fox_click_polygon()
	_overlay_window.mouse_passthrough_polygon = active_polygon
	DisplayServer.window_set_mouse_passthrough(active_polygon, _overlay_window.get_window_id())
	_apply_ball_passthrough()


func _get_full_window_polygon() -> PackedVector2Array:
	var size := Vector2(_get_window_size_for_scale())
	return PackedVector2Array([Vector2.ZERO, Vector2(size.x, 0.0), size, Vector2(0.0, size.y)])


func _get_fox_click_polygon() -> PackedVector2Array:
	# Square hit region matching the fox's full rendered footprint, so the corners
	# of the sprite (feet, tail tips) stay grabbable instead of a circle clipping them.
	var center := Vector2(_get_window_size_for_scale()) * 0.5
	var half := _fox_hit_half()
	return PackedVector2Array([
		center - half,
		Vector2(center.x + half.x, center.y - half.y),
		center + half,
		Vector2(center.x - half.x, center.y + half.y),
	])


func _create_overlay_window() -> void:
	if is_instance_valid(_overlay_window):
		return
	var window := OverlayWindow.create(overlay_owner, "FocusFoxOverlay", _get_window_size_for_scale())
	window.position = _get_offscreen_overlay_position()
	window.close_requested.connect(despawn_fox)
	window.window_input.connect(handle_overlay_input)

	var root := Node2D.new()
	root.name = "OverlayWorld"
	root.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	window.add_child(root)
	_overlay_window = window
	_overlay_root = root


func _get_offscreen_overlay_position() -> Vector2i:
	var screen_rect := _get_target_screen_rect()
	return screen_rect.end + _get_window_size_for_scale() + Vector2i(96, 96)


## The whole-number body scale the fox is drawn and simulated at. Everything that has to
## agree with the fox's size reads this — the overlay window, the pounce height, the ball,
## where the floor is — so the two styles stay consistent by going through one place.
##
## Whole numbers only: the overlay window does no scaling of its own and the project
## filters nearest, so a fractional scale tears the art.
##
## One notch of "Fox size" is meant to be one size, whichever fox is drawing it. The two
## styles draw very different amounts of fox per unit of body scale — about 100px for the
## classic sheet (32px of art baked at 5x, most of the frame empty) against about 220px
## for the drawn set — so the classic one takes two steps for every one of the drawn
## fox's. Both land near 200/400/600/800px, and switching art style never resizes the pet.
##
## An earlier version subtracted a step from the drawn fox instead. That collapsed the
## bottom of the slider: notches 1 and 2 both clamped to a body scale of 1 and produced
## an identical fox.
func _fox_pixel_scale() -> float:
	var step := maxf(1.0, roundf(fox_scale))
	return step * float(STYLE_SIZE_STEP.get(fox_style, 1.0))


## The same fox, drawn inside the launcher instead of an overlay — the menu room and the
## settings preview.
##
## The launcher renders the 960x540 design space at 2x; an overlay Window does no scaling
## of its own. So the identical body scale draws the fox at *half* the size once it leaves
## for the desktop, which is what used to make it shrink on Start. Dividing by the same 2
## puts both at the same number of physical pixels per source texel.
##
## Halving keeps that number whole, which the nearest filter needs: the overlay scale is
## always an integer, and the extra 2x the launcher applies cancels the halving exactly.
func _fox_preview_scale() -> float:
	return _fox_pixel_scale() / OVERLAY_PIXEL_SCALE


func _fox_visual_half() -> Vector2:
	# Half the rendered sprite footprint, used so the fox rests on the taskbar and
	# stays on-screen based on what you actually see (not the padded window size).
	return _fox_sprite_base * _fox_pixel_scale() * 0.5


func _fox_hit_half() -> Vector2:
	# Half-extent of the square hit region: the visual footprint plus one scaled
	# pixel of slack so the outermost sprite pixels (feet/tail) stay inside it.
	return _fox_visual_half() + Vector2.ONE * _fox_pixel_scale()


func _get_window_size_for_scale() -> Vector2i:
	var pixel_scale := _fox_pixel_scale()
	var footprint := _fox_sprite_base * pixel_scale
	return Vector2i(
		max(fox_window_size.x, int(ceil(footprint.x)) + fox_window_padding.x),
		max(fox_window_size.y, int(ceil(footprint.y)) + fox_window_padding.y)
	)


func _update_window_size_for_scale(_pixel_scale: float) -> void:
	if not is_instance_valid(_overlay_window):
		return
	var new_size := _get_window_size_for_scale()
	if _overlay_window.size != new_size:
		_overlay_window.size = new_size
	# Keep the fox centred in the (possibly resized) window so larger sizes are
	# never clipped against the window edge.
	if is_instance_valid(_fox):
		_fox.position = Vector2(new_size) * 0.5
	_sync_overlay_window()


func _start_drag(mouse_screen_position: Vector2) -> void:
	_dragging = true
	_flung = true
	_resting_on_floor = false
	_drag_screen_offset = _fox_screen_position - mouse_screen_position
	_fox_velocity = Vector2.ZERO
	_set_fox_highlight(true)
	_apply_fox_visual_state()
	if is_instance_valid(_fox):
		_fox.call("pulse_click")


func _release_drag() -> void:
	_dragging = false
	_resting_on_floor = false
	_fox_velocity = (_mouse_velocity * throw_boost).limit_length(max_throw_speed)
	_set_fox_highlight(false)
	_apply_fox_visual_state()


func _apply_gravity(delta: float) -> void:
	if _resting_on_floor:
		_fox_velocity = Vector2.ZERO
		return
	_fox_velocity.y += fox_gravity * delta
	_fox_screen_position += _fox_velocity * delta
	_fox_velocity.x = move_toward(_fox_velocity.x, 0.0, floor_friction * 100.0 * delta)


func _apply_screen_bounds() -> void:
	var screen_rect := _get_target_screen_rect()
	var visual_half := _fox_visual_half()
	var edge := fox_edge_padding
	var min_x := float(screen_rect.position.x) + visual_half.x + edge
	var max_x := float(screen_rect.end.x) - visual_half.x - edge
	var min_y := float(screen_rect.position.y) + visual_half.y + edge
	var floor_y := float(screen_rect.end.y) - _get_floor_offset() - visual_half.y + landing_offset * _fox_pixel_scale()
	var bumped := false
	var hit_floor := false

	if _fox_screen_position.x < min_x:
		_fox_screen_position.x = min_x
		if absf(_fox_velocity.x) > rest_velocity_threshold:
			_fox_velocity.x = absf(_fox_velocity.x) * fox_bounce
		else:
			_fox_velocity.x = 0.0
		bumped = true
	elif _fox_screen_position.x > max_x:
		_fox_screen_position.x = max_x
		if absf(_fox_velocity.x) > rest_velocity_threshold:
			_fox_velocity.x = -absf(_fox_velocity.x) * fox_bounce
		else:
			_fox_velocity.x = 0.0
		bumped = true

	if _fox_screen_position.y < min_y:
		_fox_screen_position.y = min_y
		if absf(_fox_velocity.y) > rest_velocity_threshold:
			_fox_velocity.y = absf(_fox_velocity.y) * fox_bounce
		else:
			_fox_velocity.y = 0.0
		bumped = true
	elif _fox_screen_position.y >= floor_y - floor_snap_tolerance:
		hit_floor = true
		_fox_screen_position.y = floor_y
		if absf(_fox_velocity.y) <= rest_velocity_threshold:
			_fox_velocity.y = 0.0
			if absf(_fox_velocity.x) <= rest_velocity_threshold:
				_fox_velocity.x = 0.0
				_resting_on_floor = true
				_flung = false
		else:
			_fox_velocity.y = -absf(_fox_velocity.y) * fox_bounce
			_fox_velocity.x = move_toward(_fox_velocity.x, 0.0, floor_friction * 120.0 / maxf(1.0, fox_scale))
			bumped = true

	if not hit_floor:
		_resting_on_floor = false

	if bumped and is_instance_valid(_fox):
		_fox.call("react_bumped")


func _get_floor_offset() -> float:
	# The fox's feet rest sit_height pixels above the bottom of the screen, so the
	# default clears a typical taskbar. Users can dial it for their own taskbar.
	return sit_height


func _sync_overlay_window() -> void:
	if is_instance_valid(_overlay_window):
		_overlay_window.position = Vector2i((_fox_screen_position - Vector2(_get_window_size_for_scale()) * 0.5).round())


func _update_hover(mouse_screen_position: Vector2) -> void:
	if not is_instance_valid(_overlay_window):
		return
	var local_mouse := mouse_screen_position - Vector2(_overlay_window.position)
	var hovering := _local_position_hits_fox(local_mouse)
	if hovering == _hovering:
		return
	_hovering = hovering
	_set_fox_highlight(_hovering)
	_apply_fox_visual_state()


func _local_position_hits_fox(local_position: Vector2) -> bool:
	var offset := (local_position - Vector2(_get_window_size_for_scale()) * 0.5).abs()
	var half := _fox_hit_half()
	return offset.x <= half.x and offset.y <= half.y


func _set_fox_highlight(highlighted: bool) -> void:
	if is_instance_valid(_fox):
		_fox.call("set_highlight", highlighted, hover_modulate)


## The monitor the launcher was last seen on (see _get_target_screen_rect).
var _home_screen := -1


func _get_target_screen_rect() -> Rect2i:
	# Full monitor rect; the taskbar is accounted for in _get_floor_offset() now.
	# The fox lives on the launcher's monitor, but a tucked launcher is parked past the
	# edge of every screen (OverlayWindow.offscreen_point), where Windows reports
	# whichever monitor is nearest. With two screens, the fox would jump to the other one
	# every time the launcher tucked away. So only an on-screen launcher moves her home.
	var idx := DisplayServer.window_get_current_screen()
	var window := get_tree().root
	var screen := Rect2i(DisplayServer.screen_get_position(idx), DisplayServer.screen_get_size(idx))
	if Rect2i(window.position, window.size).intersects(screen) or _home_screen < 0:
		_home_screen = idx
	elif _home_screen < DisplayServer.get_screen_count():
		idx = _home_screen
	return Rect2i(DisplayServer.screen_get_position(idx), DisplayServer.screen_get_size(idx))
