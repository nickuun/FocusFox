extends Node2D
class_name Den

## The fox's home IS the den. Earned items appear in the launcher room as
## draggable, throwable doodads (reusing ThrowableProp). Items unlock by focus
## time; the player can fling them around and their resting spot is remembered.
##
## An item is in one of two places. It's *out* — a live prop in the room — or it's
## *stored* in the drawer (den_inventory.gd), which is where everything unlocked
## can be picked from. The fox brings a new find home itself, so it starts out and
## celebrates; after that the drawer decides, and the choice persists.
##
## Positions, what's out, and what's ever been earned all live in one ConfigFile.
## Saves written before the drawer existed only recorded positions, so on load
## anything with a position is taken to be an earned item that was out.

const THROWABLE := preload("res://src/world/throwable_prop.gd")
const FONT := preload("res://assets/not_sprites/pixel_operator/PixelOperator.ttf")
const SHADOW := preload("res://assets/den_items/find-shadow.png")
const PATH := "user://focus_fox_den.cfg"

## Bumped when a saved position means something different than it used to, so _load
## can throw away spots it would otherwise misplace. See _load.
const LAYOUT_VERSION := 3

## Every find is anchored at its base (see _create_item), so these are all the y of
## a sprite's bottom edge, not its middle. That's what lets finds of wildly
## different heights — a 40px rug and a 200px bookshelf — share one floor line
## instead of each sinking to its own.
##
## The room art puts the wall/floor junction at 348.5, so this sits 18px in front of
## the wall — enough that a find reads as standing on the floor rather than pressed
## flat against it.
const FLOOR_Y := 367.0

## The floor is a band, not a line. FLOOR_Y is only where a find lands when it has never
## been placed deliberately — drag one lower and it stands nearer the camera, and that is
## where it comes to rest from then on.
##
## Without this every find in the room stood on exactly one y, so a room full of things
## read as a single rank of cut-outs at the same distance. The floorboards in the art run
## from the wall junction at 348.5 down past the drawer, so there is real depth to use.
##
## FLOOR_NEAR runs past the open drawer's top edge (410) on purpose. A find is anchored
## at its base, so one standing at 450 still has its whole body above the drawer — only
## the last few pixels of its feet are covered, and only while the drawer is open, which
## is not when you are looking at the floor. Stopping at 410 instead bought a tidy edge
## case at the cost of half the depth in the room.
##
## The near end of the band is reachable with the drawer SHUT. With it open, a release
## below 410 is a drop onto the drawer and puts the find away instead — that gesture came
## first and is worth more than those forty pixels. DenInventory.contains_point only
## claims the strip while the drawer is actually out, so nothing is lost the rest of the
## time.
const FLOOR_FAR := 358.0
const FLOOR_NEAR := 450.0

## Rugs are limited by their *top* edge instead. A standing find rises in front of the
## wall, but a rug lies down, so all of it has to be on the floor: its back edge stops at
## the wall (the floor art starts at y 350) and its sides stop where the side walls start.
## In return it may come much nearer than a standing find, past the menu's buttons, or the
## taller rugs would have nowhere to go. See _flat_spot.
const FLAT_TOP_FAR := 351.0
const FLAT_TOP_NEAR := 440.0
const FLAT_NEAR := 530.0
## How far off the wall a rug lies before it's ever been moved.
const FLAT_DEFAULT_GAP := 12.0

## The find list itself lives in DenCatalog, which is plain data plus static
## helpers so the journal and the tools/ scripts can read it too. This node owns
## only what's stateful: which finds are home and where they're sitting.
const ITEMS := DenCatalog.ITEMS

## The band the cursor may let a floor find go in.
##
## The top bound is deliberately generous — it only limits where you can let go, not
## where the find ends up. Drop one high and it falls. See floor_for().
##
## The bottom matches FLOOR_NEAR, since that is how far down the room a find can stand.
## Clamping the release any higher than the floor band would make the near end of the
## band unreachable by dragging, which is the only way to reach it.
const ROOM_TOP := 48.0
const ROOM_BOTTOM := 450.0

## The room's left end is a corner, with an angled side wall carrying the window. A
## find standing on the floor in the corner reads fine; one *hung* on that wall would
## be flat art on a receding plane, so floor and wall finds stop at different places.
const FLOOR_MARGIN_LEFT := 60.0
const WALL_MARGIN_LEFT := 195.0
const ROOM_MARGIN_RIGHT := 48.0
## The room closes at both ends, so the far corner needs the same clearance the near
## one does. The back wall runs x 183..1723; this keeps hung finds inside it.
const WALL_MARGIN_RIGHT := 240.0

## The angled side walls, for finds drawn twice (DenCatalog.has_edge_view: the windows).
## The left wall runs from the room's edge to the corner at x 184.5 (the floor outline's
## 369 in source pixels); the right one from room_width - 228 (3448 of 3904) to the edge.
## A window whose middle is past a corner hangs on that side wall in its angled view.
const SIDE_WALL_LEFT := 184.5
const SIDE_WALL_RIGHT_INSET := 228.0
## Clearance between a side-wall window and the room's edge or the corner.
const SIDE_WALL_PAD := 4.0

## The band a hung find can live in. WALL_BOTTOM keeps it clear of the wall/floor
## junction at 348.5; WALL_TOP is the highest its *top edge* may reach. Clamping is
## height-aware, so a tall painting simply can't be pushed as high as a small clock.
##
## WALL_TOP used to be 95, to clear the menu's stats panel across the top (y 9-81). But
## the panel is hidden in den mode — world.gd turns it off with everything else that
## isn't the room — so it was reserving space against something that isn't on screen
## while you arrange, and a wall of pictures couldn't be hung any higher than its
## middle. The room art's wall is flat colour from y=0 down to the floor junction, so
## the only real limit is leaving a hand's breadth of wall above the frame rather than
## pushing art flush into the corner.
const WALL_BOTTOM := 340.0
const WALL_TOP := 26.0

## How far above a surface a find may be let go and still land on it rather than
## beside it. Generous on purpose: a 3px miss shouldn't drop the mug on the floor.
const SUPPORT_TOLERANCE := 14.0

