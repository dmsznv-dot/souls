# Night Grave

Night Grave is a 3D soulslike built in Godot 4.7.2 with GDScript, for Windows and macOS. The look draws on low-poly PS1 and Nintendo 64 games under a retro filter; the fights are about responsive movement, readable enemy attacks and bosses that reward learning their patterns. A dead soldier walks a road at night while the parts of himself he left behind — Anxiety, Apathy, Fear — sit by the fires and try to talk him out of going on ([story](docs/story.md)).

The game opens in the Ash Court against the Ash Gatekeeper. He reads your distance and his phase, never repeats a move back to back and mixes cuts, a three-blow string, a delayed overhead that punishes early rolls, a charging thrust after a backstep and a leaping slam with a landing shockwave; below half health he adds a full spin and a fan of ash bolts. Defeat him, approach the gate and press **E** or **A**: the seal burns away and a short bridge leads straight into the Outer Ruins. Nothing loads; the ruins stream in during the boss fight. Seven foes of five kinds hold the road to the shrine: the spearman and shieldbearer, slow ash husks and a bone sentry, and by the eclipse ring only a fast cinder crawler that pounces and backs off and the ashbound brute, whose slam shakes the ground. If you fall in the ruins, **T**, **A** or **✕** raises you at their entrance with the foes restored, and the Gatekeeper stays defeated.

The ruins are the training ground. When the last foe falls, the eclipse ring above the shrine burns open from its centre in ember cells, like the court's seal, onto a violet vortex. Stand at the shrine's foot and press **E** or **A** to step through into the **Thornwood**, a moonlit forest that was built in the background while you fought, so there is no load. A dirt road winds about two hundred metres through firs, old oaks and dead snags, lit by lanterns on posts and staked torches: warm islands of firelight against cold blue moonlight. Hollow woodsmen, thorn crawlers and a bramble brute wait hidden in the trees and leap out onto the road as you pass. At the end of the road a bonfire smoulders in a clearing, a spear driven through its ashes. Press **E** or **A** there to kindle it and rest: you are restored, you rise there after a death, and the forest's foes return to their hiding places. You cannot rest while a hunting foe is near the fire. The forest can also be played alone from `scenes/forest/forest.tscn`.

