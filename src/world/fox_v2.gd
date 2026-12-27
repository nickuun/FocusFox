class_name FoxV2
extends AnimatedSprite2D

## The revamped fox: hand-drawn clips, one folder of numbered frames each, living at
## assets/fox/animations/v2/<clip>/001.png…
##
## Nothing here touches the old fox. planetoid.gd still runs the 14x7 sprite sheet and
## still owns the desktop pet; this is a second, parallel fox that the menu can show
## instead. Keeping them side by side is the point — the new set is not finished, and
## the two can be compared in place (see world.gd's V2 review keys).
##
## --- These frames are generated, not delivered --------------------------------
##
## Everything under assets/fox/animations/v2/ is OUTPUT. The artist's delivery lives
## outside the repo and is never edited; tools/fox_clips.json says which delivered frames
## become which clip, and tools/fox_import.py crops, scales and renumbers them. To change
## a clip's framing, timing or size, edit the manifest and re-run — don't touch the PNGs,
## the next run overwrites them.
##
## That is also why every clip here is art_scale 1.0. The set arrived at three different
## sizes (sit and run two-thirds of walk and sleep; the play frames about 4.6x), and
## matching them up is now done once at import rather than compensated for at runtime.
## The import prints a size metric per clip so the match can be checked.
##
## --- The fox is deliberately not 1:1 ------------------------------------------
##
## An earlier plan had every clip redrawn two to three times larger so one art pixel
## would land on one physical pixel, the way the room art does. That is dropped. The fox
## is drawn small and scaled up, so it reads chunkier than the room on purpose.
##
## What the project's nearest filter (default_texture_filter=0) actually needs is not 1:1
## but a *whole* number of physical pixels per source texel. The launcher renders the
## 960x540 design space at 2x, so that number is art_scale * 2 — which is 2 with every
## clip at art_scale 1.0. Anything that changes the window scaling has to revisit this,
## and any art_scale that isn't a multiple of 0.5 will tear.
##
## --- Anchoring ---------------------------------------------------------------
##
## Each clip was exported on its own canvas with its own margins, so the frames do not
## share an origin: played back naively the fox jumps as the clip changes. ANCHOR is the
## fox's footing in each clip's own pixels, taken as the union of every frame in the clip
## so the anchor can't drift as the tail swings or the run leaves the ground — the centre
## of that union horizontally, its bottom edge vertically. Fed to AnimatedSprite2D's
## `offset`, which is applied before `scale`, it puts the node's position exactly under
## the fox's feet whatever the clip's scale is.

const DIR := "res://assets/fox/animations/v2/"

enum Playback {
	LOOP,      ## frames 1..n, repeat
	PINGPONG,  ## frames 1..n then back down; for clips whose ends don't meet
	ONESHOT,   ## frames 1..n once, then hold the last frame and emit clip_finished
}

## Emitted when a ONESHOT clip reaches its end. The caller decides what to play next —
## the old fox does the same thing with `oneshot_finished`, so a pounce can hand back to
## whatever resting state the fox was in.
signal clip_finished(clip: String)

