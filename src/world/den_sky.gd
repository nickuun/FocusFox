class_name DenSky
extends Node2D

## The sky outside the den's window, following the player's own clock.
##
## Sun by day, moon (in its real phase) and stars by night, dawn and dusk in between,
## clouds drifting across, the odd leaf blowing past in daylight and the odd shooting
## star or comet after dark. It also tints the room to match, so a night sky doesn't sit
## in a sunlit room.
##
## And the light that comes in: a patch of sun through the window that slides across the
## floor as the day goes on (moonlight, faintly, at night), and DenGlow.darkness, which
## switches the lamps on and stokes the fires.
##
## How it shows: every wall has its window glass cut out (room_import.py, template
## "glass"), and this is drawn behind the wall, first in Room. The wall covers everything
## but the glass, so nothing here needs clipping: leaves can fly from well outside the
## window and only appear while they cross it.
##
## Time is the local clock and nothing else: no location, no network. Sunrise and sunset
## are fixed (SUNRISE/SUNSET), which is wrong for most of the world by an hour or so
## either way but never wrong by a whole sky.
##
## For testing, `time_scale` runs a fast day and `hour_override` pins the hour; world.gd
## wires both to debug keys and to the --sky-hour / --sky-speed command-line arguments.

const SHADER := preload("res://src/world/den_sky.gdshader")

## The patch of room behind the window, in Room coordinates. The glass itself spans
## about x 52-145, y 0-245; this has a margin so the soft edge of the cut never shows
## the room's clear colour.
const SKY_RECT := Rect2(40.0, -6.0, 130.0, 272.0)

## Local hours.
const SUNRISE := 6.25
const SUNSET := 18.75

## Where the sun and moon travel, in the sky rect's own pixels. They rise from behind
## the hills at the left, top out high in the upper pane at midday, and set at the right.
## The glass is only ~95 px wide, so the arc is the window's, not the real sky's.
const ARC_LEFT := 26.0
const ARC_RIGHT := 98.0
const ARC_LOW := 214.0
const ARC_HIGH := 40.0
const HORIZON_Y := 196.0

## A known new moon (2000-01-06 18:14 UTC) and the synodic month, for the moon's phase.
const NEW_MOON_UNIX := 947182440.0
const SYNODIC_DAYS := 29.530588853

## Sky colours by sun elevation: -1 is the middle of the night, 0 the horizon, 1 noon.
## Between keys everything is blended, so dawn and dusk are a slide, not a cut.
## tint is what the room is multiplied by.
const KEYS := [
	{"e": -1.0, "top": Color("070b24"), "bottom": Color("19214c"), "glow": Color(0.35, 0.45, 0.8, 0.0),
		"tint": Color(0.56, 0.6, 0.8), "cloud": Color(0.24, 0.27, 0.4, 0.5), "shade": Color("161a30"),
		"far": Color("161c3c"), "near": Color("0d112a"), "stars": 1.0},
	{"e": -0.3, "top": Color("0e1438"), "bottom": Color("2c3264"), "glow": Color(0.5, 0.42, 0.75, 0.15),
		"tint": Color(0.6, 0.62, 0.82), "cloud": Color(0.3, 0.31, 0.46, 0.6), "shade": Color("1e2038"),
		"far": Color("1e2348"), "near": Color("131736"), "stars": 0.9},
	{"e": -0.1, "top": Color("28336e"), "bottom": Color("b86c88"), "glow": Color(1.0, 0.5, 0.42, 0.45),
		"tint": Color(0.74, 0.68, 0.82), "cloud": Color(0.88, 0.56, 0.62, 0.85), "shade": Color("5a4466"),
		"far": Color("3d3762"), "near": Color("262346"), "stars": 0.35},
	{"e": 0.0, "top": Color("43609f"), "bottom": Color("f3a273"), "glow": Color(1.0, 0.62, 0.35, 0.7),
		"tint": Color(0.93, 0.8, 0.76), "cloud": Color(1.0, 0.76, 0.62, 0.9), "shade": Color("a6708a"),
		"far": Color("6c6a8a"), "near": Color("4a4a68"), "stars": 0.0},
	{"e": 0.15, "top": Color("6b9bd6"), "bottom": Color("f6d09e"), "glow": Color(1.0, 0.82, 0.52, 0.4),
		"tint": Color(1.0, 0.93, 0.86), "cloud": Color(1.0, 0.94, 0.86, 0.9), "shade": Color("c8c0cc"),
		"far": Color("8ea2a6"), "near": Color("617c6a"), "stars": 0.0},
	{"e": 0.4, "top": Color("6aa6df"), "bottom": Color("b3d6ec"), "glow": Color(1.0, 0.95, 0.8, 0.1),
		"tint": Color(1.0, 1.0, 1.0), "cloud": Color(1.0, 1.0, 1.0, 0.92), "shade": Color("c6d2e2"),
		"far": Color("8fabb2"), "near": Color("5f8b6b"), "stars": 0.0},
	{"e": 1.0, "top": Color("5c9ddc"), "bottom": Color("a9d2ee"), "glow": Color(1.0, 0.95, 0.8, 0.0),
		"tint": Color(1.0, 1.0, 1.0), "cloud": Color(1.0, 1.0, 1.0, 0.92), "shade": Color("c6d2e2"),
		"far": Color("8fabb2"), "near": Color("5f8b6b"), "stars": 0.0},
]

