# The Thornwood branches

Follows the specification for the west and east branches from the Thornwood bonfire
(snapshot `be1d88e`). Sizes, counts and timings are starting values for a grey mock-up.

```text
                           from the Thornwood
                                │
  WEST                       BONFIRE                         EAST
  tear in the chain-link ←── clearing ──→ edge of the Ashen Hamlet (next stage)
       │                        │
  ridge ═ barrow hollow         │
       ╲       ╱                │
      stone circle              ↓
                     ahead: Flooded Crossing → Belfry under the Roots
```

## The fork

- The clearing, the bonfire, the respawn spot, the forest's seeds, the ambushes and the way
  ahead are unchanged. Two side ways run straight out of the clearing to the edges of the map:
  west along z -219.5 (clear of the cold camp), east along z -213 (clear of the echo stela),
  4.4 m clear, level with the clearing and kept free of trees by exclusions that leave every
  other tree where it was. The map's west and east walls have a gap where each way reaches them.
- Each side zone is built when the player comes within about 48 m of its mouth (walking the side
  way, not standing at the bonfire) and freed beyond 85 m. Until it is built, a wall stands
  across the end of its side way: a slow load keeps the player on the forest's side.
- Story flags live on the forest (`progress`), not in the zones, so they survive unloading:
  `west_done`, and per zone the spent graves. A fall in a branch rises at the bonfire if it is
  lit, otherwise at the forest's edge (the belfry keeps its own checkpoint).

## West: the Barrow Downs (`scenes/zones/barrows_area.gd`)

About 92 x 120 m on its own height field (collision is one height map, the visible ground is
drawn in 30 m chunks), 8 m of rise from the hollow to the crest.

| Part | Layout |
| --- | --- |
| Chain-link | Iron posts every 4.5 m across the downs' mouth, panels with a large diamond wire (big enough not to shimmer under the retro filter), sagging, two torn ones beside the entrance; each whole panel has a collider. A wide tear is the way in; further along a latched gate (solid until the stone is turned) is the short way back to the bonfire. A lantern at the tear, a torch at the gate. |
| Ridge (left) | A long crest rising to 8 m, rocks on both edges for short cover, one grave group, a view over the hollow to the circle. |
| Hollow (right) | 2.5 m down between barrows, mist, three grave groups; mounds leave a branch between two of them. The slopes between ridge and hollow can be climbed anywhere, so no ambush leaves only a queue of narrow fights. |
| Stone circle | 19 m across on a level rise, twelve standing stones with lintels over some pairs, gaps between them; a violet light; the marked stone at the centre. |
| Event | Close to the marked stone, with no foe fighting within 18 m: E / A turns it a quarter round, a bell-like echo answers, "Far to the east, a gate answers". Sets `west_done` once; the latched gate opens and stays open after rests, deaths and unloading. |

Weather preset `barrows`: a cold open wind with strong gusts and a little rain.

## Graves that wake (`scenes/zones/emergence.gd`)

One system for graves now and doors and corners in the hamlet later. A zone places points in
groups. A group wakes when the player comes within its radius and can see its centre, or
sprints within 4 m more; then two to four of its points rise one after another (0.35-0.65 s
apart, the same order for the same seed). Each point goes Dormant -> Warning (dust from the
earth, 0.65-1.0 s for a grave) -> Emerging (the body rises out of the ground over 0.8 s; no
collision, no lock-on, no AI) -> Active (it holds its first blow for 0.35-0.55 s) -> Spent. A
point waits, then gives up, rather than raising a body within 3 m of the hero, on another body,
or over the zone's cap (7 here).

| Group | Graves | Foes |
| --- | --- | --- |
| hollow A, B, C | 5 each | husks, one crawler (A), one shieldbearer (B), one spearman (C) |
| ridge | 4 | husks and a spearman |
| circle | 3 | husks: a short burst if they were not woken on the way |

The ridge wakes only its own group; the hollow wakes all three of its groups. Spent graves stay
spent through unloading within an attempt; a rest at the bonfire (or a rise) puts them all back
to sleep. The story is not reset.

## Checks

`tests/branches.gd` (23): the bonfire does not build the downs; the way stays shut until they
are built; the side way is clear; walking it builds them; inside, the zone, its activation and
the place to rise; near the bonfire they stay, further back they are freed; both routes reach
the circle on the navigation (ridge at about 8 m, hollow below 0); the cap holds; each route
raises the dead; the ridge wakes only its group, the hollow all three of its own; the stone
turns once, opens the gate and tells the story once; after unloading and building again the gate
is open, the stone turned and spent graves spent; a rest wakes nothing but puts graves to sleep
while the story stays.

## Next

The east branch (the Ashen Hamlet: gate shut until `west_done`, the main street, two houses to
walk through, a chain of roofs, the courtyard before the square), doors and corners for the
emergence system, the square with the fountain and the boss.
