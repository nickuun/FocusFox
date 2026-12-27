class_name DenWindow
extends Sprite2D

## The sky behind a window find's glass. A child of the find, drawn behind it
## (show_behind_parent), the same size and offset as the find's art, with the window's
## glass as its texture: the sky shader keeps only where the glass is.
##
## DenSky paints it every frame from the room's one sky, sampled where this window
## hangs, so clouds, stars and hills carry on from window to window and the sun crosses
## them in turn. See DenSky.paint_window(). It also throws this glass's light on the floor.
##
## The den is tinted for the time of day and a child inherits that; a sky is the light,
## not something lit by it, so this divides the tint back out.

const DIR := "res://assets/den_items/static/windows/"

## The first windows, whose glass masks predate the catalog's "glass" key. Newer windows
## name their masks in the catalog (glass, and edge_glass for the side-wall view).
const FINDS := {
	"arched_window": DIR + "arched_window_glass.png",
	"round_window": DIR + "round_window_glass.png",
	"sash_window": DIR + "sash_window_glass.png",
}

var _mat: ShaderMaterial


## The glass mask for a find's front view, or "" if it has no sky.
static func glass_for(find_id: String) -> String:
	var item := DenCatalog.find(find_id)
	return str(item.get("glass", FINDS.get(find_id, "")))


## Gives a find its sky, if it's a window.
static func attach(find_id: String, to: Node2D) -> void:
	var glass := glass_for(find_id)
	if glass == "" or not (to is Sprite2D):
		return
	var art := to as Sprite2D
	var sky := DenWindow.new()
	sky.name = "Sky"
	sky.texture = DenCatalog.art(glass)
	sky.centered = art.centered
	sky.offset = art.offset
	to.add_child(sky)


## Follows the window's art when it swaps view (see Den._apply_wall_view): same offset
## and mirroring, and the mask that matches the drawing now showing.
static func follow(art: Sprite2D, glass_path: String) -> void:
	var sky := art.get_node_or_null("Sky") as DenWindow
	if sky == null:
		return
	if glass_path != "":
		sky.texture = DenCatalog.art(glass_path)
	sky.offset = art.offset
	sky.flip_h = art.flip_h


func _ready() -> void:
	add_to_group(DenSky.WINDOWS)
	show_behind_parent = true
	light_mask = 0
	_mat = ShaderMaterial.new()
	_mat.shader = DenSky.SHADER
	material = _mat
	_paint()


func _process(_delta: float) -> void:
	_paint()


func _paint() -> void:
	var sky := DenSky.current
	visible = sky != null
	if sky == null:
		return
	var top_left: Vector2 = sky.get_global_transform().affine_inverse() * (get_global_transform() * offset)
	sky.paint_window(_mat, top_left, texture.get_size())
	var tint := sky.room_tint()
	modulate = Color(1.0 / maxf(tint.r, 0.05), 1.0 / maxf(tint.g, 0.05), 1.0 / maxf(tint.b, 0.05), 1.0)
