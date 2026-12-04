class_name DenWindow
extends Sprite2D

## The sky behind a window find's glass. A child of the find, drawn behind it
## (show_behind_parent), the same size and offset as the find's art, with the window's
## glass as its texture: the sky shader keeps only where the glass is.
##
## DenSky paints it every frame from the room's one sky, sampled where this window
## hangs, so its clouds and stars carry on from the corner window's and the sun crosses
## the back wall's windows in turn. See DenSky.paint_window().
##
## The den is tinted for the time of day and a child inherits that; a sky is the light,
## not something lit by it, so this divides the tint back out.

const DIR := "res://assets/main_menu/environment/static/windows/"

## Finds that are windows, and their glass masks.
const FINDS := {
	"arched_window": DIR + "arched_window_glass.png",
	"round_window": DIR + "round_window_glass.png",
	"sash_window": DIR + "sash_window_glass.png",
}

var _mat: ShaderMaterial


## Gives a find its sky, if it's a window.
static func attach(find_id: String, to: Node2D) -> void:
	if not FINDS.has(find_id) or not (to is Sprite2D):
		return
	var art := to as Sprite2D
	var sky := DenWindow.new()
	sky.name = "Sky"
	sky.texture = load(FINDS[find_id])
	sky.centered = art.centered
	sky.offset = art.offset
	to.add_child(sky)


func _ready() -> void:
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
