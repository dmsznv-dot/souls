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
