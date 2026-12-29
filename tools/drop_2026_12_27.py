"""Kayleigh's December 25-27 art: every piece's name, size and set, and the cutting out.

    python tools/drop_2026_12_27.py             # cut everything, print a check
    python tools/drop_2026_12_27.py --catalog   # also add new finds to den_catalog.gd

Reads her deliveries where she put them under assets/den_items/ (each folder has a
.gdignore, so the full-size art never ships) and writes assets/den_items/static/
drop_2026_12_27/<id>.png, plus <id>_edge.png for the side-wall view of a wall piece.

Sheets hold several pieces, read left to right, top to bottom. Heights are in den pixels,
chosen beside the fox, a mug (41) and the floor lamp (160).

Lamps are painted switched on, with their glow and beams see-through round them. Those are
dropped, since the den lights the room itself (den_glow.gd); the middle of what was dropped
says where the light goes. See-through glass and steam on everything else are kept.

SETS are small things that come home together: one reward, the first named goes in the room
and the others wait in the drawer ("with" in den_catalog.gd).
"""
import re
import sys
from concurrent.futures import ProcessPoolExecutor
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

ROOT = Path(__file__).resolve().parent.parent
ITEMS = ROOT / "assets/den_items"
OUT = ITEMS / "static/drop_2026_12_27"
RES = "res://assets/den_items/static/drop_2026_12_27/"
CATALOG = ROOT / "src/world/den_catalog.gd"

