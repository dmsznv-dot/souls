# Performance

Target: 60 fps on a base M1 and on a GTX 1080 Ti, with quality settings allowed to give way.
The project renders with the Compatibility renderer (OpenGL).

## Measuring

`tools/bench/bench.tscn` plays the expedition without input: the court is won, the forest
streams in behind the gate, the hero walks through the eclipse, along the forest road, over the
crossing and through the belfry. Vsync is off, so the numbers show how long a frame really
takes. The hero cannot die; foes fight as usual.

- Editor: open `tools/bench/bench.tscn`, Run Current Scene.
- Command line: `<godot> --path <project> res://tools/bench/bench.tscn`
  (add `-- --no-warmup` to compare without the shader warm-up).

The report (console and `user://bench.txt`) gives per stretch: frames, average, p50/p95/p99,
max, frames over 20 and 33 ms, the renderer's CPU and GPU time, draw calls and shader programs
compiled during the stretch, then the slowest frames with what was marked in them
(`Perf.mark`, see `scenes/debug/perf_marks.gd`). Hitches in normal play still go to
`user://hitches.log` (F4 shows the overlay).

First-run shader compilation only shows with empty caches: delete `user://shader_cache`
(macOS: `~/Library/Application Support/Godot/app_userdata/souls/shader_cache`) and, if possible,
the driver's own shader cache.

## NPC comparison

Run the three courtyard fixtures on the same machine with the Compatibility renderer.
Each fixture uses the same camera and hero route, warms up for six seconds and samples
fifteen seconds with VSync disabled. Check the actual viewport in the JSON before comparing
runs. The fixture fails if its expected fighters or mobile lights drop out of the sample.

```sh
tools/bench/npc_all.sh /path/to/godot /path/to/after
# Use a separately imported 207b0f5 checkout with the benchmark and profiling hooks
# copied in. Keep its gameplay unchanged.
PROJECT_PATH=/path/to/baseline tools/bench/npc_all.sh /path/to/godot /path/to/before
```

The JSON gives P95 wall-clock frame time, timing for the underlying duelist rigs, timing for
foot IK and the number of visible mobile fires. Pose time includes IK. Frame time also
includes other work such as placing the Grown's grafts. Measure each profile against the
16.7 ms limit or a maximum increase of 10% from its baseline.

The matched runs used Godot 4.7.2, an Apple M3 Pro and an actual 1280×720 viewport.
All three met the 16.7 ms target. All eight foes stayed engaged, the Grown stayed
within 8.64 m of the camera, and both handheld fires stayed lit.

| Fixture | Frame P95, ms, before → after | Pose P95, ms, before → after | Foot IK P95, ms, before → after | Mobile fires |
| --- | ---: | ---: | ---: | ---: |
| Eight foes | 9.936 → 9.644 | 0.644 → 0.660 | 0.094 → 0.095 | 0 |
| Close Grown | 7.852 → 7.879 | 0.289 → 0.109 | 0.030 → 0.016 | 0 |
| Two torches | 6.644 → 6.331 | 0.217 → 0.244 | 0.027 → 0.029 | 2 |

Matched results with the NPC changes in the same viewport:

| Fixture | Frame P95, ms | Pose P95, ms | Foot IK P95, ms | Mobile fires |
| --- | ---: | ---: | ---: | ---: |
| Eight foes | 9.644 | 0.660 | 0.095 | 0 |
| Close Grown | 7.879 | 0.109 | 0.016 | 0 |
| Two torches | 6.331 | 0.244 | 0.029 | 2 |

### Movement recordings

Both cameras run the same 355-frame route at 30 fps and output a 640×360 MP4 and stance
metrics for each family. The historical baseline uses `563da1e`, which adds the recorder's
scripted motion directly after `2553183`. Watchman and hooker use `207b0f5` as their baseline.

```sh
tools/records/record_all.sh /path/to/godot /path/to/after
KINDS="watchman hooker" tools/records/record_all.sh /path/to/godot /path/to/after
```

| Family | Baseline max stance slip, m |
| --- | ---: |
| Husk | 0.144 |
| Spearman | 0.292 |
| Crawler | 0.071 |
| Brute | 0.260 |
| Torch watchman | 0.000 |
| Ash hooker | 0.000 |

### Voice recordings

```sh
tools/records/record_voice_routes.sh /path/to/godot /path/to/voice-takes
```

