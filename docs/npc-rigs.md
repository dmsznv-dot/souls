# Foe bodies: weight, reactions and two new roles

The work of the *Souls — ТЗ на пластику, реакции и новые типы боевых НПС* specification, in
its five stages. Numbers are tuning targets from the spec, checked at 60 Hz physics.

Decisions taken against the spec's suggestions:

- **No Mixamo.** The repository is public and Adobe's terms for redistributing the files would
  need checking; the retargeted CC0 Quaternius clips already in the project cover the base
  motion, and the rest is procedural (`scenes/characters/duelist_rig.gd`).
- **No SkeletonModifier3D / TwoBoneIK3D.** The rig already solves its arms with its own
  two-bone pass after the clips; the legs use the same kind of pass, in a known order (clip,
  gait warp and stance layers, sole height, planted feet, then arms), so no modifier ordering
  has to be reasoned about.
- **Mobile fire goes through `LightBudget`** (docs/performance.md), which already keeps the
  nearest lights within the renderer's limit; a torch is one more light it ranks.

## Stage 0: recordings

`tools/records/record_all.sh <godot> <out>` records each family (husk, spearman, ghoul,
brute) on one route through its own motor and rig (`guard.scripted_motion`): stand, walk in,
stop hard, turn 150 degrees on the spot, a light blow from the front, a heavy one from the
flank. Two views (side, following; and the game camera) at 30 fps through Godot's movie
writer with a fixed frame rate, so a run is the same every time, and stance metrics: for each
planted foot, how far it slid over the middle of its stance (world metres).

Before (stage 0 metrics, slide of the planted foot over the middle of its stance, world
metres; the spec allows 0.05 walking, 0.08 running):

| Family | Speed | Median | Worst |
| --- | --- | --- | --- |
| Husk | 1.15 m/s | 0.14 | 0.14 |
| Spearman | 2.6 m/s | 0.11 | 0.29 |
| Ghoul | 4.4 m/s | 0.05 | 0.07 |
| Brute | 1.9 m/s | 0.24 | 0.26 |

## Stage 1: planted feet

`duelist_rig.gd` `_plant_feet()`, after the clip, the gait warp, the stance layers and the
sole height, before the arms:

- **Plant, support, release.** A foot whose clip sole comes to the rig's floor (below 3.5 cm;
  at a run the clearly lower foot below 10 cm) is held at that world point; the hold lasts
  until the sole rises past 6 cm. Both feet may hold at once (standing, double support).
- **The leg reaches the held point** with a two-bone solve in skeleton space: thigh and shin
  swing (their twist kept), the knee in the plane it already bends in, the foot keeping its
  angle to the world.
- **Letting go over 4 ticks** (0.067 s): the foot is lifted off the held point and carried to
  where the clip has it along a low arc (8 cm), not slid along the floor.
- **The pelvis drops** where a held leg cannot reach (at most 0.10 m, 0.15 for a brute).
- **Every hold lets go** on a teleport or a step of more than 12 m/s, a jump, any action that
  owns the legs (attacks, reactions, rolls, death), and beyond 25 m from the camera.
- Purely visual: the body's motion, collision and reach are untouched.
- **Guarding on the move walks.** A raised guard (the shieldbearer in every fight, the hero
  holding block) used to be one static pose: the body slid over the ground. Now the legs walk
  and plant as in locomotion and only the chest, arms and head hold the guard.

After: worst slide 0.000-0.002 m for the husk, spearman (walk and jog), brute and
shieldbearer, 0.049 m for the ghoul at a 4.4 m/s run; backing off 0.000. `tests/footing.gd`
walks each family through its own motor and checks this, that a stop leaves both feet where
they stand, and that a teleport and an attack let every hold go. `tests/gait.gd` and
`tests/rig_life.gd` measure the clips' own timing on a body that stands still, so they switch
the holds off.

## Stage 2: contact, reactions, phases

- **The blade cuts from the pose shown.** `Combatant.advance()` used to sweep the blade from
  the pose the rig had been given on the previous tick (contacts were tested before the body
  moved and was posed). Bodies that pose after moving (`guard.gd`, `player.gd`) now set
  `deferred_contact`, and `resolve_contact()` sweeps the blade after the rig is posed: what is
  seen cutting is what cuts, on the same tick (`tests/reactions.gd`: 12 of 12 active ticks).