const CLIPS := {
	# --- Delivered as their own animations -----------------------------------------

	# The best clip in the set and the one everything else is sized against: a clean
	# 12-frame cycle whose ends meet (0.89x the average frame-to-frame change).
	# Its anchor x is where the head and body line up with idle_02's, not the middle of its
	# box (117.5): the tail swings wider, and the fox lurched 5px on every start and stop.
	"walk": {
		"frames": 12, "fps": 12.0, "art_scale": 1.0,
		"playback": Playback.LOOP, "anchor": Vector2(112.0, 177.0),
	},
	# Breathing, curled up. Ends meet (0.91x). Slow — 20 frames at 8fps is a 2.5s breath.
	"sleep": {
		"frames": 20, "fps": 8.0, "art_scale": 1.0,
		"playback": Playback.LOOP, "anchor": Vector2(89.0, 132.0),
		"specials": ["sleep_ear_flick", "sleep_tail_adjust"],
		"special_every": Vector2i(6, 14),
	},
	# The sleep loop's specials (see idle_02 below for how those work): small stirs that
	# start and end on her sleep frame 1. Anchors are measured by lining up those frames.
	"sleep_ear_flick": {
		"frames": 33, "fps": 12.0, "art_scale": 1.0,
		"playback": Playback.ONESHOT, "anchor": Vector2(90.0, 134.0),
	},
	"sleep_tail_adjust": {
		"frames": 33, "fps": 12.0, "art_scale": 1.0,
		"playback": Playback.ONESHOT, "anchor": Vector2(91.0, 130.0),
	},
	# Sitting idle: a tail sweep with a blink in it. Despite the folder name it is not a
	# stand-to-sit transition — the fox is already seated in frame 1 and still seated in
	# frame 25 — so it is the clip to hold under a resting fox, not one to play into.
	# Ping-pong because its ends don't quite meet (1.24x), and because a tail that sweeps
	# out and back and eyes that close and open are what the pose wants anyway.
	"sit": {
		"frames": 25, "fps": 12.0, "art_scale": 1.0,
		"playback": Playback.PINGPONG, "anchor": Vector2(98.0, 191.0),
	},
	# The run, played while the fox chases a ball you threw (desktop_fox.gd). As delivered
	# it didn't close: the body's bob jumped 6px from frame 20 back to frame 1, where every
	# other step is 3-5. Frame 21 (added 2026-12-04) is the in-between: frame 20's upper
	# body dropped 2px over frame 1's legs and chest. The wrap is now 0.92x the mean step,
	# about walk's 0.89x. Its extents sit inside the other frames', so the anchor holds.
	"run": {
		"frames": 21, "fps": 18.0, "art_scale": 1.0,
		"playback": Playback.LOOP, "anchor": Vector2(123.0, 191.0),
	},
	# The standing idle (delivered 2026-11-21), the pose the desktop pet holds most of the
	# time: the tail lifts, curls up and settles, head and feet still. Its ends meet (the
	# wrap is about 1.35x the mean step, inside the range of its own steps), so it plays as
	# a straight loop with no rest. It replaced the first drawn idle (head tilt, blink,
	# tail), whose head tilt now lives on as the head_tilt special below.
	#
	# "specials": now and then, at the loop point, one of these plays once instead of the
	# next loop and hands back to frame 1. "special_every" is how many loops to wait
	# between them, picked at random in that range each time (a loop is 2.25s, so 4-10
	# loops is one every 9-22 seconds). Callers never see a special: current_clip() stays
	# "idle_02" throughout.
	"idle_02": {
		"frames": 27, "fps": 12.0, "art_scale": 1.0,
		"playback": Playback.LOOP, "anchor": Vector2(107.0, 184.0),
		"specials": ["special_01", "head_tilt", "yawn", "sniff", "sneeze", "happy_wiggle",
			"glance_a", "glance_b", "glance_c", "pounce_land"],
		"special_every": Vector2i(4, 10),
	},
	# Special_Idle_01 (delivered 2026-11-22): a blink, a tail flick and curl, an ear wiggle
	# and a turn towards the camera, from the standing pose and back to it. Only ever
	# played as one of idle_02's specials. ONESHOT so animation_finished fires; the
	# special path catches it before clip_finished would be emitted.
	#
	# The anchor is NOT the import's own (107, 188): that comes from this clip's bounding
	# box, which the raised tail makes taller and wider than idle_02's, and the fox would
	# hop 2px sideways at every switch. (109, 187) is found by sliding frame 1's silhouette
	# over idle_02's until they line up: the cut in is then 510px of change, the same as
	# one of idle_02's own steps (522 on average). The cut back out is 948, a touch over
	# idle_02's largest step (827) — the last frame's tail, on the artist's list.
	"special_01": {
		"frames": 71, "fps": 12.0, "art_scale": 1.0,
		"playback": Playback.ONESHOT, "anchor": Vector2(109.0, 187.0),
	},
	# The glance: the head turns towards the camera, blinks and turns back — the drawn
	# fox's answer to the classic fox's idle_look, played as one of idle_02's specials.
	# The first idle's head-tilt frames on idle_02 frame 1's body, on idle_02's own canvas,
	# so the anchor is idle_02's exactly. Frame 1 IS idle_02 frame 1, so the cut in is
	# seamless; the cut back out is 1627px of change, inside idle_02's own steps (mean 1730).
	"head_tilt": {
		"frames": 23, "fps": 12.0, "art_scale": 1.0,
		"playback": Playback.ONESHOT, "anchor": Vector2(107.0, 184.0),
	},

	# --- Generated 2026-12-09, kept in the art forge review ---------------------------
	#
	# Made from Kayleigh's own frames (the moments start and end on idle_02 frame 1) and
	# reduced to the fox's six colours at idle_02's size, so the palette shader works on
	# them. Generated at 16fps, so they play at 16. Every anchor is found by sliding the
	# clip's first frame over the pose it plays from until they line up, like special_01's,
	# and the cuts are measured in changed pixels against idle_02's mean step (1751):
	#
	#   moment         cut in  cut out          moment        cut in  cut out
	#   yawn              708     1381          glance_a        2921     3225
	#   sniff             672     1458          glance_b         703     1186
	#   sneeze            687     1227          glance_c         664     1319
	#   happy_wiggle      691     1275          pounce_land      705     1233
	#
	# So all but glance_a are seamless both ways; glance_a's is about idle_02's largest
	# step (2419), a quick frame rather than a jump. Sources and the measuring script:
	# assets/fox/animations/v2/<clip>/source, tools/fox_clips.json.
	"yawn": {
		"frames": 25, "fps": 16.0, "art_scale": 1.0,
		"playback": Playback.ONESHOT, "anchor": Vector2(111.0, 187.0),
	},
	"sniff": {
		"frames": 25, "fps": 16.0, "art_scale": 1.0,
		"playback": Playback.ONESHOT, "anchor": Vector2(106.0, 189.0),
	},
	"sneeze": {
		"frames": 25, "fps": 16.0, "art_scale": 1.0,
		"playback": Playback.ONESHOT, "anchor": Vector2(123.5, 185.0),
	},
	# The front paw lifts in a happy little hop, which is why the frame is taller.
	"happy_wiggle": {
		"frames": 25, "fps": 16.0, "art_scale": 1.0,
		"playback": Playback.ONESHOT, "anchor": Vector2(103.5, 209.0),
	},
	# Three takes of a glance over the shoulder; the idle picks between them like any
	# other special, so a glance is the commonest moment, as the classic fox's was.
	"glance_a": {
		"frames": 25, "fps": 16.0, "art_scale": 1.0,
		"playback": Playback.ONESHOT, "anchor": Vector2(103.5, 187.0),
	},
	"glance_b": {
		"frames": 25, "fps": 16.0, "art_scale": 1.0,
		"playback": Playback.ONESHOT, "anchor": Vector2(107.5, 185.0),
	},
	"glance_c": {
		"frames": 25, "fps": 16.0, "art_scale": 1.0,
		"playback": Playback.ONESHOT, "anchor": Vector2(105.0, 188.0),
	},
	# Crouch, wiggle, pounce on nothing, land and stand: a playful moment from the idle.
	# Not the ball chase's pounce, which has to end as the fox arrives (see "pounce").
	"pounce_land": {
		"frames": 25, "fps": 16.0, "art_scale": 1.0,
		"playback": Playback.ONESHOT, "anchor": Vector2(123.5, 185.0),
	},
	# Between idle and sleep (planetoid.gd DRAWN_TRANSITIONS), two takes each. The
	# generated sleep isn't Kayleigh's drawing, so the cut into her sleep loop is about
	# 4100px and out of it about 3000 (2.3x and 1.7x idle_02's step): a visible settle
	# rather than a jump. Redrawing the ends onto her frames would make them seamless.
	"curl_to_sleep_a": {
		"frames": 25, "fps": 16.0, "art_scale": 1.0,
		"playback": Playback.ONESHOT, "anchor": Vector2(104.5, 185.0),
	},
	"curl_to_sleep_b": {
		"frames": 25, "fps": 16.0, "art_scale": 1.0,
		"playback": Playback.ONESHOT, "anchor": Vector2(106.5, 185.0),
	},
	"wake_up_a": {
		"frames": 25, "fps": 16.0, "art_scale": 1.0,
		"playback": Playback.ONESHOT, "anchor": Vector2(104.5, 185.0),
	},
	"wake_up_b": {
		"frames": 25, "fps": 16.0, "art_scale": 1.0,
		"playback": Playback.ONESHOT, "anchor": Vector2(104.0, 186.0),
	},
	# Ready but not wired: the drawn fox has no sit state yet (planetoid.gd DRAWN_CLIP).
	# The generated sit is not Kayleigh's either: these land ~6100px from her sit frame 1,
	# so they want their sit ends redrawn before they're used.
	"stand_to_sit": {
		"frames": 25, "fps": 16.0, "art_scale": 1.0,
		"playback": Playback.ONESHOT, "anchor": Vector2(112.0, 187.0),
	},
	"sit_to_stand": {
		"frames": 25, "fps": 16.0, "art_scale": 1.0,
		"playback": Playback.ONESHOT, "anchor": Vector2(105.0, 188.0),
	},
	# Spares, kept ready: a second sleep loop (a different drawing from Kayleigh's sleep,
	# 4200px apart, so not mixed with it) and a generated gallop. The game keeps her run.
	"sleep_breathe": {
		"frames": 25, "fps": 16.0, "art_scale": 1.0,
		"playback": Playback.LOOP, "anchor": Vector2(91.5, 131.0),
	},
	"run_gallop": {
		"frames": 25, "fps": 16.0, "art_scale": 1.0,
		"playback": Playback.LOOP, "anchor": Vector2(134.0, 195.0),
	},

	# --- Cut out of the delivered "Fox Play 02" ------------------------------------
	#
	# Not separate deliveries: slices of one 151-frame animation of the fox playing with
	# a ball, which happens to contain a creep, a leap and a roll — poses the set was
	# otherwise missing. (It contained a standing fox too, which stood in as the idle
	# until a proper one was drawn.)
	#
	# What makes them placeholders is timing, not size. Being slices of one continuous
	# performance, none of them close into a loop: measured against the average
	# frame-to-frame change, the wrap from last frame to first is a 2.5x jump for stalk
	# and 5.1x for play, where walk manages 0.89x. Ping-pong hides it for play. The real
	# fix is clips animated as cycles.

	# A low creeping walk. Ping-pong is not an option — a gait played backwards is a
	# moonwalk — so it loops with its hitch showing, and is not wired to any behaviour.
	"stalk": {
		"frames": 20, "fps": 12.0, "art_scale": 1.0,
		"playback": Playback.LOOP, "anchor": Vector2(116.0, 180.0),
	},
	# The leap. Ends on the frame before the paws land, so whatever plays it is expected
	# to put the fox down itself — the same contract as the old fox's "pounce".
	"pounce": {
		"frames": 8, "fps": 16.0, "art_scale": 1.0,
		"playback": Playback.ONESHOT, "anchor": Vector2(127.5, 182.0),
	},
	# On its back, kicking the ball. NOTE the ball is drawn into these frames: the
	# artist's fox layer carries a grey one, and here the fox is holding it, so it can't
	# be isolated out the way it is in the other three. It will fight the game's own ball.
	"play": {
		"frames": 27, "fps": 12.0, "art_scale": 1.0,
		"playback": Playback.PINGPONG, "anchor": Vector2(141.0, 150.0),
	},
}

