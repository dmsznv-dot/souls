# Movesets

Each melee weapon has its own light chain, a heavy, a **finisher** (heavy pressed in a light's
chain window or within 0.3 s after it), a **running attack** (light while sprinting) and a
**rolling attack** (light as a roll ends or buffered during it). This is the structure Souls
games share ([Elden Ring attack types](https://eldenring.wiki.fextralife.com/Attacks),
[Bandai Namco combat guide](https://www.bandainamcoent.com/news/elden-ring-introduction-part-4-combat-guide)).
The two swords now differ the way Dark Souls' straight swords and katanas do: the longsword
works with the point, as straight swords with thrusting heavies
([Long Sword, DS3](https://darksouls3.wiki.fextralife.com/Long+Sword)); the tachi cuts in wide arcs.

| Weapon | Light chain | Heavy | Finisher | Running | Rolling |
| --- | --- | --- | --- | --- | --- |
| Ashen Longsword | slash, return cut, lunging thrust (pierce) | lunging thrust (pierce, 32) | overhead cleave | leaping thrust | quick thrust |
| Ashen Tachi | diagonal down-cut, rising cut, stepping sweep (160 degrees) | draw-dash | whirl (a full turn through its cut) | dashing sweep | rising cut |
| Gatebreaker Greatsword | wide cut, return cut | charged overhead | overhead cleave (hyper armour) | leaping cleave | rising sweep |
| Bone Shiv | three quick cuts | pounce | flurry stab | lunge stab | low stab (x3 to the back) |
| Bellbreaker | overhead, backhand return | charged slam with shockwave | smash with a small shockwave | leaping smash | (none: too heavy) |
| Ember Staff | unchanged (bolts, nova) | | | | |

Rules (`scenes/duel/combat/combatant.gd`):

- A heavy may cut a light's recovery only to become the finisher, from
  `min(chain_point, 0.4)` of the recovery; the windup and the cut never cancel.
- The running and rolling attacks open the chain: the next light is its second link.
- A light half a second after a roll is the first link again (the rolling window is 0.3 s).
- Timings of the existing links (longsword L1 windows, greatsword hyper armour) are unchanged;
  `tests/duel.gd` still checks L1 on ticks 23/24 and 27/28.

New blade paths: `diag_cut` and `rising_cut` (tachi); `sweep_cut`, `lunge_thrust` and `cleave`
borrow the paths and body timelines of the light cut, the thrust and the overhead.

`tests/movesets.gd`: the two swords' chains and heavies differ; every weapon's finisher opens
only at its window; running and rolling attacks; the tachi's whirl turns the body round; every
new blow lands on a foe in range.
