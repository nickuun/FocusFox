# Wiring in Kayleigh's December 25-27 art

Status: steps 1-7 are built (2026-12-27). What's left is the questions for Kayleigh and the
"Later" list. `tools/drop_2026_12_27.py` holds the table of all 239 pieces: names, sizes,
sets, light spots. Run it to cut the art again after changing a source picture.

## What arrived

| Group | Pieces | Where they go | State of the art |
|---|---|---|---|
| Floor and table lamps | 17 | floor; the small ones on tables and shelves | ready |
| Hanging lights | 20 | the ceiling, which the den can't do yet | ready |
| Wall lamps | 20 | walls | 18 have both views, 2 need work |
| Bookcases | 6 | floor | ready, on one sheet |
| Shelves | 18 | back wall | front views only |
| Coffee tables, side tables | 18 + 12 | floor, things stand on them | ready, on sheets |
| Lounge deco, sculptures, trays | 99 | tables, shelves, floor | ready, on sheets |
| Desk plants | 16 | tables, shelves, floor (one hangs) | ready, some on sheets |
| Wall plants | 7 | walls | both views |
| Tapestries | 6 | back wall | ready, on one sheet |
| Constellation wallpaper | 1 | wall | already clean, no painted window |

About 239 new finds and a wallpaper. The den had 160 finds before it.

## Questions for Kayleigh

1. `Tripod Floor Lamp (with a pleated empire shade).png` is the Candle Post Lantern picture
   again, pixel for pixel. Is the tripod lamp saved somewhere else?
2. `Industrial Pipe Wall Lantern` has `_02` and `_Side View 03`, both turned to the side.
   Is there a front view?
3. The black wall candle is one sheet with both views and small captions. We can cut that
   ourselves, unless you'd rather export the two pictures.
4. The shelves have no side-wall view. Do you want to draw them, or should we make drafts
   from your fronts, as we did for the first four shelves?
5. The hot chocolate mug has a version without steam, and so do the six in deco 15. Are
   those for animated steam?

## How 400 finds are earned

**Built as suggested below:** small deco and desk plants come in themed sets, everything else
is single. That makes 308 rewards. The last arrives at 201.6 hours, and on average there is
one about every 40 minutes. The numbers are at the top of `tools/den_progression.py`.

A player who already has finds and is suddenly owed more than four gets them in the drawer,
with one banner, so an update never fills a room they've arranged.

What was weighed up:

The last find arrives at 11,963 focus minutes, about 199 hours. Carrying on at the same pace
would put the last new one past 500 hours.

**Suggested:** give the small pieces (deco and desk plants) out in sets. One find brings home
a themed set of three to six (the fondue night, the sculptures, the mugs), and lamps and
furniture stay single. That is about 150 new rewards instead of 239, spread among the
existing ones so new things turn up from the first week, with shorter gaps late on so the
last one doesn't drift too far past 200 hours. Finds a player already has never vanish.

The other choice is one find each, with shorter gaps. It is simpler to build, but each find
feels smaller.

## Steps

**1. Bring `main` into `dev`.** Commit the current `dev` work first. Only `den_catalog.gd`
changed on both sides, one line on hers (rigged plants moved to `plants_older`). Check that
the aloe, snake plant and plant 06 still sway.

**2. One importer for the sheets.** Cut each sheet into its pieces, name them from a list we
write once, and size them. Every piece needs a height that suits the fox and the room, so we
review one contact sheet per group beside the fox before anything goes in the game.

**3. The pieces the den can already hold.** Constellation wallpaper, tapestries, bookcases,
tables, desk plants, deco. Tables and bookcases get a flat top that things stand on.

**4. Lamps.** The art is painted switched on, with a soft glow round it. The den makes its own
light after dark, so the importer removes the painted glow and beams, and each lamp gets a
light spot. By day the shade would still look lit; making day versions by toning down the
shade is worth trying on three lamps first. Wall lamps use both views. Most have the wall
plate on the left, a few on the right, so each is marked.

**5. Hanging lights.** New: a find that hangs from the ceiling. It slides left and right along
the top of the room, sways when let go, and lights the room below. It needs its own layer in
front of the wall pieces and behind the floor ones.

**6. Wall plants and new shelves.** Plants use both views. Shelves stay on the back wall until
they have side views; then they work on the side walls like the first ones.

**7. Rewards.** Add the finds to the ladder once the question above is settled, then check
that old saves keep everything.

**Later:** steam for the mugs and teapots, flickering candles, and sway for the new plants.

## Order

Steps 1-3 make the biggest visible difference for the least new code. Step 5 is the only one
that needs a new kind of find. For the trailer, steps 1-4 would be enough to dress the rooms
with the new art.