## The foot of the window, where its light lands on the floor, in Room coordinates.
## The side wall's floor line runs (0, 433) to (184, 350); this is under the panes.
const PATCH_FROM := Vector2(112.0, 395.0)
## Which way the patch points across the floor, morning to evening (degrees, screen
## space, 0 is straight right, positive is down towards you).
const PATCH_ANGLE := Vector2(4.0, 26.0)
## How far it reaches: a long streak with the sun low, a short one with it high.
const PATCH_LENGTH := Vector2(215.0, 90.0)
const PATCH_WIDTH := 54.0

## Clouds drift this many sky pixels a second.
const WIND := 2.2

## Leaves blow past now and then in daylight, sometimes a few at once.
const LEAF_GAP := Vector2(25.0, 75.0)
const LEAF_COLOURS := [Color("6f9a4a"), Color("8bb05a"), Color("c9a640"), Color("d9823a"), Color("b9573a")]
## Shooting stars now and then after dark; one in COMET_ODDS is a slow comet instead.
const STAR_GAP := Vector2(35.0, 120.0)
const COMET_ODDS := 6

## "clock" follows the computer's time; "day" and "night" hold the sky there for
## anyone who'd rather. Saved by world.gd.
var mode := "clock":
	set(value):
		mode = value if value in ["clock", "day", "night"] else "clock"

## Sky hours per real second. 0 is the real clock.
var time_scale := 0.0:
	set(value):
		time_scale = value
		_fast_hour = current_hour()
		_fast_started = Time.get_ticks_msec()
## Pins the sky to this local hour (0-24). Negative for none.
var hour_override := -1.0

## The sky in the room, for window finds to paint from (see den_window.gd). There is
## only ever one room.
static var current: DenSky

## How wide the room is, so the sun can cross the back wall's windows in a day. Set by
## world.gd.
var room_width := 1952.0

## What gets the room tint: the wall, floor, finds and the room's fox. Only their RGB is
## touched, so anything fading their alpha (den dimming) carries on undisturbed.
var tint_targets: Array[CanvasItem] = []

var _rect: ColorRect
var _patch: PointLight2D
var _mat: ShaderMaterial
var _fx: Node2D
var _cloud_offset := 0.0
var _fast_hour := 0.0
var _fast_started := 0
var _leaves: Array[Dictionary] = []
var _streaks: Array[Dictionary] = []
var _leaf_wait := 4.0
var _star_wait := 8.0
var _elevation := 1.0
## The room tint right now; leaves take it too.
var _light := Color.WHITE


