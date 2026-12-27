"""The dens we film: what's in the room, on which wallpaper and floor. Edit freely.

Each den becomes the game's save for a take (save.py `use`). `items` is
{find id: (x, y)} in room coordinates; what's visible with the menu open is x 0-960.
The menu's fox stands at about x 380-515, y 310, so put a mantelpiece or a sofa seat there or
she floats. Rugs sit at y 440-480, floor pieces at 385-430 (bigger y = nearer the camera), wall
pieces hang from their base. `owned` are extra finds waiting in the drawer.

Ids, wallpapers and floors: src/world/den_catalog.gd and src/world/room_catalog.gd.
"""
# Shown in the menu's stats bar and the journal, so keep it believable.
FOCUS_MIN = 1400

DENS = {
    # The one most takes use.
    "main": {
        "wall": "plain", "floor": "honey_oak",
        "items": {
            "arched_window": (815, 290), "abstract_coastal_painting": (640, 190),
            "fireplace_brick": (450, 411), "cosy_bookshelf": (305, 392), "floor_lamp": (215, 396),
            "cosy_armchair": (850, 412), "monstera_deliciosa": (735, 398), "desk_plant": (565, 402),
            "cream_floral_rug": (655, 462), "fox_bed": (655, 414),
        },
        "owned": ["olive_tree", "bonsai", "stained_glass_window", "lantern_wall_lamp", "peace_lily",
                  "moon_wall_lamp", "cream_botanical_rug", "minimalistic_painting_fox_01"],
    },
    # Where everyone starts: the "nearly empty" shot, and the room the decorating take fills.
    "empty": {
        "wall": "plain", "floor": "honey_oak",
        "items": {"desk_plant": (290, 398), "plank_shelf": (450, 348)},
        "owned": ["peace_lily", "olive_tree", "sunflower_pot", "stained_glass_window", "fireplace_brick",
                  "minimalistic_painting_fox_01", "sage_checker_rug", "cosy_armchair"],
        "focus_min": 95,
    },
    "autumn": {
        "wall": "autumn_leaves", "floor": "herringbone",
        "items": {
            "porthole_window": (640, 250), "fireplace_stone": (760, 392), "cottage_couch": (450, 370),
            "round_jute_rug": (490, 465), "sunflower_pot": (280, 402), "fiddle_leaf_fig": (925, 398),
            "lantern_wall_lamp": (800, 215), "fox_bed": (620, 412),
        },
    },
    "garden": {
        "wall": "ivy", "floor": "whitewashed",
        "items": {
            "victorian_sash_window": (650, 290), "olive_tree": (300, 396), "bird_of_paradise": (900, 398),
            "peace_lily": (780, 408), "green_spirit_couch": (460, 384), "sage_checker_rug": (500, 468),
            "lavender_pot": (640, 404), "hanging_pothos": (560, 185), "plank_shelf": (810, 190),
        },
    },
    "gothic": {
        "wall": "gothic_damask", "floor": "dark_wood",
        "items": {
            "stained_glass_window": (650, 300), "gothic_dormer_window": (880, 250), "fireplace_gothic": (755, 392),
            "coffin_couch": (450, 386), "dark_academia_gothic_rug": (490, 468), "candle_tray": (270, 402),
            "rubber_plant": (920, 398), "moon_wall_lamp": (770, 200),
        },
    },
    "seventies": {
        "wall": "retro_seventies", "floor": "chevron_walnut",
        "items": {
            "round_window": (680, 215), "record_player": (720, 394), "lava_lamp": (270, 398), "granny_couch": (450, 370),
            "kilim_stripes_rug": (500, 468), "golden_pothos": (560, 195), "monstera_deliciosa": (920, 398),
            "tulip_wall_lamp": (800, 205),
        },
    },
}