## The den draws in two bands: floor finds in the upper one, wall finds in the lower,
## and the two never interleave. A picture hangs flat on the wall and a bookshelf stands
## in front of it, so no amount of rearranging pictures should bring one out past the
## furniture.
##
## Within a band, the find handled last draws in front — see _raise. Every find in a
## band shares its one z, and they're separated by tree order instead, which Godot uses
## to break a z tie and which has no ceiling.
##
## The floor used to sort on how far down the room a find stood, spread over a range of
## z values. That took the order out of the player's hands: letting go of a find almost
## always re-stood it at a new depth, so the depth decided and the drag didn't, and two
## finds a couple of pixels apart could fall either side of a z boundary and swap.
## Arranging the room by hand is the thing that has to work, so the drag decides.
##
## Both bands stay above the background, which sits at the default z of 0, and below the
## menu's own furniture: MenuLayer runs the clock dial at 20, the labels at 30, the
## buttons at 40, the drawer at 70 and the journal at 80. Shadows go one below the floor.
##
## Flat finds (rugs, DenCatalog.is_flat) are a third band under the shadows: a rug lies
## on the floor, so a standing find's shadow falls across it and the find stands on it
## whichever was dragged last. Last-handled-in-front still holds among the rugs.
const FLOOR_Z := 10
const FLAT_Z := 8
const WALL_Z := 5
## Lights on the ceiling hang nearer than the wall and what's on it, but behind the furniture.
const CEILING_Z := 7
## How near the room's ends one may hang.
const CEILING_MARGIN := 40.0
## More new finds than this in one go are put in the drawer. See refresh().
const CATCH_UP := 4

## How wide a find's shadow is relative to the find. Under 1 because a shadow running
## the full width of the art reads as a puddle rather than as contact.
const SHADOW_WIDTH_RATIO := 0.85
## Scaling the ellipse uniformly would make it comically tall under a 220px rug, so its
## height is held near the authored 20px.
const SHADOW_HEIGHT_LIMITS := Vector2(0.6, 1.4)

## How wide the room is, in design pixels — the background's own width, handed over by
## world.gd rather than measured here, since the den doesn't own the backdrop.
##
## Not the viewport: the room is wider than the window and den mode pans across it, so
## clamping finds to 960 would pen them into the first screenful.
var room_width := 960.0

## Fires whenever what's out in the room changes, so the drawer can restate itself.
signal placement_changed

## Fires when the wallpaper or floor changes. world.gd draws them, so it listens.
signal room_style_changed

## The room's wallpaper and floor, as RoomCatalog ids. Saved with the layout: they're
## the player's arrangement of the den as much as where the finds stand.
var wall_id := RoomCatalog.DEFAULT_WALL
var floor_id := RoomCatalog.DEFAULT_FLOOR

## Hit test for the drawer, handed over by world.gd. A find let go over the open
## drawer goes back into it.
var store_zone := Callable()

var _items := {}         # id -> Node2D (ThrowableProp or AnimatedProp), only while it's out
var _surfaces := []      # the ids of those that can be stood on
var _shadows := {}       # id -> Sprite2D, the contact shadow under it
var _views := {}         # id -> -1 left side wall, 0 back wall, 1 right side wall (two-view finds)
var _positions := {}     # id -> Vector2 (saved resting spot)
var _interacting := {}   # id -> bool (true between grab and settle)
var _held := {}          # id -> true only while it's in the cursor's grip (grab to release)
var _placed := {}        # id -> bool (out in the room rather than in the drawer)
var _earned := {}        # id -> true once the focus time has ever been reached
var _textures := {}      # id -> Texture2D, so refreshes don't re-load the art
## id -> int, how recently this find was last handled. Higher draws in front, within the
## find's own band. Saved, so a wall you arranged survives a relaunch.
var _stack := {}
var _stack_next := 1
## id -> float, the floor line this find stands on. Set by dragging it up or down the
## floor band and saved with the layout, so a room arranged in depth stays arranged.
## Absent means the find has never been placed deliberately and uses FLOOR_Y.
var _depth := {}
var _flat_shapes := {}  # rug id -> its outline, see _flat_shape
var _carrying := {}     # shelf id -> {"riders": {id: offset}, "left": seconds to settle}
var _contents := {}     # composite find id -> saved parts
var _banner: Label


func _ready() -> void:
	# A find is picked up through its Area2D, and where hitboxes overlap the first one
	# handed the click takes it. Unsorted, that order is whatever the physics query
	# returns — roughly the order the finds were added — so a click went to whichever
	# find *used* to be on top rather than the one drawn there now. Sorted, picking walks
	# z and then tree order, which is exactly what _restack_items arranges.
	get_viewport().physics_object_picking_sort = true
	# After the finds have moved this frame, so what's on a shelf never trails behind it.
	process_priority = 1
	_load()
	_banner = Label.new()
	_banner.add_theme_font_override("font", FONT)
	_banner.add_theme_font_size_override("font_size", 22)
	_banner.add_theme_color_override("font_color", Color(0.30, 0.19, 0.11))
	# A cream edge, so it still reads over dark wallpaper and whatever hangs behind it.
	_banner.add_theme_color_override("font_outline_color", Color(1.0, 0.96, 0.87))
	_banner.add_theme_constant_override("outline_size", 6)
	_banner.position = Vector2(160, 150)
	_banner.size = Vector2(640, 40)
	_banner.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_banner.z_index = 70
	_banner.modulate.a = 0.0
	add_child(_banner)


## Brings the room in line with the current focus time: anything newly earned is
## carried home (animated + celebrated when allow_reveal is set), and anything the
## player left out is put back where it was.
func refresh(focus_seconds: float, allow_reveal: bool) -> void:
	var focus_min := int(focus_seconds / 60.0)
	# A lot at once isn't a session's haul, it's a game that has grown since this den was
	# saved. That goes in the drawer: nobody wants forty things dropped in their room.
	var fresh := 0
	for item in ITEMS:
		if _is_due(item, focus_min) and not _earned.get(item["id"], false) and not DenCatalog.is_extra(item):
			fresh += 1
	var catching_up := fresh > CATCH_UP and found_count() > 0
	# The room's own pieces first, so there are shelves for the finds to land on.
	for item in DenCatalog.FIXTURES + ITEMS:
		var id: String = item["id"]
		# Once home, always home: adding finds to the catalog re-times the ladder, and a
		# find the player already has mustn't vanish because its rung moved later.
		if not _is_due(item, focus_min):
			continue
		if not DenCatalog.has_art(item):
			continue  # promised by the journal, but there's no sprite to place yet
		var first_time: bool = not bool(_earned.get(id, false))
		if first_time:
			# The fox drops a new find in the room itself. Only once — after that
			# it's the player's to store.
			_earned[id] = true
			_placed[id] = DenCatalog.is_fixture(id) or not (catching_up or DenCatalog.is_extra(item))
		if _placed.get(id, false) and not _items.has(id):
			_create_item(item, allow_reveal and first_time and not DenCatalog.is_fixture(id))
	if found_count() > 0:
		Achievements.on_item_unlocked(found_count())
	if catching_up:
		_show_banner("Your fox brought home %d new things! They're in the drawer." % fresh, 0.0 if allow_reveal else 4.0)
	_save()
	placement_changed.emit()