# file, id, name, height
FLOOR_LAMPS = [
    ("Bohemian Rattan Floor Lamp", "rattan_floor_lamp", "a rattan floor lamp", 150),
    ("Botanical Leaf Floor Lamp", "leaf_floor_lamp", "a leafy floor lamp", 155),
    ("Candle Post Lantern", "candle_post_lantern", "a lantern on a post", 160),
    ("Dragonfly Tiffany Lamp", "dragonfly_floor_lamp", "a dragonfly glass lamp", 150),
    ("Industrial Pipe Cage Floor Lamp", "pipe_floor_lamp", "a pipework floor lamp", 165),
    ("Japanese Akari Paper Lantern Floor Lamp", "paper_floor_lamp", "a paper lantern on legs", 122),
    ("Reading Arc Lamp", "reading_arc_lamp", "a green reading lamp", 155),
    ("Starburst Floor Lamp", "starburst_floor_lamp", "a starburst lamp", 160),
    ("Victorian Fringed Floor Lamp", "fringed_floor_lamp", "a fringed floor lamp", 152),
    ("Articulated Architect Desk Lamp", "architect_desk_lamp", "an architect's desk lamp", 70),
    ("Celestial Crescent Moon Table Lamp", "crescent_table_lamp", "a crescent moon lamp", 66),
    ("Ginger Jar Table Lamp", "ginger_jar_lamp", "a ginger jar lamp", 74),
    ("Himalayan Salt Table Lamp", "salt_lamp", "a salt lamp", 46),
    ("Mid-Century Globe Lamp", "globe_table_lamp", "a glass globe lamp", 58),
    ("Moroccan Pierced Brass Lantern", "moroccan_lantern", "a pierced brass lantern", 64),
    ("Mushroom Table Lamp", "mushroom_lamp", "a mushroom lamp", 52),
    ("Woodland Acorn Lamp", "acorn_table_lamp", "an acorn lamp", 66),
]
CEILING = [
    ("Bohemian Rattan Basket Pendant Light", "rattan_pendant", "a rattan ceiling light", 120),
    ("Botanical Ginger Jar Pendant", "ginger_jar_pendant", "a ginger jar ceiling light", 124),
    ("Botanical Leaf Pendant", "leaf_pendant", "a leafy ceiling light", 132),
    ("Crescent Moon Pendant Light", "crescent_pendant", "a hanging crescent moon", 138),
    ("Emerald Banker Pendant", "banker_pendant", "a green glass ceiling light", 120),
    ("Gothic Filigree Candle Lantern", "gothic_pendant", "a gothic hanging lantern", 142),
    ("Himalayan Salt Pendant Lamp", "salt_pendant", "a hanging salt lamp", 128),
    ("Industrial Dome Pendant Light", "dome_pendant", "a black dome ceiling light", 112),
    ("Industrial Pipe Cage Pendant", "pipe_pendant", "a pipework ceiling light", 126),
    ("Japanese Akari Paper Lantern Pendant", "paper_pendant", "a hanging paper lantern", 124),
    ("Milk-Glass Globe Cluster Pendant", "globe_cluster_pendant", "three hanging globes", 108),
    ("Moroccan Pierced Brass Pendant Lantern", "moroccan_pendant", "a hanging brass lantern", 142),
    ("Oak Tripod Collar Pendant", "oak_pendant", "an oak and linen ceiling light", 126),
    ("Pleated Brass Pendant", "pleated_pendant", "a pleated ceiling light", 118),
    ("Single Milk-Glass Globe Pendant", "globe_pendant", "a hanging globe", 112),
    ("Sputnik Globe Chandelier", "starburst_chandelier", "a starburst chandelier", 122),
    ("Terracotta Mushroom Pendant", "terracotta_pendant", "a terracotta ceiling light", 106),
    ("Tiffany Stained Glass Pendant Light", "tiffany_pendant", "a stained glass ceiling light", 122),
    ("Velvet Tassel Fringe Pendant", "velvet_pendant", "a velvet ceiling light", 126),
    ("Woodland Acorn Pendant Lamp", "acorn_pendant", "a hanging acorn", 124),
]
# front, side, id, name, height of the front, and "right" when the side view's wall is on its right
WALL_LAMPS = [
    ("Bohemian Rattan Basket Wall Light_Front", "Bohemian Rattan Basket Wall Light", "rattan_wall_lamp", "a rattan wall lamp", 80, ""),
    ("Botanical Leaf Wall Sconce_Front", "Botanical Leaf Wall Sconce", "leaf_wall_lamp", "a leafy wall lamp", 68, "right"),
    ("Brass Wall Candle Front", "Brass Wall Candle Side", "brass_wall_candle", "a brass wall candle", 66, ""),
    ("Crescent Moon Pendant Wall Light_Front", "Crescent Moon Pendant Wall Light", "crescent_wall_lamp", "a crescent wall lamp", 80, ""),
    ("Emerald Banker Wall Sconce_Front", "Emerald Banker Wall Sconce", "banker_wall_lamp", "a green glass wall lamp", 62, ""),
    ("Gothic Candle Wall Lantern_Front", "Gothic Candle Wall Lantern", "gothic_wall_lantern", "a gothic wall lantern", 90, ""),
    ("Himalayan Salt Wall Light_Front", "Himalayan salt wall sconce", "salt_wall_lamp", "a salt wall lamp", 72, ""),
    ("Industrial Pipe Cage Wall Sconce_Front", "Industrial Pipe Cage Wall Sconce", "pipe_wall_lamp", "a pipework wall lamp", 74, ""),
    # No front view yet: this one is turned a little, the other more.
    ("Industrial Pipe Wall Lantern_02", "Industrial Pipe Wall Lantern_Side View 03", "pipe_wall_lantern", "a pipework wall lantern", 72, ""),
    ("Japanese Akari Wall Sconce_Front", "Japanese Akari Wall Sconce", "paper_wall_lamp", "a paper wall lantern", 70, ""),
    ("Milk-Glass Globe single globe_Front", "Milk-Glass Wall Globe", "globe_wall_lamp", "a glass globe wall lamp", 56, ""),
    ("Moroccan Pierced Brass Wall Sconce_Front", "Moroccan Pierced Brass Wall Sconce", "moroccan_wall_lamp", "a pierced brass wall lamp", 88, ""),
    ("Oak Tripod Collar Wall Light_Front", "Oak Tripod Collar Wall Light", "oak_wall_lamp", "an oak and linen wall lamp", 72, ""),
    ("Pleated Brass Wall Sconce_Front", "Pleated Brass Wall Sconce", "pleated_wall_lamp", "a pleated wall lamp", 74, ""),
    ("Sputnik Globe Wall Sconce_Front", "Sputnik Globe Wall Sconce", "starburst_wall_lamp", "a starburst wall lamp", 80, "right"),
    ("Terracotta Mushroom Wall Sconce_Front", "Terracotta Mushroom Wall Sconce", "terracotta_wall_lamp", "a terracotta wall lamp", 62, "right"),
    ("Tiffany Dragonfly Wall Sconce_Front", "Tiffany Dragonfly Wall Sconce", "dragonfly_wall_lamp", "a dragonfly wall lamp", 80, ""),
    ("Victorian Fringed Velvet Wall Sconce_Front", "Victorian Fringed Velvet Wall Sconce", "fringed_wall_lamp", "a fringed wall lamp", 80, ""),
    ("Woodland Acorn Pendant Wall Light_Front", "Woodland Acorn Pendant Wall Light", "acorn_wall_lamp", "an acorn wall lamp", 80, ""),
]
BLACK_CANDLE = ("Wall Candle Front and Side", "black_wall_candle", "a black wall candle", 62)
WALL_PLANTS = [
    ("Wall Dowel Macramé Air Plants & Vine", "Dowel Wall Macramé Air Plants & Vine_Angle 02", "macrame_air_plants", "a macramé of air plants", 132, ""),
    ("Wall Hexagonal String of Hearts", "Hexagonal String of Hearts_Angled", "string_of_hearts", "a string of hearts", 106, "right"),
    ("Wall Macramé String of Pearls", "Macramé String of Pearls_Angled", "string_of_pearls", "a string of pearls", 110, ""),
    ("Ornate Brass Hanging Fuchsia_Front View", "Wall Ornate Brass Hanging Fuchsia", "hanging_fuchsia", "a hanging fuchsia", 116, ""),
    ("Wall Gothic Cage Terrarium Plant", "Wall Gothic Cage Terrarium Plant_Angle 02", "gothic_cage_terrarium", "a gothic cage terrarium", 118, ""),
    ("Wall Rustic Wooden Herb Box", "Wall Rustic Wooden Herb Box Plant_Angle 02", "herb_box", "a wooden herb box", 62, ""),
    ("Wall Woven Basket Fern & Vine", "Woven Basket Fern & Vine_Angled", "basket_fern", "a basket of fern and vine", 112, ""),
]
PLANTS = [
    ("Botanical Fern", "painted_pot_fern", "a fern in a painted pot", 88),
    ("Garden Muse Desk Planter", "garden_muse", "a garden muse planter", 88),
    ("Miniature Bonsai", "miniature_bonsai", "a miniature bonsai", 66),
    ("Striped Succulent-", "striped_succulent", "a striped succulent", 46),
]

