extends RefCounted
class_name DenCatalog

## The den's find list and the pure logic over it — the single source of truth for
## what exists, what it's called and when it arrives.
##
## Data and static helpers only, deliberately free of autoloads and scene state, so
## anything can read it: the Den node that places finds, the journal that promises
## them, and the tools/ scripts that run outside a running game.

## Keep sorted by unlock_min — next_find() walks the list in order.
##
## unlock_min = focus minutes needed before a find comes home.
##
## mount is "floor" (the default, so it can be left off) or "wall". A floor find
## falls and settles under gravity; a wall find hangs where it's put. A wall find
## also needs a default_y, because there's no floor to land on — see Den.FLOOR_Y
## for where the floor ones come to rest.
##
## surface marks a find you can stand other finds on top of. Opt-in rather than
## derived from the art, because "has a flat top" isn't something a sprite knows:
## a rug is flat and 40px tall, so treating every find as a surface would leave a
## mug resting 40px up in the air on top of it instead of on the floor over it.
##
## surface_inset is how far below the art's top edge things stand on it, for a shelf drawn
## with its top showing. Things on a wall-mounted surface move with it (Den._carry_riders).
##
## edge_texture is a wall find's second view, drawn for the LEFT side wall (near edge on
## the left): a window hung in either corner shows it, mirrored on the right, and the front
## `texture` everywhere along the back wall. glass / edge_glass are the matching sky masks
## for DenWindow. See Den._apply_wall_view() and tools/window_import.py.
##
## edge_drawn_right says the edge view was drawn for the RIGHT wall instead: the lamps, whose
## wall plate is on the right. It's mirrored on the left.
##
## edge_surface is a shelf's surface_inset for its edge view, which climbs away into the
## corner: how far below the top of the picture things stand at the near end, and at the far
## one. tools/side_views_import.py measures it.
##
## flat marks a floor find that lies on the floor rather than standing on it: the rugs.
## It draws in its own band behind every standing find (Den.FLAT_Z) and casts no
## contact shadow, so a couch dragged onto a rug stands on it, whichever was handled
## last. Among flat finds, the last handled is still in front.
##
## texture may be "" for a find that's planned but has no sprite yet. It still
## counts toward the journal's progression, so the fox can promise it, but it can't
## be earned or put in the room until there's art — otherwise an invisible prop
## with a live hitbox ends up on the floor. Drop the sprite in, fill the path in
## here, and it arrives on the next launch with no other changes.
##
## --- Animated finds ----------------------------------------------------------
##
## A find with `anim` instead of `texture` is a folder of numbered frames rather than
## one image, and is built as an AnimatedProp rather than a ThrowableProp. `anim` is the
## find's folder name under assets/den_items/animated/, and `fps` its
## playback rate.
##
## Those frames are generated, not delivered: the artist's folders live outside the repo
## and tools/den_import.py crops and halves them into the tree. See its header — the
## half scale is a stopgap until the set is re-exported at den size, not a decision.
##
## --- Categories ---------------------------------------------------------------
##
## `category` is the drawer tab a find appears under, and must be one of CATEGORIES.
## It is left off for the comforts — the odds and ends that are not furniture, wall art
## or a plant — so the default is what the smallest group gets and everything else says
## so explicitly.
##
## The split is by what a thing IS rather than by how it is mounted, which is why the
## hanging plant is a plant and not wall art despite hanging on the wall. A player
## looking for a plant looks under plants.

