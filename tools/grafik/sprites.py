# Turns the renders of rig.py into finished Factorio pictures (normal Python with Pillow, without Blender):
#   python3 tools/grafik/sprites.py <render_folder> <target_folder> <name> [--tint RRGGBB] [--versatz X Y]
# --versatz: move the model by X/Y tiles afterwards (Blender axes, direction north; Y = to the north) – without
# rendering again, only via shift and the wire connection points.
# Per direction: <name>-<direction>.png, -mask.png, -shadow.png (lower layer, cropped together) and – if
# the pass "top" has been rendered – -top.png, -top-mask.png (upper layer: only arm and lamps, the game
# draws it above trains). Plus <name>.lua with animations / top_animations (Animation4Way as for the
# vanilla train stop) and vorschau.png (all directions on ground, mask tinted with --tint).
#
# Colour mask by the vanilla rule (Friday Facts #218): what gets the station colour is neutral grey in the picture.
# There the mask contains half the brightness of this grey; the game puts the colour on top with half opacity
# (picture × 0.5 + mask × colour). So with white the grey stays unchanged, any other colour tints it –
# the station colour can still be chosen freely in the game as usual (apply_runtime_tint).
import json
import math
import os
import sys

from PIL import Image, ImageChops, ImageFilter

DIRECTIONS = ("north", "east", "south", "west")
TILE_PX = 64
SHADOW_FLOOR = 14  # weaker shadow opacity (of 255) counts as noise


def load(render_dir, kind, direction, framing, source=None):
    """Load a render, undo the squashed height (ground square again) and scale it down to 64 px per tile.
    source: another pass as a file that is treated like kind (e.g. "top" as coverage like "mask")."""
    im = Image.open(os.path.join(render_dir, f"{source or kind}_{direction}.png")).convert("RGBA")
    size = (round(framing["width"] * TILE_PX), round(framing["height"] * TILE_PX))
    im = im.resize(size, Image.LANCZOS)  # Pillow calculates RGBA with premultiplied alpha
    if kind == "color":
        # Factorio graphics are crisp: sharpen edges slightly after scaling down
        im = im.filter(ImageFilter.UnsharpMask(radius=1.2, percent=70, threshold=2))
    if kind == "shadow":
        # Factorio colours shadows itself: only the opacity counts; remove the base noise of the sky light
        black = Image.new("RGBA", im.size, (0, 0, 0, 0))
        black.putalpha(im.getchannel("A").point(lambda a: 0 if a < SHADOW_FLOOR else a))
        im = black
    elif kind == "mask":
        # the render mask only shows where the colour goes (coverage); tint_mask() sets the brightness
        cover = ImageChops.multiply(im.convert("L"), im.getchannel("A"))
        im = Image.merge("RGBA", (cover, cover, cover, cover))
    return im


