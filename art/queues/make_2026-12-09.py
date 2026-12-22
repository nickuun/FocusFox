"""Writes the 2026-12-09 night queues (a fox, b den finds, c experiments, d filler). Rerun to regenerate."""
import json
from pathlib import Path
HERE = Path(__file__).parent
R = "art/forge/refs/"
PREFIX = {"wan": "Pixel art cartoon fox, side view facing left, flat solid green background, static camera, the fox stays in place, crisp flat colours, smooth natural motion. ",
          "edit": "Pixel art game sprite in exactly the same flat cel-shaded style, thick dark outlines and limited colours as the reference, on a flat solid chroma green background, full object visible, no floor shadow, no text. "}
PROP_WAN = "Pixel art game sprite, flat solid green background, static camera, the object stays exactly in place, crisp flat colours, gentle seamless looping motion. "
ANIM, MORE = [101, 202, 303], [404, 505]

def wan(name, prompt, start, end=None, frames=25, seeds=ANIM, reduce=None, **kw):
    j = {"name": name, "kind": "wan", "category": "animation", "start": start, "frames": frames, "prompt": prompt, "seeds": seeds,
         "reduce": reduce or {"character": "fox"}}
    if end: j["end"] = end
    j.update(kw); return j

def edit(name, prompt, image, ref=None, seeds=(1, 2), category="prop", reduce=None):
    j = {"name": name, "kind": "edit", "category": category, "image": image, "prompt": prompt, "seeds": list(seeds)}
    if ref: j["ref"] = ref
    if reduce: j["reduce"] = reduce
    return j

idle, sit, sleep, run, walk, play = (R + f"fox-{n}.png" for n in ("idle", "sit", "sleep", "run", "walk", "play"))
BACK = " Ends standing exactly as at the start."
FOX = [  # (name, prompt, start, end, reduce)
    ("f01-run-loop", "The fox runs in place in a smooth, continuous gallop cycle, legs reaching and gathering, tail streaming behind; a seamless loop.", run, run, None),
    ("f02-glance", "The fox turns its head to look over its shoulder towards the viewer's right, holds for a moment, then turns back." + BACK, idle, idle, None),
    ("f03-stand-to-sit", "The fox lowers its hindquarters and sits down neatly, tail curling around its feet.", idle, sit, None),
    ("f04-sit-to-stand", "The sitting fox stands up onto all four legs, tail lifting.", sit, idle, {"character": "fox", "anchor_height": 186}),
    ("f05-yawn-stretch", "The fox stretches forward with front legs out and rear up in a play-bow stretch, yawns widely, then stands back up." + BACK, idle, idle, None),
    ("f06-ear-scratch", "The fox lifts a hind leg and scratches behind its ear quickly, eyes squinting happily, then puts the leg down." + BACK, idle, idle, None),
    ("f07-groom-paw", "The fox lifts one front paw and licks it a few times, grooming, then puts the paw down." + BACK, idle, idle, None),
    ("f08-sneeze", "The fox scrunches its face, sneezes with a little jolt of its whole body, then shakes its head." + BACK, idle, idle, None),
    ("f09-sniff-air", "The fox raises its nose and sniffs the air curiously, whiskers twitching, ears forward." + BACK, idle, idle, None),
    ("f10-startle-hop", "The fox is startled, hops straight up with all four feet off the ground and ears up, lands and relaxes." + BACK, idle, idle, {"character": "fox", "fit_frame": 0}),
    ("f11-curl-to-sleep", "The fox turns around once, lies down and curls up into a sleeping ball with its tail over its nose, eyes closed.", idle, sleep, None),
    ("f12-wake-up", "The sleeping fox wakes, lifts its head, stands up and gives a little shake.", sleep, idle, {"character": "fox", "fit_frame": -1}),
    ("f13-tail-chase", "The fox playfully chases its own tail, spinning around in a quick circle, then stops facing left." + BACK, idle, idle, None),
    ("f14-play-bow", "The fox does an excited play bow, front low and tail wagging fast, bounces once." + BACK, idle, idle, None),
    ("f15-dig", "The fox digs at the ground with its front paws rapidly, head down, then looks up proudly." + BACK, idle, idle, None),
    ("f16-shake-off", "The fox shakes its whole body like a wet dog, fur and tail flicking, then settles." + BACK, idle, idle, None),
    ("f17-sit-look-around", "The sitting fox looks around slowly, blinks, ear twitch, then looks forward again; ends exactly as it began.", sit, sit, {"character": "fox", "anchor_height": 186}),
    ("f18-sleep-breathe", "The sleeping curled fox breathes slowly, its side rising and falling, an ear twitches once; a seamless loop.", sleep, sleep, {"character": "fox_low"}),
    ("f19-happy-wiggle", "The fox wiggles with joy, tail wagging hard, little hop on its front paws, smiling with eyes closed." + BACK, idle, idle, None),
    ("f20-pounce-land", "The fox crouches low, wiggles its rear, pounces forward and lands on its front paws, then stands up." + BACK, idle, idle, {"character": "fox", "fit_frame": 0}),
]
fox_jobs = [wan(n, p, s, e, reduce=r) for n, p, s, e, r in FOX]
fox_jobs += [
    edit("f21-play-noball-key", "Remove the ball entirely: same fox, same pose on its back with paws raised, but its paws are empty. Keep every other pixel the same.", play, seeds=(1, 2, 3), category="key"),
    wan("f21-play-noball", "The fox lies on its back and kicks its paws playfully in the air, wriggling happily; a seamless loop.", "@f21-play-noball-key", "@f21-play-noball-key", reduce={"character": "fox", "anchor_height": 142}),
    edit("f22-carry-key", "The same fox, walking, proudly carrying a small striped sock in its mouth.", walk, ref=[idle], seeds=(1, 2, 3), category="key"),
    wan("f22-carry-walk", "The fox trots in place carrying the sock in its mouth, a smooth seamless walk cycle, head held high.", "@f22-carry-key", "@f22-carry-key"),
]
FINDS = [("bookshelf", "a tall bookshelf full of books, with a candle and a small plant on top", 150),
         ("armchair", "a plump reading armchair with a folded throw blanket", 110),
         ("floor-lamp", "a tall standing floor lamp with a fabric shade", 160),
         ("record-player", "a record player on a small cabinet with records leaning against it", 110),
         ("cat-tree", "a carpeted climbing tree with platforms and a cosy hidey-hole, sized for a small fox", 150),
         ("side-table", "a small round side table with a teapot and two cups", 80),
         ("writing-desk", "a writing desk with a chair, an open notebook and a little desk lamp", 120),
         ("piano", "an upright piano with sheet music and a small vase", 140),
         ("grandfather-clock", "a grandfather clock with a pendulum", 170),
         ("toy-chest", "a wooden toy chest, lid open, with a ball of yarn and plush toys spilling out", 80),
         ("globe", "an antique globe on a wooden stand", 110),
         ("fox-bed", "a big round plush pet bed with a cushion, perfect for a small fox", 60)]