func _ready() -> void:
	current = self
	z_index = -1
	_mat = ShaderMaterial.new()
	_mat.shader = SHADER
	_mat.set_shader_parameter("rect_size", SKY_RECT.size)
	_mat.set_shader_parameter("horizon_y", HORIZON_Y)
	_rect = ColorRect.new()
	_rect.position = SKY_RECT.position
	_rect.size = SKY_RECT.size
	_rect.material = _mat
	_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# The room's lights mustn't light the sky.
	_rect.light_mask = 0
	add_child(_rect)
	_fx = Node2D.new()
	_fx.position = SKY_RECT.position
	_fx.light_mask = 0
	_fx.draw.connect(_draw_fx)
	add_child(_fx)
	_patch = PointLight2D.new()
	_patch.texture = _patch_texture()
	_patch.blend_mode = Light2D.BLEND_MODE_ADD
	_patch.range_z_min = RenderingServer.CANVAS_ITEM_Z_MIN
	_patch.range_z_max = -10
	add_child(_patch)
	DenGlow.match_canvas_layer(_patch)
	_cloud_offset = randf() * 1000.0
	_leaf_wait = randf_range(3.0, 12.0)
	_star_wait = randf_range(5.0, 20.0)
	_update_sky()


func _exit_tree() -> void:
	if current == self:
		current = null


func _process(delta: float) -> void:
	_cloud_offset += WIND * delta
	_update_sky()
	_update_fx(delta)


## The local hour the sky is showing, 0-24.
func current_hour() -> float:
	if hour_override >= 0.0:
		return fmod(hour_override, 24.0)
	match mode:
		"day":
			return 13.0
		"night":
			return 22.5
	if time_scale > 0.0:
		var elapsed := (Time.get_ticks_msec() - _fast_started) / 1000.0
		return fmod(_fast_hour + elapsed * time_scale, 24.0)
	var now := Time.get_datetime_dict_from_system()
	var frac := fmod(Time.get_unix_time_from_system(), 1.0)
	return now.hour + now.minute / 60.0 + (now.second + frac) / 3600.0


## Throw a leaf gust in by day or a shooting star by night, now. A debug key uses it.
func force_event() -> void:
	if _elevation > 0.0:
		_spawn_leaves()
	else:
		_spawn_streak()


func _update_sky() -> void:
	var hour := current_hour()
	var day_len := SUNSET - SUNRISE
	var sun := Vector2.ZERO
	var moon := Vector2.ZERO
	var night_f := 0.0
	if hour >= SUNRISE and hour < SUNSET:
		var f := (hour - SUNRISE) / day_len
		_elevation = sin(PI * f)
		sun = _arc(f)
	else:
		night_f = fmod(hour - SUNSET + 24.0, 24.0) / (24.0 - day_len)
		_elevation = -sin(PI * night_f)
		moon = _arc(night_f)
		# Below the horizon, sliding back from where it set to where it'll rise: only
		# its glow can show, and that has to track it rather than jump to the moon.
		sun = Vector2(lerpf(ARC_RIGHT, ARC_LEFT, night_f), ARC_LOW + 40.0 * sin(PI * night_f))

	var k := _keys_at(_elevation)
	_mat.set_shader_parameter("sky_top", k.top)
	_mat.set_shader_parameter("sky_bottom", k.bottom)
	_mat.set_shader_parameter("glow", k.glow)
	_mat.set_shader_parameter("glow_pos", sun)
	_mat.set_shader_parameter("sun_pos", sun)
	_mat.set_shader_parameter("sun_alpha", smoothstep(-0.12, 0.02, _elevation))
	var high := clampf(_elevation / 0.35, 0.0, 1.0)
	_mat.set_shader_parameter("sun_color", Color(1.0, 0.68, 0.38).lerp(Color(1.0, 0.97, 0.84), high))
	_mat.set_shader_parameter("moon_pos", moon)
	_mat.set_shader_parameter("moon_alpha", clampf(-_elevation * 6.0, 0.0, 1.0))
	_mat.set_shader_parameter("moon_phase", moon_phase())
	_mat.set_shader_parameter("star_alpha", k.stars)
	var cover := _cloud_cover(hour)
	_mat.set_shader_parameter("cloud_cover", cover)
	_mat.set_shader_parameter("cloud_offset", _cloud_offset)
	_mat.set_shader_parameter("cloud_light", k.cloud)
	_mat.set_shader_parameter("cloud_shade", k.shade)
	_mat.set_shader_parameter("hill_far", k.far)
	_mat.set_shader_parameter("hill_near", k.near)
	_light = k.tint
	DenGlow.darkness = clampf((0.12 - _elevation) / 0.42, 0.0, 1.0)
	_update_patch(hour, cover)
	for item in tint_targets:
		if is_instance_valid(item):
			item.modulate = Color(k.tint.r, k.tint.g, k.tint.b, item.modulate.a)