- **One outcome per contact.** `Combatant.struck(outcome, away, weight)` is emitted once per
  `receive_attack()` with the final result: `parry`, `block`, `guard_break`, `hurt` (taken,
  no reaction), `stagger` (any reaction took the body: flinch, stagger, daze, knockdown) or
  `death`. The rig and the voices answer the outcome, never the steps to it.
- **Directional reactions.** A reeling body leans away from where the blow came from (chest,
  pelvis and head, most at mid-reaction): a blow from the left leans it right. A blow that
  does not break poise jolts the chest and the near shoulder (never the weapon arm in a swing)
  for 4-8 ticks. A blow taken on a guard jolts the shield arm and softens the knees; a broken
  guard throws the shield arm wide and opens the chest. Visual only: health, stamina, poise
  and timings are untouched.
- **Physics time.** The winded heave and the dazed sway followed the wall clock; they follow
  the body's own physics clock now (the same pose for the same tick at any frame rate).
- **Pause gestures by role** (one every 2.5-6 s, standing, not watching the hero): the
  shieldbearer settles its shield strap, the spearman looks round a corner and re-takes its
  grip, a husk or brute sinks onto its good leg; giving up a search, a foe looks round the
  last corner before it goes.
- **Backing off on guard** (spearman, shieldbearer, watcher): the weight sits back over the
  rear foot, chest drawn back and upright, lower in the knees, instead of the walk cycle
  played in reverse.

## Stage 4: the torch watchman and the ash hooker

**Torch watchman** (`scenes/expedition/enemies/watchman.tscn`, role `watchman`): a patrol at
the road's end before the bonfire's clearing (forest `POSTS`, about 18 m from the fire). In
the hamlet, one watchman stands just inside the gate and another patrols a corner. Speed
1.8 m/s, 45 health, a short watch blade in the right hand, a torch in
the left (`rig.offhand = &"torch"`).

- The torch is carried forward and low on the walk and lifted 25 cm when alert or when the
  blade cuts (above the blade's line). Its fire (`FireFx`, 4.5 m light, through `LightBudget`)
  is a world-placed node set each step to the torch's head from the skeleton's pose, never
  turned: the flame rises straight up and leans with the wind whatever the wrist does, and its
  particles follow a swung torch instead of hanging in the air behind it.
- **Torch swing** (21/7/33 ticks, 1.1-2.0 m): the light cut mirrored, the left arm leading; the
  torch is what strikes (`blade_segment()` returns the torch while the swing lasts).
  **Blade cut** (24/6/30, 1.1-1.8 m) with the torch held high.
- The torch's positional crackle follows the head and stops when the flame goes out with
  its bearer. Raising the torch for a swing has a sharp intake of breath.

**Ash hooker** (`scenes/expedition/enemies/hooker.tscn`, role `hooker`): on the downs' cross
path between the ridge and the hollow. 2.0 m/s, 70 health, scaled 1.08, a two-handed ash pole
with an iron hook (`SoulsWeapon.Form.HOOK`, 1.8 m; only the head cuts).

- **Drag** (33/8/42 ticks, 1.8-3.0 m): both hands high on the right, the hook's point up, then
  the pole drawn down and across to the left with a step (about 0.6 m) that pulls the hook in.
  A sustained strain comes from the hooker as it pulls, with a separate scrape at the hook tip.
- **Flank return** (39/10/48, 1.5-2.6 m) at a hero on its flank: a wide sweep, the body turning
  110 degrees toward that side as it cuts.
- Tactics: works its distance (2.2-3.0 m), does not back off; turns with visible steps.

`tests/new_foes.gd`: each of the four moves lands in range, misses 2.2 m further out and does
nothing when interrupted in its windup; the flame rides on the torch upright, the torch strikes
in a swing, lights its surroundings and goes out with its bearer; both stand at their posts.
`tests/zone_foes.gd` runs both in the turned zones with the others.
