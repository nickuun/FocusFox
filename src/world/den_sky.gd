class_name DenSky
extends Node2D

## The sky outside the den's window, following the player's own clock.
##
## Sun by day, moon (in its real phase) and stars by night, dawn and dusk in between,
## clouds drifting across, the odd leaf blowing past in daylight and the odd shooting
## star or comet after dark. It also tints the room to match, so a night sky doesn't sit
## in a sunlit room.
##
## There is one sky behind the whole room. The sun and moon cross it left to right, so they
## leave one window and turn up in the next, and between windows they're behind the wall:
## the haze round them brightens the nearest windows, so you can still tell where they are.
##
## And the light that comes in: every window throws its own shape on the floor, leaning
## away from the sun (moonlight, faintly, at night), and DenGlow.darkness switches the
## lamps on and stokes the fires.
##
## How it shows: this draws nothing itself. Every window paints its own piece of the one
## sky through its glass (paint_window), the corner window the room comes with included.
##
## Time is the local clock and nothing else: no location, no network. Sunrise and sunset
## are fixed (SUNRISE/SUNSET), which is wrong for most of the world by an hour or so
## either way but never wrong by a whole sky.
##
## For testing, `time_scale` runs a fast day and `hour_override` pins the hour; world.gd
## wires both to debug keys and to the --sky-hour / --sky-speed command-line arguments.

const SHADER := preload("res://src/world/den_sky.gdshader")

## Local hours.
const SUNRISE := 6.25
const SUNSET := 18.75

## The one sky's horizon and the sun and moon's path across it, in Room coordinates. The
## path tops out low on purpose: it has to pass behind windows hung at a usual height.
const HORIZON_Y := 240.0
const PATH_LOW := 252.0
const PATH_HIGH := 165.0
const PATH_OVERSHOOT := 60.0
## A window hung low still gets this much of its glass as sky, above the hills.
const SKY_SHARE_MIN := 0.4

## A known new moon (2000-01-06 18:14 UTC) and the synodic month, for the moon's phase.
const NEW_MOON_UNIX := 947182440.0
const SYNODIC_DAYS := 29.530588853

## Sky colours by sun elevation: -1 is the middle of the night, 0 the horizon, 1 noon.
## Between keys everything is blended, so dawn and dusk are a slide, not a cut.
## tint is what the room is multiplied by; glass is what stained glass is, lit from outside.
const KEYS := [
	{"e": -1.0, "top": Color("070b24"), "bottom": Color("19214c"), "glow": Color(0.35, 0.45, 0.8, 0.0),
		"tint": Color(0.56, 0.6, 0.8), "cloud": Color(0.24, 0.27, 0.4, 0.5), "shade": Color("161a30"),
		"far": Color("161c3c"), "near": Color("0d112a"), "stars": 1.0, "glass": Color(0.3, 0.36, 0.62)},
	{"e": -0.3, "top": Color("0e1438"), "bottom": Color("2c3264"), "glow": Color(0.5, 0.42, 0.75, 0.15),
		"tint": Color(0.6, 0.62, 0.82), "cloud": Color(0.3, 0.31, 0.46, 0.6), "shade": Color("1e2038"),
		"far": Color("1e2348"), "near": Color("131736"), "stars": 0.9, "glass": Color(0.36, 0.4, 0.66)},
	{"e": -0.1, "top": Color("28336e"), "bottom": Color("b86c88"), "glow": Color(1.0, 0.5, 0.42, 0.45),
		"tint": Color(0.74, 0.68, 0.82), "cloud": Color(0.88, 0.56, 0.62, 0.85), "shade": Color("5a4466"),
		"far": Color("3d3762"), "near": Color("262346"), "stars": 0.35, "glass": Color(0.8, 0.56, 0.62)},
	{"e": 0.0, "top": Color("43609f"), "bottom": Color("f3a273"), "glow": Color(1.0, 0.62, 0.35, 0.7),
		"tint": Color(0.93, 0.8, 0.76), "cloud": Color(1.0, 0.76, 0.62, 0.9), "shade": Color("a6708a"),
		"far": Color("6c6a8a"), "near": Color("4a4a68"), "stars": 0.0, "glass": Color(1.15, 0.86, 0.72)},
	{"e": 0.15, "top": Color("6b9bd6"), "bottom": Color("f6d09e"), "glow": Color(1.0, 0.82, 0.52, 0.4),
		"tint": Color(1.0, 0.93, 0.86), "cloud": Color(1.0, 0.94, 0.86, 0.9), "shade": Color("c8c0cc"),
		"far": Color("8ea2a6"), "near": Color("617c6a"), "stars": 0.0, "glass": Color(1.2, 1.08, 0.94)},
	{"e": 0.4, "top": Color("6aa6df"), "bottom": Color("b3d6ec"), "glow": Color(1.0, 0.95, 0.8, 0.1),
		"tint": Color(1.0, 1.0, 1.0), "cloud": Color(1.0, 1.0, 1.0, 0.92), "shade": Color("c6d2e2"),
		"far": Color("8fabb2"), "near": Color("5f8b6b"), "stars": 0.0, "glass": Color(1.22, 1.2, 1.12)},
	{"e": 1.0, "top": Color("5c9ddc"), "bottom": Color("a9d2ee"), "glow": Color(1.0, 0.95, 0.8, 0.0),
		"tint": Color(1.0, 1.0, 1.0), "cloud": Color(1.0, 1.0, 1.0, 0.92), "shade": Color("c6d2e2"),
		"far": Color("8fabb2"), "near": Color("5f8b6b"), "stars": 0.0, "glass": Color(1.25, 1.22, 1.15)},
]

