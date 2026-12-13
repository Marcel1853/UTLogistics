# Graphics

How UTL's images are made. The tools are in [`tools/grafik/`](../tools/grafik).

**Important:** images from the game belong to Wube Software. They are only a visual reference and go neither into the repository nor into the mod. UTL uses existing
game images by reference (`__base__/…`). Everything new has to be original work.

## Train stop and outputs (Blender)

The models are created by script in Blender 5, there is no model file in the repository. A Python script with Pillow then turns the renders into the game images.

```
blender -b --factory-startup --python tools/grafik/render_stop.py -- <render_folder>
python3 tools/grafik/sprites.py <render_folder> <target_folder> utl-train-stop

blender -b --factory-startup --python tools/grafik/render_output.py -- <render_folder> station
python3 tools/grafik/sprites.py <render_folder> <target_folder> utl-station-output
```

| File | Purpose |
|---|---|
| `utl_stop_model.py`, `utl_output_model.py` | models, dimensions in Factorio tiles |
| `materials.py` | metal, paint, rust |
| `rig.py` | camera, light, shadow; passes for colour, mask, shadow, top layer |
| `sprites.py` | crops, writes the PNGs, a Lua table and a preview |
| `live_stop.py` | look at the model in an open Blender before rendering |
| `signals.py` | draws the flat signal icons, without Blender |
| `readme_preview.py` | preview image from the finished game images |

One direction and a few samples are enough for trying things out: `--nur north --samples 16`.

## Rules for sprites

- Camera at an angle from above, orthographic. Edges are parallel to the image border, no diamond view.
- 64 pixels per tile, in the game with `scale = 0.5`.
- Light from the top left, shadow to the right, the shadow as an image of its own.
- All four directions are the same model, only rotated.
- Whatever gets the station colour is neutral grey and is also in the mask.
- Mostly bare, dark metal. Colour only on a few surfaces and muted, at most one or two small lights.
- Parts above the rail belong in the top layer, otherwise trains drive over them instead of under them.

## Rules for icons

- Signals: flat light grey shape, thick almost black outline, at most two elements, readable at 16 pixels.
- Sizes 64, 32, 16 and 8 side by side in one image (120 × 64, `mipmap_count = 4`).
- Leave room at the bottom right for the extra symbol. It is added in Lua as a game signal.
- Check every icon beside one from the game, at 64 and at 32 pixels.

## Drafts with an image AI

Good for ideas, usually not for finished game images. What has worked:

- One object per image. No overviews, no text in the image.
- Plain background `#808080`, otherwise the object can't be cut out.
- Describe the shape, not the subject. "Train stop" gives you a platform with a roof otherwise.
- Only create the north view.
- If an image doesn't fit, request a new one instead of fixing it.