STYLES = [("cosy", "warm cosy cottage style, honey wood and knitted fabric"),
          ("gothic", "dark academia gothic style, dark carved wood, deep burgundy and brass"),
          ("modern", "clean modern minimalist style, pale wood, muted grey and sage")]
def find_jobs(seeds):
    return [edit(f"d-{k}-{s}", f"Replace the fireplace with {what}, {style}, front view, same pixel size, palette mood and outline style as image 1 and image 2.",
                 R + "find-fireplace.png", ref=[R + "find-couch.png"], seeds=seeds, reduce={"character": "find", "anchor_height": h})
            for k, what, h in FINDS for s, style in STYLES]
ANIMATED = [("lava-lamp", "a retro lava lamp on a little stool", 80, "The wax blobs inside the lava lamp rise and fall slowly, glowing softly."),
            ("aquarium", "a small aquarium on a wooden cabinet with plants and two orange fish", 110, "The fish swim slowly around the tank, plants sway, bubbles rise."),
            ("candles", "a cluster of lit candles of different heights on a tray", 60, "The candle flames flicker and dance gently."),
            ("wall-clock", "a pendulum wall clock with a carved wooden case", 110, "The pendulum swings smoothly side to side.")]
def animated_jobs(edit_seeds, wan_keys):
    out = []
    for k, what, h, motion in ANIMATED:
        out.append(edit(f"da-{k}-key", f"Replace the fireplace with {what}, front view, same pixel size and outline style as image 1 and image 2.",
                        R + "find-fireplace.png", ref=[R + "find-couch.png"], seeds=edit_seeds, category="key", reduce={"character": "find", "anchor_height": h}))
        for s in wan_keys:
            out.append(wan(f"da-{k}-loop-k{s}", PROP_WAN + motion + " Seamless loop.", f"@da-{k}-key-s{s}", f"@da-{k}-key-s{s}", frames=17, seeds=[101],
                           width=640, height=640, reduce={"character": "find", "anchor_height": h}))
    return out
PLANTS = [("monstera", "a monstera plant with big split leaves in a terracotta pot", 100),
          ("pearls", "a hanging basket of string-of-pearls trailing down", 100),
          ("lavender", "a pot of flowering lavender", 70),
          ("bonsai", "a little bonsai tree in a shallow blue dish", 60),
          ("pothos", "a trailing pothos in a hanging macrame planter", 100),
          ("sunflower", "a pot of three sunflowers", 110)]
def plant_jobs(edit_seeds, wan_keys):
    out = []
    for k, what, h in PLANTS:
        r = {"character": "plant", "anchor_height": h, "canvas": [160, 144]}
        out.append(edit(f"p-{k}-key", f"Replace the plant with {what}, same pixel size and outline style as image 1 and image 2.",
                        R + "plant-fiddle.png", ref=[R + "plant-cactus.png"], seeds=edit_seeds, category="key", reduce=r))
        for s in wan_keys:
            out.append(wan(f"p-{k}-sway-k{s}", PROP_WAN + "The leaves sway gently in a soft breeze. Seamless loop.", f"@p-{k}-key-s{s}", f"@p-{k}-key-s{s}",
                           frames=17, seeds=[101], width=512, height=768, reduce=r))
    return out