## Window light falls on the floor and on rugs, not on what stands on them: those two carry
## this extra light mask bit, and it's the only one window light looks for.
const FLOOR_LIGHT := 2
## Where the back wall meets the floor, and how fast the side walls' foot runs towards you.
const WALL_FOOT := 350.0
const SIDE_FOOT_SLOPE := 1.0 / 2.24
const SIDE_WALL_LEFT := 183.0
const SIDE_WALL_RIGHT_INSET := 227.0
## How far the light reaches per pixel of height, with the sun low and with it high.
const REACH_BACK := Vector2(0.9, 0.42)
const REACH_SIDE := Vector2(0.85, 0.35)
## How far it leans sideways at sunrise; the same the other way at sunset.
const LEAN := 1.15
const SUN_ENERGY := 0.42
const MOON_ENERGY := 0.16
## What's left in a side window once the sun has gone round to the other side of the house.
const SIDE_AWAY := 0.3
const LIGHT_PAD := 6
## Coloured panes are darker than clear ones, so their light needs more to be seen, and its
## colours have to be stronger than the glass's to survive landing on an orange floor.
const STAINED_BOOST := 2.4
const STAINED_SATURATION := 1.7

## Clouds drift this many sky pixels a second.
const WIND := 2.2

## Leaves blow past now and then in daylight, sometimes a few at once.
const LEAF_GAP := Vector2(25.0, 75.0)
const LEAF_COLOURS := [Color("6f9a4a"), Color("8bb05a"), Color("c9a640"), Color("d9823a"), Color("b9573a")]
## Shooting stars now and then after dark; one in COMET_ODDS is a slow comet instead.
const STAR_GAP := Vector2(35.0, 120.0)
const COMET_ODDS := 6
## As many as the shader has room for.
const MAX_LEAVES := 8
const MAX_STREAKS := 3

## The glass of every window find joins this group, to be given light on the floor.
const WINDOWS := "den_window_glass"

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

var _lights := {}          # window's glass -> PointLight2D
var _light_textures := {}  # glass texture -> its softened copy
var _mat: ShaderMaterial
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
var _glass_light := Color.WHITE