const ITEMS := [
	{"id": "desk_plant", "name": "a little desk plant", "unlock_min": 0, "default_x": 135.0,
		"texture": "res://assets/den_items/plant.png", "category": "plant"},
	{"id": "lamp",      "name": "a lamp",            "unlock_min": 10,  "default_x": 215.0, "texture": "res://assets/den_items/lamp.png", "category": "furniture"},
	{"id": "rug",       "name": "a soft rug",        "unlock_min": 25, "default_x": 470.0, "texture": "res://assets/den_items/rug.png", "category": "furniture", "flat": true},
	{"id": "fern",      "name": "a potted fern",     "unlock_min": 46, "default_x": 700.0, "texture": "res://assets/den_items/fern.png", "category": "plant"},
	{"id": "mug",       "name": "a mug",             "unlock_min": 69,  "default_x": 800.0, "texture": "res://assets/den_items/mug.png"},
	{"id": "fireplace_brick", "name": "a brick fireplace", "unlock_min": 94, "default_x": 300.0,
		"anim": "fireplace/brick", "fps": 12.0, "surface": true, "category": "furniture"},
	{"id": "bookshelf", "name": "a bookshelf",       "unlock_min": 122, "default_x": 320.0, "texture": "res://assets/den_items/bookshelf.png",
		"surface": true, "category": "furniture"},
	{"id": "painting",  "name": "a little painting", "unlock_min": 151, "default_x": 330.0, "texture": "res://assets/den_items/painting.png",
		"mount": "wall", "default_y": 205.0, "category": "art"},
	{"id": "cushion",   "name": "a warm cushion",    "unlock_min": 182, "default_x": 545.0, "texture": "res://assets/den_items/pillow.png"},
	{"id": "blanket",   "name": "a cozy blanket",    "unlock_min": 215, "default_x": 615.0, "texture": "res://assets/den_items/blanket.png"},
	{"id": "clock",     "name": "a tiny clock",      "unlock_min": 249, "default_x": 830.0, "texture": "res://assets/den_items/clock.png",
		"mount": "wall", "default_y": 180.0, "category": "art"},
	{"id": "philodendron", "name": "a philodendron", "unlock_min": 284, "default_x": 720.0,
		"rig": "plant_06", "category": "plant"},
	{"id": "abstract_brush_strokes_painting", "name": "an abstract brush-stroke painting", "unlock_min": 321, "default_x": 200.0,
		"texture": "res://assets/den_items/static/paintings_small/abstract_brush_strokes_painting.png",
		"mount": "wall", "default_y": 150.0, "category": "art"},
	{"id": "blue_persian_rug", "name": "a blue Persian rug", "unlock_min": 359, "default_x": 180.0,
		"texture": "res://assets/den_items/static/rugs_large/blue_persian_rug.png",
		"category": "furniture", "flat": true},
	{"id": "cat_tree", "name": "a cat tree", "unlock_min": 399, "default_x": 420.0,
		"texture": "res://assets/den_items/static/finds_2026_12_09/cat_tree.png",
		"category": "furniture"},
	{"id": "abstract_black_and_white", "name": "a black-and-white abstract", "unlock_min": 439, "default_x": 310.0,
		"texture": "res://assets/den_items/static/paintings_small/abstract_black_and_white.png",
		"mount": "wall", "default_y": 190.0, "category": "art"},
	{"id": "mandala_rug_fringed_cream", "name": "a fringed mandala rug", "unlock_min": 480, "default_x": 413.0,
		"texture": "res://assets/den_items/static/rugs_mandala/mandala_rug_fringed_cream.png",
		"category": "furniture", "flat": true},
	{"id": "punk_burn_it_down_poster", "name": "a Burn It Down punk poster", "unlock_min": 523, "default_x": 310.0,
		"texture": "res://assets/den_items/static/posters/punk_burn_it_down_poster.png",
		"mount": "wall", "default_y": 150.0, "category": "poster"},
	{"id": "fluffy_white_cloud_rug", "name": "a fluffy cloud rug", "unlock_min": 567, "default_x": 317.0,
		"texture": "res://assets/den_items/static/rugs_large/fluffy_white_cloud_rug.png",
		"category": "furniture", "flat": true},
	{"id": "abstract_coastal_painting", "name": "an abstract coastal painting", "unlock_min": 611, "default_x": 420.0,
		"texture": "res://assets/den_items/static/paintings_small/abstract_coastal_painting.png",
		"mount": "wall", "default_y": 230.0, "category": "art"},
	{"id": "punk_mosh_pit_poster", "name": "a mosh pit punk poster", "unlock_min": 657, "default_x": 420.0,
		"texture": "res://assets/den_items/static/posters/punk_mosh_pit_poster.png",
		"mount": "wall", "default_y": 190.0, "category": "poster"},
	{"id": "monstera_deliciosa", "name": "a Monstera deliciosa", "unlock_min": 703, "default_x": 1530.0,
		"texture": "res://assets/den_items/static/plants_2026_12_22/monstera_deliciosa.png", "category": "plant"},
	{"id": "sash_window", "name": "a tall sash window", "unlock_min": 750, "default_x": 760.0,
		"texture": "res://assets/den_items/static/windows/sash_window.png", "edge_texture": "res://assets/den_items/static/windows/sash_window_edge.png",
		"icon": "res://assets/den_items/static/windows/sash_window_icon.png",
		"glass": "res://assets/den_items/static/windows/sash_window_glass.png", "edge_glass": "res://assets/den_items/static/windows/sash_window_edge_glass.png",
		"mount": "wall", "default_y": 290.0, "category": "furniture"},
	{"id": "antique_globe", "name": "an antique globe", "unlock_min": 799, "default_x": 200.0,
		"texture": "res://assets/den_items/static/finds_2026_12_09/antique_globe.png",
		"category": "comfort"},
	{"id": "classic_arched_window", "name": "a classic arched window", "unlock_min": 848, "default_x": 1250.0,
		"texture": "res://assets/den_items/static/windows_2026_12_22/classic_arched_window.png", "edge_texture": "res://assets/den_items/static/windows_2026_12_22/classic_arched_window_edge.png",
		"icon": "res://assets/den_items/static/windows_2026_12_22/classic_arched_window_icon.png",
		"glass": "res://assets/den_items/static/windows_2026_12_22/classic_arched_window_glass.png", "edge_glass": "res://assets/den_items/static/windows_2026_12_22/classic_arched_window_edge_glass.png",
		"mount": "wall", "default_y": 300.0, "category": "furniture"},
	{"id": "abstract_expressionist", "name": "an expressionist painting", "unlock_min": 897, "default_x": 530.0,
		"texture": "res://assets/den_items/static/paintings_small/abstract_expressionist.png",
		"mount": "wall", "default_y": 150.0, "category": "art"},
	{"id": "fox_rug", "name": "a fox rug", "unlock_min": 948, "default_x": 1160.0,
		"texture": "res://assets/den_items/static/rugs/fox_rug.png",
		"category": "furniture", "flat": true},
	{"id": "kilim_stripes_rug", "name": "a striped kilim rug", "unlock_min": 1000, "default_x": 620.0,
		"texture": "res://assets/den_items/static/rugs_2026_12_25/kilim_stripes_rug.png",
		"category": "furniture", "flat": true},
	{"id": "warm_lotus_mandala_tapestry", "name": "a lotus mandala tapestry", "unlock_min": 1052, "default_x": 330.0,
		"texture": "res://assets/den_items/static/tapestries/warm_lotus_mandala_tapestry.png",
		"mount": "wall", "default_y": 190.0, "category": "art"},
	{"id": "zz_plant", "name": "a ZZ plant", "unlock_min": 1105, "default_x": 620.0,
		"texture": "res://assets/den_items/static/plants_2026_12_25/zz_plant.png",
		"category": "plant"},
	{"id": "cosy_armchair", "name": "a cosy armchair", "unlock_min": 1158, "default_x": 530.0,
		"texture": "res://assets/den_items/static/finds_2026_12_09/cosy_armchair.png",
		"category": "furniture"},
	{"id": "fireplace_stone", "name": "a stone fireplace", "unlock_min": 1213, "default_x": 420.0,
		"anim": "fireplace/stone", "fps": 12.0, "surface": true, "category": "furniture"},
	{"id": "fireplace_gothic", "name": "a gothic fireplace", "unlock_min": 1268, "default_x": 780.0,
		"anim": "fireplace/gothic", "fps": 12.0, "surface": true, "category": "furniture"},
	{"id": "abstract_flowing_lines", "name": "a painting of flowing lines", "unlock_min": 1324, "default_x": 640.0,
		"texture": "res://assets/den_items/static/paintings_small/abstract_flowing_lines.png",
		"mount": "wall", "default_y": 190.0, "category": "art"},
	{"id": "porthole_window", "name": "a wooden porthole window", "unlock_min": 1380, "default_x": 720.0,
		"texture": "res://assets/den_items/static/windows_2026_12_22/porthole_window.png", "edge_texture": "res://assets/den_items/static/windows_2026_12_22/porthole_window_edge.png",
		"icon": "res://assets/den_items/static/windows_2026_12_22/porthole_window_icon.png", "glass": "res://assets/den_items/static/windows_2026_12_22/porthole_window_glass.png", "edge_glass": "res://assets/den_items/static/windows_2026_12_22/porthole_window_edge_glass.png",
		"mount": "wall", "default_y": 260.0, "category": "furniture"},
	{"id": "hanging_pothos", "name": "a hanging pothos", "unlock_min": 1437, "default_x": 200.0,
		"texture": "res://assets/den_items/static/plants_2026_12_25/hanging_pothos.png",
		"mount": "wall", "default_y": 190.0, "category": "plant"},
	{"id": "abstract_puzzle_forms", "name": "an abstract puzzle painting", "unlock_min": 1495, "default_x": 750.0,
		"texture": "res://assets/den_items/static/paintings_small/abstract_puzzle_forms.png",
		"mount": "wall", "default_y": 230.0, "category": "art"},
	{"id": "mandala_rug_fringed_woven", "name": "a woven mandala rug", "unlock_min": 1554, "default_x": 550.0,
		"texture": "res://assets/den_items/static/rugs_mandala/mandala_rug_fringed_woven.png",
		"category": "furniture", "flat": true},
	{"id": "abstract_shapes", "name": "an abstract shapes painting", "unlock_min": 1613, "default_x": 860.0,
		"texture": "res://assets/den_items/static/paintings_small/abstract_shapes.png",
		"mount": "wall", "default_y": 150.0, "category": "art"},
	{"id": "celestial_moon_stars_rug", "name": "a moon and stars rug", "unlock_min": 1673, "default_x": 320.0,
		"texture": "res://assets/den_items/static/rugs/celestial_moon_stars_rug.png",
		"category": "furniture", "flat": true},
	{"id": "lantern_wall_lamp", "name": "a lantern wall lamp", "unlock_min": 1733, "default_x": 600.0,
		"texture": "res://assets/den_items/static/wall_2026_12_25/lantern_wall_lamp_front.png", "edge_texture": "res://assets/den_items/static/wall_2026_12_25/lantern_wall_lamp.png", "edge_drawn_right": true,
		"mount": "wall", "default_y": 210.0, "category": "furniture"},
	{"id": "barrel_cactus", "name": "a flowering cactus", "unlock_min": 1794, "default_x": 560.0,
		"texture": "res://assets/den_items/static/plants/barrel_cactus.png", "category": "plant"},
	{"id": "abstract_textured_board", "name": "a textured abstract board", "unlock_min": 1855, "default_x": 200.0,
		"texture": "res://assets/den_items/static/paintings_small/abstract_textured_board.png",
		"mount": "wall", "default_y": 190.0, "category": "art"},
	{"id": "fireplace_modern", "name": "a modern fireplace", "unlock_min": 1918, "default_x": 540.0,
		"anim": "fireplace/modern", "fps": 12.0, "surface": true, "category": "furniture"},
	{"id": "cosy_bookshelf", "name": "a cosy bookshelf", "unlock_min": 1980, "default_x": 640.0,
		"texture": "res://assets/den_items/static/finds_2026_12_09/cosy_bookshelf.png",
		"category": "furniture"},
	{"id": "abstract_watercolour", "name": "an abstract watercolour", "unlock_min": 2044, "default_x": 310.0,
		"texture": "res://assets/den_items/static/paintings_small/abstract_watercolour.png",
		"mount": "wall", "default_y": 230.0, "category": "art"},
	{"id": "cream_botanical_rug", "name": "a cream botanical rug", "unlock_min": 2107, "default_x": 900.0,
		"texture": "res://assets/den_items/static/rugs_2026_12_25/cream_botanical_rug.png",
		"category": "furniture", "flat": true},
	{"id": "candle_tray", "name": "a candle tray", "unlock_min": 2172, "default_x": 310.0,
		"texture": "res://assets/den_items/static/finds_2026_12_09/candle_tray.png",
		"category": "comfort"},
	{"id": "cottage_couch", "name": "a grey material couch", "unlock_min": 2237, "default_x": 520.0,
		"texture": "res://assets/den_items/static/couches/gray_material_couch.png",
		"category": "furniture"},
	{"id": "peace_lily", "name": "a peace lily", "unlock_min": 2302, "default_x": 1120.0,
		"texture": "res://assets/den_items/static/plants_2026_12_25/peace_lily.png",
		"category": "plant"},
	{"id": "abstract_paint_splatter", "name": "a paint splatter painting", "unlock_min": 2368, "default_x": 420.0,
		"texture": "res://assets/den_items/static/paintings_small/abstract_paint_splatter.png",
		"mount": "wall", "default_y": 150.0, "category": "art"},
	{"id": "modern_black_and_white_splattered_rug", "name": "a black and white splatter rug", "unlock_min": 2435, "default_x": 454.0,
		"texture": "res://assets/den_items/static/rugs_large/modern_black_and_white_splattered_rug.png",
		"category": "furniture", "flat": true},
	{"id": "pop_art_vibrant_woman_painting", "name": "a vibrant pop-art portrait", "unlock_min": 2502, "default_x": 640.0,
		"texture": "res://assets/den_items/static/paintings_large/pop_art_vibrant_woman_painting.png",
		"mount": "wall", "default_y": 230.0, "category": "art"},
	{"id": "punk_punk_poster", "name": "a punk poster", "unlock_min": 2570, "default_x": 530.0,
		"texture": "res://assets/den_items/static/posters/punk_punk_poster.png",
		"mount": "wall", "default_y": 230.0, "category": "poster"},
	{"id": "granny_couch", "name": "a granny couch", "unlock_min": 2638, "default_x": 970.0,
		"texture": "res://assets/den_items/static/couches/granny_couch.png",
		"category": "furniture"},
	{"id": "bohemian_dot_art", "name": "a bohemian dot painting", "unlock_min": 2706, "default_x": 530.0,
		"texture": "res://assets/den_items/static/paintings_small/bohemian_dot_art.png",
		"mount": "wall", "default_y": 190.0, "category": "art"},
	{"id": "gothic_dormer_window", "name": "a gothic dormer window", "unlock_min": 2776, "default_x": 1020.0,
		"texture": "res://assets/den_items/static/windows_2026_12_22/gothic_dormer_window.png", "edge_texture": "res://assets/den_items/static/windows_2026_12_22/gothic_dormer_window_edge.png",
		"icon": "res://assets/den_items/static/windows_2026_12_22/gothic_dormer_window_icon.png", "glass": "res://assets/den_items/static/windows_2026_12_22/gothic_dormer_window_glass.png", "edge_glass": "res://assets/den_items/static/windows_2026_12_22/gothic_dormer_window_edge_glass.png",
		"mount": "wall", "default_y": 270.0, "category": "furniture"},
	{"id": "boston_fern", "name": "a Boston fern", "unlock_min": 2845, "default_x": 1180.0,
		"texture": "res://assets/den_items/static/plants_2026_12_22/boston_fern.png", "category": "plant"},
	{"id": "classic_warm_braided_rug", "name": "a braided rug", "unlock_min": 2915, "default_x": 640.0,
		"texture": "res://assets/den_items/static/rugs/classic_warm_braided_rug.png",
		"category": "furniture", "flat": true},
	{"id": "bohemian_painting", "name": "a bohemian painting", "unlock_min": 2986, "default_x": 640.0,
		"texture": "res://assets/den_items/static/paintings_small/bohemian_painting.png",
		"mount": "wall", "default_y": 230.0, "category": "art"},
	{"id": "floor_lamp", "name": "a floor lamp", "unlock_min": 3057, "default_x": 750.0,
		"texture": "res://assets/den_items/static/finds_2026_12_09/floor_lamp.png",
		"category": "furniture"},
	{"id": "plank_shelf", "name": "a plank shelf", "unlock_min": 3129, "default_x": 1240.0,
		"texture": "res://assets/den_items/static/wall_2026_12_25/plank_shelf.png", "edge_texture": "res://assets/den_items/static/wall_2026_12_25/plank_shelf_edge.png", "edge_surface": Vector2(12.5, 1.5),
		"mount": "wall", "default_y": 180.0, "surface": true, "surface_inset": 2, "category": "furniture"},
	{"id": "mandala_rug_hide", "name": "a mandala hide rug", "unlock_min": 3201, "default_x": 687.0,
		"texture": "res://assets/den_items/static/rugs_mandala/mandala_rug_hide.png",
		"category": "furniture", "flat": true},
	{"id": "snake_plant", "name": "a snake plant", "unlock_min": 3273, "default_x": 980.0,
		"rig": "snake_plant", "category": "plant"},
	{"id": "round_window", "name": "a round window", "unlock_min": 3346, "default_x": 1480.0,
		"texture": "res://assets/den_items/static/windows/round_window.png", "edge_texture": "res://assets/den_items/static/windows/round_window_edge.png",
		"icon": "res://assets/den_items/static/windows/round_window_icon.png",
		"glass": "res://assets/den_items/static/windows/round_window_glass.png", "edge_glass": "res://assets/den_items/static/windows/round_window_edge_glass.png",
		"mount": "wall", "default_y": 180.0, "category": "furniture"},
	{"id": "african_abstract_painting", "name": "an African abstract painting", "unlock_min": 3419, "default_x": 750.0,
		"texture": "res://assets/den_items/static/paintings_large/african_abstract_painting.png",
		"mount": "wall", "default_y": 150.0, "category": "art"},
	{"id": "moroccan_diamond_rug", "name": "a Moroccan diamond rug", "unlock_min": 3493, "default_x": 1180.0,
		"texture": "res://assets/den_items/static/rugs_2026_12_25/moroccan_diamond_rug.png",
		"category": "furniture", "flat": true},
	{"id": "punk_poster_death_ray", "name": "a Death Ray punk poster", "unlock_min": 3568, "default_x": 640.0,
		"texture": "res://assets/den_items/static/posters/punk_poster_death_ray.png",
		"mount": "wall", "default_y": 150.0, "category": "poster"},
	{"id": "modern_window", "name": "a modern black-framed window", "unlock_min": 3642, "default_x": 980.0,
		"texture": "res://assets/den_items/static/windows_2026_12_22/modern_window.png", "edge_texture": "res://assets/den_items/static/windows_2026_12_22/modern_window_edge.png",
		"icon": "res://assets/den_items/static/windows_2026_12_22/modern_window_icon.png",
		"glass": "res://assets/den_items/static/windows_2026_12_22/modern_window_glass.png", "edge_glass": "res://assets/den_items/static/windows_2026_12_22/modern_window_edge_glass.png",
		"mount": "wall", "default_y": 300.0, "category": "furniture"},
	{"id": "couple_painting", "name": "a painting of a couple", "unlock_min": 3718, "default_x": 860.0,
		"texture": "res://assets/den_items/static/paintings_large/couple_painting.png",
		"mount": "wall", "default_y": 190.0, "category": "art"},
	{"id": "rubber_plant", "name": "a rubber plant", "unlock_min": 3793, "default_x": 1380.0,
		"texture": "res://assets/den_items/static/plants_2026_12_25/rubber_plant.png",
		"category": "plant"},
	{"id": "fireplace_darkwood", "name": "a dark wood fireplace", "unlock_min": 3869, "default_x": 660.0,
		"anim": "fireplace/darkwood", "fps": 12.0, "surface": true, "category": "furniture"},
	{"id": "record_player", "name": "a record player", "unlock_min": 3946, "default_x": 530.0,
		"texture": "res://assets/den_items/static/finds_2026_12_09/record_player.png",
		"category": "comfort"},
	{"id": "coffin_couch", "name": "a coffin couch", "unlock_min": 4023, "default_x": 1100.0,
		"texture": "res://assets/den_items/static/couches/coffin_couch.png",
		"category": "furniture"},
	{"id": "egyptian_painting", "name": "an Egyptian painting", "unlock_min": 4100, "default_x": 200.0,
		"texture": "res://assets/den_items/static/paintings_large/egyptian_painting.png",
		"mount": "wall", "default_y": 230.0, "category": "art"},
	{"id": "triangle_dormer_window", "name": "a triangular attic window", "unlock_min": 4178, "default_x": 1340.0,
		"texture": "res://assets/den_items/static/windows_2026_12_22/triangle_dormer_window.png", "edge_texture": "res://assets/den_items/static/windows_2026_12_22/triangle_dormer_window_edge.png",
		"icon": "res://assets/den_items/static/windows_2026_12_22/triangle_dormer_window_icon.png", "glass": "res://assets/den_items/static/windows_2026_12_22/triangle_dormer_window_glass.png", "edge_glass": "res://assets/den_items/static/windows_2026_12_22/triangle_dormer_window_edge_glass.png",
		"mount": "wall", "default_y": 240.0, "category": "furniture"},
	{"id": "fireplace_stove", "name": "a wood-burning stove", "unlock_min": 4256, "default_x": 300.0,
		"anim": "fireplace/stove", "fps": 12.0, "surface": true, "category": "furniture"},
	{"id": "farmlife_painting", "name": "a farm-life painting", "unlock_min": 4335, "default_x": 310.0,
		"texture": "res://assets/den_items/static/paintings_large/farmlife_painting.png",
		"mount": "wall", "default_y": 150.0, "category": "art"},
	{"id": "lavender_pot", "name": "a lavender pot", "unlock_min": 4414, "default_x": 310.0,
		"texture": "res://assets/den_items/static/plants_2026_12_25/lavender_pot.png",
		"category": "plant"},
	{"id": "fox_bed", "name": "a fox bed", "unlock_min": 4493, "default_x": 860.0,
		"texture": "res://assets/den_items/static/finds_2026_12_09/fox_bed.png",
		"category": "furniture"},
	{"id": "moon_wall_lamp", "name": "a moon wall lamp", "unlock_min": 4573, "default_x": 940.0,
		"texture": "res://assets/den_items/static/wall_2026_12_25/moon_wall_lamp_front.png", "edge_texture": "res://assets/den_items/static/wall_2026_12_25/moon_wall_lamp.png", "edge_drawn_right": true,
		"mount": "wall", "default_y": 200.0, "category": "furniture"},
	{"id": "minimalistic_painting_abstract", "name": "a minimalist abstract", "unlock_min": 4653, "default_x": 420.0,
		"texture": "res://assets/den_items/static/paintings_large/minimalistic_painting_abstract.png",
		"mount": "wall", "default_y": 190.0, "category": "art"},
	{"id": "modern_rug", "name": "a brushstroke rug", "unlock_min": 4734, "default_x": 591.0,
		"texture": "res://assets/den_items/static/rugs_large/modern_rug.png",
		"category": "furniture", "flat": true},
	{"id": "modern_minimalist_woven_rug", "name": "a woven checked rug", "unlock_min": 4815, "default_x": 760.0,
		"texture": "res://assets/den_items/static/rugs/modern_minimalist_woven_rug.png",
		"category": "furniture", "flat": true},
	{"id": "snake_plant_laurentii", "name": "a Laurentii snake plant", "unlock_min": 4896, "default_x": 980.0,
		"texture": "res://assets/den_items/static/plants_2026_12_22/snake_plant_laurentii.png", "category": "plant"},
	{"id": "punk_poster_sledge_hammer", "name": "a Sledgehammer punk poster", "unlock_min": 4978, "default_x": 750.0,
		"texture": "res://assets/den_items/static/posters/punk_poster_sledge_hammer.png",
		"mount": "wall", "default_y": 190.0, "category": "poster"},
	{"id": "dreamcatcher_feathers_mandala_tapestry", "name": "a dreamcatcher tapestry", "unlock_min": 5060, "default_x": 860.0,
		"texture": "res://assets/den_items/static/tapestries/dreamcatcher_feathers_mandala_tapestry.png",
		"mount": "wall", "default_y": 180.0, "category": "art"},
	{"id": "fireplace_industrial", "name": "an industrial fireplace", "unlock_min": 5143, "default_x": 420.0,
		"anim": "fireplace/industrial", "fps": 12.0, "surface": true, "category": "furniture"},
	{"id": "minimalistic_painting_bird", "name": "a minimalist bird painting", "unlock_min": 5226, "default_x": 530.0,
		"texture": "res://assets/den_items/static/paintings_large/minimalistic_painting_bird.png",
		"mount": "wall", "default_y": 230.0, "category": "art"},
	{"id": "plum_moth_rug", "name": "a plum moth rug", "unlock_min": 5309, "default_x": 1420.0,
		"texture": "res://assets/den_items/static/rugs_2026_12_25/plum_moth_rug.png",
		"category": "furniture", "flat": true},
	{"id": "fireplace_concrete", "name": "a concrete fireplace", "unlock_min": 5393, "default_x": 540.0,
		"anim": "fireplace/concrete", "fps": 12.0, "surface": true, "category": "furniture"},
	{"id": "bird_of_paradise", "name": "a bird of paradise", "unlock_min": 5477, "default_x": 1720.0,
		"texture": "res://assets/den_items/static/plants_2026_12_25/bird_of_paradise.png",
		"category": "plant"},
	{"id": "minimalistic_painting_botanical", "name": "a minimalist botanical painting", "unlock_min": 5561, "default_x": 640.0,
		"texture": "res://assets/den_items/static/paintings_large/minimalistic_painting_botanical.png",
		"mount": "wall", "default_y": 150.0, "category": "art"},
	{"id": "tea_table", "name": "a tea table", "unlock_min": 5646, "default_x": 750.0,
		"texture": "res://assets/den_items/static/finds_2026_12_09/tea_table.png",
		"category": "furniture"},
	{"id": "shoji_window", "name": "a shoji window", "unlock_min": 5731, "default_x": 880.0,
		"texture": "res://assets/den_items/static/windows_2026_12_22/shoji_window.png", "edge_texture": "res://assets/den_items/static/windows_2026_12_22/shoji_window_edge.png",
		"icon": "res://assets/den_items/static/windows_2026_12_22/shoji_window_icon.png", "glass": "res://assets/den_items/static/windows_2026_12_22/shoji_window_glass.png", "edge_glass": "res://assets/den_items/static/windows_2026_12_22/shoji_window_edge_glass.png",
		"mount": "wall", "default_y": 275.0, "category": "furniture"},
	{"id": "minimalistic_painting_fox_01", "name": "a minimalist fox painting", "unlock_min": 5817, "default_x": 750.0,
		"texture": "res://assets/den_items/static/paintings_large/minimalistic_painting_fox_01.png",
		"mount": "wall", "default_y": 190.0, "category": "art"},
	{"id": "industrial_couch", "name": "a grey modern couch", "unlock_min": 5903, "default_x": 760.0,
		"texture": "res://assets/den_items/static/couches/gray_modern_couch.png",
		"category": "furniture"},
	{"id": "pendulum_clock", "name": "a pendulum clock", "unlock_min": 5989, "default_x": 420.0,
		"texture": "res://assets/den_items/static/finds_2026_12_09/pendulum_clock.png",
		"mount": "wall", "default_y": 150.0, "category": "comfort"},
	{"id": "green_spirit_couch", "name": "a green spirit couch", "unlock_min": 6076, "default_x": 1400.0,
		"texture": "res://assets/den_items/static/couches/green_spirit_couch.png",
		"category": "furniture"},
	{"id": "fiddle_plant", "name": "a fiddle-leaf fig", "unlock_min": 6163, "default_x": 900.0,
		"anim": "fiddle_plant", "fps": 8.0, "category": "plant"},
	{"id": "fireplace_victorian", "name": "a victorian fireplace", "unlock_min": 6250, "default_x": 780.0,
		"anim": "fireplace/victorian", "fps": 12.0, "surface": true, "category": "furniture"},
	{"id": "minimalistic_painting_fox_02", "name": "another minimalist fox painting", "unlock_min": 6338, "default_x": 860.0,
		"texture": "res://assets/den_items/static/paintings_large/minimalistic_painting_fox_02.png",
		"mount": "wall", "default_y": 230.0, "category": "art"},
	{"id": "bay_window_seat", "name": "a bay window seat", "unlock_min": 6426, "default_x": 1100.0,
		"texture": "res://assets/den_items/static/windows_2026_12_22/bay_window_seat.png", "edge_texture": "res://assets/den_items/static/windows_2026_12_22/bay_window_seat_edge.png",
		"icon": "res://assets/den_items/static/windows_2026_12_22/bay_window_seat_icon.png",
		"glass": "res://assets/den_items/static/windows_2026_12_22/bay_window_seat_glass.png", "edge_glass": "res://assets/den_items/static/windows_2026_12_22/bay_window_seat_edge_glass.png",
		"mount": "wall", "default_y": 300.0, "category": "furniture"},
	{"id": "punk_riot_grrrl_poster", "name": "a Riot Grrrl punk poster", "unlock_min": 6514, "default_x": 860.0,
		"texture": "res://assets/den_items/static/posters/punk_riot_grrrl_poster.png",
		"mount": "wall", "default_y": 230.0, "category": "poster"},
	{"id": "scalloped_shelf", "name": "a scalloped shelf", "unlock_min": 6603, "default_x": 800.0,
		"texture": "res://assets/den_items/static/wall_2026_12_25/scalloped_shelf.png", "edge_texture": "res://assets/den_items/static/wall_2026_12_25/scalloped_shelf_edge.png", "edge_surface": Vector2(12.5, 1.5),
		"mount": "wall", "default_y": 180.0, "surface": true, "surface_inset": 2, "category": "furniture"},
	{"id": "minimalistic_painting_geometric_face", "name": "a minimalist geometric face", "unlock_min": 6692, "default_x": 200.0,
		"texture": "res://assets/den_items/static/paintings_large/minimalistic_painting_geometric_face.png",
		"mount": "wall", "default_y": 150.0, "category": "art"},
	{"id": "arched_window", "name": "an arched window", "unlock_min": 6781, "default_x": 1120.0,
		"texture": "res://assets/den_items/static/windows/arched_window.png", "edge_texture": "res://assets/den_items/static/windows/arched_window_edge.png",
		"icon": "res://assets/den_items/static/windows/arched_window_icon.png",
		"glass": "res://assets/den_items/static/windows/arched_window_glass.png", "edge_glass": "res://assets/den_items/static/windows/arched_window_edge_glass.png",
		"mount": "wall", "default_y": 270.0, "category": "furniture"},
	{"id": "hanging_plant", "name": "a hanging plant", "unlock_min": 6871, "default_x": 620.0,
		"anim": "hanging_plant", "fps": 8.0, "mount": "wall", "default_y": 196.0, "category": "plant"},
	{"id": "planter_window", "name": "a window with a flower box", "unlock_min": 6961, "default_x": 1400.0,
		"texture": "res://assets/den_items/static/windows_2026_12_22/planter_window.png", "edge_texture": "res://assets/den_items/static/windows_2026_12_22/planter_window_edge.png",
		"icon": "res://assets/den_items/static/windows_2026_12_22/planter_window_icon.png",
		"glass": "res://assets/den_items/static/windows_2026_12_22/planter_window_glass.png", "edge_glass": "res://assets/den_items/static/windows_2026_12_22/planter_window_edge_glass.png",
		"mount": "wall", "default_y": 300.0, "category": "furniture"},
	{"id": "minimalistic_painting_geometric_interplay", "name": "a minimalist geometric painting", "unlock_min": 7051, "default_x": 310.0,
		"texture": "res://assets/den_items/static/paintings_large/minimalistic_painting_geometric_interplay.png",
		"mount": "wall", "default_y": 190.0, "category": "art"},
	{"id": "sage_checker_rug", "name": "a sage checked rug", "unlock_min": 7142, "default_x": 760.0,
		"texture": "res://assets/den_items/static/rugs_2026_12_25/sage_checker_rug.png",
		"category": "furniture", "flat": true},
	{"id": "mandala_rug_oval", "name": "an oval mandala rug", "unlock_min": 7233, "default_x": 824.0,
		"texture": "res://assets/den_items/static/rugs_mandala/mandala_rug_oval.png",
		"category": "furniture", "flat": true},
	{"id": "minimalistic_painting_hand", "name": "a minimalist hand painting", "unlock_min": 7325, "default_x": 420.0,
		"texture": "res://assets/den_items/static/paintings_large/minimalistic_painting_hand.png",
		"mount": "wall", "default_y": 230.0, "category": "art"},
	{"id": "toy_chest", "name": "a toy chest", "unlock_min": 7416, "default_x": 860.0,
		"texture": "res://assets/den_items/static/finds_2026_12_09/toy_chest.png",
		"category": "furniture"},
	{"id": "chinese_money_plant", "name": "a Chinese money plant", "unlock_min": 7508, "default_x": 820.0,
		"texture": "res://assets/den_items/static/plants_2026_12_25/chinese_money_plant.png",
		"category": "plant"},
	{"id": "dark_academia_gothic_rug", "name": "a gothic rug", "unlock_min": 7601, "default_x": 900.0,
		"texture": "res://assets/den_items/static/rugs/dark_academia_gothic_rug.png",
		"category": "furniture", "flat": true},
	{"id": "minimalistic_painting_landscape", "name": "a minimalist landscape", "unlock_min": 7693, "default_x": 530.0,
		"texture": "res://assets/den_items/static/paintings_large/minimalistic_painting_landscape.png",
		"mount": "wall", "default_y": 150.0, "category": "art"},
	{"id": "victorian_sash_window", "name": "a Victorian sash window", "unlock_min": 7786, "default_x": 1160.0,
		"texture": "res://assets/den_items/static/windows_2026_12_22/victorian_sash_window.png", "edge_texture": "res://assets/den_items/static/windows_2026_12_22/victorian_sash_window_edge.png",
		"icon": "res://assets/den_items/static/windows_2026_12_22/victorian_sash_window_icon.png", "glass": "res://assets/den_items/static/windows_2026_12_22/victorian_sash_window_glass.png", "edge_glass": "res://assets/den_items/static/windows_2026_12_22/victorian_sash_window_edge_glass.png",
		"mount": "wall", "default_y": 290.0, "category": "furniture"},
	{"id": "punk_skull_poster_skull_krusher", "name": "a Skull Krusher punk poster", "unlock_min": 7880, "default_x": 200.0,
		"texture": "res://assets/den_items/static/posters/punk_skull_poster_skull_krusher.png",
		"mount": "wall", "default_y": 150.0, "category": "poster"},
	{"id": "minimalistic_painting_pair", "name": "a minimalist painting of a pair", "unlock_min": 7973, "default_x": 640.0,
		"texture": "res://assets/den_items/static/paintings_large/minimalistic_painting_pair.png",
		"mount": "wall", "default_y": 190.0, "category": "art"},
	{"id": "fiddle_leaf_fig", "name": "a fiddle-leaf fig in a cream pot", "unlock_min": 8067, "default_x": 1640.0,
		"anim": "fiddle_leaf_fig", "fps": 10.0, "category": "plant"},
	{"id": "fireplace_marble", "name": "a marble fireplace", "unlock_min": 8162, "default_x": 660.0,
		"anim": "fireplace/marble", "fps": 12.0, "surface": true, "category": "furniture"},
	{"id": "wool_basket", "name": "a basket of colourful wool", "unlock_min": 8256, "default_x": 650.0,
		"texture": "res://assets/den_items/wool/empty-wool-basket.png", "category": "comfort", "wool_basket": true,
		"icon": "res://assets/den_items/wool/icon.png"},
	{"id": "tulip_wall_lamp", "name": "a tulip wall lamp", "unlock_min": 8351, "default_x": 1440.0,
		"texture": "res://assets/den_items/static/wall_2026_12_25/tulip_wall_lamp_front.png", "edge_texture": "res://assets/den_items/static/wall_2026_12_25/tulip_wall_lamp.png", "edge_drawn_right": true,
		"mount": "wall", "default_y": 200.0, "category": "furniture"},
	{"id": "minimalistic_painting_pottery", "name": "a minimalist pottery painting", "unlock_min": 8446, "default_x": 750.0,
		"texture": "res://assets/den_items/static/paintings_large/minimalistic_painting_pottery.png",
		"mount": "wall", "default_y": 230.0, "category": "art"},
	{"id": "stained_glass_window", "name": "a stained glass window", "unlock_min": 8542, "default_x": 700.0,
		"texture": "res://assets/den_items/static/windows_2026_12_22/stained_glass_window.png", "edge_texture": "res://assets/den_items/static/windows_2026_12_22/stained_glass_window_edge.png",
		"icon": "res://assets/den_items/static/windows_2026_12_22/stained_glass_window_icon.png",
		"panes": "res://assets/den_items/static/windows_2026_12_22/stained_glass_window_panes.png", "edge_panes": "res://assets/den_items/static/windows_2026_12_22/stained_glass_window_edge_panes.png",
		"mount": "wall", "default_y": 300.0, "category": "furniture"},
	{"id": "pastel_splattered_rug", "name": "a pastel splatter rug", "unlock_min": 8638, "default_x": 728.0,
		"texture": "res://assets/den_items/static/rugs_large/pastel_splattered_rug.png",
		"category": "furniture", "flat": true},
	{"id": "minimalistic_painting_profile", "name": "a minimalist profile painting", "unlock_min": 8734, "default_x": 860.0,
		"texture": "res://assets/den_items/static/paintings_large/minimalistic_painting_profile.png",
		"mount": "wall", "default_y": 150.0, "category": "art"},
	{"id": "sunflower_pot", "name": "a sunflower pot", "unlock_min": 8830, "default_x": 640.0,
		"texture": "res://assets/den_items/static/plants_2026_12_25/sunflower_pot.png",
		"category": "plant"},
	{"id": "round_jute_rug", "name": "a round jute rug", "unlock_min": 8927, "default_x": 1040.0,
		"texture": "res://assets/den_items/static/rugs_2026_12_25/round_jute_rug.png",
		"category": "furniture", "flat": true},
	{"id": "mandala_rug_round_braided", "name": "a round braided mandala rug", "unlock_min": 9024, "default_x": 961.0,
		"texture": "res://assets/den_items/static/rugs_mandala/mandala_rug_round_braided.png",
		"category": "furniture", "flat": true},
	{"id": "dark_boho_moth_crystal_mandala_tapestry", "name": "a moth and crystal tapestry", "unlock_min": 9121, "default_x": 540.0,
		"texture": "res://assets/den_items/static/tapestries/dark_boho_moth_crystal_mandala_tapestry.png",
		"mount": "wall", "default_y": 200.0, "category": "art"},
	{"id": "persian_rug_green_02", "name": "a sage Persian rug", "unlock_min": 9219, "default_x": 865.0,
		"texture": "res://assets/den_items/static/rugs_large/persian_rug_green_02.png",
		"category": "furniture", "flat": true},
	{"id": "upright_piano", "name": "an upright piano", "unlock_min": 9317, "default_x": 200.0,
		"texture": "res://assets/den_items/static/finds_2026_12_09/upright_piano.png",
		"category": "furniture"},
	{"id": "olive_tree", "name": "a little olive tree", "unlock_min": 9415, "default_x": 1560.0,
		"texture": "res://assets/den_items/static/plants_2026_12_25/olive_tree.png",
		"category": "plant"},
	{"id": "the_spikes_poster", "name": "a poster for The Spikes", "unlock_min": 9514, "default_x": 310.0,
		"texture": "res://assets/den_items/static/posters/the_spikes_poster.png",
		"mount": "wall", "default_y": 190.0, "category": "poster"},
	{"id": "minimalistic_painting_rock_pile", "name": "a minimalist rock pile painting", "unlock_min": 9612, "default_x": 200.0,
		"texture": "res://assets/den_items/static/paintings_large/minimalistic_painting_rock_pile.png",
		"mount": "wall", "default_y": 190.0, "category": "art"},
	{"id": "walnut_shelf", "name": "a walnut shelf", "unlock_min": 9712, "default_x": 1080.0,
		"texture": "res://assets/den_items/static/wall_2026_12_25/walnut_shelf.png", "edge_texture": "res://assets/den_items/static/wall_2026_12_25/walnut_shelf_edge.png", "edge_surface": Vector2(15.0, 1.5),
		"mount": "wall", "default_y": 180.0, "surface": true, "surface_inset": 5, "category": "furniture"},
	{"id": "minimalistic_painting_cat", "name": "a minimalist cat painting", "unlock_min": 9811, "default_x": 310.0,
		"texture": "res://assets/den_items/static/paintings_large/minimalistic_painting_cat.png",
		"mount": "wall", "default_y": 230.0, "category": "art"},
	{"id": "mandala_rug_runner", "name": "a mandala runner", "unlock_min": 9911, "default_x": 1098.0,
		"texture": "res://assets/den_items/static/rugs_mandala/mandala_rug_runner.png",
		"category": "furniture", "flat": true},
	{"id": "persian_rug_green", "name": "a green Persian rug", "unlock_min": 10011, "default_x": 1002.0,
		"texture": "res://assets/den_items/static/rugs_large/persian_rug_green.png",
		"category": "furniture", "flat": true},
	{"id": "aloe", "name": "an aloe in a blue bowl", "unlock_min": 10111, "default_x": 1240.0,
		"rig": "aloe", "category": "plant"},
	{"id": "minimalistic_painting_posed_profile", "name": "a minimalist posed profile", "unlock_min": 10211, "default_x": 420.0,
		"texture": "res://assets/den_items/static/paintings_large/minimalistic_painting_posed_profile.png",
		"mount": "wall", "default_y": 150.0, "category": "art"},
	{"id": "cream_floral_rug", "name": "a cream floral rug", "unlock_min": 10312, "default_x": 1300.0,
		"texture": "res://assets/den_items/static/rugs_2026_12_25/cream_floral_rug.png",
		"category": "furniture", "flat": true},
	{"id": "mandala_rug_rust", "name": "a rust mandala rug", "unlock_min": 10413, "default_x": 235.0,
		"texture": "res://assets/den_items/static/rugs_mandala/mandala_rug_rust.png",
		"category": "furniture", "flat": true},
	{"id": "plant_painting_minimalistic", "name": "a minimalist plant painting", "unlock_min": 10515, "default_x": 530.0,
		"texture": "res://assets/den_items/static/paintings_large/plant_painting_minimalistic.png",
		"mount": "wall", "default_y": 190.0, "category": "art"},
	{"id": "persian_rug_vinatge", "name": "a vintage Persian rug", "unlock_min": 10616, "default_x": 1139.0,
		"texture": "res://assets/den_items/static/rugs_large/persian_rug_vinatge.png",
		"category": "furniture", "flat": true},
	{"id": "lava_lamp", "name": "a lava lamp", "unlock_min": 10718, "default_x": 420.0,
		"anim": "lava_lamp", "fps": 16.0, "category": "comfort"},
	{"id": "writing_desk", "name": "a writing desk", "unlock_min": 10820, "default_x": 310.0,
		"texture": "res://assets/den_items/static/finds_2026_12_09/writing_desk.png",
		"category": "furniture"},
	{"id": "golden_pothos", "name": "a golden pothos in macramé", "unlock_min": 10923, "default_x": 1290.0,
		"anim": "golden_pothos", "fps": 10.0, "mount": "wall", "default_y": 220.0, "category": "plant"},
	{"id": "realism_painting_landscape", "name": "a realist landscape painting", "unlock_min": 11026, "default_x": 750.0,
		"texture": "res://assets/den_items/static/paintings_large/realism_painting_landscape.png",
		"mount": "wall", "default_y": 150.0, "category": "art"},
	{"id": "moroccan_border_rug", "name": "a bordered Moroccan rug", "unlock_min": 11129, "default_x": 560.0,
		"texture": "res://assets/den_items/static/rugs_2026_12_25/moroccan_border_rug.png",
		"category": "furniture", "flat": true},
	{"id": "total_anarchy_punk_poster", "name": "a Total Anarchy punk poster", "unlock_min": 11232, "default_x": 420.0,
		"texture": "res://assets/den_items/static/posters/total_anarchy_punk_poster.png",
		"mount": "wall", "default_y": 230.0, "category": "poster"},
	{"id": "mandala_rug_small", "name": "a little mandala mat", "unlock_min": 11336, "default_x": 372.0,
		"texture": "res://assets/den_items/static/rugs_mandala/mandala_rug_small.png",
		"category": "furniture", "flat": true},
	{"id": "realism_plant_painting", "name": "a realist plant painting", "unlock_min": 11440, "default_x": 860.0,
		"texture": "res://assets/den_items/static/paintings_large/realism_plant_painting.png",
		"mount": "wall", "default_y": 190.0, "category": "art"},
	{"id": "splattered_rug", "name": "a rust splatter rug", "unlock_min": 11544, "default_x": 276.0,
		"texture": "res://assets/den_items/static/rugs_large/splattered_rug.png",
		"category": "furniture", "flat": true},
	{"id": "bonsai", "name": "a bonsai", "unlock_min": 11648, "default_x": 980.0,
		"texture": "res://assets/den_items/static/plants_2026_12_25/bonsai.png",
		"category": "plant"},
	{"id": "plum_vine_rug", "name": "a plum vine rug", "unlock_min": 11753, "default_x": 1500.0,
		"texture": "res://assets/den_items/static/rugs_2026_12_25/plum_vine_rug.png",
		"category": "furniture", "flat": true},
	{"id": "vibrant_abstract_painting_brush_strokes", "name": "a vibrant brush-stroke abstract", "unlock_min": 11858, "default_x": 200.0,
		"texture": "res://assets/den_items/static/paintings_large/vibrant_abstract_painting_brush_strokes.png",
		"mount": "wall", "default_y": 230.0, "category": "art"},
	{"id": "mandala_rug_woven_border", "name": "a mandala rug with a woven border", "unlock_min": 11963, "default_x": 509.0,
		"texture": "res://assets/den_items/static/rugs_mandala/mandala_rug_woven_border.png",
		"category": "furniture", "flat": true},
]