## The art is drawn facing left, so flip_h is what points the fox right.
const ART_FACES := -1.0

## Physical pixels per design unit: the launcher renders 960x540 at 2x.
const DESIGN_TO_PHYSICAL := 2.0

## Draw every clip at exactly one art pixel per physical pixel — no scaling whatever.
## That is a node scale of 1/DESIGN_TO_PHYSICAL for any clip, since the scale is what
## turns texels into design units and the window then doubles them.
##
## A review aid, not the destination — the fox is not meant to ship at 1:1 (see above).
## It shows the frames exactly as drawn, with none of the art_scale compensation on top,
## which is how to see what the artist actually delivered and how the two tiers differ.
@export var one_to_one := false:
	set(value):
		one_to_one = value
		if _clip != "":
			_apply_clip_transform(_clip)

## Multiplies the clip's own art_scale. Keep art_scale * display_scale * 2 whole — see
## the filter note above.
@export var display_scale := 1.0:
	set(value):
		display_scale = value
		if _clip != "":
			_apply_clip_transform(_clip)

## --- Accessories ---------------------------------------------------------------
##
## A hat, a scarf and so on, drawn once against idle_02's first frame and carried
## through every other clip by tools/fox_accessory_import.py, which records per clip,
## per frame where the head and neck are — or null where the fox has turned its head or
## curled up, and the accessory hides rather than floating somewhere wrong. It is a child
## sprite, so it scales, flips and fades with the fox but keeps its own colours: the
## palette shader is on this node's material, which children don't share.
const ACCESSORY_DIR := "res://assets/fox/accessories/"
static var _accessory_data := {}
var _accessory: Sprite2D
var _accessory_id := ""