def tint_mask(color, cover):
    """Mask according to Friday Facts #218: half the brightness of the grey picture, only where the colour goes."""
    cover = cover.getchannel("A")
    half = color.convert("L").point(lambda v: v // 2)
    grey = ImageChops.multiply(half, cover)
    return Image.merge("RGBA", (grey, grey, grey, cover))


def bbox(images):
    boxes = [im.getchannel("A").point(lambda a: 255 if a > 2 else 0).getbbox() for im in images]
    boxes = [b for b in boxes if b]
    return (min(b[0] for b in boxes), min(b[1] for b in boxes), max(b[2] for b in boxes), max(b[3] for b in boxes))


def lua_layer(path, im, shift, extra):
    fields = [f'filename = "{path}"', f"width = {im.width}", f"height = {im.height}",
              f"shift = {{ {shift[0]:.4f}, {shift[1]:.4f} }}", "scale = 0.5"] + extra
    return "        { " + ", ".join(fields) + " },"


def masked(im, cover):
    """Picture only where cover covers (opacity multiplied)."""
    out = im.copy()
    out.putalpha(ImageChops.multiply(im.getchannel("A"), cover.getchannel("A")))
    return out


def write_layers(out_dir, name, d, layers, origin, lua):
    """Crop layers together, save them and append them as Lua lines; empty layers (e.g. a mask without
    station colour) are left out."""
    layers = [layer for layer in layers if layer[1].getchannel("A").getbbox()]
    box = bbox([im for _, im, _ in layers])
    for suffix, im, extra in layers:
        im = im.crop(box)
        file = f"{name}-{d}{suffix}.png"
        im.save(os.path.join(out_dir, file), optimize=True)
        # shift in tiles: centre of the picture relative to the origin (with scale 0.5, 64 px are one tile)
        shift = (((box[0] + box[2]) / 2 - origin[0]) / TILE_PX, ((box[1] + box[3]) / 2 - origin[1]) / TILE_PX)
        lua.append(lua_layer(f"__UTLogistics__/graphics/entity/{name}/{file}", im, shift, extra))


def offset_for(direction, offset):
    """Offset (Blender axes, model facing north) for a direction as a picture shift in tiles."""
    turns = DIRECTIONS.index(direction)
    angle = -turns * math.pi / 2
    x = offset[0] * math.cos(angle) - offset[1] * math.sin(angle)
    y = offset[0] * math.sin(angle) + offset[1] * math.cos(angle)
    return (x, -y)


def main(render_dir, out_dir, name, tint, offset=(0.0, 0.0)):
    os.makedirs(out_dir, exist_ok=True)
    bottom, top = [], []
    previews = []
    for d in DIRECTIONS:
        if not os.path.exists(os.path.join(render_dir, f"color_{d}.png")):
            continue
        with open(os.path.join(render_dir, f"framing_{d}.json")) as f:
            framing = json.load(f)
        # origin (ground centre of the model) in the scaled-down picture
        ox, oy = offset_for(d, offset)
        # origin in the picture; an offset moves the picture, so the origin the other way round
        origin = ((framing["width"] / 2 - framing.get("shift_x", 0) - ox) * TILE_PX,
                  (framing["height"] / 2 + framing["shift"] - oy) * TILE_PX)
        ims = {k: load(render_dir, k, d, framing) for k in ("color", "mask", "shadow")}
        ims["mask"] = tint_mask(ims["color"], ims["mask"])
        bottom.append(f"    {d} = {{ layers = {{")
        write_layers(out_dir, name, d, [("", ims["color"], []), ("-mask", ims["mask"], ["apply_runtime_tint = true"]),
                                        ("-shadow", ims["shadow"], ["draw_as_shadow = true"])], origin, bottom)
        bottom.append("    } },")
        if os.path.exists(os.path.join(render_dir, f"top_{d}.png")):
            cover = load(render_dir, "mask", d, framing, source="top")
            top.append(f"    {d} = {{ layers = {{")
            write_layers(out_dir, name, d, [("-top", masked(ims["color"], cover), []),
                                            ("-top-mask", masked(ims["mask"], cover), ["apply_runtime_tint = true"])],
                         origin, top)
            top.append("    } },")
        previews.append((d, ims))
    lua = ["-- Generated by tools/grafik/sprites.py – do not edit by hand.", "return {",
           "  animations = {"] + bottom + ["  },"]
    if top:
        lua += ["  top_animations = {"] + top + ["  },"]
    wires = wire_points(render_dir, offset)
    if wires:
        lua += ["  circuit_wire_connection_points = {"] + wires + ["  },"]
    lua.append("}")
    with open(os.path.join(out_dir, f"{name}.lua"), "w") as f:
        f.write("\n".join(lua) + "\n")
    preview(previews, os.path.join(out_dir, "vorschau.png"), tint)


def wire_points(render_dir, offset=(0.0, 0.0)):
    """Connection points of the signal wires from wires_<direction>.json (terminal tips in Blender coordinates, from
    render_output.py): in the picture a height z is z · cot(viewing angle) further up, the shadow of the tip is
    where the sunbeam through it hits the ground. Order as in Factorio: north, east, south, west."""
    lines = []
    for d in DIRECTIONS:
        path = os.path.join(render_dir, f"wires_{d}.json")
        if not os.path.exists(path):
            return []
        with open(path) as f:
            tips = json.load(f)
        with open(os.path.join(render_dir, f"framing_{d}.json")) as f:
            framing = json.load(f)
        lift = 1 / math.tan(math.radians(framing["elevation"]))
        sx, sy, sz = framing["sun"]

        def screen(x, y, z):
            return f"{{ {x:.4f}, {-y - z * lift:.4f} }}"

        def shadow(x, y, z):
            t = z / -sz  # beam down to the ground
            return f"{{ {x + sx * t:.4f}, {-(y + sy * t):.4f} }}"

        ox, oy = offset_for(d, offset)
        r, g = [(p[0] + ox, p[1] - oy, p[2]) for p in (tips["red"], tips["green"])]
        lines.append(f"    {{ wire = {{ red = {screen(*r)}, green = {screen(*g)} }}, "
                     f"shadow = {{ red = {shadow(*r)}, green = {shadow(*g)} }} }}, -- {d}")
    return lines


def preview(previews, path, tint):
    """All directions side by side on vanilla-like ground, mixed the way Factorio mixes the layers."""
    if not previews:
        return
    w = max(ims["color"].width for _, ims in previews) + 32
    h = max(ims["color"].height for _, ims in previews) + 32
    sheet = Image.new("RGBA", (w * len(previews), h), (92, 84, 64, 255))
    colour = tuple(int(tint[i:i + 2], 16) for i in (0, 2, 4))
    for n, (_, ims) in enumerate(previews):
        tile = Image.new("RGBA", (w, h), (0, 0, 0, 0))
        at = (16, 16)
        shadow = ims["shadow"].copy()
        shadow.putalpha(shadow.getchannel("A").point(lambda a: a * 0.6))
        tile.alpha_composite(shadow, at)
        tile.alpha_composite(ims["color"], at)
        # as in the game: below the mask picture × (1 − 0.5 × coverage) + mask × colour
        mask = ims["mask"]
        region = tile.crop((at[0], at[1], at[0] + mask.width, at[1] + mask.height))
        keep = mask.getchannel("A").point(lambda a: 255 - a // 2)
        grey = mask.getchannel("R")
        channels = [ImageChops.add(ImageChops.multiply(ch, keep), grey.point(lambda v, c=c: v * c // 255))
                    for ch, c in zip(region.convert("RGB").split(), colour)]
        mixed = Image.merge("RGB", channels).convert("RGBA")
        mixed.putalpha(region.getchannel("A"))
        tile.paste(mixed, at)
        sheet.alpha_composite(tile, (n * w, 0))
    sheet.save(path)


if __name__ == "__main__":
    a = sys.argv[1:]
    tint = a[a.index("--tint") + 1] if "--tint" in a else "4a90d9"
    offset = (0.0, 0.0)
    if "--versatz" in a:
        i = a.index("--versatz")
        offset = (float(a[i + 1]), float(a[i + 2]))
        a = a[:i] + a[i + 3:]
    a = [x for i, x in enumerate(a) if x != "--tint" and (i == 0 or a[i - 1] != "--tint")]
    if len(a) != 3:
        sys.exit("python3 sprites.py <render_ordner> <ziel_ordner> <name> [--tint RRGGBB] [--versatz X Y]")
    main(*a, tint, offset)