## Whether a find should be home by now. A set's pieces come with the one that stands for it.
func _is_due(item: Dictionary, focus_min: int) -> bool:
	return focus_min >= int(item["unlock_min"]) or bool(_earned.get(item["id"], false)) \
		or (DenCatalog.is_extra(item) and bool(_earned.get(item["with"], false)))


func reset_layout() -> void:
	for id in _items:
		(_items[id] as Node).queue_free()
	for id in _shadows.keys():
		_free_shadow(id)
	_items.clear()
	_surfaces.clear()
	_views.clear()
	_positions.clear()
	_interacting.clear()
	_held.clear()
	_carrying.clear()
	_placed.clear()
	_earned.clear()
	_stack.clear()
	_stack_next = 1
	_depth.clear()
	_contents.clear()
	wall_id = RoomCatalog.DEFAULT_WALL
	floor_id = RoomCatalog.DEFAULT_FLOOR
	if FileAccess.file_exists(PATH):
		DirAccess.remove_absolute(PATH)
	placement_changed.emit()
	room_style_changed.emit()


## Change the wallpaper and floor. An id the catalog doesn't know is replaced by the
## default rather than kept, so what's saved is always something that can be drawn.
## Tidy Up leaves these alone: it straightens the finds, it doesn't redecorate.
func set_room_style(wall: String, floor_style: String) -> void:
	var w: String = RoomCatalog.wall(wall).get("id", RoomCatalog.DEFAULT_WALL)
	var f: String = RoomCatalog.floor(floor_style).get("id", RoomCatalog.DEFAULT_FLOOR)
	if w == wall_id and f == floor_id:
		return
	wall_id = w
	floor_id = f
	_save()
	room_style_changed.emit()


# --- Drawer API ------------------------------------------------------------

## Everything the fox has ever brought home, in catalog order, for the drawer to
## lay out: {id, name, texture, placed}.
func unlocked_entries() -> Array:
	var out := []
	for item in ITEMS + DenCatalog.FIXTURES:
		var id: String = item["id"]
		if not _earned.get(id, false):
			continue
		out.append({
			"id": id,
			"name": str(item.get("name", "a find")),
			"texture": _texture_for(item),
			"placed": is_placed(id),
			"category": DenCatalog.category_of(item),
		})
	return out


## True while a find is in hand, which is what tells world.gd it should pan the room when
## the cursor reaches an edge. Not `_interacting`: that stays set until the find settles,
## so a find still tumbling after it's let go would keep the edges live, and the room
## would slide away under the next reach for something near one.
func is_dragging() -> bool:
	return not _held.is_empty()


## The floor's edges at a given depth, in room pixels: the side walls recede, so the floor
## widens towards the camera. Measured off the floor art, which every floor shares.
func floor_left(y: float) -> float:
	return maxf(0.0, 183.0 - (y - 350.0) * 2.24)


func floor_right(y: float) -> float:
	return minf(room_width, room_width - 227.0 + (y - 350.0) * 2.24)


## The finds standing on the floor, for the fox to walk among (room_fox.gd): the node, the
## rect it draws in, and the line it stands on. One in the cursor's grip counts as nearest,
## since it's being carried in front of everything.
func floor_finds() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for id in _items:
		var spr := _items[id] as Node2D
		if not is_instance_valid(spr) or spr.z_index != FLOOR_Z:
			continue
		var size := _prop_size(spr)
		out.append({
			"node": spr,
			"rect": Rect2(spr.position - Vector2(size.x * 0.5, size.y), size),
			"floor": INF if _held.has(id) else spr.position.y,
		})
	return out


func is_placed(id: String) -> bool:
	return _placed.get(id, false)


## Thin passes through to the catalog, so the journal only has to know about the den.
func next_find(focus_seconds: float) -> Dictionary:
	return DenCatalog.next_find(focus_seconds)


func catalog_size() -> int:
	return DenCatalog.size()


## How many finds have actually made it home. The room's own window, shelves and lamp were
## always there, so they aren't finds here or below.
func found_count() -> int:
	var out := 0
	for item in ITEMS:
		if _earned.get(item["id"], false) and not DenCatalog.is_extra(item):
			out += 1
	return out


## How many of those are out in the room rather than sitting in the drawer.
func placed_count() -> int:
	var out := 0
	for item in ITEMS:
		if not DenCatalog.is_extra(item) and _reward_out(item):
			out += 1
	return out


## Any piece of a set in the room puts the set in the room.
func _reward_out(item: Dictionary) -> bool:
	if _earned.get(item["id"], false) and _placed.get(item["id"], false):
		return true
	return item.has("set") and DenCatalog.extras_of(item["id"]).any(func(e: Dictionary) -> bool: return _placed.get(e["id"], false))


## The whole catalog with this den's state folded in, for the journal's Den page to
## draw a rung per find: {id, name, unlock_min, texture, earned, placed, remaining}.
##
## Every entry, not just the earned ones — a ladder you can only see the climbed rungs
## of doesn't tell you there's anything left to climb. `remaining` is minutes still to
## go, 0 once the threshold is passed.
func ladder(focus_seconds: float) -> Array:
	var focus_min := int(focus_seconds / 60.0)
	var out := []
	for item in ITEMS:
		if DenCatalog.is_extra(item):
			continue
		var id: String = item["id"]
		var at := int(item["unlock_min"])
		out.append({
			"id": id,
			"name": DenCatalog.reward_name(item),
			"unlock_min": at,
			"texture": _texture_for(item),
			"earned": bool(_earned.get(id, false)),
			"placed": _reward_out(item),
			"remaining": maxi(0, at - focus_min),
		})
	return out


## Puts everything that's out back where it was authored to stand. Deliberately not
## reset_layout(), which also wipes _earned — wiring a tidy-up button to that would
## delete the den rather than straighten it.
func restore_defaults() -> void:
	_positions.clear()
	for item in DenCatalog.FIXTURES + ITEMS:
		var id: String = item["id"]
		if not _items.has(id):
			continue
		var wall := DenCatalog.is_wall(item)
		var default_y: float = float(item.get("default_y", FLOOR_Y)) if wall else FLOOR_Y
		if DenCatalog.is_ceiling(item):
			default_y = _prop_size(_items[id]).y
		var spot := Vector2(float(item["default_x"]), default_y)
		_positions[id] = spot
		(_items[id] as Node2D).call("drop_at", spot)
		if _items[id] is WoolBasket:
			(_items[id] as WoolBasket).tidy_contents()
	_save()
	placement_changed.emit()