T = {"surface": True}
W = {"wall": True}
# sheet: (folder, category, pieces per row, [(id, name, height, extras)]). `top` is where on
# its height things stand; tables and shelves show some of their top, so it isn't 0.
SHEETS = {
    "Variety of bookcases 01": ("bookcases", "furniture", (3, 3), [
        ("retro_bookcase", "a tall retro bookcase", 176, T | {"top": .01}),
        ("gothic_bookcase", "a gothic bookcase", 192, T | {"top": .02}),
        ("cottage_dresser", "a cottage dresser", 188, {}),
        ("low_bookcase", "a low bookcase", 112, T | {"top": .02}),
        ("industrial_bookcase", "an industrial bookcase", 168, T | {"top": .01}),
        ("library_bookcase", "a bookcase with a ladder", 194, {})]),
    "Variety of coffee tables 01": ("tables/Coffee tables", "furniture", (3, 3), [
        ("retro_coffee_table", "a retro coffee table", 62, T | {"top": .12}),
        ("trunk_table", "a travelling trunk", 60, T | {"top": .12}),
        ("gothic_coffee_table", "a gothic coffee table", 62, T | {"top": .1}),
        ("rattan_coffee_table", "a rattan coffee table", 66, T | {"top": .2}),
        ("farmhouse_coffee_table", "a farmhouse coffee table", 64, T | {"top": .14}),
        ("industrial_coffee_table", "an industrial coffee table", 64, T | {"top": .14})]),
    "Variety of coffee tables 02": ("tables/Coffee tables", "furniture", (3, 3), [
        ("cane_coffee_table", "a cane coffee table", 58, T | {"top": .12}),
        ("carved_coffee_table", "a carved coffee table", 60, T | {"top": .16}),
        ("oval_coffee_table", "an oval coffee table", 60, T | {"top": .16}),
        ("tufted_ottoman", "a tufted ottoman", 60, T | {"top": .2}),
        ("drawer_coffee_table", "a coffee table with drawers", 60, T | {"top": .14}),
        ("kidney_coffee_table", "a kidney coffee table", 58, T | {"top": .2})]),
    "Variety of coffee tables 03": ("tables/Coffee tables", "furniture", (3, 3), [
        ("marble_coffee_table", "a marble coffee table", 58, T | {"top": .14}),
        ("driftwood_coffee_table", "a driftwood coffee table", 58, T | {"top": .18}),
        ("walnut_coffee_table", "a walnut coffee table", 58, T | {"top": .16}),
        ("mint_coffee_table", "a mint coffee table", 58, T | {"top": .14}),
        ("log_coffee_table", "a log slice table", 60, T | {"top": .22}),
        ("celestial_coffee_table", "a starry coffee table", 58, T | {"top": .14})]),
    "Variety of Side Tables 01": ("tables/Side Tables", "furniture", (3, 3), [
        ("retro_nightstand", "a retro nightstand", 78, T | {"top": .06}),
        ("farmhouse_side_table", "a farmhouse side table", 78, T | {"top": .08}),
        ("pedestal_table", "a white pedestal table", 78, T | {"top": .1}),
        ("rattan_side_table", "a rattan side table", 76, T | {"top": .1}),
        ("gothic_side_table", "a gothic side table", 80, T | {"top": .06}),
        ("sofa_table", "a sofa table", 78, T | {"top": .08})]),
    "Variety of Side Tables 02": ("tables/Side Tables", "furniture", (3, 3), [
        ("brass_side_table", "a brass and glass table", 78, T | {"top": .1}),
        ("cane_nightstand", "a cane nightstand", 80, T | {"top": .08}),
        ("book_table", "a table on a stack of books", 80, T | {"top": .12}),
        ("log_stool", "a log stool", 70, T | {"top": .15}),
        ("mosaic_table", "a mosaic table", 80, T | {"top": .14}),
        ("sewing_table", "a sewing machine table", 82, T | {"top": .08})]),
    "Variety of shalves 01": ("fixtures/shelves", "furniture", (3, 3), [
        ("oak_shelf", "an oak shelf", 46, W | T | {"top": .08}),
        ("ledge_shelf", "a picture ledge", 30, W | T | {"top": .3}),
        ("gothic_shelf", "a gothic shelf", 56, W | T | {"top": .08}),
        ("peg_shelf", "a shelf with pegs", 48, W | T | {"top": .08}),
        ("pipe_shelf", "a pipework shelf", 46, W | T | {"top": .1}),
        ("strap_shelf", "a leather strap shelf", 62, W | T | {"top": .74})]),
    "Variety of shalves 02": ("fixtures/shelves", "furniture", (3, 3), [
        ("crescent_shelf", "a crescent moon shelf", 104, W),
        ("honeycomb_shelf", "a honeycomb shelf", 86, W),
        ("brass_arch_shelf", "a brass arch shelf", 112, W | T | {"top": .84}),
        ("ivy_swing_shelf", "an ivy swing shelf", 98, W | T | {"top": .76}),
        ("torii_shelf", "a red gate shelf", 108, W | T | {"top": .04}),
        ("cube_shelf", "a stair of cubes", 96, W)]),
    "Variety of shalves 03": ("fixtures/shelves", "furniture", (3, 3), [
        ("celestial_shelf", "a sun and moon shelf", 122, W | T | {"top": .44}),
        ("mushroom_shelf", "a mushroom shelf", 54, W | T | {"top": .14}),
        ("mirror_shelf", "a mirror with a shelf", 126, W | T | {"top": .67}),
        ("macrame_shelf", "a macramé shelf", 128, W | T | {"top": .7}),
        ("atomic_shelf", "an atomic shelf", 92, W | T | {"top": .4}),
        ("greenhouse_cabinet", "a little greenhouse cabinet", 116, W)]),
    "Variety of tapestries 01": ("static_src/tapestries", "art", (3, 3), [
        ("rose_tapestry", "a rose tapestry", 134, W), ("sunset_tapestry", "a sunset tapestry", 134, W),
        ("owl_tapestry", "a moonlit owl tapestry", 138, W), ("great_wave_scroll", "a great wave scroll", 134, W),
        ("acorn_quilt_hanging", "an acorn quilt hanging", 124, W), ("sun_mandala_hanging", "a sun mandala hanging", 134, W)]),
    "Gothic Desk Plants": ("plants_drafts/Static Tempt Plants", "plant", (3, 3), [
        ("black_rose_urn", "an urn of dark roses", 68, {}), ("gargoyle_alocasia", "a gargoyle's alocasia", 66, {}),
        ("bat_orchid", "a bat orchid", 68, {}), ("skull_succulents", "a skull of succulents", 58, {}),
        ("midnight_hanging_plant", "a midnight hanging plant", 78, W), ("bleeding_heart_teacup", "a teacup of bleeding hearts", 56, {})]),
    "Variety Desk Plants": ("plants_drafts/Static Tempt Plants", "plant", (3, 3), [
        ("corked_terrarium", "a corked terrarium", 50, {}), ("teal_pot_bonsai", "a bonsai in a teal pot", 54, {}),
        ("pink_flower_cactus", "a cactus with a pink flower", 50, {}), ("trailing_pothos", "a little trailing pothos", 56, {}),
        ("succulent_trough", "a trough of succulents", 40, {}), ("rex_begonia", "a begonia in a basket", 58, {})]),
    "Variety of Sculptures 01": ("lounge deco", "comfort", (3, 3), [
        ("marble_bust", "a marble bust", 60, {}), ("bronze_stag", "a bronze stag", 62, {}), ("moon_face", "a sleeping moon", 58, {}),
        ("golden_cat", "a golden cat", 56, {}), ("stone_gargoyle", "a stone gargoyle", 58, {}), ("clay_knot", "a clay knot", 54, {})]),
    "Variety of lounge deco 01": ("lounge deco", "comfort", (3, 3), [
        ("book_stack_cup", "a stack of books and a cup", 56, {}), ("stone_fox", "a stone fox", 54, {}), ("wooden_hourglass", "a wooden hourglass", 50, {}),
        ("desk_globe", "a desk globe", 58, {}), ("autumn_cushions", "autumn cushions and a throw", 46, {}), ("cream_record_player", "a cream record player", 36, {})]),
    "Variety of lounge deco 02": ("lounge deco", "comfort", (3, 3), [
        ("incense_and_amethyst", "incense and amethyst", 56, {}), ("mantel_clock", "a mantel clock", 58, {}), ("mushroom_dome", "a dome of mushrooms", 54, {}),
        ("rotary_telephone", "a rotary telephone", 42, {}), ("armillary_sphere", "an armillary sphere", 58, {}), ("knitting_basket", "a knitting basket", 46, {})]),
    "Variety of lounge deco 03": ("lounge deco", "comfort", (3, 3), [
        ("candelabra", "a candelabra", 62, {}), ("teapot_and_cup", "a teapot and a cup", 48, {}), ("leather_books", "two leather books", 32, {}),
        ("pressed_fern", "a pressed fern", 56, {}), ("newspaper_basket", "a basket of newspapers", 50, {}), ("wooden_owl", "a wooden owl", 54, {})]),
    "Variety of lounge deco 04": ("lounge deco", "comfort", (3, 3), [
        ("oil_lamp", "an oil lamp", 58, {"soft": "lamp"}), ("eucalyptus_jug", "a jug of eucalyptus", 62, {}), ("little_treasure_chest", "a little treasure chest", 40, {}),
        ("record_stack", "a stack of records", 48, {}), ("snow_globe", "a snow globe", 54, {}), ("tea_and_biscuits", "tea and biscuits", 52, {})]),
    "Variety of lounge deco 05": ("lounge deco", "comfort", (3, 3), [
        ("red_typewriter", "a red typewriter", 50, {}), ("ginger_jar", "a blue ginger jar", 58, {}), ("tiffany_table_lamp", "a little stained glass lamp", 60, {"soft": "lamp"}),
        ("brass_telescope", "a brass telescope", 66, {}), ("ring_box", "a box of rings", 30, {}), ("board_game_box", "a box of board games", 40, {})]),
    "Variety of lounge deco 06": ("lounge deco", "comfort", (3, 2), [
        ("brass_compass", "a brass compass", 54, {}), ("potted_lavender", "a pot of lavender", 58, {}), ("old_camera", "an old camera", 32, {}),
        ("straw_hat", "a straw hat on a hook", 52, W), ("jar_of_lights", "a jar of lights", 50, {})]),
    "Variety of lounge deco 07": ("lounge deco", "comfort", (3, 3), [
        ("metronome", "a metronome", 46, {}), ("reed_diffuser", "a reed diffuser", 50, {}), ("music_box", "a music box", 42, {}),
        ("magnifying_glass", "a magnifying glass and notes", 36, {}), ("wax_warmer", "a wax warmer", 40, {}), ("cat_match_holder", "a cat full of matches", 48, {})]),
    "Variety of lounge deco 08 _ Food": ("lounge deco", "comfort", (3, 3), [
        ("cheese_fondue", "a cheese fondue", 46, {}), ("chocolate_fondue", "a chocolate fondue", 46, {}), ("cheese_board", "a cheese board", 36, {}),
        ("copper_kettle", "a copper kettle", 60, {}), ("two_espressos", "two espressos", 38, {}), ("bread_basket", "a basket of bread", 42, {})]),
    "Variety of lounge deco 09_ Fondue": ("lounge deco", "comfort", (3, 3), [
        ("teal_fondue", "a teal fondue pot", 48, {}), ("cauldron_fondue", "a cauldron fondue", 54, {}), ("floral_fondue", "a flowery fondue pot", 50, {}),
        ("red_fondue", "a red fondue pot", 48, {}), ("cream_fondue", "a cream fondue pot", 46, {}), ("copper_fondue", "a copper fondue pan", 50, {})]),
    "Variety of lounge deco 10": ("lounge deco", "comfort", (3, 3), [
        ("headphones", "a pair of headphones", 42, {"soft": "drop"}), ("game_controller", "a game controller", 34, {"soft": "drop"}), ("fish_bowl", "a goldfish bowl", 52, {}),
        ("zen_garden", "a tiny zen garden", 30, {"soft": "drop"}), ("handheld_console", "a handheld console", 42, {"soft": "drop"}), ("trinket_dish", "a dish of trinkets", 30, {"soft": "drop"})]),
    "Variety of lounge deco 11": ("lounge deco", "comfort", (3, 3), [
        ("gadget_board", "a wall of gadgets", 58, W), ("sword_display", "a sword display", 48, {}), ("record_cabinet", "a record player and records", 52, {}),
        ("bonsai_dome", "a bonsai under glass", 62, {}), ("spice_rack", "a spice rack", 50, {}), ("kokeshi_dolls", "three kokeshi dolls", 48, {})]),
    "Variety of lounge deco 12": ("lounge deco", "comfort", (3, 3), [
        ("potion_tray", "a tray of potions", 42, {}), ("ribboned_books", "books tied with ribbon", 46, {}), ("drying_herbs", "a bunch of drying herbs", 60, W),
        ("stone_buddha", "a stone Buddha", 56, {}), ("marble_torso", "a marble torso", 58, {}), ("nesting_dolls", "a family of nesting dolls", 46, {})]),
    "Variety of lounge deco 13": ("lounge deco", "comfort", (3, 3), [
        ("dipped_mug", "a green dipped mug", 58, {}), ("brass_hourglass", "a brass hourglass", 54, {}), ("pine_dome", "a pine tree under glass", 58, {}),
        ("radio_and_tapes", "a radio and some tapes", 44, {}), ("incense_bowl", "a bowl of incense", 58, {}), ("paint_set", "a watercolour set", 34, {})]),
    "Variety of lounge deco 14": ("lounge deco", "comfort", (2, 1), [
        ("mug_on_warmer", "a mug on a warmer", 58, {}), ("magazine_basket", "a basket of magazines", 48, {}), ("glass_oil_lamp", "a glass oil lamp", 60, {"soft": "lamp"})]),
    "Variety of lounge deco 15": ("lounge deco", "comfort", (3, 3), [
        ("marshmallow_cocoa", "cocoa with a candy cane", 58, {}), ("jumper_mug", "a mug in a jumper", 58, {}), ("green_latte", "a latte in a green cup", 40, {}),
        ("enamel_mug", "a yellow enamel mug", 56, {}), ("coffee_tray", "a coffee tray", 36, {}), ("matcha_set", "a matcha set", 42, {})]),
    "Variety of tray arrangements": ("lounge deco", "comfort", (3, 3), [
        ("dome_tray", "a tray with a little garden", 48, {}), ("glass_bird_tray", "a tray with a glass bird", 50, {}), ("tea_tray", "a tray of tea", 52, {}),
        ("crystal_tray", "a tray of crystals", 38, {}), ("bell_tray", "a tray with a bell", 46, {}), ("sleeping_cat_tray", "a tray with a sleeping cat", 46, {})]),
    "Tray Arrangement 01": ("lounge deco", "comfort", (1,), [("elephant_tray", "a tray with a glass elephant", 66, {})]),
}

