class_name DenGlow
extends PointLight2D

## The light a find gives off into the room: a lamp that comes on when it gets dark, a
## fire that's always burning but only really shows once the room is dim.
##
## A child of the find, so it goes where the find goes, carried or not. DenSky sets
## `darkness` every frame; with no sky (nothing has set it), lamps stay off.
##
## Additive light, so it brightens whatever the room tint has darkened, in its own warm
## colour. Only the room's own z range is lit (Room sits at z -100), never the menu
## chrome on top of it; the sky turns itself off with light_mask 0.

## Where on each find the light comes from, from the find's base (its anchor), in the
## art's own pixels. Measured off the art: the lamp's shade, the middle of each fire's
## flicker.
const FINDS := {
	"lamp": {"at": Vector2(0.0, -122.0), "kind": "lamp"},
	"room_lamp": {"at": Vector2(-9.0, -67.0), "front": Vector2(0.0, -50.0), "kind": "sconce"},
	"lantern_wall_lamp": {"at": Vector2(-2.0, -31.0), "front": Vector2(0.0, -32.0), "kind": "sconce"},
	"tulip_wall_lamp": {"at": Vector2(-9.0, -47.0), "front": Vector2(0.0, -45.0), "kind": "sconce"},
	"moon_wall_lamp": {"at": Vector2(-4.0, -49.0), "front": Vector2(4.0, -50.0), "kind": "sconce"},
	"fireplace_brick": {"at": Vector2(-3.0, -45.0), "kind": "fire"},
	"fireplace_concrete": {"at": Vector2(-2.0, -48.0), "kind": "fire"},
	"fireplace_darkwood": {"at": Vector2(-3.0, -42.0), "kind": "fire"},
	"fireplace_gothic": {"at": Vector2(-1.0, -64.0), "kind": "fire"},
	"fireplace_industrial": {"at": Vector2(0.0, -62.0), "kind": "fire"},
	"fireplace_marble": {"at": Vector2(-1.0, -50.0), "kind": "fire"},
	"fireplace_modern": {"at": Vector2(-1.0, -46.0), "kind": "fire"},
	"fireplace_stone": {"at": Vector2(-2.0, -60.0), "kind": "fire"},
	"fireplace_stove": {"at": Vector2(0.0, -64.0), "kind": "fire"},
	"fireplace_victorian": {"at": Vector2(-2.0, -60.0), "kind": "fire"},
}

## day/night: energy at full daylight and full dark. A lamp switches (`switch_at`
## darkness) and fades over `fade` seconds rather than tracking the dusk smoothly: a
## lamp coming on is a moment, not a slope.
const KINDS := {
	"lamp": {"colour": Color(1.0, 0.7, 0.4), "radius": 220.0, "day": 0.0, "night": 1.1,
		"switch_at": 0.35, "fade": 0.7, "flicker": 0.0},
	"sconce": {"colour": Color(1.0, 0.74, 0.46), "radius": 170.0, "day": 0.0, "night": 0.95,
		"switch_at": 0.35, "fade": 0.7, "flicker": 0.0},
	"small": {"colour": Color(1.0, 0.72, 0.42), "radius": 130.0, "day": 0.0, "night": 0.85,
		"switch_at": 0.35, "fade": 0.7, "flicker": 0.0},
	"fire": {"colour": Color(1.0, 0.58, 0.28), "radius": 210.0, "day": 0.18, "night": 0.85,
		"switch_at": -1.0, "fade": 0.0, "flicker": 0.14},
}

## Where a find's light is and what sort: from the list above, or from its own catalog entry.
static func spec_for(find_id: String) -> Dictionary:
	if FINDS.has(find_id):
		return FINDS[find_id]
	var item := DenCatalog.find(find_id)
	if not item.has("glow"):
		return {}
	var spec := {"at": item["glow"], "kind": "sconce"}
	if item.has("glow_front"):
		spec["front"] = item["glow_front"]
	if DenCatalog.is_ceiling(item):
		spec["kind"] = "lamp"
	elif not DenCatalog.is_wall(item):
		# Something on legs lights the room; something for a table lights the table.
		spec["kind"] = "lamp" if spec["at"].y < -75.0 else "small"
	return spec


## How dark the room is: 0 in daylight, 1 at night. Set by DenSky.
static var darkness := 0.0

var _kind: Dictionary
var _on := 0.0
var _phase := 0.0


## Gives a find its light, if it's one that has one.
static func attach(find_id: String, to: Node2D) -> void:
	var spec := spec_for(find_id)
	if spec.is_empty():
		return
	var glow := DenGlow.new()
	glow.name = "Glow"
	glow.position = spec.at
	glow._kind = KINDS[spec.kind]
	to.add_child(glow)


## Follows a lamp that's swapped view or been mirrored for the other side wall. `at` is for
## the side view; `front` is the same spot on the front view, for lamps that have one.
static func follow(find_id: String, art: Sprite2D, edge: bool) -> void:
	var glow := art.get_node_or_null("Glow") as DenGlow
	if glow != null:
		var spec := spec_for(find_id)
		var at: Vector2 = spec.at if edge else spec.get("front", spec.at)
		glow.position = Vector2(-at.x, at.y) if art.flip_h else at


## A light only reaches the canvas layers in its range, 0 to 0 unless told otherwise,
## and the room lives in the launcher's MenuLayer (layer 1). Without this it lights
## nothing at all, silently.
static func match_canvas_layer(light: Light2D) -> void:
	var layer := light.get_canvas_layer_node()
	var index := layer.layer if layer != null else 0
	light.range_layer_min = index
	light.range_layer_max = index


## A soft round falloff, bright in the middle and long in the tail. One per glow: a
## static cache outlives the renderer at quit and is reported as a leak.
static func falloff() -> GradientTexture2D:
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.25, 0.6, 1.0])
	g.colors = PackedColorArray([Color(1, 1, 1, 1), Color(1, 1, 1, 0.55), Color(1, 1, 1, 0.15), Color(1, 1, 1, 0)])
	var tex := GradientTexture2D.new()
	tex.gradient = g
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(1.0, 0.5)
	tex.width = 256
	tex.height = 256
	return tex


func _ready() -> void:
	texture = falloff()
	texture_scale = float(_kind.radius) * 2.0 / 256.0
	color = _kind.colour
	blend_mode = Light2D.BLEND_MODE_ADD
	range_z_min = RenderingServer.CANVAS_ITEM_Z_MIN
	range_z_max = -10
	match_canvas_layer(self)
	shadow_enabled = false
	_phase = randf() * 100.0
	_on = 1.0 if darkness >= float(_kind.switch_at) else 0.0
	_apply(0.0)


func _process(delta: float) -> void:
	_apply(delta)


func _apply(delta: float) -> void:
	var target := 1.0 if darkness >= float(_kind.switch_at) else 0.0
	var fade: float = _kind.fade
	_on = target if fade <= 0.0 else move_toward(_on, target, delta / fade)
	var level := lerpf(float(_kind.day), float(_kind.night), darkness) * _on
	var flicker: float = _kind.flicker
	if flicker > 0.0:
		_phase += delta
		# Two out-of-step wobbles read as a fire; one reads as a strobe.
		level *= 1.0 + flicker * (0.6 * sin(_phase * 7.3) + 0.4 * sin(_phase * 17.9 + 1.3))
	energy = level
	enabled = level > 0.005