## Puts a find out in the room at `at`, moving it if it's already out. It rests
## exactly there — the drawer is how you choose where things live.
func place(id: String, at: Vector2) -> void:
	if not _earned.get(id, false):
		return
	var item := DenCatalog.find(id)
	if item.is_empty():
		return
	var spot := _clamp_to_room(item, at)
	# Taking the basket out of storage always starts with its wool neatly packed.
	if bool(item.get("wool_basket", false)) and not _items.has(id):
		_contents.erase(id)
	_positions[id] = spot
	if DenCatalog.is_flat(item):
		_depth[id] = spot.y  # laid where you let go of it; there's nothing to fall from
	_placed[id] = true
	# Straight to the front of its band. Taking a picture out of the drawer and having it
	# land behind the wall you already arranged would read as the game ignoring you, and
	# for overlapping wall art this is the only ordering control there is.
	_raise(id)
	if _items.has(id):
		# Dropped, not pinned — it falls from here to the floor or onto whatever it was
		# let go over, and _on_item_settled records where that turned out to be.
		(_items[id] as Node2D).call("drop_at", spot)
	else:
		# _create_item reads the spot straight back out of _positions.
		_create_item(item, false)
	Audio.play("drop")
	_save()
	placement_changed.emit()


## Takes a find out of the room and back into the drawer.
func store(id: String) -> void:
	if not _items.has(id):
		return
	var spr := _items[id] as Node2D
	if spr is WoolBasket:
		_contents[id] = (spr as WoolBasket).save_contents()
		(spr as WoolBasket).stop_contents()
	_placed[id] = false
	_items.erase(id)
	_surfaces.erase(id)
	_views.erase(id)
	_interacting.erase(id)
	_held.erase(id)
	_held.erase(id + "/wool")
	# The shadow goes at once rather than shrinking with the find: it belongs to the
	# floor, and a shadow left under a departing item reads as a hole in it.
	_free_shadow(id)

	# It's on its way out, so stop it simulating and stop it catching clicks while
	# it shrinks away.
	spr.set_process(false)
	var area := spr.get_node_or_null("Area2D") as Area2D
	if area != null:
		area.input_pickable = false

	var tw := create_tween().set_parallel(true)
	tw.tween_property(spr, "scale", Vector2(0.3, 0.3), 0.18).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	tw.tween_property(spr, "modulate:a", 0.0, 0.18)
	tw.chain().tween_callback(spr.queue_free)

	Audio.play("close")
	_save()
	placement_changed.emit()


## The still image that stands for a find outside the room — the drawer's cell icon and
## the journal's rung. An animated find is represented by its first frame; nothing that
## shows an icon wants to run thirteen animations at once.
func _texture_for(item: Dictionary) -> Texture2D:
	var id: String = item["id"]
	if not _textures.has(id):
		if not DenCatalog.has_art(item):
			_textures[id] = null
		elif DenCatalog.is_rig(item):
			_textures[id] = load(DenCatalog.rig_icon(item))
		elif DenCatalog.is_animated(item):
			_textures[id] = load(DenCatalog.first_frame(item))
		else:
			_textures[id] = DenCatalog.art(str(item.get("icon", item["texture"])))
	return _textures[id]


## Where a find is allowed to be let go. Floor finds get the room; hung ones get the
## wall band, measured off their own height so nothing overlaps the stats panel.
##
## Bounded by the room, not the window. Floor finds may stand into either corner, where
## the floor carries on; hung ones have to stop clear of both angled side walls, since
## flat art on a receding plane reads as a mistake.
func _clamp_to_room(item: Dictionary, at: Vector2) -> Vector2:
	var right := room_width - ROOM_MARGIN_RIGHT
	if DenCatalog.is_flat(item):
		return _flat_spot(at, item["id"])
	if not DenCatalog.is_wall(item):
		# Only the letting-go point is clamped. Where it lands is gravity's business.
		return Vector2(clampf(at.x, FLOOR_MARGIN_LEFT, right), clampf(at.y, ROOM_TOP, ROOM_BOTTOM))
	if DenCatalog.is_ceiling(item):
		var hung := _texture_for(item).get_size()
		return Vector2(clampf(at.x, CEILING_MARGIN + hung.x * 0.5, room_width - CEILING_MARGIN - hung.x * 0.5), hung.y)
	if DenCatalog.has_edge_view(item):
		return _clamp_two_view(item, at)
	var tex := _texture_for(item)
	var height := tex.get_size().y if tex != null else 48.0
	var highest := WALL_TOP + height  # the base can't go above this without the top clipping
	var from := WALL_MARGIN_LEFT
	var to := room_width - WALL_MARGIN_RIGHT
	if DenCatalog.is_surface(item) and tex != null:
		# All of a shelf stays on the back wall: things stand right out to its ends.
		var half := tex.get_size().x * 0.5
		from = maxf(from, SIDE_WALL_LEFT + 2.0 + half)
		to = minf(to, room_width - SIDE_WALL_RIGHT_INSET - 2.0 - half)
	return Vector2(clampf(at.x, from, to), clampf(at.y, highest, maxf(highest, WALL_BOTTOM)))


## The nearest place to `at` (the middle of its bottom edge) where all of a rug is on the
## floor. Handed to rugs as their flat_area, so it holds while one is being dragged too.
func _flat_spot(at: Vector2, id: String) -> Vector2:
	var shape := _flat_shape(id)
	var size: Vector2 = shape["size"]
	var y := clampf(at.y, FLAT_TOP_FAR + size.y, minf(FLAT_TOP_NEAR + size.y, FLAT_NEAR))
	var half := roundf(size.x * 0.5)
	var left := 0.0
	var right := room_width
	# Row by row, since rugs are drawn narrower at the back and so is the floor.
	for row: Vector3 in shape["rows"]:
		var row_y := y - size.y + row.x
		left = maxf(left, floor_left(row_y) + half - row.y)
		right = minf(right, floor_right(row_y) + half - row.z)
	return Vector2(clampf(at.x, ceilf(left), floorf(right)), y)


## A rug's outline: its size, and for every row (y, first drawn x, last drawn x).
func _flat_shape(id: String) -> Dictionary:
	if _flat_shapes.has(id):
		return _flat_shapes[id]
	var tex: Texture2D = load(str(DenCatalog.find(id)["texture"]))
	var rows: Array[Vector3] = []
	var image := tex.get_image()
	if image != null and image.is_compressed():
		image.decompress()
	if image != null:
		for y in image.get_height():
			var drawn := image.get_region(Rect2i(0, y, image.get_width(), 1)).get_used_rect()
			if drawn.has_area():
				rows.append(Vector3(y, drawn.position.x, drawn.end.x))
	_flat_shapes[id] = {"size": tex.get_size(), "rows": rows}
	return _flat_shapes[id]


## Which wall a two-view find at `x` hangs on: -1 the left side wall, 1 the right, 0 the
## back wall. Decided by the find's middle, so it turns the corner as you drag it across.
func _wall_side(x: float) -> int:
	if x < SIDE_WALL_LEFT:
		return -1
	if x > room_width - SIDE_WALL_RIGHT_INSET:
		return 1
	return 0