ICONS = ["a steaming coffee mug", "a crescent moon with stars", "an open book", "a basket of yarn balls", "a paw print medal on a ribbon",
         "a small flame for a streak", "a pine tree under snow", "a sleeping fox curled up", "a teacup with a heart", "a little golden trophy"]
def icon_jobs(seeds):
    return [edit(f"i-{n:02d}", f"A new achievement badge in exactly the same style, frame and size as image 1 and image 2, showing {what}.",
                 R + "icon-boop.png", ref=[R + "icon-zoomies.png"], seeds=seeds, category="icon", reduce={"character": "icon"})
            for n, what in enumerate(ICONS, 1)]
ACCESSORIES = [("scarf", "a cosy knitted striped scarf"), ("beanie", "a little knitted beanie with a pom-pom between its ears"),
               ("bandana", "a red bandana around its neck"), ("bow", "a big ribbon bow on one ear"),
               ("flower-crown", "a flower crown of small daisies"), ("glasses", "round reading glasses")]
def accessory_jobs(edit_seeds, wan_keys):
    out = []
    for k, what in ACCESSORIES:
        out.append(edit(f"x-{k}-key", f"The exact same fox in the exact same pose and colours, now wearing {what}. Change nothing else.",
                        idle, seeds=edit_seeds, category="character", reduce={"character": "fox_dressed"}))
        for s in wan_keys:
            out.append(wan(f"x-{k}-idle-k{s}", "The fox stands, breathing gently, swishes its tail once and blinks; a seamless loop.",
                           f"@x-{k}-key-s{s}", f"@x-{k}-key-s{s}", seeds=[101], reduce={"character": "fox_dressed"}))
    return out
JOURNAL = [("reading", "reading an open book held in its front paws"), ("writing", "holding a pencil and writing in a little journal"),
           ("waving", "waving one paw hello, smiling"), ("trophy", "proudly holding up a small golden trophy"),
           ("nap-book", "napping with its head resting on an open book"), ("tea", "holding a cup of tea with both paws, steam rising")]
def journal_jobs(seeds):
    return [edit(f"j-{k}", f"The exact same fox, same colours and art style, sitting and {what}.", sit, seeds=seeds, category="character",
                 reduce={"character": "fox_dressed", "anchor_height": 186}) for k, what in JOURNAL]

def write(letter, slug, title, jobs):
    batch = f"experiments-2026-12-09{letter}-{slug}"
    (HERE / f"2026-12-09{letter}-{slug}.json").write_text(json.dumps({"batch": batch, "title": title, "prefix": PREFIX, "jobs": jobs}, indent=1), encoding="utf-8")
    print(batch, len(jobs), "experiments,", sum(len(j["seeds"]) for j in jobs), "jobs")

write("a", "fox", "Fox: spec fixes (run loop, glance, stand-sit, roll without ball) and new idle moments, all joining idle_02 frame 1", fox_jobs)
write("b", "den-finds", "Den finds: 12 floor finds in three styles, 4 animated finds, 6 swaying plants", find_jobs([1]) + animated_jobs([1, 2, 3], [1, 2]) + plant_jobs([1, 2], [1]))
write("c", "experiments", "Experiments: coat accessories, achievement icons, journal fox poses", accessory_jobs([1, 2], [1]) + icon_jobs([1, 2]) + journal_jobs([1, 2]))
filler = [dict(j, seeds=MORE) for j in fox_jobs if j["kind"] == "wan"]
filler = [dict(j, start=j["start"].replace("@", "@experiments-2026-12-09a-fox/") + ("-s1" if j["start"].startswith("@") and "-s" not in j["start"] else ""),
               end=j["end"].replace("@", "@experiments-2026-12-09a-fox/") + ("-s1" if j["end"].startswith("@") and "-s" not in j["end"] else ""))
          if j["start"].startswith("@") else j for j in filler]
filler += find_jobs([2]) + [dict(j, seeds=[202]) for j in plant_jobs([1], [2])[1::2]] + icon_jobs([3]) + find_jobs([3])
for j in filler:
    for key in ("start", "end"):
        if isinstance(j.get(key), str) and j[key].startswith("@p-"):
            j[key] = "@experiments-2026-12-09b-den-finds/" + j[key][1:]
filler += [dict(j, seeds=[606, 707]) for j in filler if j["kind"] == "wan" and j["name"].startswith("f")]
filler += [dict(j, seeds=[3]) for j in accessory_jobs([3], []) + journal_jobs([3])]
filler += [dict(j, start=j["start"].replace("@", "@experiments-2026-12-09b-den-finds/"), end=j["end"].replace("@", "@experiments-2026-12-09b-den-finds/"))
           for j in animated_jobs([1], [3]) if j["kind"] == "wan"]
write("d", "more-seeds", "Filler until 06:30: two more seeds of every fox clip, then more find and icon seeds", filler)