## The window's light on the floor. Sun by day, dimmed by cloud; a faint blue moon
## patch at night, as bright as the moon is full.
func _update_patch(hour: float, cover: float) -> void:
	var day_f := clampf((hour - SUNRISE) / (SUNSET - SUNRISE), 0.0, 1.0)
	var sun_e := maxf(_elevation, 0.0)
	var energy := 0.0
	var colour := Color.WHITE
	if _elevation > 0.0:
		energy = smoothstep(0.02, 0.2, _elevation) * (1.0 - 0.7 * cover) * 0.42
		colour = Color(1.0, 0.72, 0.46).lerp(Color(1.0, 0.95, 0.84), clampf(_elevation / 0.4, 0.0, 1.0))
	else:
		var full := (1.0 - cos(TAU * moon_phase())) * 0.5
		energy = clampf(-_elevation * 6.0, 0.0, 1.0) * full * (1.0 - 0.6 * cover) * 0.16
		colour = Color(0.62, 0.72, 1.0)
		# The moon crosses the same way the sun does; its patch follows it.
		day_f = fmod(hour - SUNSET + 24.0, 24.0) / (24.0 - (SUNSET - SUNRISE))
		sun_e = -_elevation
	_patch.enabled = energy > 0.005
	if not _patch.enabled:
		return
	var angle := deg_to_rad(lerpf(PATCH_ANGLE.x, PATCH_ANGLE.y, day_f))
	var length := lerpf(PATCH_LENGTH.x, PATCH_LENGTH.y, smoothstep(0.0, 1.0, sun_e))
	var dir := Vector2.from_angle(angle)
	_patch.position = PATCH_FROM + dir * (length * 0.5 + 6.0)
	_patch.rotation = angle
	_patch.skew = -0.25
	_patch.scale = Vector2(length / 128.0, PATCH_WIDTH / 64.0)
	_patch.energy = energy
	_patch.color = colour


## The window's two panes as light: soft-edged, side by side along the beam. Made once.
static func _patch_texture() -> ImageTexture:
	var img := Image.create(128, 64, false, Image.FORMAT_RGBA8)
	var panes := [Rect2(6, 10, 52, 44), Rect2(68, 10, 54, 44)]
	for y in 64:
		for x in 128:
			var a := 0.0
			for r: Rect2 in panes:
				var dx := minf(x - r.position.x, r.end.x - x)
				var dy := minf(y - r.position.y, r.end.y - y)
				a = maxf(a, smoothstep(0.0, 6.0, minf(dx, dy)))
			img.set_pixel(x, y, Color(1, 1, 1, a))
	return ImageTexture.create_from_image(img)