## Shows the drawing for the wall a two-view find is on: the front along the back wall,
## the angled view (drawn for the left wall) in the left corner and mirrored in the right.
## The hitbox and the window's sky follow, since the two views aren't the same size.
func _apply_wall_view(id: String) -> void:
	var spr := _items.get(id) as Sprite2D
	if spr == null:
		return
	var item := DenCatalog.find(id)
	var side := _wall_side(spr.position.x)
	if int(_views.get(id, 2)) == side:
		return
	_views[id] = side
	var edge := side != 0
	var tex := DenCatalog.art(str(item["edge_texture"] if edge else item["texture"]))
	spr.texture = tex
	# Drawn for one side wall and mirrored on the other.
	spr.flip_h = side == (-1 if bool(item.get("edge_drawn_right", false)) else 1)
	var size := tex.get_size()
	spr.offset = Vector2(-roundf(size.x * 0.5), -size.y)
	var col := spr.get_node_or_null("Area2D/CollisionShape2D") as CollisionShape2D
	if col != null:
		(col.shape as RectangleShape2D).size = size
		col.position = spr.offset + size * 0.5
	DenWindow.follow(spr, str(item.get("edge_glass" if edge else "glass", "")))
	DenStainedGlass.follow(spr, str(item.get("edge_panes" if edge else "panes", "")))
	DenGlow.follow(id, spr, edge)


## _clamp_to_room for a two-view find: kept whole on the wall it's on, so a window on a
## side wall can't hang across the corner, and the usual band top to bottom.
func _clamp_two_view(item: Dictionary, at: Vector2) -> Vector2:
	# Measured from the art for the wall it's going to. The sprite may still be wearing the
	# other wall's view, or be in the drawer and not exist yet.
	var side := _wall_side(at.x)
	var size := DenCatalog.art(str(item["texture"] if side == 0 else item["edge_texture"])).get_size()
	var half := size.x * 0.5
	var x := at.x
	match side:
		-1:
			x = clampf(x, SIDE_WALL_PAD + half, maxf(SIDE_WALL_PAD + half, SIDE_WALL_LEFT - SIDE_WALL_PAD - half))
		1:
			var corner := room_width - SIDE_WALL_RIGHT_INSET
			x = clampf(x, minf(corner + SIDE_WALL_PAD + half, room_width - SIDE_WALL_PAD - half), room_width - SIDE_WALL_PAD - half)
		_:
			# All of it on the back wall, or a wide one hangs round the corner.
			var gap := 2.0 if DenCatalog.is_surface(item) else SIDE_WALL_PAD
			x = clampf(x, maxf(WALL_MARGIN_LEFT, SIDE_WALL_LEFT + gap + half),
				minf(room_width - WALL_MARGIN_RIGHT, room_width - SIDE_WALL_RIGHT_INSET - gap - half))
	# Only the corner window's side view may reach above the room, where it started.
	var highest := float(item.get("wall_top", WALL_TOP) if side != 0 else WALL_TOP) + size.y
	return Vector2(x, clampf(at.y, highest, maxf(highest, WALL_BOTTOM)))


## Two-view finds turn the corner while they're carried, not only when they land.
func _process(delta: float) -> void:
	for id in _views:
		_apply_wall_view(id)
	_carry_riders(delta)


## Where a find standing at `x` and falling from `from_y` comes to rest: the top of the
## nearest thing under it, or the floor. Handed to every find as its floor_provider,
## and it's what makes gravity mean anything — a find used to keep whatever height it
## was let go at as its personal floor, so throwing it afterwards dropped it back into
## the same patch of thin air.
##
## `asking_id` excludes the find doing the asking, so nothing stands on itself.
## `from_y` of INF asks for the bare floor with every surface ignored; dragging uses
## that, or a shelf would act as a lid on the floor beneath it.
func floor_for(x: float, from_y: float, asking_id: String) -> float:
	# The find's own depth in the band, not one shared floor line — see FLOOR_FAR.
	var best: float = float(_depth.get(asking_id, FLOOR_Y))
	if DenCatalog.is_flat(DenCatalog.find(asking_id)):
		return best  # a rug lies on the floor, never on a shelf or a table
	var cutoff := from_y - SUPPORT_TOLERANCE

	for id in _surfaces:
		if id == asking_id:
			continue
		var spr := _items[id] as Node2D
		var size := _prop_size(spr)
		if size == Vector2.ZERO or absf(x - spr.position.x) > size.x * 0.5:
			continue
		var top := _surface_top(id, x)
		if top < cutoff or top >= best:
			continue
		best = top

	return best


## The y things stand at on a surface find, at `x` along it. Only a shelf on a side wall
## cares about `x`: it's seen running away into the corner, so its top climbs as it goes.
func _surface_top(id: String, x := 0.0) -> float:
	var spr := _items[id] as Node2D
	var item := DenCatalog.find(id)
	var size := _prop_size(spr)
	var inset := float(item.get("surface_inset", 0))
	if item.has("edge_surface") and int(_views.get(id, 0)) in [-1, 1]:
		var ends: Vector2 = item["edge_surface"]
		var along := clampf((x - spr.position.x) / size.x + 0.5, 0.0, 1.0)
		inset = lerpf(ends.x, ends.y, 1.0 - along if (spr as Sprite2D).flip_h else along)
	return spr.position.y - size.y + inset


## What's standing on a find, and what's standing on that.
func _riders_on(id: String) -> Array:
	var out := []
	if not DenCatalog.is_surface(DenCatalog.find(id)):
		return out
	var at := (_items[id] as Node2D).position
	var half := _prop_size(_items[id]).x * 0.5
	for other in _items:
		var spr := _items[other] as Node2D
		if other == id or spr.z_index != FLOOR_Z or not spr.call("is_resting"):
			continue
		if absf(spr.position.y - _surface_top(id, spr.position.x)) <= 1.5 and absf(spr.position.x - at.x) <= half:
			out.append(other)
			out.append_array(_riders_on(other))
	return out


## Keeps things on a shelf while it's moved. They're placed from here every frame rather
## than parented to it, so they stay finds like any other the moment it stops.
func _carry_riders(delta: float) -> void:
	for id in _carrying.keys():
		if not _items.has(id):
			_carrying.erase(id)  # put away: what was on it falls
			continue
		var load_: Dictionary = _carrying[id]
		var shelf := (_items[id] as Node2D).position
		var width := _prop_size(_items[id]).x
		for rider in load_["riders"]:
			var spr := _items.get(rider) as Node2D
			if spr == null or _held.has(rider):
				continue
			# Kept as how far along and how far above, so they close up and follow the slope
			# when the shelf turns the corner onto a side wall.
			var spot: Vector2 = load_["riders"][rider]
			var x := shelf.x + spot.x * width
			spr.position = Vector2(x, _surface_top(id, x) + spot.y)
			spr.motion.velocity = Vector2.ZERO
			spr.motion.resting = true
			spr.call("refresh_floor")
			if spr.has_method("_update_shadow"):
				spr.call("_update_shadow")
		if _held.has(id):
			continue
		# Let go: a hung find rocks on its nail for a moment, and they rock with it.
		load_["left"] -= delta
		if load_["left"] <= 0.0:
			for rider in load_["riders"]:
				if _items.has(rider):
					_positions[rider] = (_items[rider] as Node2D).position
			_carrying.erase(id)
			_save()