# set name: (what the banner and journal call it, its pieces; the first goes in the room)
SETS = {
    "sculptures": ("a collection of sculptures", "bronze_stag marble_bust moon_face golden_cat stone_gargoyle clay_knot"),
    "reading": ("a reader's corner", "book_stack_cup leather_books ribboned_books magazine_basket newspaper_basket autumn_cushions"),
    "tea": ("a tea party", "teapot_and_cup tea_and_biscuits copper_kettle matcha_set two_espressos coffee_tray"),
    "drinks": ("a cupboard of warm drinks", "marshmallow_cocoa jumper_mug green_latte enamel_mug dipped_mug mug_on_warmer"),
    "fondue": ("a fondue night", "cheese_fondue chocolate_fondue red_fondue teal_fondue cream_fondue"),
    "supper": ("a long cosy supper", "bread_basket cheese_board cauldron_fondue floral_fondue copper_fondue"),
    "games": ("a games night", "board_game_box game_controller handheld_console headphones gadget_board"),
    "music": ("a music corner", "record_cabinet cream_record_player record_stack radio_and_tapes metronome music_box"),
    "study": ("an explorer's study", "brass_telescope desk_globe armillary_sphere brass_compass old_camera magnifying_glass red_typewriter"),
    "quiet": ("a quiet corner", "stone_buddha incense_and_amethyst incense_bowl zen_garden reed_diffuser wax_warmer"),
    "domes": ("little worlds under glass", "bonsai_dome mushroom_dome pine_dome snow_globe fish_bowl jar_of_lights"),
    "keepsakes": ("a box of keepsakes", "little_treasure_chest ring_box trinket_dish straw_hat rotary_telephone paint_set knitting_basket"),
    "friends": ("some old friends", "stone_fox wooden_owl kokeshi_dolls nesting_dolls cat_match_holder"),
    "mantel": ("a mantelpiece of treasures", "mantel_clock wooden_hourglass brass_hourglass ginger_jar pressed_fern sword_display marble_torso"),
    "herbalist": ("a herbalist's table", "potion_tray drying_herbs spice_rack eucalyptus_jug potted_lavender"),
    "candlelight": ("a candlelit evening", "candelabra oil_lamp glass_oil_lamp tiffany_table_lamp"),
    "trays": ("a stack of pretty trays", "tea_tray dome_tray glass_bird_tray crystal_tray bell_tray sleeping_cat_tray elephant_tray"),
    "gothic_sill": ("a gothic windowsill", "black_rose_urn gargoyle_alocasia bat_orchid skull_succulents bleeding_heart_teacup"),
    "green_sill": ("a windowsill garden", "corked_terrarium teal_pot_bonsai pink_flower_cactus trailing_pothos succulent_trough rex_begonia"),
}
EXTRA_LIGHTS = {"oil_lamp", "glass_oil_lamp", "tiffany_table_lamp", "candelabra"}


