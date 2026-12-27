class_name DenStainedGlass
extends Sprite2D

## The lit panes of a stained glass window. Its glass is painted solid, so there's no sky
## to see through it (that's DenWindow); instead the panes take the light coming from
## outside: bright by day, warm at dusk, deep blue at night.
##
## A child of the find, drawn over it: the same drawing with everything but the panes
## cut away (window_import.py, `<id>_panes.png`), so only the glass changes and the
## frame stays lit like the rest of the room. Like DenWindow it divides the room tint
## back out, and the room's lamps don't reach it: the light is behind it.


## Gives a find its lit panes, if the catalog names some.
static func attach(find_id: String, to: Node2D) -> void:
	var panes := str(DenCatalog.find(find_id).get("panes", ""))
	if panes == "" or not (to is Sprite2D):
		return
	var art := to as Sprite2D
	var lit := DenStainedGlass.new()
	lit.name = "Panes"
	lit.texture = load(panes)
	lit.centered = art.centered
	lit.offset = art.offset
	to.add_child(lit)


## Follows the window's art when it swaps view, as DenWindow.follow does.
static func follow(art: Sprite2D, panes_path: String) -> void:
	var lit := art.get_node_or_null("Panes") as DenStainedGlass
	if lit == null:
		return
	if panes_path != "":
		lit.texture = load(panes_path)
	lit.offset = art.offset
	lit.flip_h = art.flip_h


func _ready() -> void:
	add_to_group(DenSky.WINDOWS)  # its light on the floor is these panes, in colour
	light_mask = 0
	_paint()


func _process(_delta: float) -> void:
	_paint()


func _paint() -> void:
	var sky := DenSky.current
	visible = sky != null
	if sky == null:
		return
	var tint := sky.room_tint()
	var light := sky.glass_light()
	modulate = Color(light.r / maxf(tint.r, 0.05), light.g / maxf(tint.g, 0.05), light.b / maxf(tint.b, 0.05), 1.0)