## The drawn size of a live prop, whichever node type it is. Zero for one with no art,
## which a caller is expected to skip rather than divide by.
func _prop_size(spr: Node2D) -> Vector2:
	if spr is PlantRig:
		return (spr as PlantRig).rig_size()
	if spr is AnimatedProp:
		return (spr as AnimatedProp).frame_size()
	var still := spr as Sprite2D
	if still == null or still.texture == null:
		return Vector2.ZERO
	return still.texture.get_size()


## Which band a find draws in, by id so it can be asked before the prop exists. Where it
## sits within that band is up to _stack — see FLOOR_Z.
func _band_for(id: String) -> int:
	var item := DenCatalog.find(id)
	if not item.is_empty() and DenCatalog.is_ceiling(item):
		return CEILING_Z
	if not item.is_empty() and DenCatalog.is_wall(item):
		return WALL_Z
	if not item.is_empty() and DenCatalog.is_flat(item):
		return FLAT_Z
	return FLOOR_Z


## Every find that's out, oldest handled first. Ties break on id so the sort is total and
## a save can't come back in a different order than it went out.
##
## Wall and floor finds are sorted together: their z keeps the two bands apart whatever
## order they're in as siblings, so only the order within each band matters.
func _item_order() -> Array:
	var ids := _items.keys()
	ids.sort_custom(func(a, b):
		var sa := int(_stack.get(a, 0))
		var sb := int(_stack.get(b, 0))
		if sa != sb:
			return sa < sb
		return str(a) < str(b))
	return ids


## Brings a find to the front of its band. Called when one is taken out of the drawer or
## picked up in the room, so "the one I just touched" is always the one on top — which is
## the only handle the player has on a room of overlapping finds.
func _raise(id: String) -> void:
	_stack[id] = _stack_next
	_stack_next += 1
	_restack_items()


## Re-sorts the finds among themselves, oldest handled at the back.
##
## Done by moving nodes within the den's children rather than by giving each a different
## z: every find in a band shares its z, and Godot draws same-z siblings in tree order.
## That has no limit, where a spread of z values would run out after a handful of finds.
##
## The shadows and the banner are children here too, and move_child on the finds alone
## leaves them where they are — which is fine, since their own z keeps them out of both
## bands.
func _restack_items() -> void:
	for id in _item_order():
		var spr := _items[id] as Node2D
		if is_instance_valid(spr):
			move_child(spr, -1)


# --- Item creation ---------------------------------------------------------

## Builds the live prop for a find and puts it in the room. Two node types come out of
## here — a Sprite2D for a still find, an AnimatedSprite2D for one of Kayleigh's
## animated ones — and everything downstream treats them alike, which is what
## prop_motion.gd is for. See its class note.
func _create_item(item: Dictionary, reveal: bool) -> void:
	var id: String = item["id"]
	var wall := DenCatalog.is_wall(item)
	var animated := DenCatalog.is_animated(item)

	var spr: Node2D
	var size: Vector2
	if DenCatalog.is_rig(item):
		var rig := PlantRig.new()
		# Parts first: the anchor, the hitbox and the shadow are all measured off them.
		if not rig.load_rig(str(item["rig"])):
			rig.free()
			return
		rig.anchor_to_base()
		rig.motion.wall_mounted = wall
		rig.motion.floor_provider = floor_for.bind(id)
		rig.motion.bound_left = WALL_MARGIN_LEFT if wall else FLOOR_MARGIN_LEFT
		rig.motion.bound_right = room_width - ROOM_MARGIN_RIGHT
		rig.motion.drag_floor = 0.0 if wall else FLOOR_NEAR
		size = rig.rig_size()
		spr = rig
	elif animated:
		var anim := AnimatedProp.new()
		# Frames first: the anchor, the hitbox and the shadow are all measured off the
		# art, so it has to exist before any of them are worked out.
		anim.load_frames(str(item["anim"]), float(item.get("fps", 10.0)))
		anim.anchor_to_base()
		anim.motion.wall_mounted = wall
		anim.motion.floor_provider = floor_for.bind(id)
		anim.motion.bound_left = WALL_MARGIN_LEFT if wall else FLOOR_MARGIN_LEFT
		anim.motion.bound_right = room_width - ROOM_MARGIN_RIGHT
		anim.motion.drag_floor = 0.0 if wall else FLOOR_NEAR
		size = anim.frame_size()
		spr = anim
	else:
		var still := Sprite2D.new()
		var tex := _texture_for(item)
		# A find with its own drawer icon (the wool basket's full one, a window's with sky
		# painted in) stands in the room as its real art.
		if item.has("icon"):
			tex = DenCatalog.art(str(item["texture"]))
		size = tex.get_size() if tex != null else Vector2(48, 48)
		still.texture = tex
		if bool(item.get("wool_basket", false)):
			still.set_script(preload("res://src/world/wool_basket.gd"))
			(still as WoolBasket).restore_contents(_contents.get(id, {}))
		else:
			still.set_script(THROWABLE)
		still.wall_mounted = wall
		if DenCatalog.is_ceiling(item):
			still.hangs = true
			still.motion.hang_y = size.y  # its top stays at the top of the room
		# Anchor at the base, so `position` is the bottom edge. Everything downstream —
		# the floor line, the wall band, the saved spot — is then one comparable number
		# regardless of how tall the art is, and the reveal grows up out of the floor
		# rather than swelling from the middle.
		#
		# Done by turning centring off rather than by nudging a centred sprite half its
		# height, because half of an odd number isn't a whole pixel. Several of these
		# sprites are odd in one axis or both (the lamp is 35x87), and a centred anchor
		# would leave them straddling the pixel grid, which nearest-neighbour art shows
		# up immediately. Off-centre, the offset is integral and the art lands square.
		still.centered = false
		still.offset = Vector2(-roundf(size.x * 0.5), -size.y)
		still.floor_provider = floor_for.bind(id)
		still.bound_left = WALL_MARGIN_LEFT if wall else FLOOR_MARGIN_LEFT
		still.bound_right = room_width - ROOM_MARGIN_RIGHT
		if DenCatalog.has_edge_view(item) or DenCatalog.is_ceiling(item):
			still.bound_left = SIDE_WALL_PAD
			still.bound_right = room_width - SIDE_WALL_PAD
		still.drag_floor = 0.0 if wall else FLOOR_NEAR
		if DenCatalog.is_flat(item):
			still.bound_left = 0.0
			still.bound_right = room_width
			still.motion.flat_area = _flat_spot.bind(id)
			still.light_mask |= DenSky.FLOOR_LIGHT
		spr = still

	var default_y: float = float(item.get("default_y", FLOOR_Y)) if wall else FLOOR_Y
	if DenCatalog.is_flat(item):
		default_y = FLAT_TOP_FAR + size.y + FLAT_DEFAULT_GAP
	elif DenCatalog.is_ceiling(item):
		default_y = size.y
	spr.position = _positions.get(id, Vector2(item["default_x"], default_y))
	if DenCatalog.is_flat(item):
		# Also what moves a rug saved partway up the wall, from before rugs had a limit.
		spr.position = _flat_spot(spr.position, id)
		_depth[id] = spr.position.y

	# A hung find has nothing underneath it to cast onto, and a rug is already on the floor.
	if not wall and not DenCatalog.is_flat(item):
		spr.set("shadow", _create_shadow(id, spr.position, size.x))

	var area := Area2D.new()
	area.name = "Area2D"
	var col := CollisionShape2D.new()
	col.name = "CollisionShape2D"
	var shape := RectangleShape2D.new()
	shape.size = size
	col.shape = shape
	# The hitbox has to follow the art up off the anchor. A RectangleShape2D is
	# measured from its middle, so that's the sprite's corner plus half its size.
	# A PlantRig has no `offset` of its own: anchor_to_base() already moved its parts, so
	# its hitbox is measured straight off its origin.
	var art_offset: Vector2 = Vector2(-roundf(size.x * 0.5), -size.y) if spr is PlantRig 		else spr.get("offset")
	col.position = art_offset + size * 0.5
	area.add_child(col)
	spr.add_child(area)
	add_child(spr)  # entering the tree runs the prop's _ready
	# Lamps and fires light the room once it's dark. See den_glow.gd.
	DenGlow.attach(id, spr)
	# Windows show the sky through their glass. See den_window.gd.
	DenWindow.attach(id, spr)
	# Stained glass is lit from outside instead. See den_stained_glass.gd.
	DenStainedGlass.attach(id, spr)

	_items[id] = spr
	if DenCatalog.is_surface(item):
		_surfaces.append(id)
	if DenCatalog.has_edge_view(item):
		_views[id] = 2  # no view yet, so the first apply always runs
		_apply_wall_view(id)
	_interacting[id] = false
	spr.z_index = _band_for(id)
	# Into its saved place in the stack, not wherever add_child left it at the front.
	_restack_items()
	spr.grabbed.connect(_on_item_grabbed.bind(id))
	spr.released.connect(_on_item_released.bind(id))
	spr.settled.connect(_on_item_settled.bind(id))
	if spr is WoolBasket:
		var basket := spr as WoolBasket
		basket.contents_grabbed.connect(func() -> void:
			_held[id + "/wool"] = true
			_raise(id))
		basket.contents_released.connect(func() -> void: _held.erase(id + "/wool"))
		basket.contents_changed.connect(_save)

	if reveal:
		_reveal(spr, item)


