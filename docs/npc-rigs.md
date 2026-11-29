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
