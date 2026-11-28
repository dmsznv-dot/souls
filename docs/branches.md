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

## East: the Ashen Hamlet (`scenes/zones/hamlet_area.gd`)

About 48 x 106 m, flat, built from one description of the town: the same house list gives the
colliders (main thread, paced) and the visuals (a worker thread). Weather preset `hamlet`:
steady rain.

The houses are assembled from Kenney's Retro Fantasy Kit (CC0, see `THIRD_PARTY.md`): each face
is cut into panes about 2 m wide around its doors, stone with timber edges on the ground storey
and plaster above, windows in some (dark, about a fifth lit with a cross in front, some boarded);
a beam along each storey, timber posts at the corners and at the door jambs, a stone plinth along
the walls. Gable roofs are the kit's roof piece across the house (0.5 m eaves) repeated along the
ridge so the slates keep their proportions; flat roofs are plank decks with low stone walls where
the parapets stand. The outside stairs and the stairs inside the tall house are the kit's wooden
flights; the gate wall is kit stone with banners from the Castle Kit on its posts and on the long
houses by the square. Kit models go through `ZoneDetail.kit()`: one MultiMesh per mesh and region
(a few dozen draw calls per region), materials copied once, darkened, nearest-filtered, toon-lit,
two-sided for thin panes; the hamlet's warm-up samples hold one of each.

Inside the three open houses: plank floors and ceilings, beams, a hanging lantern (one light per
house) and furniture from Kenney's Furniture Kit with colliders (tables, chairs, benches, beds,
shelves, chests, barrels, rugs, candles on the tables), kept off the ways between the doors.

| Part | Layout |
| --- | --- |
| Outskirts | A yard with an awning and a lantern, two facades; the gate in a stone wall. Shut until `west_done` (its leaves carry the west stone's mark), then it swings open and stays open. |
| Main street | 6 m wide, houses both sides; a corner where it widens to 10 x 16 m for a fight; the second street 6 m wide. |
| Houses | 10 silhouettes, 3 to walk through: off the main street into the back yard; the long house from the corner to the courtyard before the square (a second link); the tall house from the alley, stairs inside to its flat roof. Closed houses are solid to the eaves with boarded or dark windows. Doors 1.5 x 2.5 m. |
| Roofs | The tall house's roof and the next one share an edge; low parapets keep the player up there; a lookout over the square; outside stairs (with a rail) run down into the courtyard. |
| Before the square | A courtyard 28 x 8 m where the street, the long house and the roof stairs all arrive. |
| Square | 28 x 28 m, two braziers, the dry fountain off centre (basin 0.85 m high, 6 m across, a pillar and a bowl) with 9 and 13 m to the sides. The boss comes in the next stage. |

Doors and corners use the same emergence system as the graves (cap 6): a closed door swings
open as the warning and the foe steps out over the threshold; at a corner the foe steps out
from behind it. Groups: the main street (two doors), the corner (a door, a spearman by the long
house, a crawler from the alley's end), the back yard (a husk from behind the shed), the
second street (a door), the courtyard before the square (a door, a spearman). The square's
houses stay shut.

Gates that open later (the town gate, the downs' latched gate) are kept out of the navigation
bake, so foes can path through them once they are open.

## Checks

`tests/branches.gd` (42): the bonfire does not build the downs; the way stays shut until they
are built; the side way is clear; walking it builds them; inside, the zone, its activation and
the place to rise; near the bonfire they stay, further back they are freed; both routes reach
the circle on the navigation (ridge at about 8 m, hollow below 0); the cap holds; each route
raises the dead; the ridge wakes only its group, the hollow all three of its own; the stone
turns once, opens the gate and tells the story once; after unloading and building again the gate
is open, the stone turned and spent graves spent; a rest wakes nothing but puts graves to sleep
while the story stays; the town gate shut before the west's event and open after; the streets
and the houses-and-roofs way both reach the courtyard before the square, and it opens onto the
square; walking the main street wakes its doors and foes step out; the east way builds the town;
the boss lies in its pile, the courtyard does not start the fight, the square does (once);
every move strikes with a limb; the slam's wave stops at the basin; the second phase comes
once; leaving the square calls the fight off; the fall is recorded once and the boss does not
come back.

## The boss: the Grown-Together

`scenes/characters/grown_rig.gd`: several bodies grown into one, built in code. A main torso
hunched on two thick legs, a second torso out of its right shoulder, a third out of its back,
five arms with their own poses. One body (a capsule 1 m wide, 3.6 m tall), one health pool
(300), one lock point on the main torso; it does not stagger (steady, poise 100). Poses are key
frames on the combat clock, so the limb that strikes on screen is the one that can hit: its
forearm and hand are the blade segment.

| Move | W / A / R | Notes |
| --- | --- | --- |
| Low sweep | 0.50 / 0.15 / 0.70 | the outer hand touches the cobbles, then sweeps across |
| Double blow | 0.65 / 0.12, then 0.16 / 0.13 / 0.90 | the main torso chops, the shoulder body hooks 0.28 s later; if the player has left the front sector or the reach the string ends at the first blow |
| Ground slam | 0.80 / 0.13 / 1.00 | all arms rise and come down; wave 2.7 m; the fountain's basin stops it |
| Turn (phase 2) | 0.70 / 0.30 / 1.05 | the back arms open first, the body turns 330 degrees through the cut; only with the player at its side or close |
| Long step (phase 2) | 0.75 / 0.15 / 0.95 | the main torso throws itself about 1.4 m forward along an open line |

At 55% health, after the blow in hand, it changes its stance (the back arms rise) and its second
phase adds the turn and the step. It lies in a pile by the fountain until the player steps into
the square, then rises over 1.6 s. Seven seconds outside the square call the fight off: it lies
down again, whole. A fall in the fight rises at the bonfire and the boss starts over. Its fall
sets `boss_done` once ("THE GROWN-TOGETHER FALLS"); it is not raised again. While it fights, its
health shows in the top bar.