## What the room comes with: its own window, two shelves and lamp, which used to be painted
## into every wallpaper. They're finds like any other to move or put away, but nobody earned
## them, so they're not in ITEMS: the journal's ladder, the achievements and "N of M" don't
## count them. They start where they were painted. Made by tools/room_fixtures.py.
##
## wall_top: how high its top edge may go on a side wall, for the window whose top starts
## out of sight.
const FIXTURES := [
	{"id": "room_window", "name": "the corner window", "unlock_min": 0, "default_x": 106.0,
		"texture": "res://assets/den_items/fixtures/window_front_2x.png", "edge_texture": "res://assets/den_items/fixtures/window_side_2x.png",
		"icon": "res://assets/den_items/fixtures/window_side_icon_2x.png",
		"glass": "res://assets/den_items/fixtures/window_front_glass_2x.png", "edge_glass": "res://assets/den_items/fixtures/window_side_glass_2x.png",
		"mount": "wall", "default_y": 282.0, "wall_top": -31.0, "category": "furniture"},
	{"id": "room_shelf_top", "name": "the top shelf", "unlock_min": 0, "default_x": 266.0,
		"texture": "res://assets/den_items/fixtures/shelf_2x.png", "edge_texture": "res://assets/den_items/fixtures/shelf_side_2x.png", "edge_surface": Vector2(11.0, 0.5),
		"mount": "wall", "default_y": 120.0, "surface": true, "surface_inset": 3.5, "category": "furniture"},
	{"id": "room_shelf_bottom", "name": "the bottom shelf", "unlock_min": 0, "default_x": 266.0,
		"texture": "res://assets/den_items/fixtures/shelf_2x.png", "edge_texture": "res://assets/den_items/fixtures/shelf_side_2x.png", "edge_surface": Vector2(11.0, 0.5),
		"mount": "wall", "default_y": 213.0, "surface": true, "surface_inset": 3.5, "category": "furniture"},
	{"id": "room_lamp", "name": "the room's lamp", "unlock_min": 0, "default_x": 1828.0,
		"texture": "res://assets/den_items/fixtures/lamp_front_2x.png", "edge_texture": "res://assets/den_items/fixtures/lamp_side_2x.png",
		"edge_drawn_right": true, "mount": "wall", "default_y": 199.0, "category": "furniture"},
]