def runs(line: np.ndarray, parts: int) -> list[tuple[int, int]]:
    """Where `parts` pieces start and end along a line of drawn / not drawn: the drawn
    stretches, joined up across the smallest gaps until there are that many."""
    step = np.flatnonzero(np.diff(np.r_[0, line.astype(int), 0]))
    out = [list(p) for p in step.reshape(-1, 2) if p[1] - p[0] > 3]
    while len(out) > parts:
        i = min(range(len(out) - 1), key=lambda k: out[k + 1][0] - out[k][1])
        out[i][1] = out.pop(i + 1)[1]
    return [tuple(p) for p in out]


def pieces(im: Image.Image, rows: tuple) -> list[Image.Image]:
    alpha = np.asarray(im)[..., 3] > 40
    out = []
    for (y0, y1), count in zip(runs(alpha.any(1), len(rows)), rows):
        found = runs(alpha[y0:y1].any(0), count)
        if len(found) != count:
            raise SystemExit(f"found {len(found)} pieces in a row of {count}")
        out += [im.crop((x0, y0, x1, y1)) for x0, x1 in found]
    return out


def shrink(im: Image.Image, height: float, soft: str = "keep", scale: float = 0.0):
    """Down to den size with hard edges. `soft` says what to do with see-through paint:
    keep it (glass, steam), drop it (a painted shadow), or for a "lamp" drop it and report
    its middle. Returns (picture, light spot from the middle of the base, scale used)."""
    a = np.asarray(im).copy()
    alpha = a[..., 3]
    see = (alpha > 9) & (alpha < 235)
    thick = np.asarray(Image.fromarray((see * 255).astype(np.uint8)).filter(ImageFilter.MinFilter(5)).filter(ImageFilter.MaxFilter(7))) > 0
    spot = None
    if soft == "lamp":
        w = (thick * alpha).astype(float)
        bright = (alpha > 234) & (a[..., :3].min(-1) > 120) & (a[..., 0] > 235)
        if w.sum() < 0.02 * 255 * (alpha > 0).sum():
            w = bright.astype(float)
        ys, xs = np.indices(w.shape)
        spot = ((xs * w).sum() / w.sum(), (ys * w).sum() / w.sum())
    if soft != "keep":
        a[alpha < 235] = 0
        thick[:] = False
        labels_free = np.asarray(Image.fromarray(a[..., 3]).filter(ImageFilter.MinFilter(3)).filter(ImageFilter.MaxFilter(5))) > 0
        a[~labels_free] = 0  # sparks and dust left behind by the glow
    a[a[..., 3] < 10] = 0
    box = Image.fromarray(((a[..., 3] > 60) * 255).astype(np.uint8)).getbbox()
    art = Image.fromarray(a, "RGBA").crop(box)
    scale = scale or height / art.height
    size = (max(1, round(art.width * scale)), max(1, round(art.height * scale)))
    small = np.asarray(art.resize(size, Image.BOX)).copy()
    keep = np.asarray(Image.fromarray((thick * 255).astype(np.uint8)).crop(box).resize(size, Image.BOX)) > 127
    al = small[..., 3]
    small[..., 3] = np.where(keep, np.where(al < 24, 0, al), np.where(al >= 120, 255, 0))
    small[small[..., 3] == 0] = 0
    if spot:
        spot = (round((spot[0] - box[0]) * scale - size[0] / 2), round((spot[1] - box[1]) * scale - size[1]))
    return Image.fromarray(small, "RGBA"), spot, scale