var _clip := ""
var _pingpong_reversing := false
## Bumped on every clip change, so a rest timer that outlives its clip knows to do nothing.
var _cycle := 0
## Loops of the current clip still to play before its next special (see "specials").
var _loops_until_special := 0


func _ready() -> void:
	centered = false
	_ensure_frames()
	if not animation_finished.is_connected(_on_animation_finished):
		animation_finished.connect(_on_animation_finished)
	if not animation_looped.is_connected(_on_animation_looped):
		animation_looped.connect(_on_animation_looped)
	if not frame_changed.is_connected(_place_accessory):
		frame_changed.connect(_place_accessory)
		animation_changed.connect(_place_accessory)


## Build the frames if they aren't built yet.
##
## Called from everything public rather than only from _ready(), because a caller that
## adds this node and configures it in the same breath gets here first: _ready() has not
## run, sprite_frames is still null, and the clip it asked for silently doesn't exist.
func _ensure_frames() -> void:
	if sprite_frames == null:
		sprite_frames = _build_frames()


## Switch clips. Safe to call with the clip already playing — it's a no-op then, so
## callers don't have to track what's on screen.
func play_clip(clip: String) -> void:
	if not CLIPS.has(clip) or clip == _clip:
		return
	_ensure_frames()
	_clip = clip
	_pingpong_reversing = false
	_cycle += 1
	_apply_clip_transform(clip)
	animation = clip
	frame = 0
	play(clip)
	_arm_special()


