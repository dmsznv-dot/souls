# Third-party asset credits

## Animation

Six clips from Quaternius Universal Animation Library Standard are retargeted in `assets/animations/quaternius_humanoid.res`, and 22 further clips from Universal Animation Library Standard and Universal Animation Library 2 Standard in `assets/animations/quaternius_extra.res`, all under CC0 1.0 Universal. [Motion sources](docs/motion-sources.md) lists the clips, the original and mirrored sources, and the license.

## Environment

Kenney created the models below and released these packs under Creative Commons CC0 1.0 Universal. The project redistributes the listed GLB files under that dedication. A local copy of its legal text is in [assets/environment/CC0-1.0.txt](assets/environment/CC0-1.0.txt).

| Pack | Files under `assets/environment/` | Use in the game |
| --- | --- | --- |
| [Modular Dungeon Kit](https://kenney.nl/assets/modular-dungeon-kit) | `modular-dungeon-kit/gate.glb`, `modular-dungeon-kit/template-floor.glb`, `modular-dungeon-kit/template-wall-half.glb` | Return gate, memorial terraces and burial walls |
| [Graveyard Kit](https://kenney.nl/assets/graveyard-kit) | `graveyard-kit/` (the whole kit with `Textures/colormap.png`; `iron-fence`, `gravestone-decorative` and `urn-round` are the earlier copies) | Cloister railings, weathered memorials and urns; the Barrow Downs' graves, borders, crypts, the great crypt, fire baskets and lamp posts |
| [Prototype Kit](https://kenney.nl/assets/prototype-kit) | `prototype-kit/column-rounded-low.glb` | Scale reference retained as a pair of urn supports |
| [Retro Fantasy Kit](https://kenney.nl/assets/retro-fantasy-kit) 2.0 | `retro-fantasy-kit/` (the whole kit with its `Textures/`) | The Ashen Hamlet's walls, windows, roofs, beams, floors, stairs, parapets, gate wall, barrels and crates |
| [Castle Kit](https://kenney.nl/assets/castle-kit) 2.0 | `castle-kit/flag-banner-long.glb` and five more pieces (door, gate, metal gate, short and wide flags) with `Textures/colormap.png` | The hamlet's banners (the rest is kept for later zones) |
| [Furniture Kit](https://kenney.nl/assets/furniture-kit) 2.0 | `furniture-kit/`: beds, bunk bed, benches, bookcases (open, closed, wide, low), chairs, tables, side tables, bar counter and stools, coat rack, rugs, books, pillow | Furniture inside the hamlet's barracks, tavern and home |
| [Fantasy Town Kit](https://kenney.nl/assets/fantasy-town-kit) 2.0 | `fantasy-town-kit/` (the whole kit with `Textures/colormap.png`) | The hamlet's carts, market stalls, stools and lantern posts (the rest is kept for later zones) |

The Retro Fantasy, Castle, Furniture, Fantasy Town and (full) Graveyard kits were downloaded from kenney.nl; each folder keeps the kit's `License.txt`. Their materials are copied at run time, darkened, switched to nearest filtering and the project's toon light; the files are unchanged.

The Modular Dungeon GLBs came from the [aya-assets snapshot](https://github.com/alexan11111/aya-assets/tree/20cbf1b40c4d55f31039cd9c546ebbb4ad99e3d1/kenney/modular-dungeon-kit). Their source filenames have the prefix `modular-dungeon-kit--`. The Graveyard and Prototype files came from the [tge-assets snapshot](https://github.com/Hidencod/tge-assets/tree/e5bd31ec8b339b25d66dd5816a21dd517bd1ae87/packs). The GLBs retain their original embedded colormaps. Godot uses project-authored limestone, aged iron and old bronze materials to match the surrounding ruin.

The ash paving, ruined aqueducts, eclipse shrine, garden walls, horizon and lanterns in `outer_ruins.glb` are original geometry created for this project.

## Audio

All sound effects, ambience, music and foe voices in `assets/audio/` are original and synthesized from code by `tools/audio/generate_audio.py`, `tools/audio/generate_music.py`, `tools/audio/generate_voices.py` and `tools/audio/generate_flask.py`. No recorded samples or third-party audio are used.

## Fonts

`assets/fonts/tiny5.ttf` is Tiny5, Copyright 2022-2024 The Tiny5 Project Authors (https://github.com/Gissio/font_tiny5), under the SIL Open Font License 1.1 (`assets/fonts/Tiny5-OFL.txt`; no Reserved Font Name is declared). This copy merges the latin, latin-ext, cyrillic and cyrillic-ext subsets into one file and adds four pixel glyphs drawn for this project on the font's grid: ✕ (U+2715), ○ (U+25CB), △ (U+25B3) and □ (U+25A1), for the PlayStation button names.