func _ready() -> void:
	current = self
	z_index = -1
	_mat = ShaderMaterial.new()
	_mat.shader = SHADER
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
		sun = _path(f)
	else:
		night_f = fmod(hour - SUNSET + 24.0, 24.0) / (24.0 - day_len)
		_elevation = -sin(PI * night_f)
		moon = _path(night_f)
		# Below the horizon, sliding back from where it set to where it'll rise: only
		# its glow can show, and that has to track it rather than jump to the moon.
		sun = _path(1.0 - night_f)
		sun.y = PATH_LOW + 40.0 * sin(PI * night_f)

	var k := _keys_at(_elevation)
	_mat.set_shader_parameter("sky_top", k.top)
	_mat.set_shader_parameter("sky_bottom", k.bottom)
	_mat.set_shader_parameter("glow", k.glow)
	_mat.set_shader_parameter("glow_pos", sun)
	_mat.set_shader_parameter("sun_pos", sun)
	_mat.set_shader_parameter("sun_alpha", smoothstep(-0.12, 0.02, _elevation))
	var high := clampf(_elevation / 0.35, 0.0, 1.0)
	_mat.set_shader_parameter("sun_color", Color(1.0, 0.68, 0.38).lerp(Color(1.0, 0.97, 0.84), high))
	var up := _elevation > 0.0
	var haze := Color(1.0, 0.8, 0.55).lerp(Color(1.0, 0.98, 0.88), high) if up else Color(0.5, 0.6, 0.95)
	var full := (1.0 - cos(TAU * moon_phase())) * 0.5
	haze.a = 0.5 * smoothstep(0.0, 0.15, _elevation) if up else 0.3 * full * clampf(-_elevation * 6.0, 0.0, 1.0)
	_mat.set_shader_parameter("haze", haze)
	_mat.set_shader_parameter("haze_pos", sun if up else moon)
	_mat.set_shader_parameter("moon_pos", moon)
	_mat.set_shader_parameter("moon_alpha", clampf(-_elevation * 6.0, 0.0, 1.0))
	_mat.set_shader_parameter("moon_phase", moon_phase())
	_mat.set_shader_parameter("star_alpha", k.stars)
	var cover := cloud_cover(_local_days())
	_mat.set_shader_parameter("cloud_cover", cover)
	_mat.set_shader_parameter("cloud_offset", _cloud_offset)
	_mat.set_shader_parameter("cloud_light", k.cloud)
	_mat.set_shader_parameter("cloud_shade", k.shade)
	_mat.set_shader_parameter("hill_far", k.far)
	_mat.set_shader_parameter("hill_near", k.near)
	_light = k.tint
	_glass_light = k.glass
	DenGlow.darkness = clampf((0.12 - _elevation) / 0.42, 0.0, 1.0)
	_update_lights(hour, cover)
	for item in tint_targets:
		if is_instance_valid(item):
			item.modulate = Color(k.tint.r, k.tint.g, k.tint.b, item.modulate.a)