## The drawer's tabs, in the order they're shown. Each is {id, label}.
##
## Ordered widest-use first rather than alphabetically: furniture and art are where the
## bulk of the artist's work lands, so they're the two a player reaches for most. The
## comforts are last because they're the leftovers — the three things that are none of
## the others — and DEFAULT_CATEGORY points at them, so a find with no category stated
## falls in with the odds and ends rather than into a tab it doesn't belong in.
const CATEGORIES := [
	{"id": "furniture", "label": "Furniture"},
	{"id": "art",       "label": "Paintings"},
	{"id": "poster",    "label": "Posters"},
	{"id": "plant",     "label": "Plants"},
	{"id": "comfort",   "label": "Comforts"},
]

const DEFAULT_CATEGORY := "comfort"


static func size() -> int:
	return ITEMS.size()


## Which drawer tab this find belongs under. Anything with no category stated, or one
## that isn't in CATEGORIES, falls back to the default rather than vanishing from the
## drawer entirely — a find the player has earned must always be reachable.
static func category_of(item: Dictionary) -> String:
	var id := str(item.get("category", DEFAULT_CATEGORY))
	for category in CATEGORIES:
		if category["id"] == id:
			return id
	return DEFAULT_CATEGORY


static func find(id: String) -> Dictionary:
	for item in ITEMS:
		if item["id"] == id:
			return item
	for item in FIXTURES:
		if item["id"] == id:
			return item
	return {}