def job(task):
    """One delivered file to its pieces: [(id, name, category, extras)]."""
    kind, folder, spec = task
    load = lambda name: Image.open(ITEMS / folder / f"{name}.png").convert("RGBA")  # noqa: E731
    done = []

    def put(pid, name, category, art, extras):
        art.save(OUT / f"{pid}.png")
        done.append((pid, name, category, extras | {"size": art.size}))

    if kind in ("lamp", "ceiling", "plant"):
        file, pid, name, height = spec
        art, spot, _ = shrink(load(file), height, "keep" if kind == "plant" else "lamp")
        extras = {} if kind == "plant" else {"glow": spot}
        put(pid, name, "plant" if kind == "plant" else "light", art, extras | ({"ceiling": True} if kind == "ceiling" else {}))
    elif kind in ("wall lamp", "wall plant", "black candle"):
        soft = "keep" if kind == "wall plant" else "lamp"
        if kind == "black candle":
            file, pid, name, height = spec
            side, front = pieces(load(file), (2, 1))[:2]
            hand = ""
        else:
            front, side, pid, name, height, hand = spec
            front, side = load(front), load(side)
        art, spot, scale = shrink(front, height, soft)
        edge, edge_spot, _ = shrink(side, height, soft, scale)
        edge.save(OUT / f"{pid}_edge.png")
        extras = {"wall": True, "edge": True, "right": hand == "right"}
        if spot:
            extras |= {"glow": edge_spot, "glow_front": spot}
        put(pid, name, "plant" if kind == "wall plant" else "light", art, extras)
    else:
        sheet, category, rows, listed = spec
        for art, (pid, name, height, extras) in zip(pieces(load(sheet), rows), listed, strict=True):
            small, spot, _ = shrink(art, height, extras.get("soft", "keep"))
            extras = {k: v for k, v in extras.items() if k != "soft"}
            if "top" in extras:
                extras["top"] = round(extras["top"] * small.height)
            if pid in EXTRA_LIGHTS:
                extras["glow"] = spot or (0, -round(small.height * 0.85))
            put(pid, name, "light" if pid in EXTRA_LIGHTS else category, small, extras)
    return done