## Fills a window find's sky material: the same sky as the corner window, sampled where
## this window's glass is (`at`, its top-left in Room coordinates, `size` its pixels).
##
## The corner window is on the side wall with an arc of its own. The back wall's windows
## share one: the sun and moon travel the room's whole width over the day or night, so
## each window sees them for a while as they pass behind it, and never two at once.
func paint_window(mat: ShaderMaterial, at: Vector2, size: Vector2) -> void:
	for u in _mat.shader.get_shader_uniform_list():
		mat.set_shader_parameter(u.name, _mat.get_shader_parameter(u.name))
	var horizon := size.y * 0.82
	mat.set_shader_parameter("rect_size", size)
	mat.set_shader_parameter("horizon_y", horizon)
	mat.set_shader_parameter("sky_offset", at - SKY_RECT.position)
	var hour := current_hour()
	var day_len := SUNSET - SUNRISE
	var across := Vector2(-60.0, room_width + 60.0)
	var sun: Vector2
	var moon := Vector2(-999.0, -999.0)
	if hour >= SUNRISE and hour < SUNSET:
		var f := (hour - SUNRISE) / day_len
		sun = Vector2(lerpf(across.x, across.y, f) - at.x, horizon + 12.0 - (horizon - 16.0) * sin(PI * f))
	else:
		var g := fmod(hour - SUNSET + 24.0, 24.0) / (24.0 - day_len)
		moon = Vector2(lerpf(across.x, across.y, g) - at.x, horizon + 10.0 - (horizon - 18.0) * sin(PI * g))
		sun = Vector2(lerpf(across.y, across.x, g) - at.x, horizon + 40.0)
	mat.set_shader_parameter("sun_pos", sun)
	mat.set_shader_parameter("glow_pos", sun)
	mat.set_shader_parameter("moon_pos", moon)


## The room tint right now, for anything that has to undo it (a window's sky is in the
## den, which is tinted, but is the light source, not lit by it).
func room_tint() -> Color:
	return _light


## Along the window's arc: f 0 is rising, 0.5 overhead, 1 setting.
func _arc(f: float) -> Vector2:
	return Vector2(lerpf(ARC_LEFT, ARC_RIGHT, f), ARC_LOW - (ARC_LOW - ARC_HIGH) * sin(PI * f))


## 0 new, 0.5 full. From the real date, so it matches the moon outside.
static func moon_phase() -> float:
	var days := (Time.get_unix_time_from_system() - NEW_MOON_UNIX) / 86400.0
	return fposmod(days / SYNODIC_DAYS, 1.0)


## How cloudy it is: each calendar day gets its own weather, from clear to grey, eased
## across the day into tomorrow's so midnight doesn't change the sky in a frame.
func _cloud_cover(hour: float) -> float:
	var day := int(Time.get_unix_time_from_system() / 86400.0)
	var today := _day_cloud(day)
	var tomorrow := _day_cloud(day + 1)
	return lerpf(today, tomorrow, smoothstep(0.0, 1.0, hour / 24.0))


static func _day_cloud(day: int) -> float:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(day * 7919)
	# Mostly fair: a few puffs on most days, the odd clear or heavy one.
	return clampf(0.25 + rng.randfn(0.2, 0.22), 0.05, 0.9)


func _keys_at(e: float) -> Dictionary:
	if e <= KEYS[0].e:
		return KEYS[0]
	for i in range(1, KEYS.size()):
		var b: Dictionary = KEYS[i]
		if e <= b.e:
			var a: Dictionary = KEYS[i - 1]
			var t: float = (e - a.e) / (b.e - a.e)
			var out := {}
			for key in a:
				if key == "e":
					continue
				if a[key] is Color:
					out[key] = (a[key] as Color).lerp(b[key], t)
				else:
					out[key] = lerpf(a[key], b[key], t)
			return out
	return KEYS[-1]


# --- Leaves and shooting stars -------------------------------------------------

func _update_fx(delta: float) -> void:
	if _elevation > 0.08:
		_leaf_wait -= delta
		if _leaf_wait <= 0.0:
			_spawn_leaves()
	elif _elevation < -0.2:
		_star_wait -= delta
		if _star_wait <= 0.0:
			_spawn_streak()

	for leaf in _leaves:
		leaf.age += delta
		leaf.pos += leaf.vel * delta
		leaf.pos.y += sin(leaf.age * leaf.flutter + leaf.phase) * leaf.sway * delta
		leaf.rot += leaf.spin * delta
	_leaves = _leaves.filter(func(l: Dictionary) -> bool: return l.pos.x < SKY_RECT.size.x + 20.0)

	for s in _streaks:
		s.age += delta
	_streaks = _streaks.filter(func(s: Dictionary) -> bool: return s.age < s.life)
	_fx.queue_redraw()