The scripted routes take 135 seconds each in real time. They write the game's stereo mix,
the Music, MobVoice and MobVoiceMuffled stems, and a timestamped pool journal. Use the stems
and journal to check peaks, left/right placement and music masking. The mix includes the
master bus limiter. A short duel smoke test captured seven right-of-camera cues and the
voice stem was 2.47 dB louder on the right by RMS. The mix peaked at −0.8 dBFS.

## What keeps frames even

| Area | What happens |
| --- | --- |
| Gate opening | The ruins join one foe per frame; dressing, navigation (on a worker thread) and lighting follow over the next frames; crackle on the torches is added a few voices per frame. The forest starts streaming a frame later. |
| Forest streaming | Already sliced at about 3 ms a frame; the zones' foes are no longer spawned twice at the end; the forest's foe scenes and its score are read from disk on worker threads when the gate opens. |
| Portal | Under the opaque veil the hand-over is spread over frames: environment and moon, music, weather, then the shader warm-up; the ruins are freed (the way back is closed). |
| Zones | Built on approach (crossing within 100 m, belfry within 110 m) and freed when far behind (150 / 160 m), never while the player is inside or while the belfry is the place to rise. Building is paced: the layout hands back the frame after about 2.5 ms, detail geometry is built on a worker thread and attached one region per frame, navigation bakes on a worker thread and is settled onto the floor a slice at a time, foes spawn one per frame. |

## Shader warm-up

OpenGL compiles a shader the first time something drawn with it reaches the screen; Godot keeps
compiled programs in `user://shader_cache`, and drivers keep their own caches, so this bites on a
first run (new machine, new driver, new build). `scenes/fx/shader_warmup.gd` gathers one of
everything that can need its own shader (material and vertex layout, multimesh layouts,
particles) plus one stand-in of each foe, and draws them for three frames in a 64 x 64
SubViewport that shares the world, on a render layer the player's camera does not see: by a
fire and in the dark, since lights change the shader variant. It runs under the portal's veil
for the forest and both zones (zones contribute small samples, kept alive so their shaders are
not freed before the zones are built), and at the level's start for the ruins.

## Measured (this container, 4 vCPU, software OpenGL; relative numbers only)

CPU only (headless), before -> after, worst frame per stretch:

| Stretch | Before | After |
| --- | --- | --- |
| Gate opening and streaming | 63 ms (ruins 54 ms in one frame) and 53 ms (end of the forest's build) | about 20 ms |
| Portal | 40 ms | 36-55 ms, all under the opaque veil |
| Forest / crossing / belfry | 22-29 ms | 18-20 ms, an occasional 22-40 ms frame on entering the crossing (not traced yet) |

With rendering and both caches empty (a first run), the forest stretch's p99 went from 487 ms to
337 ms with the warm-up (software rendering: about 300 ms a frame, so only the spikes above that
matter). The gate opening still stalls on a first run (several seconds in software rendering)
as the ruins' foes first appear; the warm-up at the start has not removed it yet.

## Not done

- Baking procedural content into files. Streaming the forest takes about 255 frames (4 s) while
  the player fights through the ruins and no longer causes hitches, so baking would mainly make
  it faster, which nobody sees yet. It becomes worth it with bigger areas or loading screens to
  shorten; until then it would add the risk of baked files falling out of step with the
  generators.
- Quality presets (render scale, shadows, particle density, draw distance).
- Lower update rates for far foes (AI, animation).

## Light budget

The Compatibility renderer draws at most 32 positional lights a frame
(`rendering/limits/opengl/max_renderable_lights`) and 8 per mesh, and drops the rest in no
useful order ([Godot: lights and shadows](https://docs.godotengine.org/en/4.2/tutorials/3d/lights_and_shadows.html)).
With the Thornwood and the Barrow Downs loaded the scene holds 65 (28 grave fires alone), so a
fire beside the hero could light neither him nor the ground. `scenes/fx/light_budget.gd`
(autoload `LightBudget`) ranks every omni and spot light that wants to be on by distance to the
camera (a wider light ranks a little nearer; a light already on keeps its place against a rival
2 m nearer) and keeps the nearest 28 drawn, five times a second; the far ones are deep in the
fog. Owners say whether a light wants to be on through `LightBudget.set_wanted()` (a fire that
is out), so the owner and the budget never fight over `visible`. Terrain and merged detail are
already cut into regions so no mesh needs more than 8.

Every visible source now casts light: every burning window in the hamlet (only the first five
did), lit windows, the hanging lantern, the crossing's post lamps and every cluster of candles
(`ZoneDetail.light_point`, with the lantern flicker). `tests/lights.gd` checks that the lights
drawn stay within the budget and that every light within 14 m of the camera is drawn.