func current_clip() -> String:
	return _clip


func clip_names() -> Array:
	return CLIPS.keys()


func set_facing(direction: float) -> void:
	if absf(direction) > 0.01:
		flip_h = (direction < 0.0) != (ART_FACES < 0.0)
		if CLIPS.has(String(animation)):
			_apply_clip_transform(String(animation))  # the anchor mirrors too
		_place_accessory()


## Everything the accessory importer wrote: each accessory, the colourways, the tracks.
static func accessory_data() -> Dictionary:
	if _accessory_data.is_empty():
		var file := FileAccess.open(ACCESSORY_DIR + "accessories.json", FileAccess.READ)
		var parsed: Variant = JSON.parse_string(file.get_as_text()) if file != null else null
		_accessory_data = parsed if parsed is Dictionary else {"accessories": {}, "colourways": [], "tracks": {}}
	return _accessory_data


## Wear an accessory ("" for none) in one of its colourways.
func set_accessory(id: String, colourway := "original") -> void:
	var info: Dictionary = accessory_data()["accessories"].get(id, {})
	var path := "%s%s/%s.png" % [ACCESSORY_DIR, id, colourway]
	if info.is_empty() or not ResourceLoader.exists(path):
		_accessory_id = ""
		if _accessory != null:
			_accessory.visible = false
		return
	if _accessory == null:
		_accessory = Sprite2D.new()
		_accessory.name = "Accessory"
		_accessory.centered = false
		_accessory.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		add_child(_accessory)
	_accessory_id = id
	_accessory.texture = load(path)
	_place_accessory()