func _spawn_leaves() -> void:
	_leaf_wait = randf_range(LEAF_GAP.x, LEAF_GAP.y)
	var count := 1 if randf() < 0.6 else randi_range(2, 4)
	for i in count:
		_leaves.append({
			"pos": Vector2(-14.0 - i * randf_range(10.0, 26.0), randf_range(30.0, 170.0)),
			"vel": Vector2(randf_range(20.0, 34.0), randf_range(2.0, 9.0)),
			"age": 0.0, "phase": randf() * TAU,
			"flutter": randf_range(2.0, 4.0), "sway": randf_range(10.0, 22.0),
			"rot": randf() * TAU, "spin": randf_range(-3.0, 3.0),
			"size": randf_range(3.5, 5.5),
			"colour": LEAF_COLOURS[randi() % LEAF_COLOURS.size()],
		})


func _spawn_streak() -> void:
	_star_wait = randf_range(STAR_GAP.x, STAR_GAP.y)
	var comet := randi() % COMET_ODDS == 0
	var dir := Vector2.from_angle(deg_to_rad(randf_range(18.0, 40.0)))
	if randf() < 0.5:
		dir.x = -dir.x
	var start := Vector2(randf_range(20.0, 110.0), randf_range(10.0, 90.0))
	_streaks.append({
		"start": start - dir * (30.0 if not comet else 60.0),
		"dir": dir,
		"speed": 150.0 if not comet else 22.0,
		"tail": 24.0 if not comet else 34.0,
		"width": 1.2 if not comet else 2.2,
		"life": 0.8 if not comet else 7.0,
		"age": 0.0,
		"comet": comet,
	})


func _draw_fx() -> void:
	for s in _streaks:
		var t: float = s.age / s.life
		# In and out quickly; a comet lingers.
		var a: float = smoothstep(0.0, 0.15, t) * smoothstep(1.0, 0.6, t)
		var head: Vector2 = s.start + s.dir * s.speed * s.age
		var tail: Vector2 = head - s.dir * s.tail
		var core := Color(1.0, 0.98, 0.9, a)
		var fade := Color(0.75, 0.82, 1.0, 0.0)
		if s.comet:
			# A comet's tail is wide and soft, with a bright little head.
			_fx.draw_polyline_colors(PackedVector2Array([tail, head]),
				PackedColorArray([fade, Color(0.75, 0.85, 1.0, a * 0.35)]), s.width * 2.2, true)
			_fx.draw_circle(head, 2.2, Color(0.85, 0.9, 1.0, a * 0.35), true, -1.0, true)
		_fx.draw_polyline_colors(PackedVector2Array([tail, head]), PackedColorArray([fade, core]), s.width, true)
		_fx.draw_circle(head, s.width * 0.6, core, true, -1.0, true)

	for leaf in _leaves:
		# Lit like the room, so a leaf at golden hour isn't lit like noon.
		var c: Color = (leaf.colour as Color) * _light
		var n: float = leaf.size
		_fx.draw_set_transform(leaf.pos, leaf.rot, Vector2.ONE)
		var pts := PackedVector2Array([
			Vector2(-n, 0.0), Vector2(-n * 0.4, -n * 0.42), Vector2(n * 0.35, -n * 0.38),
			Vector2(n, 0.0), Vector2(n * 0.35, n * 0.38), Vector2(-n * 0.4, n * 0.42),
		])
		_fx.draw_colored_polygon(pts, c)
		_fx.draw_line(Vector2(-n * 1.25, 0.0), Vector2(n * 0.8, 0.0), c.darkened(0.35), 0.6, true)
	_fx.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