The road tells its own story on the way: a patrol's old post with a rag in the wind, a pocket off the road under a great dead oak with a niche behind a rotten grate, a wet lowland, an abandoned convoy whose cargo you can smash. Fires breathe and lean with the gusts that move the crowns. South of the clearing the road goes on with no transition: down to the **Flooded Crossing** (plank walks over dark water, the warden's hut on an islet, a shallow ford; deep water drowns) and on to the **Belfry under the Roots** (a crypt down to a firelit chamber, a niche, a gallery, a bell that rings when a gust gets in). Both zones also run alone from `scenes/zones/crossing.tscn` and `scenes/zones/belfry.tscn`. **F7** cycles the wind for testing. Details in [Thornwood and the zones beyond](docs/thornwood-and-zones.md). From the bonfire two side ways now open: west to the **Barrow Downs** (a chain-link tear, a ridge and a hollow of barrows, graves that wake by the route you take, a stone circle whose marked stone answers a gate in the east) and east to the **Ashen Hamlet** (its gate opens once the west's stone is turned: a main street, houses to walk through, a way over the roofs, doors foes push open, a square with a dry fountain); see [The Thornwood branches](docs/branches.md). Once the Grown-Together has fallen, the warden who sits waiting by the hut at the **Flooded Crossing** sends the hero on to the bell: up past the roots of the Belfry a long climb comes out on the open bell square, where the hero's double waits ([the double](docs/double.md)); once it falls, the great bell's toll carries the hero into **the Wastes**, a fog where only a cold column of light leads anywhere, down a road to a nameless grave with a bench beside it; sitting there, the sword leant against the stone, ends the road in the titles ([story](docs/story.md)). Stairs are walked, not jumped: bodies step onto risers up to 0.32 m.

A benchmark run (`tools/bench/bench.tscn`, open it and Run Current Scene) walks the whole route without input and reports frame times per stretch; what keeps frames even (paced building, background loading, shader warm-up, zones built on approach and freed behind) is in [Performance](docs/performance.md). How foes perceive, choose and move (tactics profiles per role, one reaction per seen cue, planned retreats, checked leaps and sweeps, the Director's reservations) is in [Enemy AI](docs/enemy-ai.md).

The hero is an armoured skeleton who wakes empty-handed and, after the talk with Anxiety at the court fire, takes one of four very different weapons (classic sword, fast sword, greatsword, maul) from four gilded frames, each turning its weapon and listing its speed, strength and links; the Gatekeeper then climbs slowly out of the ground. The choice holds for the run. Hits come from the weapon itself: the striking edge is swept between physics steps and tested against each body, so a short blade misses where a greatsword connects. Movement has weight: rolls burst, carry and land in a crouch, a reversal at a run skids before pushing off, falls land hard, and foes accelerate, brake and turn at their own rates.

Blows land with weight. Every body has poise: a light cut staggers a husk, a quick string or a heavy blow breaks a brute's, and heavy blows that break it knock the body off its feet (bosses stand firm). Breaking a foe's posture leaves it dazed for nearly two seconds, and the next blow is a critical. Hits from the flank and from behind deal more damage and poise for every weapon. Plate rings and throws sparks, bone cracks, flesh and hide thud with dark spatter. Actions need half their stamina cost; run the bar dry and regeneration stalls, then crawls until a third is back. Bosses and brutes stand winded for a moment after their strings and heavy swings: that is your window. Ordinary foes show a thin health bar over their heads once they fight or bleed; the large bar at the top belongs to bosses.

Foes fight as a group: only a few attack at once while the rest circle at a distance, strafing and keeping clear of each other. They see in a cone (a quiet approach from behind goes unnoticed), hear a sprint, call nearby allies, track you through the early part of a windup, roll away from swings, punish openings, back off after taking hits and search where they last saw you before returning to their posts.

The Thornwood is generated from fixed seeds by `scenes/forest/forest_world.gd`: terrain, road, trees and undergrowth are split into chunks so each object stays under the Compatibility renderer's eight-light limit, growth is drawn with MultiMesh, and a streamed build spends at most a few milliseconds per frame. Ambushes, foes and the bonfire live in `scenes/forest/forest_area.gd`, and the props (trees, lanterns, torches, the bonfire) in `scenes/forest/forest_props.gd`.

The road through the ruins is dressed as a story: a caravan caught on the way to the shrine, a wrecked cart and the survivors' camp fire, caved-in paving and a fallen column, the last cart dragged aside and the brute's lair ringed with bones. Dressing comes from a reusable builder, `scenes/environment/set_dressing.gd`: an area lists entries such as `{"kind": "cart", "at": Vector3(5, 0, -3), "yaw": 15, "broken": true}` (kinds: cracks, sunken, rubble, fallen_column, collapsed_wall, cart, campfire, barrels, crates, bones), and `rebake_navigation` reroutes foes around whatever was placed. `scenes/expedition/environment/outer_ruins_dressing.gd` is the ruins' layout.

The controller test arena and the shorter training duel are available in `scenes/arena/` and `scenes/duel/`. The ruins can also be played alone from `scenes/expedition/outer_ruins.tscn`.

## Run locally

1. Install the standard Godot 4.7.2 editor.
2. Keep the complete project in one folder. If you downloaded the ZIP, extract it and use the `Souls` folder inside it.
3. In the Godot Project Manager, choose **Import** and select `project.godot` inside that folder, next to `scenes/`. Godot treats the folder containing `project.godot` as the project root and scans it for assets.
4. Press **F5** to start the game. It opens on the title (`scenes/menu/title.tscn`); **Wake** begins the run in the Ash Court (`scenes/expedition/boss_court.tscn`).

| Action | Keyboard and mouse | Xbox controller | PlayStation controller |
| --- | --- | --- | --- |
| Move | WASD | Left stick | Left stick |
| Look | Mouse | Right stick | Right stick |
| Lock or release target | Middle mouse button | R3 | R3 |
| Switch locked target | Mouse wheel: up to the right, down to the left | Flick the right stick sideways | Flick the right stick sideways |
| Light attack | Left mouse button | RB | R1 |
| Heavy attack | R | RT | R2 |
| Block | Hold right mouse button | Hold LB | Hold L1 |
| Parry | Q | LT | L2 |
| Roll | Space | B | ○ |
| Jump | F | A | ✕ |
| Sprint | Hold Shift | Press L3 (runs until the stick is let go, or press again) | Press L3 |
| Interact (gates, bonfires, seats) | E | X | □ |
| Drink from the flask | C | Y | △ |
| Rise after a death | T | A | ✕ |
| Pause and controls | Enter or Esc | Menu | Options |

Press **Enter** or **Esc** (Menu / Options on a pad) for the pause menu. Beside it the controls are listed for the keyboard, an Xbox pad and a PlayStation pad, opened on the device you last touched; **LB / RB** or **Q / E** switch between them. On-screen prompts name the buttons of the device in use (the PlayStation shapes are drawn into the Tiny5 font). After a death the menu opens on **Rise**, and the death screen takes T, A or ✕. The menu also hides the whole interface for clean screenshots (**H** while it is open); in the editor and debug builds it also turns on god mode (**G**), and **F2** (attack arcs), **F4** (frame timing) and **F7** (wind) work there too — a release build has none of these. The flask heals 45 % of the hero's health over a short, slow draught that a blow can spill; it holds one draught, one more for each bonfire kindled, and fills at every rest and every rise. Its square sits bottom left with the draughts left, and the button that drinks beside it. Left-click the game window to capture it again. **F3** toggles the retro presentation. **F4** shows frame timing; any hitch is also written with the gameplay events of that frame to `user://hitches.log` (Windows: `%APPDATA%\Night Grave\hitches.log`, macOS: `~/Library/Application Support/Night Grave/hitches.log`). Physics interpolation is on, so movement stays smooth on 120 Hz displays.

Heavy attacks deal more posture damage. A frontal parry interrupts a melee attack and makes the first follow-up strike hit harder. The shieldbearer opens up during an attack. Cover can intercept a thrower's visible bolts. Press **F2** in the Ash Court to inspect attack arcs, phases, and queued input.

| Weapon | Mass | Speed and damage | Twist |
| --- | --- | --- | --- |
| Ashen Longsword | 3 kg | Balanced; works with the point | Slash, return, lunging thrust; heavy is a lunging thrust |
| Ashen Tachi | 1.9 kg | Fast and long; wide arcs | Diagonal, rising cut, sweep; heavy is a dashing draw cut; finisher whirls |
| Gatebreaker Greatsword | 9 kg | Slow, huge, slash | Hyper armour; hold heavy to charge up to +60 % |
| Bone Shiv | 0.8 kg | Fastest, short, pierce | Three-cut flurry, lunging pounce, x2.5 to the back |
| Bellbreaker | 11 kg | Slowest, impact, a head as broad as the chest | Crushes guards; heavy slams a shockwave |

Every melee weapon has a finisher (heavy straight after a light), a running attack (light while sprinting: a leap that grows out of the run), a jump attack (light or heavy in the air) and, but the maul, a rolling attack (light during or just after a roll: rising out of it): see [Movesets](docs/movesets.md).

Foes take more or less damage from slash, pierce, impact and magic depending on their armour. Hold the heavy button to charge weapons that allow it.

Out of a fight the greatsword and the maul rest on the shoulder; locking on, guarding or attacking brings them into the two-handed stance. Weapons live in `scenes/combat/weapons/` as `SoulsWeapon` resources: blade length, grip, mass and the light chain and heavy attack. Attack resources expose timing, damage, posture, AI engagement distance, impact weight and the chain and roll-cancel points in the Inspector. Sword arms follow authored blade paths (`SWINGS` in `scenes/characters/duelist_rig.gd`) through two-bone IK, so the edge crosses the space in front of the body while hits can land.

### Look and sound

`scenes/fx/` holds the presentation: a post-process that resamples the frame on a coarse pixel grid, posterizes it through a 4x4 Bayer dither and adds animated grain, then grades it as comic neon noir after The Wolf Among Us, with ink lines on sharp edges, darks crushed toward blue-black and warmed highlights. A cold blue moon throws hard shadows, lanterns make flickering warm pools, magenta neon rims silhouettes against a magenta horizon, and lit materials use toon shading. Gradients in the fog and sky break into dithered bands.

The hero's mantle is simulated cloth: it trails through runs and turns, swings with rolls, and settles over the stones when the body falls. Weather is one shared model: gusting wind drives leaves, ash, the mantle and the occasional tumbling branch; rain falls slanted by the wind, wets the stone until lanterns glint off it, and storms bring lightning and thunder. The court is windy with passing drizzle, the ruins are stormy.

Every sound and music stem is synthesized by `tools/audio/generate_audio.py`. The Ash Court explores to a D minor dungeon synth score and the Outer Ruins to a D Dorian medieval tune on drone, lute and recorder. When a foe notices you a stinger hits and the area's own combat theme starts: the Gatekeeper's D minor theme gains a choir in his second phase, and the ruins fight is a driving dungeon synth arrangement. Scores crossfade when you cross the bridge.

Beyond the bonfire every zone has its own score (`tools/audio/generate_music.py`): the Barrow Downs in a cold E Phrygian with a choir and a bell tolling over the graves, the Ashen Hamlet in C minor on a low organ, a slow harpsichord, a lute and a recorder, the Flooded Crossing on a glass harmonica and falling drops, the Belfry in G minor under a great bell. Ordinary fights in the forest, the ruins and every branch draw one of three dark combat themes at random, never the same twice running: the hamlet's harpsichord ostinato in C minor, a sawing string ostinato in F minor at 136 with a galloping drum (dread), and a war-drum march in D minor at 140 with a buzzing drone (siege); the two bosses keep their own (the Gatekeeper his D minor theme, the Grown-Together a heavy C Phrygian chant with bells a tritone apart in its second phase). Every exploration score, the older ones too, has three melodies over its base: the melody stem is three base loops long, so a long stay hears three different tunes before one comes round again. Scores are shared: exploring plays an area's own score about half the time and otherwise another score already heard, and after each full turn of its melodies another is drawn. Reaching an area unlocks its score for good (remembered in `user://music.cfg`), so the music widens as you go further. To regenerate the audio:

```sh
pip install numpy scipy soundfile
python3 tools/audio/generate_audio.py
python3 tools/audio/generate_music.py
```

`generate_music.py` keeps each older melody stem as the first of its three movements, so run it after `generate_audio.py` (it can also run single steps, e.g. `python3 tools/audio/generate_music.py hamlet`).

After importing the project, run the checks from the project folder.

```sh
godot --headless --path . --script res://tests/stage_one.gd
godot --headless --path . --script res://tests/duel.gd
godot --headless --path . --script res://tests/expedition.gd
godot --headless --path . --script res://tests/weapons.gd
godot --headless --path . --script res://tests/foes.gd
godot --headless --path . --script res://tests/music.gd
godot --headless --path . --script res://tests/ai.gd
godot --headless --path . --script res://tests/weather.gd
godot --headless --path . --script res://tests/poise.gd
godot --headless --path . --script res://tests/dressing.gd
godot --headless --path . --script res://tests/forest.gd
godot --headless --path . --script res://tests/movement.gd
godot --headless --path . --script res://tests/zones.gd
```

`tools/run_tests.sh <godot>` runs every suite and also fails one that logs a script error or a
non-finite value. Movement, input buffering, roll, stamina, parry, poise and lock-on follow the
targets in [the movement and combat decisions log](docs/movement-and-combat.md).

The courtyard, duelist and skeleton meshes, weapons, sounds and music were created for this project. [Motion sources](docs/motion-sources.md) describes the retargeted Quaternius clips. [Third-party assets](THIRD_PARTY.md) lists the Kenney models and their license. Development skills and their license are in `.agents/skills/`.

The project uses the Compatibility renderer (OpenGL 3.3; ANGLE on Windows where the driver needs it).

## Build and publish

Releases are for **Windows** (x86_64) and **macOS** (universal: Intel and Apple Silicon) only. `export_presets.cfg` holds both presets; tests, tools, docs, the press frames and the editor's git plugin stay out of the build. With the 4.7.2 export templates installed, one command builds both folders butler pushes:

```sh
tools/build_release.sh /path/to/godot
```

`build/windows/` holds `NightGrave.exe` (the game packed inside) and `build/osx/` holds `Night Grave.app`; each also gets `THIRD_PARTY_LICENSES.txt` (`tools/licenses.gd`: Godot's MIT license and its libraries' notices as the engine reports them, the game's assets, the Tiny5 font's OFL and the CC0 text), which the engine's and the font's licenses ask to travel with the binaries. The `.app` is signed ad hoc (Apple Silicon will not start an unsigned app) but not notarized, so on first launch macOS asks the player to open it from the context menu (or System Settings → Privacy & Security → Open Anyway); notarizing needs an Apple Developer account. Windows SmartScreen may likewise warn about an unsigned `.exe`.

To itch.io with butler, one channel per platform (the channel names set the platform tags):

```sh
butler push build/windows <user>/night-grave:windows --userversion 1.0.0
```

```sh
butler push build/osx <user>/night-grave:osx --userversion 1.0.0
```

`butler validate <folder> --platform windows` (or `osx`) checks offline that itch will launch the build. Store-page frames are in `press/` (1920 x 1080, from `tools/press_shots.gd`).
