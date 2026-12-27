class_name RoomFox
extends Node

## Moves the launcher room's fox: stands it on the floor, strolls it about, and keeps it
## where you can see it.
##
## The fox itself is still planetoid.gd, which only knows how to draw and animate. This
## owns where it is. Positions here are the fox's *feet*, in the room's design pixels, the
## same number a find's position is: the body's origin is the fox's middle, and how far the
## feet are below that depends on the art style and "Fox size". The room fox used to be
## placed by its middle, which left it floating at most sizes.
##
## Nearer the camera means lower in the room and nothing else. Finds don't shrink with
## distance, and the fox can only be drawn at a whole number of screen pixels per texel, so
## a slightly smaller fox would tear.
##
## The fox is a child of the Den, in the same z band as the floor finds, so it can be drawn
## between them. See _sort_into_den.

const SHADOW := preload("res://assets/den_items/find-shadow.png")

const START := Vector2(481.0, 372.0)

## The strip of floor the fox uses. The near end stops short of the menu's buttons (426).
## With the drawer open it keeps to the back, or the drawer's tabs would cover its paws.
const FAR := 360.0
const NEAR := 412.0
const NEAR_DRAWER_OPEN := 372.0
## Clear of the stats panel (its bottom edge is at 81), for a fox big enough to reach it.
const HEAD_CLEAR := 84.0

## Speeds are in design pixels a second at body scale 1, matched to how far the planted
## paw travels per frame, so the paws don't slide: 7.2px at 12fps for the walk and 10.2 at
## 18fps for the run. Change a clip's fps in FoxV2 and these have to follow.
const WALK_SPEED := {"drawn": 86.0, "classic": 45.0}
const RUN_SPEED := {"drawn": 184.0, "classic": 90.0}

## The body is only drawn from the side, so a steep path looks like sliding.
const MAX_SLOPE := 0.25
const STROLL := Vector2(110.0, 460.0)
const PAUSE := Vector2(5.0, 14.0)
const BOOP_PAUSE := Vector2(4.0, 7.0)
## How long the view has to sit still without the fox before it comes after you.
const FOLLOW_WAIT := 0.8
const RUN_FROM := 260.0
## Further out of view than this and it sets off from just outside instead of far away.
const FAR_AWAY := 400.0
## A stroll starts when the idle comes round to its first frames. This long and it goes anyway.
const LOOP_WAIT_MAX := 9.0
## How much of the fox furniture may hide before a spot won't do.
const COVER_MAX := 0.2

enum State { STAND, WAIT_LOOP, WALK }

var _fox: RigidBody2D
var _den: Den
## `func() -> Rect2`, the part of the room on screen, in room pixels.
var _view := Callable()
var _drawer_open := false

var _shadow: Sprite2D
var _feet := START
var _target := START
var _state := State.STAND
var _timer := 0.0
var _running := false
var _facing := -1.0  # the drawn art faces left, and so did the menu's fox
var _roaming := false
var _was_visible := true
var _unseen := 0.0
var _last_view_x := 0.0
## Filming (--room-fox): spots to visit in order, then stay at the last.
var _scripted := false
var _placed_by_arg := false
var _route: Array[Vector2] = []


func setup(fox: RigidBody2D, den: Den, view: Callable) -> void:
	_fox = fox
	_den = den
	_view = view
	_shadow = Sprite2D.new()
	_shadow.name = "FoxShadow"
	_shadow.texture = SHADOW
	_shadow.z_index = Den.FLOOR_Z - 1
	_den.add_child(_shadow)
	_fox.reparent(_den)
	_fox.z_index = Den.FLOOR_Z
	_apply_args()
	_timer = randf_range(PAUSE.x, PAUSE.y)
	_was_visible = _fox.visible
	if not _placed_by_arg:
		_feet = _open_spot(START)
	_face(_facing)
	_place()


## Strolling starts here, once the menu has finished arriving.
func start_roaming() -> void:
	_roaming = true


func set_drawer_open(open: bool) -> void:
	_drawer_open = open
	if open and _feet.y > NEAR_DRAWER_OPEN and not _scripted:
		_timer = minf(_timer, 0.6)  # off to the back, out from behind the tabs


## Stop where it is, for a boop or on the way out to the desktop.
func stand(pause := randf_range(BOOP_PAUSE.x, BOOP_PAUSE.y)) -> void:
	if _state == State.WALK:
		_fox.call("set_loop_anim", "idle")
	_state = State.STAND
	_timer = pause