## Came with the room rather than being brought home.
static func is_fixture(id: String) -> bool:
	return FIXTURES.any(func(item: Dictionary) -> bool: return item["id"] == id)


## A find's picture. One named _2x has two pixels to each of the room's, like the wallpaper,
## and comes back reporting half its size, so everything that measures it needn't know.
static func art(path: String) -> Texture2D:
	var tex: Texture2D = load(path)
	if tex == null or not path.get_basename().ends_with("_2x"):
		return tex
	if not _fine.has(path):
		var fine := ImageTexture.create_from_image(tex.get_image())
		fine.set_size_override(Vector2i(tex.get_size()) / 2)
		_fine[path] = weakref(fine)
		return fine
	var kept: Texture2D = (_fine[path] as WeakRef).get_ref()
	if kept == null:
		_fine.erase(path)
		return art(path)
	return kept


## Weak, so nothing outlives the renderer at quit (see DenGlow.falloff).
static var _fine := {}


## Where an animated find's frames live. Empty for a still one.
const ANIM_DIR := "res://assets/den_items/animated/"


## Where a rigged plant's parts live.
const RIG_DIR := "res://assets/den_items/plants_older/"


## A folder of frames rather than one image — built as an AnimatedProp. See the ITEMS
## note above.
static func is_animated(item: Dictionary) -> bool:
	return str(item.get("anim", "")) != ""