def tasks() -> list:
    plants = "plants_drafts/Static Tempt Plants"
    out = [("lamp", "lamps", s) for s in FLOOR_LAMPS] + [("ceiling", "lamps/hanging lights", s) for s in CEILING]
    out += [("wall lamp", "lamps/wall lights", s) for s in WALL_LAMPS] + [("black candle", "lamps/wall lights", BLACK_CANDLE)]
    out += [("wall plant", plants + "/wall plants", s) for s in WALL_PLANTS] + [("plant", plants, s) for s in PLANTS]
    return out + [("sheet", folder, (sheet, cat, rows, listed)) for sheet, (folder, cat, rows, listed) in SHEETS.items()]


def entry(pid: str, name: str, category: str, x: dict, n: int, lead: str, set_name: str) -> str:
    """One find for den_catalog.gd, in the shape den_progression.py reads."""
    height = x["size"][1]
    parts = [f'"texture": "{RES}{pid}.png"']
    if x.get("edge"):
        parts.append(f'"edge_texture": "{RES}{pid}_edge.png"')
    if x.get("right"):
        parts.append('"edge_drawn_right": true')
    tail = []
    if x.get("ceiling"):
        tail.append('"mount": "ceiling"')
    elif x.get("wall"):
        tail.append(f'"mount": "wall", "default_y": {min(300, 120 + height + (n * 37) % 60)}.0')
    if x.get("surface"):
        tail.append(f'"surface": true, "surface_inset": {x["top"]}')
    for key in ("glow", "glow_front"):
        if x.get(key):
            tail.append(f'"{key}": Vector2({x[key][0]}, {x[key][1]})')
    if set_name:
        tail.append(f'"set": "{set_name}"')
    if lead:
        tail.append(f'"with": "{lead}"')
    tail.append(f'"category": "{category}"')
    return (f'\t{{"id": "{pid}", "name": "{name}", "unlock_min": 0, "default_x": {250 + (n * 353) % 1420}.0,\n'
            f'\t\t{", ".join(parts)},\n\t\t{", ".join(tail)}}},')