func facing() -> float:
	return _facing


## Whether a click at this global point is on the fox, and not on a find standing in front.
func is_hit(at: Vector2) -> bool:
	if not _fox.visible or not bool(_fox.call("hit_test", at)):
		return false
	var room_point := _den.to_local(at)
	for find in _den.floor_finds():
		if find["node"].get_index() > _fox.get_index() and (find["rect"] as Rect2).has_point(room_point):
			return false
	return true


## --room-fox=stay, or spots as x,y;x,y;... : the first is where it starts, and it walks
## to each of the others in turn, then stays. Debug builds only.
func _apply_args() -> void:
	if not OS.is_debug_build():
		return
	for arg in OS.get_cmdline_user_args():
		if not arg.begins_with("--room-fox="):
			continue
		_scripted = true
		for spot in arg.get_slice("=", 1).split(";", false):
			var xy := spot.split(",")
			if xy.size() == 2:
				_route.append(Vector2(xy[0].to_float(), xy[1].to_float()))
		if not _route.is_empty():
			_feet = _route.pop_front()
			_placed_by_arg = true


func _process(delta: float) -> void:
	if _fox == null:
		return
	_shadow.visible = _fox.visible
	if not _fox.visible:
		# Out on the desktop.
		_was_visible = false
		return
	if not _was_visible:
		_was_visible = true
		stand()
		if not _scripted:
			_feet = _open_spot(_feet)
	if _roaming:
		_follow_view(delta)
		match _state:
			State.STAND:
				_timer -= delta
				# Something was put down in front of it: move out sooner.
				if _timer > 1.0 and not _scripted and _cover(_feet) > COVER_MAX:
					_timer = 1.0
				if _timer <= 0.0:
					_plan_next()
			State.WAIT_LOOP:
				_timer += delta
				if bool(_fox.call("at_loop_start")) or _timer > LOOP_WAIT_MAX:
					_set_off()
			State.WALK:
				_step(delta)
	_place()


func _plan_next() -> void:
	if _scripted:
		if _route.is_empty():
			_timer = INF
			return
		_target = _route.pop_front()
	elif not _pick_stroll():
		_timer = randf_range(PAUSE.x, PAUSE.y)
		return
	_running = false
	_state = State.WAIT_LOOP
	_timer = 0.0


## Somewhere in view, not too steep a walk, and not hidden behind the furniture. In a room
## with nowhere clear, the clearest of the tries, as long as it beats staying put.
func _pick_stroll() -> bool:
	var least := maxf(_cover(_feet), COVER_MAX)
	var found := false
	for attempt in 12:
		var way := -1.0 if randf() < 0.5 else 1.0
		var to := _clamped(Vector2(_feet.x + way * randf_range(STROLL.x, STROLL.y), randf_range(FAR, NEAR)))
		var across := absf(to.x - _feet.x)
		if across < STROLL.x * 0.8:
			continue
		to.y = clampf(to.y, _feet.y - across * MAX_SLOPE, _feet.y + across * MAX_SLOPE)
		var cover := _cover(to)
		if cover < least or cover == 0.0:
			_target = to
			least = cover
			found = true
		if cover <= COVER_MAX:
			_target = to
			return true
	return found


func _set_off() -> void:
	_state = State.WALK
	_face(_target.x - _feet.x)
	_fox.call("set_loop_anim", "run" if _running else "trot")


func _step(delta: float) -> void:
	var speeds: Dictionary = RUN_SPEED if _running else WALK_SPEED
	var style := str(_fox.call("get_fox_style_name"))
	var speed: float = speeds[style] * _fox.scale.x * float(_fox.call("get_body_speed"))
	_feet = _feet.move_toward(_target, speed * delta)
	if _feet.is_equal_approx(_target):
		stand(2.0 if _scripted else randf_range(PAUSE.x, PAUSE.y))