## Parts the engine sways, rather than frames the artist drew — built as a PlantRig.
static func is_rig(item: Dictionary) -> bool:
	return str(item.get("rig", "")) != ""


## The still the drawer and the journal draw for a rigged plant. Written by
## tools/plant_rig.py alongside the parts, because composing a dozen rotated sprites
## for an icon is work the drawer shouldn't be doing per cell.
static func rig_icon(item: Dictionary) -> String:
	if not is_rig(item):
		return ""
	return RIG_DIR + str(item["rig"]) + "/icon.png"


## The first frame of an animated find: what the drawer and the journal draw as its
## icon, and what the den measures to size its hitbox before the prop exists.
##
static func first_frame(item: Dictionary) -> String:
	if not is_animated(item):
		return ""
	return ANIM_DIR + str(item["anim"]) + "/001.png"


## A planned find with no sprite yet can't be earned — see the ITEMS note above.
static func has_art(item: Dictionary) -> bool:
	if is_rig(item):
		return ResourceLoader.exists(rig_icon(item))
	if is_animated(item):
		return ResourceLoader.exists(first_frame(item))
	var path := str(item.get("texture", ""))
	return path != "" and ResourceLoader.exists(path)


## Hangs on the wall rather than resting on the floor. Everything without an
## explicit mount is a floor find.
static func is_wall(item: Dictionary) -> bool:
	return str(item.get("mount", "floor")) == "wall"


