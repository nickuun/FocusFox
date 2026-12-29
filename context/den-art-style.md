# Den art style: making everything look like it belongs with the fox

Written 2026-12-29. The fox at his normal size is the standard. Everything else in the room
should look like it was drawn by the same hand, at the same pixel size.

**The short version:** keep painting full size, the way you do now. The import shrinks your
art and brings it to this look by itself. What helps most is picking shapes that still read
when they're small.

## The look

| | Rule |
|---|---|
| **Pixel size** | One size everywhere: the fox's. No finer walls, no chunkier shelves. |
| **Outline** | A thin, warm, near-black line all the way round anything that stands or hangs. Rugs don't have one. |
| **Colours** | About 20 for each item, plus a few for small bright details. |
| **Shading** | Clear, flat patches of light and dark rather than soft blends or fine texture. |

## What the import does for you

- Puts walls, floors, windows and shelves on the fox's pixel size
- Flattens faint paint texture, but keeps real lines, such as the gaps between books
- Cuts the colours down and protects small accents
- Adds the outline
- Uses the same colours for an item's front and side views, and for every frame of an animation

It never changes how big an item is.

## What it can't fix, so it helps to paint for it

- **Fine detail.** A mug is about 40 pixels tall in the room. Fewer, bigger shapes read better
  than lots of tiny ones.
- **Pale things on pale walls.** Give them some darker shading of their own.
- **Wispy plants.** Slightly fatter leaves and stems survive being shrunk.
- **Busy wallpapers.** Low contrast keeps the eye on the fox.

## Sizes

Heights in the room, in pixels. The fox is about **183** tall standing up.

| Item | Height now |
|---|---|
| Mug | 40-58 |
| Table lamp | 46-74 |
| Fireplace | 102-146 for the brick and gothic ones |
| Armchair | 110 |
| Sofa | 124-144 |
| Floor lamp | 122-172 |
| Bookcase | 149-200 |

These look out of step and still need a decision: the first little desk plant (96, nearly as
tall as the brick fireplace) and the cosy bookshelf (149, when other bookcases are 176-200).

## For whoever runs the import

- The importers finish by running `tools/harmonise.py`. After adding an item to
  `src/world/den_catalog.gd`, run `python tools/harmonise.py` once more.
- `--check` lists anything not done yet. `--redo` rebuilds everything from the originals in
  git, for when the settings at the top of the file change.