## The soft ellipse a find sits on. A sibling rather than a child, so it can stay put
## on the floor while the find is picked up and carried away from it.
func _create_shadow(id: String, at: Vector2, find_width: float) -> Sprite2D:
	var shadow := Sprite2D.new()
	shadow.texture = SHADOW
	shadow.position = at
	# Widened to the find rather than the other way round: the art is sized for the
	# narrowest thing in the catalog, so this usually scales up from 64.
	var s := find_width * SHADOW_WIDTH_RATIO / float(SHADOW.get_width())
	shadow.scale = Vector2(s, clampf(s, SHADOW_HEIGHT_LIMITS.x, SHADOW_HEIGHT_LIMITS.y))
	shadow.z_index = FLOOR_Z - 1
	add_child(shadow)
	_shadows[id] = shadow
	return shadow


func _free_shadow(id: String) -> void:
	var shadow: Sprite2D = _shadows.get(id)
	_shadows.erase(id)
	if is_instance_valid(shadow):
		shadow.queue_free()


func _reveal(spr: Node2D, item: Dictionary) -> void:
	spr.modulate.a = 0.0
	spr.scale = Vector2(0.4, 0.4)
	var tw := create_tween().set_parallel(true)
	tw.tween_property(spr, "modulate:a", 1.0, 0.4)
	tw.tween_property(spr, "scale", Vector2.ONE, 0.55).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	Audio.play("unlock")
	_show_banner("Your fox brought home %s!%s" % [DenCatalog.reward_name(item), " The rest is in the drawer." if item.has("set") else ""])


func _show_banner(text: String, after := 0.0) -> void:
	_banner.text = text
	var tw := create_tween()
	if after > 0.0:
		tw.tween_interval(after)
	tw.tween_property(_banner, "modulate:a", 1.0, 0.4)
	tw.tween_interval(2.2)
	tw.tween_property(_banner, "modulate:a", 0.0, 0.6)


# --- Interaction + persistence --------------------------------------------

func _on_item_grabbed(id: String) -> void:
	_interacting[id] = true
	_held[id] = true
	# Picking one up brings it forward, so a picture buried under three others comes out
	# on top the moment you touch it — and stays there when you let go.
	_raise(id)
	if DenCatalog.is_wall(DenCatalog.find(id)):
		var riders := {}
		var shelf := _items[id] as Node2D
		for rider in _riders_on(id):
			var at := (_items[rider] as Node2D).position
			riders[rider] = Vector2((at.x - shelf.position.x) / _prop_size(shelf).x, at.y - _surface_top(id, at.x))
		if not riders.is_empty():
			_carrying[id] = {"riders": riders, "left": 1.2}
	Audio.play("grab")


## Dropping a find on the open drawer is how you put it away again.
##
## The cursor decides, not the prop: a prop can't be dragged below the floor it
## rests on, so it never physically reaches the drawer sitting underneath. Where
## you let go is what you meant.
func _on_item_released(id: String) -> void:
	_held.erase(id)
	if not store_zone.is_valid() or not _items.has(id):
		return
	if store_zone.call(get_global_mouse_position()):
		_interacting[id] = false
		store(id)
		return
	# Where you let go on the floor is the depth you meant, and it has to be recorded
	# HERE rather than when the find settles. The find's floor is its saved depth, and
	# step() snaps anything at or below its floor straight onto it — so a find dragged
	# down to 400 and released while its depth still said 367 was pulled back up to 367
	# on the very next frame, before it could ever settle at the new line.
	var item := DenCatalog.find(id)
	if not item.is_empty() and not DenCatalog.is_wall(item):
		var spr := _items[id] as Node2D
		_record_depth(id, spr.position)