func get_accessory() -> String:
	return _accessory_id


## Put the accessory where this frame's head (or neck) is, or hide it.
func _place_accessory() -> void:
	if _accessory == null:
		return
	var info: Dictionary = accessory_data()["accessories"].get(_accessory_id, {})
	var rows: Array = accessory_data()["tracks"].get(String(animation), {}).get(info.get("region", ""), [])
	var at: Variant = rows[frame] if frame < rows.size() else null
	var texture := sprite_frames.get_frame_texture(animation, frame) if sprite_frames != null else null
	if info.is_empty() or at == null or texture == null:
		_accessory.visible = false
		return
	var pos := Vector2(info["origin"][0] + at[0], info["origin"][1] + at[1])
	var size := _accessory.texture.get_size()
	# A flipped sprite mirrors inside its own rectangle, so mirroring the fox's frame
	# means moving the accessory across it as well as flipping it.
	if flip_h:
		pos.x = texture.get_size().x - pos.x - size.x
	_accessory.flip_h = flip_h
	_accessory.offset = offset + pos
	_accessory.visible = true


## The clip's drawn size on screen, in this node's parent's units. Callers size hit
## targets and windows off this rather than off the frame, which is mostly margin.
func drawn_size() -> Vector2:
	if _clip == "":
		return Vector2.ZERO
	_ensure_frames()
	var texture := sprite_frames.get_frame_texture(_clip, 0)
	if texture == null:
		return Vector2.ZERO
	return texture.get_size() * scale.abs()


## The largest any clip gets, which is what a window or a hit box should be sized to.
##
## Deliberately not drawn_size(): the clips differ in frame size (sleep is 178x134, play
## is 282x150), so sizing anything off the *current* clip makes the overlay window resize
## every time the fox lies down. This is stable for the life of the set.
func nominal_size() -> Vector2:
	_ensure_frames()
	var biggest := Vector2.ZERO
	for clip in CLIPS:
		var texture := sprite_frames.get_frame_texture(clip, 0)
		if texture == null:
			continue
		var spec: Dictionary = CLIPS[clip]
		var art: float = 1.0 / DESIGN_TO_PHYSICAL if one_to_one else float(spec["art_scale"])
		var size := texture.get_size() * (art * display_scale)
		biggest = Vector2(maxf(biggest.x, size.x), maxf(biggest.y, size.y))
	return biggest


## Stretch or squeeze one clip to last `seconds`, for a move that has to land in time
## with something else — the pounce, whose last frame has to arrive as the fox does.
## Survives set_liveliness(), which scales playback on top of this rather than replacing it.
func retime_clip(clip: String, seconds: float) -> void:
	_ensure_frames()
	if not CLIPS.has(clip) or sprite_frames == null:
		return
	var count := sprite_frames.get_frame_count(clip)
	if count <= 0:
		return
	sprite_frames.set_animation_speed(clip, float(count) / maxf(0.1, seconds))


## Undo a retime, putting the clip back to the frame rate the table gives it.
func reset_clip_timing(clip: String) -> void:
	_ensure_frames()
	if CLIPS.has(clip) and sprite_frames != null:
		sprite_frames.set_animation_speed(clip, float(CLIPS[clip]["fps"]))