def write_catalog(found: dict) -> None:
    """Slip the new finds in among the old ones, evenly and mixed by kind, then let
    den_progression.py put the times on. Finds already listed are left as they are."""
    import den_progression as ladder
    text = CATALOG.read_text(encoding="utf-8")
    head, old, tail = ladder.parse(text)
    have = {e["id"] for e in old}
    if have & set(found):
        raise SystemExit("some of these finds are in the catalog already")
    member = {}
    for title, ids in SETS.values():
        ids = ids.split()
        for i in ids:
            assert i in found and i not in member, i
            member[i] = (ids[0], title)
    comforts = [i for i, f in found.items() if f[1] == "comfort" and i not in member]
    assert not comforts, f"not in a set: {comforts}"
    order = {k: n for n, k in enumerate(found)}
    singles: dict[str, list] = {}
    for i, f in found.items():
        if i not in member or member[i][0] == i:
            singles.setdefault("set" if i in member else f[1] + ("c" if f[2].get("ceiling") else "s" if f[2].get("wall") else ""), []).append(i)
    # Sheets hold six of a kind, so step through each group rather than take it in order.
    spread = []
    for name, ids in singles.items():
        step = next(s for s in (7, 11, 13) if np.gcd(s, len(ids)) == 1)
        spread += [((k + 0.5) / len(ids), name, ids[(k * step) % len(ids)]) for k in range(len(ids))]
    rewards = [i for _, _, i in sorted(spread)]
    blocks, first = [], 8  # the opening finds stay as they are
    where = {}
    for k, i in enumerate(rewards):
        where.setdefault(first + int((k + 0.5) / len(rewards) * (len(old) - first)), []).append(i)
    for n, e in enumerate(old):
        blocks.append(e["block"])
        for i in where.get(n, []):
            title = member[i][1] if i in member else ""
            blocks.append(entry(i, *found[i], order[i], "", title))
            blocks += [entry(j, *found[j], order[j], i, "") for j in member if member[j][0] == i and j != i]
    CATALOG.write_text(head + "\n".join(blocks) + tail, encoding="utf-8")
    print(f"{len(found)} finds in {len(rewards)} rewards added; now run den_progression.py --keep-order")


def constellation() -> None:
    """Her starry wallpaper is painted for a narrower room. It's one pattern repeating every
    1988 pixels, so it carries on across ours, with the corners and skirting redrawn."""
    src = ROOT / "assets/background/backgrounds"
    im = Image.open(src / "Constellation Wallpaper_Clean.png").convert("RGB")
    s = 701 / 881
    im = im.resize((round(im.width * s), round(im.height * s)), Image.LANCZOS)
    a = np.asarray(im)
    period, start, wall = round(1988 * s), round(352 * s), round(842 * s)
    skirt = a[wall:703, 900]
    out = np.zeros((1088, 3904, 3), np.uint8)
    cols = (np.arange(3904) - 369 + round(336 * s) - start) % period + start
    out[:wall] = a[:wall][:, cols]
    quiet = a[wall - 26:wall - 2][:, cols]
    for y in range(wall, 1088, 24):  # the side walls go on down; the pattern's quiet last rows do for that
        n = min(24, 1088 - y)
        out[y:y + n] = np.roll(quiet, y * 131 % 1571, axis=1)[:n]  # shifted, so the dots don't line up
    for x in range(3904):
        foot = 701 + (0 if 369 <= x <= 3448 else (369 - x) * 165 / 369 if x < 369 else (x - 3448) * 195 / 456)
        top = round(foot) - (701 - wall)
        shade = 1.0 if 369 <= x <= 3448 else 0.86
        out[top:top + len(skirt), x] = skirt * shade
    for x in (369, 3448):
        out[:wall, x - 1:x + 1] = (58, 44, 36)
    Image.fromarray(out).save(src / "Constellation Wallpaper_Room.png")


def main() -> None:
    sys.path.insert(0, str(ROOT / "tools"))
    OUT.mkdir(parents=True, exist_ok=True)
    found = {}
    with ProcessPoolExecutor(8) as pool:
        for done in pool.map(job, tasks()):
            for pid, name, category, extras in done:
                assert pid not in found, pid
                found[pid] = (name, category, extras)
    print(len(found), "pieces")
    if "--catalog" in sys.argv:
        write_catalog(found)
    if "--wall" in sys.argv:
        constellation()


if __name__ == "__main__":
    main()
    if "--dry-run" not in sys.argv:
        import harmonise
        harmonise.run()  # onto the den's one look; see context/den-art-style.md