## Every window's light on the floor. Sun by day, dimmed by cloud; faint blue moonlight, as
## bright as the moon is full.
func _update_lights(hour: float, cover: float) -> void:
	var across := clampf((hour - SUNRISE) / (SUNSET - SUNRISE), 0.0, 1.0)
	var energy := 0.0
	var colour := Color.WHITE
	if _elevation > 0.0:
		energy = smoothstep(0.02, 0.2, _elevation) * (1.0 - 0.7 * cover) * SUN_ENERGY
		colour = Color(1.0, 0.72, 0.46).lerp(Color(1.0, 0.95, 0.84), clampf(_elevation / 0.4, 0.0, 1.0))
	else:
		var full := (1.0 - cos(TAU * moon_phase())) * 0.5
		energy = clampf(-_elevation * 6.0, 0.0, 1.0) * full * (1.0 - 0.6 * cover) * MOON_ENERGY
		colour = Color(0.62, 0.72, 1.0)
		# The moon crosses the same way the sun does; its light follows it.
		across = fmod(hour - SUNSET + 24.0, 24.0) / (24.0 - (SUNSET - SUNRISE))
	var high := smoothstep(0.0, 1.0, absf(_elevation))

	var seen := {}
	var to_room := get_global_transform().affine_inverse()
	for node in get_tree().get_nodes_in_group(WINDOWS):
		var glass := node as Sprite2D
		if glass == null or glass.texture == null or glass.is_queued_for_deletion():
			continue
		seen[glass] = true
		var at := Transform2D(0.0, glass.offset)
		if glass.flip_h:
			at = Transform2D(Vector2(-1.0, 0.0), Vector2(0.0, 1.0), glass.offset + Vector2(glass.texture.get_width(), 0.0))
		_light_window(glass, glass.texture, to_room * glass.get_global_transform() * at, across, high,
			energy * glass.get_parent().modulate.a * (STAINED_BOOST if glass is DenStainedGlass else 1.0), colour)
	for window in _lights.keys():
		if not seen.has(window):
			_lights[window].queue_free()
			_lights.erase(window)


## One window's light: its own glass, laid out on the floor. `at` takes the glass texture's
## pixels to Room coordinates.
func _light_window(window: Object, glass: Texture2D, at: Transform2D, across: float, high: float,
		energy: float, colour: Color) -> void:
	var light: PointLight2D = _lights.get(window)
	if light == null:
		light = PointLight2D.new()
		light.blend_mode = Light2D.BLEND_MODE_ADD
		light.range_z_min = RenderingServer.CANVAS_ITEM_Z_MIN
		light.range_z_max = -10
		light.range_item_cull_mask = FLOOR_LIGHT
		add_child(light)
		DenGlow.match_canvas_layer(light)
		_lights[window] = light
	var middle: Vector2 = at * (glass.get_size() * 0.5)
	var side := 0
	if middle.x < SIDE_WALL_LEFT:
		side = -1
	elif middle.x > room_width - SIDE_WALL_RIGHT_INSET:
		side = 1
	if side != 0:
		var facing := across if side < 0 else 1.0 - across
		energy *= lerpf(1.0, SIDE_AWAY, smoothstep(0.35, 0.75, facing))
	light.enabled = energy > 0.005
	if not light.enabled:
		return
	light.texture = _soft_light(glass)
	light.energy = energy
	light.color = colour
	# The softened copy is half size with a margin, and a light's texture is centred on it.
	var soft := Vector2(light.texture.get_size())
	var from_soft := Transform2D(Vector2(2.0, 0.0), Vector2(0.0, 2.0), soft - Vector2.ONE * LIGHT_PAD)
	light.transform = _onto_floor(side, across, high) * at * from_soft


## Where a point on a wall throws its light on the floor. Light comes down through it from
## the sun, so the higher the point the further out it lands: straight lines, so each wall
## is a single transform. `side` is -1 for the left wall, 1 the right, 0 the back.
func _onto_floor(side: int, across: float, high: float) -> Transform2D:
	if side == 0:
		var k := lerpf(REACH_BACK.x, REACH_BACK.y, high)
		var lean := lerpf(LEAN, -LEAN, across) * k
		return Transform2D(Vector2(1.0, 0.0), Vector2(-lean, -k), Vector2(lean * WALL_FOOT, WALL_FOOT * (1.0 + k)))
	# A side wall's foot slopes, and its light runs out across the room and a little
	# towards you, more so as the sun goes round.
	var reach := lerpf(REACH_SIDE.x, REACH_SIDE.y, high)
	var down := lerpf(0.05, 0.5, across if side < 0 else 1.0 - across)
	var slope := SIDE_FOOT_SLOPE * side
	var corner := SIDE_WALL_LEFT if side < 0 else room_width - SIDE_WALL_RIGHT_INSET
	var foot := WALL_FOOT - corner * slope  # the foot line carried on to x 0
	var out := -reach * side
	return Transform2D(Vector2(1.0 + out * slope, slope * (1.0 + down * reach)),
		Vector2(-out, -down * reach), Vector2(out * foot, foot * (1.0 + down * reach)))