func _apply_clip_transform(clip: String) -> void:
	var spec: Dictionary = CLIPS[clip]
	var art: float = 1.0 / DESIGN_TO_PHYSICAL if one_to_one else float(spec["art_scale"])
	scale = Vector2.ONE * (art * display_scale)
	# Negated because `offset` moves the texture, and we want the anchor to land on the
	# node's origin rather than the frame's top-left corner.
	var anchor: Vector2 = spec["anchor"]
	# A flipped sprite mirrors inside its own frame, so the anchor is as far from the other
	# side. Without this a fox facing right hops at every clip whose anchor is off-centre.
	if flip_h and sprite_frames != null and sprite_frames.get_frame_count(clip) > 0:
		anchor.x = sprite_frames.get_frame_texture(clip, 0).get_size().x - anchor.x
	offset = -anchor
	_place_accessory()


## Count down to the current clip's next special, if it has any.
func _arm_special() -> void:
	var every: Vector2i = CLIPS[_clip].get("special_every", Vector2i.ZERO)
	_loops_until_special = randi_range(every.x, every.y)


## A looping clip just came back round to frame 1. If a special is due, it goes on now,
## in place of the next loop, so it starts from the same pose the loop would have.
func _on_animation_looped() -> void:
	if _clip == "" or animation != _clip or not CLIPS[_clip].has("specials"):
		return
	_loops_until_special -= 1
	if _loops_until_special > 0:
		return
	var ready_specials: Array = []
	for special in CLIPS[_clip]["specials"]:
		if sprite_frames.has_animation(special) and sprite_frames.get_frame_count(special) > 0:
			ready_specials.append(special)
	if ready_specials.is_empty():
		_arm_special()
		return
	var pick: String = ready_specials.pick_random()
	_apply_clip_transform(pick)
	animation = pick
	frame = 0
	play(pick)


func _on_animation_finished() -> void:
	if _clip == "":
		return
	if animation != _clip:
		# A special just finished: back to the clip's frame 1, and count down again.
		_apply_clip_transform(_clip)
		animation = _clip
		frame = 0
		play(_clip)
		_arm_special()
		return
	if CLIPS[_clip]["playback"] == Playback.ONESHOT:
		clip_finished.emit(_clip)
		return
	if CLIPS[_clip]["playback"] != Playback.PINGPONG:
		return
	# A reversed playback emits animation_finished at the near end too, so the flag is
	# what tells the two ends of the swing apart.
	_pingpong_reversing = not _pingpong_reversing
	if _pingpong_reversing:
		play_backwards(_clip)
	elif CLIPS[_clip].has("rest") and is_inside_tree():
		# Back on frame 1 with the swing done: hold there a while before the next one.
		var rest: Vector2 = CLIPS[_clip]["rest"]
		var cycle := _cycle
		await get_tree().create_timer(randf_range(rest.x, rest.y)).timeout
		if cycle == _cycle:
			play(_clip)
	else:
		play(_clip)


func _build_frames() -> SpriteFrames:
	var frames := SpriteFrames.new()
	for clip in CLIPS:
		var spec: Dictionary = CLIPS[clip]
		frames.add_animation(clip)
		# Ping-pong turns itself around in animation_finished, and a one-shot reports there
		# that it's done. A looping animation never fires it, so only LOOP loops here.
		frames.set_animation_loop(clip, spec["playback"] == Playback.LOOP)
		frames.set_animation_speed(clip, spec["fps"])
		for i in range(1, int(spec["frames"]) + 1):
			var path := "%s%s/%03d.png" % [DIR, clip, i]
			if not ResourceLoader.exists(path):
				push_warning("FoxV2 frame missing: %s" % path)
				continue
			frames.add_frame(clip, load(path))
	if frames.has_animation("default"):
		frames.remove_animation("default")
	return frames