func _on_item_settled(id: String) -> void:
	if _interacting.get(id, false):
		_interacting[id] = false
		Audio.play("drop")
	if _items.has(id):
		var spr := _items[id] as Node2D
		# A hung find settles the instant it's let go, wherever the cursor was — off
		# the bottom of the wall, or up behind the stats panel. Nothing stops it on
		# the way like a floor does, so the band is enforced here instead.
		var item := DenCatalog.find(id)
		if not item.is_empty() and DenCatalog.is_wall(item):
			var spot := _clamp_to_room(item, spr.position)
			if not spot.is_equal_approx(spr.position):
				spr.call("rest_at", spot)
		elif not item.is_empty():
			_record_depth(id, spr.position)
		_positions[id] = spr.position
	_save()


## Remembers how far down the floor band a find was left, so it comes to rest there
## rather than snapping back to the one shared floor line.
##
## Only where it came to rest on the floor itself. A find standing on a shelf or on
## another find is at that thing's height, not at a depth the player chose — taking the
## shelf away would otherwise leave it hovering at shelf height forever, which is the
## exact bug floor_for() was written to stop.
func _record_depth(id: String, at: Vector2) -> void:
	# Only a release down in the floor band says anything about depth. Let go of
	# something up in the air and you are dropping it, not placing it — it keeps the
	# depth it already had and falls to that, which is what makes throwing a find still
	# behave like throwing rather than silently re-standing it at the back of the room.
	if at.y < FLOOR_FAR - SUPPORT_TOLERANCE:
		return
	if DenCatalog.is_flat(DenCatalog.find(id)):
		_depth[id] = _flat_spot(at, id).y
	else:
		_depth[id] = clampf(at.y, FLOOR_FAR, FLOOR_NEAR)
	# The prop caches its floor each frame in step(), so the new line has to be pushed in
	# before the next one runs — otherwise it spends a frame measured against the old
	# depth, which is long enough to snap it back.
	if _items.has(id):
		var spr := _items[id] as Node2D
		if spr.has_method("refresh_floor"):
			spr.call("refresh_floor")


func _save() -> void:
	for id in _items:
		if _items[id] is WoolBasket:
			_contents[id] = (_items[id] as WoolBasket).save_contents()
	var cfg := ConfigFile.new()
	for id in _contents:
		cfg.set_value("contents", id, _contents[id])
	cfg.set_value("meta", "layout_version", LAYOUT_VERSION)
	cfg.set_value("room", "wall", wall_id)
	cfg.set_value("room", "floor", floor_id)
	# Only a find that has come to rest knows where it lives. A save can land in the
	# middle of a fall — every settle triggers one, and finds dropped together don't land
	# together — so syncing unconditionally wrote whatever mid-air y a find happened to
	# be passing through. The last spot it actually rested at is the better answer, and
	# it's already in _positions.
	for id in _items:
		var spr := _items[id] as Node2D
		if spr.call("is_resting"):
			_positions[id] = spr.position
	for id in _positions:
		cfg.set_value("pos", id, _positions[id])
	for id in _earned:
		cfg.set_value("earned", id, true)
		cfg.set_value("placed", id, _placed.get(id, false))
	for id in _stack:
		cfg.set_value("stack", id, _stack[id])
	for id in _depth:
		cfg.set_value("depth", id, _depth[id])
	cfg.save(PATH)


func _load() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(PATH) != OK:
		return
	# Outside the layout-version gate: a wallpaper means the same thing whatever the
	# floor line was. Run through the catalog so a dropped wallpaper falls back cleanly.
	wall_id = RoomCatalog.wall(str(cfg.get_value("room", "wall", wall_id))).get("id", RoomCatalog.DEFAULT_WALL)
	floor_id = RoomCatalog.floor(str(cfg.get_value("room", "floor", floor_id))).get("id", RoomCatalog.DEFAULT_FLOOR)
	if cfg.has_section("contents"):
		for id in cfg.get_section_keys("contents"):
			var data = cfg.get_value("contents", id, {})
			if data is Dictionary:
				_contents[id] = data
	# Version 1 recorded a find's *centre*, where 2 records its base. Version 2's
	# numbers were measured against a floor line 61px lower than this room's, so
	# keeping them would scatter everything into the wall.
	#
	# Either way what the player actually cares about — what's been found, and what's
	# out — is unaffected, so only the spots are dropped and each find falls back to
	# its authored place.
	var version := int(cfg.get_value("meta", "layout_version", 1))
	var spots: PackedStringArray = cfg.get_section_keys("pos") if cfg.has_section("pos") else PackedStringArray()
	if version >= LAYOUT_VERSION:
		for id in spots:
			var p = cfg.get_value("pos", id)
			if p is Vector2:
				_positions[id] = p
	# Outside the version gate with the earned list: how you stacked your pictures means
	# the same thing whatever the floor line was, so unlike the positions there's nothing
	# to throw away. _stack_next resumes above the highest saved value so a find raised
	# after loading still goes to the front.
	# Gated with the positions, unlike the stack: a depth IS a floor line, so a save from
	# a layout whose floor sat 61px lower would stand everything in the wrong place.
	if version >= LAYOUT_VERSION and cfg.has_section("depth"):
		for id in cfg.get_section_keys("depth"):
			var near := FLAT_NEAR if DenCatalog.is_flat(DenCatalog.find(id)) else FLOOR_NEAR
			_depth[id] = clampf(float(cfg.get_value("depth", id, FLOOR_Y)), FLOOR_FAR, near)
	if cfg.has_section("stack"):
		for id in cfg.get_section_keys("stack"):
			var order := int(cfg.get_value("stack", id, 0))
			_stack[id] = order
			_stack_next = maxi(_stack_next, order + 1)
	if cfg.has_section("earned"):
		for id in cfg.get_section_keys("earned"):
			# A find the catalog no longer has is dropped rather than carried. The ten
			# fireplaces used to be one find called "fireplace" that right-click cycled;
			# separating them retired that id, and an earned entry for it would otherwise
			# count toward found_count() and the achievements forever, against a catalog
			# with nothing to match it.
			if DenCatalog.find(id).is_empty():
				continue
			_earned[id] = true
			_placed[id] = bool(cfg.get_value("placed", id, true))
	else:
		# Pre-drawer save: it only knew about positions, and everything it had a
		# position for was an earned item sitting out in the room. Read off the file
		# rather than off _positions, which an out-of-date layout leaves empty — the
		# spots are disposable, but what's been found is not.
		for id in spots:
			_earned[id] = true
			_placed[id] = true