## A window's glass as a light: the same shape with soft edges. Stained glass keeps its
## colours, so its light is coloured. Made once per drawing.
func _soft_light(glass: Texture2D) -> Texture2D:
	if _light_textures.has(glass):
		return _light_textures[glass]
	var art := glass.get_image()
	if art.is_compressed():
		art.decompress()
	art.convert(Image.FORMAT_RGBA8)
	if art.get_size() != Vector2i(glass.get_size()):
		art.resize(int(glass.get_size().x), int(glass.get_size().y), Image.INTERPOLATE_LANCZOS)  # a _2x mask
	var img := Image.create(art.get_width() + LIGHT_PAD * 2, art.get_height() + LIGHT_PAD * 2, false, Image.FORMAT_RGBA8)
	img.blit_rect(art, Rect2i(Vector2i.ZERO, art.get_size()), Vector2i.ONE * LIGHT_PAD)
	img.fix_alpha_edges()
	img.adjust_bcs(1.0, 1.0, STAINED_SATURATION)  # does nothing to clear glass, which is white
	img.resize(maxi(1, img.get_width() / 2), maxi(1, img.get_height() / 2), Image.INTERPOLATE_TRILINEAR)
	_light_textures[glass] = ImageTexture.create_from_image(img)
	return _light_textures[glass]


## Fills a window find's sky material: the room's one sky, sampled where this window's
## glass is (`at`, its top-left in Room coordinates, `size` its pixels).
func paint_window(mat: ShaderMaterial, at: Vector2, size: Vector2) -> void:
	for u in _mat.shader.get_shader_uniform_list():
		mat.set_shader_parameter(u.name, _mat.get_shader_parameter(u.name))
	mat.set_shader_parameter("rect_size", size)
	mat.set_shader_parameter("sky_offset", at)
	mat.set_shader_parameter("horizon_y", maxf(HORIZON_Y, at.y + size.y * SKY_SHARE_MIN))


## The room tint right now, for anything that has to undo it (a window's sky is in the
## den, which is tinted, but is the light source, not lit by it).
func room_tint() -> Color:
	return _light


## What daylight, dusk or moonlight does to stained glass (see den_stained_glass.gd).
func glass_light() -> Color:
	return _glass_light


## The sun or moon's path across the room's sky: 0 is rising, 0.5 overhead, 1 setting.
func _path(f: float) -> Vector2:
	return Vector2(lerpf(-PATH_OVERSHOOT, room_width + PATH_OVERSHOOT, f), PATH_LOW - (PATH_LOW - PATH_HIGH) * sin(PI * f))


## 0 new, 0.5 full. From the real date, so it matches the moon outside.
static func moon_phase() -> float:
	var days := (Time.get_unix_time_from_system() - NEW_MOON_UNIX) / 86400.0
	return fposmod(days / SYNODIC_DAYS, 1.0)


## How cloudy it is: each calendar day gets its own weather, from clear to grey, eased
## across the day into tomorrow's so midnight doesn't change the sky in a frame.
static func cloud_cover(local_days: float) -> float:
	var day := floori(local_days)
	return lerpf(_day_cloud(day), _day_cloud(day + 1), smoothstep(0.0, 1.0, local_days - day))


## Days since 1970 on the player's own clock, with the time of day as the fraction. The
## day and the hour have to come from the same clock reading: a UTC day with a local hour
## jumps at both midnights. Always the real time, even when the sky is held at day or
## night, so the weather still eases along.
static func _local_days() -> float:
	return Time.get_unix_time_from_datetime_dict(Time.get_datetime_dict_from_system()) / 86400.0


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
	_leaves = _leaves.filter(func(l: Dictionary) -> bool: return l.pos.x < room_width + 20.0)

	for s in _streaks:
		s.age += delta
	_streaks = _streaks.filter(func(s: Dictionary) -> bool: return s.age < s.life)
	_paint_fx()