## A wall find drawn twice, so it can hang on the angled side walls too.
static func has_edge_view(item: Dictionary) -> bool:
	return is_wall(item) and str(item.get("edge_texture", "")) != ""


## Other finds can be stood on top of this one — see the `surface` note above.
static func is_surface(item: Dictionary) -> bool:
	return bool(item.get("surface", false))


## Lies flat on the floor — see the `flat` note above.
static func is_flat(item: Dictionary) -> bool:
	return bool(item.get("flat", false)) and not is_wall(item)


## What the fox is bringing home next: the first find whose focus threshold hasn't
## been reached, plus the window of focus time it sits in so the journal can draw a
## bar across it. Empty once every threshold has been passed.
##
## Deliberately blind to whether a find has art — the journal promises what the
## catalog says, and a missing sprite is our problem, not the player's.
static func next_find(focus_seconds: float) -> Dictionary:
	var focus_min := int(focus_seconds / 60.0)
	var previous := 0
	for item in ITEMS:
		var at := int(item["unlock_min"])
		if focus_min < at:
			return {
				"name": str(item.get("name", "a find")),
				"at_min": at,
				"from_min": previous,
				"remaining": at - focus_min,
				"done": focus_min - previous,
				"window": maxi(1, at - previous),
			}
		previous = at
	return {}