## Pan the room away from the fox and, once you've settled, it comes along.
func _follow_view(delta: float) -> void:
	if _scripted:
		return
	var view: Rect2 = _view.call()
	var moving := not is_equal_approx(view.position.x, _last_view_x)
	_last_view_x = view.position.x
	# Where it's going, not where it is, or it would turn back mid-stroll.
	var goal := _feet if _state == State.STAND else _target
	if moving or is_equal_approx(_clamped(goal).x, goal.x):
		_unseen = 0.0
		return
	_unseen += delta
	if _unseen < FOLLOW_WAIT:
		return
	_unseen = 0.0
	var half := _half_width()
	if _feet.x < view.position.x - half - FAR_AWAY:
		_feet.x = view.position.x - half
	elif _feet.x > view.end.x + half + FAR_AWAY:
		_feet.x = view.end.x + half
	# Just inside the view, and then a bit further so it isn't left at the very edge.
	var edge := _clamped(_feet)
	var inward := signf(view.get_center().x - _feet.x)
	_target = _clamped(edge + Vector2(inward * randf_range(40.0, 160.0), 0.0))
	_running = absf(_target.x - _feet.x) > RUN_FROM * _fox.scale.x
	_set_off()


## The nearest spot to `at` where the whole fox is on the floor and in view.
func _clamped(at: Vector2) -> Vector2:
	var near := NEAR_DRAWER_OPEN if _drawer_open else NEAR
	var y := clampf(at.y, clampf(HEAD_CLEAR + _height(), FAR, near), near)
	var view: Rect2 = _view.call()
	var paws := 55.0 * _fox.scale.x
	var left := maxf(view.position.x + _half_width(), _den.floor_left(y) + paws)
	var right := minf(view.end.x - _half_width(), _den.floor_right(y) - paws)
	return Vector2(clampf(at.x, left, maxf(left, right)), y)


func _height() -> float:
	return float(_fox.call("get_standing_size").y) * _fox.scale.y


func _half_width() -> float:
	return float(_fox.call("get_standing_size").x) * _fox.scale.x * 0.5


func _rect_at(feet: Vector2) -> Rect2:
	var half := _half_width()
	return Rect2(feet.x - half, feet.y - _height(), half * 2.0, _height())


## How much of the fox would be behind nearer finds, standing at `at`: 0 to 1.
func _cover(at: Vector2) -> float:
	var rect := _rect_at(at)
	var hidden := 0.0
	for find in _den.floor_finds():
		if float(find["floor"]) > at.y:
			hidden += rect.intersection(find["rect"]).get_area()
	return minf(1.0, hidden / rect.get_area())


## `at` if the fox would be seen there, or the nearest place it would be. Where it simply
## appears (the menu opening, coming home), so it needn't be somewhere it could walk to.
func _open_spot(at: Vector2) -> Vector2:
	var best := _clamped(at)
	var least := _cover(best)
	for step in range(0, 11):
		for x: float in [at.x - step * 40.0, at.x + step * 40.0]:
			for y: float in [at.y, lerpf(at.y, NEAR, 0.5), NEAR]:
				if least <= COVER_MAX:
					return best
				var spot := _clamped(Vector2(x, y))
				var cover := _cover(spot)
				if cover < least:
					best = spot
					least = cover
	return best


func _face(direction: float) -> void:
	if absf(direction) > 0.01:
		_facing = signf(direction)
	_fox.call("set_facing", _facing)


func _place() -> void:
	# Whole physical pixels: the launcher draws two to a design pixel.
	var at := (_feet * 2.0).round() * 0.5
	_fox.position = at - Vector2(0.0, float(_fox.call("get_feet_offset")) * _fox.scale.y)
	var contact: Vector2 = _fox.call("get_contact_shadow")
	_shadow.position = at + Vector2(contact.x * _facing * _fox.scale.x, 0.0)
	var width := contact.y * _fox.scale.x / float(SHADOW.get_width())
	_shadow.scale = Vector2(width, clampf(width, Den.SHADOW_HEIGHT_LIMITS.x, Den.SHADOW_HEIGHT_LIMITS.y))
	_shadow.modulate.a = _fox.modulate.a
	_sort_into_den()


## Draws the fox behind any find standing nearer the camera, and in front of the rest.
##
## The finds keep the order the player gave them (last dragged in front), so the fox takes
## one place in that order: just behind the furthest-back find that's nearer than it. Only
## finds it overlaps count, so changing place is never something you can see.
func _sort_into_den() -> void:
	var rect := _rect_at(_feet)
	var before: Node = null
	for find in _den.floor_finds():
		if float(find["floor"]) <= _feet.y or not rect.intersects(find["rect"]):
			continue
		var node: Node = find["node"]
		if before == null or node.get_index() < before.get_index():
			before = node
	var index := _fox.get_index()
	var to := _den.get_child_count() - 1
	if before != null:
		to = before.get_index() - (1 if index < before.get_index() else 0)
	if to != index:
		_den.move_child(_fox, to)