func _spawn_leaves() -> void:
	_leaf_wait = randf_range(LEAF_GAP.x, LEAF_GAP.y)
	var count := 1 if randf() < 0.6 else randi_range(2, 4)
	for i in count:
		if _leaves.size() >= MAX_LEAVES:
			return
		_leaves.append({
			"pos": Vector2(-14.0 - i * randf_range(10.0, 26.0), randf_range(60.0, 220.0)),
			"vel": Vector2(randf_range(38.0, 56.0), randf_range(-1.0, 2.0)),
			"age": 0.0, "phase": randf() * TAU,
			"flutter": randf_range(2.0, 4.0), "sway": randf_range(10.0, 22.0),
			"rot": randf() * TAU, "spin": randf_range(-3.0, 3.0),
			"size": randf_range(3.5, 5.5),
			"colour": LEAF_COLOURS[randi() % LEAF_COLOURS.size()],
		})


func _spawn_streak() -> void:
	_star_wait = randf_range(STAR_GAP.x, STAR_GAP.y)
	if _streaks.size() >= MAX_STREAKS:
		return
	var comet := randi() % COMET_ODDS == 0
	var dir := Vector2.from_angle(deg_to_rad(randf_range(8.0, 20.0)))
	if randf() < 0.5:
		dir.x = -dir.x
	# Aimed through one of the windows: most of the sky is behind the wall.
	var through := []
	var to_room := get_global_transform().affine_inverse()
	for node in get_tree().get_nodes_in_group(WINDOWS):
		if node is DenWindow and node.texture != null:
			through.append(to_room * node.get_global_transform() * (node.offset + node.texture.get_size() * Vector2(0.5, 0.35)))
	if through.is_empty():
		return
	var speed := 420.0 if not comet else 34.0
	var life := 0.9 if not comet else 7.0
	_streaks.append({
		"start": (through.pick_random() as Vector2) - dir * (speed * life * 0.45),
		"dir": dir,
		"speed": speed,
		"tail": 60.0 if not comet else 40.0,
		"width": 1.2 if not comet else 2.2,
		"life": life,
		"age": 0.0,
		"comet": comet,
	})


## Hands the leaves and shooting stars to the shader, which draws them in every window.
func _paint_fx() -> void:
	var lines := PackedVector4Array()
	var looks := PackedVector4Array()
	for s in _streaks:
		var t: float = s.age / s.life
		# In and out quickly; a comet lingers.
		var a: float = smoothstep(0.0, 0.15, t) * smoothstep(1.0, 0.6, t)
		var head: Vector2 = s.start + s.dir * s.speed * s.age
		var tail: Vector2 = head - s.dir * s.tail
		lines.append(Vector4(head.x, head.y, tail.x, tail.y))
		looks.append(Vector4(a, s.width, 1.0 if s.comet else 0.0, 0.0))
	var spots := PackedVector4Array()
	var colours := PackedVector4Array()
	for leaf in _leaves:
		spots.append(Vector4(leaf.pos.x, leaf.pos.y, leaf.rot, leaf.size))
		# Lit like the room, so a leaf at golden hour isn't lit like noon.
		var c: Color = (leaf.colour as Color) * _light
		colours.append(Vector4(c.r, c.g, c.b, 1.0))
	_mat.set_shader_parameter("streak_count", lines.size())
	_mat.set_shader_parameter("leaf_count", spots.size())
	lines.resize(MAX_STREAKS)
	looks.resize(MAX_STREAKS)
	spots.resize(MAX_LEAVES)
	colours.resize(MAX_LEAVES)
	_mat.set_shader_parameter("streak_line", lines)
	_mat.set_shader_parameter("streak_look", looks)
	_mat.set_shader_parameter("leaf_at", spots)
	_mat.set_shader_parameter("leaf_colour", colours)
